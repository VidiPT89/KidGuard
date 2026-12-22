import CloudKit
import KidGuardCore
import os

/// Keeps the family in one zone of the private iCloud database of whoever created it, shared with the children's devices and other adults.
@MainActor
final class CloudKitSyncService: SyncService, CKSyncEngineDelegate {
    static let containerID = "iCloud.dev.ividi.KidGuard"
    private static let zoneName = "Family"
    private static let file = "cloud"
    private let log = Logger(subsystem: "dev.ividi.KidGuard", category: "sync")

    private struct Memory: Codable {
        var engine: CKSyncEngine.State.Serialization?
        /// The server's bookkeeping for each record, needed to update instead of overwrite.
        var fields: [String: Data] = [:]
        var outbox = Outbox()
        /// Set on an invited device: who owns the zone it was invited to.
        var zoneOwner: String?
        /// Accounts whose last device was removed, and since when.
        var leaving: [String: Date]?
        /// Accounts the owner trusts to write rules.
        var adults: Set<String>?
        /// Rules from accounts not trusted so far. They count from the moment the owner trusts their author.
        var held: [String: Held]?
        /// The Apple Account this family was followed with. With another one signed in, nothing is sent or fetched,
        /// and the rules already here keep working; signing back in picks up where it stopped.
        var account: String?
    }

    private struct Held: Codable {
        var author: String
        var record: SyncRecord
    }

    var onEvent: ((SyncEvent) -> Void)?
    /// The owner's own copy of a record, to put back what another account deleted.
    var copy: ((RecordKind, String) -> SyncRecord?)?

    private let role: Role
    /// An adult invited to somebody else's family.
    private let isGuest: Bool
    private let store: JSONStore
    private let container = CKContainer(identifier: containerID)
    private var memory: Memory
    private var engine: CKSyncEngine?

    init(role: Role, isGuest: Bool, store: JSONStore) {
        self.role = role
        self.isGuest = isGuest
        self.store = store
        memory = store.load(Memory.self, from: Self.file) ?? Memory()
    }

    private var zoneID: CKRecordZone.ID {
        CKRecordZone.ID(zoneName: Self.zoneName, ownerName: memory.zoneOwner ?? CKCurrentUserDefaultName)
    }
    /// The device of whoever created the family. Everybody else was invited to it.
    private var isOwner: Bool { role == .parent && !isGuest }
    private var database: CKDatabase { isOwner ? container.privateCloudDatabase : container.sharedCloudDatabase }
    private var policy: TrustPolicy {
        var policy = TrustPolicy(owner: memory.zoneOwner ?? CKCurrentUserDefaultName, adults: memory.adults ?? [])
        // iCloud never tells a device its own account's real name.
        if role == .parent { policy.adults.insert(CKCurrentUserDefaultName) }
        return policy
    }

    // MARK: SyncService

    func start() async {
        // Invited devices have nothing to follow before the invitation is accepted.
        guard engine == nil, isOwner || memory.zoneOwner != nil else { return }
        do {
            guard try await container.accountStatus() == .available else { onEvent?(.status(.noAccount)); return }
            if let current = try? await container.userRecordID().recordName {
                if let known = memory.account, known != current { onEvent?(.status(.unavailable)); return }
                if memory.account == nil { memory.account = current; save() }
            }
        } catch {
            onEvent?(.status(.offline))
        }
        guard engine == nil else { return }
        let engine = CKSyncEngine(CKSyncEngine.Configuration(database: database, stateSerialization: memory.engine, delegate: self))
        self.engine = engine
        if isOwner, memory.engine == nil { engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))]) }
        schedule(Array(memory.outbox.pending.values))
        if isOwner { await subscribeToAlerts() }
        await refresh()
    }

    func stop() { engine = nil }

    func send(_ records: [SyncRecord]) {
        memory.outbox.add(records)
        if isOwner { records.forEach(learn) }
        save()
        schedule(records)
    }

    func refresh() async {
        // iCloud is often not ready yet right after login; each refresh tries again.
        if engine == nil { await start() }
        guard let engine else { return }
        onEvent?(.status(.syncing))
        do {
            try await engine.fetchChanges()
            try await engine.sendChanges()
            await revokeAccess()
            onEvent?(.finished(Date()))
        } catch {
            report(error)
        }
    }

    /// Forgets this family on this device. What is in iCloud is not touched.
    func forget() {
        engine = nil
        memory = Memory()
        store.remove(Self.file)
    }

    /// Erases the family from the parent's iCloud, for every device.
    func eraseEverything() async throws {
        guard isOwner else { return }
        _ = try await container.privateCloudDatabase.deleteRecordZone(withID: zoneID)
        forget()
    }

    // MARK: Losing access

    /// Removed devices get this long to hear about it, so they can lift their rules and leave by themselves.
    private static let farewell: TimeInterval = 600

    /// Call before the device's own record is deleted: it tells which account the device uses.
    func willRemove(_ kind: RecordKind = .device, _ ids: [String]) {
        endAccess(of: ids.map { "\(kind.rawValue).\($0)" })
        save()
    }

    /// Accounts that no other device or adult uses lose their access.
    private func endAccess(of names: [String]) {
        guard isOwner else { return }
        let gone = Set(names)
        let kept = Set(memory.fields.keys.filter { !gone.contains($0) && Self.isMember($0) }.compactMap(account(of:)))
        for name in names.compactMap(account(of:)) where !kept.contains(name) && name != CKCurrentUserDefaultName {
            memory.leaving = (memory.leaving ?? [:]).merging([name: Date()]) { first, _ in first }
        }
    }

    private static func isMember(_ name: String) -> Bool {
        name.hasPrefix(RecordKind.device.rawValue + ".") || name.hasPrefix(RecordKind.guardian.rawValue + ".")
    }

    /// The account of an adult who asked to join, or nil when it is one a child's device uses: a child cannot become a parent.
    func account(ofGuardian id: String) -> String? {
        guard isOwner, let name = account(of: "\(RecordKind.guardian.rawValue).\(id)"), name != CKCurrentUserDefaultName else { return nil }
        let children = memory.fields.keys.filter { $0.hasPrefix(RecordKind.device.rawValue + ".") }.compactMap(account(of:))
        return children.contains(name) ? nil : name
    }

    /// A device of the same account was paired again before its time ran out.
    func willKeep(_ kind: RecordKind = .device, _ id: String) {
        guard let name = account(of: "\(kind.rawValue).\(id)"), memory.leaving?.removeValue(forKey: name) != nil else { return }
        save()
    }

    private func account(of name: String) -> String? {
        memory.fields[name].flatMap(Self.unarchive)?.creatorUserRecordID?.recordName
    }

    private func revokeAccess() async {
        guard isOwner, let leaving = memory.leaving, !leaving.isEmpty else { return }
        // Someone who came back, perhaps confirmed on another device, stays.
        let present = Set(memory.fields.keys.filter(Self.isMember).compactMap(account(of:)))
        let due = Set(leaving.filter { Date().timeIntervalSince($0.value) > Self.farewell }.keys).subtracting(present)
        guard !due.isEmpty else { return }
        do {
            let database = container.privateCloudDatabase
            let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
            if let share = try await database.record(for: shareID) as? CKShare {
                let guests = share.participants.filter { $0.role != .owner }
                let gone = guests.filter { due.contains($0.userIdentity.userRecordID?.recordName ?? "") }
                if !guests.isEmpty, gone.count == guests.count {
                    // Nobody is left, so the link goes too.
                    try await database.deleteRecord(withID: shareID)
                } else if !gone.isEmpty {
                    gone.forEach(share.removeParticipant)
                    _ = try await database.save(share)
                }
            }
        } catch let error as CKError where error.code == .unknownItem {
            // There is no share any more.
        } catch {
            log.error("Could not revoke access: \(error)")
            return
        }
        due.forEach { memory.leaving?[$0] = nil }
        save()
    }

    /// An invited device gives up its own access.
    func leave() async {
        guard memory.zoneOwner != nil else { return }
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        do { try await container.sharedCloudDatabase.deleteRecord(withID: shareID) } catch { log.error("Could not leave the share: \(error)") }
    }

    // MARK: Pairing

    func makeInvitation(title: String) async throws -> URL {
        guard isOwner else { throw CKError(.permissionFailure) }
        let database = container.privateCloudDatabase
        _ = try await database.save(CKRecordZone(zoneID: zoneID))
        let shareID = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        let share = (try? await database.record(for: shareID) as? CKShare) ?? CKShare(recordZoneID: zoneID)
        share[CKShare.SystemFieldKey.title] = title
        if #available(iOS 26, macOS 26, *) {
            // A link that works once, for one device.
            let guest = CKShare.Participant.oneTimeURLParticipant()
            guest.permission = .readWrite
            share.publicPermission = .none
            share.addParticipant(guest)
            guard let saved = try await database.save(share) as? CKShare,
                  let url = saved.oneTimeURL(for: guest.participantID) else { throw CKError(.internalError) }
            return url
        }
        share.publicPermission = .readWrite
        guard let url = (try await database.save(share) as? CKShare)?.url else { throw CKError(.internalError) }
        return url
    }

    func accept(_ link: URL) async throws { try await accept(try await container.shareMetadata(for: link)) }

    func accept(_ metadata: CKShare.Metadata) async throws {
        _ = try await container.accept(metadata)
        engine = nil
        memory = Memory(zoneOwner: metadata.share.recordID.zoneID.ownerName)
        save()
        await start()
    }

    /// An SOS must be seen even when the parent's app is not running, so iCloud shows this alert by itself.
    private func subscribeToAlerts() async {
        let subscription = CKQuerySubscription(recordType: RecordType.alert, predicate: NSPredicate(value: true),
                                               subscriptionID: "sos", options: .firesOnRecordCreation)
        subscription.zoneID = zoneID
        let info = CKSubscription.NotificationInfo()
        info.title = t("notify.sos.title")
        info.alertBody = t("notify.sos.push")
        info.soundName = "default"
        subscription.notificationInfo = info
        do { _ = try await container.privateCloudDatabase.save(subscription) } catch { log.error("Alert subscription: \(error)") }
    }

    // MARK: CKSyncEngineDelegate

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard syncEngine === engine else { return }
        switch event {
        case .stateUpdate(let update):
            memory.engine = update.stateSerialization
            save()
        case .accountChange(let change):
            switch change.changeType {
            case .signIn: schedule(Array(memory.outbox.pending.values))
            case .switchAccounts:
                // The next refresh checks which account is signed in, and only goes on with the family's own.
                engine = nil
                onEvent?(.status(.unavailable))
            default: onEvent?(.status(.noAccount))
            }
        case .fetchedDatabaseChanges(let changes):
            if changes.deletions.contains(where: { $0.zoneID == zoneID }) { onEvent?(.status(.unavailable)) }
        case .fetchedRecordZoneChanges(let changes):
            received(changes)
        case .sentRecordZoneChanges(let sent):
            confirm(sent)
        case .didFetchChanges, .didSendChanges:
            onEvent?(.finished(Date()))
        case .willFetchChanges, .willSendChanges, .willFetchRecordZoneChanges, .didFetchRecordZoneChanges, .sentDatabaseChanges:
            break
        @unknown default:
            break
        }
    }

    func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        let changes = syncEngine.state.pendingRecordZoneChanges.filter(context.options.scope.contains)
        var saves: [CKRecord] = [], deletions: [CKRecord.ID] = []
        for change in changes.prefix(200) {
            switch change {
            case .saveRecord(let id):
                if let waiting = memory.outbox.pending[id.recordName], waiting.payload != nil {
                    saves.append(cloudRecord(waiting, id: id))
                } else {
                    syncEngine.state.remove(pendingRecordZoneChanges: [change])
                }
            case .deleteRecord(let id): deletions.append(id)
            @unknown default: break
            }
        }
        guard !saves.isEmpty || !deletions.isEmpty else { return nil }
        return CKSyncEngine.RecordZoneChangeBatch(recordsToSave: saves, recordIDsToDelete: deletions, atomicByZone: false)
    }

    // MARK: Records

    private enum RecordType {
        static let item = "Item", alert = "Alert"
    }

    private func schedule(_ records: [SyncRecord]) {
        engine?.state.add(pendingRecordZoneChanges: records.map { record in
            let id = CKRecord.ID(recordName: record.name, zoneID: zoneID)
            return record.payload == nil ? .deleteRecord(id) : .saveRecord(id)
        })
    }

    private func cloudRecord(_ value: SyncRecord, id: CKRecord.ID) -> CKRecord {
        let isAlert = value.kind == .event
            && value.payload.flatMap { try? JSONDecoder().decode(Event.self, from: $0) }?.topic == .sos
        let record = memory.fields[value.name].flatMap(Self.unarchive)
            ?? CKRecord(recordType: isAlert ? RecordType.alert : RecordType.item, recordID: id)
        record["kind"] = value.kind.rawValue
        record["changedAt"] = value.updatedAt
        // Encrypted on the device: only the family can read it.
        record.encryptedValues["payload"] = value.payload
        return record
    }

    private func value(of record: CKRecord) -> SyncRecord? {
        guard let kind = (record["kind"] as? String).flatMap(RecordKind.init), let changedAt = record["changedAt"] as? Date,
              let payload = record.encryptedValues["payload"] as? Data else { return nil }
        let prefix = kind.rawValue + "."
        guard record.recordID.recordName.hasPrefix(prefix) else { return nil }
        return SyncRecord(id: String(record.recordID.recordName.dropFirst(prefix.count)), kind: kind, updatedAt: changedAt, payload: payload)
    }

    /// Rules only count when the owner of the zone, or an adult the owner trusts, wrote them.
    private func isTrusted(_ value: SyncRecord, _ record: CKRecord) -> Bool {
        guard let author = record.lastModifiedUserRecordID?.recordName, !policy.accepts(value.kind, from: author) else {
            memory.held?[value.name] = nil
            return true
        }
        log.error("Ignored \(value.kind.rawValue) from an account that is not trusted")
        if value.kind != .trust { memory.held = (memory.held ?? [:]).merging([value.name: Held(author: author, record: value)]) { $1 } }
        return false
    }

    private func learn(_ record: SyncRecord) {
        guard record.kind == .trust, let trust = record.payload.flatMap({ try? JSONDecoder().decode(FamilyTrust.self, from: $0) }) else { return }
        memory.adults = Set(trust.accounts.values)
    }

    /// What was kept from accounts that have just become trusted.
    private func releaseHeld() -> [SyncRecord] {
        let policy = policy
        let ready = (memory.held ?? [:]).filter { policy.accepts($0.value.record.kind, from: $0.value.author) }
        ready.keys.forEach { memory.held?[$0] = nil }
        return ready.values.map(\.record)
    }

    private func received(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) {
        var incoming: [SyncRecord] = []
        for change in changes.modifications {
            let record = change.record
            memory.fields[record.recordID.recordName] = Self.archive(record)
            guard let server = value(of: record), isTrusted(server, record) else { continue }
            if let waiting = memory.outbox.pending[server.name] {
                guard ConflictResolver.winner(local: waiting, server: server) == server else { continue }
                memory.outbox.drop(name: server.name)
            }
            learn(server)
            incoming.append(server)
        }
        incoming += releaseHeld()
        endAccess(of: changes.deletions.map(\.recordID.recordName).filter(Self.isMember))
        var restored: [SyncRecord] = []
        for deletion in changes.deletions {
            let name = deletion.recordID.recordName
            memory.fields[name] = nil
            memory.held?[name] = nil
            memory.outbox.drop(name: name)
            let parts = name.split(separator: ".", maxSplits: 1).map(String.init)
            guard parts.count == 2, let kind = RecordKind(rawValue: parts[0]) else { continue }
            // A deletion carries no author, so anyone in the share could send one. The family's settings and the list
            // of trusted adults are never deleted one by one (erasing the family removes the whole zone), so such a
            // deletion is ignored, and the owner puts its copy back.
            if kind == .familySettings || kind == .trust {
                log.error("Ignored the deletion of \(kind.rawValue)")
                if isOwner, let copy = copy?(kind, parts[1]) { restored.append(copy) }
                continue
            }
            incoming.append(.deletion(of: kind, id: parts[1], at: .distantFuture))
        }
        save()
        if !restored.isEmpty { send(restored) }
        if !incoming.isEmpty { onEvent?(.received(incoming)) }
    }

    private func confirm(_ sent: CKSyncEngine.Event.SentRecordZoneChanges) {
        var retry: [SyncRecord] = [], incoming: [SyncRecord] = []
        for record in sent.savedRecords {
            let name = record.recordID.recordName
            memory.fields[name] = Self.archive(record)
            if let saved = value(of: record) { memory.outbox.markSent(saved) }
            if let newer = memory.outbox.pending[name] { retry.append(newer) }
        }
        for id in sent.deletedRecordIDs {
            memory.fields[id.recordName] = nil
            memory.outbox.drop(name: id.recordName)
        }
        for failure in sent.failedRecordSaves {
            let name = failure.record.recordID.recordName
            guard let waiting = memory.outbox.pending[name] else { continue }
            switch failure.error.code {
            case .serverRecordChanged:
                guard let current = failure.error.serverRecord else { continue }
                memory.fields[name] = Self.archive(current)
                if let server = value(of: current), isTrusted(server, current), ConflictResolver.winner(local: waiting, server: server) == server {
                    memory.outbox.drop(name: name)
                    learn(server)
                    incoming.append(server)
                } else {
                    retry.append(waiting)
                }
            case .zoneNotFound where isOwner:
                engine?.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: zoneID))])
                memory.fields[name] = nil
                retry.append(waiting)
            case .unknownItem:
                memory.fields[name] = nil
                retry.append(waiting)
            case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .requestRateLimited, .notAuthenticated, .operationCancelled:
                // The engine tries these again by itself.
                break
            default:
                log.error("Could not save \(name): \(failure.error)")
                report(failure.error)
            }
        }
        save()
        schedule(retry)
        if !incoming.isEmpty { onEvent?(.received(incoming)) }
    }

    private func report(_ error: any Error) {
        switch (error as? CKError)?.code {
        case .networkFailure, .networkUnavailable: onEvent?(.status(.offline))
        case .notAuthenticated: onEvent?(.status(.noAccount))
        default: onEvent?(.status(.failed(error.localizedDescription)))
        }
    }

    private func save() {
        do { try store.save(memory, to: Self.file) } catch { log.error("Could not save the sync state: \(error)") }
    }

    private static func archive(_ record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        return coder.encodedData
    }

    private static func unarchive(_ data: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        coder.requiresSecureCoding = true
        return CKRecord(coder: coder)
    }
}
