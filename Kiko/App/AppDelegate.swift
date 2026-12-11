import UIKit

@main
class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        #if DEBUG
        NSLog("Kiko entry milestone=application_launch uptime=%.3f", ProcessInfo.processInfo.systemUptime)
        #endif
        gNzx13S5p9kTlbN.shared.installationID = { try MW2Hcfz9ku.shared.installationID() }
        gNzx13S5p9kTlbN.shared.start()
        WalletRuntime.start(); PushRuntime.shared.start(); return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) { PushRuntime.shared.receivedToken(deviceToken) }
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) { PushRuntime.shared.registrationFailed() }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}
