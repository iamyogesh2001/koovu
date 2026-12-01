import UIKit

final class KeyboardViewController: UIInputViewController {
    private let board = UIView()
    private let topBar = UIStackView()
    private let keys = UIStackView()
    private let micButton = UIButton(type: .system)
    private let statusLabel = UILabel()
    private let checkButton = UIButton(type: .system)
    private let undoButton = UIButton(type: .system)
    private var shifted = false
    private var capsLock = false
    private var numbers = false
    private var lastShiftTap: Date?
    private var deleteTimer: Timer?
    private var heartbeat: Timer?
    private var poll: Timer?
    private var lastInserted = 0

    private let letters: [[String]] = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l"],
        ["z", "x", "c", "v", "b", "n", "m"],
    ]

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = boardColor
        buildChrome()
        renderKeys()
        let height = view.heightAnchor.constraint(equalToConstant: 292)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        DarwinRelay.shared.handler = { [weak self] _ in
            self?.refreshChrome()
            self?.insertPending()
        }
        DarwinRelay.shared.start(names: [KoovuBus.ready])
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let store = KoovuBus.defaults
        store?.set(true, forKey: KoovuBus.Key.keyboardSeen)
        store?.set(hasFullAccess, forKey: KoovuBus.Key.fullAccess)
        KoovuBus.post(KoovuBus.visible)
        refreshChrome()
        insertPending()
        heartbeat?.invalidate()
        heartbeat = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { [weak self] _ in
            guard let self else { return }
            if KoovuBus.phase() == KoovuBus.Phase.recording || KoovuBus.phase() == KoovuBus.Phase.processing {
                KoovuBus.post(KoovuBus.visible)
            }
            self.refreshChrome()
            self.insertPending()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        heartbeat?.invalidate()
        deleteTimer?.invalidate()
        if KoovuBus.phase() == KoovuBus.Phase.recording && !KoovuBus.handoffIsLive() {
            KoovuBus.post(KoovuBus.stop)
        }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        renderKeys()
    }

    private func buildChrome() {
        board.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(board)
        NSLayoutConstraint.activate([
            board.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            board.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            board.topAnchor.constraint(equalTo: view.topAnchor),
            board.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])

        topBar.axis = .horizontal
        topBar.alignment = .center
        topBar.spacing = 8
        topBar.translatesAutoresizingMaskIntoConstraints = false
        board.addSubview(topBar)

        configure(micButton, system: "mic.fill", action: #selector(micTapped), width: 72)
        micButton.backgroundColor = .label
        micButton.tintColor = boardColor
        micButton.layer.cornerRadius = 16

        statusLabel.font = .systemFont(ofSize: 13, weight: .medium)
        statusLabel.textColor = .secondaryLabel
        statusLabel.setContentHuggingPriority(.defaultLow, for: .horizontal)

        configure(undoButton, system: "arrow.uturn.backward", action: #selector(undoTapped))
        configure(checkButton, system: "checkmark", action: #selector(checkTapped))
        checkButton.backgroundColor = .label
        checkButton.tintColor = boardColor
        checkButton.layer.cornerRadius = 16
        checkButton.isHidden = true

        let dismiss = UIButton(type: .system)
        configure(dismiss, system: "keyboard.chevron.compact.down", action: #selector(dismissTapped))

        topBar.addArrangedSubview(micButton)
        topBar.addArrangedSubview(statusLabel)
        topBar.addArrangedSubview(undoButton)
        topBar.addArrangedSubview(checkButton)
        topBar.addArrangedSubview(dismiss)

        keys.axis = .vertical
        keys.spacing = 8
        keys.translatesAutoresizingMaskIntoConstraints = false
        board.addSubview(keys)
        NSLayoutConstraint.activate([
            topBar.leadingAnchor.constraint(equalTo: board.leadingAnchor, constant: 8),
            topBar.trailingAnchor.constraint(equalTo: board.trailingAnchor, constant: -8),
            topBar.topAnchor.constraint(equalTo: board.topAnchor, constant: 6),
            topBar.heightAnchor.constraint(equalToConstant: 40),
            keys.leadingAnchor.constraint(equalTo: board.leadingAnchor, constant: 4),
            keys.trailingAnchor.constraint(equalTo: board.trailingAnchor, constant: -4),
            keys.topAnchor.constraint(equalTo: topBar.bottomAnchor, constant: 8),
            keys.bottomAnchor.constraint(equalTo: board.bottomAnchor, constant: -6),
        ])
        refreshChrome()
    }

    private func renderKeys() {
        keys.arrangedSubviews.forEach { $0.removeFromSuperview() }
        if numbers {
            addRow(["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"])
            addRow(["-", "/", ":", ";", "(", ")", "$", "&", "@", "\""])
            let symbol = row()
            symbol.addArrangedSubview(systemKey("ABC", width: 64, action: #selector(toggleNumbers)))
            for title in [".", ",", "?", "!", "'"] { symbol.addArrangedSubview(textKey(title)) }
            symbol.addArrangedSubview(systemKey("⌫", width: 52, action: #selector(deleteTapped), hold: true))
            keys.addArrangedSubview(symbol)
        } else {
            for (index, line) in letters.enumerated() {
                if index == 2 {
                    let shiftRow = row()
                    shiftRow.addArrangedSubview(systemKey(capsLock ? "⇪" : "⇧", width: 44, action: #selector(shiftTapped)))
                    for title in line { shiftRow.addArrangedSubview(textKey(display(title))) }
                    shiftRow.addArrangedSubview(systemKey("⌫", width: 44, action: #selector(deleteTapped), hold: true))
                    keys.addArrangedSubview(shiftRow)
                } else {
                    let lineRow = row()
                    if index == 1 { lineRow.layoutMargins = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 16); lineRow.isLayoutMarginsRelativeArrangement = true }
                    for title in line { lineRow.addArrangedSubview(textKey(display(title))) }
                    keys.addArrangedSubview(lineRow)
                }
            }
        }
        let bottom = row()
        bottom.addArrangedSubview(systemKey(numbers ? "ABC" : "123", width: 52, action: #selector(toggleNumbers)))
        bottom.addArrangedSubview(systemKey("🌐", width: 44, action: #selector(globeTapped)))
        let space = textKey("space")
        space.accessibilityLabel = "space"
        bottom.addArrangedSubview(space)
        bottom.addArrangedSubview(systemKey("return", width: 78, action: #selector(returnTapped)))
        keys.addArrangedSubview(bottom)
    }

    private func row() -> UIStackView {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 6
        stack.distribution = .fill
        return stack
    }

    private func addRow(_ titles: [String]) {
        let stack = row()
        titles.forEach { stack.addArrangedSubview(textKey($0)) }
        keys.addArrangedSubview(stack)
    }

    private func textKey(_ title: String) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title == "space" ? "space" : title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: title == "space" ? 15 : 20, weight: .regular)
        button.setTitleColor(.label, for: .normal)
        button.backgroundColor = keyColor
        button.layer.cornerRadius = 6
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        button.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            if title == "space" { self.textDocumentProxy.insertText(" ") }
            else { self.textDocumentProxy.insertText(title) }
            if self.shifted && !self.capsLock {
                self.shifted = false
                self.renderKeys()
            }
        }, for: .touchUpInside)
        return button
    }

    private func systemKey(_ title: String, width: CGFloat, action: Selector, hold: Bool = false) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        button.setTitleColor(.label, for: .normal)
        button.backgroundColor = systemKeyColor
        button.layer.cornerRadius = 6
        button.widthAnchor.constraint(equalToConstant: width).isActive = true
        button.heightAnchor.constraint(equalToConstant: 44).isActive = true
        button.setContentHuggingPriority(.required, for: .horizontal)
        if hold {
            button.addTarget(self, action: #selector(deleteDown), for: .touchDown)
            button.addTarget(self, action: #selector(deleteUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        } else {
            button.addTarget(self, action: action, for: .touchUpInside)
        }
        return button
    }

    private func configure(_ button: UIButton, system: String, action: Selector, width: CGFloat = 36) {
        button.setImage(UIImage(systemName: system), for: .normal)
        button.tintColor = .label
        button.addTarget(self, action: action, for: .touchUpInside)
        button.widthAnchor.constraint(equalToConstant: width).isActive = true
        button.heightAnchor.constraint(equalToConstant: 36).isActive = true
    }

    private func display(_ letter: String) -> String {
        (shifted || capsLock) ? letter.uppercased() : letter
    }

    private func refreshChrome() {
        let phase = KoovuBus.phase()
        let style = KoovuBus.defaults?.string(forKey: KoovuBus.Key.outputStyle) ?? "auto"
        switch phase {
        case KoovuBus.Phase.recording:
            statusLabel.text = "Listening"
            checkButton.isHidden = false
            micButton.isHidden = true
        case KoovuBus.Phase.processing:
            statusLabel.text = "Writing"
            checkButton.isHidden = true
            micButton.isHidden = true
        case KoovuBus.Phase.starting:
            statusLabel.text = "Starting"
            checkButton.isHidden = true
            micButton.isHidden = false
        case KoovuBus.Phase.error:
            statusLabel.text = KoovuBus.defaults?.string(forKey: KoovuBus.Key.status) ?? "Try again"
            checkButton.isHidden = true
            micButton.isHidden = false
        default:
            statusLabel.text = style == "tanglish" ? "Tanglish" : "Koovu"
            checkButton.isHidden = true
            micButton.isHidden = false
        }
        undoButton.isHidden = lastInserted == 0
        if !hasFullAccess && phase == KoovuBus.Phase.idle {
            statusLabel.text = "Allow Full Access"
        }
    }

    @objc private func micTapped() {
        guard hasFullAccess else {
            statusLabel.text = "Allow Full Access"
            return
        }
        if KoovuBus.phase() == KoovuBus.Phase.recording {
            KoovuBus.post(KoovuBus.stop)
            return
        }
        KoovuBus.beginHandoff()
        guard let url = URL(string: "koovu://record") else { return }
        openHost(url)
        refreshChrome()
    }

    @objc private func checkTapped() { KoovuBus.post(KoovuBus.stop) }
    @objc private func dismissTapped() { dismissKeyboard() }
    @objc private func globeTapped() {
        if KoovuBus.phase() == KoovuBus.Phase.recording { KoovuBus.post(KoovuBus.stop) }
        advanceToNextInputMode()
    }
    @objc private func returnTapped() { textDocumentProxy.insertText("\n") }
    @objc private func toggleNumbers() { numbers.toggle(); renderKeys() }

    @objc private func shiftTapped() {
        let now = Date()
        if let lastShiftTap, now.timeIntervalSince(lastShiftTap) < 0.35 {
            capsLock.toggle()
            shifted = capsLock
        } else {
            capsLock = false
            shifted.toggle()
        }
        lastShiftTap = now
        renderKeys()
    }

    @objc private func deleteTapped() { textDocumentProxy.deleteBackward() }
    @objc private func deleteDown() {
        textDocumentProxy.deleteBackward()
        deleteTimer?.invalidate()
        deleteTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            self?.textDocumentProxy.deleteBackward()
        }
    }
    @objc private func undoTapped() {
        guard lastInserted > 0 else { return }
        for _ in 0..<lastInserted { textDocumentProxy.deleteBackward() }
        lastInserted = 0
        refreshChrome()
    }
    @objc private func deleteUp() { deleteTimer?.invalidate() }

    private func insertPending() {
        guard let text = KoovuBus.defaults?.string(forKey: KoovuBus.Key.pendingText), !text.isEmpty else { return }
        textDocumentProxy.insertText(text)
        lastInserted = text.count
        KoovuBus.defaults?.removeObject(forKey: KoovuBus.Key.pendingText)
        refreshChrome()
    }

    private func openHost(_ url: URL) {
        var responder: UIResponder? = self
        let selector = NSSelectorFromString("openURL:")
        while let next = responder {
            if next.responds(to: selector) {
                _ = next.perform(selector, with: url)
                return
            }
            responder = next.next
        }
    }

    private var boardColor: UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(white: 0.11, alpha: 1)
                : UIColor(red: 0.82, green: 0.83, blue: 0.85, alpha: 1)
        }
    }
    private var keyColor: UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(white: 0.32, alpha: 1) : .white
        }
    }
    private var systemKeyColor: UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(white: 0.22, alpha: 1) : UIColor(white: 0.68, alpha: 1)
        }
    }
}
