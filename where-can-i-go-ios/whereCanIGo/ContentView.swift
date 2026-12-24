import SwiftUI

struct ContentView: View {
    @Environment(AppState.self) private var appState
    @Environment(FriendStore.self) private var friendStore
    @Environment(UserProfileStore.self) private var profileStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: PanelTab = .overview
    @State private var panelState: PanelState = .low
    @State private var didConfigurePanel = false
    @State private var selectedDiceContinents: Set<Continent> = []
    @State private var selectedDiceAirlines: Set<String> = []
    @State private var diceIncludesAllEntryRequirements = false
    @State private var isMapLoading = true
    @State private var wishlistCountry: Country?
    @State private var policyCountry: Country?
    /// Tracks the floating panel's live UIKit-animated height so only
    /// `FloatingCountryDetailCardHost` updates during drags and springs.
    @State private var floatingHeightTracker = FloatingHeightTracker()
    /// Width of the trailing system strip inside the compact sheet (0 when absent).
    @State private var sideStripWidth: CGFloat = 0
    /// Height of the sheet header in side-strip mode, where it overlays the tab view.
    @State private var sideStripHeaderHeight: CGFloat = 0
    @State private var liveCompactPanelHeight: CGFloat? = nil
    @State private var countryCardHeight: CGFloat = 0

    private var isRegularWidth: Bool { horizontalSizeClass == .regular }

    private func usesCollapsibleSheet(_ proxy: GeometryProxy) -> Bool {
        PanelState.shouldUseCollapsibleSheet(
            horizontalSizeClass: horizontalSizeClass,
            verticalSizeClass: verticalSizeClass,
            hasSideStrip: hasSideStrip(proxy)
        )
    }

    /// Compact windows with a large trailing safe-area inset reserve a side
    /// strip for system UI (e.g. iPhone Duo outer display). The sheet body
    /// respects that inset, leaving the strip transparent over the map, and the
    /// system tab bar lays itself out vertically inside the strip.
    /// Landscape iPhones are excluded: their horizontal insets are symmetric.
    private func hasSideStrip(_ proxy: GeometryProxy) -> Bool {
        let insets = proxy.safeAreaInsets
        return PanelState.hasSideStrip(
            horizontalSizeClass: horizontalSizeClass,
            leadingSafeInset: insets.leading,
            trailingSafeInset: insets.trailing
        )
    }

    private var sheetSolidBackground: Color {
        Color(.systemBackground)
    }

    /// Shared content used both inside the compact-width system sheet and the
    /// regular-width floating panel, so behavior stays identical across modes.
    @ViewBuilder
    private func panelContent(sideStrip: Bool = false) -> some View {
        if sideStrip {
            sideStripPanel
        } else {
            panelBody(sideStrip: false)
                .background(sheetSolidBackground)
        }
    }

    /// Side-strip layout: the sheet itself is clear, and its body draws its
    /// background only inside the safe area, left of the strip.
    /// `CountryDetailCard` and `homeButton` are mounted inside the sheet's
    /// `containerView` above `presentedView` so the invisible top 88pt reserve
    /// never swallows taps and the home button aligns directly over the
    /// vertical tab bar.
    private var sideStripPanel: some View {
        GeometryReader { proxy in
            // Shorten the card, not the native TabView: the rail needs the
            // full presentation height even when the map shows above the card.
            let reserve = PanelState.sideStripLowHeight - PanelState.sideStripPreviewHeight
            let inset = max(0, reserve - max(0, proxy.size.height - PanelState.sideStripLowHeight))
            let showsCard = PanelState.showsCountryDetailCard(
                panelState: panelState,
                isRegularWidth: false,
                isCollapsible: false
            ) && appState.selectedCountryCode.flatMap { appState.country(for: $0) } != nil
            let showsHome = PanelState.showsHomeButton(panelState: panelState, isRegularWidth: false)

            panelBody(sideStrip: true, sideStripTopInset: inset)
                .background {
                    let card = RoundedRectangle(cornerRadius: sheetCornerRadius, style: .continuous)
                    card.fill(.thinMaterial)
                        .overlay { card.fill(sheetSolidBackground).opacity(panelState == .high ? 1 : 0) }
                        .padding(.top, inset)
                        .ignoresSafeArea(.container, edges: .bottom)
                }
                .background {
                    SideStripContainerOverlay(
                        showsCard: showsCard,
                        showsHome: showsHome,
                        sideStripTopInset: inset,
                        sideStripWidth: sideStripWidth
                    ) {
                        Group {
                            if let code = appState.selectedCountryCode,
                               let country = appState.country(for: code) {
                                countryDetailCard(code: code, country: country)
                                    .environment(appState)
                            }
                        }
                    } home: {
                        homeButton
                            .environment(appState)
                    }
                }
                .overlay(alignment: .top) { sideStripDragIndicator.padding(.top, inset) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.trailing } action: {
            sideStripWidth = $0
        }
        .environment(\.sideStripWidth, sideStripWidth)
    }

    /// Replaces the system indicator, which centres on the full sheet width.
    private var sideStripDragIndicator: some View {
        Capsule()
            .fill(Color(.tertiaryLabel))
            .frame(width: 36, height: 5)
            .padding(.top, 5)
            .accessibilityElement()
            .accessibilityLabel("Resize panel")
            .accessibilityAdjustableAction { direction in
                panelState = PanelState.nextState(from: panelState, for: direction)
            }
    }

    private let sheetCornerRadius: CGFloat = 55

    @ViewBuilder
    private func tabContent(_ tab: PanelTab, sideStrip: Bool) -> some View {
        if isRegularWidth {
            // Lists extend beneath the native glass bar unless clipped to their safe-area layout.
            tabRoot(tab)
                .scrollEdgeEffectStyle(.soft, for: .vertical)
                .clipped()
        } else {
            tabRoot(tab)
                .scrollEdgeEffectStyle(.soft, for: .vertical)
                .modifier(SideStripTabContentLayout(
                    isEnabled: sideStrip, topInset: sideStripHeaderHeight, cornerRadius: sheetCornerRadius))
        }
    }

    @ViewBuilder
    private func tabRoot(_ tab: PanelTab) -> some View {
        switch tab {
        case .overview:
            OverviewTab { code in
                appState.selectCountry(code: code)
                appState.diceSpinTarget = code
                withAnimation(.smooth(duration: 0.25)) { panelState = .low }
            }
        case .myVisas:
            MyVisasTab()
        case .myTravels:
            MyTravelsTab()
        case .friends:
            FriendsTabView()
        }
    }

    private func sheetHeader(dicePreview: PanelState = .low) -> some View {
        SheetHeader(
            onDiceRoll: {
                if isRegularWidth {
                    panelState = dicePreview
                } else {
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { panelState = dicePreview }
                }
            },
            selectedDiceContinents: $selectedDiceContinents,
            selectedDiceAirlines: $selectedDiceAirlines,
            diceIncludesAllEntryRequirements: $diceIncludesAllEntryRequirements,
            isFloatingPanel: false
        )
    }

    private let panelTabItems: [PanelTab] = [.overview, .myVisas, .myTravels, .friends]

    private func panelTabs(sideStrip: Bool) -> some View {
        TabView(selection: $selectedTab) {
            ForEach(panelTabItems, id: \.self) { tab in
                Tab(tab.localizedTitle, systemImage: tab.systemImage, value: tab) {
                    tabContent(tab, sideStrip: sideStrip)
                }
            }
        }
        .toolbarBackground(sheetSolidBackground, for: .tabBar)
        .toolbarBackground(isRegularWidth || sideStrip ? .hidden : .visible, for: .tabBar)
        .tint(.blue)
    }

    @ViewBuilder
    private func panelBody(
        sideStrip: Bool,
        portraitHeight: CGFloat? = nil,
        floatingConfig: FloatingPanelConfig? = nil,
        sideStripTopInset: CGFloat = 0
    ) -> some View {
        Group {
            if sideStrip {
                // The TabView spans the full sheet height so the vertical tab bar
                // in the strip keeps room for all its buttons at the low detent;
                // the tab content starts below the overlaid header.
                panelTabs(sideStrip: true)
                    .overlay(alignment: .top) {
                        sheetHeader()
                            .padding(.top, sideStripTopInset)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                                sideStripHeaderHeight = $0
                            }
                    }
            } else if let portraitHeight {
                CollapsiblePanelTabs(
                    tabs: panelTabItems,
                    selection: selectedTab,
                    panelState: panelState,
                    portraitHeight: portraitHeight,
                    tracksVisibleHeight: floatingConfig == nil && appState.selectedCountryCode != nil,
                    floatingConfig: floatingConfig,
                    onVisibleHeightChange: { height in
                        guard appState.selectedCountryCode != nil else { return }
                        if let current = liveCompactPanelHeight, abs(current - height) < 0.5 { return }
                        liveCompactPanelHeight = height
                    }
                ) { tab in
                    selectedTab = tab
                    let next = PanelState.nextStateOnTabSelect(
                        current: panelState,
                        isCollapsibleOrFloating: true
                    )
                    if next != panelState {
                        if floatingConfig != nil {
                            panelState = next
                        } else {
                            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { panelState = next }
                        }
                    }
                } header: {
                    sheetHeader(dicePreview: .medium)
                        .environment(appState)
                        .environment(profileStore)
                        .environment(friendStore)
                } content: { tab in
                    tabRoot(tab)
                        .scrollEdgeEffectStyle(.soft, for: .vertical)
                        .environment(appState)
                        .environment(profileStore)
                        .environment(friendStore)
                }
                .ignoresSafeArea(.container, edges: floatingConfig == nil ? .all : [])
            } else {
                VStack(spacing: 0) {
                    sheetHeader()
                    panelTabs(sideStrip: false)
                }
            }
        }
        .sheet(item: $wishlistCountry) { country in
            CountryPlansSheet(country: country)
        }
        .sheet(item: $policyCountry) { country in
            EntryPolicySheet(
                country: country,
                existingEntry: appState.data.defaultVisas.first { $0.countryCode == country.code },
                existingPersonalVisa: appState.data.personalVisas.first { $0.countryCode == country.code }
            )
        }
    }

    /// Bridge `PanelState` to the system sheet's `PresentationDetent` binding
    /// so the compact-width sheet keeps its native drag-to-resize behavior.
    private func detentBinding(layout: PanelState.SheetLayout) -> Binding<PresentationDetent> {
        Binding(
            get: { panelState.presentationDetent(layout: layout) },
            set: { panelState = PanelState.from(detent: $0) }
        )
    }

    private func collapsibleSheet(portraitHeight: CGFloat) -> some View {
        panelBody(sideStrip: false, portraitHeight: portraitHeight)
            .presentationDetents(PanelState.detents(layout: .collapsible), selection: detentBinding(layout: .collapsible))
            .presentationCornerRadius(sheetCornerRadius)
            .presentationBackgroundInteraction(.enabled(upThrough: PanelState.medium.presentationDetent(layout: .collapsible)))
            .presentationDragIndicator(.visible)
            .interactiveDismissDisabled()
            .presentationBackground(.clear)
            .background(ClearSheetBackgroundEffect(isEnabled: true))
    }

    var body: some View {
        GeometryReader { proxy in
            let sideStrip = hasSideStrip(proxy)
            let isCollapsible = usesCollapsibleSheet(proxy)
            let legacyLayout: PanelState.SheetLayout = sideStrip ? .sideStrip : .standard
            let fullSize = CGSize(
                width: proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing,
                height: proxy.size.height + proxy.safeAreaInsets.top + proxy.safeAreaInsets.bottom
            )
            let isUnfoldedDuo = PanelState.isUnfoldedDuo(
                idiom: UIDevice.current.userInterfaceIdiom,
                horizontalSizeClass: horizontalSizeClass,
                fullSize: fullSize
            )

            let mapBottomOcclusion = mapBottomOcclusionHeight(sideStrip: sideStrip, isCollapsible: isCollapsible)

            CountryMapView(
                bottomOcclusionHeight: mapBottomOcclusion,
                onGeometryLoaded: { isMapLoading = false },
                onCountryTapped: {
                    let next = PanelState.nextStateOnMapTap(
                        current: panelState,
                        isCollapsibleOrFloating: isCollapsible || isRegularWidth
                    )
                    if next != panelState {
                        if isRegularWidth {
                            panelState = next
                        } else {
                            withAnimation(reduceMotion ? nil : .smooth(duration: 0.25)) { panelState = next }
                        }
                    }
                }
            )
                .overlay(alignment: .bottomLeading) {
                    if isUnfoldedDuo {
                        regularWidthOverlay(proxy: proxy, isUnfoldedDuo: true)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if isUnfoldedDuo && PanelState.showsHomeButton(panelState: panelState, isRegularWidth: true) {
                        homeButton
                            .padding(
                                .trailing,
                                PanelState.duoHomeButtonTrailingPadding(
                                    leadingSafeInset: proxy.safeAreaInsets.leading,
                                    trailingSafeInset: proxy.safeAreaInsets.trailing
                                )
                            )
                            .padding(
                                .bottom,
                                PanelState.duoHomeButtonBottomPadding(
                                    bottomSafeInset: proxy.safeAreaInsets.bottom
                                )
                            )
                            .transition(.opacity)
                    }
                }
                .ignoresSafeArea()
                .overlay(alignment: .top) {
                    if isMapLoading {
                        HStack(spacing: 8) {
                            ProgressView()
                                .controlSize(.small)
                            Text("Loading…")
                                .font(.subheadline.weight(.medium))
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect(.regular, in: .capsule)
                        .padding(.top, max(16, proxy.safeAreaInsets.top + 8))
                        .allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if isRegularWidth && !isUnfoldedDuo {
                        regularWidthOverlay(proxy: proxy, isUnfoldedDuo: false)
                    }
                }
                .overlay(alignment: .bottom) {
                    if !isRegularWidth,
                       !sideStrip,
                       PanelState.showsCountryDetailCard(
                           panelState: panelState,
                           isRegularWidth: isRegularWidth,
                           isCollapsible: isCollapsible
                       ),
                       let code = appState.selectedCountryCode,
                       let country = appState.country(for: code) {
                        countryDetailCard(code: code, country: country)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                                countryCardHeight = $0
                            }
                            .padding(
                                .bottom,
                                compactSheetTopOffset(
                                    sideStrip: false,
                                    isCollapsible: isCollapsible,
                                    viewportHeight: proxy.size.height,
                                    topSafeInset: proxy.safeAreaInsets.top
                                )
                            )
                            .transition(.countryDetailCard)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if !isUnfoldedDuo && !sideStrip && PanelState.showsHomeButton(panelState: panelState, isRegularWidth: isRegularWidth) {
                        homeButton
                            .padding(.trailing, 16)
                            .padding(
                                .bottom,
                                legacyHomeButtonBottomPadding(
                                    isCollapsible: isCollapsible,
                                    viewportHeight: proxy.size.height,
                                    topSafeInset: proxy.safeAreaInsets.top,
                                    bottomSafeInset: proxy.safeAreaInsets.bottom
                                )
                            )
                            .transition(.opacity)
                    }
                }
                .animation(
                    isRegularWidth || reduceMotion ? nil : .countrySelection,
                    value: appState.selectedCountryCode
                )
                .animation(
                    isRegularWidth || reduceMotion ? nil : .smooth(duration: 0.25),
                    value: panelState
                )
                .animation(
                    isRegularWidth || reduceMotion ? nil : .countrySelection,
                    value: countryCardHeight
                )
                // Visibility is derived from layout, not UIKit's dismissal write-back
                // when a fold transition replaces the sheet with the floating panel.
                .sheet(isPresented: .constant(!isRegularWidth && didConfigurePanel)) {
                    if isCollapsible {
                        collapsibleSheet(portraitHeight: proxy.size.height)
                    } else {
                        panelContent(sideStrip: sideStrip)
                            .presentationDetents(PanelState.detents(layout: legacyLayout), selection: detentBinding(layout: legacyLayout))
                            .presentationBackgroundInteraction(
                                .enabled(upThrough: PanelState.medium.presentationDetent(layout: legacyLayout)))
                            .presentationCornerRadius(sheetCornerRadius)
                            .presentationDragIndicator(sideStrip ? .hidden : .visible)
                            .interactiveDismissDisabled()
                            .presentationBackground(sideStrip ? Color.clear : sheetSolidBackground)
                            .background(ClearSheetBackgroundEffect(isEnabled: sideStrip))
                    }
                }
                .onAppear {
                    if !didConfigurePanel {
                        panelState = PanelState.initialPanelState(isCollapsible: isCollapsible, isRegularWidth: isRegularWidth)
                        didConfigurePanel = true
                    }
                    appState.refreshVisaValidity()
                    showIncomingCard(friendStore.incomingCardURL)
                }
        }
        .onChange(of: appState.selectedCountryCode) { _, code in
            if code == nil {
                liveCompactPanelHeight = nil
                countryCardHeight = 0
            }
        }
        .onChange(of: friendStore.incomingCardURL) { _, url in
            showIncomingCard(url)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                appState.refreshVisaValidity()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            appState.refreshVisaValidity()
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSSystemTimeZoneDidChange)) { _ in
            appState.refreshVisaValidity()
        }
    }

    private func mapBottomOcclusionHeight(sideStrip: Bool, isCollapsible: Bool) -> CGFloat {
        if isRegularWidth { return 0 }
        if isCollapsible {
            return panelState == .low
                ? PanelState.compactLowHeight + 112
                : PanelState.compactMediumHeight + 112
        }
        return sideStrip ? PanelState.sideStripPreviewHeight + 120 : 274 + 112
    }

    private func collapsibleCardBottomPadding(viewportHeight: CGFloat, topSafeInset: CGFloat) -> CGFloat {
        let fallbackHeight: CGFloat = switch panelState {
        case .low: PanelState.compactLowHeight
        case .medium, .high: PanelState.compactMediumHeight
        }
        let raw = max(liveCompactPanelHeight ?? fallbackHeight, PanelState.compactLowHeight) + 12
        // Keep the card below the top safe area / loading pill when dragging toward .high.
        let maxPadding = max(PanelState.compactLowHeight + 12, viewportHeight - topSafeInset - 160)
        return min(raw, maxPadding)
    }

    private func compactSheetTopOffset(sideStrip: Bool, isCollapsible: Bool, viewportHeight: CGFloat, topSafeInset: CGFloat) -> CGFloat {
        isCollapsible
            ? collapsibleCardBottomPadding(viewportHeight: viewportHeight, topSafeInset: topSafeInset)
            : (sideStrip ? PanelState.sideStripPreviewHeight + 20 : 294)
    }

    /// Exact commit `ab3904b` home-button bottom padding for standard iPhone and iPad.
    private func legacyHomeButtonBottomPadding(
        isCollapsible: Bool,
        viewportHeight: CGFloat,
        topSafeInset: CGFloat,
        bottomSafeInset: CGFloat
    ) -> CGFloat {
        if isRegularWidth {
            let safeBottom = bottomSafeInset.isFinite ? max(0, bottomSafeInset) : 0
            return max(PanelState.regularPanelBottomInset, safeBottom + 8)
        }
        let showsCountryCard = appState.selectedCountryCode.flatMap { appState.country(for: $0) } != nil
        let base = compactSheetTopOffset(
            sideStrip: false,
            isCollapsible: isCollapsible,
            viewportHeight: viewportHeight,
            topSafeInset: topSafeInset
        )
        let raw = (showsCountryCard && countryCardHeight > 0) ? base + countryCardHeight + 12 : base
        let maxPadding = max(0, viewportHeight + bottomSafeInset - 56)
        return min(max(0, raw), maxPadding)
    }

    private var canGoToPassportCountry: Bool {
        let passportCode = appState.data.passportCode
        return appState.diceSpinTarget == nil
            && !appState.isLoading
            && appState.country(for: passportCode) != nil
    }

    private var homeButton: some View {
        Button(action: goToPassportCountry) {
            Image(systemName: "house.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .circle)
        .disabled(!canGoToPassportCountry)
        .accessibilityLabel(Text("Go to passport country"))
        .help(Text("Go to passport country"))
    }

    private func goToPassportCountry() {
        guard canGoToPassportCountry else { return }
        appState.selectedCountryCode = nil
        appState.diceSpinTarget = appState.data.passportCode
        if panelState == .high {
            withAnimation(.smooth(duration: 0.25)) { panelState = .medium }
        }
    }

    private func countryDetailCard(code: String, country: Country) -> some View {
        CountryDetailCard(
            countryCode: code, selectedTab: $selectedTab, panelState: $panelState,
            onReviewWishlist: { wishlistCountry = country },
            onShowPolicy: { policyCountry = country }
        )
    }

    /// Opens Friends so the received card can be reviewed.
    private func showIncomingCard(_ url: URL?) {
        guard url != nil else { return }
        selectedTab = .friends
        appState.selectedCountryCode = nil
        withAnimation(.smooth(duration: 0.25)) { panelState = .high }
    }

    /// Bottom-leading floating column used on iPad / regular-width windows.
    /// The UIKit container stays at a fixed frame height and owns interactive
    /// dragging + spring animation internally (with `PanelPassThroughView`
    /// forwarding upper touches to the map), avoiding SwiftUI composite `bounds`
    /// animations and keeping drags/expansions at a locked 120fps.
    @ViewBuilder
    private func regularWidthOverlay(proxy: GeometryProxy, isUnfoldedDuo: Bool) -> some View {
        let insets = proxy.safeAreaInsets
        let maxHeight = PanelState.floatingMaxHeight(
            safeAreaHeight: proxy.size.height,
            topSafeInset: insets.top,
            bottomSafeInset: insets.bottom,
            isUnfoldedDuo: isUnfoldedDuo
        )
        let panelWidth = PanelState.floatingPanelWidth(
            safeAreaWidth: proxy.size.width,
            leadingSafeInset: insets.leading,
            trailingSafeInset: insets.trailing,
            isUnfoldedDuo: isUnfoldedDuo
        )
        let bottomPadding = PanelState.floatingPanelBottomInset(
            bottomSafeInset: insets.bottom,
            isUnfoldedDuo: isUnfoldedDuo
        )
        let leadingInset = PanelState.floatingPanelLeadingInset(
            leadingSafeInset: insets.leading,
            isUnfoldedDuo: isUnfoldedDuo
        )
        let sidePad = isUnfoldedDuo ? min(leadingInset, PanelState.regularPanelSideInset) : PanelState.regularPanelSideInset
        let extraLeading = max(0, leadingInset - sidePad)
        let containerHeight = max(
            PanelState.compactLowHeight,
            min(maxHeight + 48, PanelState.floatingMaxExpandedHeight + 48)
        )

        ZStack(alignment: .bottom) {
            panelBody(
                sideStrip: false,
                portraitHeight: min(maxHeight, PanelState.floatingMaxExpandedHeight),
                floatingConfig: FloatingPanelConfig(
                    maxHeight: maxHeight,
                    expandedCornerRadius: PanelState.floatingExpandedCornerRadius,
                    heightTracker: floatingHeightTracker,
                    appliesDuoCollapsedOffsets: isUnfoldedDuo,
                    onStateChanged: { next in
                        panelState = next
                    },
                    onAdjustPanelState: { direction in
                        panelState = PanelState.nextState(from: panelState, for: direction)
                    }
                )
            )
            .frame(width: panelWidth, height: containerHeight)
            .transaction { $0.animation = nil }
            .padding(.horizontal, sidePad)

            if PanelState.showsCountryDetailCard(
                panelState: panelState,
                isRegularWidth: true,
                isCollapsible: false
            ),
               let code = appState.selectedCountryCode,
               let country = appState.country(for: code) {
                FloatingCountryDetailCardHost(
                    tracker: floatingHeightTracker,
                    panelState: panelState,
                    maxHeight: maxHeight,
                    cardHeight: $countryCardHeight
                ) {
                    countryDetailCard(code: code, country: country)
                }
                .transition(.countryDetailCard)
            }
        }
        // Total column width matches the card's built-in 16pt horizontal
        // padding, so the card and the panel align at the same visual width.
        .frame(width: panelWidth + sidePad * 2, alignment: .bottom)
        .padding(.leading, extraLeading)
        .padding(.bottom, bottomPadding)
    }
}

/// Isolated observer reading `FloatingHeightTracker.height` so only the
/// floating `CountryDetailCard` repositions during drags/springs without
/// re-evaluating `ContentView.body` or `CountryMapView`.
private struct FloatingCountryDetailCardHost<Card: View>: View {
    let tracker: FloatingHeightTracker
    let panelState: PanelState
    let maxHeight: CGFloat
    @Binding var cardHeight: CGFloat
    @ViewBuilder let card: () -> Card

    var body: some View {
        let liveHeight = tracker.height
        let opacity = PanelState.floatingDetailCardOpacity(
            panelState: panelState,
            livePanelHeight: liveHeight,
            maxPanelHeight: maxHeight,
            cardHeight: cardHeight
        )
        card()
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                cardHeight = $0
            }
            .opacity(opacity)
            .allowsHitTesting(opacity >= 0.99)
            .accessibilityHidden(opacity < 0.99)
            .padding(.bottom, max(PanelState.compactLowHeight, liveHeight) + PanelState.detailCardSpacing)
    }
}
