import Foundation

struct Maneuver {
    /// Mã loại chỉ dẫn của Valhalla.
    var type: Int
    /// Vị trí tính bằng mét dọc theo tuyến.
    var at: Double
    var street: String?
    var roundaboutExit: Int?

    var isDestination: Bool { (4...6).contains(type) }

    /// Câu lệnh tiếng Việt; nil nghĩa là không cần báo (đi thẳng, xuất phát...).
    var text: String? {
        switch type {
        case 4: return "Đến nơi"
        case 5: return "Đến nơi, bên phải"
        case 6: return "Đến nơi, bên trái"
        case 9: return "Chếch phải"
        case 10: return "Rẽ phải"
        case 11: return "Rẽ gắt phải"
        case 12, 13: return "Quay đầu"
        case 14: return "Rẽ gắt trái"
        case 15: return "Rẽ trái"
        case 16: return "Chếch trái"
        case 17: return "Đi thẳng vào đường nhánh"
        case 18: return "Vào nhánh phải"
        case 19: return "Vào nhánh trái"
        case 20: return "Ra lối bên phải"
        case 21: return "Ra lối bên trái"
        case 23: return "Giữ bên phải"
        case 24: return "Giữ bên trái"
        case 25: return "Nhập làn"
        case 37: return "Nhập làn phải"
        case 38: return "Nhập làn trái"
        case 26:
            if let n = roundaboutExit, n > 0 { return "Vòng xoay, ra lối thứ \(n)" }
            return "Vào vòng xoay"
        case 28: return "Lên phà"
        case 29: return "Xuống phà"
        default: return nil
        }
    }
}

struct Route {
    let points: [GeoPoint]
    /// Khoảng cách cộng dồn tới từng điểm.
    let cumulative: [Double]
    let maneuvers: [Maneuver]
    let duration: Double
    var length: Double { cumulative.last ?? 0 }

    struct Position {
        var along: Double
        var offset: Double
    }

    init?(points: [GeoPoint], duration: Double, maneuvers build: ([Double]) -> [Maneuver]) {
        guard points.count >= 2 else { return nil }
        var total = 0.0
        var sums = [0.0]
        for i in 1..<points.count {
            total += points[i - 1].distance(to: points[i])
            sums.append(total)
        }
        self.points = points
        self.cumulative = sums
        self.duration = duration
        self.maneuvers = build(sums)
    }

    /// Chiếu một vị trí lên tuyến, có thể giới hạn trong một đoạn (mét).
    /// `expected` là mét dự kiến đang ở, để chọn đúng chiều khi tuyến đi qua một đường hai lần.
    func project(_ p: GeoPoint, within range: ClosedRange<Double>? = nil, expected: Double? = nil) -> Position? {
        var best: Position?
        var bestCost = Double.infinity
        let kx = cos(p.lat * .pi / 180) * 111_320
        let ky = 110_574.0
        for i in 1..<points.count {
            let start = cumulative[i - 1]
            let end = cumulative[i]
            if let r = range, end < r.lowerBound || start > r.upperBound { continue }
            let ax = (points[i - 1].lon - p.lon) * kx
            let ay = (points[i - 1].lat - p.lat) * ky
            let dx = (points[i].lon - points[i - 1].lon) * kx
            let dy = (points[i].lat - points[i - 1].lat) * ky
            let len2 = dx * dx + dy * dy
            var t = len2 > 0 ? -(ax * dx + ay * dy) / len2 : 0
            t = min(1, max(0, t))
            if let r = range, end > start {
                t = min((r.upperBound - start) / (end - start), max((r.lowerBound - start) / (end - start), t))
                t = min(1, max(0, t))
            }
            let x = ax + t * dx
            let y = ay + t * dy
            let off = sqrt(x * x + y * y)
            let along = start + t * (end - start)
            let cost = off + (expected.map { abs(along - $0) * 0.05 } ?? 0)
            if cost < bestCost {
                bestCost = cost
                best = Position(along: along, offset: off)
            }
        }
        return best
    }

    /// Điểm nằm trên tuyến ở mét thứ `along` (dùng cho chế độ chạy thử).
    func point(at along: Double) -> GeoPoint {
        if along <= 0 { return points[0] }
        for i in 1..<points.count where cumulative[i] >= along {
            let seg = cumulative[i] - cumulative[i - 1]
            let t = seg > 0 ? (along - cumulative[i - 1]) / seg : 0
            let a = points[i - 1]
            let b = points[i]
            return GeoPoint(lat: a.lat + (b.lat - a.lat) * t, lon: a.lon + (b.lon - a.lon) * t)
        }
        return points[points.count - 1]
    }
}

/// Phản hồi của máy chủ Valhalla.
struct ValhallaResponse: Decodable {
    struct Trip: Decodable { var legs: [Leg] }
    struct Leg: Decodable {
        var shape: String
        var maneuvers: [Step]
        var summary: Summary
    }
    struct Summary: Decodable { var time: Double }
    struct Step: Decodable {
        var type: Int
        var begin_shape_index: Int
        var street_names: [String]?
        var begin_street_names: [String]?
        var roundabout_exit_count: Int?
    }
    var trip: Trip

    static func route(from data: Data) throws -> Route? {
        let response = try JSONDecoder().decode(ValhallaResponse.self, from: data)
        guard let leg = response.trip.legs.first else { return nil }
        return Route(points: Polyline.decode(leg.shape), duration: leg.summary.time) { sums in
            leg.maneuvers.map { s in
                let i = min(max(0, s.begin_shape_index), sums.count - 1)
                let names = s.begin_street_names ?? s.street_names
                return Maneuver(type: s.type, at: sums[i], street: names?.first,
                                roundaboutExit: s.roundabout_exit_count)
            }
        }
    }
}
