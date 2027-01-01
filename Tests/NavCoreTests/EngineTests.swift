import XCTest
@testable import NavCore

final class EngineTests: XCTestCase {
    // Mã hoá polyline, chỉ dùng để tạo dữ liệu thử.
    func encode(_ pts: [GeoPoint]) -> String {
        var out = [UInt8](), a = 0, b = 0
        func put(_ v: Int) {
            var x = v < 0 ? ~(v << 1) : v << 1
            while x >= 0x20 { out.append(UInt8((0x20 | (x & 0x1f)) + 63)); x >>= 5 }
            out.append(UInt8(x + 63))
        }
        for p in pts {
            let la = Int((p.lat * 1e6).rounded()), lo = Int((p.lon * 1e6).rounded())
            put(la - a); put(lo - b); a = la; b = lo
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// Toạ độ theo mét (đông, bắc) quanh trung tâm TP.HCM.
    func at(_ x: Double, _ y: Double) -> GeoPoint {
        GeoPoint(lat: 10.7769 + y / 111_195, lon: 106.7009 + x / (111_195 * cos(10.7769 * .pi / 180)))
    }

    /// Bắc 1500 m, rẽ phải 600 m, rẽ trái 50 m, rẽ phải 400 m.
    func sample() throws -> Route {
        let pts = [at(0, 0), at(0, 1500), at(600, 1500), at(600, 1550), at(1000, 1550)]
        let steps: [[String: Any]] = [
            ["type": 1, "begin_shape_index": 0],
            ["type": 10, "begin_shape_index": 1, "street_names": ["Lê Lợi"]],
            ["type": 15, "begin_shape_index": 2],
            ["type": 10, "begin_shape_index": 3, "street_names": ["Hàm Nghi"]],
            ["type": 4, "begin_shape_index": 4],
        ]
        let json: [String: Any] = ["trip": ["legs": [["shape": encode(pts), "maneuvers": steps, "summary": ["time": 300.0]]]]]
        return try XCTUnwrap(ValhallaResponse.route(from: JSONSerialization.data(withJSONObject: json)))
    }

    func drive(_ r: Route, _ e: inout NavigationEngine, speed: Double, noise: Double = 0) -> [(Double, NavEvent)] {
        var log: [(Double, NavEvent)] = [], d = 0.0, t = 0.0
        while d < r.length + speed {
            var p = r.point(at: d)
            p.lat += noise * sin(t * 2.1) / 111_195
            p.lon += noise * cos(t * 1.3) / 111_195
            for ev in e.update(Fix(point: p, accuracy: 10, speed: speed, time: t)) { log.append((d, ev)) }
            d += speed; t += 1
        }
        return log
    }

    func titles(_ log: [(Double, NavEvent)]) -> [String] {
        log.map { if case .alert(let a) = $0.1 { return a.title }; return "\($0.1)" }
    }

    func testFullTrip() throws {
        let r = try sample()
        XCTAssertEqual(r.length, 2550, accuracy: 5)
        for (speed, noise) in [(5.0, 0.0), (11.0, 0.0), (11.0, 15.0), (16.0, 10.0)] {
            var e = NavigationEngine(route: r)
            let log = drive(r, &e, speed: speed, noise: noise)
            print("--- \(speed) m/s, nhiễu \(noise) m")
            for (d, ev) in log { print(Int(d), ev) }
            let t = titles(log)
            XCTAssertEqual(t.first, "Đi thẳng 1,5 km")
            XCTAssertEqual(t.filter { $0 == "Rẽ phải ngay" }.count, 2)
            XCTAssertEqual(t.filter { $0 == "Rẽ trái ngay" }.count, 1)
            XCTAssertEqual(t.last, "arrived")
            XCTAssertEqual(t.filter { $0 == "offRoute" }.count, 0)
            XCTAssertEqual(t.count, 8, "\(t)")
        }
    }

    func testNowComesBeforeTurn() throws {
        let r = try sample()
        var e = NavigationEngine(route: r)
        let first = try XCTUnwrap(drive(r, &e, speed: 11).first { if case .alert(let a) = $0.1 { return a.title == "Rẽ phải ngay" }; return false })
        XCTAssertTrue((1430...1480).contains(first.0), "\(first.0)")
    }

    func testOffRouteThenCooldown() throws {
        var e = NavigationEngine(route: try sample())
        var events: [NavEvent] = []
        for i in 0..<20 {
            events += e.update(Fix(point: at(Double(i) * 11, 700), accuracy: 10, speed: 11, time: Double(i)))
        }
        XCTAssertEqual(events.filter { $0 == .offRoute }.count, 1)
        for i in 20..<40 {
            events += e.update(Fix(point: at(Double(i) * 11, 700), accuracy: 10, speed: 11, time: Double(i)))
        }
        XCTAssertEqual(events.filter { $0 == .offRoute }.count, 3)
    }

    func testWrongWay() throws {
        var e = NavigationEngine(route: try sample())
        var off = 0
        for i in 0..<30 {
            let y = i < 10 ? Double(i) * 30 : 270 - Double(i - 10) * 15
            off += e.update(Fix(point: at(0, y), accuracy: 10, speed: 10, time: Double(i))).filter { $0 == .offRoute }.count
        }
        XCTAssertGreaterThanOrEqual(off, 1)
    }

    func testBadGPSIgnored() throws {
        var e = NavigationEngine(route: try sample())
        for i in 0..<10 {
            XCTAssertEqual(e.update(Fix(point: at(500, 500), accuracy: 200, speed: 5, time: Double(i))), [])
        }
    }

    func testReturnSameRoadDoesNotJump() throws {
        let r = try XCTUnwrap(Route(points: [at(0, 0), at(0, 1100), at(0, 0)], duration: 1) { s in
            [Maneuver(type: 13, at: s[1]), Maneuver(type: 4, at: s[2])]
        })
        var e = NavigationEngine(route: r)
        let t = titles(drive(r, &e, speed: 10))
        XCTAssertEqual(t, ["Đi thẳng 1,1 km", "250 m: Quay đầu", "Quay đầu ngay", "Đi thẳng 1,1 km", "250 m: Đến nơi", "arrived"])
    }

    func testText() {
        XCTAssertEqual(NavigationEngine.distanceText(44), "40 m")
        XCTAssertEqual(NavigationEngine.distanceText(278), "300 m")
        XCTAssertEqual(NavigationEngine.distanceText(960), "1 km")
        XCTAssertEqual(NavigationEngine.distanceText(1540), "1,5 km")
        XCTAssertEqual(NavigationEngine.distanceText(12_300), "12 km")
        XCTAssertEqual(GeoPoint.parse("10.7769, 106.7009"), GeoPoint(lat: 10.7769, lon: 106.7009))
        XCTAssertNil(GeoPoint.parse("Chợ Bến Thành"))
        XCTAssertEqual(Polyline.decode("_p~iF~ps|U_ulLnnqC_mqNvxq`@", precision: 1e5).last, GeoPoint(lat: 43.252, lon: -126.453))
    }
}
