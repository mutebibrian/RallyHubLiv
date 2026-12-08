import SwiftUI

// MARK: - App Colors (Light mode)
extension Color {
    static let rhBG       = Color(hex: "F5F5F5")
    static let rhSurface  = Color(hex: "FFFFFF")
    static let rhSurface2 = Color(hex: "EFEFEF")
    static let rhBorder   = Color(hex: "DDDDDD")
    static let rhGold     = Color(hex: "B8860B")
    static let rhGreen    = Color(hex: "16A34A")
    static let rhAmber    = Color(hex: "D97706")
    static let rhRed      = Color(hex: "DC2626")
    static let rhBlue     = Color(hex: "2563EB")
    static let rhFG       = Color(hex: "111111")
    static let rhFG2      = Color(hex: "555555")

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
        case "completed": return .rhBlue
        default:          return .rhFG2
        }
    }
}

// MARK: - Modifiers
struct RHCard: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(Color.rhSurface)
            .cornerRadius(10)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.rhBorder, lineWidth: 1))
    }
}

extension View {
    func rhCard() -> some View { modifier(RHCard()) }
}

struct RHField: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(12)
            .background(Color.rhSurface2)
            .cornerRadius(8)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhBorder, lineWidth: 1))
    }
}

extension View {
    func rhField() -> some View { modifier(RHField()) }
}

// MARK: - Button styles
struct GoldButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(configuration.isPressed ? Color.rhGold.opacity(0.8) : Color.rhGold)
            .foregroundColor(.black)
            .fontWeight(.bold)
            .cornerRadius(10)
    }
}

struct RedButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(configuration.isPressed ? Color.rhRed.opacity(0.8) : Color.rhRed)
            .foregroundColor(.white)
            .fontWeight(.bold)
            .cornerRadius(10)
    }
}

struct GreenButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(configuration.isPressed ? Color.rhGreen.opacity(0.8) : Color.rhGreen)
            .foregroundColor(.black)
            .fontWeight(.bold)
            .cornerRadius(10)
    }
}

struct BlueButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(configuration.isPressed ? Color.rhBlue.opacity(0.8) : Color.rhBlue)
            .foregroundColor(.white)
            .fontWeight(.bold)
            .cornerRadius(10)
    }
}

struct OutlineButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .foregroundColor(.rhFG)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.rhBorder, lineWidth: 1))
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
            .padding(.vertical, 3)
            .background(Color.statusColor(status).opacity(0.2))
            .foregroundColor(Color.statusColor(status))
            .clipShape(Capsule())
    }
}
