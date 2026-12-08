import SwiftUI

// MARK: - Logo

struct RHLogo: View {
    var width: CGFloat
    var body: some View {
        Image("Logo")
            .resizable()
            .scaledToFit()
            .frame(width: width)
            .accessibilityLabel("RallyHub")
    }
}

struct LivePill: View {
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(Color.white).frame(width: 5, height: 5)
            Text("LIVE")
                .font(.system(size: 9, weight: .heavy))
                .tracking(1)
                .foregroundColor(.white)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Color.rhRed)
        .clipShape(Capsule())
    }
}

// MARK: - Top bar shared by marshal and driver screens

struct RHTopBar<Trailing: View>: View {
    let roleLabel: String
    let userLine: String
    let onLogout: () -> Void
    @ViewBuilder var trailing: () -> Trailing

    @State private var confirmLogout = false

    var body: some View {
        HStack(spacing: 10) {
            RHLogo(width: 92)
            VStack(alignment: .leading, spacing: 2) {
                LivePill()
                Text("\(roleLabel) · \(userLine)")
                    .font(.system(size: 12))
                    .foregroundColor(.rhFG2)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            trailing()
            Button {
                confirmLogout = true
            } label: {
                Image(systemName: "rectangle.portrait.and.arrow.right")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundColor(.rhFG2)
                    .frame(width: 36, height: 36)
            }
            .accessibilityLabel("Log out")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.rhSurface)
        .overlay(Rectangle().frame(height: 1).foregroundColor(.rhBorder), alignment: .bottom)
        .confirmationDialog("Log out?", isPresented: $confirmLogout, titleVisibility: .visible) {
            Button("Log out", role: .destructive) { onLogout() }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("You'll need to sign in again to record times.")
        }
    }
}

extension RHTopBar where Trailing == EmptyView {
    init(roleLabel: String, userLine: String, onLogout: @escaping () -> Void) {
        self.init(roleLabel: roleLabel, userLine: userLine, onLogout: onLogout) { EmptyView() }
    }
}

// MARK: - Clock panel

/// Blue hero panel with a big HH:MM:SS clock, the section selector and an optional trailing badge.
struct ClockPanel<Trailing: View>: View {
    @ObservedObject var vm: MarshalViewModel
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("LOCAL TIME")
                        .font(.system(size: 11, weight: .bold))
                        .tracking(1.2)
                        .foregroundColor(.white.opacity(0.65))
                    TimelineView(.periodic(from: .now, by: 1)) { ctx in
                        Text(Self.clockString(ctx.date))
                            .font(.system(size: 38, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                }
                Spacer(minLength: 8)
                trailing()
            }
            SectionMenu(vm: vm, onDark: true)
        }
        .padding(16)
        .background(LinearGradient.rhBrand)
        .cornerRadius(20)
    }

    static func clockString(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return String(format: "%02d:%02d:%02d", c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }
}

// MARK: - Section selector

struct SectionMenu: View {
    @ObservedObject var vm: MarshalViewModel
    var onDark: Bool = false

    var body: some View {
        Menu {
            if vm.sections.isEmpty {
                Text("Loading sections…")
            }
            ForEach(vm.sections) { sec in
                Button {
                    vm.selectedSection = sec
                } label: {
                    if vm.selectedSection?.id == sec.id {
                        Label("\(sec.sectionCode) — \(sec.sectionName)", systemImage: "checkmark")
                    } else {
                        Text("\(sec.sectionCode) — \(sec.sectionName)")
                    }
                }
            }
        } label: {
            HStack(spacing: 10) {
                CodeBadge(code: vm.selectedSection?.sectionCode ?? "—", onDark: onDark)
                VStack(alignment: .leading, spacing: 1) {
                    Text(vm.selectedSection?.sectionName ?? (vm.sections.isEmpty ? "Loading sections…" : "Select a section"))
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(onDark ? .white : .rhFG)
                        .lineLimit(1)
                    if let sec = vm.selectedSection {
                        Text("\(sec.distanceKm) km" + (sec.leg.map { " · Leg \($0)" } ?? ""))
                            .font(.system(size: 12))
                            .foregroundColor(onDark ? .white.opacity(0.7) : .rhFG2)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(onDark ? .white.opacity(0.8) : .rhFG2)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(onDark ? Color.white.opacity(0.14) : Color.rhSurface)
            .cornerRadius(14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(onDark ? Color.clear : Color.rhBorder, lineWidth: 1)
            )
        }
    }
}

struct CodeBadge: View {
    let code: String
    var onDark: Bool = false
    var body: some View {
        Text(code)
            .font(.system(size: 12, weight: .heavy))
            .foregroundColor(.rhBrand)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(onDark ? Color.white : Color.rhBrandLight)
            .cornerRadius(8)
    }
}

// MARK: - Small building blocks

struct StatusPill: View {
    let text: String
    let color: Color
    let background: Color
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(background)
            .clipShape(Capsule())
    }
}

/// Compact "value / label" tile used for counts.
struct StatTile: View {
    let label: String
    let value: String
    let color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 22, weight: .heavy))
                .foregroundColor(color)
            Text(label.uppercased())
                .font(.system(size: 11, weight: .bold))
                .tracking(1.2)
                .foregroundColor(.rhFG2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.rhSurface)
        .cornerRadius(14)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.rhBorder, lineWidth: 1))
    }
}

struct SectionLabel: View {
    let text: String
    var color: Color = .rhFG2
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .bold))
            .tracking(1.2)
            .foregroundColor(color)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct EmptyStateView: View {
    let icon: String
    let title: String
    var message: String? = nil
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(Color.rhBrandLight).frame(width: 64, height: 64)
                Image(systemName: icon)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundColor(.rhBrand)
            }
            Text(title)
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.rhFG)
                .multilineTextAlignment(.center)
            if let message {
                Text(message)
                    .font(.system(size: 13))
                    .foregroundColor(.rhFG2)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 16)
    }
}

/// Round refresh button used in card headers.
struct RefreshButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: 14, weight: .semibold))
                .foregroundColor(.rhBrand)
                .frame(width: 32, height: 32)
                .background(Color.rhBrandLight)
                .clipShape(Circle())
        }
        .accessibilityLabel("Refresh")
    }
}
