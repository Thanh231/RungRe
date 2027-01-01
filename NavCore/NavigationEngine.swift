import Foundation

struct Fix {
    var point: GeoPoint
    /// Sai số GPS (mét).
    var accuracy: Double
    /// Tốc độ (m/s), âm nếu không biết.
    var speed: Double
    /// Giây.
    var time: Double
}

struct Alert: Equatable {
    var title: String
    var body: String
}

enum NavEvent: Equatable {
    case alert(Alert)
    case offRoute
    case arrived
}

/// Nhận từng vị trí GPS, quyết định khi nào cần rung đồng hồ.
/// Mỗi chỗ rẽ báo hai lần: báo sớm và báo "ngay".
struct NavigationEngine {
    let route: Route
    private(set) var along = 0.0
    private(set) var next: Maneuver?
    private(set) var distanceToNext = 0.0
    private(set) var finished = false

    private let steps: [Maneuver]
    private var hasPosition = false
    private var furthest = 0.0
    private var earlyDone: Set<Int> = []
    private var nowDone: Set<Int> = []
    private var straightDone: Set<Int> = []
    private var badFixes = 0
    private var lastTime = 0.0
    private var lastOffRoute = -Double.infinity

    init(route: Route) {
        self.route = route
        self.steps = route.maneuvers.filter { $0.text != nil }
        self.next = steps.first
        self.distanceToNext = steps.first?.at ?? 0
    }

    var remaining: Double { max(0, route.length - along) }

    mutating func update(_ fix: Fix) -> [NavEvent] {
        guard !finished, fix.accuracy >= 0, fix.accuracy <= 65 else { return [] }
        let limit = max(40, fix.accuracy * 1.5)

        // Ưu tiên đoạn gần vị trí trước đó, để không nhảy nhầm khi tuyến đi qua cùng chỗ hai lần.
        let window = hasPosition ? (along - 150)...(along + 400) : 0...500
        let elapsed = min(3, max(0, fix.time - lastTime))
        lastTime = fix.time
        let expected = hasPosition ? along + max(0, fix.speed) * elapsed : 0
        var found = route.project(fix.point, within: window, expected: expected)
        if found == nil || found!.offset > limit { found = route.project(fix.point) }
        guard let pos = found else { return [] }

        let wrongWay = hasPosition && pos.offset <= limit && pos.along < furthest - 80
        if pos.offset > limit || wrongWay {
            badFixes += 1
            if badFixes >= 3, fix.time - lastOffRoute >= 15 {
                lastOffRoute = fix.time
                return [.offRoute]
            }
            return []
        }
        badFixes = 0
        hasPosition = true
        along = pos.along
        furthest = max(furthest, along)

        if remaining < 30 {
            finished = true
            next = nil
            distanceToNext = 0
            return [.arrived]
        }

        guard let i = steps.firstIndex(where: { $0.at > along + 3 }) else {
            next = nil
            distanceToNext = remaining
            return []
        }
        let step = steps[i]
        let gap = step.at - along
        next = step
        distanceToNext = gap

        // Đi càng nhanh thì báo càng sớm. Cộng thêm vài giây vì thông báo sang đồng hồ bị trễ.
        let v = max(0, fix.speed)
        let early = min(500, max(200, v * 25))
        let now = min(100, max(30, v * 6))

        if gap <= now {
            guard !step.isDestination, nowDone.insert(i).inserted else { return [] }
            earlyDone.insert(i)
            return [.alert(Alert(title: "\(step.text!) ngay", body: detail(i)))]
        }
        if gap <= early {
            guard !earlyDone.contains(i) else { return [] }
            // Sắp tới mức "ngay" rồi thì bỏ báo sớm, tránh rung hai lần liền.
            if gap <= now + 40 && !step.isDestination { return [] }
            earlyDone.insert(i)
            return [.alert(Alert(title: "\(Self.distanceText(gap)): \(step.text!)", body: detail(i)))]
        }
        if gap >= 1000, straightDone.insert(i).inserted {
            return [.alert(Alert(title: "Đi thẳng \(Self.distanceText(gap))",
                                 body: "Sau đó: \(step.text!)"))]
        }
        return []
    }

    private func detail(_ i: Int) -> String {
        let step = steps[i]
        var parts: [String] = []
        if let s = step.street, !step.isDestination { parts.append("Vào \(s)") }
        if i + 1 < steps.count {
            let after = steps[i + 1]
            let gap = after.at - step.at
            if gap <= 80 { parts.append("rồi \(Self.lowerFirst(after.text!)) sau \(Self.distanceText(gap))") }
        }
        return parts.isEmpty ? "Còn \(Self.distanceText(remaining))" : parts.joined(separator: ", ")
    }

    private static func lowerFirst(_ s: String) -> String {
        s.prefix(1).lowercased() + s.dropFirst()
    }

    static func distanceText(_ m: Double) -> String {
        if m >= 950 {
            let tenths = Int((m / 100).rounded())
            if tenths >= 100 || tenths % 10 == 0 { return "\(Int((m / 1000).rounded())) km" }
            return "\(tenths / 10),\(tenths % 10) km"
        }
        let step = m < 100 ? 10.0 : 50.0
        return "\(max(10, Int((m / step).rounded() * step))) m"
    }
}
