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

@Observable
final class FloatingHeightTracker {
    var height: CGFloat

    init(initialHeight: CGFloat = PanelState.floatingMediumHeight) {
        self.height = initialHeight
    }
}

struct FloatingPanelConfig {
    let maxHeight: CGFloat
    let expandedCornerRadius: CGFloat
    let heightTracker: FloatingHeightTracker
    var appliesDuoCollapsedOffsets: Bool = false
    let onStateChanged: (PanelState) -> Void
    let onAdjustPanelState: (AccessibilityAdjustmentDirection) -> Void
}

/// Hosts the collapsible sheet's (or iPad floating panel's) background, header,
/// and tab bar in one UIKit container. In sheet mode it synchronizes to
/// `presentedView.layer.presentation()` via `CADisplayLink` + KVO; in floating
/// mode SwiftUI supplies the live interpolated height directly.
struct CollapsiblePanelTabs<Header: View, Content: View>: UIViewControllerRepresentable {
    let tabs: [PanelTab]
    let selection: PanelTab
    let panelState: PanelState
    let portraitHeight: CGFloat
    let tracksVisibleHeight: Bool
    var floatingConfig: FloatingPanelConfig?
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
            floatingConfig: floatingConfig,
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
            floatingConfig: floatingConfig,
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

private final class PanelPassThroughView: UIView {
    var activeHitFrameProvider: (() -> CGRect)?

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard let provider = activeHitFrameProvider else {
            return super.point(inside: point, with: event)
        }
        return provider().contains(point)
    }
}

private final class FloatingGrabberView: UIView {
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

final class CollapsibleSheetViewController<Header: View, Content: View>: UIViewController, UITabBarControllerDelegate, UIGestureRecognizerDelegate {
    private let layoutState = PanelSheetLayoutState()
    private var headerBuilder: () -> Header
    private var contentBuilder: (PanelTab) -> Content

    private var tabs: [PanelTab]
    private var selectedTab: PanelTab
    private var panelState: PanelState
    private var portraitHeight: CGFloat
    private var tracksVisibleHeight: Bool
    private var floatingConfig: FloatingPanelConfig?
    private var onVisibleHeightChange: (CGFloat) -> Void
    private var onSelect: (PanelTab) -> Void

    private let passThroughView = PanelPassThroughView()
    private let floatingShadowView = UIView()
    private let contentClipView = UIView()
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
    private let grabberView = FloatingGrabberView()
    private let grabberCapsule = UIView()
    private var floatingPanGesture: UIPanGestureRecognizer?
    private var isDraggingFloating = false
    private var isCancellingFloatingPan = false
    private var panTouchStartLocation: CGPoint?
    private var dragStartHeight: CGFloat = 0
    private var currentFloatingHeight: CGFloat = PanelState.floatingMediumHeight
    private var floatingVelocity: CGFloat = 0
    private var floatingTargetHeight: CGFloat = PanelState.floatingMediumHeight
    private var floatingDisplayLink: CADisplayLink?
    private var lastFloatingTickTimestamp: CFTimeInterval = 0
    private var lastFloatingMaxHeight: CGFloat = 0
    private var didInitializeFloatingHeight = false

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
    private var lastAppliedCornerRadius: CGFloat = -1
    private var lastShadowBounds: CGRect = .zero
    private var isTornDown = false

    private var isFloatingMode: Bool { floatingConfig != nil }

    private final class DisplayLinkProxy: NSObject {
        weak var owner: CollapsibleSheetViewController?
        init(owner: CollapsibleSheetViewController) { self.owner = owner }
        @objc func tick(_ link: CADisplayLink) {
            owner?.handleDisplayLinkTick(link)
        }
    }

    init(
        tabs: [PanelTab],
        selection: PanelTab,
        panelState: PanelState,
        portraitHeight: CGFloat,
        tracksVisibleHeight: Bool,
        floatingConfig: FloatingPanelConfig?,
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
        self.floatingConfig = floatingConfig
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
        floatingDisplayLink?.invalidate()
        centerObservation?.invalidate()
        boundsObservation?.invalidate()
    }

    override func loadView() {
        view = passThroughView
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear

        // Shadow backdrop sitting directly behind `contentClipView` so outer shadow
        // tracks the animated floating panel frame without clipping.
        floatingShadowView.backgroundColor = .clear
        floatingShadowView.isUserInteractionEnabled = false
        floatingShadowView.isHidden = true
        floatingShadowView.layer.cornerCurve = .continuous
        view.addSubview(floatingShadowView)

        // Container that clips background/header/tabs in floating mode while leaving
        // outer drop shadow unclipped on `floatingShadowView`.
        contentClipView.frame = view.bounds
        contentClipView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentClipView.backgroundColor = .clear
        contentClipView.layer.cornerCurve = .continuous
        view.addSubview(contentClipView)

        // 1. Background layers (full panel bounds, non-interactive).
        backgroundContainer.isUserInteractionEnabled = false
        backgroundContainer.frame = contentClipView.bounds
        backgroundContainer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentClipView.addSubview(backgroundContainer)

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
        embeddedTabBarController.view.frame = contentClipView.bounds
        embeddedTabBarController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentClipView.addSubview(embeddedTabBarController.view)
        embeddedTabBarController.didMove(toParent: self)

        // 3. Header container laid out at full natural height and revealed via mask.
        headerContainer.backgroundColor = .clear
        headerContainer.clipsToBounds = true
        headerMaskLayer.backgroundColor = UIColor.black.cgColor
        headerContainer.layer.mask = headerMaskLayer
        contentClipView.addSubview(headerContainer)

        addChild(headerHost)
        headerHost.view.backgroundColor = .clear
        headerContainer.addSubview(headerHost.view)
        headerHost.didMove(toParent: self)

        // 4. Grabber matching the system sheet indicator (visible in floating mode only).
        // Non-interactive so taps pass through to header controls and the collapsed tab bar;
        // VoiceOver still exposes it as an adjustable element, and `floatingPanGesture` on
        // `view` owns vertical resizing.
        grabberView.isUserInteractionEnabled = false
        grabberCapsule.backgroundColor = .tertiaryLabel
        grabberCapsule.layer.cornerRadius = 2.5
        grabberCapsule.layer.cornerCurve = .continuous
        grabberCapsule.isUserInteractionEnabled = false
        grabberView.addSubview(grabberCapsule)
        contentClipView.addSubview(grabberView)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleFloatingPan(_:)))
        pan.delegate = self
        pan.cancelsTouchesInView = true
        view.addGestureRecognizer(pan)
        floatingPanGesture = pan

        registerForTraitChanges(
            [UITraitUserInterfaceStyle.self, UITraitHorizontalSizeClass.self]
        ) { (self: CollapsibleSheetViewController, _) in
            self.updateFloatingChromeStyle()
            self.updateChildHostSizeClassOverrides()
        }

        configureModeAppearance()
        rebuildHosts()
        if let index = tabs.firstIndex(of: selectedTab) {
            embeddedTabBarController.selectedIndex = index
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !isFloatingMode else {
            syncFloatingFrameAndVisuals()
            return
        }
        attachPresentationObserversIfNeeded()
        scheduleTracking()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateHeaderMeasurementIfNeeded(force: false)
        if isFloatingMode {
            if !didInitializeFloatingHeight, let cfg = floatingConfig {
                didInitializeFloatingHeight = true
                currentFloatingHeight = PanelState.floatingHeight(for: panelState, maxHeight: cfg.maxHeight)
                floatingTargetHeight = currentFloatingHeight
                cfg.heightTracker.height = currentFloatingHeight
            }
            layoutFloatingContentFrame()
            layoutGrabber()
            layoutHeaderAndTabMasks()
            syncFloatingFrameAndVisuals()
            return
        }
        layoutGrabber()
        layoutHeaderAndTabMasks()
        attachPresentationObserversIfNeeded()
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
        floatingConfig: FloatingPanelConfig?,
        onVisibleHeightChange: @escaping (CGFloat) -> Void,
        onSelect: @escaping (PanelTab) -> Void,
        header: @escaping () -> Header,
        content: @escaping (PanelTab) -> Content
    ) {
        let modeChanged = (self.floatingConfig != nil) != (floatingConfig != nil)
        let tabsChanged = self.tabs != tabs
        let panelStateChanged = self.panelState != panelState
        let portraitChanged = self.portraitHeight != portraitHeight
        let maxHeightChanged = abs((floatingConfig?.maxHeight ?? 0) - lastFloatingMaxHeight) > 0.5

        self.tabs = tabs
        self.selectedTab = selection
        self.panelState = panelState
        self.portraitHeight = portraitHeight
        self.tracksVisibleHeight = tracksVisibleHeight
        self.floatingConfig = floatingConfig
        self.onVisibleHeightChange = onVisibleHeightChange
        self.onSelect = onSelect
        self.headerBuilder = header
        self.contentBuilder = content

        if modeChanged {
            if isFloatingMode {
                displayLink?.invalidate()
                displayLink = nil
                centerObservation?.invalidate()
                centerObservation = nil
                boundsObservation?.invalidate()
                boundsObservation = nil
                attachedPresentedView = nil
                didInitializeFloatingHeight = false
            } else {
                cancelFloatingPan(notifyOwner: false, deferCallback: false)
                stopFloatingSpring()
                lastFloatingMaxHeight = 0
                didInitializeFloatingHeight = false
            }
            configureModeAppearance()
            lastAppliedCornerRadius = -1
            lastShadowBounds = .zero
        }

        if isFloatingMode, let cfg = floatingConfig {
            if isDraggingFloating && maxHeightChanged {
                cancelFloatingPan(notifyOwner: true, deferCallback: true)
            }
            lastFloatingMaxHeight = cfg.maxHeight
            grabberView.onAdjust = cfg.onAdjustPanelState
            grabberView.accessibilityValue = Self.accessibilityValue(for: panelState)
            if !didInitializeFloatingHeight {
                didInitializeFloatingHeight = true
                currentFloatingHeight = PanelState.floatingHeight(for: panelState, maxHeight: cfg.maxHeight)
                floatingTargetHeight = currentFloatingHeight
                cfg.heightTracker.height = currentFloatingHeight
            }
        }

        let isAnimatingFloating = floatingDisplayLink != nil && floatingDisplayLink?.isPaused == false
        let isIdle: Bool
        if isFloatingMode {
            isIdle = !isDraggingFloating && !isAnimatingFloating
        } else {
            isIdle = displayLink == nil || displayLink?.isPaused == true
        }

        let headerHeightChanged: Bool
        if isIdle {
            if modeChanged || tabsChanged || needsHeaderRefresh {
                headerHost.rootView = makeHeaderView()
                needsHeaderRefresh = false
            }
            headerHeightChanged = updateHeaderMeasurementIfNeeded(force: false)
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
                if modeChanged || needsTabContentRefresh {
                    refreshTabHostRoots()
                    needsTabContentRefresh = false
                }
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

        if isFloatingMode, let cfg = floatingConfig {
            if headerHeightChanged || tabsChanged || modeChanged {
                layoutGrabber()
                layoutHeaderAndTabMasks()
            }
            let target = PanelState.floatingHeight(for: panelState, maxHeight: cfg.maxHeight)
            if panelStateChanged && !isDraggingFloating {
                animateFloatingHeight(to: target, initialVelocity: floatingVelocity)
            } else if maxHeightChanged && !isDraggingFloating && !isAnimatingFloating {
                currentFloatingHeight = target
                floatingTargetHeight = target
                syncFloatingFrameAndVisuals()
            } else if modeChanged || headerHeightChanged {
                syncFloatingFrameAndVisuals()
            }
        } else if headerHeightChanged || panelStateChanged || portraitChanged || tabsChanged || modeChanged {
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
        cancelFloatingPan(notifyOwner: false, deferCallback: true)
        stopFloatingSpring()
        floatingPanGesture?.isEnabled = false
        passThroughView.activeHitFrameProvider = nil
        displayLink?.invalidate()
        displayLink = nil
        centerObservation?.invalidate()
        centerObservation = nil
        boundsObservation?.invalidate()
        boundsObservation = nil
        attachedPresentedView = nil
    }

    private static func accessibilityValue(for state: PanelState) -> String {
        switch state {
        case .low: String(localized: "Collapsed")
        case .medium: String(localized: "Half height")
        case .high: String(localized: "Full height")
        }
    }

    private func configureModeAppearance() {
        if isFloatingMode {
            view.clipsToBounds = false
            passThroughView.activeHitFrameProvider = { [weak self] in
                guard let self else { return .zero }
                var frame = self.contentClipView.frame
                let tabOffsetX = self.embeddedTabBarController.view.frame.origin.x
                if tabOffsetX < 0 {
                    frame.origin.x += tabOffsetX
                    frame.size.width -= tabOffsetX
                }
                return frame
            }
            contentClipView.autoresizingMask = []
            contentClipView.clipsToBounds = true
            contentClipView.layer.borderWidth = 0.5
            floatingShadowView.isHidden = false
            // Force compact horizontal size class on the embedded tab bar controller so
            // iPad renders the iPhone-style bottom floating Liquid Glass tab bar pill.
            // Child tab hosts override back to the real size class so modal sheets
            // presented from tabs keep native iPad presentation sizing.
            embeddedTabBarController.traitOverrides.horizontalSizeClass = .compact
            updateChildHostSizeClassOverrides()
            grabberView.isHidden = false
            grabberView.onAdjust = floatingConfig?.onAdjustPanelState
            grabberView.accessibilityValue = Self.accessibilityValue(for: panelState)
            floatingPanGesture?.isEnabled = !isTornDown
            updateFloatingChromeStyle()
        } else {
            passThroughView.activeHitFrameProvider = nil
            floatingShadowView.isHidden = true
            floatingShadowView.layer.shadowOpacity = 0
            floatingShadowView.layer.shadowPath = nil
            contentClipView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            contentClipView.frame = view.bounds
            contentClipView.clipsToBounds = false
            contentClipView.layer.borderWidth = 0
            contentClipView.layer.cornerRadius = 0
            embeddedTabBarController.traitOverrides.horizontalSizeClass = .unspecified
            embeddedTabBarController.view.frame = contentClipView.bounds
            updateChildHostSizeClassOverrides()
            grabberView.isHidden = true
            grabberView.onAdjust = nil
            floatingPanGesture?.isEnabled = false
        }
    }

    private func updateChildHostSizeClassOverrides() {
        let target: UIUserInterfaceSizeClass = isFloatingMode ? traitCollection.horizontalSizeClass : .unspecified
        for host in hosts {
            host.traitOverrides.horizontalSizeClass = target
        }
    }

    private func updateFloatingChromeStyle() {
        guard isFloatingMode else {
            floatingShadowView.layer.shadowOpacity = 0
            contentClipView.layer.borderColor = nil
            return
        }
        floatingShadowView.layer.shadowColor = UIColor.black.cgColor
        floatingShadowView.layer.shadowRadius = 16
        floatingShadowView.layer.shadowOffset = CGSize(width: 0, height: 6)
        syncFloatingFrameAndVisuals()
    }

    private func layoutGrabber() {
        guard isFloatingMode else { return }
        let width = contentClipView.bounds.width
        guard width > 0 else { return }
        grabberView.frame = CGRect(x: 0, y: 0, width: width, height: 16)
        grabberCapsule.frame = CGRect(x: (width - 36) / 2, y: 5, width: 36, height: 5)
    }

    private func layoutFloatingContentFrame() {
        guard isFloatingMode, view.bounds.width > 0, view.bounds.height > 0 else { return }
        let height = max(44, currentFloatingHeight)
        let frame = CGRect(
            x: 0,
            y: view.bounds.height - height,
            width: view.bounds.width,
            height: height
        )
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if contentClipView.frame != frame {
            contentClipView.frame = frame
            floatingShadowView.frame = frame
            let tabFrame = CGRect(
                x: embeddedTabBarController.view.frame.origin.x,
                y: embeddedTabBarController.view.frame.origin.y,
                width: contentClipView.bounds.width,
                height: contentClipView.bounds.height
            )
            if embeddedTabBarController.view.frame != tabFrame {
                embeddedTabBarController.view.frame = tabFrame
            }
            embeddedTabBarController.view.layoutIfNeeded()
        }
        CATransaction.commit()
    }

    private func syncFloatingFrameAndVisuals() {
        guard isFloatingMode else { return }
        applyFloatingVisualHeight(currentFloatingHeight, deferCallbacks: true)
    }

    private func applyFloatingVisualHeight(_ height: CGFloat, deferCallbacks: Bool = false) {
        currentFloatingHeight = height
        floatingConfig?.heightTracker.height = height
        layoutFloatingContentFrame()
        layoutGrabber()
        applyPresentationHeight(height, deferCallbacks: deferCallbacks)
    }

    // MARK: - Floating Spring Animator

    private func animateFloatingHeight(to targetHeight: CGFloat, initialVelocity: CGFloat) {
        guard !isTornDown, let cfg = floatingConfig else { return }
        let safeTarget = PanelState.clampedFloatingHeight(targetHeight, maxHeight: cfg.maxHeight)
        floatingTargetHeight = safeTarget

        if UIAccessibility.isReduceMotionEnabled || abs(currentFloatingHeight - safeTarget) < 0.25 {
            stopFloatingSpring()
            applyFloatingVisualHeight(safeTarget, deferCallbacks: true)
            flushPendingContentRefreshes()
            return
        }

        floatingVelocity = min(4000, max(-4000, initialVelocity.isFinite ? initialVelocity : 0))
        lastFloatingTickTimestamp = 0
        if floatingDisplayLink == nil {
            let link = CADisplayLink(target: DisplayLinkProxy(owner: self), selector: #selector(DisplayLinkProxy.tick(_:)))
            link.add(to: .main, forMode: .common)
            floatingDisplayLink = link
        }
        floatingDisplayLink?.isPaused = false
    }

    private func stopFloatingSpring() {
        floatingDisplayLink?.isPaused = true
        floatingVelocity = 0
        lastFloatingTickTimestamp = 0
    }

    private func handleDisplayLinkTick(_ link: CADisplayLink) {
        if link === floatingDisplayLink {
            floatingDisplayLinkTick(timestamp: link.timestamp)
        } else {
            displayLinkTick()
        }
    }

    private func floatingDisplayLinkTick(timestamp: CFTimeInterval) {
        guard !isTornDown, isFloatingMode else {
            stopFloatingSpring()
            return
        }
        let dt: CGFloat
        if lastFloatingTickTimestamp == 0 {
            dt = 1.0 / 60.0
        } else {
            dt = CGFloat(timestamp - lastFloatingTickTimestamp)
        }
        lastFloatingTickTimestamp = timestamp

        let step = PanelState.springStep(
            position: currentFloatingHeight,
            velocity: floatingVelocity,
            target: floatingTargetHeight,
            deltaTime: dt
        )
        floatingVelocity = step.velocity
        applyFloatingVisualHeight(step.position, deferCallbacks: false)

        if step.isSettled {
            stopFloatingSpring()
            flushPendingContentRefreshes()
            if floatingTargetHeight <= PanelState.compactLowHeight + 1 {
                setCompactStats(true, animated: false, deferred: false)
            }
        }
    }

    // MARK: - Floating Pan Gesture

    private func cancelFloatingPan(notifyOwner: Bool, deferCallback: Bool) {
        let hadDrag = isDraggingFloating
        let fallback = currentFloatingHeight
        let onStateChanged = floatingConfig?.onStateChanged
        let maxHeight = floatingConfig?.maxHeight ?? lastFloatingMaxHeight
        isDraggingFloating = false
        panTouchStartLocation = nil

        if let pan = floatingPanGesture,
           hadDrag || pan.state == .began || pan.state == .changed {
            isCancellingFloatingPan = true
            pan.isEnabled = false
            pan.isEnabled = !isTornDown && isFloatingMode
            isCancellingFloatingPan = false
        }

        if notifyOwner, hadDrag {
            let next = PanelState.closestFloatingState(to: fallback, maxHeight: maxHeight)
            let target = PanelState.floatingHeight(for: next, maxHeight: maxHeight)
            panelState = next
            grabberView.accessibilityValue = Self.accessibilityValue(for: next)
            animateFloatingHeight(to: target, initialVelocity: 0)
            if let onStateChanged {
                if deferCallback {
                    Task { @MainActor in onStateChanged(next) }
                } else {
                    onStateChanged(next)
                }
            }
        }
    }

    @objc private func handleFloatingPan(_ gesture: UIPanGestureRecognizer) {
        guard !isCancellingFloatingPan, let cfg = floatingConfig, !isTornDown else { return }
        // Measure translation and velocity in fixed window coordinates because
        // `contentClipView`'s top edge moves upward/downward as the panel resizes.
        let coordinateSpace: UIView = view.window ?? view
        let translation = gesture.translation(in: coordinateSpace)
        let safeTranslationY = translation.y.isFinite ? translation.y : 0

        switch gesture.state {
        case .began:
            stopFloatingSpring()
            isDraggingFloating = true
            dragStartHeight = currentFloatingHeight
        case .changed:
            let live = PanelState.rubberBandedFloatingHeight(
                dragStartHeight - safeTranslationY,
                maxHeight: cfg.maxHeight
            )
            applyFloatingVisualHeight(live, deferCallbacks: false)
        case .ended:
            let velocityY = gesture.velocity(in: coordinateSpace).y
            let safeVelocityY = velocityY.isFinite ? velocityY : 0
            let predicted = currentFloatingHeight - safeVelocityY * 0.18
            let next = PanelState.closestFloatingState(to: predicted, maxHeight: cfg.maxHeight)
            let target = PanelState.floatingHeight(for: next, maxHeight: cfg.maxHeight)
            isDraggingFloating = false
            panTouchStartLocation = nil
            panelState = next
            grabberView.accessibilityValue = Self.accessibilityValue(for: next)
            animateFloatingHeight(to: target, initialVelocity: -safeVelocityY)
            Task { @MainActor in cfg.onStateChanged(next) }
        case .cancelled, .failed:
            let next = PanelState.closestFloatingState(to: currentFloatingHeight, maxHeight: cfg.maxHeight)
            let target = PanelState.floatingHeight(for: next, maxHeight: cfg.maxHeight)
            isDraggingFloating = false
            panTouchStartLocation = nil
            panelState = next
            grabberView.accessibilityValue = Self.accessibilityValue(for: next)
            animateFloatingHeight(to: target, initialVelocity: 0)
            Task { @MainActor in cfg.onStateChanged(next) }
        default:
            break
        }
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === floatingPanGesture,
              !isCancellingFloatingPan,
              let pan = gestureRecognizer as? UIPanGestureRecognizer,
              let cfg = floatingConfig,
              !isTornDown else {
            return false
        }
        let velocity = pan.velocity(in: view.window ?? view)
        guard velocity.x.isFinite, velocity.y.isFinite,
              abs(velocity.y) > abs(velocity.x) * 1.2 else {
            panTouchStartLocation = nil
            return false
        }
        let metrics = PanelTransitionMetrics.compute(
            visibleHeight: currentFloatingHeight,
            boundsHeight: contentClipView.bounds.height,
            maxHeight: cfg.maxHeight,
            headerNaturalHeight: headerNaturalHeight,
            expandedCornerRadius: cfg.expandedCornerRadius,
            isFloating: true
        )
        // When collapsed to the capsule, allow vertical drag-up anywhere on the capsule.
        if metrics.reveal < 0.25 {
            return true
        }
        // When expanded, test the initial touch-down point (before pan hysteresis)
        // against the top grabber/header band so lists and stat cards keep scroll ownership.
        let startLocation = panTouchStartLocation ?? pan.location(in: contentClipView)
        let headerHitHeight = min(max(headerNaturalHeight, 44), max(44, currentFloatingHeight - 100))
        let allows = startLocation.y >= 0 && startLocation.y <= headerHitHeight
        if !allows {
            panTouchStartLocation = nil
        }
        return allows
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === floatingPanGesture else { return true }
        let pointInClip = touch.location(in: contentClipView)
        guard contentClipView.bounds.contains(pointInClip) else {
            panTouchStartLocation = nil
            return false
        }
        var current: UIView? = touch.view
        let isExpanded = currentFloatingHeight > PanelState.compactLowHeight * 1.25
        while let candidate = current {
            if candidate is UITextField || candidate is UITextView || candidate is UISearchBar {
                panTouchStartLocation = nil
                return false
            }
            if isExpanded, candidate is UIControl, candidate.isDescendant(of: headerContainer) {
                panTouchStartLocation = nil
                return false
            }
            if candidate === contentClipView { break }
            current = candidate.superview
        }
        panTouchStartLocation = pointInClip
        return true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        false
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
        updateChildHostSizeClassOverrides()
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
        let width = contentClipView.bounds.width
        guard width > 0 else { return }
        let headerFrame = CGRect(x: 0, y: 0, width: width, height: headerNaturalHeight)
        if headerContainer.frame != headerFrame {
            headerContainer.frame = headerFrame
        }
        if headerHost.view.frame != headerFrame {
            headerHost.view.frame = headerFrame
        }

        let maskHeight = max(contentClipView.bounds.height, portraitHeight, 1600)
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
        return traitCollection.userInterfaceIdiom == .pad ? PanelState.floatingExpandedCornerRadius : 55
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
            let link = CADisplayLink(target: DisplayLinkProxy(owner: self), selector: #selector(DisplayLinkProxy.tick(_:)))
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
        let expandedRadius = floatingConfig?.expandedCornerRadius ?? preferredSheetCornerRadius
        let maxHeight = floatingConfig?.maxHeight ?? portraitHeight
        let appliesDuoOffsets = floatingConfig?.appliesDuoCollapsedOffsets ?? false
        let metrics = PanelTransitionMetrics.compute(
            visibleHeight: visibleHeight,
            boundsHeight: isFloatingMode ? contentClipView.bounds.height : view.bounds.height,
            maxHeight: maxHeight,
            headerNaturalHeight: headerNaturalHeight,
            expandedCornerRadius: expandedRadius,
            isFloating: isFloatingMode,
            appliesDuoCollapsedOffsets: appliesDuoOffsets
        )

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // Background layers
        glassView.alpha = metrics.glassAlpha
        glassView.isHidden = metrics.glassAlpha <= 0.001
        glassView.layer.cornerRadius = metrics.cornerRadius

        if isFloatingMode {
            if appliesDuoOffsets {
                let shouldClip = metrics.reveal > 0.001
                if contentClipView.clipsToBounds != shouldClip {
                    contentClipView.clipsToBounds = shouldClip
                }
                let tabFrame = CGRect(
                    x: metrics.floatingTabBarXOffset,
                    y: metrics.floatingTabBarYOffset,
                    width: contentClipView.bounds.width,
                    height: contentClipView.bounds.height
                )
                if embeddedTabBarController.view.frame != tabFrame {
                    embeddedTabBarController.view.frame = tabFrame
                }
                let width = contentClipView.bounds.width
                if width > 0 {
                    let grabberFrame = CGRect(x: 0, y: 0, width: width, height: 16 + (metrics.floatingGrabberTopInset - 5))
                    if grabberView.frame != grabberFrame {
                        grabberView.frame = grabberFrame
                    }
                    let capsuleFrame = CGRect(
                        x: (width - 36) / 2 + metrics.floatingTabBarXOffset,
                        y: metrics.floatingGrabberTopInset,
                        width: 36,
                        height: 5
                    )
                    if grabberCapsule.frame != capsuleFrame {
                        grabberCapsule.frame = capsuleFrame
                    }
                }
            } else {
                // Keep iPad strictly identical to commit ab3904b.
                if !contentClipView.clipsToBounds {
                    contentClipView.clipsToBounds = true
                }
                let tabFrame = contentClipView.bounds
                if embeddedTabBarController.view.frame != tabFrame {
                    embeddedTabBarController.view.frame = tabFrame
                }
            }
            if abs(metrics.cornerRadius - lastAppliedCornerRadius) > 0.1 {
                contentClipView.layer.cornerRadius = metrics.cornerRadius
                floatingShadowView.layer.cornerRadius = metrics.cornerRadius
                lastAppliedCornerRadius = metrics.cornerRadius
                lastShadowBounds = .zero
            }
            let shadowBounds = floatingShadowView.bounds
            if shadowBounds != lastShadowBounds, shadowBounds.width > 0, shadowBounds.height > 0 {
                floatingShadowView.layer.shadowPath = UIBezierPath(
                    roundedRect: shadowBounds,
                    cornerRadius: metrics.cornerRadius
                ).cgPath
                lastShadowBounds = shadowBounds
            }
            // Fade outer border and shadow out completely at `.low` so the native
            // Liquid Glass `UITabBar` pill floats cleanly without a grey halo wrapper.
            let chromeReveal = metrics.reveal
            contentClipView.layer.borderColor = UIColor.label
                .resolvedColor(with: traitCollection)
                .withAlphaComponent(0.08 * chromeReveal)
                .cgColor
            let baseShadowOpacity: Float = traitCollection.userInterfaceStyle == .dark ? 0.32 : 0.18
            floatingShadowView.layer.shadowOpacity = baseShadowOpacity * Float(chromeReveal)
            // Keep the grabber subtle over the expanded header and softly legible over the map at `.low`.
            grabberCapsule.backgroundColor = chromeReveal < 0.3
                ? UIColor.white.withAlphaComponent(0.75)
                : UIColor.tertiaryLabel
            grabberCapsule.layer.shadowColor = UIColor.black.cgColor
            grabberCapsule.layer.shadowOpacity = chromeReveal < 0.3 ? 0.35 : 0
            grabberCapsule.layer.shadowRadius = 2
            grabberCapsule.layer.shadowOffset = CGSize(width: 0, height: 1)
        }

        materialView.alpha = metrics.materialAlpha
        materialView.isHidden = metrics.materialAlpha <= 0.001

        solidView.alpha = metrics.solidAlpha
        solidView.isHidden = metrics.solidAlpha <= 0.001

        // Header fades out cleanly before the mask reaches the dice/profile buttons.
        headerContainer.alpha = metrics.headerAlpha
        headerContainer.isHidden = metrics.headerAlpha <= 0.001
        headerContainer.isUserInteractionEnabled = metrics.isHeaderInteractive
        headerContainer.accessibilityElementsHidden = !metrics.isHeaderInteractive
        headerMaskLayer.frame = CGRect(
            x: 0,
            y: 0,
            width: max(0, isFloatingMode ? contentClipView.bounds.width : view.bounds.width),
            height: metrics.headerMaskHeight
        )

        // Tab content hosts
        for host in hosts {
            host.view.alpha = metrics.reveal
            host.view.isUserInteractionEnabled = metrics.isInteractive
            host.view.accessibilityElementsHidden = !metrics.isInteractive
        }

        CATransaction.commit()

        // Avoid flipping OverviewTab's stat layout mid-collapse when heading to .low.
        let isCollapsingToLow = panelState == .low && visibleHeight > lowHeight + 1
        let currentCompact = pendingCompactStats?.compact ?? layoutState.compactStatsOverride
        if let nextCompact = PanelStatsHysteresis.nextCompactState(
            current: currentCompact,
            visibleHeight: visibleHeight,
            isCollapsingToLow: isCollapsingToLow
        ) {
            if currentCompact == nil {
                setCompactStats(nextCompact, animated: false, deferred: deferCallbacks)
            } else if nextCompact != currentCompact {
                setCompactStats(nextCompact, animated: true, deferred: deferCallbacks)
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
            if let pending = pendingCompactStats {
                guard pending.compact != compact || (pending.animated && !animated) else { return }
            } else if layoutState.compactStatsOverride == compact {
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

struct PanelTransitionMetrics: Equatable {
    let reveal: CGFloat
    let solid: CGFloat
    let glassAlpha: CGFloat
    let materialAlpha: CGFloat
    let solidAlpha: CGFloat
    let headerAlpha: CGFloat
    let isInteractive: Bool
    let isHeaderInteractive: Bool
    let cornerRadius: CGFloat
    let headerMaskHeight: CGFloat
    let floatingTabBarYOffset: CGFloat
    let floatingTabBarXOffset: CGFloat
    let floatingGrabberTopInset: CGFloat

    static func compute(
        visibleHeight: CGFloat,
        boundsHeight: CGFloat,
        maxHeight: CGFloat,
        headerNaturalHeight: CGFloat,
        expandedCornerRadius: CGFloat,
        isFloating: Bool,
        appliesDuoCollapsedOffsets: Bool = false
    ) -> PanelTransitionMetrics {
        let lowHeight = PanelState.compactLowHeight
        let mediumHeight = isFloating ? PanelState.floatingMediumHeight : PanelState.compactMediumHeight
        let safeVisible = visibleHeight.isFinite ? max(0, visibleHeight) : lowHeight
        let safeBounds = boundsHeight.isFinite ? max(0, boundsHeight) : safeVisible
        let safeMax = maxHeight.isFinite ? max(mediumHeight + 1, maxHeight) : mediumHeight + 1
        let safeHeader = headerNaturalHeight.isFinite ? max(0, headerNaturalHeight) : 0
        let safeExpandedRadius = expandedCornerRadius.isFinite ? max(0, expandedCornerRadius) : PanelState.floatingExpandedCornerRadius

        let available = max(0, safeVisible - lowHeight)
        let reveal = min(available / lowHeight, 1)
        let solid = min(max((safeVisible - mediumHeight) / max(1, safeMax - mediumHeight), 0), 1)
        // In floating mode, omit the outer `UIGlassEffect` layer so the native
        // Liquid Glass `UITabBar` pill does not sit inside a grey double-glass wrapper.
        let glassAlpha: CGFloat = isFloating ? 0 : (1 - reveal)
        let headerAlpha = max(0, min(1, (reveal - 0.2) / 0.8))
        let isInteractive = reveal >= 0.99
        let headerMaskHeight = min(safeHeader, available)
        let isHeaderInteractive = headerAlpha >= 0.99 && (safeHeader == 0 || headerMaskHeight >= safeHeader - 1)
        let applyDuoOffsets = isFloating && appliesDuoCollapsedOffsets
        let floatingTabBarYOffset: CGFloat = applyDuoOffsets ? (1 - reveal) * PanelState.duoCollapsedTabBarYOffset : 0
        let floatingTabBarXOffset: CGFloat = applyDuoOffsets ? (1 - reveal) * PanelState.duoCollapsedTabBarXOffset : 0
        let floatingGrabberTopInset: CGFloat = applyDuoOffsets ? 5 + (1 - reveal) * 8 : 5

        // Both iPhone sheet and iPad floating panel share the exact same continuous
        // capsule-to-55pt corner radius curve.
        let cornerRadius = min(max(safeBounds, safeVisible) / 2, safeExpandedRadius)

        return PanelTransitionMetrics(
            reveal: reveal,
            solid: solid,
            glassAlpha: glassAlpha,
            materialAlpha: reveal,
            solidAlpha: solid * reveal,
            headerAlpha: headerAlpha,
            isInteractive: isInteractive,
            isHeaderInteractive: isHeaderInteractive,
            cornerRadius: cornerRadius,
            headerMaskHeight: headerMaskHeight,
            floatingTabBarYOffset: floatingTabBarYOffset,
            floatingTabBarXOffset: floatingTabBarXOffset,
            floatingGrabberTopInset: floatingGrabberTopInset
        )
    }
}

enum PanelStatsHysteresis {
    static let expandThreshold: CGFloat = 410
    static let collapseThreshold: CGFloat = 355

    static func nextCompactState(
        current: Bool?,
        visibleHeight: CGFloat,
        isCollapsingToLow: Bool
    ) -> Bool? {
        guard visibleHeight.isFinite, !isCollapsingToLow else { return nil }
        guard let current else {
            return visibleHeight < expandThreshold
        }
        if current && visibleHeight >= expandThreshold {
            return false
        }
        if !current && visibleHeight <= collapseThreshold {
            return true
        }
        return current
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
