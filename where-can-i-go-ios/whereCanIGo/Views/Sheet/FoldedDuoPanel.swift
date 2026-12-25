import SwiftUI
import UIKit

/// 120fps floating card used exclusively on Folded iPhone Duo.
/// Replaces the side-strip `UITabBarController` sheet hack so the trailing
/// Liquid Glass vertical tab rail and `homeButton` sit in their own sibling
/// column with guaranteed `0.00pt` horizontal alignment.
struct FoldedDuoFloatingCard<Header: View, Content: View>: UIViewControllerRepresentable {
    let tabs: [PanelTab]
    let selection: PanelTab
    let panelState: PanelState
    let maxHeight: CGFloat
    let fullHeight: CGFloat
    let heightTracker: FloatingHeightTracker
    let onStateChanged: (PanelState) -> Void
    let onAdjustPanelState: (AccessibilityAdjustmentDirection) -> Void
    @ViewBuilder let header: () -> Header
    @ViewBuilder let content: (PanelTab) -> Content

    func makeUIViewController(context: Context) -> FoldedDuoFloatingCardController<Header, Content> {
        FoldedDuoFloatingCardController(
            tabs: tabs,
            selection: selection,
            panelState: panelState,
            maxHeight: maxHeight,
            fullHeight: fullHeight,
            heightTracker: heightTracker,
            onStateChanged: onStateChanged,
            onAdjustPanelState: onAdjustPanelState,
            header: header,
            content: content
        )
    }

    func updateUIViewController(
        _ controller: FoldedDuoFloatingCardController<Header, Content>,
        context: Context
    ) {
        controller.update(
            tabs: tabs,
            selection: selection,
            panelState: panelState,
            maxHeight: maxHeight,
            fullHeight: fullHeight,
            heightTracker: heightTracker,
            onStateChanged: onStateChanged,
            onAdjustPanelState: onAdjustPanelState,
            header: header,
            content: content
        )
    }

    static func dismantleUIViewController(
        _ controller: FoldedDuoFloatingCardController<Header, Content>,
        coordinator: ()
    ) {
        controller.tearDown()
    }
}

private final class FoldedDuoPassThroughView: UIView {
    var activeHitFrameProvider: (() -> CGRect)?

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let provider = activeHitFrameProvider else {
            return super.point(inside: point, with: event)
        }
        return provider().contains(point)
    }
}

private final class FoldedDuoGrabberView: UIView {
    var onAdjust: ((AccessibilityAdjustmentDirection) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityTraits = [.adjustable]
        accessibilityLabel = String(localized: "Resize panel")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func accessibilityIncrement() {
        onAdjust?(.increment)
    }

    override func accessibilityDecrement() {
        onAdjust?(.decrement)
    }
}

final class FoldedDuoFloatingCardController<Header: View, Content: View>: UIViewController, UIGestureRecognizerDelegate {
    private let layoutState = PanelSheetLayoutState()
    private var tabs: [PanelTab]
    private var selectedTab: PanelTab
    private var panelState: PanelState
    private var maxHeight: CGFloat
    private var fullHeight: CGFloat
    private var heightTracker: FloatingHeightTracker
    private var onStateChanged: (PanelState) -> Void
    private var onAdjustPanelState: (AccessibilityAdjustmentDirection) -> Void
    private var headerBuilder: () -> Header
    private var contentBuilder: (PanelTab) -> Content

    private let passThroughView = FoldedDuoPassThroughView()
    private let shadowView = UIView()
    private let contentClipView = UIView()
    private let materialView = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let solidView = UIView()
    private let tabContainer = UIView()
    private var hosts: [UIHostingController<AnyView>] = []
    private lazy var headerHost = UIHostingController(rootView: makeHeaderView())
    private let grabberView = FoldedDuoGrabberView()
    private let grabberCapsule = UIView()

    private var panGesture: UIPanGestureRecognizer?
    private var isDragging = false
    private var dragStartHeight: CGFloat = PanelState.foldedDuoLowHeight
    private var currentHeight: CGFloat = PanelState.foldedDuoLowHeight
    private var targetHeight: CGFloat = PanelState.foldedDuoLowHeight
    private var velocity: CGFloat = 0
    private var displayLink: CADisplayLink?
    private var lastTickTimestamp: CFTimeInterval = 0
    private var didInitializeHeight = false

    private var lastSettledContentHeight: CGFloat = 0
    private var headerNaturalHeight: CGFloat = 0
    private var lastMeasuredWidth: CGFloat = 0
    private var lastContentSizeCategory: UIContentSizeCategory?
    private var lastShadowBounds: CGRect = .zero
    private var pendingTrackerHeight: CGFloat?
    private var isTrackerFlushScheduled = false
    private var isTornDown = false

    private final class DisplayLinkProxy: NSObject {
        weak var owner: FoldedDuoFloatingCardController?
        init(owner: FoldedDuoFloatingCardController) { self.owner = owner }
        @objc func tick(_ link: CADisplayLink) {
            owner?.handleDisplayLinkTick(link)
        }
    }

    init(
        tabs: [PanelTab],
        selection: PanelTab,
        panelState: PanelState,
        maxHeight: CGFloat,
        fullHeight: CGFloat,
        heightTracker: FloatingHeightTracker,
        onStateChanged: @escaping (PanelState) -> Void,
        onAdjustPanelState: @escaping (AccessibilityAdjustmentDirection) -> Void,
        header: @escaping () -> Header,
        content: @escaping (PanelTab) -> Content
    ) {
        self.tabs = tabs
        self.selectedTab = selection
        self.panelState = panelState
        self.maxHeight = maxHeight
        self.fullHeight = fullHeight
        self.heightTracker = heightTracker
        self.onStateChanged = onStateChanged
        self.onAdjustPanelState = onAdjustPanelState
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
    }

    override func loadView() {
        view = passThroughView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        passThroughView.activeHitFrameProvider = { [weak self] in
            self?.contentClipView.frame ?? .zero
        }

        shadowView.backgroundColor = .clear
        shadowView.isUserInteractionEnabled = false
        shadowView.layer.cornerCurve = .continuous
        shadowView.layer.cornerRadius = PanelState.floatingExpandedCornerRadius
        shadowView.layer.shadowColor = UIColor.black.cgColor
        shadowView.layer.shadowRadius = 16
        shadowView.layer.shadowOffset = CGSize(width: 0, height: 6)
        view.addSubview(shadowView)

        contentClipView.backgroundColor = .clear
        contentClipView.clipsToBounds = true
        contentClipView.layer.cornerCurve = .continuous
        contentClipView.layer.cornerRadius = PanelState.floatingExpandedCornerRadius
        contentClipView.layer.borderWidth = 0.5
        view.addSubview(contentClipView)

        materialView.isUserInteractionEnabled = false
        contentClipView.addSubview(materialView)

        solidView.backgroundColor = .systemBackground
        solidView.isUserInteractionEnabled = false
        solidView.alpha = 0
        contentClipView.addSubview(solidView)

        tabContainer.backgroundColor = .clear
        tabContainer.clipsToBounds = true
        contentClipView.addSubview(tabContainer)

        addChild(headerHost)
        headerHost.view.backgroundColor = .clear
        headerHost.safeAreaRegions = []
        contentClipView.addSubview(headerHost.view)
        headerHost.didMove(toParent: self)

        grabberView.isUserInteractionEnabled = false
        grabberView.onAdjust = { [weak self] direction in
            self?.onAdjustPanelState(direction)
        }
        grabberCapsule.backgroundColor = .tertiaryLabel
        grabberCapsule.layer.cornerRadius = 2.5
        grabberCapsule.layer.cornerCurve = .continuous
        grabberCapsule.isUserInteractionEnabled = false
        grabberView.addSubview(grabberCapsule)
        contentClipView.addSubview(grabberView)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        pan.cancelsTouchesInView = true
        view.addGestureRecognizer(pan)
        panGesture = pan

        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: FoldedDuoFloatingCardController, _) in
            self.updateChromeStyle()
        }

        rebuildHosts()
        updateChromeStyle()

        let initial = PanelState.foldedDuoHeight(for: panelState, maxHeight: maxHeight, fullHeight: fullHeight)
        currentHeight = initial
        targetHeight = initial
        lastSettledContentHeight = max(0, initial - headerNaturalHeight)
        layoutState.compactStatsOverride = initial < 410
        didInitializeHeight = true
        scheduleTrackerUpdate(initial)
        applyLayout()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        guard !isTornDown else { return }
        _ = updateHeaderMeasurementIfNeeded(force: false)
        applyLayout()
    }

    func update(
        tabs: [PanelTab],
        selection: PanelTab,
        panelState: PanelState,
        maxHeight: CGFloat,
        fullHeight: CGFloat,
        heightTracker: FloatingHeightTracker,
        onStateChanged: @escaping (PanelState) -> Void,
        onAdjustPanelState: @escaping (AccessibilityAdjustmentDirection) -> Void,
        header: @escaping () -> Header,
        content: @escaping (PanelTab) -> Content
    ) {
        let tabsChanged = self.tabs != tabs
        let stateChanged = self.panelState != panelState
        let boundsChanged = abs(self.maxHeight - maxHeight) > 0.5 || abs(self.fullHeight - fullHeight) > 0.5

        self.tabs = tabs
        self.selectedTab = selection
        self.panelState = panelState
        self.maxHeight = maxHeight
        self.fullHeight = fullHeight
        self.heightTracker = heightTracker
        self.onStateChanged = onStateChanged
        self.onAdjustPanelState = onAdjustPanelState
        self.headerBuilder = header
        self.contentBuilder = content

        guard isViewLoaded, !isTornDown else { return }

        grabberView.onAdjust = { [weak self] direction in
            self?.onAdjustPanelState(direction)
        }

        if tabsChanged {
            rebuildHosts()
        } else {
            refreshTabHostRoots()
            updateSelectedTabVisibility()
        }

        headerHost.rootView = makeHeaderView()
        let measuredChanged = updateHeaderMeasurementIfNeeded(force: true)

        let nextTarget = PanelState.foldedDuoHeight(for: panelState, maxHeight: maxHeight, fullHeight: fullHeight)
        if !didInitializeHeight {
            currentHeight = nextTarget
            targetHeight = nextTarget
            didInitializeHeight = true
            scheduleTrackerUpdate(nextTarget)
            applyLayout()
        } else if !isDragging {
            targetHeight = nextTarget
            if stateChanged {
                if UIAccessibility.isReduceMotionEnabled {
                    stopSpring()
                    currentHeight = nextTarget
                    velocity = 0
                    scheduleTrackerUpdate(nextTarget)
                    applyLayout()
                } else {
                    startSpring()
                }
            } else if boundsChanged || measuredChanged {
                if displayLink == nil || displayLink?.isPaused == true {
                    currentHeight = nextTarget
                    scheduleTrackerUpdate(nextTarget)
                }
                applyLayout()
            }
        } else if measuredChanged {
            applyLayout()
        }
    }

    func tearDown() {
        guard !isTornDown else { return }
        isTornDown = true
        stopSpring()
        displayLink?.invalidate()
        displayLink = nil
        panGesture?.isEnabled = false
        passThroughView.activeHitFrameProvider = nil
        for host in hosts {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        hosts.removeAll()
        headerHost.willMove(toParent: nil)
        headerHost.view.removeFromSuperview()
        headerHost.removeFromParent()
    }

    // MARK: - Hosting & Layout

    private func makeHeaderView() -> AnyView {
        AnyView(headerBuilder())
    }

    private func makeTabView(_ tab: PanelTab) -> AnyView {
        AnyView(
            contentBuilder(tab)
                .environment(\.panelSheetLayoutState, layoutState)
        )
    }

    private func rebuildHosts() {
        for host in hosts {
            host.willMove(toParent: nil)
            host.view.removeFromSuperview()
            host.removeFromParent()
        }
        hosts.removeAll()

        for tab in tabs {
            let host = UIHostingController(rootView: makeTabView(tab))
            host.view.backgroundColor = .clear
            host.safeAreaRegions = []
            addChild(host)
            tabContainer.addSubview(host.view)
            host.didMove(toParent: self)
            hosts.append(host)
        }
        updateSelectedTabVisibility()
    }

    private func refreshTabHostRoots() {
        guard hosts.count == tabs.count else {
            rebuildHosts()
            return
        }
        for (index, tab) in tabs.enumerated() {
            hosts[index].rootView = makeTabView(tab)
        }
    }

    private func updateSelectedTabVisibility() {
        let selectedIndex = tabs.firstIndex(of: selectedTab) ?? 0
        for (index, host) in hosts.enumerated() {
            let isSelected = index == selectedIndex
            host.view.isHidden = !isSelected
            host.view.isUserInteractionEnabled = isSelected
        }
    }

    private func updateChromeStyle() {
        let isDark = traitCollection.userInterfaceStyle == .dark
        shadowView.layer.shadowOpacity = isDark ? 0.35 : 0.14
        contentClipView.layer.borderColor = UIColor.label
            .withAlphaComponent(isDark ? 0.14 : 0.08)
            .cgColor
    }

    @discardableResult
    private func updateHeaderMeasurementIfNeeded(force: Bool) -> Bool {
        let width = view.bounds.width
        guard width > 0 else { return false }
        let category = traitCollection.preferredContentSizeCategory
        if !force && abs(width - lastMeasuredWidth) < 0.5 && category == lastContentSizeCategory && headerNaturalHeight > 0 {
            return false
        }
        lastMeasuredWidth = width
        lastContentSizeCategory = category
        let measured = headerHost.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        let nextHeight = ceil(max(0, measured.height))
        guard abs(nextHeight - headerNaturalHeight) > 0.5 else { return false }
        headerNaturalHeight = nextHeight
        return true
    }

    private func applyLayout() {
        let width = view.bounds.width
        let containerHeight = view.bounds.height
        guard width > 0, containerHeight > 0 else { return }

        let visibleHeight = max(120, min(maxHeight + 48, currentHeight))
        let cardFrame = CGRect(
            x: 0,
            y: containerHeight - visibleHeight,
            width: width,
            height: visibleHeight
        )

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        if shadowView.frame != cardFrame {
            shadowView.frame = cardFrame
        }
        if contentClipView.frame != cardFrame {
            contentClipView.frame = cardFrame
        }
        let shadowBounds = shadowView.bounds
        if shadowBounds != lastShadowBounds {
            shadowView.layer.shadowPath = UIBezierPath(
                roundedRect: shadowBounds,
                cornerRadius: PanelState.floatingExpandedCornerRadius
            ).cgPath
            lastShadowBounds = shadowBounds
        }

        let cardBounds = contentClipView.bounds
        materialView.frame = cardBounds
        solidView.frame = cardBounds

        let mediumHeight = PanelState.foldedDuoHeight(for: .medium, maxHeight: maxHeight, fullHeight: fullHeight)
        let solidRange = max(1, maxHeight - mediumHeight)
        let solidProgress = min(1, max(0, (visibleHeight - mediumHeight) / solidRange))
        solidView.alpha = solidProgress

        let headerFrame = CGRect(x: 0, y: 0, width: width, height: headerNaturalHeight)
        if headerHost.view.frame != headerFrame {
            headerHost.view.frame = headerFrame
        }

        grabberView.frame = CGRect(x: 0, y: 0, width: width, height: 18)
        grabberCapsule.frame = CGRect(x: (width - 36) / 2, y: 6, width: 36, height: 5)

        let topY = headerNaturalHeight
        let availableContentHeight = max(0, visibleHeight - topY)
        let tabContainerFrame = CGRect(x: 0, y: topY, width: width, height: availableContentHeight)
        if tabContainer.frame != tabContainerFrame {
            tabContainer.frame = tabContainerFrame
        }

        // Keep host view height fixed during active drags/springs for zero-relayout 120fps,
        // and sync to visible content height once settled so scrolling reaches the bottom.
        let isAnimating = isDragging || (displayLink != nil && displayLink?.isPaused == false)
        let hostHeight: CGFloat
        if isAnimating {
            hostHeight = max(lastSettledContentHeight, max(0, maxHeight - topY), availableContentHeight)
        } else {
            hostHeight = availableContentHeight
            lastSettledContentHeight = availableContentHeight
        }
        let hostFrame = CGRect(x: 0, y: 0, width: width, height: hostHeight)
        for host in hosts {
            if host.view.frame != hostFrame {
                host.view.frame = hostFrame
            }
        }

        CATransaction.commit()

        updateCompactStatsIfNeeded(visibleHeight: visibleHeight)
    }

    private func updateCompactStatsIfNeeded(visibleHeight: CGFloat) {
        let lowThreshold = PanelState.foldedDuoLowHeight + 1
        let isCollapsing = !isDragging && targetHeight <= lowThreshold
        let nextCompact: Bool
        if !isDragging && targetHeight <= lowThreshold && visibleHeight <= lowThreshold {
            nextCompact = true
        } else if let computed = PanelStatsHysteresis.nextCompactState(
            current: layoutState.compactStatsOverride,
            visibleHeight: visibleHeight,
            isCollapsingToLow: isCollapsing
        ) {
            nextCompact = computed
        } else {
            return
        }
        guard nextCompact != layoutState.compactStatsOverride else { return }
        let animated = didInitializeHeight && !UIAccessibility.isReduceMotionEnabled
        Task { @MainActor [weak self] in
            guard let self, !self.isTornDown else { return }
            if animated {
                withAnimation(.spring(duration: 0.38, bounce: 0.08)) {
                    self.layoutState.compactStatsOverride = nextCompact
                }
            } else {
                self.layoutState.compactStatsOverride = nextCompact
            }
        }
    }

    private func scheduleTrackerUpdate(_ height: CGFloat) {
        guard height.isFinite else { return }
        pendingTrackerHeight = height
        guard !isTrackerFlushScheduled else { return }
        isTrackerFlushScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isTrackerFlushScheduled = false
            guard !self.isTornDown, let latest = self.pendingTrackerHeight else { return }
            if abs(self.heightTracker.height - latest) >= 0.25 {
                self.heightTracker.height = latest
            }
        }
    }

    private func setTrackerHeightImmediate(_ height: CGFloat) {
        guard height.isFinite else { return }
        pendingTrackerHeight = height
        if abs(heightTracker.height - height) >= 0.25 {
            heightTracker.height = height
        }
    }

    // MARK: - Drag & 120fps Spring Physics

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === panGesture, let pan = gestureRecognizer as? UIPanGestureRecognizer else {
            return true
        }
        let locationInCard = pan.location(in: contentClipView)
        guard contentClipView.bounds.contains(locationInCard) else { return false }

        if let hitView = contentClipView.hitTest(locationInCard, with: nil),
           shouldRejectPan(for: hitView) {
            return false
        }

        let velocity = pan.velocity(in: contentClipView)
        guard abs(velocity.y) > abs(velocity.x) * 1.2 else { return false }

        let headerBandHeight = max(headerNaturalHeight, 64)
        if locationInCard.y >= 0 && locationInCard.y <= headerBandHeight {
            return true
        }

        if currentHeight <= PanelState.foldedDuoLowHeight + 20 && velocity.y < 0 {
            return true
        }
        return false
    }

    private func shouldRejectPan(for view: UIView) -> Bool {
        var current: UIView? = view
        while let candidate = current, candidate !== contentClipView {
            if candidate is UITextField || candidate is UITextView || candidate is UISearchBar {
                return true
            }
            if candidate is UIControl && candidate.isDescendant(of: headerHost.view) {
                return true
            }
            current = candidate.superview
        }
        return false
    }

    @objc private func handlePan(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            stopSpring()
            isDragging = true
            dragStartHeight = currentHeight
            velocity = 0

        case .changed:
            let translationY = pan.translation(in: view).y
            let rawHeight = dragStartHeight - translationY
            currentHeight = PanelState.foldedDuoRubberBandedHeight(
                rawHeight,
                maxHeight: maxHeight,
                fullHeight: fullHeight
            )
            setTrackerHeightImmediate(currentHeight)
            applyLayout()

        case .ended, .cancelled, .failed:
            isDragging = false
            let gestureVelocityY = pan.velocity(in: view).y
            let predictedHeight = currentHeight - gestureVelocityY * 0.18
            let destination = PanelState.foldedDuoClosestState(
                to: predictedHeight,
                maxHeight: maxHeight,
                fullHeight: fullHeight
            )
            targetHeight = PanelState.foldedDuoHeight(
                for: destination,
                maxHeight: maxHeight,
                fullHeight: fullHeight
            )
            velocity = -gestureVelocityY
            if UIAccessibility.isReduceMotionEnabled {
                currentHeight = targetHeight
                velocity = 0
                setTrackerHeightImmediate(currentHeight)
                applyLayout()
            } else {
                startSpring()
            }
            if destination != panelState {
                panelState = destination
                let notify = onStateChanged
                Task { @MainActor in
                    notify(destination)
                }
            }

        default:
            break
        }
    }

    private func startSpring() {
        lastTickTimestamp = 0
        if displayLink == nil {
            let link = CADisplayLink(target: DisplayLinkProxy(owner: self), selector: #selector(DisplayLinkProxy.tick(_:)))
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
            link.add(to: .main, forMode: .common)
            displayLink = link
        }
        displayLink?.isPaused = false
    }

    private func stopSpring() {
        displayLink?.isPaused = true
        lastTickTimestamp = 0
    }

    private func handleDisplayLinkTick(_ link: CADisplayLink) {
        guard !isTornDown else {
            tearDown()
            return
        }
        let dt: CGFloat
        if lastTickTimestamp == 0 {
            dt = CGFloat(link.targetTimestamp - link.timestamp)
        } else {
            dt = CGFloat(link.timestamp - lastTickTimestamp)
        }
        lastTickTimestamp = link.timestamp

        let step = PanelState.springStep(
            position: currentHeight,
            velocity: velocity,
            target: targetHeight,
            deltaTime: dt
        )
        currentHeight = step.position
        velocity = step.velocity
        setTrackerHeightImmediate(currentHeight)
        applyLayout()

        if step.isSettled {
            stopSpring()
            applyLayout()
        }
    }
}

/// Native Liquid Glass vertical tab rail for Folded iPhone Duo.
/// Placed directly inside the same `VStack(alignment: .center)` as `homeButton`
/// so horizontal centers match to `0.00pt` by construction.
struct FoldedDuoVerticalTabBar: View {
    let tabs: [PanelTab]
    @Binding var selection: PanelTab
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var selectionNamespace

    private let itemHeight: CGFloat = 50
    private let verticalPadding: CGFloat = 6

    var body: some View {
        VStack(spacing: 0) {
            ForEach(tabs, id: \.self) { tab in
                let isSelected = selection == tab
                Button {
                    select(tab)
                } label: {
                    ZStack {
                        if isSelected {
                            Capsule()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.18 : 0.12))
                                .frame(width: 44, height: itemHeight)
                                .matchedGeometryEffect(id: "foldedTabSelection", in: selectionNamespace)
                        }
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(isSelected ? Color.blue : Color.primary)
                            .frame(width: PanelState.foldedDuoRailWidth, height: itemHeight)
                            .contentShape(Rectangle())
                    }
                    .frame(width: PanelState.foldedDuoRailWidth, height: itemHeight)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.localizedTitle)
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(.vertical, verticalPadding)
        .frame(width: PanelState.foldedDuoRailWidth)
        .coordinateSpace(name: "foldedTabRail")
        .simultaneousGesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .named("foldedTabRail"))
                .onChanged { value in
                    let y = value.location.y - verticalPadding
                    let index = Int(floor(y / itemHeight))
                    guard tabs.indices.contains(index) else { return }
                    let tab = tabs[index]
                    if tab != selection {
                        select(tab)
                    }
                }
        )
        .glassEffect(.regular.interactive(), in: .capsule)
        .sensoryFeedback(.selection, trigger: selection)
    }

    private func select(_ tab: PanelTab) {
        withAnimation(.spring(duration: 0.3, bounce: 0.15)) {
            selection = tab
        }
    }
}
