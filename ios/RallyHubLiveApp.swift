import SwiftUI
import UIKit

@main
struct RallyHubLiveApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.light)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        OrientationLock.mask
    }
}

/// Lets a screen force an orientation (e.g. the driver COM panel runs in landscape).
enum OrientationLock {
    static var mask: UIInterfaceOrientationMask = .allButUpsideDown

    /// Locks the app to `mask` and rotates to `rotateTo` right away.
    static func set(_ mask: UIInterfaceOrientationMask, rotateTo: UIInterfaceOrientationMask) {
        self.mask = mask
        guard let scene = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .first(where: { $0.activationState == .foregroundActive })
              ?? UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        scene.windows.first?.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: rotateTo)) { _ in }
    }

    static func landscape() { set(.landscape, rotateTo: .landscapeRight) }

    /// Back to the normal behaviour, rotating to portrait.
    static func unlock() {
        set(.allButUpsideDown, rotateTo: .portrait)
    }
}
