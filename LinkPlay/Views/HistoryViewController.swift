import UIKit

private final class LongPressClosure: NSObject {
    private let handler: () -> Void
    init(_ handler: @escaping () -> Void) { self.handler = handler }
    @objc func fired(_ g: UILongPressGestureRecognizer) {
        if g.state == .began { handler() }
    }
}

/// 历史页：第一段「收藏」（带文件夹筛选/管理），第二段「历史」（可清空）。
/// 交互对齐安卓端 MainActivity 的 switchSeg / loadFav / loadHistory / confirmClearHistory。
final class HistoryViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {

    private let seg = UISegmentedControl(items: ["收藏", "历史"])
    private let chipsWrap = UIView()
    private let chipsScroll = UIScrollView()
    private let chipsStack = UIStackView()
    private var chipsHeight: NSLayoutConstraint!
    private let hintLabel = UILabel()
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()
    private let refresh = UIRefreshControl()

    private var segment = 0
    private var favSel = -1          // -1 全部 / 0 未分类 / >0 文件夹 id
    private var items: [JSONObject] = []
    private var lastFavAt = Date.distantPast
    private var lastHistAt = Date.distantPast
    private var chipTargets: [LongPressClosure] = []

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "历史"
        view.backgroundColor = Theme.bg
        buildUI()

        NotificationCenter.default.addObserver(self, selector: #selector(onAuthExpired), name: .lpAuthExpired, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onDataChanged), name: .lpDataChanged, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onLoggedIn), name: .lpLoggedIn, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        render()
        reload(force: false)
    }

    func apply(boot: Bootstrap) {
        if let fav = boot.fav { AppState.shared.fav = fav }
        if let hist = boot.hist { AppState.shared.history = hist }
        if isViewLoaded { render() }
    }

    // MARK: UI

    private func buildUI() {
        seg.selectedSegmentIndex = 0
        seg.addTarget(self, action: #selector(segChanged), for: .valueChanged)
        seg.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(seg)

        chipsWrap.clipsToBounds = true
        chipsWrap.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chipsWrap)
        chipsHeight = chipsWrap.heightAnchor.constraint(equalToConstant: 34)

        chipsScroll.showsHorizontalScrollIndicator = false
        chipsScroll.translatesAutoresizingMaskIntoConstraints = false
        chipsWrap.addSubview(chipsScroll)

        chipsStack.axis = .horizontal
        chipsStack.spacing = 6
        chipsStack.alignment = .center
        chipsStack.translatesAutoresizingMaskIntoConstraints = false
        chipsScroll.addSubview(chipsStack)

        hintLabel.font = Theme.font(12)
        hintLabel.textColor = Theme.dim
        hintLabel.numberOfLines = 0
        hintLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(hintLabel)

        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "row")
        tableView.backgroundColor = .clear
        tableView.separatorColor = Theme.line
        tableView.rowHeight = 62
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)

        NSLayoutConstraint.activate([
            seg.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            seg.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            seg.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),

            chipsWrap.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            chipsWrap.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -16),
            chipsWrap.topAnchor.constraint(equalTo: seg.bottomAnchor, constant: 8),
            chipsHeight,

            chipsScroll.leadingAnchor.constraint(equalTo: chipsWrap.leadingAnchor),
            chipsScroll.trailingAnchor.constraint(equalTo: chipsWrap.trailingAnchor),
            chipsScroll.topAnchor.constraint(equalTo: chipsWrap.topAnchor),
            chipsScroll.bottomAnchor.constraint(equalTo: chipsWrap.bottomAnchor),

            chipsStack.leadingAnchor.constraint(equalTo: chipsScroll.contentLayoutGuide.leadingAnchor),
            chipsStack.trailingAnchor.constraint(equalTo: chipsScroll.contentLayoutGuide.trailingAnchor),
            chipsStack.topAnchor.constraint(equalTo: chipsScroll.contentLayoutGuide.topAnchor),
            chipsStack.bottomAnchor.constraint(equalTo: chipsScroll.contentLayoutGuide.bottomAnchor),
            chipsStack.heightAnchor.constraint(equalTo: chipsScroll.frameLayoutGuide.heightAnchor),

            hintLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            hintLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -18),
            hintLabel.topAnchor.constraint(equalTo: chipsWrap.bottomAnchor, constant: 8),

            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: hintLabel.bottomAnchor, constant: 6),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        refresh.addTarget(self, action: #selector(forceReload), for: .valueChanged)
        tableView.refreshControl = refresh

        emptyLabel.text = "还没有记录"
        emptyLabel.font = Theme.font(14)
        emptyLabel.textColor = Theme.dim
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        emptyLabel.isHidden = true
        view.addSubview(emptyLabel)
        emptyLabel.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            emptyLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            emptyLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            emptyLabel.centerYAnchor.constraint(equalTo: tableView.centerYAnchor)
        ])
        chipsHeight.constant = 0
        chipsWrap.isHidden = true
    }

    // MARK: 数据加载

    @objc private func segChanged() {
        segment = seg.selectedSegmentIndex
        render()
        reload(force: true)
    }

    @objc private func forceReload() { reload(force: true) }

    @objc private func onAuthExpired() {
        lastFavAt = .distantPast
        lastHistAt = .distantPast
        render()
    }

    @objc private func onDataChanged() { render() }

    @objc private func onLoggedIn() {
        lastFavAt = .distantPast
        lastHistAt = .distantPast
        reload(force: true)
    }

    private func reload(force: Bool) {
        if !Prefs.shared.loggedIn {
            refresh.endRefreshing()
            items = []
            render()
            return
        }
        let now = Date()
        if segment == 0 {
            if !force && now.timeIntervalSince(lastFavAt) < 4 {
                refresh.endRefreshing()
                render()
                return
            }
            lastFavAt = now
            let path = favSel >= 0 ? "/api/v1/user/fav?folder=\(favSel)" : "/api/v1/user/fav"
            API.shared.get(path) { [weak self] r in
                guard let self = self else { return }
                self.refresh.endRefreshing()
                if lpAuthExpired(r, self) {
                    self.lastFavAt = .distantPast
                    self.render()
                    return
                }
                if case let .ok(d) = r {
                    AppState.shared.fav = d
                    self.render()
                } else {
                    self.lastFavAt = .distantPast
                    UIH.toast("收藏加载失败：\(r.message)")
                    self.render()
                }
            }
        } else {
            if !force && now.timeIntervalSince(lastHistAt) < 4 {
                refresh.endRefreshing()
                render()
                return
            }
            lastHistAt = now
            API.shared.get("/api/v1/user/history") { [weak self] r in
                guard let self = self else { return }
                self.refresh.endRefreshing()
                if lpAuthExpired(r, self) {
                    self.lastHistAt = .distantPast
                    self.render()
                    return
                }
                if case let .ok(d) = r {
                    AppState.shared.history = d
                    self.render()
                } else {
                    self.lastHistAt = .distantPast
                    UIH.toast("历史加载失败：\(r.message)")
                    self.render()
                }
            }
        }
    }

    // MARK: 渲染

    private func render() {
        let logged = Prefs.shared.loggedIn
        if segment == 0 {
            let src = AppState.shared.fav
            items = src?.lp_array("items") ?? []
            let total = src?.lp_int("total", items.count) ?? items.count
            let maxN = src?.lp_int("max", 0) ?? 0
            if !logged {
                hintLabel.text = "登录后收藏会存到服务端，换设备也在"
                emptyLabel.text = "登录后可同步收藏\n未登录也能直接解析，但收藏只存在本地临时状态"
            } else if items.isEmpty {
                hintLabel.text = "收藏的磁力换设备登录也还在"
                if favSel == -1 {
                    emptyLabel.text = "还没有收藏\n在「解析」页填好磁力后点「☆ 收藏」"
                } else {
                    let f = AppState.shared.favFolders.first { $0.lp_int("id") == favSel }
                    emptyLabel.text = "「\(f?.lp_string("name") ?? "这个文件夹")」里还没有收藏\n收藏或长按条目可以移动文件夹"
                }
            } else {
                hintLabel.text = maxN > 0 ? "共 \(total) 条 · 上限 \(maxN) · 下拉刷新" : "共 \(total) 条 · 下拉刷新"
                emptyLabel.text = ""
            }
        } else {
            let src = AppState.shared.history
            items = src?.lp_array("items") ?? []
            let total = src?.lp_int("total", items.count) ?? items.count
            if !logged {
                hintLabel.text = "登录后自动同步解析历史"
                emptyLabel.text = "暂无记录\n登录后可同步历史，未登录也能直接解析"
            } else if items.isEmpty {
                hintLabel.text = "还没有解析历史"
                emptyLabel.text = "暂无记录\n在「解析」页粘贴磁力签发后会记入这里"
            } else {
                hintLabel.text = "共 \(total) 条 · 下拉刷新"
                emptyLabel.text = ""
            }
        }
        emptyLabel.isHidden = !items.isEmpty
        tableView.isHidden = items.isEmpty
        tableView.reloadData()
        renderChips()
        if segment == 1 && logged {
            navigationItem.rightBarButtonItem = UIBarButtonItem(title: "清空",
                                                                style: .plain,
                                                                target: self,
                                                                action: #selector(clearHistoryTapped))
        } else {
            navigationItem.rightBarButtonItem = nil
        }
    }

    private func makeChip(title: String, selected: Bool) -> UIButton {
        let b = UIButton(type: .system)
        b.setTitle(title, for: .normal)
        b.titleLabel?.font = Theme.font(12.5, bold: selected)
        b.setTitleColor(selected ? .white : Theme.dim, for: .normal)
        b.backgroundColor = selected ? Theme.accent : Theme.panel2
        b.layer.cornerRadius = 15
        b.contentEdgeInsets = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
        b.heightAnchor.constraint(equalToConstant: 30).isActive = true
        return b
    }

    private func renderChips() {
        chipTargets.removeAll()
        chipsStack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        let show = Prefs.shared.loggedIn && segment == 0 && AppState.shared.favFolderApi
        chipsWrap.isHidden = !show
        chipsHeight.constant = show ? 34 : 0
        guard show else { return }

        let fav = AppState.shared.fav
        let total = fav?.lp_int("total", items.count) ?? items.count
        let none = fav?.lp_int("folder_none", 0) ?? 0
        let folders = AppState.shared.favFolders
        let folderMax = AppState.shared.favFolderMax

        let allChip = makeChip(title: "全部 \(total)", selected: favSel == -1)
        allChip.addAction(UIAction { [weak self] _ in self?.selectFolder(-1) }, for: .touchUpInside)
        chipsStack.addArrangedSubview(allChip)

        let noneChip = makeChip(title: "未分类 \(none)", selected: favSel == 0)
        noneChip.addAction(UIAction { [weak self] _ in self?.selectFolder(0) }, for: .touchUpInside)
        chipsStack.addArrangedSubview(noneChip)

        for f in folders {
            let id = f.lp_int("id")
            let nm = f.lp_string("name")
            let cnt = f.lp_int("count")
            let chip = makeChip(title: "\(nm) \(cnt)", selected: favSel == id)
            chip.addAction(UIAction { [weak self] _ in self?.selectFolder(id) }, for: .touchUpInside)
            let target = LongPressClosure { [weak self] in self?.showFolderActions(f) }
            chipTargets.append(target)
            let lp = UILongPressGestureRecognizer(target: target, action: #selector(LongPressClosure.fired(_:)))
            chip.addGestureRecognizer(lp)
            chipsStack.addArrangedSubview(chip)
        }

        if folders.count < folderMax {
            let add = makeChip(title: "＋ 新建", selected: false)
            add.addAction(UIAction { [weak self] _ in self?.newFolderDialog(selectAfter: true) }, for: .touchUpInside)
            chipsStack.addArrangedSubview(add)
        }
    }

    private func selectFolder(_ id: Int) {
        if favSel == id { return }
        favSel = id
        lastFavAt = .distantPast
        render()
        reload(force: true)
    }

    // MARK: 表格

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        items.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "row")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "row")
        let it = items[indexPath.row]
        let name = it.lp_string("name")
        let btih = it.lp_string("btih")
        let title = name.isEmpty ? (btih.isEmpty ? "未命名" : btih) : name
        cell.textLabel?.text = title
        cell.textLabel?.font = Theme.font(14, bold: true)
        cell.textLabel?.textColor = Theme.txt
        cell.textLabel?.numberOfLines = 1

        let sizeText = it.lp_string("size_text").isEmpty ? Fmt.size(it.lp_int64("size")) : it.lp_string("size_text")
        var sub = "\(sizeText) · \(Fmt.shortDate(it.lp_int64("at")))"
        if segment == 0 {
            let fid = it.lp_int("folder", 0)
            if fid > 0, let f = AppState.shared.favFolders.first(where: { $0.lp_int("id") == fid }) {
                sub += " · \(f.lp_string("name"))"
            }
        }
        cell.detailTextLabel?.text = sub
        cell.detailTextLabel?.font = Theme.font(12)
        cell.detailTextLabel?.textColor = Theme.dim
        cell.backgroundColor = Theme.panel
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let it = items[indexPath.row]
        openMagnet(it)
    }

    @available(iOS 13.0, *)
    func tableView(_ tableView: UITableView,
                   contextMenuConfigurationForRowAt indexPath: IndexPath,
                   point: CGPoint) -> UIContextMenuConfiguration? {
        guard segment == 0, Prefs.shared.loggedIn, indexPath.row < items.count else { return nil }
        let it = items[indexPath.row]
        return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
            guard let self = self else { return nil }
            let move = UIAction(title: "移动到文件夹…", image: UIImage(systemName: "folder")) { _ in
                self.pickFolder(title: "移动到文件夹", current: it.lp_int("folder", 0)) { id in
                    self.moveFav(item: it, folder: id)
                }
            }
            let del = UIAction(title: "取消收藏", image: UIImage(systemName: "trash"), attributes: .destructive) { _ in
                self.deleteRow(it, isFav: true, index: indexPath)
            }
            return UIMenu(title: it.lp_string("name"), children: [move, del])
        }
    }

    func tableView(_ tableView: UITableView,
                   commit editingStyle: UITableViewCell.EditingStyle,
                   forRowAt indexPath: IndexPath) {
        guard editingStyle == .delete, indexPath.row < items.count else { return }
        let it = items[indexPath.row]
        deleteRow(it, isFav: segment == 0, index: indexPath)
    }

    private func openMagnet(_ it: JSONObject) {
        let mag = it.lp_string("magnet").isEmpty ? it.lp_string("btih") : it.lp_string("magnet")
        guard !mag.isEmpty else { return }
        NotificationCenter.default.post(name: .lpOpenMagnet, object: mag)
    }

    private func deleteRow(_ it: JSONObject, isFav: Bool, index: IndexPath) {
        let id = it.lp_int64("id")
        guard id > 0 else {
            UIH.toast("这条记录无法删除")
            return
        }
        let path = isFav ? "/api/v1/user/fav/\(id)" : "/api/v1/user/history/\(id)"
        API.shared.del(path) { [weak self] r in
            guard let self = self else { return }
            if lpAuthExpired(r, self) { return }
            if r.isOK {
                UIH.toast(isFav ? "已移除" : "已删除")
                if isFav {
                    self.lastFavAt = .distantPast
                } else {
                    self.lastHistAt = .distantPast
                }
                self.reload(force: true)
            } else {
                UIH.toast((isFav ? "移除失败：" : "删除失败：") + r.message)
            }
        }
    }

    // MARK: 历史清空

    @objc private func clearHistoryTapped() {
        guard Prefs.shared.loggedIn else {
            UIH.toast("登录后才能管理历史")
            return
        }
        UIH.confirm(self, title: "清空全部历史？", msg: "只删记录，不影响已签发的直链和额度。", okTitle: "清空") { [weak self] in
            API.shared.del("/api/v1/user/history") { [weak self] r in
                guard let self = self else { return }
                if lpAuthExpired(r, self) { return }
                if r.isOK {
                    UIH.toast("已清空")
                    self.lastHistAt = .distantPast
                    self.reload(force: true)
                } else {
                    UIH.toast("清空失败：\(r.message)")
                }
            }
        }
    }

    // MARK: 文件夹与收藏操作

    private func pickFolder(title: String, current: Int, onPick: @escaping (Int) -> Void) {
        let a = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        let folders = AppState.shared.favFolders
        let folderMax = AppState.shared.favFolderMax
        a.addAction(UIAlertAction(title: current == 0 ? "未分类  ✓" : "未分类", style: .default) { _ in onPick(0) })
        for f in folders {
            let id = f.lp_int("id")
            let nm = f.lp_string("name")
            a.addAction(UIAlertAction(title: id == current ? "\(nm)  ✓" : nm, style: .default) { _ in onPick(id) })
        }
        if folders.count < folderMax {
            a.addAction(UIAlertAction(title: "＋ 新建文件夹…", style: .default) { [weak self] _ in
                self?.newFolderDialog(selectAfter: false, onCreated: { id in if id > 0 { onPick(id) } })
            })
        }
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        a.popoverPresentationController?.sourceView = view
        a.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(a, animated: true)
    }

    private func newFolderDialog(selectAfter: Bool, onCreated: ((Int) -> Void)? = nil) {
        let folders = AppState.shared.favFolders
        let folderMax = AppState.shared.favFolderMax
        if folders.count >= folderMax {
            UIH.toast("文件夹最多 \(folderMax) 个")
            onCreated?(-1)
            return
        }
        UIH.input(self, title: "新建文件夹", hint: "给文件夹起个名字（最多 20 字）", maxLength: 20) { [weak self] name in
            guard let self = self else { return }
            API.shared.post("/api/v1/user/fav/folders", body: ["name": name]) { [weak self] r in
                guard let self = self else { return }
                if lpAuthExpired(r, self) { onCreated?(-1); return }
                guard case let .ok(d) = r, let d = d else {
                    UIH.toast(r.message.isEmpty ? "新建失败" : r.message)
                    onCreated?(-1)
                    return
                }
                let id = d.lp_int("id", 0)
                let created = d.lp_bool("created", true)
                UIH.toast(created ? "已创建「\(name)」" : "已有同名文件夹")
                if selectAfter {
                    self.favSel = id
                }
                self.lastFavAt = .distantPast
                self.reload(force: true)
                onCreated?(id)
            }
        }
    }

    private func showFolderActions(_ f: JSONObject) {
        let nm = f.lp_string("name")
        let a = UIAlertController(title: nm, message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: "重命名", style: .default) { [weak self] _ in self?.renameFolder(f) })
        a.addAction(UIAlertAction(title: "删除文件夹", style: .destructive) { [weak self] _ in self?.confirmDelFolder(f) })
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        a.popoverPresentationController?.sourceView = view
        a.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
        present(a, animated: true)
    }

    private func renameFolder(_ f: JSONObject) {
        let id = f.lp_int("id")
        let old = f.lp_string("name")
        UIH.input(self, title: "重命名文件夹", hint: "新名字（最多 20 字）", initial: old, maxLength: 20) { [weak self] name in
            guard let self = self, name != old else { return }
            API.shared.post("/api/v1/user/fav/folders/\(id)", body: ["name": name]) { [weak self] r in
                guard let self = self else { return }
                if lpAuthExpired(r, self) { return }
                if r.isOK {
                    UIH.toast("已重命名")
                    self.lastFavAt = .distantPast
                    self.reload(force: true)
                } else {
                    UIH.toast(r.message.isEmpty ? "重命名失败" : r.message)
                }
            }
        }
    }

    private func confirmDelFolder(_ f: JSONObject) {
        let id = f.lp_int("id")
        let nm = f.lp_string("name")
        let cnt = f.lp_int("count")
        let msg = cnt > 0 ? "里面的 \(cnt) 条收藏会回到「未分类」，不会被删除。" : "文件夹是空的，直接删掉。"
        UIH.confirm(self, title: "删除「\(nm)」？", msg: msg, okTitle: "删除") { [weak self] in
            API.shared.del("/api/v1/user/fav/folders/\(id)") { [weak self] r in
                guard let self = self else { return }
                if lpAuthExpired(r, self) { return }
                if r.isOK {
                    UIH.toast("已删除文件夹")
                    if self.favSel == id { self.favSel = -1 }
                    self.lastFavAt = .distantPast
                    self.reload(force: true)
                } else {
                    UIH.toast(r.message.isEmpty ? "删除失败" : r.message)
                }
            }
        }
    }

    private func moveFav(item: JSONObject, folder: Int) {
        let btih = item.lp_string("btih")
        var body: JSONObject = ["folder": folder]
        if !btih.isEmpty {
            body["btih"] = btih
        } else {
            body["magnet"] = item.lp_string("magnet")
        }
        API.shared.post("/api/v1/user/fav", body: body) { [weak self] r in
            guard let self = self else { return }
            if lpAuthExpired(r, self) { return }
            if r.isOK {
                let fname = AppState.shared.favFolders.first { $0.lp_int("id") == folder }?.lp_string("name")
                UIH.toast(fname != nil ? "已移到「\(fname!)」" : "已移到未分类")
                self.lastFavAt = .distantPast
                self.reload(force: true)
            } else {
                UIH.toast("移动失败：\(r.message)")
            }
        }
    }
}
