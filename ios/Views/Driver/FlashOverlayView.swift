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
            LinearGradient(colors: [Color.rhBrandDark, Color.rhNight], startPoint: .top, endPoint: .bottom)
                .opacity(0.97)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(spacing: 20) {
                // Header
                Text("FLYING FINISH")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white.opacity(0.6))
                    .tracking(5)

                // Section
                Text(result.sectionName ?? result.sectionCode ?? "")
                    .font(.system(size: 22, weight: .black))
                    .foregroundColor(.white)
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .background(Color.white.opacity(0.14))
                    .cornerRadius(12)

                // Time display
                if result.isDnf.value {
                    Text("DNF")
                        .font(.system(size: 72, weight: .black, design: .rounded))
                        .foregroundColor(.rhAmber)
                } else if let e = elapsed {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Text("\(minutes)")
                            .font(.system(size: 72, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                        Text(":")
                            .font(.system(size: 48, weight: .black, design: .monospaced))
                            .foregroundColor(.white.opacity(0.8))
                        Text(String(format: "%06.3f", seconds))
                            .font(.system(size: 48, weight: .black, design: .monospaced))
                            .foregroundColor(.white.opacity(0.8))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                } else {
                    Text("Recorded")
                        .font(.system(size: 48, weight: .black))
                        .foregroundColor(.white)
                }

                // Status badge
                if result.isDnf.value {
                    statusPill("DID NOT FINISH", bg: .rhAmber, fg: .white)
                } else if result.isJumpStart.value {
                    VStack(spacing: 8) {
                        statusPill("JUMP START FLAGGED", bg: .rhRed, fg: .white)
                        Text("Penalty may apply — contact clerk of course")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.65))
                    }
                } else if elapsed == nil {
                    statusPill("NO START TIME — FF ONLY", bg: .white.opacity(0.2), fg: .white)
                } else {
                    statusPill("PROVISIONAL TIME", bg: .rhGreen, fg: .white)
                    Text("Result is provisional pending confirmation")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.65))
                }

                // Dismiss hint
                Text("Tap anywhere to dismiss")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.4))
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
