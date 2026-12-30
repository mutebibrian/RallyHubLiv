import AudioToolbox
import SwiftUI
import CoreLocation

struct DriverRootView: View {
    let user: UserInfo
    @ObservedObject var auth: AuthViewModel
    @StateObject private var vm = DriverViewModel()
    @State private var selectedTab = 0
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        ZStack {
            Color.rhBG.ignoresSafeArea()

            VStack(spacing: 0) {
                // Nav — hidden on the landscape COM panel so the buttons get the full height
                if !(selectedTab == 2 && verticalSizeClass == .compact) {
                    navBar
                }

                TabView(selection: $selectedTab) {
                    DriverStagesView(vm: vm)
                        .tag(0)
                        .tabItem {
                            Label("Stages", systemImage: "flag.2.crossed.fill")
                        }

                    DriverResultsView(vm: vm)
                        .tag(1)
                        .tabItem {
                            Label("Results", systemImage: "timer")
                        }

                    DriverCommsView(vm: vm, gps: LocationService.shared)
                        .tag(2)
                        .tabItem {
                            Label("COM Box", systemImage: "antenna.radiowaves.left.and.right")
                        }
                }
                .tint(.rhBrand)
            }

            // Flash overlay
            if vm.showFlash, let result = vm.flashResult {
                FlashOverlayView(result: result) {
                    Task { await vm.dismissFlash() }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.92)))
            }

            // Start countdown: READY in the last minute, 10…1, then GO
            if let slot = vm.nextStart, slot.start != vm.dismissedStart {
                StartCountdownOverlay(slot: slot) { vm.dismissCountdown() }
                    .zIndex(25)
            }

            // Our car stopped on stage: countdown before warning the cars behind
            if let left = vm.stopCountdown {
                StopCountdownOverlay(
                    secondsLeft: left,
                    onOK: { vm.cancelStopCountdown() },
                    onSendNow: { vm.sendStoppedNow() }
                )
                .zIndex(20)
            }

            // Warning from another car or race control (shown on every tab)
            if let alert = vm.incomingAlert {
                IncomingAlertOverlay(alert: alert, title: vm.alertTitle(alert)) {
                    vm.acknowledgeAlert()
                }
                .transition(.opacity)
                .zIndex(30)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: vm.incomingAlert)
        .onAppear {
            vm.configure(user: user)
            vm.startPolling()
            AlarmPlayer.shared.requestNotificationPermission()
            let model = vm
            LocationService.shared.onUpdate = { [weak model] loc in model?.handleLocation(loc) }
            LocationService.shared.start()
        }
        .onDisappear {
            vm.stopPolling()
            vm.stageMode = false
            AlarmPlayer.shared.stop()
            LocationService.shared.onUpdate = nil
            LocationService.shared.stop()
        }
    }

    private var navBar: some View {
        RHTopBar(
            roleLabel: "Driver",
            userLine: user.name + ((user.co ?? "").isEmpty ? "" : " & \(user.co ?? "")"),
            onLogout: { Task { await auth.logout() } }
        ) {
            Text("#\(user.car ?? "?")")
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color.rhRed)
                .cornerRadius(10)
        }
    }
}


// MARK: - Start countdown (driver)
/// Full screen from one minute before the crew's start time: READY with the time
/// left, then a red 10…1 with beeps, then a green GO!. Uses the server-synced clock.
struct StartCountdownOverlay: View {
    let slot: DriverViewModel.StartSlot
    let onClose: () -> Void

    @State private var lastBeep = Int.max

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.1)) { ctx in
            let left = slot.start.timeIntervalSince(TimeSync.shared.now())
            let secs = Int(left.rounded(.up))
            if left <= 60 && left > -4 {
                content(secs)
                    .onChange(of: secs) { s in beep(s) }
            }
        }
    }

    @ViewBuilder
    private func content(_ secs: Int) -> some View {
        let (bg, big, small): (Color, String, String) =
            secs <= 0  ? (Color(red: 0.11, green: 0.56, blue: 0.24), "GO!", "Go go go") :
            secs <= 10 ? (Color(red: 0.78, green: 0.16, blue: 0.16), "\(secs)", "Get ready to go") :
                         (Color(red: 0.88, green: 0.63, blue: 0.0), "READY", String(format: "Start in %d:%02d", secs / 60, secs % 60))
        ZStack(alignment: .topTrailing) {
            bg.ignoresSafeArea()
            VStack(spacing: 8) {
                Text([slot.stage, "START"].compactMap { $0 }.joined(separator: "  ·  "))
                    .font(.system(size: 20, weight: .bold)).tracking(3)
                    .foregroundColor(.white.opacity(0.85))
                Text(big)
                    .font(.system(size: big.count <= 3 ? 180 : 110, weight: .heavy, design: .monospaced))
                    .foregroundColor(.white)
                    .lineLimit(1).minimumScaleFactor(0.3)
                Text(small)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundColor(.white)
                if secs > 10 {
                    Text(String(TimeSync.shared.formatServer(slot.start, fraction: false).suffix(8)))
                        .font(.system(size: 22, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.85))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.horizontal, 16)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 48, height: 48)
            }
            .padding(.top, 8).padding(.trailing, 8)
        }
    }

    private func beep(_ s: Int) {
        guard s != lastBeep else { return }
        lastBeep = s
        if s == 0 { AudioServicesPlaySystemSound(1005) }                  // GO
        else if (1...5).contains(s) { AudioServicesPlaySystemSound(1057) }
        else if s == 30 || s == 10 { AudioServicesPlaySystemSound(1052) }
    }
}
