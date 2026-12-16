import UIKit

final class MainTabBarController: UITabBarController {

    private let boot: Bootstrap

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

        let parse = ParseViewController()
        let history = HistoryViewController()
        let me = MeViewController()

        let nav1 = UINavigationController(rootViewController: parse)
        let nav2 = UINavigationController(rootViewController: history)
        let nav3 = UINavigationController(rootViewController: me)
        nav1.tabBarItem = UITabBarItem(title: "解析", image: UIImage(systemName: "link"), tag: 0)
        nav2.tabBarItem = UITabBarItem(title: "历史", image: UIImage(systemName: "clock.arrow.circlepath"), tag: 1)
        nav3.tabBarItem = UITabBarItem(title: "我的", image: UIImage(systemName: "person.crop.circle"), tag: 2)

        setViewControllers([nav1, nav2, nav3], animated: false)
        selectedIndex = 0

        // 启动页已经把首屏数据拉好了，这里同步落地，首帧就是终态
        parse.apply(boot: boot)
        history.apply(boot: boot)
        me.apply(boot: boot)
    }
}
