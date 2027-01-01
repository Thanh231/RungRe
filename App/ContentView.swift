import MapKit
import SwiftUI

struct Place: Identifiable {
    let id = UUID()
    let name: String
    let address: String
    let point: GeoPoint
}

extension GeoPoint {
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lon) }
}

struct ContentView: View {
    @EnvironmentObject var model: NavModel
    @Environment(\.scenePhase) private var scenePhase
    @State private var camera: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var query = ""
    @State private var results: [Place] = []
    @FocusState private var searching: Bool

    var body: some View {
        map
            .safeAreaInset(edge: .top) { topPanel }
            .safeAreaInset(edge: .bottom) { bottomPanel }
            .onAppear { model.onAppear() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { model.onBackground() }
                if phase == .active { model.onForeground() }
            }
            .onChange(of: model.phase) { _, phase in
                let follow = phase == .navigating && !model.isDemo
                camera = follow ? .userLocation(followsHeading: true, fallback: .automatic) : .automatic
            }
            .alert("Rung Rẽ", isPresented: showMessage) {
                Button("Đóng", role: .cancel) {}
            } message: {
                Text(model.message ?? "")
            }
    }

    private var showMessage: Binding<Bool> {
        Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })
    }

    private var routeCoordinates: [CLLocationCoordinate2D] {
        model.route?.points.map { $0.coordinate } ?? []
    }

    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                UserAnnotation()
                if let d = model.destination {
                    Marker(model.destinationName, coordinate: d.coordinate)
                }
                if model.route != nil {
                    MapPolyline(coordinates: routeCoordinates)
                        .stroke(Color.blue, lineWidth: 7)
                }
                if model.isDemo, let p = model.here {
                    Annotation("Chạy thử", coordinate: p.coordinate) {
                        Circle().fill(Color.orange).frame(width: 20, height: 20)
                    }
                }
            }
            .onTapGesture { position in
                if searching {
                    searching = false
                } else if model.phase != .navigating, let c = proxy.convert(position, from: .local) {
                    model.choose(GeoPoint(lat: c.latitude, lon: c.longitude), name: "Điểm đã chọn")
                }
            }
        }
    }

    // MARK: - Phía trên

    @ViewBuilder private var topPanel: some View {
        if model.phase == .navigating {
            VStack(alignment: .leading, spacing: 4) {
                Text(model.nextDistance).font(.system(size: 44, weight: .bold))
                Text(model.nextText).font(.title2.bold())
                Text(model.remainingText).font(.body).opacity(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .foregroundStyle(Color.white)
            .background(Color.blue, in: RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal)
        } else {
            searchPanel
        }
    }

    private var searchPanel: some View {
        VStack(spacing: 0) {
            TextField("Tìm nơi đến, hoặc chạm vào bản đồ", text: $query)
                .focused($searching)
                .submitLabel(.search)
                .onSubmit { search() }
                .padding()
            ForEach(results) { place in
                Divider()
                Button {
                    results = []
                    query = place.name
                    searching = false
                    model.choose(place.point, name: place.name)
                } label: {
                    VStack(alignment: .leading) {
                        Text(place.name).font(.headline)
                        Text(place.address).font(.subheadline).foregroundStyle(Color.secondary).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal)
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .padding(.horizontal)
    }

    private func search() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let p = GeoPoint.parse(text) {
            results = []
            model.choose(p, name: text)
            return
        }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = text
        if let h = model.here {
            request.region = MKCoordinateRegion(center: h.coordinate, latitudinalMeters: 30_000, longitudinalMeters: 30_000)
        }
        Task {
            let response = try? await MKLocalSearch(request: request).start()
            let items = response?.mapItems ?? []
            results = items.prefix(5).map { item in
                let c = item.placemark.coordinate
                return Place(name: item.name ?? "Không tên", address: item.placemark.title ?? "",
                             point: GeoPoint(lat: c.latitude, lon: c.longitude))
            }
            if results.isEmpty { model.message = "Không tìm thấy. Thử tên khác hoặc chạm vào bản đồ." }
        }
    }

    // MARK: - Phía dưới

    private var bottomPanel: some View {
        VStack(spacing: 12) {
            switch model.phase {
            case .navigating:
                Button(role: .destructive) { model.stop() } label: { wide("Dừng") }
                    .buttonStyle(.borderedProminent)
            case .loading:
                ProgressView("Đang tìm đường")
            case .ready:
                modePicker
                Text(summary).font(.headline)
                Button { model.start(demo: false) } label: { wide("Bắt đầu") }
                    .buttonStyle(.borderedProminent)
                HStack {
                    Button { model.start(demo: true) } label: { wide("Chạy thử") }
                    Button { model.clear() } label: { wide("Xoá") }
                }
                .buttonStyle(.bordered)
            case .idle:
                modePicker
                Button { model.testWatch() } label: { wide("Thử rung đồng hồ") }
                    .buttonStyle(.bordered)
            }
            Text("Chỉ đường: © OpenStreetMap, Valhalla/FOSSGIS")
                .font(.caption2).foregroundStyle(Color.secondary)
        }
        .controlSize(.large)
        .padding()
        .frame(maxWidth: .infinity)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
        .padding(.horizontal)
    }

    private var modePicker: some View {
        Picker("Phương tiện", selection: $model.mode) {
            ForEach(TravelMode.allCases) { m in
                Text(m.label).tag(m)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: model.mode) { _, _ in model.loadRoute() }
    }

    private var summary: String {
        guard let r = model.route else { return "" }
        let minutes = max(1, Int((r.duration / 60).rounded()))
        return "\(NavigationEngine.distanceText(r.length)), khoảng \(minutes) phút"
    }

    private func wide(_ title: String) -> some View {
        Text(title).frame(maxWidth: .infinity)
    }
}
