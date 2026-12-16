import UIKit
import AVFoundation
import MobileVLCKit

final class PlayerViewController: UIViewController, VLCMediaPlayerDelegate {

    private var url = ""
    private var name = ""
    private var fileSize: Int64 = 0
    private var ttlLeft = 0
    private var magnet = ""
    private var currentIndex = -1
    private var files: [JSONObject] = []
    private var player: VLCMediaPlayer?
    private var ttlTimer: Timer?
    private var hideTimer: Timer?
    private var isSeeking = false
    private var busySwitch = false
    private var speedIdx = 0
    private let speeds: [Float] = [1.0, 1.25, 1.5, 2.0, 0.75]

    private let videoView = UIView()
    private let topBar = UIView()
    private let backButton = UIButton(type: .system)
    private let titleLabel = UILabel()
    private let ttlLabel = UILabel()
    private let bottomBar = UIView()
    private let playButton = UIButton(type: .system)
    private let prevButton = UIButton(type: .system)
    private let nextButton = UIButton(type: .system)
    private let slider = UISlider()
    private let timeLabel = UILabel()
    private let speedButton = UIButton(type: .system)
    private let errorLabel = UILabel()
    private var controlsHidden = false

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
        self.currentIndex = index
        self.files = files
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        buildUI()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
        startPlayback()

        ttlTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tickTTL()
        }
        scheduleHideControls()
    }

    override var prefersStatusBarHidden: Bool { true }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    deinit {
        ttlTimer?.invalidate()
        hideTimer?.invalidate()
        player?.stop()
        player = nil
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

        topBar.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        topBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(topBar)
        NSLayoutConstraint.activate([
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            topBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topBar.heightAnchor.constraint(equalToConstant: 92)
        ])

        backButton.setTitle("‹ 返回", for: .normal)
        backButton.titleLabel?.font = Theme.font(16, bold: true)
        backButton.setTitleColor(.white, for: .normal)
        backButton.addTarget(self, action: #selector(close), for: .touchUpInside)

        titleLabel.text = name
        titleLabel.textColor = .white
        titleLabel.font = Theme.font(14, bold: true)
        titleLabel.numberOfLines = 1

        ttlLabel.text = "直链剩余 \(Fmt.hms(ttlLeft))"
        ttlLabel.textColor = UIColor.white.withAlphaComponent(0.8)
        ttlLabel.font = Theme.font(11)
        ttlLabel.isUserInteractionEnabled = true
        ttlLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(renew)))

        let topStack = UIStackView(arrangedSubviews: [backButton, titleLabel, ttlLabel])
        topStack.axis = .vertical
        topStack.spacing = 4
        topStack.translatesAutoresizingMaskIntoConstraints = false
        topBar.addSubview(topStack)
        NSLayoutConstraint.activate([
            topStack.leadingAnchor.constraint(equalTo: topBar.leadingAnchor, constant: 16),
            topStack.trailingAnchor.constraint(equalTo: topBar.trailingAnchor, constant: -16),
            topStack.topAnchor.constraint(equalTo: topBar.topAnchor, constant: 6),
            topStack.bottomAnchor.constraint(equalTo: topBar.bottomAnchor, constant: -8)
        ])

        bottomBar.backgroundColor = UIColor.black.withAlphaComponent(0.55)
        bottomBar.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(bottomBar)
        NSLayoutConstraint.activate([
            bottomBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            bottomBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            bottomBar.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            bottomBar.heightAnchor.constraint(equalToConstant: 150)
        ])

        playButton.setTitle("暂停", for: .normal)
        playButton.titleLabel?.font = Theme.font(14, bold: true)
        playButton.setTitleColor(.white, for: .normal)
        playButton.addTarget(self, action: #selector(togglePlay), for: .touchUpInside)

        prevButton.setTitle("‹ 上一个", for: .normal)
        nextButton.setTitle("下一个 ›", for: .normal)
        speedButton.setTitle("倍速 1.0x", for: .normal)
        for b in [prevButton, nextButton, speedButton] {
            b.titleLabel?.font = Theme.font(13)
            b.setTitleColor(.white, for: .normal)
        }
        prevButton.addTarget(self, action: #selector(step(_:)), for: .touchUpInside)
        nextButton.addTarget(self, action: #selector(step(_:)), for: .touchUpInside)
        speedButton.addTarget(self, action: #selector(cycleSpeed), for: .touchUpInside)
        prevButton.tag = -1
        nextButton.tag = 1

        slider.minimumValue = 0
        slider.maximumValue = 1
        slider.value = 0
        slider.tintColor = Theme.accent
        slider.addTarget(self, action: #selector(seekBegin), for: .touchDown)
        slider.addTarget(self, action: #selector(seekChanged), for: .valueChanged)
        slider.addTarget(self, action: #selector(seekEnd), for: .touchUpInside)

        timeLabel.text = "00:00"
        timeLabel.textColor = UIColor.white.withAlphaComponent(0.85)
        timeLabel.font = Theme.font(11)

        let row1 = UIStackView(arrangedSubviews: [prevButton, playButton, nextButton, speedButton])
        row1.axis = .horizontal
        row1.distribution = .equalSpacing
        let row2 = UIStackView(arrangedSubviews: [slider, timeLabel])
        row2.axis = .vertical
        row2.spacing = 6
        let stack = UIStackView(arrangedSubviews: [row1, row2])
        stack.axis = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        bottomBar.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: bottomBar.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: bottomBar.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: bottomBar.topAnchor, constant: 14),
            stack.bottomAnchor.constraint(equalTo: bottomBar.bottomAnchor, constant: -14)
        ])

        errorLabel.textColor = UIColor.white.withAlphaComponent(0.9)
        errorLabel.font = Theme.font(13)
        errorLabel.numberOfLines = 0
        errorLabel.textAlignment = .center
        errorLabel.isHidden = true
        errorLabel.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(errorLabel)
        NSLayoutConstraint.activate([
            errorLabel.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            errorLabel.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
            errorLabel.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])

        let tap = UITapGestureRecognizer(target: self, action: #selector(onSurfaceTap))
        tap.numberOfTapsRequired = 1
        view.addGestureRecognizer(tap)
    }

    // MARK: - 播放

    private func startPlayback() {
        guard let u = URL(string: url) else {
            showError("播放地址无效")
            return
        }
        player?.stop()
        let p = VLCMediaPlayer()
        p.delegate = self
        p.drawable = videoView
        let m = VLCMedia(url: u)
        m.addOption(":http-user-agent=LinkPlay-iOS/1.0")
        m.addOption(":network-caching=1500")
        p.media = m
        player = p
        errorLabel.isHidden = true
        p.play()
        playButton.setTitle("暂停", for: .normal)
        titleLabel.text = name
    }

    func mediaPlayerStateChanged(_ aNotification: Notification!) {
        guard let p = player else { return }
        switch p.state {
        case .playing:
            playButton.setTitle("暂停", for: .normal)
            errorLabel.isHidden = true
        case .paused, .stopped:
            playButton.setTitle("播放", for: .normal)
        case .ended:
            playButton.setTitle("重播", for: .normal)
        case .error:
            showError("播放出错，可能是直链已过期或地址被拒；可点右上角「直链剩余」续签")
        default:
            break
        }
    }

    func mediaPlayerTimeChanged(_ aNotification: Notification!) {
        guard let p = player, !isSeeking else { return }
        slider.value = p.position
        timeLabel.text = p.time.stringValue
    }

    @objc private func togglePlay() {
        guard let p = player else { return }
        if p.state == .playing { p.pause() } else { p.play() }
        scheduleHideControls()
    }

    @objc private func seekBegin() { isSeeking = true }

    @objc private func seekChanged() {
        guard let p = player else { return }
        timeLabel.text = "\(Int(slider.value * 100))%"
        p.position = slider.value
    }

    @objc private func seekEnd() {
        isSeeking = false
        scheduleHideControls()
    }

    @objc private func cycleSpeed() {
        guard let p = player else { return }
        speedIdx = (speedIdx + 1) % speeds.count
        p.rate = speeds[speedIdx]
        speedButton.setTitle(String(format: "倍速 %.2gx", speeds[speedIdx]), for: .normal)
    }

    @objc private func close() {
        player?.stop()
        navigationController?.popViewController(animated: true)
    }

    @objc private func onSurfaceTap() {
        controlsHidden.toggle()
        topBar.isHidden = controlsHidden
        bottomBar.isHidden = controlsHidden
        if !controlsHidden { scheduleHideControls() }
    }

    private func scheduleHideControls() {
        hideTimer?.invalidate()
        hideTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.controlsHidden = true
            self.topBar.isHidden = true
            self.bottomBar.isHidden = true
        }
    }

    private func showError(_ msg: String) {
        errorLabel.text = msg
        errorLabel.isHidden = false
    }

    // MARK: - 有效期与换集

    private func tickTTL() {
        if ttlLeft > 0 {
            ttlLeft -= 1
            ttlLabel.text = "直链剩余 \(Fmt.hms(ttlLeft))"
            if ttlLeft == 0 { ttlLabel.text = "直链已过期 · 点此续签" }
        }
    }

    @objc private func renew() { reparse(index: currentIndex) }

    @objc private func step(_ sender: UIButton) {
        let delta = sender.tag
        let ids = files.map { $0.lp_int("i") }
        guard !ids.isEmpty else { UIH.toast("没有可切换的剧集"); return }
        let cur = ids.firstIndex(of: currentIndex) ?? 0
        let next = cur + delta
        guard ids.indices.contains(next) else {
            UIH.toast(delta > 0 ? "已经是最后一集" : "已经是第一集")
            return
        }
        reparse(index: ids[next])
    }

    private func reparse(index: Int) {
        guard !busySwitch else { return }
        guard !magnet.isEmpty else { UIH.toast("没有磁力信息，无法续签"); return }
        busySwitch = true
        ttlLabel.text = "正在续签…"
        let body: JSONObject = ["magnet": magnet, "file_index": index]
        API.shared.post("/api/v1/parse", body: body, timeout: 70) { [weak self] r in
            guard let self = self else { return }
            self.busySwitch = false
            guard case let .ok(d) = r, let d = d else {
                self.ttlLabel.text = "续签失败：\(r.message)"
                UIH.toast("续签失败：\(r.message)")
                return
            }
            let u = d.lp_string("direct")
            guard !u.isEmpty else { UIH.toast("服务端没有返回播放地址"); return }
            self.url = u
            self.name = d.lp_string("name").isEmpty ? self.name : d.lp_string("name")
            self.currentIndex = d.lp_int("file_index", index)
            self.ttlLeft = d.lp_int("ttl", 0)
            self.ttlLabel.text = "直链剩余 \(Fmt.hms(self.ttlLeft))"
            self.startPlayback()
        }
    }
}
