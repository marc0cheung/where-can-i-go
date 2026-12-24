import SwiftUI
import UIKit
import OSLog

/// Orientation masks for foldable screens and devices without a hinge.
@MainActor
enum OrientationPolicy {
    static func supportedOrientations(
        for idiom: UIUserInterfaceIdiom, isHingeClosed: Bool? = nil
    ) -> UIInterfaceOrientationMask {
        if let isHingeClosed { return isHingeClosed ? .portrait : .all }
        return idiom == .pad ? .all : .allButUpsideDown
    }
}

/// Shared orientation coordinator reachable from `AppDelegate`,
/// `OrientationSceneDelegate`, and `HingeObserver` even when SwiftUI wraps the
/// scene delegate inside its internal `AppSceneDelegate`.
@MainActor
final class OrientationCoordinator {
    static let shared = OrientationCoordinator()
    private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "Orientation")
    private var isHingeClosedByScene: [String: Bool] = [:]

    private init() {}

    private func sceneKey(for scene: UIWindowScene) -> String {
        scene.session.persistentIdentifier
    }

    private func anyWindowHasSideStrip(in scene: UIWindowScene) -> Bool {
        scene.windows.contains { window in
            let insets = window.safeAreaInsets
            let isRTL = window.effectiveUserInterfaceLayoutDirection == .rightToLeft
            let leading = isRTL ? insets.right : insets.left
            let trailing = isRTL ? insets.left : insets.right
            return window.traitCollection.userInterfaceIdiom == .phone
                && window.traitCollection.horizontalSizeClass == .compact
                && trailing > 20
                && leading < 1
        }
    }

    func supportedOrientations(for windowScene: UIWindowScene) -> UIInterfaceOrientationMask {
        let idiom = windowScene.traitCollection.userInterfaceIdiom
        let recorded = isHingeClosedByScene[sceneKey(for: windowScene)]
        let effectiveClosed = recorded ?? (anyWindowHasSideStrip(in: windowScene) ? true : nil)
        return OrientationPolicy.supportedOrientations(for: idiom, isHingeClosed: effectiveClosed)
    }

    func supportedOrientations(for window: UIWindow?) -> UIInterfaceOrientationMask {
        if let scene = window?.windowScene {
            return supportedOrientations(for: scene)
        }
        let idiom = window?.traitCollection.userInterfaceIdiom ?? UIDevice.current.userInterfaceIdiom
        return OrientationPolicy.supportedOrientations(for: idiom)
    }

    @available(iOS 27.1, *)
    func updateHinge(isClosed: Bool, in scene: UIWindowScene) {
        let key = sceneKey(for: scene)
        guard isClosed != isHingeClosedByScene[key] else { return }
        isHingeClosedByScene[key] = isClosed
        applySupportedOrientations(to: scene)
    }

    func enforceIfNeeded(for scene: UIWindowScene) {
        let mask = supportedOrientations(for: scene)
        if mask == .portrait, scene.effectiveGeometry.interfaceOrientation.isLandscape {
            applySupportedOrientations(to: scene)
        }
    }

    private func applySupportedOrientations(to scene: UIWindowScene) {
        for window in scene.windows {
            var controller = window.rootViewController
            while let current = controller {
                current.setNeedsUpdateOfSupportedInterfaceOrientations()
                controller = current.presentedViewController
            }
        }
        let mask = supportedOrientations(for: scene)
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { error in
            Self.logger.error("Unable to update interface orientations: \(error.localizedDescription, privacy: .public)")
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        if connectingSceneSession.role == .windowApplication {
            configuration.delegateClass = OrientationSceneDelegate.self
        }
        return configuration
    }

    // Pre-iOS 27 path and fallback when SwiftUI wraps the scene delegate.
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        MainActor.assumeIsolated { OrientationCoordinator.shared.supportedOrientations(for: window) }
    }
}

final class OrientationSceneDelegate: NSObject, UIWindowSceneDelegate {
    @available(iOS 27.0, *)
    func supportedInterfaceOrientations(for windowScene: UIWindowScene) -> UIInterfaceOrientationMask {
        OrientationCoordinator.shared.supportedOrientations(for: windowScene)
    }

    func windowScene(_ windowScene: UIWindowScene, didUpdateEffectiveGeometry previousEffectiveGeometry: UIWindowScene.Geometry) {
        OrientationCoordinator.shared.enforceIfNeeded(for: windowScene)
    }
}

/// Reports hinge updates to the shared orientation coordinator without relying
/// on `scene.delegate` casting (SwiftUI wraps the delegate internally).
struct HingeObserver: UIViewRepresentable {
    final class ObserverView: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if let scene = window?.windowScene {
                OrientationCoordinator.shared.enforceIfNeeded(for: scene)
            }
        }
    }

    func makeUIView(context: Context) -> ObserverView {
        let view = ObserverView()
        view.isUserInteractionEnabled = false
        if #available(iOS 27.1, *) {
            view.addInteraction(UIHingeInteraction { interaction, update in
                // A nil hinge is a hierarchy change, not a fold or unfold event.
                guard let hinge = update.hinge, hinge.status != .unknown,
                      let scene = interaction.view?.window?.windowScene else { return }
                OrientationCoordinator.shared.updateHinge(isClosed: hinge.status == .closed, in: scene)
            })
        }
        return view
    }

    func updateUIView(_ uiView: ObserverView, context: Context) {}
}
