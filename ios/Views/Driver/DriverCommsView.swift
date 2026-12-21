import SwiftUI
import CoreLocation

// MARK: - COM box (landscape)

/// The driver's COM box: four big buttons that reach race control and every
/// driver within range in real time. Always shown in landscape.
struct DriverCommsView: View {
    @ObservedObject var vm: DriverViewModel
    @ObservedObject var gps: LocationService
    @State private var confirmAction: ComButton? = nil
    @State private var sending = false

    enum ComButton: Int, Identifiable, CaseIterable {
        case overtake, sos, danger, ok
        var id: Int { rawValue }

        var kind: ComSignal.Kind {
            switch self {
            case .overtake: return .overtake
            case .sos:      return .sos
            case .danger:   return .danger
            case .ok:       return .ok
            }
        }
        var title: String {
            switch self {
            case .overtake: return "OVERTAKE"
            case .sos:      return "SOS"
            case .danger:   return "DANGER"
            case .ok:       return "OK / QUIT"
            }
        }
        var subtitle: String {
            switch self {
            case .overtake: return "REQUEST TO PASS"
            case .sos:      return "EMERGENCY ONLY"
            case .danger:   return "HAZARD AHEAD"
            case .ok:       return "ALL CLEAR / CANCEL"
            }
        }
        var icon: String {
            switch self {
            case .overtake: return "forward.fill"
            case .sos:      return "plus"
            case .danger:   return "exclamationmark.triangle.fill"
            case .ok:       return "checkmark"
            }
        }
        /// Light → dark gradient, as on the COM box design.
        var gradient: [Color] {
            switch self {
            case .overtake: return [Color(hex: "3B7BDA"), Color(hex: "1F4CA3")]
            case .sos:      return [Color(hex: "DA463C"), Color(hex: "A11B1B")]
            case .danger:   return [Color(hex: "F39437"), Color(hex: "E2661C")]
            case .ok:       return [Color(hex: "4F9C4B"), Color(hex: "2D6A2F")]
            }
        }
        var confirmText: String {
            switch self {
            case .overtake: return "Ask the car ahead to let you pass?"
            case .sos:      return "Send an EMERGENCY alert to race control and the cars behind you?"
            case .danger:   return "Warn race control and the cars behind you of a hazard?"
            case .ok:       return "Tell race control and nearby cars that all is clear?"
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
                header
                // 2×2 grid, as on the COM box design (landscape and portrait)
                VStack(spacing: 10) {
                    HStack(spacing: 10) { comButton(.overtake); comButton(.sos) }
                    HStack(spacing: 10) { comButton(.danger);   comButton(.ok) }
                }
                .padding([.horizontal, .bottom], 10)
        }
        .background(Color(hex: "F1F0ED").ignoresSafeArea())
        .alert(item: $confirmAction) { action in
            Alert(
                title: Text(action.title),
                message: Text(action.confirmText),
                primaryButton: .destructive(Text("SEND")) {
                    Task {
                        sending = true
                        await vm.sendSignal(action.kind)
                        sending = false
                    }
                },
                secondaryButton: .cancel()
            )
        }
        // The COM box always runs in landscape; the rest of the app goes back to normal.
        .onAppear { OrientationLock.landscape() }
        .onDisappear { OrientationLock.unlock() }
    }

    // MARK: Header: title, GPS state, stage mode

    private var header: some View {
        HStack(spacing: 12) {
            gpsBadge
            Spacer(minLength: 0)
            Text("COM BOX  ·  RALLY HUB")
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .tracking(2.5)
                .foregroundColor(Color(hex: "9AA0A8"))
            Spacer(minLength: 0)
            Toggle(isOn: $vm.stageMode) {
                Text(vm.stageMode ? "ON STAGE" : "STAGE MODE")
                    .font(.system(size: 11, weight: .heavy))
                    .tracking(1)
                    .foregroundColor(vm.stageMode ? .rhGreen : .rhFG2)
            }
            .toggleStyle(.switch)
            .tint(.rhGreen)
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) {
            if !vm.lastSent.isEmpty {
                Text(vm.lastSent)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(vm.lastSent.hasPrefix("Not sent") ? .rhRed : .rhGreen)
                    .offset(y: 8)
            }
        }
    }

    private var gpsBadge: some View {
        let ok = gps.location.map { $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy < 50 } ?? false
        let denied = gps.authorization == .denied || gps.authorization == .restricted
        return HStack(spacing: 5) {
            Image(systemName: denied ? "location.slash.fill" : "location.fill")
                .font(.system(size: 11, weight: .bold))
            Text(denied ? "GPS OFF" : ok ? (gps.speedKmh.map { String(format: "GPS · %.0f km/h", $0) } ?? "GPS") : "GPS…")
                .font(.system(size: 11, weight: .heavy))
        }
        .foregroundColor(denied ? .rhRed : ok ? .rhGreen : .rhAmber)
    }

    // MARK: Button

    private func comButton(_ b: ComButton) -> some View {
        Button { confirmAction = b } label: {
            ZStack {
                LinearGradient(colors: b.gradient, startPoint: .topLeading, endPoint: .bottomTrailing)
                GeometryReader { g in
                    let tall = g.size.height >= 200
                    let disc = tall ? 84 : min(84, max(48, g.size.height * 0.55))
                    let layout = tall
                        ? AnyLayout(VStackLayout(spacing: 14))
                        : AnyLayout(HStackLayout(spacing: 18))
                    layout {
                        ZStack {
                            Circle().fill(Color.black.opacity(0.22))
                            Circle().stroke(Color.white.opacity(0.22), lineWidth: 3)
                            Image(systemName: b.icon)
                                .font(.system(size: disc * 0.4, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .frame(width: disc, height: disc)
                        VStack(alignment: tall ? .center : .leading, spacing: 6) {
                            Text(b.title)
                                .font(.system(size: 22, weight: .heavy))
                                .tracking(1)
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Text(b.subtitle)
                                .font(.system(size: 12, weight: .semibold))
                                .tracking(0.5)
                                .foregroundColor(.white.opacity(0.85))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    .padding(.horizontal, 6)
                    .frame(width: g.size.width, height: g.size.height)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: b.gradient[1].opacity(0.35), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .disabled(sending)
    }
}

// MARK: - Alert from another car / race control

/// Full-screen warning that pops up on any tab, with alarm and vibration for hazards.
struct IncomingAlertOverlay: View {
    let alert: IncomingAlert
    let title: String
    let onAcknowledge: () -> Void

    @State private var pulse = false

    private var colors: [Color] {
        switch alert.kind {
        case .ok:       return [Color(hex: "4F9C4B"), Color(hex: "2D6A2F")]
        case .overtake: return [Color(hex: "3B7BDA"), Color(hex: "1F4CA3")]
        case .danger:   return [Color(hex: "F39437"), Color(hex: "E2661C")]
        default:        return [Color(hex: "DA463C"), Color(hex: "A11B1B")]
        }
    }

    private var icon: String {
        switch alert.kind {
        case .ok:       return "checkmark"
        case .overtake: return "forward.fill"
        case .danger:   return "exclamationmark.triangle.fill"
        case .stopped:  return "car.fill"
        case .sos:      return "plus"
        case nil:       return "antenna.radiowaves.left.and.right"
        }
    }

    private var advice: String {
        switch alert.kind {
        case .sos:      return "Emergency ahead — slow down and be ready to stop"
        case .stopped:  return "Stopped car ahead — slow down"
        case .danger:   return "Hazard ahead — slow down"
        case .overtake: return "Car behind wants to pass — let it through when safe"
        case .ok:       return "All clear"
        case nil:       return alert.text
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()
            adaptiveStack(spacing: 24) {
                ZStack {
                    Circle().fill(Color.black.opacity(0.22)).frame(width: 130, height: 130)
                    Circle().stroke(Color.white.opacity(0.35), lineWidth: 4).frame(width: 130, height: 130)
                        .scaleEffect(pulse ? 1.15 : 1)
                        .opacity(pulse ? 0 : 1)
                    Image(systemName: icon).font(.system(size: 56, weight: .bold)).foregroundColor(.white)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.system(size: 34, weight: .heavy))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                    if let d = alert.distanceMeters {
                        Text(d < 1000 ? "\(Int(d.rounded())) m away" : String(format: "%.1f km away", d / 1000))
                            .font(.system(size: 26, weight: .heavy, design: .monospaced))
                            .foregroundColor(.white)
                    }
                    Text(advice)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(3)
                    Button(action: onAcknowledge) {
                        Text("OK — UNDERSTOOD")
                            .font(.system(size: 18, weight: .heavy))
                            .foregroundColor(colors[1])
                            .padding(.horizontal, 28)
                            .padding(.vertical, 14)
                            .background(Color.white)
                            .clipShape(Capsule())
                    }
                    .padding(.top, 6)
                }
            }
            .padding(24)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 1).repeatForever(autoreverses: false)) { pulse = true }
        }
    }
}

// MARK: - Stopped-car countdown

/// Shown when the car has stopped on stage: sends CAR STOPPED to the cars behind
/// unless the driver taps "I'm OK" within the countdown.
struct StopCountdownOverlay: View {
    let secondsLeft: Int
    let onOK: () -> Void
    let onSendNow: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.85).ignoresSafeArea()
            adaptiveStack(spacing: 20) {
                Text("\(secondsLeft)")
                    .font(.system(size: 110, weight: .heavy, design: .monospaced))
                    .foregroundColor(Color(hex: "F39437"))
                    .frame(minWidth: 140)
                VStack(alignment: .leading, spacing: 10) {
                    Text("CAR STOPPED ON STAGE")
                        .font(.system(size: 28, weight: .heavy))
                        .foregroundColor(.white)
                    Text("Warning the cars behind you and race control in \(secondsLeft) s")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white.opacity(0.8))
                    HStack(spacing: 12) {
                        Button(action: onOK) {
                            Text("I'M OK — DON'T SEND")
                                .font(.system(size: 17, weight: .heavy))
                                .foregroundColor(.white)
                                .padding(.horizontal, 22).padding(.vertical, 14)
                                .background(Color(hex: "2D6A2F"))
                                .clipShape(Capsule())
                        }
                        Button(action: onSendNow) {
                            Text("SEND NOW")
                                .font(.system(size: 17, weight: .heavy))
                                .foregroundColor(.white)
                                .padding(.horizontal, 22).padding(.vertical, 14)
                                .background(Color(hex: "A11B1B"))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.top, 6)
                }
            }
            .padding(24)
        }
    }
}

// MARK: - Layout helper

/// Side by side in landscape, stacked in portrait.
private struct AdaptiveStack<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content
    @Environment(\.verticalSizeClass) private var vSize

    var body: some View {
        let layout = vSize == .compact
            ? AnyLayout(HStackLayout(alignment: .center, spacing: spacing))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
        layout { content() }
    }
}

private func adaptiveStack<Content: View>(spacing: CGFloat, @ViewBuilder _ content: @escaping () -> Content) -> some View {
    AdaptiveStack(spacing: spacing, content: content)
}
