import Combine
import CoreLocation
import SwiftUI
import UIKit

/// SwiftUI production owner for the Pure Pets Home.
///
/// `PPHomeViewController` remains the Objective-C runtime compatibility shell;
/// this controller owns the visible hierarchy and the single authoritative
/// `HomeStore`.
@available(iOS 15.0, *)
@MainActor
@objc(PPHomeHostingController)
public final class PPHomeHostingController: UIViewController {
    private let store: HomeStore
    private let hostingController: UIHostingController<HomeView>
    private var stateCancellable: AnyCancellable?
    private var isInitialContentReady = false
    private var didRevealInitialContent = false
    private var initialCoverLookupAttempts = 0
    private var revealScheduled = false
    private var readinessFallbackTask: Task<Void, Never>?

    @objc(initWithOwner:)
    public init(owner: PPHomeViewController) {
        let store = HomeStore(owner: owner)
        self.store = store
        self.hostingController = UIHostingController(
            rootView: HomeView(store: store, isInitialPresentationReady: false)
        )
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError(
            "PPHomeHostingController must be created with its compatibility owner."
        )
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ppBackground

        addChild(hostingController)
        let hostedView = hostingController.view!
        hostedView.translatesAutoresizingMaskIntoConstraints = false
        hostedView.backgroundColor = .clear
        view.addSubview(hostedView)
        NSLayoutConstraint.activate([
            hostedView.topAnchor.constraint(equalTo: view.topAnchor),
            hostedView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hostedView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hostedView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        hostingController.didMove(toParent: self)

        stateCancellable = store.$committedState
            .map(\.phase)
            .removeDuplicates()
            .sink { [weak self] phase in
                self?.homePhaseDidChange(phase)
            }

        store.start()
        scheduleReadinessFallback()
    }

    isolated deinit {
        readinessFallbackTask?.cancel()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        store.setVisible(true)
        scheduleInitialContentReveal()
    }

    @objc public func setInitialMainKindID(_ identifier: Int) {
        store.setInitialMainKindID(identifier)
    }

    @objc public func homeWillAppear() {
        // Keep navigation free of a broad refresh; viewDidAppear resumes work.
    }

    @objc public func homeWillDisappear() {
        store.setVisible(false)
    }

    @objc public func homeDidDisappear() {
        store.setVisible(false)
    }

    @objc public func refresh() {
        store.retryAll()
    }

    @objc public func handleReselection() {
        store.handleReselection()
    }

    @objc public func openPureLens() {
        store.openPureLens()
    }

    @objc public func useAutomaticLocation() {
        store.requestAutomaticLocation()
    }

    @objc public var homeLocationCoordinate: CLLocationCoordinate2D {
        guard let latitude = store.state.location.latitude,
              let longitude = store.state.location.longitude else { return kCLLocationCoordinate2DInvalid }
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        return CLLocationCoordinate2DIsValid(coordinate) ? coordinate : kCLLocationCoordinate2DInvalid
    }

    @objc public var homeLocationAreaName: String {
        store.state.location.areaName
    }

    @objc public var homeLocationPresentationRawValue: Int {
        switch store.state.location.presentation {
        case .notDetermined: return 0
        case .loading: return 1
        case .ready: return 2
        case .denied: return 3
        case .restricted: return 4
        case .failed: return 5
        }
    }

    @objc public var homeLocationUsesManualSelection: Bool {
        store.state.location.isManual
    }

    @objc
    public func applyManualLocation(
        latitude: CLLocationDegrees,
        longitude: CLLocationDegrees,
        title: String
    ) {
        store.applyManualLocation(
            latitude: latitude,
            longitude: longitude,
            title: title
        )
    }

    private func homePhaseDidChange(_ phase: HomeScreenPhase) {
        switch phase {
        case .loaded, .partial, .empty, .failed:
            readinessFallbackTask?.cancel()
            readinessFallbackTask = nil
            isInitialContentReady = true
            scheduleInitialContentReveal()
        case .coldLoading, .warmLoading, .refreshing:
            break
        }
    }

    private func scheduleReadinessFallback() {
        readinessFallbackTask?.cancel()
        readinessFallbackTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            guard !Task.isCancelled, let self, !self.didRevealInitialContent else {
                return
            }
            self.isInitialContentReady = true
            self.scheduleInitialContentReveal()
        }
    }

    /// The splash controller keeps its live greeting above Home until Home
    /// has a complete first presentation. The SwiftUI owner preserves the
    /// existing first-render gate after its state and layout are ready.
    private func scheduleInitialContentReveal() {
        guard isInitialContentReady, !didRevealInitialContent, !revealScheduled else { return }
        revealScheduled = true
        // The phase publisher emits in willSet. Commit layout once, after
        // SwiftUI has received the snapshot, before removing the splash.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            defer { self.revealScheduled = false }
            guard self.viewIfLoaded?.window != nil, !self.didRevealInitialContent else { return }
            self.view.setNeedsLayout()
            self.view.layoutIfNeeded()
            self.hostingController.view.layoutIfNeeded()
            self.revealInitialContentIfPossible()
        }
    }

    private func revealInitialContentIfPossible() {
        guard isInitialContentReady, !didRevealInitialContent else { return }
        guard let window = view.window else { return }

        guard let coverView = window.viewWithTag(99182) else {
            // Root installation and splash-cover attachment happen in the same
            // run-loop turn. Allow a couple short retries if cached Home data
            // becomes ready before the cover has been attached.
            guard initialCoverLookupAttempts < 2 else {
                // A recreated Home may have no launch cover. Its content
                // is already uncovered, so do not leave entrance staged.
                didRevealInitialContent = true
                allowInitialHomeEntrance()
                return
            }
            initialCoverLookupAttempts += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.025) {
                [weak self] in
                self?.revealInitialContentIfPossible()
            }
            return
        }

        didRevealInitialContent = true
        coverView.frame = window.bounds
        window.bringSubviewToFront(coverView)

        let duration = UIAccessibility.isReduceMotionEnabled ? 0.0 : 0.22
        UIView.animate(
            withDuration: duration,
            delay: 0,
            options: [
                .curveEaseOut,
                .beginFromCurrentState,
                .allowUserInteraction,
            ],
            animations: {
                coverView.alpha = 0
            },
            completion: { [weak self] _ in
                coverView.removeFromSuperview()
                self?.allowInitialHomeEntrance()
            }
        )
    }

    private func allowInitialHomeEntrance() {
        // Updating the same root type preserves SwiftUI's retained state and
        // the existing HomeStore. Entrance begins after the cover is gone.
        hostingController.rootView = HomeView(
            store: store,
            isInitialPresentationReady: true
        )
    }
}
