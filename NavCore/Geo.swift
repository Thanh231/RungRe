import Foundation

struct GeoPoint: Equatable {
    var lat: Double
    var lon: Double

    func distance(to other: GeoPoint) -> Double {
        let r = 6_371_000.0
        let p1 = lat * .pi / 180
        let p2 = other.lat * .pi / 180
        let dp = p2 - p1
        let dl = (other.lon - lon) * .pi / 180
        let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * r * asin(min(1, sqrt(a)))
    }

    /// Đọc chuỗi kiểu "10.7769, 106.7009".
    static func parse(_ text: String) -> GeoPoint? {
        let parts = text.split(whereSeparator: { $0 == "," || $0 == " " || $0 == ";" })
        guard parts.count == 2, let lat = Double(parts[0]), let lon = Double(parts[1]),
              abs(lat) <= 90, abs(lon) <= 180 else { return nil }
        return GeoPoint(lat: lat, lon: lon)
    }
}

enum Polyline {
    /// Giải mã polyline của Valhalla (6 chữ số thập phân).
    static func decode(_ text: String, precision: Double = 1e6) -> [GeoPoint] {
        var points: [GeoPoint] = []
        var lat = 0
        var lon = 0
        var values: [Int] = []
        var shift = 0
        var result = 0
        for byte in text.utf8 {
            let b = Int(byte) - 63
            guard b >= 0, shift < 60 else { return [] }
            result |= (b & 0x1f) << shift
            shift += 5
            if b < 0x20 {
                values.append((result & 1) != 0 ? ~(result >> 1) : (result >> 1))
                result = 0
                shift = 0
                if values.count == 2 {
                    lat += values[0]
                    lon += values[1]
                    points.append(GeoPoint(lat: Double(lat) / precision, lon: Double(lon) / precision))
                    values.removeAll()
                }
            }
        }
        return points
    }
}
