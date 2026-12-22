import SwiftUI

/// Strip under the top bar: no signal / times waiting to sync / refused / to check.
/// Hidden when online with nothing waiting. Tap to see the times kept on the phone.
struct OfflineBanner: View {
    @ObservedObject var vm: MarshalViewModel
    @ObservedObject private var net = Connectivity.shared
    @State private var open = false

    private var waiting: Int { vm.outbox.filter { $0.state == .pending }.count }
    private var refused: Int { vm.outbox.filter { $0.state == .error }.count }
    private var check:   Int { vm.outbox.filter { $0.state == .check }.count }

    private func plural(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }

    var body: some View {
        if !net.online || !vm.outbox.isEmpty {
            let (bg, text): (Color, String) = {
                if !net.online {
                    return (.rhFG, waiting > 0
                        ? "NO SIGNAL · \(plural(waiting, "time")) saved on phone · keep recording"
                        : "NO SIGNAL · times are saved on this phone and sent when signal returns")
                }
                if vm.syncing || waiting > 0 { return (.rhBrand, "Sending \(plural(waiting, "saved time")) to the server…") }
                if refused > 0 { return (.rhRed, "\(plural(refused, "time")) refused by the server · tap to see") }
                return (.rhAmber, "\(plural(check, "synced time")) to check · tap to see")
            }()
            Button { open = true } label: {
                HStack(spacing: 8) {
                    if vm.syncing { ProgressView().tint(.white).scaleEffect(0.7) }
                    Text(text).font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !vm.outbox.isEmpty {
                        Text("VIEW").font(.system(size: 12, weight: .heavy)).foregroundColor(.white)
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(bg)
            }
            .buttonStyle(.plain)
            .sheet(isPresented: $open) { OutboxSheet(vm: vm, online: net.online) }
        }
    }
}

private struct OutboxSheet: View {
    @ObservedObject var vm: MarshalViewModel
    let online: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var confirmRemove: String?

    var body: some View {
        NavigationStack {
            List {
                SwiftUI.Section {
                    Text(online ? "Sent automatically. Anything marked below needs a look."
                                : "No signal. These are kept on the phone, even if the app is closed, and sent when signal returns.")
                        .font(.footnote).foregroundColor(.secondary)
                }
                if vm.outbox.isEmpty {
                    Text("Nothing waiting.").foregroundColor(.secondary)
                }
                ForEach(vm.outbox.sorted { $0.capturedAt < $1.capturedAt }) { p in
                    row(p)
                }
            }
            .navigationTitle("Times saved on this phone")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Close") { dismiss() } }
                if vm.outbox.contains(where: { $0.isWaiting }) {
                    ToolbarItem(placement: .cancellationAction) { Button("Send now") { vm.retrySync() } }
                }
            }
        }
    }

    private func row(_ p: PendingTime) -> some View {
        let (tag, color): (String, Color) = {
            switch p.state {
            case .pending: return ("WAITING", .rhBrand)
            case .error:   return ("REFUSED", .rhRed)
            case .check:   return ("CHECK", .rhAmber)
            }
        }()
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("#\(p.car)").font(.system(size: 16, weight: .heavy))
                Text("\(p.sectionCode) \(p.kindLabel)").font(.system(size: 13, weight: .bold)).foregroundColor(.secondary)
                Spacer()
                Text(tag).font(.system(size: 11, weight: .heavy)).foregroundColor(color)
            }
            Text(String(TimeSync.shared.formatServer(p.capturedAt).dropFirst(11)))
                .font(.system(size: 18, weight: .bold, design: .monospaced))
            if let note = p.note { Text(note).font(.caption).foregroundColor(.secondary) }
            if p.state != .pending {
                Button(confirmRemove == p.id ? "Tap again to remove"
                       : (p.state == .check ? "Done, remove" : "Remove")) {
                    if confirmRemove == p.id { vm.discardPending(p.id); confirmRemove = nil }
                    else { confirmRemove = p.id }
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundColor(.rhRed)
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }
}
