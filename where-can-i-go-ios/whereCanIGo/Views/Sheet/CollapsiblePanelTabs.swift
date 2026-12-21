import SwiftUI
import UIKit

/// One system tab bar owns selection and its interactive lens at all three heights.
/// Avoids reassigning `host.rootView` on every drag frame so hidden tabs never re-render at 60-120 Hz.
struct CollapsiblePanelTabs<Content: View>: UIViewControllerRepresentable {
    let tabs: [PanelTab]
    let selection: PanelTab
    let reveal: CGFloat
    let onSelect: (PanelTab) -> Void
    let content: (PanelTab) -> Content

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UITabBarController {
        let controller = UITabBarController()
        controller.delegate = context.coordinator
        controller.tabBarMinimizeBehavior = .never
        controller.view.backgroundColor = .clear
        let bar = controller.tabBar
        bar.tintColor = .systemBlue
        bar.unselectedItemTintColor = .label
        let appearance = bar.standardAppearance.copy()
        for layout in [appearance.stackedLayoutAppearance, appearance.inlineLayoutAppearance,
                       appearance.compactInlineLayoutAppearance] {
            layout.normal.iconColor = .label
            layout.normal.titleTextAttributes = [.foregroundColor: UIColor.label]
            layout.selected.iconColor = .systemBlue
            layout.selected.titleTextAttributes = [.foregroundColor: UIColor.systemBlue]
        }
        bar.standardAppearance = appearance
        bar.scrollEdgeAppearance = appearance

        rebuildHosts(on: controller, context: context)
        return controller
    }

    func updateUIViewController(_ controller: UITabBarController, context: Context) {
        let tabsChanged = context.coordinator.tabs != tabs
        context.coordinator.tabs = tabs
        context.coordinator.onSelect = onSelect

        if tabsChanged {
            rebuildHosts(on: controller, context: context)
        } else {
            // Update titles in case locale changed, without touching rootView during drag frames.
            for (tab, host) in zip(tabs, context.coordinator.hosts) {
                let title = tab.localizedTitle
                if host.tabBarItem.title != title {
                    host.tabBarItem.title = title
                }
            }
        }

        let isInteractive = reveal == 1
        let hideA11y = reveal < 1
        for host in context.coordinator.hosts {
            if host.view.alpha != reveal { host.view.alpha = reveal }
            if host.view.isUserInteractionEnabled != isInteractive { host.view.isUserInteractionEnabled = isInteractive }
            if host.view.accessibilityElementsHidden != hideA11y { host.view.accessibilityElementsHidden = hideA11y }
        }

        if let index = tabs.firstIndex(of: selection), controller.selectedIndex != index {
            controller.selectedIndex = index
        }
    }

    private func rebuildHosts(on controller: UITabBarController, context: Context) {
        let hosts = tabs.enumerated().map { index, tab in
            let host = UIHostingController(rootView: content(tab))
            host.view.backgroundColor = .clear
            host.tabBarItem = UITabBarItem(title: tab.localizedTitle, image: UIImage(systemName: tab.systemImage), tag: index)
            return host
        }
        context.coordinator.tabs = tabs
        context.coordinator.hosts = hosts
        controller.viewControllers = hosts
    }

    final class Coordinator: NSObject, UITabBarControllerDelegate {
        var tabs: [PanelTab] = []
        var hosts: [UIHostingController<Content>] = []
        var onSelect: ((PanelTab) -> Void)?

        func tabBarController(_ tabBarController: UITabBarController, didSelect viewController: UIViewController) {
            let index = tabBarController.selectedIndex
            if tabs.indices.contains(index) { onSelect?(tabs[index]) }
        }
    }
}
