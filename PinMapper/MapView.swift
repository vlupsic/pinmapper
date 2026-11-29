import SwiftUI
import MapKit

// MARK: - Loading State

enum BoschLoadState {
    case idle
    case loading
    case loaded(Int)
    case error(String)
}

// MARK: - Map View Model

class MapViewModel: ObservableObject {
    // User-placed pins
    @Published var pins: [MapPin] = []
    @Published var selectedPin: MapPin? = nil
    @Published var isAddingPin = false
    @Published var selectedPinColor: PinColor = .red
    @Published var newPinTitle = ""
    @Published var showPinEditor = false
    @Published var pendingCoordinate: CLLocationCoordinate2D? = nil

    // Bosch locations from Overpass
    @Published var boschLocations: [BoschLocation] = []
    @Published var selectedBoschLocation: BoschLocation? = nil
    @Published var boschLoadState: BoschLoadState = .idle
    @Published var showBoschOnly = false

    func addPin(at coordinate: CLLocationCoordinate2D, title: String, color: PinColor) {
        let pin = MapPin(coordinate: coordinate,
                        title: title.isEmpty ? "Pin \(pins.count + 1)" : title,
                        color: color)
        pins.append(pin)
    }

    func deletePin(_ pin: MapPin) {
        pins.removeAll { $0.id == pin.id }
        if selectedPin?.id == pin.id { selectedPin = nil }
    }

    func updatePin(_ pin: MapPin, title: String, color: PinColor) {
        if let idx = pins.firstIndex(where: { $0.id == pin.id }) {
            pins[idx] = MapPin(coordinate: pin.coordinate, title: title, color: color)
        }
    }

    @MainActor
    func loadBoschLocations(for country: Country) async {
        guard !country.isoCode.isEmpty else {
            boschLoadState = .error("No ISO code for \(country.name)")
            return
        }
        boschLoadState = .loading
        do {
            let results = try await OverpassService.shared.fetchBoschLocations(countryCode: country.isoCode)
            boschLocations = results
            boschLoadState = .loaded(results.count)
        } catch {
            boschLoadState = .error(error.localizedDescription)
        }
    }
}

// MARK: - Map View

struct MapView: View {
    let country: Country
    @StateObject private var vm = MapViewModel()
    @State private var region: MKCoordinateRegion
    @State private var showPinList = false
    @Environment(\.dismiss) private var dismiss

    init(country: Country) {
        self.country = country
        _region = State(initialValue: country.region)
    }

    var body: some View {
        ZStack(alignment: .top) {
            // Map
            TappableMapView(
                region: $region,
                pins: vm.pins,
                boschLocations: vm.boschLocations,
                isAddingPin: vm.isAddingPin
            ) { coordinate in
                if vm.isAddingPin {
                    vm.pendingCoordinate = coordinate
                    vm.newPinTitle = ""
                    vm.showPinEditor = true
                }
            } onPinTap: { pin in
                vm.selectedPin = pin
            } onBoschTap: { location in
                vm.selectedBoschLocation = location
            }
            .ignoresSafeArea()

            // Top bar + banners
            VStack(spacing: 0) {
                TopBar(country: country,
                       pinCount: vm.pins.count,
                       boschCount: vm.boschLocations.count,
                       loadState: vm.boschLoadState,
                       showPinList: $showPinList) {
                    dismiss()
                }

                if vm.isAddingPin {
                    AddingPinBanner()
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }

            // Bottom controls
            VStack {
                Spacer()
                BottomControls(vm: vm)
            }
        }
        .navigationBarHidden(true)
        .task { await vm.loadBoschLocations(for: country) }
        // User-pin editor
        .sheet(isPresented: $vm.showPinEditor) {
            PinEditorSheet(vm: vm)
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        // User-pin detail
        .sheet(isPresented: Binding(
            get: { vm.selectedPin != nil },
            set: { if !$0 { vm.selectedPin = nil } }
        )) {
            if let pin = vm.selectedPin {
                PinDetailSheet(pin: pin, vm: vm)
                    .presentationDetents([.fraction(0.38)])
                    .presentationDragIndicator(.visible)
            }
        }
        // Bosch location detail
        .sheet(isPresented: Binding(
            get: { vm.selectedBoschLocation != nil },
            set: { if !$0 { vm.selectedBoschLocation = nil } }
        )) {
            if let loc = vm.selectedBoschLocation {
                BoschDetailSheet(location: loc)
                    .presentationDetents([.fraction(0.45)])
                    .presentationDragIndicator(.visible)
            }
        }
        // Pin list
        .sheet(isPresented: $showPinList) {
            PinListSheet(vm: vm, onSelect: { pin in
                region = MKCoordinateRegion(
                    center: pin.coordinate,
                    span: MKCoordinateSpan(latitudeDelta: 1.5, longitudeDelta: 1.5)
                )
                showPinList = false
            })
        }
    }
}

// MARK: - Tappable Map (UIKit Bridge)

struct TappableMapView: UIViewRepresentable {
    @Binding var region: MKCoordinateRegion
    var pins: [MapPin]
    var boschLocations: [BoschLocation]
    var isAddingPin: Bool
    var onTap: (CLLocationCoordinate2D) -> Void
    var onPinTap: (MapPin) -> Void
    var onBoschTap: (BoschLocation) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.setRegion(region, animated: false)
        map.showsUserLocation = false
        map.mapType = .standard

        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleTap(_:)))
        tap.delegate = context.coordinator
        map.addGestureRecognizer(tap)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        context.coordinator.parent = self

        // Region
        let diff = abs(map.region.center.latitude - region.center.latitude) +
                   abs(map.region.center.longitude - region.center.longitude)
        if diff > 0.001 {
            map.setRegion(region, animated: true)
        }

        // --- Sync user pins ---
        let existingPins = map.annotations.compactMap { $0 as? PinAnnotation }
        let existingPinIDs = Set(existingPins.map { $0.pinID })
        let currentPinIDs = Set(pins.map { $0.id })
        map.removeAnnotations(existingPins.filter { !currentPinIDs.contains($0.pinID) })
        let newPinAnnotations = pins
            .filter { !existingPinIDs.contains($0.id) }
            .map { PinAnnotation(pin: $0) }
        map.addAnnotations(newPinAnnotations)

        // --- Sync Bosch annotations ---
        let existingBosch = map.annotations.compactMap { $0 as? BoschAnnotation }
        let existingBoschIDs = Set(existingBosch.map { $0.locationID })
        let currentBoschIDs = Set(boschLocations.map { $0.id })
        map.removeAnnotations(existingBosch.filter { !currentBoschIDs.contains($0.locationID) })
        let newBoschAnnotations = boschLocations
            .filter { !existingBoschIDs.contains($0.id) }
            .map { BoschAnnotation(location: $0) }
        map.addAnnotations(newBoschAnnotations)
    }

    class Coordinator: NSObject, MKMapViewDelegate, UIGestureRecognizerDelegate {
        var parent: TappableMapView

        init(_ parent: TappableMapView) { self.parent = parent }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let map = gesture.view as? MKMapView else { return }
            let point = gesture.location(in: map)
            let coord = map.convert(point, toCoordinateFrom: map)
            parent.onTap(coord)
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            !(touch.view is MKAnnotationView)
        }

        // MARK: viewFor annotation
        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let bosch = annotation as? BoschAnnotation {
                let id = "bosch"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id) as? MKMarkerAnnotationView
                           ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: id)
                view.annotation = annotation
                view.markerTintColor = UIColor(red: 0.82, green: 0.06, blue: 0.06, alpha: 1) // Bosch red
                view.glyphImage = UIImage(systemName: bosch.locationType.systemImage)
                view.titleVisibility = .adaptive
                view.subtitleVisibility = .hidden
                view.canShowCallout = false
                view.displayPriority = .required
                return view
            }

            if let pin = annotation as? PinAnnotation {
                let id = "userpin"
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: id) as? MKMarkerAnnotationView
                           ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: id)
                view.annotation = annotation
                view.markerTintColor = UIColor(pin.pinColor.color)
                view.glyphImage = UIImage(systemName: "mappin")
                view.titleVisibility = .visible
                view.canShowCallout = false
                view.isDraggable = true
                view.displayPriority = .defaultHigh
                return view
            }
            return nil
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            if let ann = view.annotation as? PinAnnotation,
               let pin = parent.pins.first(where: { $0.id == ann.pinID }) {
                parent.onPinTap(pin)
            }
            if let ann = view.annotation as? BoschAnnotation,
               let loc = parent.boschLocations.first(where: { $0.id == ann.locationID }) {
                parent.onBoschTap(loc)
            }
            mapView.deselectAnnotation(view.annotation, animated: false)
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            DispatchQueue.main.async { self.parent.region = mapView.region }
        }
    }
}

// MARK: - Annotations

class PinAnnotation: NSObject, MKAnnotation {
    let pinID: UUID
    let pinColor: PinColor
    var coordinate: CLLocationCoordinate2D
    var title: String?

    init(pin: MapPin) {
        pinID = pin.id
        pinColor = pin.color
        coordinate = pin.coordinate
        title = pin.title
    }
}

class BoschAnnotation: NSObject, MKAnnotation {
    let locationID: Int
    let locationType: BoschLocationType
    var coordinate: CLLocationCoordinate2D
    var title: String?

    init(location: BoschLocation) {
        locationID = location.id
        locationType = location.type
        coordinate = location.coordinate
        title = location.name
    }
}

// MARK: - Top Bar

struct TopBar: View {
    let country: Country
    let pinCount: Int
    let boschCount: Int
    let loadState: BoschLoadState
    @Binding var showPinList: Bool
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.primary)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial)
                    .clipShape(Circle())
            }

            HStack(spacing: 8) {
                Text(country.flag).font(.system(size: 20))
                Text(country.name).font(.system(size: 16, weight: .semibold))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())

            Spacer()

            // Bosch status badge
            BoschStatusBadge(state: loadState, count: boschCount)

            // User pin list button
            if pinCount > 0 {
                Button(action: { showPinList = true }) {
                    HStack(spacing: 5) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 13))
                        Text("\(pinCount)")
                            .font(.system(size: 14, weight: .bold))
                    }
                    .foregroundColor(.white)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background(Color(hex: "#1a6eff"))
                    .clipShape(Capsule())
                }
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 56)
        .padding(.bottom, 12)
        .animation(.spring(response: 0.3), value: pinCount)
    }
}

// MARK: - Bosch Status Badge

struct BoschStatusBadge: View {
    let state: BoschLoadState
    let count: Int

    var body: some View {
        Group {
            switch state {
            case .idle:
                EmptyView()

            case .loading:
                HStack(spacing: 6) {
                    ProgressView()
                        .scaleEffect(0.75)
                        .tint(.white)
                    Text("Loading Bosch…")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.white)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color(hex: "#d01010"))
                .clipShape(Capsule())
                .transition(.opacity)

            case .loaded(let n):
                HStack(spacing: 5) {
                    Circle()
                        .fill(Color(hex: "#d01010"))
                        .frame(width: 8, height: 8)
                    Text("\(n) Bosch")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .transition(.scale.combined(with: .opacity))

            case .error:
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.orange)
                    Text("OSM unavailable")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.primary)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.4), value: "\(state)")
    }
}

extension BoschLoadState: Equatable {
    static func == (lhs: BoschLoadState, rhs: BoschLoadState) -> Bool {
        switch (lhs, rhs) {
        case (.idle, .idle), (.loading, .loading): return true
        case (.loaded(let a), .loaded(let b)): return a == b
        case (.error(let a), .error(let b)): return a == b
        default: return false
        }
    }
}

// MARK: - Adding Pin Banner

struct AddingPinBanner: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "hand.tap.fill")
                .foregroundColor(Color(hex: "#1a6eff"))
            Text("Tap anywhere on the map to place a pin")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 20)
        .padding(.bottom, 6)
    }
}

// MARK: - Bottom Controls

struct BottomControls: View {
    @ObservedObject var vm: MapViewModel

    var body: some View {
        HStack(spacing: 14) {
            Spacer()

            if vm.isAddingPin {
                HStack(spacing: 8) {
                    ForEach(PinColor.allCases, id: \.self) { color in
                        Circle()
                            .fill(color.color)
                            .frame(width: vm.selectedPinColor == color ? 30 : 22,
                                   height: vm.selectedPinColor == color ? 30 : 22)
                            .overlay(Circle().stroke(Color.white, lineWidth: vm.selectedPinColor == color ? 2.5 : 0))
                            .shadow(color: color.color.opacity(0.4), radius: 4)
                            .onTapGesture { withAnimation { vm.selectedPinColor = color } }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .clipShape(Capsule())
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }

            Button(action: {
                withAnimation(.spring(response: 0.35)) { vm.isAddingPin.toggle() }
            }) {
                HStack(spacing: 8) {
                    Image(systemName: vm.isAddingPin ? "xmark" : "mappin.and.ellipse")
                        .font(.system(size: 16, weight: .semibold))
                    Text(vm.isAddingPin ? "Cancel" : "Add Pin")
                        .font(.system(size: 16, weight: .semibold))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 14)
                .background(
                    vm.isAddingPin
                        ? Color.gray
                        : LinearGradient(colors: [Color(hex: "#1a6eff"), Color(hex: "#6e3bff")],
                                         startPoint: .leading, endPoint: .trailing)
                )
                .clipShape(Capsule())
                .shadow(color: vm.isAddingPin ? .clear : Color(hex: "#1a6eff").opacity(0.4),
                        radius: 10, x: 0, y: 5)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 36)
        .animation(.spring(response: 0.35), value: vm.isAddingPin)
    }
}

// MARK: - Bosch Detail Sheet

struct BoschDetailSheet: View {
    let location: BoschLocation
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header
                    HStack(spacing: 14) {
                        ZStack {
                            Circle()
                                .fill(Color(hex: "#d01010").opacity(0.12))
                                .frame(width: 52, height: 52)
                            Image(systemName: location.type.systemImage)
                                .font(.system(size: 22))
                                .foregroundColor(Color(hex: "#d01010"))
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(location.name)
                                .font(.system(size: 17, weight: .semibold))
                            Text(location.type.rawValue)
                                .font(.system(size: 13))
                                .foregroundColor(Color(hex: "#d01010"))
                        }
                        Spacer()
                    }

                    Divider()

                    // Info rows
                    VStack(spacing: 14) {
                        InfoRow(icon: "location.fill",
                                label: "Coordinates",
                                value: String(format: "%.5f°, %.5f°",
                                              location.coordinate.latitude,
                                              location.coordinate.longitude))

                        if let addr = location.address {
                            InfoRow(icon: "mappin.and.ellipse", label: "Address", value: addr)
                        }
                        if let phone = location.phone {
                            InfoRow(icon: "phone.fill", label: "Phone", value: phone)
                        }
                        if let hours = location.openingHours {
                            InfoRow(icon: "clock.fill", label: "Hours", value: hours)
                        }
                        if let web = location.website {
                            InfoRow(icon: "globe", label: "Website", value: web)
                        }
                    }

                    // OSM attribution
                    Text("Data from OpenStreetMap contributors")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 6)
                }
                .padding(20)
            }
            .navigationTitle("Bosch Location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
    }
}

struct InfoRow: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(.secondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                Text(value)
                    .font(.system(size: 14))
                    .foregroundColor(.primary)
            }
        }
    }
}

// MARK: - Pin Editor Sheet

struct PinEditorSheet: View {
    @ObservedObject var vm: MapViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Pin Name")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    TextField("e.g. Eiffel Tower", text: $vm.newPinTitle)
                        .font(.system(size: 16))
                        .padding(12)
                        .background(Color(uiColor: UIColor.secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                VStack(alignment: .leading, spacing: 12) {
                    Text("Pin Color")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(.secondary)
                    HStack(spacing: 12) {
                        ForEach(PinColor.allCases, id: \.self) { color in
                            VStack(spacing: 6) {
                                Circle()
                                    .fill(color.color)
                                    .frame(width: 40, height: 40)
                                    .overlay(Circle().stroke(Color.white, lineWidth: vm.selectedPinColor == color ? 3 : 0))
                                    .shadow(color: color.color.opacity(0.4), radius: 6)
                                    .scaleEffect(vm.selectedPinColor == color ? 1.15 : 1.0)
                                    .onTapGesture {
                                        withAnimation(.spring(response: 0.3)) { vm.selectedPinColor = color }
                                    }
                                Text(color.rawValue)
                                    .font(.system(size: 10))
                                    .foregroundColor(vm.selectedPinColor == color ? .primary : .secondary)
                            }
                        }
                        Spacer()
                    }
                }

                Spacer()

                Button(action: {
                    if let coord = vm.pendingCoordinate {
                        vm.addPin(at: coord, title: vm.newPinTitle, color: vm.selectedPinColor)
                        vm.isAddingPin = false
                    }
                    dismiss()
                }) {
                    Text("Place Pin")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(LinearGradient(colors: [Color(hex: "#1a6eff"), Color(hex: "#6e3bff")],
                                                   startPoint: .leading, endPoint: .trailing))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(20)
            .navigationTitle("New Pin")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Pin Detail Sheet

struct PinDetailSheet: View {
    let pin: MapPin
    @ObservedObject var vm: MapViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var editTitle: String
    @State private var editColor: PinColor
    @State private var isEditing = false

    init(pin: MapPin, vm: MapViewModel) {
        self.pin = pin
        self.vm = vm
        _editTitle = State(initialValue: pin.title)
        _editColor = State(initialValue: pin.color)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Circle()
                    .fill(editColor.color.opacity(0.15))
                    .frame(width: 56, height: 56)
                    .overlay(
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 30))
                            .foregroundColor(editColor.color)
                    )

                if isEditing {
                    VStack(spacing: 14) {
                        TextField("Pin name", text: $editTitle)
                            .font(.system(size: 16))
                            .multilineTextAlignment(.center)
                            .padding(10)
                            .background(Color(uiColor: UIColor.secondarySystemGroupedBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .padding(.horizontal, 30)

                        HStack(spacing: 14) {
                            ForEach(PinColor.allCases, id: \.self) { color in
                                Circle()
                                    .fill(color.color)
                                    .frame(width: editColor == color ? 34 : 26,
                                           height: editColor == color ? 34 : 26)
                                    .overlay(Circle().stroke(Color.white, lineWidth: editColor == color ? 2 : 0))
                                    .shadow(color: color.color.opacity(0.3), radius: 4)
                                    .onTapGesture { withAnimation { editColor = color } }
                            }
                        }
                    }
                } else {
                    Text(pin.title)
                        .font(.system(size: 20, weight: .semibold))
                    Text(String(format: "%.4f°, %.4f°", pin.coordinate.latitude, pin.coordinate.longitude))
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(.secondary)
                }

                Spacer()

                HStack(spacing: 12) {
                    if isEditing {
                        Button(action: {
                            vm.updatePin(pin, title: editTitle, color: editColor)
                            vm.selectedPin = nil
                            dismiss()
                        }) {
                            Text("Save")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color(hex: "#1a6eff"))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    } else {
                        Button(action: { isEditing = true }) {
                            Label("Edit", systemImage: "pencil")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(Color(hex: "#1a6eff"))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color(hex: "#1a6eff").opacity(0.1))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        Button(action: {
                            vm.deletePin(pin)
                            vm.selectedPin = nil
                            dismiss()
                        }) {
                            Label("Delete", systemImage: "trash")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundColor(.red)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(Color.red.opacity(0.1))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }
            }
            .padding(20)
            .navigationTitle("Pin Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { vm.selectedPin = nil; dismiss() }
                }
            }
        }
    }
}

// MARK: - Pin List Sheet

struct PinListSheet: View {
    @ObservedObject var vm: MapViewModel
    let onSelect: (MapPin) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if vm.pins.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "mappin.slash")
                            .font(.system(size: 48))
                            .foregroundColor(.secondary)
                        Text("No pins yet")
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.secondary)
                        Text("Tap "Add Pin" on the map to place your first pin.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(vm.pins) { pin in
                            Button(action: { onSelect(pin) }) {
                                HStack(spacing: 14) {
                                    Image(systemName: "mappin.circle.fill")
                                        .foregroundColor(pin.color.color)
                                        .font(.system(size: 22))
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(pin.title)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundColor(.primary)
                                        Text(String(format: "%.4f°N, %.4f°E",
                                                    pin.coordinate.latitude, pin.coordinate.longitude))
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundColor(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "location.fill")
                                        .font(.system(size: 13))
                                        .foregroundColor(.secondary)
                                }
                            }
                        }
                        .onDelete { indexSet in
                            indexSet.forEach { vm.deletePin(vm.pins[$0]) }
                        }
                    }
                }
            }
            .navigationTitle("Your Pins (\(vm.pins.count))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                if !vm.pins.isEmpty {
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Clear All") {
                            vm.pins.removeAll()
                            dismiss()
                        }
                        .foregroundColor(.red)
                    }
                }
            }
        }
    }
}
