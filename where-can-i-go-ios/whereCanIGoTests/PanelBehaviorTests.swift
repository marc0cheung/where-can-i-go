import CoreGraphics
import SwiftUI
import XCTest
@testable import whereCanIGo

final class PanelBehaviorTests: XCTestCase {
    // MARK: - Layout routing (iPhone, iPad regular, iPad compact, Duo side strip, landscape)

    func testShouldUseCollapsibleSheetRemovesPhoneIdiomRestriction() {
        // Standard iPhone portrait & iPad compact Split View / Slide Over.
        XCTAssertTrue(
            PanelState.shouldUseCollapsibleSheet(
                horizontalSizeClass: .compact,
                verticalSizeClass: .regular,
                hasSideStrip: false
            )
        )
        // Regular-width iPad uses the floating panel, not the system sheet.
        XCTAssertFalse(
            PanelState.shouldUseCollapsibleSheet(
                horizontalSizeClass: .regular,
                verticalSizeClass: .regular,
                hasSideStrip: false
            )
        )
        XCTAssertFalse(
            PanelState.shouldUseCollapsibleSheet(
                horizontalSizeClass: .regular,
                verticalSizeClass: .compact,
                hasSideStrip: false
            )
        )
        // Landscape compact iPhone keeps the legacy standard sheet.
        XCTAssertFalse(
            PanelState.shouldUseCollapsibleSheet(
                horizontalSizeClass: .compact,
                verticalSizeClass: .compact,
                hasSideStrip: false
            )
        )
        // Duo outer display with trailing side strip stays on sideStrip layout.
        XCTAssertFalse(
            PanelState.shouldUseCollapsibleSheet(
                horizontalSizeClass: .compact,
                verticalSizeClass: .regular,
                hasSideStrip: true
            )
        )
        // Nil size class fails safe to non-collapsible.
        XCTAssertFalse(
            PanelState.shouldUseCollapsibleSheet(
                horizontalSizeClass: nil,
                verticalSizeClass: .regular,
                hasSideStrip: false
            )
        )
    }

    func testHasSideStripHandlesSymmetricAndNonFiniteInsets() {
        XCTAssertTrue(
            PanelState.hasSideStrip(horizontalSizeClass: .compact, leadingSafeInset: 0, trailingSafeInset: 44)
        )
        // Landscape iPhones have symmetric insets.
        XCTAssertFalse(
            PanelState.hasSideStrip(horizontalSizeClass: .compact, leadingSafeInset: 47, trailingSafeInset: 47)
        )
        // Regular-width iPad never activates side-strip mode.
        XCTAssertFalse(
            PanelState.hasSideStrip(horizontalSizeClass: .regular, leadingSafeInset: 0, trailingSafeInset: 44)
        )
        // Boundary and non-finite inputs.
        XCTAssertFalse(
            PanelState.hasSideStrip(horizontalSizeClass: .compact, leadingSafeInset: 0, trailingSafeInset: 20)
        )
        XCTAssertFalse(
            PanelState.hasSideStrip(horizontalSizeClass: .compact, leadingSafeInset: 1, trailingSafeInset: 44)
        )
        XCTAssertFalse(
            PanelState.hasSideStrip(horizontalSizeClass: .compact, leadingSafeInset: .nan, trailingSafeInset: 44)
        )
        XCTAssertFalse(
            PanelState.hasSideStrip(horizontalSizeClass: .compact, leadingSafeInset: 0, trailingSafeInset: .infinity)
        )
    }

    // MARK: - Parity rules for initial state, taps, dice, card, and home button

    func testStateTransitionsMatchiPhoneParityOniPad() {
        XCTAssertEqual(PanelState.initialPanelState(isCollapsible: true, isRegularWidth: false), .medium)
        XCTAssertEqual(PanelState.initialPanelState(isCollapsible: false, isRegularWidth: true), .medium)
        XCTAssertEqual(PanelState.initialPanelState(isCollapsible: false, isRegularWidth: false), .low)

        XCTAssertEqual(PanelState.dicePreviewState(isCollapsible: true, isRegularWidth: false), .medium)
        XCTAssertEqual(PanelState.dicePreviewState(isCollapsible: false, isRegularWidth: true), .medium)
        XCTAssertEqual(PanelState.dicePreviewState(isCollapsible: false, isRegularWidth: false), .low)

        // Map tap drops .high -> .medium on collapsible/floating, leaves .medium/.low alone.
        XCTAssertEqual(PanelState.nextStateOnMapTap(current: .high, isCollapsibleOrFloating: true), .medium)
        XCTAssertEqual(PanelState.nextStateOnMapTap(current: .medium, isCollapsibleOrFloating: true), .medium)
        XCTAssertEqual(PanelState.nextStateOnMapTap(current: .low, isCollapsibleOrFloating: true), .low)
        // Legacy layout keeps old behavior.
        XCTAssertEqual(PanelState.nextStateOnMapTap(current: .high, isCollapsibleOrFloating: false), .low)
        XCTAssertEqual(PanelState.nextStateOnMapTap(current: .medium, isCollapsibleOrFloating: false), .low)

        // Tab selection expands .low -> .medium on collapsible/floating.
        XCTAssertEqual(PanelState.nextStateOnTabSelect(current: .low, isCollapsibleOrFloating: true), .medium)
        XCTAssertEqual(PanelState.nextStateOnTabSelect(current: .medium, isCollapsibleOrFloating: true), .medium)
        XCTAssertEqual(PanelState.nextStateOnTabSelect(current: .high, isCollapsibleOrFloating: true), .high)
        XCTAssertEqual(PanelState.nextStateOnTabSelect(current: .low, isCollapsibleOrFloating: false), .low)

        // CountryDetailCard hides at .high on both iPhone collapsible and iPad floating.
        XCTAssertFalse(
            PanelState.showsCountryDetailCard(panelState: .high, isRegularWidth: true, isCollapsible: false)
        )
        XCTAssertTrue(
            PanelState.showsCountryDetailCard(panelState: .medium, isRegularWidth: true, isCollapsible: false)
        )
        XCTAssertTrue(
            PanelState.showsCountryDetailCard(panelState: .low, isRegularWidth: true, isCollapsible: false)
        )
        XCTAssertFalse(
            PanelState.showsCountryDetailCard(panelState: .high, isRegularWidth: false, isCollapsible: true)
        )
        XCTAssertTrue(
            PanelState.showsCountryDetailCard(panelState: .medium, isRegularWidth: false, isCollapsible: true)
        )
        XCTAssertTrue(
            PanelState.showsCountryDetailCard(panelState: .high, isRegularWidth: false, isCollapsible: false)
        )

        // Home button stays visible at .high on iPad regular width, hidden at .high on iPhone.
        XCTAssertTrue(PanelState.showsHomeButton(panelState: .high, isRegularWidth: true))
        XCTAssertFalse(PanelState.showsHomeButton(panelState: .high, isRegularWidth: false))
        XCTAssertTrue(PanelState.showsHomeButton(panelState: .medium, isRegularWidth: false))
        XCTAssertTrue(PanelState.showsHomeButton(panelState: .low, isRegularWidth: false))
    }

    func testAccessibilityStepAdjustment() {
        XCTAssertEqual(PanelState.nextState(from: .low, for: .increment), .medium)
        XCTAssertEqual(PanelState.nextState(from: .medium, for: .increment), .high)
        XCTAssertEqual(PanelState.nextState(from: .high, for: .increment), .high)
        XCTAssertEqual(PanelState.nextState(from: .high, for: .decrement), .medium)
        XCTAssertEqual(PanelState.nextState(from: .medium, for: .decrement), .low)
        XCTAssertEqual(PanelState.nextState(from: .low, for: .decrement), .low)
    }

    // MARK: - Floating panel sizing and edge cases

    func testFloatingHeightsMatchiPhonePortraitMetrics() {
        let maxHeight: CGFloat = 760
        XCTAssertEqual(PanelState.floatingHeight(for: .low, maxHeight: maxHeight), 92)
        XCTAssertEqual(PanelState.floatingHeight(for: .medium, maxHeight: maxHeight), 300)
        XCTAssertEqual(PanelState.floatingHeight(for: .high, maxHeight: maxHeight), 760)
        XCTAssertEqual(PanelState.floatingExpandedCornerRadius, 55)

        // Tall iPad portrait caps `.high` at floatingMaxExpandedHeight (780).
        XCTAssertEqual(PanelState.floatingHeight(for: .high, maxHeight: 1120), 780)
        XCTAssertEqual(PanelState.clampedFloatingHeight(1120, maxHeight: 1120), 780)

        // Degenerate short viewport clamps cleanly without inverting detents.
        XCTAssertEqual(PanelState.floatingHeight(for: .low, maxHeight: 50), 92)
        XCTAssertEqual(PanelState.floatingHeight(for: .medium, maxHeight: 50), 92)
        XCTAssertEqual(PanelState.floatingHeight(for: .high, maxHeight: 50), 92)

        XCTAssertEqual(PanelState.floatingHeight(for: .medium, maxHeight: 200), 200)
        XCTAssertEqual(PanelState.floatingHeight(for: .high, maxHeight: 200), 200)

        // Non-finite maxHeight falls back safely.
        XCTAssertEqual(PanelState.floatingHeight(for: .low, maxHeight: .nan), 92)
        XCTAssertEqual(PanelState.floatingHeight(for: .medium, maxHeight: .infinity), 300)
        XCTAssertEqual(PanelState.floatingHeight(for: .high, maxHeight: -.infinity), 300)
    }

    func testFloatingMaxHeightAccountsForSafeAreasAndExtremeInputs() {
        // iPad A16 landscape: full 820pt, top 24, bottom 20 -> safeAreaHeight 776.
        // topPadding = max(44, 24+16) = 44 (clears status/menu bar), bottomPadding = 28 -> max = 748.
        XCTAssertEqual(
            PanelState.floatingMaxHeight(safeAreaHeight: 776, topSafeInset: 24, bottomSafeInset: 20),
            748
        )
        // Home-button iPad: bottom 0 -> bottomPadding = 24, topPadding = max(44, 20+16) = 44 -> 768 - 68 = 700.
        XCTAssertEqual(
            PanelState.floatingMaxHeight(safeAreaHeight: 748, topSafeInset: 20, bottomSafeInset: 0),
            700
        )
        // Tiny keyboard/Split View viewport never drops below compactLowHeight (92).
        XCTAssertEqual(
            PanelState.floatingMaxHeight(safeAreaHeight: 60, topSafeInset: 24, bottomSafeInset: 20),
            92
        )
        // Overflow guard for extreme finite values.
        XCTAssertEqual(
            PanelState.floatingMaxHeight(
                safeAreaHeight: .greatestFiniteMagnitude,
                topSafeInset: 100,
                bottomSafeInset: 0
            ),
            PanelState.floatingMediumHeight
        )
        XCTAssertEqual(
            PanelState.floatingMaxHeight(
                safeAreaHeight: .greatestFiniteMagnitude,
                topSafeInset: .greatestFiniteMagnitude,
                bottomSafeInset: .greatestFiniteMagnitude
            ),
            PanelState.floatingMediumHeight
        )
        // Negative / non-finite values fail safe.
        XCTAssertEqual(
            PanelState.floatingMaxHeight(safeAreaHeight: .nan, topSafeInset: 24, bottomSafeInset: 20),
            PanelState.floatingMediumHeight
        )
        XCTAssertEqual(
            PanelState.floatingMaxHeight(safeAreaHeight: 500, topSafeInset: -10, bottomSafeInset: .infinity),
            432 // 500 + 0 - max(44, 0+16) - max(24, 0+8)
        )
    }

    func testFloatingPanelWidthRespectsStandardWidthAndNarrowWindows() {
        XCTAssertEqual(
            PanelState.floatingPanelWidth(safeAreaWidth: 1180, leadingSafeInset: 0, trailingSafeInset: 0),
            390
        )
        // Narrow regular-width window shrinks instead of overflowing.
        XCTAssertEqual(
            PanelState.floatingPanelWidth(safeAreaWidth: 380, leadingSafeInset: 0, trailingSafeInset: 0),
            348
        )
        // Non-zero symmetric landscape insets (e.g. Pro Max landscape).
        XCTAssertEqual(
            PanelState.floatingPanelWidth(safeAreaWidth: 814, leadingSafeInset: 59, trailingSafeInset: 59),
            390
        )
        // Zero / negative / non-finite width returns 0 safely.
        XCTAssertEqual(
            PanelState.floatingPanelWidth(safeAreaWidth: 0, leadingSafeInset: 0, trailingSafeInset: 0),
            0
        )
        XCTAssertEqual(
            PanelState.floatingPanelWidth(safeAreaWidth: .nan, leadingSafeInset: 0, trailingSafeInset: 0),
            0
        )
    }

    func testRubberBandingAndSpringPhysics() {
        let maxHeight: CGFloat = 780
        // Inside range tracks 1:1.
        XCTAssertEqual(PanelState.rubberBandedFloatingHeight(300, maxHeight: maxHeight), 300)
        // Below .low resists without collapsing below 72pt.
        let below = PanelState.rubberBandedFloatingHeight(-1000, maxHeight: maxHeight)
        XCTAssertLessThan(below, 92)
        XCTAssertGreaterThan(below, 72)
        // Above .high resists without exceeding 824pt.
        let above = PanelState.rubberBandedFloatingHeight(2000, maxHeight: maxHeight)
        XCTAssertGreaterThan(above, 780)
        XCTAssertLessThan(above, 824)
        // Non-finite fails safe.
        XCTAssertEqual(PanelState.rubberBandedFloatingHeight(.nan, maxHeight: maxHeight), 300)

        // Spring advances cleanly from .low (92) toward .medium (300) and settles.
        var pos: CGFloat = 92
        var vel: CGFloat = 0
        var settled = false
        for _ in 0..<120 {
            let step = PanelState.springStep(position: pos, velocity: vel, target: 300, deltaTime: 1.0 / 60.0)
            pos = step.position
            vel = step.velocity
            if step.isSettled {
                settled = true
                break
            }
        }
        XCTAssertTrue(settled)
        XCTAssertEqual(pos, 300, accuracy: 0.5)
        XCTAssertTrue(PanelState.springStep(position: .nan, velocity: 0, target: 300, deltaTime: 1.0 / 60.0).isSettled)
    }

    func testClampedFloatingHeightAndClosestStateSnapping() {
        let maxHeight: CGFloat = 760
        XCTAssertEqual(PanelState.clampedFloatingHeight(-500, maxHeight: maxHeight), 92)
        XCTAssertEqual(PanelState.clampedFloatingHeight(5000, maxHeight: maxHeight), 760)
        XCTAssertEqual(PanelState.clampedFloatingHeight(300, maxHeight: maxHeight), 300)
        XCTAssertEqual(PanelState.clampedFloatingHeight(.nan, maxHeight: maxHeight), 300)
        XCTAssertEqual(PanelState.clampedFloatingHeight(.infinity, maxHeight: maxHeight), 300)

        // Exact snaps and velocity extremes.
        XCTAssertEqual(PanelState.closestFloatingState(to: 92, maxHeight: maxHeight), .low)
        XCTAssertEqual(PanelState.closestFloatingState(to: 190, maxHeight: maxHeight), .low)
        XCTAssertEqual(PanelState.closestFloatingState(to: 200, maxHeight: maxHeight), .medium)
        XCTAssertEqual(PanelState.closestFloatingState(to: 520, maxHeight: maxHeight), .medium)
        XCTAssertEqual(PanelState.closestFloatingState(to: 540, maxHeight: maxHeight), .high)
        XCTAssertEqual(PanelState.closestFloatingState(to: 10_000, maxHeight: maxHeight), .high)
        XCTAssertEqual(PanelState.closestFloatingState(to: -10_000, maxHeight: maxHeight), .low)
        XCTAssertEqual(PanelState.closestFloatingState(to: .nan, maxHeight: maxHeight), .medium)

        // Tie-break when viewport is collapsed to 92pt picks lowest state deterministically.
        XCTAssertEqual(PanelState.closestFloatingState(to: 92, maxHeight: 92), .low)
    }

    // MARK: - Shared transition metrics & corner radius morphing

    func testFloatingTransitionMetricsInterpolateGlassMaterialSolidAndCorners() {
        let collapsed = PanelTransitionMetrics.compute(
            visibleHeight: 92,
            boundsHeight: 92,
            maxHeight: 760,
            headerNaturalHeight: 84,
            expandedCornerRadius: PanelState.floatingExpandedCornerRadius,
            isFloating: true
        )
        XCTAssertEqual(collapsed.reveal, 0, accuracy: 0.001)
        // Floating mode omits outer UIGlassEffect at .low so the native tab bar pill has no grey halo.
        XCTAssertEqual(collapsed.glassAlpha, 0, accuracy: 0.001)
        XCTAssertEqual(collapsed.materialAlpha, 0, accuracy: 0.001)
        XCTAssertEqual(collapsed.solidAlpha, 0, accuracy: 0.001)
        XCTAssertEqual(collapsed.headerAlpha, 0, accuracy: 0.001)
        XCTAssertFalse(collapsed.isInteractive)
        XCTAssertEqual(collapsed.cornerRadius, 46, accuracy: 0.001) // capsule at 92pt height
        XCTAssertEqual(collapsed.headerMaskHeight, 0, accuracy: 0.001)

        let preview = PanelTransitionMetrics.compute(
            visibleHeight: 300,
            boundsHeight: 300,
            maxHeight: 760,
            headerNaturalHeight: 84,
            expandedCornerRadius: PanelState.floatingExpandedCornerRadius,
            isFloating: true
        )
        XCTAssertEqual(preview.reveal, 1, accuracy: 0.001)
        XCTAssertEqual(preview.glassAlpha, 0, accuracy: 0.001)
        XCTAssertEqual(preview.materialAlpha, 1, accuracy: 0.001)
        XCTAssertEqual(preview.solidAlpha, 0, accuracy: 0.001)
        XCTAssertEqual(preview.headerAlpha, 1, accuracy: 0.001)
        XCTAssertTrue(preview.isInteractive)
        XCTAssertEqual(preview.cornerRadius, 55, accuracy: 0.001) // matches iPhone 55pt corner radius
        XCTAssertEqual(preview.headerMaskHeight, 84, accuracy: 0.001)

        let expanded = PanelTransitionMetrics.compute(
            visibleHeight: 760,
            boundsHeight: 760,
            maxHeight: 760,
            headerNaturalHeight: 84,
            expandedCornerRadius: PanelState.floatingExpandedCornerRadius,
            isFloating: true
        )
        XCTAssertEqual(expanded.reveal, 1, accuracy: 0.001)
        XCTAssertEqual(expanded.solidAlpha, 1, accuracy: 0.001)
        XCTAssertEqual(expanded.cornerRadius, 55, accuracy: 0.001)
        XCTAssertTrue(expanded.isInteractive)

        // Mid-transition never enables hit-testing early (prevents invisible tap-through).
        let mid = PanelTransitionMetrics.compute(
            visibleHeight: 150,
            boundsHeight: 150,
            maxHeight: 760,
            headerNaturalHeight: 84,
            expandedCornerRadius: PanelState.floatingExpandedCornerRadius,
            isFloating: true
        )
        XCTAssertFalse(mid.isInteractive)
        XCTAssertFalse(mid.isHeaderInteractive)
        XCTAssertEqual(mid.cornerRadius, 55, accuracy: 0.001)
        XCTAssertGreaterThan(mid.materialAlpha, 0)
        XCTAssertLessThan(mid.materialAlpha, 1)

        // AX5 tall header remains non-interactive while clipped by the mask even when reveal == 1.
        let axClipped = PanelTransitionMetrics.compute(
            visibleHeight: 265,
            boundsHeight: 265,
            maxHeight: 760,
            headerNaturalHeight: 200,
            expandedCornerRadius: PanelState.floatingExpandedCornerRadius,
            isFloating: true
        )
        XCTAssertEqual(axClipped.reveal, 1, accuracy: 0.001)
        XCTAssertLessThan(axClipped.headerMaskHeight, 200)
        XCTAssertFalse(axClipped.isHeaderInteractive)
    }

    func testSheetTransitionMetricsPreserveiPhoneFormulaAndRejectNonFiniteInputs() {
        let phoneCollapsed = PanelTransitionMetrics.compute(
            visibleHeight: 92,
            boundsHeight: 92,
            maxHeight: 800,
            headerNaturalHeight: 84,
            expandedCornerRadius: 55,
            isFloating: false
        )
        XCTAssertEqual(phoneCollapsed.cornerRadius, 46, accuracy: 0.001)
        XCTAssertFalse(phoneCollapsed.isInteractive)

        let phoneExpanded = PanelTransitionMetrics.compute(
            visibleHeight: 750,
            boundsHeight: 750,
            maxHeight: 800,
            headerNaturalHeight: 84,
            expandedCornerRadius: 55,
            isFloating: false
        )
        XCTAssertEqual(phoneExpanded.cornerRadius, 55, accuracy: 0.001)
        XCTAssertTrue(phoneExpanded.isInteractive)

        let bad = PanelTransitionMetrics.compute(
            visibleHeight: .nan,
            boundsHeight: -.infinity,
            maxHeight: 0,
            headerNaturalHeight: .infinity,
            expandedCornerRadius: .nan,
            isFloating: true
        )
        XCTAssertTrue(bad.reveal.isFinite)
        XCTAssertTrue(bad.cornerRadius.isFinite)
        XCTAssertTrue(bad.headerMaskHeight.isFinite)
        XCTAssertFalse(bad.isInteractive)
    }

    func testPanelVisibleHeightCalculatorRejectsNonFiniteInputs() {
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: 600, width: 393, height: 400),
                windowBounds: CGRect(x: 0, y: 0, width: 393, height: 852),
                bottomSafeAreaInset: 34
            ),
            218
        )
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: 0, y: 900, width: 393, height: 100),
                windowBounds: CGRect(x: 0, y: 0, width: 393, height: 852),
                bottomSafeAreaInset: 34
            ),
            0
        )
        XCTAssertEqual(
            PanelVisibleHeightCalculator.computeVisibleHeight(
                frameInWindow: CGRect(x: CGFloat.nan, y: 600, width: 393, height: 400),
                windowBounds: CGRect(x: 0, y: 0, width: 393, height: 852),
                bottomSafeAreaInset: 34
            ),
            0
        )
    }

    // MARK: - Stats layout hysteresis & CountryDetailCard opacity during upward drag

    func testStatsHysteresisAndCollapseGuard() {
        // Initial measurement uses expandThreshold (410).
        XCTAssertEqual(
            PanelStatsHysteresis.nextCompactState(current: nil, visibleHeight: 265, isCollapsingToLow: false),
            true
        )
        XCTAssertEqual(
            PanelStatsHysteresis.nextCompactState(current: nil, visibleHeight: 410, isCollapsingToLow: false),
            false
        )
        // Hysteresis dead zone (356...409) preserves current state.
        XCTAssertEqual(
            PanelStatsHysteresis.nextCompactState(current: true, visibleHeight: 390, isCollapsingToLow: false),
            true
        )
        XCTAssertEqual(
            PanelStatsHysteresis.nextCompactState(current: false, visibleHeight: 390, isCollapsingToLow: false),
            false
        )
        // Crossing thresholds flips state.
        XCTAssertEqual(
            PanelStatsHysteresis.nextCompactState(current: true, visibleHeight: 410, isCollapsingToLow: false),
            false
        )
        XCTAssertEqual(
            PanelStatsHysteresis.nextCompactState(current: false, visibleHeight: 355, isCollapsingToLow: false),
            true
        )
        // Interactive drag down from .high past collapseThreshold (355).
        XCTAssertEqual(
            PanelStatsHysteresis.nextCompactState(current: false, visibleHeight: 350, isCollapsingToLow: false),
            true
        )
        // Collapsing toward .low suppresses mid-collapse flip.
        XCTAssertNil(
            PanelStatsHysteresis.nextCompactState(current: true, visibleHeight: 600, isCollapsingToLow: true)
        )
        // Non-finite heights are ignored.
        XCTAssertNil(
            PanelStatsHysteresis.nextCompactState(current: true, visibleHeight: .nan, isCollapsingToLow: false)
        )
    }

    func testFloatingDetailCardVisibilityPreventsTopOverflow() {
        // Comfortable room above .medium (265pt).
        XCTAssertEqual(
            PanelState.floatingDetailCardOpacity(
                panelState: .medium,
                livePanelHeight: 265,
                maxPanelHeight: 760,
                cardHeight: 110
            ),
            1,
            accuracy: 0.001
        )
        // Already at .high -> always hidden.
        XCTAssertEqual(
            PanelState.floatingDetailCardOpacity(
                panelState: .high,
                livePanelHeight: 760,
                maxPanelHeight: 760,
                cardHeight: 110
            ),
            0,
            accuracy: 0.001
        )
        // Dragging upward so panel + card exceeds maxPanelHeight -> fades out cleanly.
        let squeezed = PanelState.floatingDetailCardOpacity(
            panelState: .medium,
            livePanelHeight: 700,
            maxPanelHeight: 760,
            cardHeight: 110
        )
        XCTAssertEqual(squeezed, 0, accuracy: 0.001)

        // Mid-fade between availableRoom = cardHeight + 40 and cardHeight.
        let fading = PanelState.floatingDetailCardOpacity(
            panelState: .medium,
            livePanelHeight: 620, // remaining = 760 - 620 - 12 = 128 -> between 110 and 150
            maxPanelHeight: 760,
            cardHeight: 110
        )
        XCTAssertGreaterThan(fading, 0)
        XCTAssertLessThan(fading, 1)

        // Unmeasured cardHeight (0) stays hidden to prevent a 1-frame top-edge flash.
        XCTAssertEqual(
            PanelState.floatingDetailCardOpacity(
                panelState: .medium,
                livePanelHeight: 760,
                maxPanelHeight: 760,
                cardHeight: 0
            ),
            0,
            accuracy: 0.001
        )
        // Non-finite inputs fail safe to 0 when invalid.
        XCTAssertEqual(
            PanelState.floatingDetailCardOpacity(
                panelState: .medium,
                livePanelHeight: .nan,
                maxPanelHeight: 760,
                cardHeight: 110
            ),
            0
        )
    }
}
