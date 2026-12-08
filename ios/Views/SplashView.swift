import SwiftUI

/// Animated splash. Starts with the logo at the same size and place as the
/// launch screen (LaunchLogo, 200 pt wide, centred) so the hand-over is seamless,
/// then grows the logo, fades in the tagline and runs a loading stripe.
struct SplashView: View {
    let onFinished: () -> Void

    @State private var logoScale: CGFloat = 1
    @State private var taglineOpacity: Double = 0
    @State private var sweep = false

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()

            Image("LaunchLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 200)
                .scaleEffect(logoScale)

            VStack(spacing: 4) {
                Text("LIVE STAGE TIMING")
                    .font(.system(size: 13, weight: .heavy))
                    .tracking(3)
                    .foregroundColor(.rhFG)
                Text("Marshal & Driver Portal")
                    .font(.system(size: 13))
                    .foregroundColor(.rhFG2)

                // Loading stripe sweeping left → right
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.rhBrandLight)
                    Capsule()
                        .fill(LinearGradient(colors: [.rhBrand, .rhRed], startPoint: .leading, endPoint: .trailing))
                        .frame(width: 64)
                        .offset(x: sweep ? 160 : -64)
                }
                .frame(width: 160, height: 4)
                .clipShape(Capsule())
                .padding(.top, 20)
            }
            .opacity(taglineOpacity)
            .offset(y: 150)
        }
        .onAppear {
            withAnimation(.easeOut(duration: 0.65)) { logoScale = 1.4 }
            withAnimation(.easeIn(duration: 0.35).delay(0.65)) { taglineOpacity = 1 }
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { sweep = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { onFinished() }
        }
    }
}
