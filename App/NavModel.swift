import Combine
import CoreLocation
import Foundation

@MainActor
final class NavModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    enum Phase { case idle, loading, ready, navigating }

    @Published var phase: Phase = .idle
    @Published var mode: TravelMode = .scooter
    @Published var destination: GeoPoint?
    @Published var destinationName = ""
    @Published var route: Route?
    @Published var here: GeoPoint?
    @Published var message: String?
    @Published var nextText = ""
    @Published var nextDistance = ""
    @Published var remainingText = ""
    @Published var isDemo = false

    private let manager = CLLocationManager()
    private var engine: NavigationEngine?
    private var heading: Double?
    private var rerouting = false
    private var lostNotified = false
    private var demoTask: Task<Void, Never>?
    /// Tăng lên mỗi khi đổi điểm đến hoặc dừng, để bỏ kết quả tìm đường đã cũ.
    private var session = 0

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .otherNavigation
        manager.pausesLocationUpdatesAutomatically = false
        Notifier.shared.setUp()
    }

    func onAppear() {
        manager.requestWhenInUseAuthorization()
        manager.startUpdatingLocation()
        Task {
            let ok = await Notifier.shared.requestPermission()
            if !ok { message = "Hãy bật Thông báo cho app trong Cài đặt, nếu không đồng hồ sẽ không rung." }
        }
    }

    /// Tắt GPS khi rời app mà không dẫn đường, cho đỡ tốn pin.
    func onBackground() {
        if phase != .navigating { manager.stopUpdatingLocation() }
    }

    func onForeground() {
        manager.startUpdatingLocation()
    }

    func testWatch() {
        Notifier.shared.send(title: "200 m: Rẽ phải", body: "Thử đồng hồ: bạn thấy dòng này là được", after: 8)
        message = "Khoá màn hình iPhone ngay. Sau 8 giây đồng hồ phải rung."
    }

    // MARK: - Tìm đường

    func choose(_ point: GeoPoint, name: String) {
        guard phase != .navigating else { return }
        destination = point
        destinationName = name
        loadRoute()
    }

    func loadRoute() {
        guard phase != .navigating, let to = destination else { return }
        guard let from = here else {
            message = "Chưa có vị trí GPS. Kiểm tra quyền Vị trí rồi thử lại."
            return
        }
        session += 1
        let current = session
        let mode = self.mode
        phase = .loading
        route = nil
        Task {
            do {
                let r = try await RouteService.fetch(from: from, to: to, mode: mode, heading: nil)
                guard current == session else { return }
                route = r
                phase = .ready
            } catch {
                guard current == session else { return }
                phase = .idle
                message = error.localizedDescription
            }
        }
    }

    func clear() {
        session += 1
        destination = nil
        destinationName = ""
        route = nil
        phase = .idle
    }

    // MARK: - Dẫn đường

    func start(demo: Bool) {
        guard phase == .ready, let r = route else { return }
        isDemo = demo
        lostNotified = false
        engine = NavigationEngine(route: r)
        phase = .navigating
        // GPS phải chạy nền thì app mới báo được khi màn hình khoá, kể cả lúc chạy thử.
        manager.allowsBackgroundLocationUpdates = true
        manager.showsBackgroundLocationIndicator = true
        manager.startUpdatingLocation()
        refreshText()
        if demo { runDemo(r) }
    }

    func stop() {
        session += 1
        demoTask?.cancel()
        demoTask = nil
        engine = nil
        isDemo = false
        rerouting = false
        manager.allowsBackgroundLocationUpdates = false
        phase = route == nil ? .idle : .ready
    }

    private func runDemo(_ r: Route) {
        let speed = mode.demoSpeed
        demoTask = Task {
            var d = 0.0
            while !Task.isCancelled && d <= r.length + speed {
                let p = r.point(at: d)
                handle(Fix(point: p, accuracy: 5, speed: speed, time: Date().timeIntervalSince1970))
                d += speed
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func handle(_ fix: Fix) {
        guard phase == .navigating, engine != nil else { return }
        here = fix.point
        let events = engine!.update(fix)
        refreshText()
        for event in events {
            switch event {
            case .alert(let a):
                Notifier.shared.send(title: a.title, body: a.body)
            case .arrived:
                Notifier.shared.send(title: "Đã đến nơi", body: destinationName)
                message = "Đã đến nơi."
                stop()
            case .offRoute:
                reroute(from: fix.point)
            }
        }
    }

    private func reroute(from point: GeoPoint) {
        guard !isDemo, !rerouting, let to = destination else { return }
        rerouting = true
        let current = session
        let mode = self.mode
        let heading = self.heading
        if !lostNotified {
            lostNotified = true
            Notifier.shared.send(title: "Lệch tuyến", body: "Đang tìm đường lại")
        }
        Task {
            let r = try? await RouteService.fetch(from: point, to: to, mode: mode, heading: heading)
            guard current == session, phase == .navigating else { return }
            rerouting = false
            // Nếu mất mạng, engine sẽ yêu cầu tìm lại sau 15 giây.
            guard let r else { return }
            lostNotified = false
            route = r
            engine = NavigationEngine(route: r)
            refreshText()
        }
    }

    private func refreshText() {
        guard let e = engine else { return }
        nextText = e.next?.text ?? "Đi tiếp"
        nextDistance = NavigationEngine.distanceText(e.distanceToNext)
        remainingText = "Còn \(NavigationEngine.distanceText(e.remaining))"
    }

    // MARK: - GPS

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let l = locations.last else { return }
        let fix = Fix(point: GeoPoint(lat: l.coordinate.latitude, lon: l.coordinate.longitude),
                      accuracy: l.horizontalAccuracy, speed: l.speed,
                      time: l.timestamp.timeIntervalSince1970)
        let course = (l.course >= 0 && l.speed > 2) ? l.course : nil
        Task { @MainActor in
            guard !self.isDemo, fix.accuracy >= 0 else { return }
            self.here = fix.point
            self.heading = course
            self.handle(fix)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if status == .denied || status == .restricted {
                self.message = "Hãy bật quyền Vị trí cho app trong Cài đặt."
            }
        }
    }
}
