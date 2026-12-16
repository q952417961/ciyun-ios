import UIKit

final class HistoryViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {

    private let seg = UISegmentedControl(items: ["收藏", "历史"])
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()
    private let hintLabel = UILabel()
    private var items: [JSONObject] = []
    private var segment = 0
    private let refresh = UIRefreshControl()

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "历史"
        view.backgroundColor = Theme.bg
        buildUI()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onAuthExpired),
                                               name: .lpAuthExpired,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onDataChanged),
                                               name: .lpDataChanged,
                                               object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        reload(force: false)
    }

    func apply(boot: Bootstrap) {
        if let fav = boot.fav { AppState.shared.fav = fav }
        if let hist = boot.hist { AppState.shared.history = hist }
        render()
    }

    private func buildUI() {
        seg.selectedSegmentIndex = 0
        seg.addTarget(self, action: #selector(segChanged), for: .valueChanged)
        seg.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(seg)
        NSLayoutConstraint.activate([
            seg.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            seg.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            seg.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 10)
        ])

        hintLabel.font = Theme.font(12)
        hintLabel.textColor = Theme.dim
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hintLabel)
        NSLayoutConstraint.activate([
            hintLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            hintLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            hintLabel.topAnchor.constraint(equalTo: seg.bottomAnchor, constant: 10)
        ])

        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        tableView.backgroundColor = .clear
        tableView.separatorColor = Theme.line
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: hintLabel.bottomAnchor, constant: 8),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        refresh.addTarget(self, action: #selector(forceReload), for: .valueChanged)
        tableView.refreshControl = refresh

        emptyLabel.text = "还没有记录\n先到「解析」页签粘贴一条磁力"
        emptyLabel.font = Theme.font(14)
        emptyLabel.textColor = Theme.dim
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        tableView.backgroundView = emptyLabel
    }

    @objc private func segChanged() {
        segment = seg.selectedSegmentIndex
        render()
        reload(force: false)
    }

    @objc private func onAuthExpired() { render() }
    @objc private func onDataChanged() { render() }

    @objc private func forceReload() { reload(force: true) }

    private func reload(force: Bool) {
        guard Prefs.shared.loggedIn else {
            refresh.endRefreshing()
            items = []
            render()
            return
        }
        let path = segment == 0 ? "/api/v1/user/fav" : "/api/v1/user/history"
        API.shared.get(path) { [weak self] r in
            guard let self = self else { return }
            self.refresh.endRefreshing()
            if lpAuthExpired(r, self) {
                self.items = []
                self.render()
                return
            }
            guard case let .ok(d) = r, let d = d else { return }
            if self.segment == 0 {
                AppState.shared.fav = d
            } else {
                AppState.shared.history = d
            }
            self.render()
            NotificationCenter.default.post(name: .lpDataChanged, object: nil)
        }
    }

    private func render() {
        let source = segment == 0 ? AppState.shared.fav : AppState.shared.history
        items = source?.lp_array("items") ?? []
        let total = source?.lp_int("total", items.count) ?? items.count
        hintLabel.text = Prefs.shared.loggedIn
            ? (items.isEmpty ? "还没有记录" : "共 \(total) 条 · 下拉刷新")
            : "登录后可同步收藏与历史"
        emptyLabel.text = Prefs.shared.loggedIn
            ? (segment == 0 ? "还没有收藏\n在「解析」页点「☆ 收藏」" : "还没有记录\n先到「解析」页粘贴一条磁力")
            : "登录后可同步收藏\n未登录也能直接解析"
        emptyLabel.isHidden = !items.isEmpty
        tableView.reloadData()
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { items.count }

    func tableView(_ tableView: UITableView,
                   cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row", for: indexPath)
        let it = items[indexPath.row]
        let name = it.lp_string("name").isEmpty
            ? (it.lp_string("btih").isEmpty ? "未命名" : it.lp_string("btih"))
            : it.lp_string("name")
        cell.textLabel?.text = name
        cell.textLabel?.font = Theme.font(14)
        cell.textLabel?.numberOfLines = 1
        cell.detailTextLabel?.text = "\(it.lp_string("size_text").isEmpty ? Fmt.size(it.lp_int64("size")) : it.lp_string("size_text")) · \(Fmt.shortDate(it.lp_int64("at")))"
        cell.detailTextLabel?.font = Theme.font(12)
        cell.detailTextLabel?.textColor = Theme.dim
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let it = items[indexPath.row]
        let mag = it.lp_string("magnet").isEmpty ? it.lp_string("btih") : it.lp_string("magnet")
        guard !mag.isEmpty else { return }
        NotificationCenter.default.post(name: .lpOpenMagnet, object: mag)
    }

    func tableView(_ tableView: UITableView,
                   commit editingStyle: UITableViewCell.EditingStyle,
                   forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.row < items.count else { return }
        let it = items[indexPath.row]
        let id = it.lp_int("id")
        guard id > 0 else { UIH.toast("这条记录无法删除"); return }
        let path = segment == 0 ? "/api/v1/user/fav/\(id)" : "/api/v1/user/history/\(id)"
        API.shared.del(path) { [weak self] r in
            guard let self = self else { return }
            if lpAuthExpired(r, self) { return }
            UIH.toast(r.isOK ? "已删除" : "删除失败：\(r.message)")
            if r.isOK { self.reload(force: true) }
        }
    }
}
