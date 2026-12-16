import UIKit

struct FileRow {
    let index: Int
    let name: String
    let path: String
    let size: Int64
    let sizeText: String
    let video: Bool
    let bad: Bool
    let unknown: Bool

    var title: String { name.isEmpty ? "文件 \(index)" : name }
    var playable: Bool { video || unknown }
}

/// 解析页：磁力输入 → 读取文件列表 → 点条目签发直链 → 进播放页。
/// 对齐安卓端 MainActivity 的解析 / 收藏交互（含 30s 签发看门狗、bad 双击强签、收藏文件夹）。
final class ParseViewController: UIViewController, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate {

    // MARK: UI
    private let tableView = UITableView(frame: .zero, style: .plain)
    private let header = UIView()
    private let noticeLabel = UILabel()
    private let magnetField = UITextField()
    private let pasteButton = UIButton(type: .system)
    private let readButton = UIButton(type: .system)
    private let favButton = UIButton(type: .system)
    private let onlyVideoLabel = UILabel()
    private let onlyVideoSwitch = UISwitch()
    private let tipLabel = UILabel()
    private let filesHintLabel = UILabel()
    private let emptyLabel = UILabel()

    // MARK: State
    private var filesData: JSONObject?
    private var allFiles: [FileRow] = []
    private var shownFiles: [FileRow] = []
    private var onlyVideo = true
    private var busyFiles = false
    private var busyParse = false
    private var filesSeq = 0
    private var parseSeq = 0
    private var favBusy = false
    private var lastBadIdx = -1
    private var lastBadAt: TimeInterval = 0

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "解析"
        view.backgroundColor = Theme.bg
        buildUI()
        renderFiles()
        renderBanner()
        syncFavButton()

        NotificationCenter.default.addObserver(self, selector: #selector(onOpenMagnet(_:)), name: .lpOpenMagnet, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onAuthExpired), name: .lpAuthExpired, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(onDataChanged), name: .lpDataChanged, object: nil)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        renderBanner()
        syncFavButton()
        layoutHeader()
    }

    func apply(boot: Bootstrap) {
        if let plans = boot.plans { AppState.shared.apply(plans: plans) }
        renderBanner()
        syncFavButton()
    }

    // MARK: UI 构建

    private func buildUI() {
        navigationController?.navigationBar.prefersLargeTitles = false

        tableView.dataSource = self
        tableView.delegate = self
        tableView.register(UITableViewCell.self, forCellReuseIdentifier: "file")
        tableView.backgroundColor = .clear
        tableView.separatorColor = Theme.line
        tableView.keyboardDismissMode = .onDrag
        tableView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(tableView)
        NSLayoutConstraint.activate([
            tableView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            tableView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            tableView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            tableView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        emptyLabel.text = "还没有文件\n粘贴磁力链接后读取列表"
        emptyLabel.font = Theme.font(14)
        emptyLabel.textColor = Theme.dim
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center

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
        pasteButton.setContentHuggingPriority(.required, for: .horizontal)
        pasteButton.setContentCompressionResistancePriority(.required, for: .horizontal)
        pasteButton.addTarget(self, action: #selector(pasteFromClipboard), for: .touchUpInside)

        readButton.setTitle("读取文件列表", for: .normal)
        readButton.titleLabel?.font = Theme.font(15, bold: true)
        readButton.backgroundColor = Theme.accent
        readButton.setTitleColor(.white, for: .normal)
        readButton.layer.cornerRadius = 10
        readButton.heightAnchor.constraint(equalToConstant: 42).isActive = true
        readButton.addTarget(self, action: #selector(loadFiles), for: .touchUpInside)

        favButton.setTitle("☆ 收藏", for: .normal)
        favButton.titleLabel?.font = Theme.font(14, bold: true)
        favButton.backgroundColor = Theme.panel2
        favButton.setTitleColor(Theme.txt, for: .normal)
        favButton.layer.cornerRadius = 10
        favButton.heightAnchor.constraint(equalToConstant: 42).isActive = true
        favButton.addTarget(self, action: #selector(toggleFav), for: .touchUpInside)

        onlyVideoLabel.text = "只看视频"
        onlyVideoLabel.font = Theme.font(13)
        onlyVideoLabel.textColor = Theme.dim
        onlyVideoSwitch.isOn = true
        onlyVideoSwitch.onTintColor = Theme.accent
        onlyVideoSwitch.addTarget(self, action: #selector(onlyVideoChanged), for: .valueChanged)

        tipLabel.font = Theme.font(13)
        tipLabel.textColor = Theme.dim
        tipLabel.numberOfLines = 0
        tipLabel.isHidden = true

        filesHintLabel.font = Theme.font(12)
        filesHintLabel.textColor = Theme.dim
        filesHintLabel.numberOfLines = 0
        filesHintLabel.isHidden = true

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
            stack.topAnchor.constraint(equalTo: header.topAnchor, constant: 10),
            stack.bottomAnchor.constraint(equalTo: header.bottomAnchor, constant: -10)
        ])
        tableView.tableHeaderView = header
    }

    private func layoutHeader() {
        let w = tableView.bounds.width
        guard w > 0 else { return }
        header.setNeedsLayout()
        header.layoutIfNeeded()
        let h = header.systemLayoutSizeFitting(
            CGSize(width: w, height: 0),
            withHorizontalFittingPriority: .required,
            verticalFittingPriority: .fittingSizeLevel
        ).height
        if abs(header.frame.width - w) < 0.5 && abs(header.frame.height - h) < 0.5 { return }
        var f = header.frame
        f.size = CGSize(width: w, height: h)
        header.frame = f
        tableView.tableHeaderView = header
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutHeader()
    }

    private func relayout() {
        header.setNeedsLayout()
        header.layoutIfNeeded()
        layoutHeader()
    }

    // MARK: 文本 / 提示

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

    @objc private func onAuthExpired() {
        syncFavButton()
        renderBanner()
    }

    @objc private func onDataChanged() {
        renderBanner()
        syncFavButton()
    }

    @objc private func onOpenMagnet(_ n: Notification) {
        guard let m = n.object as? String, !m.isEmpty else { return }
        tabBarController?.selectedIndex = 0
        magnetField.text = m
        syncFavButton()
        if busyFiles || busyParse {
            UIH.toast("上一条还在处理中，完成后再试")
            return
        }
        loadFiles()
    }

    private func magnetInput() -> String {
        magnetField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private func setTip(_ text: String, color: UIColor = Theme.dim) {
        if text.isEmpty {
            tipLabel.text = ""
            tipLabel.isHidden = true
        } else {
            tipLabel.text = text
            tipLabel.textColor = color
            tipLabel.isHidden = false
        }
        relayout()
    }

    private func renderBanner() {
        var parts: [String] = []
        if Prefs.shared.noticeOn && !Prefs.shared.noticeText.isEmpty {
            if !Prefs.shared.noticeTitle.isEmpty {
                parts.append("📢 \(Prefs.shared.noticeTitle)\n\(Prefs.shared.noticeText)")
            } else {
                parts.append("📢 \(Prefs.shared.noticeText)")
            }
        }
        if Prefs.shared.maintOn {
            let t = Prefs.shared.maintText.isEmpty ? "系统维护中，请稍后再试" : Prefs.shared.maintText
            parts.append("🛠 \(t)")
        }
        if !Prefs.shared.parseEnabled {
            parts.append("⚠️ 解析通道已暂时关闭，请稍后再试")
        }
        if parts.isEmpty {
            noticeLabel.text = ""
            noticeLabel.isHidden = true
        } else {
            noticeLabel.text = parts.joined(separator: "\n\n")
            noticeLabel.isHidden = false
        }
        relayout()
    }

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

    // MARK: 读取文件列表

    @objc private func loadFiles() {
        guard !busyFiles else { return }
        guard parseGate() else { return }
        let m = magnetInput()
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
        onlyVideo = true
        onlyVideoSwitch.isOn = true
        onlyVideoSwitch.isEnabled = true
        filesSeq += 1
        let mySeq = filesSeq
        setTip("正在读取文件表…")

        API.shared.post("/api/v1/files", body: ["magnet": m], timeout: API.TIMEOUT_SLOW) { [weak self] r in
            guard let self = self, mySeq == self.filesSeq else { return }
            self.busyFiles = false
            self.readButton.isEnabled = true
            self.readButton.setTitle("读取文件列表", for: .normal)
            switch r {
            case let .ok(d):
                self.handleFiles(d)
            case let .err(_, _, msg, _):
                if lpAuthExpired(r, self) {
                    self.setTip("需要登录后才能解析，请先登录", color: Theme.warn)
                    lpPresentLogin(from: self)
                    return
                }
                self.setTip("读取失败：\(msg)", color: Theme.err)
                UIH.toast("读取失败：\(msg)")
            }
        }
    }

    private func handleFiles(_ d: JSONObject?) {
        guard let d = d else {
            setTip("服务器返回为空", color: Theme.err)
            return
        }
        filesData = d
        AppState.shared.files = d
        if d.lp_bool("fallback") {
            let reason = d.lp_string("reason")
            setTip(reason.isEmpty ? "暂时拿不到文件表，可试试直接签发" : reason, color: Theme.warn)
            allFiles = []
            shownFiles = []
            renderFiles()
            return
        }
        allFiles = Self.parseFileList(d)
        onlyVideo = true
        onlyVideoSwitch.isOn = true
        onlyVideoSwitch.isEnabled = allFiles.contains { $0.video }
        renderFiles()
    }

    private static func parseFileList(_ d: JSONObject) -> [FileRow] {
        d.lp_array("files").map { o in
            let size = o.lp_int64("size")
            let rawName = o.lp_string("name")
            let path = o.lp_string("path")
            var name = rawName
            if name.isEmpty && !path.isEmpty {
                name = (path as NSString).lastPathComponent
            }
            let video = o.lp_bool("video")
            let unknown = o.lp_bool("unnamed") || (!video && rawName.isEmpty)
            let st = o.lp_string("size_text")
            return FileRow(index: o.lp_int("index"),
                           name: name,
                           path: path,
                           size: size,
                           sizeText: st.isEmpty ? Fmt.size(size) : st,
                           video: video,
                           bad: o.lp_bool("bad"),
                           unknown: unknown)
        }
    }

    private func renderFiles() {
        let partial = filesData?.lp_bool("partial") ?? false
        let vids = allFiles.filter { $0.video }
        let hasVid = !vids.isEmpty
        onlyVideoSwitch.isEnabled = hasVid
        if !hasVid {
            onlyVideo = false
            onlyVideoSwitch.isOn = false
        }
        shownFiles = (onlyVideo && hasVid) ? vids : allFiles
        tableView.reloadData()

        if shownFiles.isEmpty {
            emptyLabel.text = allFiles.isEmpty ? "还没有文件\n粘贴磁力链接后读取列表" : "没有可显示的文件"
            tableView.backgroundView = emptyLabel
            tableView.separatorStyle = .none
        } else {
            tableView.backgroundView = nil
            tableView.separatorStyle = .singleLine
        }

        guard let d = filesData else {
            filesHintLabel.isHidden = true
            relayout()
            return
        }
        var sb = "共 \(d.lp_int("count", allFiles.count)) 个文件"
        if !partial { sb += " · \(d.lp_int("video_count", vids.count)) 个视频" }
        let total = d.lp_string("total_text").isEmpty ? Fmt.size(d.lp_int64("total")) : d.lp_string("total_text")
        sb += " · 合计 \(total)"
        if partial { sb += "（未取到文件名 · 按序号）" }
        if d.lp_bool("truncated") { sb += "（文件太多已截断）" }
        let badCount = d.lp_int("bad_count", 0)
        if badCount > 0 { sb += " · \(badCount) 个视频暂无缓存" }
        let src = d.lp_string("source")
        if src == "cloud" { sb += " · 云端文件表" }
        else if src == "torrent" { sb += " · 种子文件" }
        else if src == "probe" { sb += " · 逐文件探测" }
        filesHintLabel.text = sb
        filesHintLabel.isHidden = false
        relayout()
    }

    private func markBad(_ index: Int?) {
        guard let index = index else { return }
        guard let i = allFiles.firstIndex(where: { $0.index == index && !$0.bad }) else { return }
        let f = allFiles[i]
        allFiles[i] = FileRow(index: f.index, name: f.name, path: f.path, size: f.size,
                              sizeText: f.sizeText, video: f.video, bad: true, unknown: f.unknown)
        if let d = filesData {
            var nd = d
            nd["bad_count"] = d.lp_int("bad_count", 0) + 1
            filesData = nd
        }
        renderFiles()
    }

    private func markOk(_ index: Int?) {
        guard let index = index else { return }
        guard let i = allFiles.firstIndex(where: { $0.index == index && $0.bad }) else { return }
        let f = allFiles[i]
        allFiles[i] = FileRow(index: f.index, name: f.name, path: f.path, size: f.size,
                              sizeText: f.sizeText, video: f.video, bad: false, unknown: f.unknown)
        if let d = filesData {
            var nd = d
            nd["bad_count"] = max(0, d.lp_int("bad_count", 1) - 1)
            filesData = nd
        }
        renderFiles()
    }

    // MARK: 表格

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        shownFiles.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: "file")
            ?? UITableViewCell(style: .subtitle, reuseIdentifier: "file")
        let f = shownFiles[indexPath.row]
        cell.textLabel?.text = "\(f.bad ? "⚠️ " : "")\(f.title)"
        cell.textLabel?.font = Theme.font(14)
        cell.textLabel?.textColor = f.bad ? Theme.dim : Theme.txt
        cell.detailTextLabel?.text = "\(f.sizeText) · #\(f.index)\(f.video ? " · 视频" : "")"
        cell.detailTextLabel?.font = Theme.font(12)
        cell.detailTextLabel?.textColor = Theme.dim
        cell.backgroundColor = Theme.panel
        cell.accessoryType = .disclosureIndicator
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        let f = shownFiles[indexPath.row]
        onFileClick(f)
    }

    private func onFileClick(_ f: FileRow) {
        if f.bad {
            let now = Date().timeIntervalSince1970
            if lastBadIdx == f.index && now - lastBadAt < 2.5 {
                lastBadIdx = -1
                setTip("正在强制重签「\(f.title)」…")
                doParse(index: f.index)
            } else {
                lastBadIdx = f.index
                lastBadAt = now
                UIH.toast("这一集云端暂无缓存，换一集即可（再点一次可强制重试）")
            }
            return
        }
        if !f.playable {
            UIH.toast("这不是视频文件，无法播放")
            return
        }
        doParse(index: f.index)
    }

    // MARK: 签发直链

    private func doParse(index: Int) {
        guard !busyParse else {
            UIH.toast("上一个还在签发中，稍等")
            return
        }
        guard parseGate() else { return }
        let m = magnetInput()
        if m.isEmpty {
            UIH.toast("先粘贴磁力链接")
            return
        }
        AppState.shared.lastMagnet = m
        view.endEditing(true)
        busyParse = true
        parseSeq += 1
        let mySeq = parseSeq
        readButton.isEnabled = false
        let target = allFiles.first { $0.index == index }
        setTip(target != nil ? "正在签发「\(target!.title)」…（冷签约 2–5 秒）" : "正在签发…")

        // 看门狗：30s 未返回则解锁本轮，允许重试
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self = self, self.parseSeq == mySeq, self.busyParse else { return }
            self.parseSeq += 1
            self.busyParse = false
            self.readButton.isEnabled = true
            self.setTip("签发超时，可重试", color: Theme.warn)
        }

        var body: JSONObject = ["magnet": m, "file_index": index]
        body["file_index"] = index

        API.shared.post("/api/v1/parse", body: body, timeout: API.TIMEOUT_SLOW) { [weak self] r in
            guard let self = self, self.parseSeq == mySeq else { return }
            self.busyParse = false
            self.readButton.isEnabled = true
            switch r {
            case let .ok(d):
                guard let d = d else {
                    UIH.toast("服务器返回为空")
                    return
                }
                if d.lp_bool("need_pick") {
                    self.handleFiles(d)
                    return
                }
                self.onParsed(d)
            case let .err(_, _, _, data):
                self.onParseErr(r, index: index, data: data)
            }
        }
    }

    private func onParsed(_ d: JSONObject) {
        let url = d.lp_string("direct")
        if url.isEmpty {
            setTip("上游没有给出可用直链，稍后重试", color: Theme.err)
            UIH.toast("没拿到直链")
            return
        }
        let name = d.lp_string("name").isEmpty ? "视频" : d.lp_string("name")
        let size = d.lp_int64("size")
        let ttl = d.lp_int("ttl")
        let idx = d.lp_int("file_index", -1)
        if idx >= 0 { markOk(idx) }
        AppState.shared.applyQuota(d.lp_dict("quota"))
        let dup = d.lp_bool("dup")
        setTip("签发成功：\(name)（\(Fmt.size(size))），直链剩余 \(max(0, ttl / 60)) 分钟" + (dup ? "，本次重复磁力未扣次数" : ""),
               color: Theme.accent)

        let vc = PlayerViewController()
        vc.configure(url: url,
                     name: name,
                     size: size,
                     ttl: ttl,
                     magnet: AppState.shared.lastMagnet,
                     index: idx,
                     files: videosForPlayer())
        navigationController?.pushViewController(vc, animated: true)
    }

    private func videosForPlayer() -> [JSONObject] {
        let partial = filesData?.lp_bool("partial") ?? false
        let list = partial ? allFiles : allFiles.filter { $0.video }
        return list.map { f in
            ["i": f.index, "n": f.title, "s": f.size, "b": f.bad] as JSONObject
        }
    }

    private func onParseErr(_ r: APIResult, index: Int, data: JSONObject?) {
        let refunded = data?.lp_bool("refunded") == true
        AppState.shared.applyQuota(data?.lp_dict("quota"))
        if lpAuthExpired(r, self, toastMsg: "需要登录后才能解析，请先登录") {
            setTip("需要登录后才能解析，请先登录", color: Theme.warn)
            lpPresentLogin(from: self)
            return
        }
        if r.code == API.CODE_NO_CACHE {
            markBad(index)
            let nm = allFiles.first { $0.index == index }?.title ?? "这一集"
            setTip("「\(nm)」云端暂无缓存，换一集即可（本次未扣次数）", color: Theme.warn)
        } else if r.code == API.CODE_MAINTENANCE {
            let msg = r.message.isEmpty ? "服务维护中，请稍后再试" : r.message
            setTip(msg, color: Theme.err)
            UIH.toast(msg)
        } else if r.status == 429 {
            UIH.toast(r.message)
        } else {
            setTip("解析失败：\(r.message)", color: Theme.err)
            UIH.toast("解析失败：\(r.message)")
        }
        if refunded { UIH.toast("已自动退还 1 次额度") }
    }

    // MARK: 收藏（含文件夹，对齐安卓端）

    private func currentFav() -> JSONObject? {
        let raw = magnetInput()
        guard !raw.isEmpty else { return nil }
        return AppState.shared.favItem(byRaw: raw)
    }

    private func syncFavButton() {
        let on = Prefs.shared.loggedIn && currentFav() != nil
        favButton.setTitle(on ? "★ 已收藏" : "☆ 收藏", for: .normal)
        favButton.setTitleColor(on ? Theme.accent : Theme.txt, for: .normal)
    }

    @objc private func toggleFav() {
        guard Prefs.shared.loggedIn else {
            UIH.toast("请先登录，收藏会存到服务端")
            lpPresentLogin(from: self)
            return
        }
        let raw = magnetInput()
        guard !raw.isEmpty else {
            UIH.toast("先粘贴磁力链接或 infohash")
            magnetField.becomeFirstResponder()
            return
        }
        guard !favBusy else { return }
        let existing = currentFav()
        let curFolder = existing?.lp_int("folder", 0) ?? 0

        // 旧后端不支持文件夹：点★=取消，点☆=直接收藏
        if !AppState.shared.favFolderApi {
            if let ex = existing {
                confirmUnfav(id: ex.lp_int64("id"))
            } else {
                addFav(raw: raw, folder: 0)
            }
            return
        }

        if existing != nil {
            let a = UIAlertController(title: "已收藏", message: nil, preferredStyle: .actionSheet)
            a.addAction(UIAlertAction(title: "移动到文件夹…", style: .default) { [weak self] _ in
                self?.pickFolder(title: "移动到文件夹", current: curFolder) { id in
                    self?.moveFav(raw: raw, folder: id)
                }
            })
            a.addAction(UIAlertAction(title: "取消收藏", style: .destructive) { [weak self] _ in
                if let ex = existing { self?.confirmUnfav(id: ex.lp_int64("id")) }
            })
            a.addAction(UIAlertAction(title: "取消", style: .cancel))
            a.popoverPresentationController?.sourceView = favButton
            present(a, animated: true)
            return
        }
        pickFolder(title: "收藏到文件夹", current: 0) { [weak self] folder in
            self?.addFav(raw: raw, folder: folder)
        }
    }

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
                self?.newFolderDialog { id in if id > 0 { onPick(id) } }
            })
        }
        a.addAction(UIAlertAction(title: "取消", style: .cancel))
        a.popoverPresentationController?.sourceView = favButton
        present(a, animated: true)
    }

    private func newFolderDialog(_ onCreated: @escaping (Int) -> Void) {
        let folders = AppState.shared.favFolders
        let folderMax = AppState.shared.favFolderMax
        if folders.count >= folderMax {
            UIH.toast("文件夹最多 \(folderMax) 个")
            onCreated(-1)
            return
        }
        UIH.input(self, title: "新建文件夹", hint: "给文件夹起个名字（最多 20 字）", maxLength: 20) { [weak self] name in
            guard let self = self else { return }
            API.shared.post("/api/v1/user/fav/folders", body: ["name": name]) { [weak self] r in
                guard let self = self else { return }
                if lpAuthExpired(r, self) { onCreated(-1); return }
                guard case let .ok(d) = r, let d = d else {
                    UIH.toast(r.message.isEmpty ? "新建失败" : r.message)
                    onCreated(-1)
                    return
                }
                let id = d.lp_int("id", 0)
                let created = d.lp_bool("created", true)
                UIH.toast(created ? "已创建「\(name)」" : "已有同名文件夹")
                self.reloadFav { onCreated(id) }
            }
        }
    }

    private func addFav(raw: String, folder: Int) {
        favBusy = true
        favButton.isEnabled = false
        let mag = raw.lowercased().hasPrefix("magnet:") ? raw : "magnet:?xt=urn:btih:\(raw)"
        let d = filesData
        let name = d?.lp_string("name") ?? ""
        let total = d?.lp_int64("total") ?? 0
        let size = total > 0 ? Fmt.size(total) : ""
        let body: JSONObject = ["magnet": mag, "name": name, "size": size, "folder": folder]
        API.shared.post("/api/v1/user/fav", body: body) { [weak self] r in
            guard let self = self else { return }
            self.favBusy = false
            self.favButton.isEnabled = true
            if lpAuthExpired(r, self) { return }
            guard r.isOK else {
                UIH.toast("收藏失败：\(r.message)")
                return
            }
            let added = r.data?.lp_bool("added", true) ?? true
            let fname = AppState.shared.favFolders.first { $0.lp_int("id") == folder }?.lp_string("name")
            if added && fname != nil { UIH.toast("已收藏到「\(fname!)」") }
            else if added { UIH.toast("已收藏，换设备登录也还在") }
            else if fname != nil { UIH.toast("已移到「\(fname!)」") }
            else { UIH.toast("已移到未分类") }
            self.reloadFav()
        }
    }

    private func moveFav(raw: String, folder: Int) {
        guard !favBusy else { return }
        favBusy = true
        favButton.isEnabled = false
        let btih = lpBtihOf(raw)
        var body: JSONObject = ["folder": folder]
        if !btih.isEmpty { body["btih"] = btih } else { body["magnet"] = raw }
        API.shared.post("/api/v1/user/fav", body: body) { [weak self] r in
            guard let self = self else { return }
            self.favBusy = false
            self.favButton.isEnabled = true
            if lpAuthExpired(r, self) { return }
            guard r.isOK else {
                UIH.toast("移动失败：\(r.message)")
                return
            }
            let fname = AppState.shared.favFolders.first { $0.lp_int("id") == folder }?.lp_string("name")
            UIH.toast(fname != nil ? "已移到「\(fname!)」" : "已移到未分类")
            self.reloadFav()
        }
    }

    private func confirmUnfav(id: Int64) {
        UIH.confirm(self, title: "取消收藏？", msg: "从收藏里移除这条磁力", okTitle: "移除") { [weak self] in
            guard let self = self, !self.favBusy else { return }
            self.favBusy = true
            self.favButton.isEnabled = false
            API.shared.del("/api/v1/user/fav/\(id)") { [weak self] r in
                guard let self = self else { return }
                self.favBusy = false
                self.favButton.isEnabled = true
                if lpAuthExpired(r, self) { return }
                UIH.toast(r.isOK ? "已取消收藏" : "取消失败：\(r.message)")
                if r.isOK { self.reloadFav() }
            }
        }
    }

    private func reloadFav(_ done: (() -> Void)? = nil) {
        guard Prefs.shared.loggedIn else { done?(); return }
        API.shared.get("/api/v1/user/fav") { [weak self] r in
            guard let self = self else { done?(); return }
            if lpAuthExpired(r, self) { done?(); return }
            if case let .ok(d) = r { AppState.shared.fav = d }
            self.syncFavButton()
            NotificationCenter.default.post(name: .lpDataChanged, object: nil)
            done?()
        }
    }
}
