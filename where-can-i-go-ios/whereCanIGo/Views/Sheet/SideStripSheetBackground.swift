import SwiftUI
import UIKit

/// Replaces the system sheet's default glass with a fully clear background so
/// the custom backdrop inside `CollapsiblePanelTabs` shows through on iPhone.
/// Restores the default when disabled.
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
