import SwiftUI

struct DriverRootView: View {
    let user: UserInfo
    @ObservedObject var auth: AuthViewModel
    @StateObject private var vm = DriverViewModel()
    @State private var selectedTab = 0

    var body: some View {
        ZStack {
            Color.rhBG.ignoresSafeArea()

            VStack(spacing: 0) {
                // Nav
                navBar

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
                .accentColor(.rhGold)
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
        HStack {
            Text("🏁 RALLYHUB")
                .font(.system(size: 17, weight: .black))
                .foregroundColor(.rhGold)
                .tracking(2)

            Spacer()

            // Car badge
            HStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(Color.rhGold)
                        .frame(width: 36, height: 36)
                    Text("#\(user.car ?? "?")").font(.system(size: 14, weight: .black)).foregroundColor(.black)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(user.name).font(.caption).foregroundColor(.rhFG)
                    if let co = user.co, !co.isEmpty {
                        Text("& \(co)").font(.system(size: 10)).foregroundColor(.rhFG2)
                    }
                }
            }

            Button {
                Task { await auth.logout() }
            } label: {
                Text("Logout")
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.rhBorder))
                    .foregroundColor(.rhFG2)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.rhSurface)
        .overlay(Rectangle().frame(height: 1).foregroundColor(.rhBorder), alignment: .bottom)
    }
}
