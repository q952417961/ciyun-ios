import UIKit

private struct FileItem {
    let index: Int
    let name: String
    let sizeText: String
    let video: Bool
    let bad: Bool
}

final class ParseViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {

    private let tableView = UITableView(frame: .zero, style: .plain)
    private let header = UIView()
    private let noticeLabel = UILabel()
    private let magnetField = UITextField()
    private let pasteButton = UIButton(type: .system)
    private let readButton = UIButton(type: .system)
    private let favButton = UIButton(type: .system)
    private let onlyVideoSwitch = UISwitch()
    private let onlyVideoLabel = UILabel()
    private let tipLabel = UILabel()
    private let filesHintLabel = UILabel()

    private var files: [FileItem] = []
    private var shownFiles: [FileItem] = []
    private var filesData: JSONObject?
    private var onlyVideo = true
    private var busyFiles = false
    private var busyParse = false
    private var parseToken = 0
    private var favBusy = false
    private var pendingMagnet: String?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "解析"
        view.backgroundColor = Theme.bg
        buildUI()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onOpenMagnet(_:)),
                                               name: .lpOpenMagnet,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onAuthExpired),
                                               name: .lpAuthExpired,
                                               object: nil)
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(onDataChanged),
                                               name: .lpDataChanged,
                                               object: nil)
    }

    func apply(boot: Bootstrap) {
        renderNotice()
        apply(plans: boot.plans)
        syncFavButton()
        if let m = SplashViewController.pendingMagnet {
            SplashViewController.pendingMagnet = nil
            pendingMagnet = m
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self = self, let m = self.pendingMagnet else { return }
                self.pendingMagnet = nil
                self.magnetField.text = m
                self.loadFiles()
            }
        }
    }

    private func apply(plans: JSONObject?) {
        if let plans = plans { AppState.shared.apply(plans: plans) }
    }

    // MARK: - UI

    private func buildUI() {
        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "file")
        tableView.backgroundColor = .clear
        tableView.separatorColor = Theme.line
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        noticeLabel.font = Theme.font(13)
        noticeLabel.textColor = Theme.dim
        noticeLabel.numberOfLines = 0
        noticeLabel.isHidden = true

        magnetField.placeholder = "粘贴 magnet 链接或 40 位 infohash"
        magnetField.borderStyle = .roundedRect
        magnetField.font = Theme.font(14)
        magnetField.returnKeyType = .done
        magnetField.delegate = self
        magnetField.addTarget(self, action: #selector(textChanged), for: .editingChanged)

        pasteButton.setTitle("粘贴", for: .normal)
        pasteButton.titleLabel?.font = Theme.font(14, bold: true)
        pasteButton.addTarget(self, action: #selector(pasteFromClipboard), for: .touchUpInside)

        readButton.setTitle("读取文件", for: .normal)
        readButton.titleLabel?.font = Theme.font(15, bold: true)
        readButton.backgroundColor = Theme.accent
        readButton.setTitleColor(.white, for: .normal)
        readButton.layer.cornerRadius = 10
        readButton.heightAnchor.constraint(equalToConstant: 42).isActive = true
        readButton.addTarget(self, action: #selector(loadFiles), for: .touchUpInside)

        favButton.setTitle("☆ 收藏", for: .normal)
        favButton.titleLabel?.font = Theme.font(14, bold: true)
        favButton.addTarget(self, action: #selector(toggleFav), for: .touchUpInside)

        onlyVideoLabel.text = "只看视频"
        onlyVideoLabel.font = Theme.font(13)
        onlyVideoSwitch.isOn = true
        onlyVideoSwitch.addTarget(self, action: #selector(onlyVideoChanged), for: .valueChanged)

        tipLabel.font = Theme.font(13)
        tipLabel.textColor = Theme.dim
        tipLabel.numberOfLines = 0

        filesHintLabel.font = Theme.font(12)
        filesHintLabel.textColor = Theme.dim
        filesHintLabel.numberOfLines = 0

        let row1 = UIStackView(arrangedSubviews: [magnetField, pasteButton])
        row1.axis = .horizontal
        row1.spacing = 8

        let row2 = UIStackView(arrangedSubviews: [readButton, favButton])
        row2.axis = .horizontal
        row2.spacing = 10
        row2.distribution = .fillEqually

        let row3 = UIStackView(arrangedSubviews: [onlyVideoLabel, onlyVideoSwitch, UIView()])
        row3.axis = .horizontal
        row3.spacing = 8

        let stack = UIStackView(arrangedSubviews: [
            noticeLabel, row1, row2, row3, tipLabel, filesHintLabel
        ])
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        header.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: header.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: header.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: header.topAnchor, constant: 12),
            stack.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -12)
        ])
        layoutHeader()
        tableView.tableHeaderView = header
    }

    private func layoutHeader() {
        header.setNeedsLayout()
        header.layoutIfNeeded()
        let h = header.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
        var f = header.frame
        f.size.height = h
        f.size.width = tableView.bounds.width
        header.frame = f
        tableView.tableHeaderView = header
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutHeader()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        return true
    }

    @objc private func textChanged() { syncFavButton() }

    @objc private func pasteFromClipboard() {
        guard let s = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else {
            UIH.toast("剪贴板是空的")
            return
        }
        magnetField.text = s
        UIH.toast("已粘贴")
        syncFavButton()
    }

    @objc private func onlyVideoChanged() {
        onlyVideo = onlyVideoSwitch.isOn
        renderFiles()
    }

    @objc private func onAuthExpired() { syncFavButton() }
    @objc private func onDataChanged() {
        renderNotice()
        syncFavButton()
    }

    @objc private func onOpenMagnet(_ n: Notification) {
        guard let m = n.object as? String else { return }
        tabBarController?.selectedIndex = 0
        magnetField.text = m
        syncFavButton()
        loadFiles()
    }

    private func renderNotice() {
        var parts: [String] = []
        if Prefs.shared.noticeOn && !Prefs.shared.noticeText.isEmpty {
            parts.append(Prefs.shared.noticeTitle.isEmpty
                ? "📢 \(Prefs.shared.noticeText)"
                : "📢 \(Prefs.shared.noticeTitle)\n\(Prefs.shared.noticeText)")
        }
        if Prefs.shared.maintOn {
            parts.append("🛠 \(Prefs.shared.maintText.isEmpty ? "系统维护中，请稍后再试" : Prefs.shared.maintText)")
        }
        if !Prefs.shared.parseEnabled {
            parts.append("⚠️ 解析通道已暂时关闭，请稍后再试")
        }
        noticeLabel.text = parts.joined(separator: "\n\n")
        noticeLabel.isHidden = parts.isEmpty
    }

    private func tip(_ text: String) {
        tipLabel.text = text
    }

    // MARK: - 文件列表

    private func parseGate() -> Bool {
        if Prefs.shared.maintOn {
            UIH.toast(Prefs.shared.maintText.isEmpty ? "系统维护中，请稍后再试" : Prefs.shared.maintText)
            return false
        }
        if !Prefs.shared.parseEnabled {
            UIH.toast("解析通道已暂时关闭，请稍后再试")
            return false
        }
        return true
    }

    @objc private func loadFiles() {
        guard !busyFiles else { return }
        guard parseGate() else { return }
        let m = magnetField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if m.isEmpty {
            UIH.toast("先粘贴磁力链接或 infohash")
            magnetField.becomeFirstResponder()
            return
        }
        magnetField.resignFirstResponder()
        AppState.shared.lastMagnet = m
        busyFiles = true
        readButton.isEnabled = false
        readButton.setTitle("读取中…", for: .normal)
        tip("正在读取文件表…")

        let body: JSONObject = ["magnet": m]
        API.shared.post("/api/v1/files", body: body, timeout: 70) { [weak self] r in
            guard let self = self else { return }
            self.busyFiles = false
            self.readButton.isEnabled = true
            self.readButton.setTitle("读取文件", for: .normal)
            guard case let .ok(d) = r else {
                self.tip("读取失败：\(r.message)")
                UIH.toast("读取失败：\(r.message)")
                return
            }
            guard let d = d else { return }
            if lpAuthExpired(r, self) { return }
            self.filesData = d
            AppState.shared.files = d
            if d.lp_bool("fallback") {
                self.tip(d.lp_string("reason").isEmpty ? "暂时拿不到文件表，可试试直接签发" : d.lp_string("reason"))
                self.files = []
                self.shownFiles = []
                self.tableView.reloadData()
                return
            }
            self.files = Self.parseFiles(d)
            self.onlyVideo = self.files.contains { $0.video }
            self.onlyVideoSwitch.isOn = self.onlyVideo
            self.onlyVideoSwitch.isEnabled = self.onlyVideo
            self.renderFiles()
        }
    }

    fileprivate static func parseFiles(_ d: JSONObject) -> [FileItem] {
        d.lp_array("files").map { o in
            let size = o.lp_int64("size")
            let rawName = o.lp_string("name")
            let name = rawName.isEmpty
                ? "文件 \(o.lp_int("index"))"
                : (o.lp_string("path").isEmpty ? rawName : (o.lp_string("path") as NSString).lastPathComponent)
            return FileItem(index: o.lp_int("index"),
                            name: name,
                            sizeText: o.lp_string("size_text").isEmpty ? Fmt.size(size) : o.lp_string("size_text"),
                            video: o.lp_bool("video"),
                            bad: o.lp_bool("bad"))
        }
    }

    private func renderFiles() {
        let hasVid = files.contains { $0.video }
        shownFiles = (onlyVideo && hasVid) ? files.filter { $0.video } : files
        tableView.reloadData()

        guard let d = filesData else {
            filesHintLabel.text = files.isEmpty ? "还没有文件\n粘贴磁力链接后读取列表" : ""
            return
        }
        var sb = "共 \(d.lp_int("count", files.count)) 个文件"
        if !d.lp_bool("partial") { sb += " · \(d.lp_int("video_count")) 个视频" }
        let total = d.lp_string("total_text").isEmpty ? Fmt.size(d.lp_int64("total")) : d.lp_string("total_text")
        sb += " · 合计 \(total)"
        if d.lp_bool("partial") { sb += "（未取到文件名 · 按序号）" }
        if d.lp_int("bad_count") > 0 { sb += " · \(d.lp_int("bad_count")) 个暂无缓存" }
        if !d.lp_string("source").isEmpty { sb += " · 来源：\(d.lp_string("source"))" }
        filesHintLabel.text = sb
    }

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { shownFiles.count }

    func tableView(_ tableView: UITableView,
                   cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "file", for: indexPath)
        let f = shownFiles[indexPath.row]
        cell.textLabel?.text = "\(f.bad ? "⚠️ " : "")\(f.name)"
        cell.textLabel?.font = Theme.font(14)
        cell.textLabel?.textColor = f.bad ? Theme.dim : Theme.txt
        cell.detailTextLabel?.text = "\(f.sizeText) · #\(f.index)"
        cell.detailTextLabel?.font = Theme.font(12)
        cell.detailTextLabel?.textColor = Theme.dim
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let f = shownFiles[indexPath.row]
        doParse(index: f.index)
    }

    // MARK: - 签发

    private func doParse(index: Int) {
        guard !busyParse else {
            UIH.toast("上一个还在签发中，稍等")
            return
        }
        guard parseGate() else { return }
        let m = magnetField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if m.isEmpty { UIH.toast("先粘贴磁力链接"); return }
        busyParse = true
        parseToken += 1
        let myToken = parseToken
        readButton.isEnabled = false
        tip("正在签发…（冷签约 2–5 秒）")

        let body: JSONObject = ["magnet": m, "file_index": index]
        API.shared.post("/api/v1/parse", body: body, timeout: 70) { [weak self] r in
            guard let self = self else { return }
            guard self.parseToken == myToken else { return }
            self.busyParse = false
            self.readButton.isEnabled = true
            switch r {
            case let .ok(d):
                guard let d = d else { UIH.toast("签发结果为空"); return }
                if d.lp_bool("need_pick") {
                    self.filesData = d
                    self.files = Self.parseFiles(d)
                    self.renderFiles()
                    return
                }
                let url = d.lp_string("direct")
                if url.isEmpty { UIH.toast("服务端没有返回播放地址"); return }
                if let q = d.lp_dict("quota"), let u = AppState.shared.user {
                    var copy = u
                    copy["quota"] = q
                    AppState.shared.user = copy
                    NotificationCenter.default.post(name: .lpDataChanged, object: nil)
                }
                let vc = PlayerViewController()
                vc.configure(url: url,
                              name: d.lp_string("name"),
                              size: d.lp_int64("size"),
                              ttl: d.lp_int("ttl"),
                              magnet: m,
                              index: d.lp_int("file_index", index),
                              files: self.shownFiles.map {
                                  ["i": $0.index, "n": $0.name, "b": $0.bad] as JSONObject
                              })
                self.navigationController?.pushViewController(vc, animated: true)
            case let .err(_, _, _, data):
                if lpAuthExpired(r, self) {
                    self.showLogin()
                    return
                }
                if let data = data, let q = data.lp_dict("quota"), let u = AppState.shared.user {
                    var copy = u
                    copy["quota"] = q
                    AppState.shared.user = copy
                }
                if r.code == API.CODE_NO_CACHE {
                    self.markBad(index: index)
                    self.tip("这一集云端暂无缓存，换一集即可（本次未扣次数）")
                } else if r.code == API.CODE_MAINTENANCE {
                    self.tip(r.message)
                    UIH.toast(r.message)
                } else {
                    self.tip("签发失败：\(r.message)")
                    UIH.toast("签发失败：\(r.message)")
                }
                if data?.lp_bool("refunded") == true { UIH.toast("已自动退还 1 次额度") }
            }
        }
    }

    private func markBad(index: Int) {
        guard let i = files.firstIndex(where: { $0.index == index && !$0.bad }) else { return }
        let f = files[i]
        files[i] = FileItem(index: f.index, name: f.name, sizeText: f.sizeText,
                            video: f.video, bad: true)
        renderFiles()
    }

    // MARK: - 收藏

    private func currentFav() -> JSONObject? {
        let raw = magnetField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !raw.isEmpty else { return nil }
        let bh = lpBtihOf(raw).lowercased()
        let items = AppState.shared.fav?.lp_array("items") ?? []
        return items.first { item in
            let a = item.lp_string("btih").lowercased()
            if !a.isEmpty, !bh.isEmpty { return a == bh }
            return item.lp_string("magnet") == raw
        }
    }

    private func syncFavButton() {
        let on = Prefs.shared.loggedIn && currentFav() != nil
        favButton.setTitle(on ? "★ 已收藏" : "☆ 收藏", for: .normal)
        favButton.setTitleColor(on ? Theme.vip : Theme.dim, for: .normal)
    }

    @objc private func toggleFav() {
        guard Prefs.shared.loggedIn else {
            UIH.toast("请先登录，收藏会存到服务端")
            showLogin()
            return
        }
        let raw = magnetField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !raw.isEmpty else { UIH.toast("先粘贴磁力链接或 infohash"); return }
        guard !favBusy else { return }
        if let fav = currentFav() {
            let a = UIAlertController(title: "已收藏", message: nil, preferredStyle: .actionSheet)
            a.addAction(UIAlertAction(title: "移动到文件夹…", style: .default) { [weak self] _ in
                self?.pickFolder { folder in self?.moveFav(fav: fav, folder: folder) }
            })
            a.addAction(UIAlertAction(title: "取消收藏", style: .destructive) { [weak self] _ in
                self?.removeFav(id: fav.lp_int64("id"))
            })
            a.addAction(UIAlertAction(title: "取消", style: .cancel))
            a.popoverPresentationController?.sourceView = favButton
            present(a, animated: true)
        } else {
            pickFolder { [weak self] folder in self?.addFav(raw: raw, folder: folder) }
        }
    }

    private func pickFolder(_ cb: @escaping (Int) -> Void) {
        let a = UIAlertController(title: "选择文件夹", message: nil, preferredStyle: .actionSheet)
        a.addAction(UIAlertAction(title: "未分类", style: .default) { _ in cb(0) })
        let folders = AppState.shared.fav?.lp_array("folders") ?? []
        for f in folders {
            let name = f.lp_string("name")
            let id = f.lp_int("id")
            a.addAction(UIAlertAction(title: name, style: .default) { _ in cb(id) })
        }
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        a.popoverPresentationController?.sourceView = favButton
        present(a, animated: true)
    }

    private func favMagnet(_ raw: String) -> String {
        raw.lowercased().hasPrefix("magnet:") ? raw : "magnet:?xt=urn:btih:\(raw)"
    }

    private func addFav(raw: String, folder: Int) {
        favBusy = true
        let d = filesData
        let name = d?.lp_string("name") ?? ""
        let total = d?.lp_int64("total") ?? 0
        let size = total > 0 ? Fmt.size(total) : ""
        let body: JSONObject = [
            "magnet": favMagnet(raw), "name": name, "size": size, "folder": folder
        ]
        API.shared.post("/api/v1/user/fav", body: body) { [weak self] r in
            guard let self = self else { return }
            self.favBusy = false
            if lpAuthExpired(r, self) { self.showLogin(); return }
            guard r.isOK else { UIH.toast("收藏失败：\(r.message)"); return }
            UIH.toast("已收藏")
            self.reloadFav()
        }
    }

    private func moveFav(fav: JSONObject, folder: Int) {
        favBusy = true
        var body: JSONObject = ["folder": folder]
        let raw = magnetField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let bh = lpBtihOf(raw)
        if !bh.isEmpty { body["btih"] = bh } else { body["magnet"] = favMagnet(raw) }
        API.shared.post("/api/v1/user/fav", body: body) { [weak self] r in
            guard let self = self else { return }
            self.favBusy = false
            if lpAuthExpired(r, self) { self.showLogin(); return }
            UIH.toast(r.isOK ? "已移动" : "移动失败：\(r.message)")
            if r.isOK { self.reloadFav() }
        }
    }

    private func removeFav(id: Int64) {
        favBusy = true
        API.shared.del("/api/v1/user/fav/\(id)") { [weak self] r in
            guard let self = self else { return }
            self.favBusy = false
            if lpAuthExpired(r, self) { self.showLogin(); return }
            UIH.toast(r.isOK ? "已取消收藏" : "取消失败：\(r.message)")
            if r.isOK { self.reloadFav() }
        }
    }

    private func reloadFav() {
        API.shared.get("/api/v1/user/fav") { [weak self] r in
            guard let self = self else { return }
            if lpAuthExpired(r, self) { return }
            guard case let .ok(d) = r, let d = d else { return }
            AppState.shared.fav = d
            self.syncFavButton()
            NotificationCenter.default.post(name: .lpDataChanged, object: nil)
        }
    }

    private func showLogin() {
        let vc = LoginViewController()
        let nav = UINavigationController(rootViewController: vc)
        nav.modalPresentationStyle = .fullScreen
        present(nav, animated: true)
    }
}
