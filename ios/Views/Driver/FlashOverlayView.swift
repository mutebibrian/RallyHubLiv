import SwiftUI

struct FlashOverlayView: View {
    let result: FFTime
    let onDismiss: () -> Void

    @State private var appear = false

    private var elapsed: Double? { Double(result.elapsedSeconds ?? "") }
    private var minutes: Int    { guard let e = elapsed else { return 0 }; return Int(e / 60) }
    private var seconds: Double { guard let e = elapsed else { return 0 }; return e.truncatingRemainder(dividingBy: 60) }

    var body: some View {
        ZStack {
            Color.black.opacity(0.93).ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(spacing: 20) {
                // Header
                Text("FLYING FINISH")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.rhFG2)
                    .tracking(5)

                // Section
                Text(result.sectionName ?? result.sectionCode ?? "")
                    .font(.system(size: 22, weight: .black))
                    .foregroundColor(.rhGold)

                // Time display
                if result.isDnf.value {
                    Text("DNF")
                        .font(.system(size: 72, weight: .black, design: .rounded))
                        .foregroundColor(.rhAmber)
                } else if let e = elapsed {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("\(minutes)")
                            .font(.system(size: 72, weight: .black, design: .monospaced))
                            .foregroundColor(.rhFG)
                        Text(":")
                            .font(.system(size: 48, weight: .black, design: .monospaced))
                            .foregroundColor(.rhFG2)
                        Text(String(format: "%06.3f", seconds))
                            .font(.system(size: 48, weight: .black, design: .monospaced))
                            .foregroundColor(.rhFG2)
                    }
                } else {
                    Text("Recorded")
                        .font(.system(size: 48, weight: .black))
                        .foregroundColor(.rhFG)
                }

                // Status badge
                if result.isDnf.value {
                    statusPill("DID NOT FINISH", bg: .rhAmber, fg: .black)
                } else if result.isJumpStart.value {
                    VStack(spacing: 8) {
                        statusPill("⚠️ JUMP START FLAGGED", bg: .rhRed, fg: .white)
                        Text("Penalty may apply — contact clerk of course")
                            .font(.caption)
                            .foregroundColor(.rhFG2)
                    }
                } else if elapsed == nil {
                    statusPill("NO START TIME — FF ONLY", bg: .rhBlue, fg: .white)
                } else {
                    statusPill("PROVISIONAL TIME", bg: .rhGreen, fg: .black)
                    Text("Result is provisional pending confirmation")
                        .font(.caption)
                        .foregroundColor(.rhFG2)
                }

                // Dismiss hint
                Text("Tap anywhere to dismiss")
                    .font(.caption2)
                    .foregroundColor(.rhFG2.opacity(0.4))
                    .padding(.top, 10)
            }
            .padding(30)
            .scaleEffect(appear ? 1 : 0.88)
            .opacity(appear ? 1 : 0)
        }
        .onAppear {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) {
                appear = true
            }
        }
    }

    @ViewBuilder
    private func statusPill(_ label: String, bg: Color, fg: Color) -> some View {
        Text(label)
            .font(.system(size: 14, weight: .bold))
            .foregroundColor(fg)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            .background(bg)
            .cornerRadius(20)
    }
}
