import SwiftUI

// MARK: - Brand colours (sampled from the RallyHub logo) — same palette as the Android app
extension Color {
    // Brand
    static let rhBrand      = Color(hex: "0045C6")   // logo blue
    static let rhBrandDark  = Color(hex: "002E8A")
    static let rhBrandLight = Color(hex: "E8EFFD")
    static let rhRed        = Color(hex: "E3191F")   // logo red
    static let rhRedLight   = Color(hex: "FDECEC")
    static let rhNight      = Color(hex: "0A1022")   // full-screen start overlay

    // Surfaces
    static let rhBG       = Color(hex: "F3F5F9")
    static let rhSurface  = Color(hex: "FFFFFF")
    static let rhSurface2 = Color(hex: "F3F5F9")
    static let rhBorder   = Color(hex: "E2E6ED")

    // Text
    static let rhFG       = Color(hex: "111418")     // logo black
    static let rhFG2      = Color(hex: "5B6472")
    static let rhFG3      = Color(hex: "98A1AE")

    // Status
    static let rhGreen      = Color(hex: "14833B")
    static let rhGreenLight = Color(hex: "E6F5EB")
    static let rhAmber      = Color(hex: "D97706")
    static let rhAmberLight = Color(hex: "FEF3E2")
    static let rhBlue       = Color(hex: "0045C6")

    init(hex: String) {
        let scanner = Scanner(string: hex)
        var rgb: UInt64 = 0
        scanner.scanHexInt64(&rgb)
        let r = Double((rgb >> 16) & 0xFF) / 255
        let g = Double((rgb >>  8) & 0xFF) / 255
        let b = Double( rgb        & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }

    static func statusColor(_ status: String) -> Color {
        switch status {
        case "open":      return .rhGreen
        case "red_flag":  return .rhAmber
        case "closed":    return .rhRed
        case "completed": return .rhBrand
        default:          return .rhFG2
        }
    }
}

extension LinearGradient {
    /// Blue gradient used for the clock panels and hero cards.
    static let rhBrand = LinearGradient(
        colors: [Color.rhBrand, Color.rhBrandDark],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
}

// MARK: - Modifiers
struct RHCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(Color.rhSurface)
            .cornerRadius(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.rhBorder, lineWidth: 1))
    }
}

extension View {
    func rhCard() -> some View { modifier(RHCard()) }
}

struct RHField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(Color.rhSurface)
            .cornerRadius(12)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.rhBorder, lineWidth: 1))
    }
}

extension View {
    func rhField() -> some View { modifier(RHField()) }
}

// MARK: - Button styles
private struct FilledButtonBody: View {
    let configuration: ButtonStyle.Configuration
    let color: Color
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(color.opacity(!isEnabled ? 0.4 : (configuration.isPressed ? 0.8 : 1)))
            .foregroundColor(.white)
            .font(.system(size: 16, weight: .bold))
            .cornerRadius(14)
    }
}

struct BrandButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FilledButtonBody(configuration: configuration, color: .rhBrand)
    }
}

struct RedButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FilledButtonBody(configuration: configuration, color: .rhRed)
    }
}

struct GreenButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FilledButtonBody(configuration: configuration, color: .rhGreen)
    }
}

struct BlueButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FilledButtonBody(configuration: configuration, color: .rhBrand)
    }
}

struct OutlineButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .foregroundColor(.rhBrand)
            .font(.system(size: 15, weight: .semibold))
            .background(configuration.isPressed ? Color.rhBrandLight : Color.rhSurface)
            .cornerRadius(14)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.rhBorder, lineWidth: 1))
    }
}

// MARK: - Section status badge
struct StatusBadge: View {
    let status: String
    var body: some View {
        let label: String = {
            switch status {
            case "open":      return "OPEN"
            case "red_flag":  return "RED FLAG"
            case "closed":    return "CLOSED"
            case "completed": return "DONE"
            default:          return status.uppercased()
            }
        }()
        Text(label)
            .font(.system(size: 11, weight: .bold))
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color.statusColor(status).opacity(0.12))
            .foregroundColor(Color.statusColor(status))
            .clipShape(Capsule())
    }
}
