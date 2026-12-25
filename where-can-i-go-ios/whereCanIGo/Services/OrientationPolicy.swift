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

/// Shared orientation and Duo hardware-state coordinator reachable from
/// `AppDelegate`, `OrientationSceneDelegate`, `HingeObserver`, and SwiftUI
/// views even when SwiftUI wraps the scene delegate inside `AppSceneDelegate`.
@Observable
@MainActor
final class OrientationCoordinator {
    static let shared = OrientationCoordinator()
    private static let logger = Logger(subsystem: "com.marcocheung.whereCanIGo", category: "Orientation")
    @ObservationIgnored private var isHingeClosedByScene: [String: Bool] = [:]
    private(set) var isHingeClosed: Bool?
    private(set) var hasVerticalBarEdge: Bool = false

    private init() {}

    private func sceneKey(for scene: UIWindowScene) -> String {
        scene.session.persistentIdentifier
    }

    private func anyWindowHasSideStrip(in scene: UIWindowScene) -> Bool {
        scene.windows.contains { window in
            guard window.traitCollection.userInterfaceIdiom == .phone,
                  window.traitCollection.horizontalSizeClass == .compact else {
                return false
            }
            if #available(iOS 27.1, *) {
                return window.traitCollection.verticalBarEdge != .unspecified
            }
            let insets = window.safeAreaInsets
            let isRTL = window.effectiveUserInterfaceLayoutDirection == .rightToLeft
            let leading = isRTL ? insets.right : insets.left
            let trailing = isRTL ? insets.left : insets.right
            return trailing > 20 && leading < 1
        }
    }

    func updateVerticalBarEdge(isActive: Bool) {
        guard isActive != hasVerticalBarEdge else { return }
        hasVerticalBarEdge = isActive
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
    func updateHinge(isClosed: Bool) {
        if isClosed != isHingeClosed {
            isHingeClosed = isClosed
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            updateHinge(isClosed: isClosed, in: scene)
        }
    }

    @available(iOS 27.1, *)
    func updateHinge(isClosed: Bool, in scene: UIWindowScene) {
        let key = sceneKey(for: scene)
        let changedScene = isClosed != isHingeClosedByScene[key]
        let changedGlobal = isClosed != isHingeClosed
        guard changedScene || changedGlobal else { return }
        isHingeClosedByScene[key] = isClosed
        isHingeClosed = isClosed
        if changedScene {
            applySupportedOrientations(to: scene)
        }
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

/// Pure SwiftUI hardware & vertical-bar observer using iOS 27.1 official APIs
/// (`@Environment(\.toolbarVerticalEdge)` and `.onHingeChange`).
private struct FoldedDuoHardwareObserver: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content
                .modifier(VerticalBarEdgeObserver())
                .onHingeChange { _, newContext in
                    guard let hinge = newContext.hinge else { return }
                    OrientationCoordinator.shared.updateHinge(isClosed: hinge.status == .closed)
                }
                .onAppear {
                    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                        OrientationCoordinator.shared.enforceIfNeeded(for: scene)
                    }
                }
        } else {
            content.onAppear {
                for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                    OrientationCoordinator.shared.enforceIfNeeded(for: scene)
                }
            }
        }
    }
}

@available(iOS 27.1, *)
private struct VerticalBarEdgeObserver: ViewModifier {
    @Environment(\.toolbarVerticalEdge) private var toolbarVerticalEdge
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private func sync() {
        let active = horizontalSizeClass == .compact && toolbarVerticalEdge != nil
        OrientationCoordinator.shared.updateVerticalBarEdge(isActive: active)
    }

    func body(content: Content) -> some View {
        content
            .onAppear { sync() }
            .onChange(of: toolbarVerticalEdge) { _, _ in sync() }
            .onChange(of: horizontalSizeClass) { _, _ in sync() }
    }
}

extension View {
    func observeFoldedDuoHardware() -> some View {
        modifier(FoldedDuoHardwareObserver())
    }
}
