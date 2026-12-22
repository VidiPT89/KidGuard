import Foundation
import Testing
@testable import KidGuardCore

@Suite struct DataFormatTests {
    @Test func olderDevicesAreNamedAndNewerOnesNoticed() {
        let date = moment(2026, 3, 4, 12)
        var state = FamilyState()
        state.apply(try! SyncRecord(FamilySettings(approvedDevices: ["old", "new"], updatedAt: date)))
        state.apply(try! SyncRecord(Device(id: "old", childID: "c", name: "Old iPad", model: .iPad, pairedAt: date, updatedAt: date)))
        var current = Device(id: "new", childID: "c", name: "New iPhone", model: .iPhone, pairedAt: date, updatedAt: date)
        current.format = DataFormat.current
        state.apply(try! SyncRecord(current))
        #expect(state.devicesBehind() == ["Old iPad"])
        #expect(!state.isBehind())
        #expect(state.isBehind(DataFormat.current - 1))
        // Old records without the field still read.
        #expect(Guardian(id: "g", name: "A", updatedAt: date, format: nil).format == nil)
    }
}
