import Foundation
import CoreLocation

/// A COM box signal sent between cars and race control.
///
/// It travels through the existing COM message API as readable text, so the
/// control-centre dashboard shows it as is, and the apps can parse it back:
///     "SOS — EMERGENCY · CAR #27 · GPS 0.347612,32.582511"
struct ComSignal: Equatable {
    enum Kind: String, CaseIterable {
        case sos, danger, stopped, overtake, ok

        /// Text at the start of the message, used to recognise the kind.
        var headline: String {
            switch self {
            case .sos:      return "SOS — EMERGENCY"
            case .danger:   return "DANGER — HAZARD AHEAD"
            case .stopped:  return "CAR STOPPED ON STAGE"
            case .overtake: return "OVERTAKE REQUEST"
            case .ok:       return "OK / QUIT — ALL CLEAR"
            }
        }
        var priority: String {
            switch self {
            case .sos, .danger, .stopped: return "urgent"
            case .overtake, .ok:          return "normal"
            }
        }
        /// Warnings that put following cars at risk: these sound the alarm.
        var isHazard: Bool { self == .sos || self == .danger || self == .stopped }
    }

    let kind: Kind
    let car: String?
    let coordinate: CLLocationCoordinate2D?

    static func == (a: ComSignal, b: ComSignal) -> Bool {
        a.kind == b.kind && a.car == b.car &&
        a.coordinate?.latitude == b.coordinate?.latitude &&
        a.coordinate?.longitude == b.coordinate?.longitude
    }

    /// Text sent to the server.
    var messageText: String {
        var parts = [kind.headline]
        if let car { parts.append("CAR #\(car)") }
        if let c = coordinate {
            parts.append(String(format: "GPS %.6f,%.6f", c.latitude, c.longitude))
        }
        return parts.joined(separator: " · ")
    }

    /// Reads a COM message back into a signal; nil for ordinary messages.
    static func parse(_ text: String) -> ComSignal? {
        let upper = text.uppercased()
        guard let kind = Kind.allCases.first(where: { upper.hasPrefix($0.headline) }) else { return nil }

        var car: String? = nil
        if let r = upper.range(of: #"CAR #([A-Z0-9-]+)"#, options: .regularExpression) {
            car = String(upper[r].dropFirst("CAR #".count))
        }
        var coordinate: CLLocationCoordinate2D? = nil
        if let r = upper.range(of: #"GPS (-?\d+(\.\d+)?),(-?\d+(\.\d+)?)"#, options: .regularExpression) {
            let nums = upper[r].dropFirst("GPS ".count).split(separator: ",")
            if nums.count == 2, let lat = Double(nums[0]), let lon = Double(nums[1]) {
                coordinate = CLLocationCoordinate2D(latitude: lat, longitude: lon)
            }
        }
        return ComSignal(kind: kind, car: car, coordinate: coordinate)
    }
}

/// Bearing in degrees (0 = north) from one point to another.
func bearingDegrees(from a: CLLocationCoordinate2D, to b: CLLocationCoordinate2D) -> Double {
    let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
    let dLon = (b.longitude - a.longitude) * .pi / 180
    let y = sin(dLon) * cos(lat2)
    let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
    let deg = atan2(y, x) * 180 / .pi
    return (deg + 360).truncatingRemainder(dividingBy: 360)
}

/// Smallest difference between two headings, 0…180 degrees.
func headingDifference(_ a: Double, _ b: Double) -> Double {
    let d = abs(a - b).truncatingRemainder(dividingBy: 360)
    return d > 180 ? 360 - d : d
}
