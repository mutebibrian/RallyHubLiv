import SwiftUI

// MARK: - Toast model
private struct FinishToast: Identifiable {
    let id = UUID()
    let carNumber: String
    let section: String
    let elapsed: String
}

struct BoardView: View {
    @ObservedObject var vm: MarshalViewModel
    @State private var allTimes: [FFTime] = []
    @State private var isLoading = false
    @State private var knownIDs: Set<Int> = []
    @State private var toast: FinishToast? = nil
    @State private var toastTimer: Timer? = nil
    @State private var pollTimer: Timer? = nil

    var body: some View {
        ZStack(alignment: .top) {
        ScrollView {
            VStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        SectionLabel(text: "All recorded times")
                        Text("\(allTimes.count)")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.rhBrand)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .background(Color.rhBrandLight)
                            .clipShape(Capsule())
                        RefreshButton { Task { await loadAll() } }
                    }

                    if isLoading {
                        ProgressView().tint(.rhBrand).frame(maxWidth: .infinity)
                    } else if allTimes.isEmpty {
                        EmptyStateView(icon: "list.number", title: "No times recorded yet",
                                       message: "Finish times from every stage appear here live.")
                    } else {
                        VStack(spacing: 0) {
                            HStack {
                                Text("CAR").frame(width: 44, alignment: .leading)
                                Text("SS").frame(width: 36, alignment: .leading)
                                Text("TIME").frame(maxWidth: .infinity, alignment: .leading)
                                Text("MARSHAL").frame(width: 70, alignment: .leading)
                                Text("FLAG").frame(width: 50, alignment: .trailing)
                            }
                            .font(.system(size: 10, weight: .bold))
                            .tracking(0.8)
                            .foregroundColor(.rhFG2)
                            .padding(.vertical, 8)
                            .padding(.horizontal, 10)
                            .background(Color.rhBG)

                            ForEach(allTimes) { t in
                                HStack {
                                    Text("#\(t.carNumber)")
                                        .font(.system(size: 13, weight: .heavy))
                                        .foregroundColor(.rhBrand)
                                        .frame(width: 44, alignment: .leading)
                                    Text(t.sectionCode ?? "—")
                                        .frame(width: 36, alignment: .leading)
                                    Text(formatElapsed(Double(t.elapsedSeconds ?? "")))
                                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                                        .foregroundColor(.rhFG)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    Text(t.marshalName ?? "—")
                                        .font(.system(size: 10))
                                        .foregroundColor(.rhFG2)
                                        .frame(width: 70, alignment: .leading)
                                        .lineLimit(1)
                                    boardBadge(t)
                                        .frame(width: 50, alignment: .trailing)
                                }
                                .font(.system(size: 12))
                                .padding(.vertical, 8)
                                .padding(.horizontal, 10)
                                .background(t.isJumpStart.value ? Color.rhRedLight :
                                            t.isDnf.value     ? Color.rhAmberLight :
                                            Color.clear)
                                Divider().overlay(Color.rhBorder)
                            }
                        }
                        .background(Color.rhSurface)
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.rhBorder))
                    }
                }
                .rhCard()
            }
            .padding(14)
        }
        .background(Color.rhBG.ignoresSafeArea())
        .onAppear {
            Task { await loadAll(initial: true) }
            pollTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
                Task { await loadAll(initial: false) }
            }
        }
        .onDisappear {
            pollTimer?.invalidate(); pollTimer = nil
            toastTimer?.invalidate(); toastTimer = nil
        }

        // Toast overlay
        if let t = toast {
            VStack(spacing: 4) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundColor(.white)
                        .font(.system(size: 18))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Car #\(t.carNumber) finished \(t.section)")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.white)
                        Text("Time: \(t.elapsed)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(.white.opacity(0.85))
                    }
                    Spacer()
                    Button { withAnimation { toast = nil } } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.white.opacity(0.7))
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.rhGreen)
                .cornerRadius(12)
                .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .transition(.move(edge: .top).combined(with: .opacity))
            .animation(.spring(response: 0.35), value: toast?.id)
            .zIndex(10)
        }
        } // ZStack
    }

    private func loadAll(initial: Bool = false) async {
        if initial { isLoading = true }
        do {
            let r = try await APIService.shared.recentTimes()
            let fetched = r.times ?? []
            if initial {
                // seed known IDs — no toast on first load
                knownIDs = Set(fetched.map { $0.id })
            } else {
                // find any new entry
                for t in fetched {
                    let tid = t.id
                    guard !knownIDs.contains(tid) else { continue }
                    knownIDs.insert(tid)
                    let sec   = t.sectionCode ?? "SS"
                    let car   = t.carNumber
                    let elapsed = formatElapsed(Double(t.elapsedSeconds ?? "") ?? 0)
                    DispatchQueue.main.async {
                        withAnimation {
                            toast = FinishToast(carNumber: car, section: sec, elapsed: elapsed)
                        }
                        toastTimer?.invalidate()
                        toastTimer = Timer.scheduledTimer(withTimeInterval: 6, repeats: false) { _ in
                            withAnimation { toast = nil }
                        }
                    }
                    break // show one at a time; next poll catches the rest
                }
            }
            allTimes = fetched
        } catch {}
        if initial { isLoading = false }
    }

    @ViewBuilder
    private func boardBadge(_ t: FFTime) -> some View {
        timeStatusPill(t)
    }
}
