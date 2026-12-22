import KidGuardCore
import MapKit
import SwiftUI

struct FamilyMapView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @State private var camera: MapCameraPosition = .automatic
    @State private var editing: Place?
    @State private var visible: MKCoordinateRegion?

    var body: some View {
        GeometryReader { proxy in
            if proxy.size.width > 760 {
                HStack(spacing: 0) {
                    map
                    ScrollView { panel.padding(Theme.Space.l) }.frame(width: 350).background(Backdrop())
                }
            } else {
                VStack(spacing: 0) {
                    map.frame(height: proxy.size.height * 0.5)
                    ScrollView { panel.padding(Theme.Space.l) }.background(Backdrop())
                }
            }
        }
        .foregroundStyle(Theme.text)
        .onAppear { show(router.child(in: model), animated: false) }
        .onChange(of: router.childID) { show(router.child(in: model), animated: true) }
        .sheet(item: $editing) { PlaceEditor(place: $0) }
    }

    private var map: some View {
        let selected = router.child(in: model)
        let route = selected.map { model.todaysReadings(of: $0.id) } ?? []
        return Map(position: $camera) {
            ForEach(model.family.sortedPlaces) { place in
                MapCircle(center: place.coordinate.location, radius: place.radius)
                    .foregroundStyle(place.tint.color.opacity(0.16)).stroke(place.tint.color.opacity(0.7), lineWidth: 1.5)
                Annotation(place.name, coordinate: place.coordinate.location, anchor: .center) {
                    Image(systemName: place.symbol).font(.caption.bold()).foregroundStyle(.white).padding(7)
                        .background(Color(hex: Palette.pair(for: place.tint).light).gradient, in: Circle())
                }
            }
            if route.count > 1, let selected {
                MapPolyline(coordinates: route.map(\.coordinate.location))
                    .stroke(selected.tint.color.opacity(0.85), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round, dash: [1, 9]))
            }
            ForEach(model.children) { child in
                if let reading = model.lastReading(of: child.id) {
                    if child.id == selected?.id {
                        MapCircle(center: reading.coordinate.location, radius: reading.accuracy).foregroundStyle(child.tint.color.opacity(0.18))
                    }
                    Annotation(child.name, coordinate: reading.coordinate.location, anchor: .center) {
                        MapAvatar(child: child, isFresh: model.now.timeIntervalSince(reading.date) < 300, isSelected: child.id == selected?.id)
                            .onTapGesture { router.childID = child.id }
                    }
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .mapControls { MapCompass(); MapScaleView() }
        .onMapCameraChange { visible = $0.region }
        .animation(Theme.Motion.smooth, value: selected.flatMap { model.lastReading(of: $0.id) })
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            ChildPicker(children: model.children, selection: router.selection(in: model))
            if let child = router.child(in: model) {
                current(child)
                timeline(child)
            } else {
                EmptyState(mood: .asleep, title: t("home.empty.title"), message: t("home.empty.text"))
            }
            places
        }
    }

    private func current(_ child: ChildProfile) -> some View {
        let reading = model.lastReading(of: child.id)
        let isLocating = model.isLocating(child.id)
        return VStack(alignment: .leading, spacing: Theme.Space.m) {
            if let reading {
                Text(model.place(at: reading.coordinate)?.name ?? t("map.onTheMove")).font(.display(.title3))
                Text(t("map.reading", Format.ago(reading.date, now: model.now), Int(reading.accuracy.rounded()))).font(.subheadline).foregroundStyle(Theme.secondary)
            } else {
                Text(t("map.none")).foregroundStyle(Theme.secondary)
            }
            if model.isLocationOff(for: child.id) {
                Label(t("map.off", child.name), systemImage: "location.slash.fill").font(.subheadline).foregroundStyle(Theme.danger)
            } else if let reading, model.now.timeIntervalSince(reading.date) > 3600 {
                Label(t("map.old"), systemImage: "clock.arrow.circlepath").font(.subheadline).foregroundStyle(Theme.secondary)
            }
            Button { model.askLocation(of: child.id) } label: {
                Row {
                    if isLocating { ProgressView().controlSize(.small) } else { Image(systemName: "location.magnifyingglass") }
                    Text(isLocating ? t("map.asking") : t("map.ask"))
                }
            }
            .buttonStyle(PrimaryButton())
            .disabled(isLocating)
        }
        .card()
    }

    @ViewBuilder private func timeline(_ child: ChildProfile) -> some View {
        let visits = Route.visits(model.todaysReadings(of: child.id), places: model.family.sortedPlaces)
        if !visits.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                SectionTitle(t("map.today")).padding(.bottom, Theme.Space.m)
                ForEach(Array(visits.enumerated().reversed()), id: \.element.id) { index, visit in
                    let place = visit.placeID.flatMap { model.family.places[$0] }
                    Row(alignment: .top, spacing: Theme.Space.m) {
                        VStack(spacing: 0) {
                            SymbolTile(symbol: place?.symbol ?? "figure.walk", color: place?.tint.color ?? Theme.secondary, size: 34)
                            if index > 0 { Capsule().fill(Theme.text.opacity(0.12)).frame(width: 3).frame(minHeight: 18) }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(place?.name ?? t("map.trip", Format.distance(visit.metres))).font(.subheadline.weight(.semibold))
                            Text("\(Format.time(visit.start)) – \(index == visits.count - 1 ? t("map.now") : Format.time(visit.end))").font(.footnote).foregroundStyle(Theme.secondary)
                        }
                        .padding(.bottom, Theme.Space.m)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .card()
        }
    }

    private var places: some View {
        VStack(alignment: .leading, spacing: Theme.Space.s) {
            Row {
                SectionTitle(t("map.places"))
                Spacer()
                Button {
                    let centre = visible?.center ?? CLLocationCoordinate2D(latitude: 38.7223, longitude: -9.1393)
                    editing = Place(name: "", symbol: PlaceEditor.symbols[2], tint: .violet, coordinate: Coordinate(centre.latitude, centre.longitude), radius: 200, updatedAt: model.now)
                } label: { Label(t("place.new"), systemImage: "plus") }
                .buttonStyle(SoftButton())
                .accessibilityIdentifier("add-place")
            }
            if model.family.places.isEmpty { Text(t("map.places.empty")).font(.subheadline).foregroundStyle(Theme.secondary) }
            ForEach(model.family.sortedPlaces) { place in
                Button { editing = place } label: {
                    Row(spacing: Theme.Space.m) {
                        SymbolTile(symbol: place.symbol, color: place.tint.color)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(place.name).font(.subheadline.weight(.semibold))
                            Text(alerts(place)).font(.footnote).foregroundStyle(Theme.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").foregroundStyle(Theme.secondary).accessibilityHidden(true)
                    }
                    .frame(minHeight: Theme.minimumTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("place-\(place.name)")
            }
        }
        .card()
    }

    private func alerts(_ place: Place) -> String {
        switch (place.notifiesArrival, place.notifiesDeparture) {
        case (true, true): t("place.alerts.both")
        case (true, false): t("place.alerts.arrival")
        case (false, true): t("place.alerts.departure")
        case (false, false): t("place.alerts.none")
        }
    }

    private func show(_ child: ChildProfile?, animated: Bool) {
        guard let child, let reading = model.lastReading(of: child.id) else { return }
        let target = MapCameraPosition.region(MKCoordinateRegion(center: reading.coordinate.location, latitudinalMeters: 1500, longitudinalMeters: 1500))
        if animated { withAnimation(Theme.Motion.smooth) { camera = target } } else { camera = target }
    }
}

extension Coordinate {
    var location: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: latitude, longitude: longitude) }
}

private struct MapAvatar: View {
    let child: ChildProfile
    let isFresh: Bool
    let isSelected: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if isFresh, !reduceMotion, !LaunchOptions.uiTesting {
                Circle().fill(child.tint.color.opacity(0.35)).frame(width: 46, height: 46)
                    .phaseAnimator([0.0, 1.0]) { view, phase in view.scaleEffect(1 + phase * 0.9).opacity(1 - phase) } animation: { $0 == 0 ? nil : .easeOut(duration: 1.6) }
            }
            Avatar(name: child.name, tint: child.tint, size: isSelected ? 46 : 36)
                .overlay(Circle().strokeBorder(.white, lineWidth: 3))
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        }
        .animation(Theme.Motion.spring, value: isSelected)
    }
}

/// Move the map to place the pin, drag the handle to stretch the radius.
struct PlaceEditor: View {
    @State var place: Place
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var camera: MapCameraPosition
    @State private var isStretching = false
    @State private var lastNotch = 0

    static let symbols = ["house.fill", "graduationcap.fill", "mappin", "figure.2.and.child.holdinghands", "sportscourt.fill", "figure.pool.swim", "music.note", "book.fill", "tree.fill"]

    init(place: Place) {
        _place = State(initialValue: place)
        let span = max(900, place.radius * 5)
        _camera = State(initialValue: .region(MKCoordinateRegion(center: place.coordinate.location, latitudinalMeters: span, longitudinalMeters: span)))
    }

    var body: some View {
        let exists = model.family.places[place.id] != nil
        NavigationStack {
            VStack(spacing: 0) {
                map.frame(minHeight: 240)
                Form {
                    Section {
                        TextField(t("place.name"), text: $place.name).accessibilityIdentifier("place-name")
                        VStack(alignment: .leading) {
                            Text(t("place.radius", Format.distance(place.radius)))
                            Slider(value: $place.radius, in: Place.radiusRange, step: 25) { Text(t("place.radius", "")) }.labelsHidden()
                                .accessibilityValue(Format.distance(place.radius))
                        }
                    }
                    Section {
                        Toggle(t("place.arrival"), isOn: $place.notifiesArrival)
                        Toggle(t("place.departure"), isOn: $place.notifiesDeparture)
                    }
                    Section(t("apps.icon")) {
                        SymbolPicker(symbols: Self.symbols, selection: $place.symbol, color: place.tint.color)
                        TintPicker(selection: $place.tint)
                    }
                    if exists { Section { ConfirmedDelete(t("common.delete"), question: t("place.delete.ask", place.name)) { model.delete(place); dismiss() }.accessibilityIdentifier("place-delete") } }
                }
                .formStyle(.grouped)
            }
            .navigationTitle(exists ? t("place.edit") : t("place.new"))
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(t("common.cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(t("common.save")) { model.save(place); Feedback.play(.success); dismiss() }
                        .disabled(place.name.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("place-save")
                }
            }
        }
        .sheetFrame(width: 560, height: 700)
    }

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera, interactionModes: isStretching ? [] : [.pan, .zoom]) {
                MapCircle(center: place.coordinate.location, radius: place.radius)
                    .foregroundStyle(place.tint.color.opacity(0.2)).stroke(place.tint.color, lineWidth: 2)
                Annotation("", coordinate: edge, anchor: .center) {
                    Image(systemName: "arrow.left.and.right")
                        .font(.caption.bold()).foregroundStyle(.white).padding(9)
                        .background(Color(hex: Palette.pair(for: place.tint).light), in: Circle())
                        .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                        .scaleEffect(isStretching ? 1.25 : 1)
                        .frame(width: 52, height: 52)
                        .contentShape(Circle())
                        .highPriorityGesture(DragGesture(minimumDistance: 0, coordinateSpace: .named("place-map"))
                            .onChanged { stretch(to: $0.location, proxy) }
                            .onEnded { _ in withAnimation(Theme.Motion.quick) { isStretching = false } })
                        .accessibilityHidden(true)
                }
            }
            .coordinateSpace(.named("place-map"))
            .mapStyle(.standard(pointsOfInterest: .excludingAll))
            .onMapCameraChange(frequency: .continuous) { context in
                guard !isStretching else { return }
                place.coordinate = Coordinate(context.region.center.latitude, context.region.center.longitude)
            }
            .overlay {
                Image(systemName: place.symbol).font(.headline).foregroundStyle(.white).padding(10)
                    .background(Color(hex: Palette.pair(for: place.tint).light).gradient, in: Circle())
                    .shadow(radius: 3, y: 2).allowsHitTesting(false).accessibilityHidden(true)
            }
            .overlay(alignment: .top) {
                Text(t("place.hint")).font(.caption.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 7)
                    .background(.regularMaterial, in: Capsule()).padding(Theme.Space.s).allowsHitTesting(false)
            }
        }
    }

    /// The point of the circle due east of its centre.
    private var edge: CLLocationCoordinate2D {
        let degrees = place.radius / (111_320 * max(0.01, cos(place.coordinate.latitude * .pi / 180)))
        return CLLocationCoordinate2D(latitude: place.coordinate.latitude, longitude: place.coordinate.longitude + degrees)
    }

    private func stretch(to point: CGPoint, _ proxy: MapProxy) {
        guard let location = proxy.convert(point, from: .named("place-map")) else { return }
        if !isStretching { withAnimation(Theme.Motion.quick) { isStretching = true } }
        let metres = place.coordinate.distance(to: Coordinate(location.latitude, location.longitude))
        place.radius = min(Place.radiusRange.upperBound, max(Place.radiusRange.lowerBound, (metres / 5).rounded() * 5))
        let notch = Int(place.radius / 25)
        if notch != lastNotch { lastNotch = notch; Feedback.haptic(.tap) }
    }
}
