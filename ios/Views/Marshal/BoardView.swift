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
                        Text("ALL RECORDED TIMES").font(.caption2).foregroundColor(.rhFG2).tracking(1)
                        Spacer()
                        Button {
                            Task { await loadAll() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .foregroundColor(.rhGold)
                        }
                    }

                    if isLoading {
                        ProgressView().tint(.rhGold).frame(maxWidth: .infinity)
                    } else if allTimes.isEmpty {
                        Text("No times recorded yet")
                            .font(.caption)
                            .foregroundColor(.rhFG2)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 30)
                    } else {
                        VStack(spacing: 0) {
                            HStack {
                                Text("CAR").frame(width: 44, alignment: .leading)
                                Text("SS").frame(width: 36, alignment: .leading)
                                Text("TIME").frame(maxWidth: .infinity, alignment: .leading)
                                Text("MARSHAL").frame(width: 70, alignment: .leading)
                                Text("FLAG").frame(width: 50, alignment: .trailing)
                            }
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.rhFG2)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 10)
                            .background(Color.rhSurface2)

                            ForEach(allTimes) { t in
                                HStack {
                                    Text("#\(t.carNumber)")
                                        .fontWeight(.bold)
                                        .frame(width: 44, alignment: .leading)
                                    Text(t.sectionCode ?? "—")
                                        .frame(width: 36, alignment: .leading)
                                    Text(formatElapsed(Double(t.elapsedSeconds ?? "")))
                                        .font(.system(.caption, design: .monospaced))
                                        .fontWeight(.semibold)
                                        .foregroundColor(.rhGold)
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
                                .background(t.isJumpStart.value ? Color.rhRed.opacity(0.08) :
                                            t.isDnf.value     ? Color.rhAmber.opacity(0.06) :
                                            Color.clear)
                                Divider().overlay(Color.rhBorder)
                            }
                        }
                        .background(Color.rhSurface)
                        .cornerRadius(8)
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.rhBorder))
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
                        .foregroundColor(.rhGreen)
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
                .background(Color(red: 0.08, green: 0.45, blue: 0.25))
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

    private func loadAll(initial: Bool) async {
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
        if t.isJumpStart.value {
            Text("JUMP")
                .font(.system(size: 9, weight: .bold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color.rhRed)
                .foregroundColor(.white)
                .cornerRadius(4)
        } else if t.isDnf.value {
            Text("DNF")
                .font(.system(size: 9, weight: .bold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color.rhAmber)
                .foregroundColor(.black)
                .cornerRadius(4)
        } else {
            Text("OK")
                .font(.system(size: 9, weight: .bold))
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Color.rhGreen)
                .foregroundColor(.black)
                .cornerRadius(4)
        }
    }
}
