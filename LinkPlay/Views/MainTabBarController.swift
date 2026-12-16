import UIKit

final class MainTabBarController: UITabBarController {

    private let boot: Bootstrap
    private let parseVC = ParseViewController()
    private let historyVC = HistoryViewController()
    private let meVC = MeViewController()

    init(boot: Bootstrap) {
        self.boot = boot
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.bg
        tabBar.tintColor = Theme.accent
        tabBar.unselectedItemTintColor = Theme.dim
        let appearance = UITabBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = Theme.panel
        tabBar.standardAppearance = appearance
        tabBar.scrollEdgeAppearance = appearance

        let nav1 = LPNavController(rootViewController: parseVC)
        let nav2 = LPNavController(rootViewController: historyVC)
        let nav3 = LPNavController(rootViewController: meVC)
        nav1.tabBarItem = UITabBarItem(title: "解析", image: UIImage(systemName: "link"), tag: 0)
        nav2.tabBarItem = UITabBarItem(title: "历史", image: UIImage(systemName: "clock.arrow.circlepath"), tag: 1)
        nav3.tabBarItem = UITabBarItem(title: "我的", image: UIImage(systemName: "person.crop.circle"), tag: 2)

        setViewControllers([nav1, nav2, nav3], animated: false)
        selectedIndex = 0

        // 强制先构建三个子页面，保证通知观察者就绪、预取数据同步落地（首帧即终态）
        parseVC.loadViewIfNeeded()
        historyVC.loadViewIfNeeded()
        meVC.loadViewIfNeeded()
        parseVC.apply(boot: boot)
        historyVC.apply(boot: boot)
        meVC.apply(boot: boot)
    }
}
