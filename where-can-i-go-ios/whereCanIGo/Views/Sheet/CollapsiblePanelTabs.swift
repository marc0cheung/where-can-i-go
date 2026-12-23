import SwiftUI
import UIKit

@Observable
final class PanelSheetLayoutState {
    /// When non-nil (collapsible iPhone portrait sheet), overrides `OverviewTab`'s
    /// geometry-based compact-height check using presentation-synchronized height.
    var compactStatsOverride: Bool?
}

extension EnvironmentValues {
    @Entry var panelSheetLayoutState: PanelSheetLayoutState? = nil
}

/// Hosts the collapsible portrait sheet's background, header, and tab bar in one
/// UIKit container synchronized to `presentedView.layer.presentation()` via
/// `CADisplayLink` + KVO so grabber taps, flicks, and interactive drags animate smoothly.
struct CollapsiblePanelTabs<Header: View, Content: View>: UIViewControllerRepresentable {
    let tabs: [PanelTab]
    let selection: PanelTab
    let panelState: PanelState
    let portraitHeight: CGFloat
    let tracksVisibleHeight: Bool
    let onVisibleHeightChange: (CGFloat) -> Void
    let onSelect: (PanelTab) -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: (PanelTab) -> Content

    func makeUIViewController(context: Context) -> CollapsibleSheetViewController<Header, Content> {
        CollapsibleSheetViewController(
            tabs: tabs,
            selection: selection,
            panelState: panelState,
            portraitHeight: portraitHeight,
            tracksVisibleHeight: tracksVisibleHeight,
            onVisibleHeightChange: onVisibleHeightChange,
            onSelect: onSelect,
            header: header,
            content: content
        )
    }

    func updateUIViewController(_ controller: CollapsibleSheetViewController<Header, Content>, context: Context) {
        controller.update(
            tabs: tabs,
            selection: selection,
            panelState: panelState,
            portraitHeight: portraitHeight,
            tracksVisibleHeight: tracksVisibleHeight,
            onVisibleHeightChange: onVisibleHeightChange,
            onSelect: onSelect,
            header: header,
            content: content
        )
    }

    static func dismantleUIViewController(
        _ controller: CollapsibleSheetViewController<Header, Content>,
        coordinator: ()
    ) {
        controller.tearDown()
    }
}

final class CollapsibleSheetViewController<Header: View, Content: View>: UIViewController, UITabBarControllerDelegate {
    private let expandStatsThreshold: CGFloat = 410
    private let collapseStatsThreshold: CGFloat = 355

    private let layoutState = PanelSheetLayoutState()
    private var headerBuilder: () -> Header
    private var contentBuilder: (PanelTab) -> Content

    private var tabs: [PanelTab]
    private var selectedTab: PanelTab
    private var panelState: PanelState
    private var portraitHeight: CGFloat
    private var tracksVisibleHeight: Bool
    private var onVisibleHeightChange: (CGFloat) -> Void
    private var onSelect: (PanelTab) -> Void

    private let backgroundContainer = UIView()
    private let glassView = UIVisualEffectView(effect: UIGlassEffect(style: .regular))
    private let materialView = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let solidView = UIView()

    private let embeddedTabBarController = UITabBarController()
    private var hosts: [UIHostingController<AnyView>] = []
    private var tabMasks: [CALayer] = []

    private let headerContainer = UIView()
    private let headerMaskLayer = CALayer()
    private lazy var headerHost = UIHostingController(rootView: makeHeaderView())
    private var headerNaturalHeight: CGFloat = 0
    private var lastMeasuredWidth: CGFloat = 0
    private var lastContentSizeCategory: UIContentSizeCategory?
    private var needsTabContentRefresh = false
    private var needsHeaderRefresh = false
    private var pendingCompactStats: (compact: Bool, animated: Bool)?
    private var isCompactStatsFlushScheduled = false
    private var pendingVisibleHeightReport: CGFloat?
    private var isVisibleHeightReportScheduled = false

    private weak var attachedPresentedView: UIView?
    private var centerObservation: NSKeyValueObservation?
    private var boundsObservation: NSKeyValueObservation?
    private var displayLink: CADisplayLink?
    private var settledFrameCount = 0
    private var lastTickHeight: CGFloat = -1
    private var lastReportedVisibleHeight: CGFloat = -1
    private var isTornDown = false

    private final class DisplayLinkProxy: NSObject {
        weak var owner: CollapsibleSheetViewController?
        init(owner: CollapsibleSheetViewController) { self.owner = owner }
        @objc func tick() {
            owner?.displayLinkTick()
        }
    }

    init(
        tabs: [PanelTab],
        selection: PanelTab,
        panelState: PanelState,
        portraitHeight: CGFloat,
        tracksVisibleHeight: Bool,
        onVisibleHeightChange: @escaping (CGFloat) -> Void,
        onSelect: @escaping (PanelTab) -> Void,
        header: @escaping () -> Header,
        content: @escaping (PanelTab) -> Content
    ) {
        self.tabs = tabs
        self.selectedTab = selection
        self.panelState = panelState
        self.portraitHeight = portraitHeight
        self.tracksVisibleHeight = tracksVisibleHeight
        self.onVisibleHeightChange = onVisibleHeightChange
        self.onSelect = onSelect
        self.headerBuilder = header
        self.contentBuilder = content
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
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        // 1. Background layers (full sheet bounds, non-interactive).
        backgroundContainer.isUserInteractionEnabled = false
        backgroundContainer.frame = view.bounds
        backgroundContainer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(backgroundContainer)

        glassView.frame = backgroundContainer.bounds
        glassView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        glassView.clipsToBounds = true
        glassView.layer.cornerCurve = .continuous
        backgroundContainer.addSubview(glassView)

        materialView.frame = backgroundContainer.bounds
        materialView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backgroundContainer.addSubview(materialView)

        solidView.backgroundColor = .systemBackground
        solidView.frame = backgroundContainer.bounds
        solidView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        backgroundContainer.addSubview(solidView)

        // 2. Native UITabBarController owning selection and Liquid Glass lens.
        embeddedTabBarController.delegate = self
        embeddedTabBarController.tabBarMinimizeBehavior = .never
        embeddedTabBarController.view.backgroundColor = .clear
        let bar = embeddedTabBarController.tabBar
        bar.tintColor = .systemBlue
        bar.unselectedItemTintColor = .label
        let appearance = bar.standardAppearance.copy()
        for layout in [
            appearance.stackedLayoutAppearance,
            appearance.inlineLayoutAppearance,
            appearance.compactInlineLayoutAppearance
        ] {
            layout.normal.iconColor = .label
            layout.normal.titleTextAttributes = [.foregroundColor: UIColor.label]
            layout.selected.iconColor = .systemBlue
            layout.selected.titleTextAttributes = [.foregroundColor: UIColor.systemBlue]
        }
        bar.standardAppearance = appearance
        bar.scrollEdgeAppearance = appearance

        addChild(embeddedTabBarController)
        embeddedTabBarController.view.frame = view.bounds
        embeddedTabBarController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(embeddedTabBarController.view)
        embeddedTabBarController.didMove(toParent: self)

        // 3. Header container laid out at full natural height and revealed via mask.
        headerContainer.backgroundColor = .clear
        headerContainer.clipsToBounds = true
        headerMaskLayer.backgroundColor = UIColor.black.cgColor
        headerContainer.layer.mask = headerMaskLayer
        view.addSubview(headerContainer)

        addChild(headerHost)
        headerHost.view.backgroundColor = .clear
        headerContainer.addSubview(headerHost.view)
        headerHost.didMove(toParent: self)

        rebuildHosts()
        if let index = tabs.firstIndex(of: selectedTab) {
            embeddedTabBarController.selectedIndex = index
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        attachPresentationObserversIfNeeded()
        scheduleTracking()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        attachPresentationObserversIfNeeded()
        updateHeaderMeasurementIfNeeded(force: false)
        layoutHeaderAndTabMasks()
        guard view.window != nil else { return }
        applyPresentationHeight(currentVisibleHeight(), deferCallbacks: true)
        scheduleTracking()
    }

    func update(
        tabs: [PanelTab],
        selection: PanelTab,
        panelState: PanelState,
        portraitHeight: CGFloat,
        tracksVisibleHeight: Bool,
        onVisibleHeightChange: @escaping (CGFloat) -> Void,
        onSelect: @escaping (PanelTab) -> Void,
        header: @escaping () -> Header,
        content: @escaping (PanelTab) -> Content
    ) {
        let tabsChanged = self.tabs != tabs
        let panelStateChanged = self.panelState != panelState
        let portraitChanged = self.portraitHeight != portraitHeight

        self.tabs = tabs
        self.selectedTab = selection
        self.panelState = panelState
        self.portraitHeight = portraitHeight
        self.tracksVisibleHeight = tracksVisibleHeight
        self.onVisibleHeightChange = onVisibleHeightChange
        self.onSelect = onSelect
        self.headerBuilder = header
        self.contentBuilder = content

        let isIdle = displayLink == nil || displayLink?.isPaused == true
        let headerHeightChanged: Bool
        if isIdle {
            headerHost.rootView = makeHeaderView()
            headerHeightChanged = updateHeaderMeasurementIfNeeded(force: true)
            needsHeaderRefresh = false
        } else {
            headerHeightChanged = false
            needsHeaderRefresh = true
        }

        if tabsChanged {
            rebuildHosts()
            needsTabContentRefresh = false
        } else {
            // Update localized titles without reassigning `rootView` on active drag frames.
            for (tab, host) in zip(tabs, hosts) {
                let title = tab.localizedTitle
                if host.tabBarItem.title != title {
                    host.tabBarItem.title = title
                }
            }
            if isIdle {
                refreshTabHostRoots()
                needsTabContentRefresh = false
            } else {
                needsTabContentRefresh = true
            }
        }

        if let index = tabs.firstIndex(of: selection), embeddedTabBarController.selectedIndex != index {
            embeddedTabBarController.selectedIndex = index
        }

        if !tracksVisibleHeight {
            lastReportedVisibleHeight = -1
            pendingVisibleHeightReport = nil
        }

        if headerHeightChanged || panelStateChanged || portraitChanged || tabsChanged {
            layoutHeaderAndTabMasks()
            if view.window != nil {
                applyPresentationHeight(currentVisibleHeight(), deferCallbacks: true)
                scheduleTracking()
            }
        } else if tracksVisibleHeight, view.window != nil {
            let visibleHeight = currentVisibleHeight()
            reportVisibleHeightIfNeeded(visibleHeight, deferred: true)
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
        attachedPresentedView = nil
    }

    // MARK: - UITabBarControllerDelegate

    func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
        let index = tabBarController.selectedIndex
        if tabs.indices.contains(index) {
            onSelect(tabs[index])
        }
    }

    // MARK: - Hosts & Layout

    private func makeHeaderView() -> AnyView {
        AnyView(
            headerBuilder()
                .environment(\.panelSheetLayoutState, layoutState)
        )
    }

    private func makeTabView(_ tab: PanelTab) -> AnyView {
        AnyView(
            contentBuilder(tab)
                .environment(\.panelSheetLayoutState, layoutState)
        )
    }

    private func refreshTabHostRoots() {
        for (tab, host) in zip(tabs, hosts) {
            host.rootView = makeTabView(tab)
        }
    }

    private func rebuildHosts() {
        let newHosts = tabs.enumerated().map { index, tab -> UIHostingController<AnyView> in
            let host = UIHostingController(rootView: makeTabView(tab))
            host.view.backgroundColor = .clear
            host.tabBarItem = UITabBarItem(
                title: tab.localizedTitle,
                image: UIImage(systemName: tab.systemImage),
                tag: index
            )
            return host
        }
        let newMasks = newHosts.map { host -> CALayer in
            let mask = CALayer()
            mask.backgroundColor = UIColor.black.cgColor
            host.view.layer.mask = mask
            return mask
        }
        hosts = newHosts
        tabMasks = newMasks
        embeddedTabBarController.viewControllers = newHosts
        layoutHeaderAndTabMasks()
    }

    @discardableResult
    private func updateHeaderMeasurementIfNeeded(force: Bool) -> Bool {
        let width = view.bounds.width
        guard width > 0 else { return false }
        let category = traitCollection.preferredContentSizeCategory
        guard force || headerNaturalHeight == 0 || abs(width - lastMeasuredWidth) > 0.5 || category != lastContentSizeCategory else {
            return false
        }
        lastMeasuredWidth = width
        lastContentSizeCategory = category
        let measured = headerHost.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
        let rounded = ceil(measured)
        if rounded > 0, abs(rounded - headerNaturalHeight) > 0.5 {
            headerNaturalHeight = rounded
            return true
        }
        return false
    }

    private func layoutHeaderAndTabMasks() {
        let width = view.bounds.width
        guard width > 0 else { return }
        let headerFrame = CGRect(x: 0, y: 0, width: width, height: headerNaturalHeight)
        if headerContainer.frame != headerFrame {
            headerContainer.frame = headerFrame
        }
        if headerHost.view.frame != headerFrame {
            headerHost.view.frame = headerFrame
        }

        let maskHeight = max(view.bounds.height, portraitHeight, 1000)
        let tabMaskFrame = CGRect(x: 0, y: headerNaturalHeight, width: width, height: maskHeight)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (host, mask) in zip(hosts, tabMasks) {
            if host.additionalSafeAreaInsets.top != headerNaturalHeight {
                host.additionalSafeAreaInsets.top = headerNaturalHeight
            }
            if mask.frame != tabMaskFrame {
                mask.frame = tabMaskFrame
            }
        }
        CATransaction.commit()
    }

    // MARK: - Presentation-Layer Tracking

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

    private func findPresentedView() -> UIView? {
        findSheetPresentationController()?.presentedView
    }

    private var preferredSheetCornerRadius: CGFloat {
        if let radius = findSheetPresentationController()?.preferredCornerRadius,
           radius.isFinite,
           radius > 0 {
            return radius
        }
        return 55
    }

    private func hasActivePresentationAnimations(in window: UIWindow) -> Bool {
        var layer: CALayer? = (attachedPresentedView ?? view)?.layer
        while let current = layer {
            if let keys = current.animationKeys(), !keys.isEmpty {
                return true
            }
            if current === window.layer {
                break
            }
            layer = current.superlayer
        }
        if let keys = view.layer.animationKeys(), !keys.isEmpty {
            return true
        }
        return false
    }

    private func attachPresentationObserversIfNeeded() {
        guard !isTornDown, view.window != nil else { return }
        guard let presented = findPresentedView() else { return }
        guard attachedPresentedView !== presented else { return }

        centerObservation?.invalidate()
        boundsObservation?.invalidate()
        attachedPresentedView = presented

        centerObservation = presented.observe(\.center, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.handlePresentationGeometryEvent()
            }
        }
        boundsObservation = presented.observe(\.bounds, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                self?.handlePresentationGeometryEvent()
            }
        }
    }

    private func handlePresentationGeometryEvent() {
        guard !isTornDown else { return }
        applyPresentationHeight(currentVisibleHeight())
        scheduleTracking()
    }

    private func scheduleTracking() {
        guard !isTornDown, view.window != nil else { return }
        settledFrameCount = 0
        if displayLink == nil {
            let link = CADisplayLink(target: DisplayLinkProxy(owner: self), selector: #selector(DisplayLinkProxy.tick))
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        displayLink?.isPaused = false
    }

    private func flushPendingContentRefreshes() {
        if needsHeaderRefresh {
            headerHost.rootView = makeHeaderView()
            needsHeaderRefresh = false
            if updateHeaderMeasurementIfNeeded(force: true) {
                layoutHeaderAndTabMasks()
            }
        }
        if needsTabContentRefresh {
            refreshTabHostRoots()
            needsTabContentRefresh = false
        }
    }

    private func displayLinkTick() {
        guard !isTornDown else {
            tearDown()
            return
        }
        guard let window = view.window else {
            displayLink?.isPaused = true
            flushPendingContentRefreshes()
            return
        }
        let visibleHeight = currentVisibleHeight()
        applyPresentationHeight(visibleHeight, deferCallbacks: false)

        let hasActiveAnimations = hasActivePresentationAnimations(in: window)

        if !hasActiveAnimations && abs(visibleHeight - lastTickHeight) < 0.25 {
            settledFrameCount += 1
            if settledFrameCount >= 3 {
                displayLink?.isPaused = true
                flushPendingContentRefreshes()
                if tracksVisibleHeight {
                    reportVisibleHeightIfNeeded(visibleHeight, deferred: false, force: true)
                }
                if visibleHeight <= PanelState.compactLowHeight + 1 {
                    setCompactStats(true, animated: false, deferred: false)
                }
            }
        } else {
            settledFrameCount = 0
        }
        lastTickHeight = visibleHeight
    }

    private func currentVisibleHeight() -> CGFloat {
        guard let window = view.window, let targetView = attachedPresentedView ?? view else {
            return 0
        }
        let presentationLayer = targetView.layer.presentation() ?? targetView.layer
        let windowLayer = window.layer.presentation() ?? window.layer
        let frameInWindow = presentationLayer.convert(presentationLayer.bounds, to: windowLayer)
        return PanelVisibleHeightCalculator.computeVisibleHeight(
            frameInWindow: frameInWindow,
            windowBounds: window.bounds,
            bottomSafeAreaInset: window.safeAreaInsets.bottom
        )
    }

    // MARK: - Frame Interpolation

    private func applyPresentationHeight(_ visibleHeight: CGFloat, deferCallbacks: Bool = false) {
        let lowHeight = PanelState.compactLowHeight
        let mediumHeight = PanelState.compactMediumHeight
        let available = max(0, visibleHeight - lowHeight)
        let reveal = min(available / lowHeight, 1)
        let solid = min(max((visibleHeight - mediumHeight) / max(1, portraitHeight - mediumHeight), 0), 1)

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // Background layers
        let glassAlpha = 1 - reveal
        glassView.alpha = glassAlpha
        glassView.isHidden = glassAlpha <= 0.001
        glassView.layer.cornerRadius = min(max(view.bounds.height, visibleHeight) / 2, preferredSheetCornerRadius)

        materialView.alpha = reveal
        materialView.isHidden = reveal <= 0.001

        let solidAlpha = solid * reveal
        solidView.alpha = solidAlpha
        solidView.isHidden = solidAlpha <= 0.001

        // Header fades out cleanly before the mask reaches the dice/profile buttons.
        let headerAlpha = max(0, min(1, (reveal - 0.2) / 0.8))
        let isInteractive = reveal >= 0.99
        headerContainer.alpha = headerAlpha
        headerContainer.isHidden = headerAlpha <= 0.001
        headerContainer.isUserInteractionEnabled = isInteractive
        headerContainer.accessibilityElementsHidden = !isInteractive
        headerMaskLayer.frame = CGRect(
            x: 0,
            y: 0,
            width: view.bounds.width,
            height: min(headerNaturalHeight, available)
        )

        // Tab content hosts
        for host in hosts {
            host.view.alpha = reveal
            host.view.isUserInteractionEnabled = isInteractive
            host.view.accessibilityElementsHidden = !isInteractive
        }

        CATransaction.commit()

        // Avoid flipping OverviewTab's stat layout mid-collapse when heading to .low.
        let isCollapsingToLow = panelState == .low && visibleHeight > lowHeight + 1
        if !isCollapsingToLow {
            if let currentlyCompact = pendingCompactStats?.compact ?? layoutState.compactStatsOverride {
                if currentlyCompact && visibleHeight >= expandStatsThreshold {
                    setCompactStats(false, animated: true, deferred: deferCallbacks)
                } else if !currentlyCompact && visibleHeight <= collapseStatsThreshold {
                    setCompactStats(true, animated: true, deferred: deferCallbacks)
                }
            } else {
                setCompactStats(visibleHeight < expandStatsThreshold, animated: false, deferred: deferCallbacks)
            }
        }

        if tracksVisibleHeight {
            reportVisibleHeightIfNeeded(visibleHeight, deferred: deferCallbacks)
        }
    }

    private func reportVisibleHeightIfNeeded(_ visibleHeight: CGFloat, deferred: Bool, force: Bool = false) {
        guard force || abs(visibleHeight - lastReportedVisibleHeight) >= 0.5 else { return }
        lastReportedVisibleHeight = visibleHeight
        if deferred {
            pendingVisibleHeightReport = visibleHeight
            guard !isVisibleHeightReportScheduled else { return }
            isVisibleHeightReportScheduled = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isVisibleHeightReportScheduled = false
                guard !self.isTornDown, self.tracksVisibleHeight,
                      let height = self.pendingVisibleHeightReport else { return }
                self.pendingVisibleHeightReport = nil
                self.onVisibleHeightChange(height)
            }
        } else {
            pendingVisibleHeightReport = nil
            onVisibleHeightChange(visibleHeight)
        }
    }

    private func setCompactStats(_ compact: Bool, animated: Bool, deferred: Bool) {
        if deferred {
            guard pendingCompactStats?.compact != compact || (pendingCompactStats == nil && layoutState.compactStatsOverride != compact) else {
                return
            }
            pendingCompactStats = (compact, animated)
            guard !isCompactStatsFlushScheduled else { return }
            isCompactStatsFlushScheduled = true
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isCompactStatsFlushScheduled = false
                guard !self.isTornDown, let pending = self.pendingCompactStats else { return }
                self.pendingCompactStats = nil
                self.applyCompactStats(pending.compact, animated: pending.animated)
            }
        } else {
            pendingCompactStats = nil
            applyCompactStats(compact, animated: animated)
        }
    }

    private func applyCompactStats(_ compact: Bool, animated: Bool) {
        guard layoutState.compactStatsOverride != compact else { return }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            withAnimation(.spring(duration: 0.38, bounce: 0.08)) {
                layoutState.compactStatsOverride = compact
            }
        } else {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                layoutState.compactStatsOverride = compact
            }
        }
    }
}

enum PanelVisibleHeightCalculator {
    static func computeVisibleHeight(
        frameInWindow: CGRect,
        windowBounds: CGRect,
        bottomSafeAreaInset: CGFloat
    ) -> CGFloat {
        guard frameInWindow.origin.x.isFinite, frameInWindow.origin.y.isFinite,
              frameInWindow.size.width.isFinite, frameInWindow.size.height.isFinite,
              windowBounds.maxY.isFinite, bottomSafeAreaInset.isFinite else {
            return 0
        }
        let safeBottomY = windowBounds.maxY - max(0, bottomSafeAreaInset)
        let visibleTop = frameInWindow.minY
        let visibleBottom = min(frameInWindow.maxY, safeBottomY)
        return max(0, visibleBottom - visibleTop)
    }
}
