import SwiftUI

@main
struct whereCanIGoApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appState = AppState()
    @State private var profileStore = UserProfileStore()
    @State private var friendStore = FriendStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .background(HingeObserver())
                .environment(appState)
                .environment(profileStore)
                .environment(friendStore)
                .task { await appState.bootstrap() }
                .onOpenURL { url in
                    guard url.isFileURL else { return }
                    friendStore.incomingCardURL = url
                }
        }
    }
}
