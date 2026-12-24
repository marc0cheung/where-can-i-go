import SwiftUI
import UIKit

/// Replaces the system sheet's default glass with a fully clear background so
/// the map shows through the side strip. Restores the default when disabled.
struct ClearSheetBackgroundEffect: UIViewRepresentable {
    var isEnabled: Bool

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.isEnabled = isEnabled
        uiView.apply()
    }

    final class ProbeView: UIView {
        var isEnabled = false
        private let clearEffect = UIColorEffect(color: .clear)

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            // Fold transitions can replace the presentation's detents/effects
            // after updateUIView and didMoveToWindow have already run.
            apply()
        }

        private var hasApplied = false
        private weak var appliedSheet: UISheetPresentationController?

        func apply() {
            guard window != nil, isEnabled || hasApplied else { return }
            var responder: UIResponder? = self
            while let current = responder {
                if let sheet = (current as? UIViewController)?.sheetPresentationController {
                    if isEnabled {
                        // Track applied sheet + nil check so we don't re-assign on every layout pass
                        // if UIKit copies `UIColorEffect` internally.
                        let needsUpdate = !hasApplied || appliedSheet !== sheet || sheet.backgroundEffect == nil
                        if needsUpdate {
                            sheet.backgroundEffect = clearEffect
                            for detent in sheet.detents {
                                detent.backgroundEffect = clearEffect
                            }
                            hasApplied = true
                            appliedSheet = sheet
                        }
                    } else if hasApplied {
                        hasApplied = false
                        appliedSheet = nil
                        sheet.backgroundEffect = nil
                        for detent in sheet.detents {
                            detent.backgroundEffect = nil
                        }
                    }
                    return
                }
                responder = current.next
            }
        }
    }
}

/// Lays out a tab's content in side-strip mode: below the overlaid sheet
/// header, with a clear tab container, and clipped to the sheet body's rounded
/// bottom corners so wide rows never spill into the strip. No-op when disabled.
struct SideStripTabContentLayout: ViewModifier {
    var isEnabled: Bool
    var topInset: CGFloat
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        Group {
            if isEnabled {
                content
                    .padding(.top, topInset)
                    .mask {
                        UnevenRoundedRectangle(
                            bottomLeadingRadius: cornerRadius, bottomTrailingRadius: cornerRadius,
                            style: .continuous
                        )
                        .padding(.top, topInset)
                        .ignoresSafeArea(.container, edges: .bottom)
                    }
            } else {
                content
            }
        }
        .background(ClearTabContainerBackground(isEnabled: isEnabled))
    }
}

/// The tab bar controller behind a SwiftUI `TabView` and each tab's view
/// controller paint an opaque system background across the whole sheet,
/// including the side strip. Placed inside a tab's content, this clears both
/// so only the SwiftUI background (which respects the safe area) is drawn and
/// the native tab bar floats over the map in the strip.
struct ClearTabContainerBackground: UIViewRepresentable {
    var isEnabled: Bool

    func makeUIView(context: Context) -> ProbeView { ProbeView() }

    func updateUIView(_ uiView: ProbeView, context: Context) {
        uiView.isEnabled = isEnabled
        uiView.apply()
    }

    final class ProbeView: UIView {
        var isEnabled = false
        private var hasCleared = false
        private var originalContentBackground: UIColor?
        private var originalTabBarBackground: UIColor?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            apply()
        }

        func apply() {
            guard window != nil, isEnabled || hasCleared else { return }
            var responder: UIResponder? = self
            while let current = responder, !(current is UIViewController) {
                responder = current.next
            }
            guard let tabContent = responder as? UIViewController,
                  let tabBarController = tabContent.tabBarController else { return }
            if isEnabled {
                if !hasCleared {
                    originalContentBackground = tabContent.view.backgroundColor
                    originalTabBarBackground = tabBarController.view.backgroundColor
                }
                if tabContent.view.backgroundColor != .clear {
                    tabContent.view.backgroundColor = .clear
                }
                if tabBarController.view.backgroundColor != .clear {
                    tabBarController.view.backgroundColor = .clear
                }
                hasCleared = true
            } else {
                tabContent.view.backgroundColor = originalContentBackground ?? .systemBackground
                tabBarController.view.backgroundColor = originalTabBarBackground ?? .systemBackground
                originalContentBackground = nil
                originalTabBarBackground = nil
                hasCleared = false
            }
        }
    }
}

/// Hosts Folded iPhone Duo's `CountryDetailCard` and `homeButton` inside
/// `UISheetPresentationController.containerView`, **above** `presentedView`.
/// This prevents the invisible top 88pt reserve of the side-strip sheet from
/// swallowing taps on `"..."`, `"x"`, the card body, and the home button, and
/// aligns the home button directly over the vertical `UITabBar` pill using
/// public `UIView` geometry.
struct SideStripContainerOverlay<Card: View, Home: View>: UIViewControllerRepresentable {
    var showsCard: Bool
    var showsHome: Bool
    var sideStripTopInset: CGFloat
    var sideStripWidth: CGFloat
    @ViewBuilder var card: () -> Card
    @ViewBuilder var home: () -> Home

    func makeUIViewController(context: Context) -> SideStripContainerOverlayController<Card, Home> {
        SideStripContainerOverlayController(
            showsCard: showsCard,
            showsHome: showsHome,
            sideStripTopInset: sideStripTopInset,
            sideStripWidth: sideStripWidth,
            card: card,
            home: home
        )
    }

    func updateUIViewController(_ controller: SideStripContainerOverlayController<Card, Home>, context: Context) {
        controller.update(
            showsCard: showsCard,
            showsHome: showsHome,
            sideStripTopInset: sideStripTopInset,
            sideStripWidth: sideStripWidth,
            card: card,
            home: home
        )
    }

    static func dismantleUIViewController(
        _ controller: SideStripContainerOverlayController<Card, Home>,
        coordinator: ()
    ) {
        controller.tearDown()
    }
}

/// Resolves the visible vertical `UITabBar` glass capsule rect inside Folded
/// iPhone Duo's full-height side-strip `UITabBar` using public `UIView` geometry.
enum SideStripPillGeometry {
    struct Candidate {
        let rect: CGRect
        let isVisualEffect: Bool
        let cornerRadius: CGFloat
    }

    nonisolated private static func isValidRect(_ rect: CGRect) -> Bool {
        !rect.isNull
            && !rect.isEmpty
            && rect.origin.x.isFinite
            && rect.origin.y.isFinite
            && rect.size.width.isFinite
            && rect.size.height.isFinite
            && rect.size.width > 0
            && rect.size.height > 0
    }

    static func resolvePillRect(
        iconRects: [CGRect],
        candidates: [Candidate],
        tabBarFrame: CGRect
    ) -> CGRect? {
        let validIcons = iconRects.filter(isValidRect)
        let validCandidates = candidates.filter { isValidRect($0.rect) }

        if validIcons.count >= 2 {
            let iconUnion = validIcons.reduce(CGRect.null) { $0.union($1) }
            if isValidRect(iconUnion),
               iconUnion.height > iconUnion.width * 1.3,
               iconUnion.width <= 72 {
                let matching = validCandidates.filter { candidate in
                    let r = candidate.rect
                    return r.width >= max(36, iconUnion.width - 2)
                        && r.width <= 72
                        && r.height >= iconUnion.height + 4
                        && r.height <= iconUnion.height + 68
                        && r.minY <= iconUnion.minY + 2
                        && r.maxY >= iconUnion.maxY - 2
                        && abs(r.midX - iconUnion.midX) <= 6
                }
                if let best = matching.max(by: { lhs, rhs in
                    let lhsPreferred = lhs.isVisualEffect || lhs.cornerRadius >= 16
                    let rhsPreferred = rhs.isVisualEffect || rhs.cornerRadius >= 16
                    if lhsPreferred != rhsPreferred { return !lhsPreferred && rhsPreferred }
                    return (lhs.rect.width * lhs.rect.height) < (rhs.rect.width * rhs.rect.height)
                }) {
                    return best.rect
                }
                return CGRect(
                    x: iconUnion.midX - 24,
                    y: iconUnion.minY - 16,
                    width: 48,
                    height: iconUnion.height + 32
                )
            }
        }

        let verticalCapsules = validCandidates.filter { candidate in
            let r = candidate.rect
            return (candidate.isVisualEffect || candidate.cornerRadius >= 16)
                && r.width >= 38
                && r.width <= 72
                && r.height >= 140
                && r.height <= 260
        }
        if let best = verticalCapsules.max(by: {
            ($0.rect.width * $0.rect.height) < ($1.rect.width * $1.rect.height)
        }) {
            return best.rect
        }

        return nil
    }
}

final class SideStripContainerOverlayController<Card: View, Home: View>: UIViewController {
    private var showsCard: Bool
    private var showsHome: Bool
    private var sideStripTopInset: CGFloat
    private var sideStripWidth: CGFloat
    private var cardBuilder: () -> Card
    private var homeBuilder: () -> Home

    private final class PassThroughOverlayView: UIView {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            return hit === self ? nil : hit
        }
    }

    private final class DisplayLinkProxy: NSObject {
        weak var owner: SideStripContainerOverlayController?
        init(owner: SideStripContainerOverlayController) { self.owner = owner }
        @objc func tick() { owner?.handleDisplayLinkTick() }
    }

    private let overlayView = PassThroughOverlayView()
    private lazy var cardHost = UIHostingController(rootView: AnyView(cardBuilder()))
    private lazy var homeHost = UIHostingController(rootView: AnyView(homeBuilder()))

    private weak var attachedContainer: UIView?
    private weak var attachedPresentedView: UIView?
    private weak var attachedSheet: UISheetPresentationController?
    private var centerObservation: NSKeyValueObservation?
    private var boundsObservation: NSKeyValueObservation?
    private var displayLink: CADisplayLink?
    private var settledFrames = 0
    private var lastPresentedFrame: CGRect = .zero
    private var isTornDown = false

    init(
        showsCard: Bool,
        showsHome: Bool,
        sideStripTopInset: CGFloat,
        sideStripWidth: CGFloat,
        card: @escaping () -> Card,
        home: @escaping () -> Home
    ) {
        self.showsCard = showsCard
        self.showsHome = showsHome
        self.sideStripTopInset = sideStripTopInset
        self.sideStripWidth = sideStripWidth
        self.cardBuilder = card
        self.homeBuilder = home
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        displayLink?.invalidate()
        centerObservation?.invalidate()
        boundsObservation?.invalidate()
        overlayView.removeFromSuperview()
    }

    override func loadView() {
        let view = UIView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        self.view = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        overlayView.backgroundColor = .clear
        overlayView.autoresizingMask = [.flexibleWidth, .flexibleHeight]

        cardHost.view.backgroundColor = .clear
        homeHost.view.backgroundColor = .clear
        cardHost.safeAreaRegions = []
        homeHost.safeAreaRegions = []

        overlayView.addSubview(cardHost.view)
        overlayView.addSubview(homeHost.view)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        attachIfNeeded()
        layoutOverlay()
        scheduleTracking()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        overlayView.isHidden = true
        displayLink?.isPaused = true
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if view.window == nil {
            overlayView.isHidden = true
            return
        }
        attachIfNeeded()
        layoutOverlay()
        scheduleTracking()
    }

    func update(
        showsCard: Bool,
        showsHome: Bool,
        sideStripTopInset: CGFloat,
        sideStripWidth: CGFloat,
        card: @escaping () -> Card,
        home: @escaping () -> Home
    ) {
        self.showsCard = showsCard
        self.showsHome = showsHome
        self.sideStripTopInset = sideStripTopInset
        self.sideStripWidth = sideStripWidth
        self.cardBuilder = card
        self.homeBuilder = home

        if isViewLoaded {
            cardHost.rootView = AnyView(cardBuilder())
            homeHost.rootView = AnyView(homeBuilder())
            if view.window != nil {
                overlayView.isHidden = false
                attachIfNeeded()
                layoutOverlay()
                scheduleTracking()
            } else {
                overlayView.isHidden = true
            }
        }
    }

    func tearDown() {
        isTornDown = true
        displayLink?.invalidate()
        displayLink = nil
        centerObservation?.invalidate()
        centerObservation = nil
        boundsObservation?.invalidate()
        boundsObservation = nil
        overlayView.removeFromSuperview()
        attachedContainer = nil
        attachedPresentedView = nil
        attachedSheet = nil
    }

    private func findSheetPresentationController() -> UISheetPresentationController? {
        var responder: UIResponder? = self
        while let current = responder {
            if let sheet = (current as? UIViewController)?.sheetPresentationController {
                return sheet
            }
            responder = current.next
        }
        return nil
    }

    private func findVerticalTabBar(in root: UIView?) -> UITabBar? {
        guard let root else { return nil }
        if let tabBar = root as? UITabBar, !tabBar.isHidden, tabBar.alpha > 0.01 {
            return tabBar
        }
        for subview in root.subviews {
            if let found = findVerticalTabBar(in: subview) {
                return found
            }
        }
        return nil
    }

    private func presentationRect(of view: UIView, in container: UIView) -> CGRect {
        let viewLayer = view.layer.presentation() ?? view.layer
        let containerLayer = container.layer.presentation() ?? container.layer
        let rect = viewLayer.convert(viewLayer.bounds, to: containerLayer)
        if rect.origin.x.isFinite, rect.origin.y.isFinite,
           rect.size.width.isFinite, rect.size.height.isFinite,
           rect.size.width > 0, rect.size.height > 0 {
            return rect
        }
        return view.convert(view.bounds, to: container)
    }

    /// Finds the visible vertical tab bar pill rect in `containerView` coordinates
    /// using only public `UIView` geometry and presentation layers.
    private func verticalTabBarPillRect(in container: UIView) -> CGRect? {
        guard let presentedView = attachedPresentedView else { return nil }
        if let tabBar = findVerticalTabBar(in: presentedView) {
            let tabBarFrame = presentationRect(of: tabBar, in: container)
            if tabBarFrame.width > 0, tabBarFrame.height > 0,
               let resolved = resolvePillRect(in: tabBar, container: container, minXFilter: nil, fallbackFrame: tabBarFrame) {
                return resolved
            }
        }

        // On iOS 27 Folded iPhone Duo, SwiftUI renders the side-strip vertical
        // tab bar as a floating platter (not inside `UITabBar`) inside the
        // trailing safe-area strip. Scan `presentedView` strictly within the strip bounds.
        let safeTrailing = container.effectiveUserInterfaceLayoutDirection == .rightToLeft
            ? container.safeAreaInsets.left
            : container.safeAreaInsets.right
        let effectiveStrip = max(sideStripWidth, safeTrailing, max(0, presentedView.bounds.width - view.bounds.width))
        guard effectiveStrip > 20 else { return nil }
        let stripMinX = container.bounds.width - effectiveStrip - 8
        return resolvePillRect(in: presentedView, container: container, minXFilter: stripMinX, fallbackFrame: .zero)
    }

    private func resolvePillRect(
        in root: UIView,
        container: UIView,
        minXFilter: CGFloat?,
        fallbackFrame: CGRect
    ) -> CGRect? {
        var imageIconRects: [CGRect] = []
        var controlIconRects: [CGRect] = []
        var candidates: [SideStripPillGeometry.Candidate] = []

        func inspect(_ view: UIView) {
            guard !view.isHidden, view.alpha > 0.01 else { return }
            let r = presentationRect(of: view, in: container)
            let inStrip = minXFilter.map { r.minX >= $0 } ?? true
            if inStrip {
                if let imageView = view as? UIImageView,
                   imageView.image != nil,
                   (10...48).contains(r.width),
                   (10...48).contains(r.height) {
                    imageIconRects.append(r)
                } else if view is UIControl,
                          (24...72).contains(r.width),
                          (24...72).contains(r.height) {
                    controlIconRects.append(r)
                }
                candidates.append(
                    SideStripPillGeometry.Candidate(
                        rect: r,
                        isVisualEffect: view is UIVisualEffectView,
                        cornerRadius: view.layer.cornerRadius
                    )
                )
            }
            for child in view.subviews {
                inspect(child)
            }
        }

        for subview in root.subviews {
            inspect(subview)
        }

        let iconRects = imageIconRects.count >= 2 ? imageIconRects : controlIconRects
        return SideStripPillGeometry.resolvePillRect(
            iconRects: iconRects,
            candidates: candidates,
            tabBarFrame: fallbackFrame
        )
    }

    private func attachIfNeeded() {
        guard !isTornDown, view.window != nil else { return }
        guard let sheet = findSheetPresentationController(),
              let container = sheet.containerView,
              let presented = sheet.presentedView else {
            return
        }
        if overlayView.superview !== container {
            overlayView.frame = container.bounds
            container.addSubview(overlayView)
            attachedContainer = container
            attachedSheet = sheet
        }
        if container.subviews.last !== overlayView {
            container.bringSubviewToFront(overlayView)
        }
        overlayView.isHidden = false

        if attachedPresentedView !== presented {
            centerObservation?.invalidate()
            boundsObservation?.invalidate()
            attachedPresentedView = presented
            centerObservation = presented.observe(\.center, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    self?.handleGeometryChange()
                }
            }
            boundsObservation = presented.observe(\.bounds, options: [.new]) { [weak self] _, _ in
                Task { @MainActor [weak self] in
                    self?.handleGeometryChange()
                }
            }
        }
    }

    private func handleGeometryChange() {
        guard !isTornDown, view.window != nil else { return }
        layoutOverlay()
        scheduleTracking()
    }

    private func scheduleTracking() {
        guard !isTornDown, view.window != nil else { return }
        settledFrames = 0
        if displayLink == nil {
            let link = CADisplayLink(target: DisplayLinkProxy(owner: self), selector: #selector(DisplayLinkProxy.tick))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        displayLink?.isPaused = false
    }

    private func handleDisplayLinkTick() {
        guard !isTornDown else {
            tearDown()
            return
        }
        guard view.window != nil, let presented = attachedPresentedView, let container = attachedContainer else {
            displayLink?.isPaused = true
            return
        }
        layoutOverlay()
        let currentFrame = presented.layer.presentation()?.convert(
            presented.layer.presentation()?.bounds ?? presented.bounds,
            to: container.layer.presentation() ?? container.layer
        ) ?? presented.frame
        let hasAnimations = !(presented.layer.animationKeys() ?? []).isEmpty
        if !hasAnimations && abs(currentFrame.minY - lastPresentedFrame.minY) < 0.25 && abs(currentFrame.height - lastPresentedFrame.height) < 0.25 {
            settledFrames += 1
            if settledFrames >= 3 {
                displayLink?.isPaused = true
            }
        } else {
            settledFrames = 0
        }
        lastPresentedFrame = currentFrame
    }

    private func layoutOverlay() {
        guard !isTornDown,
              let container = attachedContainer,
              let presented = attachedPresentedView else {
            return
        }
        if container.subviews.last !== overlayView {
            container.bringSubviewToFront(overlayView)
        }
        if overlayView.frame != container.bounds {
            overlayView.frame = container.bounds
        }

        let presentationLayer = presented.layer.presentation() ?? presented.layer
        let containerLayer = container.layer.presentation() ?? container.layer
        let presentedFrame = presentationLayer.convert(presentationLayer.bounds, to: containerLayer)
        let cardTopY = presentedFrame.minY + max(0, sideStripTopInset)
        let topLimit = container.safeAreaInsets.top + 8
        let safeTrailing = container.effectiveUserInterfaceLayoutDirection == .rightToLeft
            ? container.safeAreaInsets.left
            : container.safeAreaInsets.right
        let effectiveStrip = max(sideStripWidth, safeTrailing)

        // 1. CountryDetailCard above the visible card (left of side strip).
        cardHost.view.isHidden = !showsCard
        cardHost.view.isUserInteractionEnabled = showsCard
        if showsCard {
            let availableWidth = max(120, container.bounds.width - effectiveStrip)
            let measured = cardHost.sizeThatFits(in: CGSize(width: availableWidth, height: .greatestFiniteMagnitude))
            let cardHeight = ceil(max(0, measured.height))
            let cardY = max(topLimit, cardTopY - 12 - cardHeight)
            let cardFrame = CGRect(x: 0, y: cardY, width: availableWidth, height: cardHeight)
            if cardHost.view.frame != cardFrame {
                cardHost.view.frame = cardFrame
            }
        }

        // 2. Home button aligned precisely above the vertical UITabBar pill.
        homeHost.view.isHidden = !showsHome
        homeHost.view.isUserInteractionEnabled = showsHome
        if showsHome {
            let buttonSize: CGFloat = 44
            let scale = max(1, container.traitCollection.displayScale)
            let rawX: CGFloat
            let rawY: CGFloat
            if let pillRect = verticalTabBarPillRect(in: container) {
                rawX = min(max(0, pillRect.midX - buttonSize / 2), container.bounds.width - buttonSize)
                rawY = max(topLimit, pillRect.minY - 12 - buttonSize)
            } else {
                let fallbackTrailing = max(12, (effectiveStrip - buttonSize) / 2)
                rawX = max(0, container.bounds.width - fallbackTrailing - buttonSize)
                rawY = max(topLimit, cardTopY - 12 - buttonSize)
            }
            let homeX = (rawX * scale).rounded() / scale
            let homeY = (rawY * scale).rounded() / scale
            let homeFrame = CGRect(x: homeX, y: homeY, width: buttonSize, height: buttonSize)
            if homeHost.view.frame != homeFrame {
                homeHost.view.frame = homeFrame
            }
        }
    }
}
