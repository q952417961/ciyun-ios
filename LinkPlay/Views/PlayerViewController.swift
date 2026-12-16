import UIKit
import AVFoundation
import MobileVLCKit

/// 播放页：对齐安卓端 PlayerActivity 的核心体验。
/// - 进入自动横屏（退出恢复竖屏）；
/// - 播放 / 暂停、点画面显隐控制栏（3.5s 自动隐藏）、进度拖动；
/// - ±10 秒、倍速循环（1.0 / 1.25 / 1.5 / 2.0 / 0.75）、上一集 / 下一集、选集；
/// - 直链倒计时，剩余 < 2 分钟变黄；过期后出错自动续签并跳回原位置；
/// - 播完自动播下一集（3 秒倒计时，点「重播」取消）；
/// - 错误层给「重试」：直链已过期走续签，否则原地重拉当前集。
final class PlayerViewController: UIViewController, VLCMediaPlayerDelegate {

    // 入参
    private var url = ""
    private var name = ""
    private var fileSize: Int64 = 0
    private var ttlLeft = 0
    private var magnet = ""
    private var curIndex = -1
    private var files: [JSONObject] = []

    // 播放器
    private var player: VLCMediaPlayer?
    private var duration: Double = 0
    private var lastPos: Double = 0
    private var pendingSeek: Double = 0
    private var ttlTimer: Timer?
    private var hideTimer: Timer?
    private var autoNextItem: DispatchWorkItem?
    private var isSeeking = false
    private var busySwitch = false
    private var renewing = false
    private var superseding = false
    private var ended = false
    private var paused = false
    private var started = false

    private let speeds: [Float] = [1.0, 1.25, 1.5, 2.0, 0.75]
    private let speedNames = ["1.0", "1.25", "1.5", "2.0", "0.75"]
    private var speedIdx = 0

    // 控件
    private let videoView = UIView()
    private let topBar = UIView()
    private let bottomBar = UIView()
    private let backButton = UIButton(type: .system)
    private let titleLabel = UILabel()
    private let tipLabel = UILabel()
    private let ttlLabel = UILabel()
    private let loadingBox = UIView()
    private let spinner = UIActivityIndicatorView(style: .large)
    private let loadingLabel = UILabel()
    private let slider = UISlider()
    private let timeLabel = UILabel()
    private let playButton = UIButton(type: .system)
    private let prevButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let back10Button = UIButton(type: .system)
    private let fwd10Button = UIButton(type: .system)
    private let speedButton = UIButton(type: .system)
    private let listButton = UIButton(type: .system)
    private let errorBox = UIStackView()
    private let errorLabel = UILabel()
    private let retryButton = UIButton(type: .system)
    private var controlsHidden = false

    // MARK: - 入参

    func configure(url: String,
                   name: String,
                   size: Int64,
                   ttl: Int,
                   magnet: String,
                   index: Int,
                   files: [JSONObject]) {
        self.url = url
        self.name = name
        self.fileSize = size
        self.ttlLeft = ttl
        self.magnet = magnet
        self.curIndex = index
        self.files = files
    }

    // MARK: - 生命周期

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        buildUI()
        titleLabel.text = name
        updateTTLLabel()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)

        ttlTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tickTTL()
        }
        scheduleHideControls()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
        requestOrientation(.landscapeRight)
        if !started {
            started = true
            loadCurrent(resumeAt: 0)
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        requestOrientation(.portrait)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isMovingFromParent || navigationController == nil || navigationController?.topViewController !== self {
            teardown()
        }
    }

    deinit {
        ttlTimer?.invalidate()
        hideTimer?.invalidate()
        autoNextItem?.cancel()
        player?.delegate = nil
        player?.stop()
        player = nil
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .allButUpsideDown }

    private func requestOrientation(_ orientation: UIInterfaceOrientation) {
        let scene = view.window?.windowScene
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard let ws = scene else { return }
        if #available(iOS 16.0, *) {
            let mask: UIInterfaceOrientationMask = (orientation == .portrait) ? .portrait : .landscape
            ws.requestGeometryUpdate(.iOS(interfaceOrientations: mask)) { _ in }
            setNeedsUpdateOfSupportedInterfaceOrientations()
            navigationController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        } else {
            UIDevice.current.setValue(orientation.rawValue, forKey: "orientation")
            UIViewController.attemptRotationToDeviceOrientation()
        }
    }

    // MARK: - UI

    private func buildUI() {
        videoView.backgroundColor = .black
        videoView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(videoView)
        NSLayoutConstraint.activate([
            videoView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            videoView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            videoView.topAnchor.constraint(equalTo: view.topAnchor),
            videoView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        // 顶栏
        topBar.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)
        NSLayoutConstraint.activate([
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.topAnchor.constraint(equalTo: view.topAnchor)
        ])

        backButton.setTitle("‹ 返回", for: .normal)
        backButton.titleLabel?.font = Theme.font(16, bold: true)
        backButton.setTitleColor(.white, for: .normal)
        backButton.addTarget(self, action: #selector(close), for: .touchUpInside)
        backButton.setContentHuggingPriority(.required, for: .horizontal)
        backButton.setContentCompressionResistancePriority(.required, for: .horizontal)

        titleLabel.textColor = .white
        titleLabel.font = Theme.font(15, bold: true)
        titleLabel.numberOfLines = 1
        titleLabel.lineBreakMode = .byTruncatingMiddle

        ttlLabel.font = Theme.font(12, bold: true)
        ttlLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        ttlLabel.textAlignment = .right
        ttlLabel.isUserInteractionEnabled = true
        ttlLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(renewTapped)))
        ttlLabel.setContentHuggingPriority(.required, for: .horizontal)
        ttlLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let topRow = UIStackView(arrangedSubviews: [backButton, titleLabel, ttlLabel])
        topRow.axis = .horizontal
        topRow.alignment = .center
        topRow.spacing = 12
        topRow.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(topRow)

        tipLabel.font = Theme.font(12)
        tipLabel.textColor = UIColor.white.withAlphaComponent(0.88)
        tipLabel.numberOfLines = 1
        tipLabel.textAlignment = .center
        tipLabel.isHidden = true
        tipLabel.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(tipLabel)

        NSLayoutConstraint.activate([
            topRow.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 14),
            topRow.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -14),
            topRow.topAnchor.constraint(equalTo: topBar.safeAreaLayoutGuide.topAnchor, constant: 6),
            topRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 30),
            tipLabel.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 14),
            tipLabel.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -14),
            tipLabel.topAnchor.constraint(equalTo: topRow.bottomAnchor, constant: 2),
            tipLabel.bottomAnchor.constraint(equalTo: topBar.bottomAnchor, constant: -8)
        ])

        // 缓冲
        loadingBox.translatesAutoresizingMaskIntoConstraints = false
        loadingBox.isUserInteractionEnabled = false
        spinner.color = .white
        loadingLabel.text = "正在加载…"
        loadingLabel.font = Theme.font(13)
        loadingLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        loadingLabel.textAlignment = .center
        let loadStack = UIStackView(arrangedSubviews: [spinner, loadingLabel])
        loadStack.axis = .vertical
        loadStack.spacing = 8
        loadStack.alignment = .center
        loadStack.translatesAutoresizingMaskIntoConstraints = false
        loadingBox.addSubview(loadStack)
        view.addSubview(loadingBox)
        NSLayoutConstraint.activate([
            loadStack.centerXAnchor.constraint(equalTo: loadingBox.centerXAnchor),
            loadStack.centerYAnchor.constraint(equalTo: loadingBox.centerYAnchor),
            loadingBox.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            loadingBox.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            loadingBox.widthAnchor.constraint(equalToConstant: 160),
            loadingBox.heightAnchor.constraint(equalToConstant: 90)
        ])
        loadingBox.isHidden = true

        // 错误层
        errorLabel.textColor = UIColor.white.withAlphaComponent(0.92)
        errorLabel.font = Theme.font(14)
        errorLabel.numberOfLines = 0
        errorLabel.textAlignment = .center

        retryButton.setTitle("重试", for: .normal)
        retryButton.titleLabel?.font = Theme.font(15, bold: true)
        retryButton.setTitleColor(.white, for: .normal)
        retryButton.backgroundColor = Theme.accent
        retryButton.layer.cornerRadius = 10
        retryButton.widthAnchor.constraint(equalToConstant: 120).isActive = true
        retryButton.heightAnchor.constraint(equalToConstant: 40).isActive = true
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)

        errorBox.axis = .vertical
        errorBox.spacing = 14
        errorBox.alignment = .center
        errorBox.addArrangedSubview(errorLabel)
        errorBox.addArrangedSubview(retryButton)
        errorBox.translatesAutoresizingMaskIntoConstraints = false
        errorBox.isHidden = true
        view.addSubview(errorBox)
        NSLayoutConstraint.activate([
            errorBox.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            errorBox.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),
            errorBox.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        // 底栏
        bottomBar.backgroundColor = UIColor.black.withAlphaComponent(0.5)
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomBar)
        NSLayoutConstraint.activate([
            bottomBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.value = 0
        slider.minimumTrackTintColor = Theme.accent
        slider.maximumTrackTintColor = UIColor.white.withAlphaComponent(0.3)
        slider.addTarget(self, action: #selector(sliderDown), for: .touchDown)
        slider.addTarget(self, action: #selector(sliderChanged), for: .valueChanged)
        slider.addTarget(self, action: #selector(sliderEnd), for: [.touchUpInside, .touchUpOutside, .touchCancel])

        timeLabel.text = "00:00 / --:--"
        timeLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        timeLabel.font = Theme.font(12)
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)

        let seekRow = UIStackView(arrangedSubviews: [slider, timeLabel])
        seekRow.axis = .horizontal
        seekRow.alignment = .center
        seekRow.spacing = 10

        for b in [prevButton, nextButton, back10Button, fwd10Button, speedButton, listButton, playButton] {
            b.titleLabel?.font = Theme.font(14, bold: true)
            b.setTitleColor(.white, for: .normal)
        }
        prevButton.setTitle("上一集", for: .normal)
        nextButton.setTitle("下一集", for: .normal)
        back10Button.setTitle("« 10s", for: .normal)
        fwd10Button.setTitle("10s »", for: .normal)
        speedButton.setTitle("倍速 1.0x", for: .normal)
        listButton.setTitle("选集", for: .normal)
        playButton.setTitle("暂停", for: .normal)
        playButton.titleLabel?.font = Theme.font(16, bold: true)

        prevButton.addTarget(self, action: #selector(prevTapped), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(nextTapped), for: .touchUpInside)
        back10Button.addTarget(self, action: #selector(back10Tapped), for: .touchUpInside)
        fwd10Button.addTarget(self, action: #selector(fwd10Tapped), for: .touchUpInside)
        speedButton.addTarget(self, action: #selector(cycleSpeed), for: .touchUpInside)
        listButton.addTarget(self, action: #selector(openEpisodes(_:)), for: .touchUpInside)
        playButton.addTarget(self, action: #selector(togglePlay), for: .touchUpInside)

        let btnRow = UIStackView(arrangedSubviews: [
            prevButton, back10Button, playButton, fwd10Button, nextButton, speedButton, listButton
        ])
        btnRow.axis = .horizontal
        btnRow.distribution = .equalCentering
        btnRow.alignment = .center
        btnRow.spacing = 6

        let barStack = UIStackView(arrangedSubviews: [seekRow, btnRow])
        barStack.axis = .vertical
        barStack.spacing = 10
        barStack.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.addSubview(barStack)
        NSLayoutConstraint.activate([
            barStack.leadingAnchor.constraint(equalTo: bottomBar.leadingAnchor, constant: 16),
            barStack.trailingAnchor.constraint(equalTo: bottomBar.trailingAnchor, constant: -16),
            barStack.topAnchor.constraint(equalTo: bottomBar.topAnchor, constant: 10),
            barStack.bottomAnchor.constraint(equalTo: bottomBar.safeAreaLayoutGuide.bottomAnchor, constant: -8)
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(onSurfaceTap(_:)))
        tap.numberOfTapsRequired = 1
        tap.cancelsTouchesInView = false
        view.addGestureRecognizer(tap)
    }

    // MARK: - 播放

    private func loadCurrent(resumeAt: Double) {
        guard let u = URL(string: url), !url.isEmpty else {
            showError("播放地址无效")
            return
        }
        superseding = true
        ended = false
        paused = false
        duration = 0
        pendingSeek = resumeAt
        cancelAutoNext()
        hideError()
        showLoading("正在加载…")

        if let old = player {
            old.delegate = nil
            old.stop()
        }
        let p = VLCMediaPlayer()
        p.delegate = self
        p.drawable = videoView
        let m = VLCMedia(url: u)
        m.addOption(":http-user-agent=LinkPlay-iOS/1.0.1")
        m.addOption(":network-caching=1500")
        p.media = m
        player = p
        p.play()
        updatePlayButton()
    }

    private func teardown() {
        ttlTimer?.invalidate()
        ttlTimer = nil
        hideTimer?.invalidate()
        hideTimer = nil
        cancelAutoNext()
        if let p = player {
            p.delegate = nil
            p.stop()
            player = nil
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - VLC delegate

    func mediaPlayerStateChanged(_ aNotification: Notification!) {
        guard let p = player else { return }
        switch p.state {
        case .opening, .buffering:
            if !p.isPlaying { showLoading("正在缓冲…") }
        case .playing:
            if superseding {
                superseding = false
                updateDuration()
                if pendingSeek > 3, duration > 0 {
                    p.position = Float(min(0.98, pendingSeek / duration))
                }
                pendingSeek = 0
            }
            hideLoading()
            hideError()
            paused = false
            ended = false
            p.rate = speeds[speedIdx]
            updatePlayButton()
        case .paused:
            paused = true
            hideLoading()
            updatePlayButton()
        case .stopped:
            updatePlayButton()
        case .ended:
            handleEnded()
        case .error:
            handleFailure()
        default:
            break
        }
    }

    func mediaPlayerTimeChanged(_ aNotification: Notification!) {
        guard let p = player, !isSeeking else { return }
        let cur = Double(p.time?.intValue ?? 0) / 1000.0
        if cur > 0 { lastPos = cur }
        if duration <= 0 { updateDuration() }
        if duration > 0 {
            slider.value = Float(min(1, max(0, cur / duration)))
            timeLabel.text = "\(Fmt.hms(Int(cur))) / \(Fmt.hms(Int(duration)))"
        } else {
            slider.value = p.position
            timeLabel.text = Fmt.hms(Int(cur))
        }
        if !loadingBox.isHidden && p.isPlaying { hideLoading() }
    }

    private func updateDuration() {
        guard let p = player else { return }
        if let len = p.media?.length {
            let ms = len.intValue
            if ms > 0 { duration = Double(ms) / 1000.0 }
        }
    }

    // MARK: - 结束 / 失败 / 自动连播

    private func handleEnded() {
        guard !superseding else { return }
        ended = true
        paused = true
        hideLoading()
        playButton.setTitle("重播", for: .normal)
        slider.value = 1
        if duration > 0 {
            timeLabel.text = "\(Fmt.hms(Int(duration))) / \(Fmt.hms(Int(duration)))"
        }
        if let nx = nextIndex(1) {
            tip("本集播完，3 秒后自动播放下一个（点「重播」取消）", color: Theme.accent)
            cancelAutoNext()
            let item = DispatchWorkItem { [weak self] in
                guard let self = self, self.ended, self.navigationController != nil else { return }
                self.switchTo(nx)
            }
            autoNextItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: item)
        } else {
            tip("播放结束 · 点「重播」从头看", color: Theme.accent)
        }
    }

    private func handleFailure() {
        guard !superseding else { return }
        hideLoading()
        if renewing { return }
        let pos = lastPos > 3 ? lastPos : 0
        if ttlLeft <= 0 && !magnet.isEmpty && curIndex >= 0 {
            renewAndResume(at: pos)
            return
        }
        showError("播放中断\n\n可能原因：直链已过期、片源连接超时、该集云端未缓存。\n点「重试」会重新签发当前集；也可以点底部「选集」换一集。")
    }

    private func cancelAutoNext() {
        autoNextItem?.cancel()
        autoNextItem = nil
    }

    // MARK: - 控制

    private func updatePlayButton() {
        if ended {
            playButton.setTitle("重播", for: .normal)
        } else if paused {
            playButton.setTitle("播放", for: .normal)
        } else {
            playButton.setTitle("暂停", for: .normal)
        }
    }

    @objc private func togglePlay() {
        guard let p = player else {
            loadCurrent(resumeAt: lastPos)
            return
        }
        cancelAutoNext()
        if ended {
            ended = false
            loadCurrent(resumeAt: 0)
            scheduleHideControls()
            return
        }
        switch p.state {
        case .playing:
            p.pause()
            paused = true
        case .paused, .opening, .buffering:
            p.play()
            paused = false
        case .error, .ended:
            loadCurrent(resumeAt: lastPos)
        case .stopped:
            loadCurrent(resumeAt: lastPos)
        default:
            p.play()
        }
        updatePlayButton()
        scheduleHideControls()
    }

    @objc private func prevTapped() {
        if let idx = nextIndex(-1) { switchTo(idx) } else { tip("已经是第一个视频", color: Theme.err) }
    }

    @objc private func nextTapped() {
        if let idx = nextIndex(1) { switchTo(idx) } else { tip("已经是最后一个视频", color: Theme.err) }
    }

    @objc private func back10Tapped() { seek(by: -10) }
    @objc private func fwd10Tapped() { seek(by: 10) }

    private func seek(by delta: Double) {
        guard let p = player, duration > 0 else { return }
        let cur = Double(p.time?.intValue ?? 0) / 1000.0
        let target = max(0, min(duration - 1, cur + delta))
        p.position = Float(target / duration)
        lastPos = target
        isSeeking = false
        slider.value = Float(target / duration)
        timeLabel.text = "\(Fmt.hms(Int(target))) / \(Fmt.hms(Int(duration)))"
        scheduleHideControls()
    }

    @objc private func sliderDown() {
        isSeeking = true
        hideTimer?.invalidate()
    }

    @objc private func sliderChanged() {
        guard duration > 0 else { return }
        let t = Double(slider.value) * duration
        timeLabel.text = "\(Fmt.hms(Int(t))) / \(Fmt.hms(Int(duration)))"
        if let p = player, p.state == .playing {
            p.position = slider.value
        }
    }

    @objc private func sliderEnd() {
        guard let p = player, duration > 0 else {
            isSeeking = false
            scheduleHideControls()
            return
        }
        let t = Double(slider.value) * duration
        if ended {
            ended = false
            loadCurrent(resumeAt: t)
        } else {
            p.position = slider.value
            lastPos = t
            if p.state == .paused { p.play() }
        }
        isSeeking = false
        scheduleHideControls()
    }

    @objc private func cycleSpeed() {
        speedIdx = (speedIdx + 1) % speeds.count
        player?.rate = speeds[speedIdx]
        speedButton.setTitle("倍速 \(speedNames[speedIdx])x", for: .normal)
        tip("倍速 \(speedNames[speedIdx])x", color: Theme.accent)
        scheduleHideControls()
    }

    @objc private func openEpisodes(_ sender: UIButton) {
        guard !files.isEmpty else {
            tip("列表里没有可切换的视频", color: Theme.err)
            scheduleHideControls()
            return
        }
        cancelHideControlsForMenu()
        let sheet = UIAlertController(title: "选择剧集（共 \(files.count) 集）", message: nil, preferredStyle: .actionSheet)
        let shown = files.prefix(120)
        for f in shown {
            let idx = f.lp_int("i")
            let nm = f.lp_string("n").isEmpty ? "文件 #\(idx)" : f.lp_string("n")
            let bad = f.lp_bool("b")
            let mark = idx == curIndex ? "▶ " : ""
            let tag = bad ? "（暂无缓存）" : ""
            let title = "\(mark)\(nm)\(tag)"
            sheet.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
                self?.pickEpisode(idx)
            })
        }
        if files.count > shown.count {
            sheet.addAction(UIAlertAction(title: "还有 \(files.count - shown.count) 集未列出…", style: .default, handler: nil))
        }
        sheet.addAction(UIAlertAction(title: "取消", style: .cancel) { [weak self] _ in
            self?.scheduleHideControls()
        })
        if let pop = sheet.popoverPresentationController {
            pop.sourceView = sender
            pop.sourceRect = sender.bounds
        }
        present(sheet, animated: true)
    }

    private func cancelHideControlsForMenu() {
        hideTimer?.invalidate()
        hideTimer = nil
        if controlsHidden { showControls() }
    }

    private func pickEpisode(_ idx: Int) {
        if idx == curIndex {
            tip("正在播放这一集", color: Theme.dim)
            scheduleHideControls()
            return
        }
        switchTo(idx)
    }

    // MARK: - 换集 / 续签

    private func nameOf(_ idx: Int) -> String {
        if let f = files.first(where: { $0.lp_int("i") == idx }) {
            let n = f.lp_string("n")
            if !n.isEmpty { return n }
        }
        return "文件 #\(idx)"
    }

    private func markBad(_ idx: Int) {
        for i in 0..<files.count where files[i].lp_int("i") == idx {
            files[i]["b"] = true
        }
    }

    private func clearBad(_ idx: Int) {
        for i in 0..<files.count where files[i].lp_int("i") == idx {
            files[i]["b"] = false
        }
    }

    private func nextIndex(_ delta: Int) -> Int? {
        guard !files.isEmpty else { return nil }
        let ids = files.map { $0.lp_int("i") }
        var pos = ids.firstIndex(of: curIndex)
        if pos == nil {
            pos = delta > 0 ? -1 : ids.count
        }
        var i = (pos ?? 0) + delta
        while i >= 0 && i < ids.count {
            let idx = ids[i]
            if idx != curIndex, !(files[i].lp_bool("b")) { return idx }
            i += delta
        }
        return nil
    }

    private func switchTo(_ idx: Int) {
        if busySwitch {
            tip("上一集还在签发中，稍等", color: Theme.warn)
            scheduleHideControls()
            return
        }
        guard !magnet.isEmpty else {
            tip("没有磁力信息，无法切集，请返回列表重选", color: Theme.err)
            scheduleHideControls()
            return
        }
        busySwitch = true
        cancelAutoNext()
        let nm = nameOf(idx)
        let short = String(nm.prefix(40))
        tip("正在签发「\(short)」…（冷签约 2–5 秒）", color: Theme.dim)
        API.shared.post("/api/v1/parse", body: ["magnet": magnet, "file_index": idx], timeout: API.TIMEOUT_SLOW) { [weak self] r in
            guard let self = self else { return }
            self.busySwitch = false
            if self.isMovingFromParent || self.navigationController == nil { return }
            switch r {
            case let .ok(d):
                let u = d?.lp_string("direct") ?? ""
                guard !u.isEmpty else {
                    self.tip("上游没有给出可用直链，稍后重试", color: Theme.err)
                    return
                }
                self.url = u
                let dn = d?.lp_string("name") ?? ""
                self.name = dn.isEmpty ? nm : dn
                self.titleLabel.text = self.name
                self.fileSize = d?.lp_int64("size", self.fileSize) ?? self.fileSize
                self.ttlLeft = d?.lp_int("ttl", 0) ?? 0
                self.curIndex = d?.lp_int("file_index", idx) ?? idx
                self.clearBad(self.curIndex)
                self.lastPos = 0
                self.slider.value = 0
                self.timeLabel.text = "00:00 / --:--"
                self.updateTTLLabel()
                self.loadCurrent(resumeAt: 0)
                self.startTTLTimerIfNeeded()
                self.tip("已切换：\(String(self.name.prefix(40)))", color: Theme.accent)
                self.scheduleHideControls()
            case let .err(code, status, msg, _):
                if code == API.CODE_NO_CACHE {
                    self.markBad(idx)
                    self.tip("云端暂无缓存：这集还没人下过，先在列表里选其它集", color: Theme.err)
                } else if code == API.CODE_NEED_LOGIN || status == 401 {
                    self.tip("登录已过期，请返回重新登录", color: Theme.err)
                } else {
                    self.tip("签发失败：\(msg)", color: Theme.err)
                }
                self.scheduleHideControls()
            }
        }
    }

    @objc private func renewTapped() {
        let pos = lastPos > 3 ? lastPos : 0
        if ended || player?.state == .ended { loadCurrent(resumeAt: 0); return }
        renewAndResume(at: pos)
    }

    @objc private func retryTapped() {
        let pos = lastPos > 3 ? lastPos : 0
        if ttlLeft <= 0 && !magnet.isEmpty {
            renewAndResume(at: pos)
        } else {
            loadCurrent(resumeAt: pos)
        }
    }

    private func renewAndResume(at pos: Double) {
        guard !renewing else { return }
        guard !magnet.isEmpty else {
            showError("没有磁力信息，无法续签。\n请返回列表重新解析。")
            return
        }
        renewing = true
        hideError()
        tip("正在续签并回到 \(Fmt.hms(Int(pos)))…", color: Theme.warn)
        API.shared.post("/api/v1/parse", body: ["magnet": magnet, "file_index": curIndex], timeout: API.TIMEOUT_SLOW) { [weak self] r in
            guard let self = self else { return }
            self.renewing = false
            if self.isMovingFromParent || self.navigationController == nil { return }
            switch r {
            case let .ok(d):
                let u = d?.lp_string("direct") ?? ""
                guard !u.isEmpty else {
                    self.showError("直链已过期，续签没拿到新链接。\n返回重新解析，或点「选集」换一集。")
                    return
                }
                self.url = u
                let dn = d?.lp_string("name") ?? ""
                if !dn.isEmpty { self.name = dn; self.titleLabel.text = dn }
                self.ttlLeft = d?.lp_int("ttl", 0) ?? 0
                self.curIndex = d?.lp_int("file_index", self.curIndex) ?? self.curIndex
                self.clearBad(self.curIndex)
                self.updateTTLLabel()
                self.loadCurrent(resumeAt: pos > 3 ? pos : 0)
                self.startTTLTimerIfNeeded()
                self.tip("已续签，回到 \(Fmt.hms(Int(pos)))", color: Theme.accent)
                self.scheduleHideControls()
            case let .err(code, _, msg, _):
                if code == API.CODE_NO_CACHE {
                    self.markBad(self.curIndex)
                    self.showError("直链已过期，续签失败：云端暂无缓存。\n点「选集」换一集，或返回重新解析。")
                } else {
                    self.showError("直链已过期，续签失败：\(msg)\n返回重新解析，或点「选集」换一集。")
                }
            }
        }
    }

    private func startTTLTimerIfNeeded() {
        if ttlTimer == nil {
            ttlTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                self?.tickTTL()
            }
        }
    }

    private func tickTTL() {
        if ttlLeft > 0 { ttlLeft -= 1 }
        updateTTLLabel()
    }

    private func updateTTLLabel() {
        if ttlLeft <= 0 {
            ttlLabel.text = "直链已过期 · 点此续签"
            ttlLabel.textColor = Theme.err
        } else {
            ttlLabel.text = "直链剩余 \(Fmt.hms(ttlLeft)) · 点此续签"
            ttlLabel.textColor = ttlLeft < 120 ? Theme.warn : UIColor.white.withAlphaComponent(0.85)
        }
    }

    // MARK: - 提示 / 加载 / 错误

    private func tip(_ msg: String, color: UIColor) {
        tipLabel.text = msg
        tipLabel.textColor = color == Theme.accent ? UIColor(red: 0.56, green: 0.78, blue: 1.0, alpha: 1) : color
        tipLabel.isHidden = false
        tipLabel.layer.removeAllAnimations()
    }

    private func showLoading(_ text: String) {
        loadingLabel.text = text
        loadingBox.isHidden = false
        spinner.startAnimating()
    }

    private func hideLoading() {
        loadingBox.isHidden = true
        spinner.stopAnimating()
    }

    private func showError(_ msg: String) {
        errorLabel.text = msg
        errorBox.isHidden = false
        hideLoading()
        setControlsHidden(false)
        hideTimer?.invalidate()
    }

    private func hideError() {
        errorBox.isHidden = true
    }

    // MARK: - 控制栏显隐

    @objc private func onSurfaceTap(_ g: UITapGestureRecognizer) {
        let pt = g.location(in: view)
        if !controlsHidden {
            if topBar.frame.contains(pt) || bottomBar.frame.contains(pt) {
                scheduleHideControls()
                return
            }
        }
        setControlsHidden(!controlsHidden)
        if controlsHidden {
            hideTimer?.invalidate()
        } else {
            scheduleHideControls()
        }
    }

    private func setControlsHidden(_ hidden: Bool) {
        controlsHidden = hidden
        topBar.isHidden = hidden
        bottomBar.isHidden = hidden
    }

    private func showControls() {
        setControlsHidden(false)
    }

    private func scheduleHideControls() {
        hideTimer?.invalidate()
        hideTimer = nil
        guard errorBox.isHidden else { return }
        hideTimer = Timer.scheduledTimer(withTimeInterval: 3.5, repeats: false) { [weak self] _ in
            guard let self = self, self.errorBox.isHidden, self.presentedViewController == nil else { return }
            if self.player?.state == .playing || self.player?.state == .paused {
                self.setControlsHidden(true)
            }
        }
    }

    @objc private func close() {
        cancelAutoNext()
        teardown()
        navigationController?.popViewController(animated: true)
    }
}
