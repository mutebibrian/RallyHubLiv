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
