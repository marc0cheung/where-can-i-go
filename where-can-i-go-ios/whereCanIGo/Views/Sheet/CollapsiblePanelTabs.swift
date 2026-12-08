import SwiftUI
import UIKit

/// One system tab bar owns selection and its interactive lens at all three heights.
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
        let hosts = tabs.enumerated().map { index, tab in
            let host = UIHostingController(rootView: content(tab))
            host.view.backgroundColor = .clear
            host.tabBarItem = UITabBarItem(title: tab.localizedTitle, image: UIImage(systemName: tab.systemImage), tag: index)
            return host
        }
        context.coordinator.hosts = hosts
        controller.viewControllers = hosts
        return controller
    }

    func updateUIViewController(_ controller: UITabBarController, context: Context) {
        context.coordinator.tabs = tabs
        context.coordinator.onSelect = onSelect
        for (tab, host) in zip(tabs, context.coordinator.hosts) {
            host.rootView = content(tab)
            host.view.alpha = reveal
            host.view.isUserInteractionEnabled = reveal == 1
            host.view.accessibilityElementsHidden = reveal < 1
        }
        if let index = tabs.firstIndex(of: selection), controller.selectedIndex != index {
            controller.selectedIndex = index
        }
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
