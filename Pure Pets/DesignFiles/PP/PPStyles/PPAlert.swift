import UIKit

/// A single window-hosted presentation. All actions, including keyboard and VoiceOver
/// escape, enter the same guarded dismissal path.
@objc(PPAlert)
public final class PPAlert: UIView {
    private enum Phase { case idle, waiting, entering, ready, leaving, finished }

    fileprivate let request: PPAlertRequest
    private let surface: PPAlertSurface
    private let backdrop = UIControl()
    private let blur = UIVisualEffectView(effect: nil)
    private var phase: Phase = .idle
    private weak var queue: PPAlertQueue?
    private var transition: UIViewPropertyAnimator?
    private var acceptedAction: (() -> Void)?

    @objc public var autoFocusTextField: Bool

    @objc(initWithType:title:subtitle:icon:confirmTitle:cancelTitle:confirmAction:cancelAction:)
    public convenience init(type: PPAlertType, title: String, subtitle: String?, icon: UIImage?,
                            confirmTitle: String?, cancelTitle: String?, confirmAction: AlertCompletionBlock?,
                            cancelAction: PPAlertSimpleActionBlock?) {
        self.init(request: .prompt(type, title, subtitle, icon: icon, confirm: confirmTitle,
                                  cancel: cancelTitle, confirmAction: confirmAction, cancelAction: cancelAction))
    }

    init(request: PPAlertRequest) {
        self.request = request
        self.surface = PPAlertSurface(request: request)
        self.autoFocusTextField = request.input?.verification == true
        super.init(frame: .zero)
        semanticContentAttribute = Language.semanticAttributeForCurrentLanguage()
        accessibilityViewIsModal = true
        accessibilityIdentifier = "pp.alert"
        translatesAutoresizingMaskIntoConstraints = false

        blur.isUserInteractionEnabled = false
        backdrop.isAccessibilityElement = false
        backdrop.addTarget(self, action: #selector(cancel), for: .touchUpInside)
        for view in [blur, backdrop, surface] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        // A single resizing viewport also follows undocked keyboards on iPad.
        keyboardLayoutGuide.followsUndockedKeyboard = true
        let restingBottom = surface.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor)
        restingBottom.priority = .defaultHigh
        let keyboard = surface.bottomAnchor.constraint(lessThanOrEqualTo: keyboardLayoutGuide.topAnchor)
        keyboard.priority = UILayoutPriority(999)
        NSLayoutConstraint.activate([
            blur.topAnchor.constraint(equalTo: topAnchor),
            blur.bottomAnchor.constraint(equalTo: bottomAnchor),
            blur.leadingAnchor.constraint(equalTo: leadingAnchor),
            blur.trailingAnchor.constraint(equalTo: trailingAnchor),
            backdrop.topAnchor.constraint(equalTo: topAnchor),
            backdrop.bottomAnchor.constraint(equalTo: bottomAnchor),
            backdrop.leadingAnchor.constraint(equalTo: leadingAnchor),
            backdrop.trailingAnchor.constraint(equalTo: trailingAnchor),
            surface.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: PPSpace.sm),
            surface.bottomAnchor.constraint(lessThanOrEqualTo: safeAreaLayoutGuide.bottomAnchor),
            surface.heightAnchor.constraint(greaterThanOrEqualToConstant: 120),
            surface.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),
            restingBottom, keyboard
        ])
        surface.onChoice = { [weak self] index in self?.activate(index, tapped: true) }
        surface.onDefault = { [weak self] in self?.confirm() }
        surface.onCancel = { [weak self] in self?.cancel() }
        surface.onPull = { [weak self] progress in self?.backdrop.alpha = 1 - progress * 0.4 }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    @objc(showInViewController:)
    public func show(in vc: UIViewController?) {
        guard phase == .idle else { return }
        guard let host = Self.hostWindow(for: vc) else {
            lostHost()
            return
        }
        phase = .waiting
        let lane = PPAlertQueue.forWindow(host)
        queue = lane
        lane.enqueue(self, fallbackFocus: vc?.viewIfLoaded)
    }

    private static func hostWindow(for presenter: UIViewController?) -> UIWindow? {
        for owner in [presenter, presenter?.navigationController, presenter?.presentingViewController] {
            if let window = owner?.viewIfLoaded?.window {
                // Never move a prompt across scenes once its presenter has a window.
                guard !window.isHidden, window.windowScene?.activationState != .unattached else { return nil }
                return window
            }
        }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.filter { $0.activationState == .foregroundActive }
        let candidates = active.isEmpty ? scenes.filter { $0.activationState == .foregroundInactive } : active
        let windows = candidates.flatMap(\.windows).filter { !$0.isHidden && $0.alpha > 0 && $0.windowLevel == .normal }
        return windows.first(where: \.isKeyWindow) ?? windows.first
    }

    fileprivate func duplicates(_ other: PPAlert) -> Bool {
        phase != .leaving && request.canCoalesce && other.request.canCoalesce &&
            request.type == other.request.type && request.title == other.request.title &&
            request.subtitle == other.request.subtitle &&
            request.choices.first?.title == other.request.choices.first?.title &&
            request.icon === other.request.icon
    }

    fileprivate func attach(to host: UIWindow) {
        guard phase == .waiting else { return }
        phase = .entering
        host.addSubview(self)
        NSLayoutConstraint.activate([
            leadingAnchor.constraint(equalTo: host.leadingAnchor),
            trailingAnchor.constraint(equalTo: host.trailingAnchor),
            topAnchor.constraint(equalTo: host.topAnchor),
            bottomAnchor.constraint(equalTo: host.bottomAnchor)
        ])
        host.layoutIfNeeded()
        becomeFirstResponder()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(settle), name: UIAccessibility.reduceMotionStatusDidChangeNotification, object: nil)
        center.addObserver(self, selector: #selector(settle), name: UIApplication.willResignActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(updateBackdrop), name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
        surface.prepareEntrance()
        backdrop.backgroundColor = .clear
        let animator: UIViewPropertyAnimator
        if UIAccessibility.isReduceMotionEnabled {
            animator = UIViewPropertyAnimator(duration: 0.16, curve: .easeOut, animations: nil)
        } else {
            animator = UIViewPropertyAnimator(duration: 0.30, dampingRatio: 0.91, animations: nil)
        }
        animator.addAnimations { [weak self] in
            self?.updateBackdrop()
            self?.surface.appear()
        }
        animator.addCompletion { [weak self] _ in self?.didEnter() }
        transition = animator
        animator.startAnimation()
        let feedback = UINotificationFeedbackGenerator()
        switch request.type {
        case .error: feedback.notificationOccurred(.error)
        case .warning: feedback.notificationOccurred(.warning)
        case .success: feedback.notificationOccurred(.success)
        default:
            if request.choices.contains(where: { $0.style == .destructive }) {
                feedback.notificationOccurred(.warning)
            }
        }
    }

    @objc private func updateBackdrop() {
        guard phase == .entering || phase == .ready else { return }
        let solid = UIAccessibility.isReduceTransparencyEnabled
        blur.effect = solid ? nil : UIBlurEffect(style: .systemUltraThinMaterialDark)
        backdrop.backgroundColor = UIColor.black.withAlphaComponent(solid ? 0.64 : 0.22)
    }

    private func didEnter() {
        guard phase == .entering, window != nil else { return }
        transition = nil
        phase = .ready
        surface.ready = true
        if autoFocusTextField && surface.focusField() { return }
        UIAccessibility.post(notification: .screenChanged, argument: surface.initialFocus)
    }

    @objc private func settle() {
        surface.resetMotion()
        guard let transition, transition.state == .active else { return }
        transition.stopAnimation(false)
        transition.finishAnimation(at: .end)
    }

    public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let hit = super.hitTest(point, with: event) else { return nil }
        return phase == .ready ? hit : self
    }

    public override var canBecomeFirstResponder: Bool { true }

    public override var keyCommands: [UIKeyCommand]? {
        var commands = [UIKeyCommand]()
        if request.defaultIndex != nil {
            commands.append(UIKeyCommand(input: "\r", modifierFlags: [], action: #selector(confirm)))
        }
        if request.cancelIndex != nil {
            commands.append(UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(cancel)))
        }
        return commands
    }

    @objc private func confirm() {
        guard phase == .ready, !surface.composing else { return }
        guard let index = request.defaultIndex else {
            endEditing(true)
            becomeFirstResponder()
            return
        }
        activate(index)
    }

    @objc private func cancel() {
        guard let index = request.cancelIndex else { return }
        activate(index)
    }

    public override func accessibilityPerformEscape() -> Bool {
        guard phase == .ready, request.cancelIndex != nil else { return false }
        cancel()
        return true
    }

    private func activate(_ index: Int, tapped: Bool = false) {
        guard phase == .ready, surface.canActivate(index) else { return }
        phase = .leaving
        surface.beginDismissal()
        if let perform = request.choices[index].perform {
            let value = surface.text
            acceptedAction = { perform(value) }
        }
        if tapped { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
        endEditing(true)
        resignFirstResponder()
        guard phase == .leaving else { return }
        let animator = UIViewPropertyAnimator(duration: UIAccessibility.isReduceMotionEnabled ? 0.14 : 0.20,
                                              curve: .easeInOut, animations: nil)
        animator.addAnimations { [weak self] in
            self?.blur.effect = nil
            self?.backdrop.backgroundColor = .clear
            self?.surface.disappear()
        }
        animator.addCompletion { [weak self] _ in self?.finish() }
        transition = animator
        animator.startAnimation()
    }

    // Losing the scene is never an implicit tap. Inputs and cancellable sheets
    // have dedicated cancellation results for their waiting callers.
    fileprivate func lostHost() {
        guard phase != .finished else { return }
        if phase != .leaving { acceptedAction = request.presentationFailed }
        if transition?.state == .active { transition?.stopAnimation(true) }
        finish()
    }

    private func finish() {
        guard phase != .finished else { return }
        phase = .finished
        transition = nil
        NotificationCenter.default.removeObserver(self)
        removeFromSuperview()
        let callback = acceptedAction
        acceptedAction = nil
        // Keep the queue occupied until reentrant callbacks have returned.
        callback?()
        queue?.finished(self)
    }
}

// MARK: - One active alert per window

@MainActor
private final class PPAlertQueue: NSObject {
    private static let lanes = NSMapTable<UIWindow, PPAlertQueue>.weakToStrongObjects()
    private weak var host: UIWindow?
    private weak var restoreFocus: AnyObject?
    private var active: PPAlert?
    private var waiting = [PPAlert]()

    static func forWindow(_ window: UIWindow) -> PPAlertQueue {
        if let lane = lanes.object(forKey: window) { return lane }
        let lane = PPAlertQueue()
        lane.host = window
        lanes.setObject(lane, forKey: window)
        if let scene = window.windowScene {
            NotificationCenter.default.addObserver(lane, selector: #selector(disconnected),
                                                   name: UIScene.didDisconnectNotification, object: scene)
        }
        return lane
    }

    func enqueue(_ alert: PPAlert, fallbackFocus: UIView?) {
        guard let host else { alert.lostHost(); return }
        if let active {
            guard !active.duplicates(alert), !waiting.contains(where: { $0.duplicates(alert) }) else { return }
            waiting.append(alert)
            return
        }
        restoreFocus = (UIAccessibility.focusedElement(using: nil) as AnyObject?) ?? fallbackFocus
        active = alert
        alert.attach(to: host)
    }

    func finished(_ alert: PPAlert) {
        guard active === alert else { return }
        active = nil
        guard let host, host.windowScene?.activationState != .unattached else {
            disconnected()
            return
        }
        if !waiting.isEmpty {
            let next = waiting.removeFirst()
            active = next
            next.attach(to: host)
        } else {
            let target = restoreFocus
            restoreFocus = nil
            if let view = target as? UIView, view.window !== host {
                UIAccessibility.post(notification: .screenChanged, argument: nil)
            } else {
                UIAccessibility.post(notification: .screenChanged, argument: target)
            }
        }
    }

    @objc private func disconnected() {
        let pending = [active].compactMap { $0 } + waiting
        waiting.removeAll()
        active = nil
        restoreFocus = nil
        let window = host
        host = nil
        NotificationCenter.default.removeObserver(self)
        for alert in pending { alert.lostHost() }
        if let window { Self.lanes.removeObject(forKey: window) }
    }
}
