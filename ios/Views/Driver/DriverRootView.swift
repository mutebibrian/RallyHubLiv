import SwiftUI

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

                    DriverCommsView(vm: vm)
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
        }
        .onAppear {
            vm.configure(user: user)
            vm.startPolling()
        }
        .onDisappear {
            vm.stopPolling()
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
