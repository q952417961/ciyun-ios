import UIKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let ws = scene as? UIWindowScene else { return }
        let w = UIWindow(windowScene: ws)
        let nav = UINavigationController(rootViewController: SplashViewController())
        nav.isNavigationBarHidden = true
        w.rootViewController = nav
        w.backgroundColor = Theme.bg
        w.makeKeyAndVisible()
        window = w

        if let url = connectionOptions.urlContexts.first?.url {
            SplashViewController.deliverMagnet(url.absoluteString)
        }
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
        if let url = URLContexts.first?.url {
            SplashViewController.deliverMagnet(url.absoluteString)
        }
    }
}
