import UIKit

class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var coordinator: AppCoordinator?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        #if DEBUG
        NSLog("Kiko entry milestone=scene_connect uptime=%.3f", ProcessInfo.processInfo.systemUptime)
        #endif
        MediaPreparer.removeAbandonedExports()
        let window = UIWindow(windowScene: scene)
        self.window = window
        do {
            let configuration = try AppConfiguration.load()
            let store = AccountStore(api: AccountAPI(configuration: configuration), storage: KeychainCredentialStore(), usesLocalEntry: UnmMmVVGL1jI.uL8JwLcrsSfbx0sxEt(Bundle.main.bundleIdentifier))
            let coordinator = AppCoordinator(window: window, store: store, configuration: configuration)
            self.coordinator = coordinator
            coordinator.start(initialURL: connectionOptions.urlContexts.first?.url)
            if let response = connectionOptions.notificationResponse { PushRuntime.shared.consume(response) }
        } catch {
            window.rootViewController = AccountStatusViewController(message: "Kiko couldn't start. Please try again later.")
            window.makeKeyAndVisible()
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        if let url = URLContexts.first?.url { coordinator?.open(url: url) }
    }

    func sceneWillResignActive(_ scene: UIScene) { coordinator?.becameInactive() }

    func sceneDidBecomeActive(_ scene: UIScene) { coordinator?.becameActive() }
}
