import SwiftUI

struct MarshalRootView: View {
    let user: UserInfo
    @ObservedObject var auth: AuthViewModel
    @StateObject private var vm = MarshalViewModel()
    @State private var selectedTab = 0

    var body: some View {
        ZStack(alignment: .top) {
            Color.rhBG.ignoresSafeArea()

            VStack(spacing: 0) {
                // Nav
                navBar

                // Alert banner
                if !vm.activeAlerts.isEmpty {
                    AlertBanner(alerts: vm.activeAlerts) { alert in
                        Task { await vm.ackAlert(alert) }
                    }
                }

                // Tab content
                TabView(selection: $selectedTab) {
                    StartMarshalView(vm: vm)
                        .tag(0)
                        .tabItem {
                            Label("Start", systemImage: "flag.fill")
                        }

                    FinishMarshalView(vm: vm)
                        .tag(1)
                        .tabItem {
                            Label("Finish", systemImage: "flag.checkered.2.crossed")
                        }

                    SectionsStatusView(vm: vm)
                        .tag(2)
                        .tabItem {
                            Label("Sections", systemImage: "flag.2.crossed")
                        }

                    BoardView(vm: vm)
                        .tag(3)
                        .tabItem {
                            Label("Board", systemImage: "list.bullet.rectangle")
                        }

                    if user.role == "admin" {
                        AdminView()
                            .tag(4)
                            .tabItem {
                                Label("Admin", systemImage: "gearshape")
                            }
                    }
                }
                .accentColor(.rhGold)
            }
        }
        .onAppear {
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

            VStack(alignment: .trailing, spacing: 1) {
                Text(user.role == "admin" ? "Admin" : "Marshal")
                    .font(.caption2)
                    .foregroundColor(.rhFG2)
                Text(user.name)
                    .font(.caption)
                    .foregroundColor(.rhFG)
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

// MARK: - Alert Banner
struct AlertBanner: View {
    let alerts: [AlertItem]
    let onAck: (AlertItem) -> Void

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(spacing: 0) {
                ForEach(alerts) { alert in
                    HStack(spacing: 10) {
                        Text(alert.message)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button("ACK") {
                            onAck(alert)
                        }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.2))
                        .foregroundColor(.white)
                        .cornerRadius(5)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color.rhRed)

                    if alert.id != alerts.last?.id {
                        Divider().overlay(Color.white.opacity(0.2))
                    }
                }
            }
        }
        .frame(maxHeight: 160)
    }
}
