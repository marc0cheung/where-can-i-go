import SwiftUI

enum PanelTab: Hashable {
    case overview, myVisas, myTravels, friends

    var localizedTitle: String {
        switch self {
        case .overview: String(localized: "Overview")
        case .myVisas: String(localized: "My Visas")
        case .myTravels: String(localized: "Travels")
        case .friends: String(localized: "Friends")
        }
    }

    var systemImage: String {
        switch self {
        case .overview: "globe.asia.australia.fill"
        case .myVisas: "person.text.rectangle.fill"
        case .myTravels: "airplane"
        case .friends: "person.2.fill"
        }
    }
}

/// Height state shared by the compact-width system sheet (iPhone / narrow iPad
/// window) and the regular-width floating panel (wide iPad window). This gives
/// both surfaces the same three-detent behavior.
enum PanelState: Hashable, CaseIterable {
    case low
    case medium
    case high

    enum SheetLayout {
        case collapsible
        case standard
    }

    func presentationDetent(layout: SheetLayout) -> PresentationDetent {
        switch (self, layout) {
        case (.low, .collapsible): .height(Self.compactLowHeight)
        case (.low, .standard): .height(274)
        case (.medium, .collapsible): Self.compactMediumDetent
        case (.medium, .standard): .medium
        case (.high, _): .large
        }
    }

    static func detents(layout: SheetLayout) -> Set<PresentationDetent> {
        Set(allCases.map { $0.presentationDetent(layout: layout) })
    }

    // Keep the system grabber above the tab bar's glass and hit targets.
    static let compactLowHeight: CGFloat = 92
    static let compactMediumHeight: CGFloat = 265
    private static let compactMediumDetent = PresentationDetent.height(compactMediumHeight)

    static func from(detent: PresentationDetent) -> PanelState {
        if detent == .medium || detent == compactMediumDetent { return .medium }
        if detent == .large  { return .high }
        return .low
    }

    /// Folded iPhone Duo floating card + Liquid Glass vertical rail metrics.
    static let foldedDuoLowHeight: CGFloat = 226
    static let foldedDuoMediumFraction: CGFloat = 0.6
    static let foldedDuoCardLeadingInset: CGFloat = 8
    static let foldedDuoCardBottomInset: CGFloat = 8
    static let foldedDuoRailSpacing: CGFloat = 12
    static let foldedDuoRailWidth: CGFloat = 48
    static let foldedDuoRailTrailingInset: CGFloat = 24
    static let foldedDuoRailBottomInset: CGFloat = 24

    static func foldedDuoCardWidth(
        fullWidth: CGFloat,
        trailingSafeInset: CGFloat
    ) -> CGFloat {
        guard fullWidth.isFinite, fullWidth > 0 else { return 0 }
        let safeTrailing = trailingSafeInset.isFinite ? max(0, trailingSafeInset) : 0
        let reservedTrailing = max(
            safeTrailing,
            foldedDuoRailWidth + foldedDuoRailTrailingInset + foldedDuoRailSpacing
        )
        return max(0, fullWidth - foldedDuoCardLeadingInset - reservedTrailing)
    }

    static func foldedDuoMaxHeight(
        fullHeight: CGFloat,
        topSafeInset: CGFloat,
        bottomSafeInset: CGFloat
    ) -> CGFloat {
        guard fullHeight.isFinite, fullHeight > 0 else { return foldedDuoLowHeight }
        let safeTop = topSafeInset.isFinite ? max(0, topSafeInset) : 0
        _ = bottomSafeInset
        let topPadding = max(16, safeTop + 8)
        let result = fullHeight - topPadding - foldedDuoCardBottomInset
        guard result.isFinite else { return foldedDuoLowHeight }
        return max(foldedDuoLowHeight, result)
    }

    static func foldedDuoHeight(
        for state: PanelState,
        maxHeight: CGFloat,
        fullHeight: CGFloat
    ) -> CGFloat {
        let safeMax = maxHeight.isFinite ? max(foldedDuoLowHeight, maxHeight) : foldedDuoLowHeight
        let safeFull = fullHeight.isFinite ? max(foldedDuoLowHeight, fullHeight) : safeMax
        let mediumTarget = min(safeMax, max(foldedDuoLowHeight, (safeFull * foldedDuoMediumFraction).rounded()))
        return switch state {
        case .low: foldedDuoLowHeight
        case .medium: mediumTarget
        case .high: safeMax
        }
    }

    static func foldedDuoClampedHeight(
        _ rawHeight: CGFloat,
        maxHeight: CGFloat,
        fullHeight: CGFloat
    ) -> CGFloat {
        let safeMax = maxHeight.isFinite ? max(foldedDuoLowHeight, maxHeight) : foldedDuoLowHeight
        guard rawHeight.isFinite else {
            return foldedDuoHeight(for: .low, maxHeight: safeMax, fullHeight: fullHeight)
        }
        return min(safeMax, max(foldedDuoLowHeight, rawHeight))
    }

    static func foldedDuoRubberBandedHeight(
        _ rawHeight: CGFloat,
        maxHeight: CGFloat,
        fullHeight: CGFloat
    ) -> CGFloat {
        let safeMax = maxHeight.isFinite ? max(foldedDuoLowHeight, maxHeight) : foldedDuoLowHeight
        guard rawHeight.isFinite else {
            return foldedDuoHeight(for: .low, maxHeight: safeMax, fullHeight: fullHeight)
        }
        let lowerLimit: CGFloat = 20
        let upperLimit: CGFloat = 44
        if rawHeight < foldedDuoLowHeight {
            let overshoot = foldedDuoLowHeight - rawHeight
            let resisted = lowerLimit * (1 - 1 / (overshoot * 0.55 / lowerLimit + 1))
            return foldedDuoLowHeight - resisted
        }
        if rawHeight > safeMax {
            let overshoot = rawHeight - safeMax
            let resisted = upperLimit * (1 - 1 / (overshoot * 0.55 / upperLimit + 1))
            return safeMax + resisted
        }
        return rawHeight
    }

    static func foldedDuoClosestState(
        to predictedHeight: CGFloat,
        maxHeight: CGFloat,
        fullHeight: CGFloat
    ) -> PanelState {
        guard predictedHeight.isFinite else { return .low }
        return allCases.min { lhs, rhs in
            abs(foldedDuoHeight(for: lhs, maxHeight: maxHeight, fullHeight: fullHeight) - predictedHeight) <
            abs(foldedDuoHeight(for: rhs, maxHeight: maxHeight, fullHeight: fullHeight) - predictedHeight)
        } ?? .low
    }

    /// Target height (points) for the regular-width floating panel, matching
    /// iPhone portrait's three-detent collapsible sheet and 55pt continuous corners.
    static let floatingExpandedCornerRadius: CGFloat = 55
    /// Caps `.high` on tall iPad portrait screens so the floating panel keeps a
    /// balanced ~2:1 aspect ratio instead of stretching full height.
    static let floatingMediumHeight: CGFloat = 300
    static let floatingMaxExpandedHeight: CGFloat = 780
    static let regularPanelWidth: CGFloat = 390
    static let regularPanelSideInset: CGFloat = 16
    static let regularPanelBottomInset: CGFloat = 24
    static let regularPanelTopInset: CGFloat = 16
    static let regularPanelMinTopPadding: CGFloat = 44
    static let detailCardSpacing: CGFloat = 12
    /// Unfolded iPhone Duo collapsed-pill offsets (never applied to iPad or standard iPhone).
    static let duoCollapsedTabBarYOffset: CGFloat = 14
    static let duoCollapsedTabBarXOffset: CGFloat = -10
    static let duoHomeButtonBottomOffset: CGFloat = 8

    static func isUnfoldedDuo(
        idiom: UIUserInterfaceIdiom,
        horizontalSizeClass: UserInterfaceSizeClass?,
        isHingeClosed: Bool? = nil,
        fullSize: CGSize
    ) -> Bool {
        guard idiom == .phone, horizontalSizeClass == .regular else { return false }
        if let isHingeClosed { return !isHingeClosed }
        let shortSide = min(fullSize.width, fullSize.height)
        return shortSide.isFinite && shortSide >= 500
    }

    static func floatingPanelBottomInset(
        bottomSafeInset: CGFloat,
        isUnfoldedDuo: Bool = false
    ) -> CGFloat {
        let safeBottom = bottomSafeInset.isFinite ? max(0, bottomSafeInset) : 0
        if isUnfoldedDuo {
            return max(regularPanelBottomInset, safeBottom - 6)
        }
        return max(regularPanelBottomInset, safeBottom + 8)
    }

    static func floatingPanelLeadingInset(
        leadingSafeInset: CGFloat,
        isUnfoldedDuo: Bool = false
    ) -> CGFloat {
        let safeLeading = leadingSafeInset.isFinite ? max(0, leadingSafeInset) : 0
        if isUnfoldedDuo {
            return safeLeading > 24 ? safeLeading + 8 : 12
        }
        return max(regularPanelSideInset, safeLeading + 8)
    }

    static func duoHomeButtonTrailingPadding(
        leadingSafeInset: CGFloat,
        trailingSafeInset: CGFloat
    ) -> CGFloat {
        let safeLeading = leadingSafeInset.isFinite ? max(0, leadingSafeInset) : 0
        let safeTrailing = trailingSafeInset.isFinite ? max(0, trailingSafeInset) : 0
        // Use the smaller horizontal inset so an asymmetric top-right status
        // bar (e.g. unfolded Duo landscape) doesn't push the bottom-right
        // home button inward.
        let cornerInset = min(safeLeading, safeTrailing)
        return max(regularPanelSideInset, cornerInset)
    }

    static func duoHomeButtonBottomPadding(
        bottomSafeInset: CGFloat
    ) -> CGFloat {
        floatingPanelBottomInset(bottomSafeInset: bottomSafeInset, isUnfoldedDuo: true) + duoHomeButtonBottomOffset
    }

    static func shouldUseCollapsibleSheet(
        horizontalSizeClass: UserInterfaceSizeClass?,
        verticalSizeClass: UserInterfaceSizeClass?,
        hasSideStrip: Bool
    ) -> Bool {
        guard let horizontalSizeClass else { return false }
        return horizontalSizeClass != .regular && verticalSizeClass == .regular && !hasSideStrip
    }

    static func hasSideStrip(
        horizontalSizeClass: UserInterfaceSizeClass?,
        verticalBarEdgeIsActive: Bool = false,
        isHingeClosed: Bool? = nil,
        leadingSafeInset: CGFloat,
        trailingSafeInset: CGFloat
    ) -> Bool {
        guard horizontalSizeClass == .compact else { return false }
        if verticalBarEdgeIsActive || isHingeClosed == true { return true }
        guard leadingSafeInset.isFinite, trailingSafeInset.isFinite else { return false }
        return trailingSafeInset > 20 && leadingSafeInset < 1
    }

    static func initialPanelState(isCollapsible: Bool, isRegularWidth: Bool) -> PanelState {
        (isCollapsible || isRegularWidth) ? .medium : .low
    }

    static func dicePreviewState(isCollapsible: Bool, isRegularWidth: Bool) -> PanelState {
        (isCollapsible || isRegularWidth) ? .medium : .low
    }

    static func nextStateOnMapTap(current: PanelState, isCollapsibleOrFloating: Bool) -> PanelState {
        if isCollapsibleOrFloating {
            return current == .high ? .medium : current
        }
        return .low
    }

    static func nextStateOnTabSelect(current: PanelState, isCollapsibleOrFloating: Bool) -> PanelState {
        if isCollapsibleOrFloating && current == .low {
            return .medium
        }
        return current
    }

    static func showsCountryDetailCard(
        panelState: PanelState,
        isRegularWidth: Bool,
        isCollapsible: Bool
    ) -> Bool {
        if isRegularWidth || isCollapsible {
            return panelState != .high
        }
        return true
    }

    static func showsHomeButton(panelState: PanelState, isRegularWidth: Bool) -> Bool {
        isRegularWidth || panelState != .high
    }

    static func nextState(from state: PanelState, for direction: AccessibilityAdjustmentDirection) -> PanelState {
        let states = allCases
        guard let index = states.firstIndex(of: state) else { return state }
        switch direction {
        case .increment: return states[min(index + 1, states.count - 1)]
        case .decrement: return states[max(index - 1, 0)]
        @unknown default: return state
        }
    }

    static func floatingMaxHeight(
        safeAreaHeight: CGFloat,
        topSafeInset: CGFloat,
        bottomSafeInset: CGFloat,
        isUnfoldedDuo: Bool = false
    ) -> CGFloat {
        let maxSaneDimension: CGFloat = 100_000
        guard safeAreaHeight.isFinite, safeAreaHeight <= maxSaneDimension else { return floatingMediumHeight }
        let safeTop = topSafeInset.isFinite ? min(maxSaneDimension, max(0, topSafeInset)) : 0
        let safeBottom = bottomSafeInset.isFinite ? min(maxSaneDimension, max(0, bottomSafeInset)) : 0
        let fullHeight = max(0, safeAreaHeight) + safeTop + safeBottom
        let topPadding = max(regularPanelMinTopPadding, safeTop + regularPanelTopInset)
        let bottomPadding = floatingPanelBottomInset(bottomSafeInset: safeBottom, isUnfoldedDuo: isUnfoldedDuo)
        let result = fullHeight - topPadding - bottomPadding
        guard fullHeight.isFinite, result.isFinite else { return floatingMediumHeight }
        return max(compactLowHeight, result)
    }

    static func floatingPanelWidth(
        safeAreaWidth: CGFloat,
        leadingSafeInset: CGFloat,
        trailingSafeInset: CGFloat,
        isUnfoldedDuo: Bool = false
    ) -> CGFloat {
        guard safeAreaWidth.isFinite, safeAreaWidth > 0 else { return 0 }
        let safeLeading = leadingSafeInset.isFinite ? max(0, leadingSafeInset) : 0
        let safeTrailing = trailingSafeInset.isFinite ? max(0, trailingSafeInset) : 0
        let fullWidth = safeAreaWidth + safeLeading + safeTrailing
        let leadingPadding = floatingPanelLeadingInset(leadingSafeInset: safeLeading, isUnfoldedDuo: isUnfoldedDuo)
        let trailingMargin = max(regularPanelSideInset, safeTrailing + 8)
        return min(regularPanelWidth, max(0, fullWidth - leadingPadding - trailingMargin))
    }

    static func floatingHeight(for state: PanelState, maxHeight: CGFloat) -> CGFloat {
        guard maxHeight.isFinite else {
            return switch state {
            case .low: compactLowHeight
            case .medium, .high: floatingMediumHeight
            }
        }
        let safeMax = max(compactLowHeight, maxHeight)
        let expandedHeight = min(safeMax, floatingMaxExpandedHeight)
        return switch state {
        case .low: compactLowHeight
        case .medium: min(floatingMediumHeight, expandedHeight)
        case .high: expandedHeight
        }
    }

    static func clampedFloatingHeight(_ rawHeight: CGFloat, maxHeight: CGFloat) -> CGFloat {
        let safeMax = maxHeight.isFinite ? max(compactLowHeight, min(maxHeight, floatingMaxExpandedHeight)) : floatingMediumHeight
        guard rawHeight.isFinite else {
            return min(floatingMediumHeight, safeMax)
        }
        return min(safeMax, max(compactLowHeight, rawHeight))
    }

    /// Applies gentle resistance past `.low` and `.high` during interactive drags,
    /// mirroring native sheet rubber-banding without allowing collapsed or huge frames.
    static func rubberBandedFloatingHeight(_ rawHeight: CGFloat, maxHeight: CGFloat) -> CGFloat {
        let safeMax = maxHeight.isFinite ? max(compactLowHeight, min(maxHeight, floatingMaxExpandedHeight)) : floatingMediumHeight
        guard rawHeight.isFinite else {
            return min(floatingMediumHeight, safeMax)
        }
        let lowerLimit: CGFloat = 20
        let upperLimit: CGFloat = 44
        if rawHeight < compactLowHeight {
            let overshoot = compactLowHeight - rawHeight
            let resisted = lowerLimit * (1 - 1 / (overshoot * 0.55 / lowerLimit + 1))
            return compactLowHeight - resisted
        }
        if rawHeight > safeMax {
            let overshoot = rawHeight - safeMax
            let resisted = upperLimit * (1 - 1 / (overshoot * 0.55 / upperLimit + 1))
            return safeMax + resisted
        }
        return rawHeight
    }

    static func springStep(
        position: CGFloat,
        velocity: CGFloat,
        target: CGFloat,
        deltaTime: CGFloat,
        response: CGFloat = 0.38,
        dampingRatio: CGFloat = 0.84
    ) -> (position: CGFloat, velocity: CGFloat, isSettled: Bool) {
        guard position.isFinite, velocity.isFinite, target.isFinite, deltaTime.isFinite,
              response > 0, dampingRatio > 0 else {
            return (target.isFinite ? target : compactMediumHeight, 0, true)
        }
        let dt = min(1.0 / 30.0, max(1.0 / 240.0, deltaTime))
        let omega = 2 * .pi / response
        let stiffness = omega * omega
        let damping = 2 * dampingRatio * omega
        let clampedVelocity = min(4000, max(-4000, velocity))
        let displacement = position - target
        let acceleration = -stiffness * displacement - damping * clampedVelocity
        let nextVelocity = clampedVelocity + acceleration * dt
        let nextPosition = position + nextVelocity * dt
        if !nextPosition.isFinite || !nextVelocity.isFinite {
            return (target, 0, true)
        }
        let settled = abs(nextPosition - target) < 0.25 && abs(nextVelocity) < 8
        return settled ? (target, 0, true) : (nextPosition, nextVelocity, false)
    }

    static func closestFloatingState(to predictedHeight: CGFloat, maxHeight: CGFloat) -> PanelState {
        guard predictedHeight.isFinite else { return .medium }
        return allCases.min { lhs, rhs in
            abs(floatingHeight(for: lhs, maxHeight: maxHeight) - predictedHeight) <
            abs(floatingHeight(for: rhs, maxHeight: maxHeight) - predictedHeight)
        } ?? .medium
    }

    static func floatingDetailCardOpacity(
        panelState: PanelState,
        livePanelHeight: CGFloat,
        maxPanelHeight: CGFloat,
        cardHeight: CGFloat
    ) -> CGFloat {
        guard livePanelHeight.isFinite, maxPanelHeight.isFinite, cardHeight.isFinite else {
            return 0
        }
        guard panelState != .high, cardHeight > 0 else { return 0 }
        let remaining = maxPanelHeight - livePanelHeight - detailCardSpacing
        let fadeRange: CGFloat = 40
        if remaining >= cardHeight + fadeRange { return 1 }
        if remaining <= cardHeight { return 0 }
        return (remaining - cardHeight) / fadeRange
    }
}

/// Persistent sheet header shown above the TabView across all tabs.
struct SheetHeader: View {
    @Environment(AppState.self) private var appState
    let onDiceRoll: () -> Void
    @Binding var selectedDiceContinents: Set<Continent>
    @Binding var selectedDiceAirlines: Set<String>
    @Binding var diceIncludesAllEntryRequirements: Bool
    var isFloatingPanel = false
    var profilePopoverArrowEdge: Edge = .top
    @Environment(UserProfileStore.self) private var profileStore
    @Environment(FriendStore.self) private var friendStore
    @State private var showProfileMenu = false
    @State private var showProfile = false
    @State private var showSettings = false
    @State private var pendingMenuSheet: PendingMenuSheet?
    @State private var showNoMatchingCountries = false
    @State private var showAirlineDataError = false

    private enum PendingMenuSheet { case profile, settings }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Where Can I Go?")
                        .font(.title2.bold())
                        .padding(.top, isFloatingPanel ? 0 : 10)
                        .padding(.leading, 6)
                    Text(passportLabel)
                        .font(.caption).foregroundStyle(.secondary)
                        .padding(6)
                }
                Spacer()
                diceMenu
                profileMenu
            }
            .padding(.horizontal, 20)
            .padding(.top, isFloatingPanel ? 0 : 16)
            .padding(.bottom, 10)
        }
        .sheet(isPresented: $showProfile) {
            UserProfileView(profileStore: profileStore, passportCode: appState.data.passportCode)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(profileStore: profileStore, friendStore: friendStore)
        }
        .alert("Unable to Load Profile", isPresented: Binding {
            profileStore.loadError != nil
        } set: { isPresented in
            if !isPresented { profileStore.loadError = nil }
        }) {
            Button("Retry") { profileStore.load() }
            Button("Close", role: .cancel) { profileStore.loadError = nil }
        } message: {
            Text(verbatim: profileStore.loadError ?? "")
        }
        .alert("No Matching Countries", isPresented: $showNoMatchingCountries) {
            if !selectedDiceContinents.isEmpty {
                Button("All Continents") {
                    selectedDiceContinents.removeAll()
                }
            }
            if !selectedDiceAirlines.isEmpty {
                Button("Remove Airline Restriction") {
                    selectedDiceAirlines.removeAll()
                }
            }
            Button("OK", role: .cancel) { }
        } message: {
            Text("No countries match your current passport and dice options.")
        }
        .alert("Airline Data Unavailable", isPresented: $showAirlineDataError) {
            Button("OK", role: .cancel) { }
        } message: {
            Text("Unable to load airline destinations. Please restart the app or report this issue.")
        }
    }

    private var profileMenu: some View {
        Button {
            showProfileMenu = true
        } label: {
            ProfileAvatar(photoData: profileStore.profile.photoData, size: 32)
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.glass)
        .accessibilityLabel("User Profile")
        .accessibilityValue(profileStore.profile.displayName)
        .popover(isPresented: $showProfileMenu, arrowEdge: profilePopoverArrowEdge) {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    pendingMenuSheet = .profile
                    showProfileMenu = false
                } label: {
                    HStack(spacing: 14) {
                        ProfileAvatar(photoData: profileStore.profile.photoData, size: 48)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(verbatim: profileStore.profile.displayName)
                                .font(.headline)
                            Text("Edit Profile")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8)
                    .contentShape(Rectangle())
                }
                Divider()
                Button {
                    pendingMenuSheet = .settings
                    showProfileMenu = false
                } label: {
                    Label("Settings", systemImage: "gearshape")
                        .font(.body)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .padding(20)
            .frame(minWidth: 260, maxWidth: 340)
            .presentationCompactAdaptation(.popover)
        }
        .onChange(of: showProfileMenu) { _, isShowing in
            guard !isShowing, let pending = pendingMenuSheet else { return }
            pendingMenuSheet = nil
            Task { @MainActor in
                switch pending {
                case .profile:
                    if profileStore.loadFailed { profileStore.load() }
                    if !profileStore.loadFailed { showProfile = true }
                case .settings:
                    showSettings = true
                }
            }
        }
    }

    private var diceFilterCount: Int {
        selectedDiceContinents.count + selectedDiceAirlines.count
    }

    private var diceBadge: some View {
        Text(diceFilterCount, format: .number)
            .font(.caption2.weight(.bold))
            .monospacedDigit()
            .foregroundStyle(.white)
            .padding(.horizontal, 5)
            .frame(minWidth: 20, minHeight: 20)
            .background(.red, in: Capsule())
            .offset(x: 2, y: -2)
            .opacity(diceFilterCount > 0 ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var diceMenu: some View {
        Menu {
            Menu {
                Toggle("All Continents", isOn: allDiceContinentsBinding)
                Divider()
                ForEach(Continent.allCases, id: \.self) { continent in
                    Toggle(continent.localizedTitle, isOn: setMembershipBinding($selectedDiceContinents, element: continent))
                }
            } label: {
                Label("Continent", systemImage: "globe")
            }
            Menu {
                if case .success = AirlineRepository.catalog {
                    Toggle("No Airline Restriction", isOn: noDiceAirlineRestrictionBinding)
                    Toggle("All Airlines", isOn: allDiceAirlinesBinding)
                    Divider()
                    ForEach(diceAirlines) { airline in
                        Toggle(airline.localizedName, isOn: setMembershipBinding($selectedDiceAirlines, element: airline.id))
                    }
                } else {
                    Button("Airline Data Unavailable") {
                        showAirlineDataError = true
                    }
                }
            } label: {
                Label("Airlines", systemImage: "airplane")
            }
            Divider()
            Toggle("Accessible Countries Only", isOn: accessibleDiceCountriesOnlyBinding)
            Toggle("Include All Entry Requirements", isOn: $diceIncludesAllEntryRequirements)
        } label: {
            Image(systemName: "dice.fill")
                .font(.title3)
                .foregroundStyle(diceIncludesAllEntryRequirements ? Color.accentColor : Color.primary)
                .frame(minWidth: 44, minHeight: 44)
                .overlay(alignment: .topTrailing) {
                    diceBadge
                }
        } primaryAction: {
            randomSelectCountry()
        }
        .buttonStyle(.glass)
        .menuActionDismissBehavior(.disabled)
        .disabled(appState.diceSpinTarget != nil)
        .accessibilityLabel("Random select a country")
        .accessibilityValue(diceAccessibilityValue)
        .accessibilityHint("Touch and hold to change dice options.")
        .help("Dice Options")
    }

    private var allDiceContinentsBinding: Binding<Bool> {
        Binding {
            selectedDiceContinents.isEmpty
        } set: { _ in
            selectedDiceContinents.removeAll()
        }
    }

    private var diceAirlines: [Airline] {
        if case let .success(airlines) = AirlineRepository.catalog {
            return airlines
        }
        return []
    }

    private var allDiceAirlinesBinding: Binding<Bool> {
        Binding {
            !diceAirlines.isEmpty && Set(diceAirlines.map(\.id)).isSubset(of: selectedDiceAirlines)
        } set: { isSelected in
            selectedDiceAirlines = isSelected ? Set(diceAirlines.map(\.id)) : []
        }
    }

    private var noDiceAirlineRestrictionBinding: Binding<Bool> {
        Binding {
            selectedDiceAirlines.isEmpty
        } set: { isSelected in
            if isSelected {
                selectedDiceAirlines.removeAll()
            }
        }
    }

    private var accessibleDiceCountriesOnlyBinding: Binding<Bool> {
        Binding {
            !diceIncludesAllEntryRequirements
        } set: { isSelected in
            diceIncludesAllEntryRequirements = !isSelected
        }
    }

    private var diceAccessibilityValue: String {
        let continents = selectedDiceContinents.isEmpty
            ? String(localized: "All Continents")
            : Continent.allCases.filter { selectedDiceContinents.contains($0) }
                .map(\.localizedTitle).joined(separator: ", ")
        let entryRequirements = diceIncludesAllEntryRequirements
            ? String(localized: "All Entry Requirements")
            : String(localized: "Accessible Countries Only")
        let airlines = selectedDiceAirlines.isEmpty
            ? String(localized: "No Airline Restriction")
            : diceAirlines.filter { selectedDiceAirlines.contains($0.id) }
                .map(\.localizedName).joined(separator: ", ")
        return [continents, airlines, entryRequirements].joined(separator: ", ")
    }

    private var passportLabel: String {
        let c = appState.country(for: appState.data.passportCode)
        let countryName = c?.localizedName() ?? appState.data.passportCode
        return String(localized: "\(c?.flag ?? "🛂") \(countryName) Passport")
    }

    private func randomSelectCountry() {
        guard appState.diceSpinTarget == nil else { return }
        var airlineDestinations: Set<String> = []
        if !selectedDiceAirlines.isEmpty {
            guard case let .success(airlines) = AirlineRepository.catalog else {
                showAirlineDataError = true
                return
            }
            airlineDestinations = AirlineRepository.destinationCodes(for: selectedDiceAirlines, in: airlines)
        }
        let eligible = appState.countries.filter { country in
            guard country.code != appState.data.passportCode else { return false }
            let continent = Continent.of(country.code)
            let matchesContinent = selectedDiceContinents.isEmpty ||
                continent.map { selectedDiceContinents.contains($0) } == true
            let matchesAirline = selectedDiceAirlines.isEmpty || airlineDestinations.contains(country.code)
            return matchesContinent && matchesAirline &&
                (diceIncludesAllEntryRequirements || appState.visaEligibility(for: country.code).isAccessible)
        }
        guard let picked = eligible.randomElement() else {
            showNoMatchingCountries = true
            return
        }
        appState.selectedCountryCode = nil
        appState.diceSpinTarget = picked.code
        onDiceRoll()
    }
}
