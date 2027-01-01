import Foundation

enum TravelMode: String, CaseIterable, Identifiable {
    case scooter = "motor_scooter"
    case car = "auto"
    case bike = "bicycle"
    case walk = "pedestrian"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .scooter: return "Xe máy"
        case .car: return "Ô tô"
        case .bike: return "Xe đạp"
        case .walk: return "Đi bộ"
        }
    }

    /// Tốc độ giả lập cho chế độ chạy thử (m/s).
    var demoSpeed: Double {
        switch self {
        case .scooter: return 10
        case .car: return 12
        case .bike: return 5
        case .walk: return 1.5
        }
    }
}

struct RouteError: LocalizedError {
    var errorDescription: String?
}

/// Tìm đường bằng máy chủ Valhalla công cộng của FOSSGIS (dữ liệu OpenStreetMap).
/// Máy chủ miễn phí, chỉ nên dùng cá nhân. Muốn đổi máy chủ thì sửa `endpoint`.
enum RouteService {
    static let endpoint = URL(string: "https://valhalla1.openstreetmap.de/route")!

    static func fetch(from a: GeoPoint, to b: GeoPoint, mode: TravelMode, heading: Double?) async throws -> Route {
        var start: [String: Any] = ["lat": a.lat, "lon": a.lon]
        if let h = heading { start["heading"] = Int(h) % 360 }
        let body: [String: Any] = [
            "locations": [start, ["lat": b.lat, "lon": b.lon]],
            "costing": mode.rawValue,
            "units": "kilometers",
        ]
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("RungRe/1.0 (personal use)", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw RouteError(errorDescription: status == 429
                ? "Máy chủ chỉ đường đang bận, thử lại sau ít phút."
                : "Không tìm được đường (mã \(status)).")
        }
        guard let route = try ValhallaResponse.route(from: data) else {
            throw RouteError(errorDescription: "Máy chủ trả về tuyến đường trống.")
        }
        return route
    }
}
