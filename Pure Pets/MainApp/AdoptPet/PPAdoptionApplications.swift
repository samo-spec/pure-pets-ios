// Sent applications only. Reviewer and listing-owner queues remain in their own workspaces.
import SwiftUI
import UIKit
import FirebaseAuth

struct PPAdoptionPage {
    let items: [PPAdoptionSummary]
    let next: String?
    let nextTime: String?
    let limited: Bool

    init(rows: [[String: Any]], viewer: String, next: String?, nextTime: String? = nil, limited: Bool = false) throws {
        self.next = next
        self.nextTime = nextTime
        self.limited = limited
        items = try rows.map { try PPAdoptionSummary($0, viewer: viewer) }
    }
}

struct PPAdoptionSummary: Identifiable {
    enum Group: String, CaseIterable {
        case attention, active, drafts, history
        var title: String { PPAdoptLang("adopt_inbox_" + rawValue) }
    }
    let id: String
    let listingID: String
    let name: String
    let organization: String
    let reference: String?
    let state: String
    let detail: String
    let updated: Date?
    let unread: Bool
    let group: Group

    init(_ row: [String: Any], viewer: String) throws {
        guard let listing = row["listingId"] as? String, !listing.isEmpty,
              let key = (row["applicationId"] ?? row["id"]) as? String, key == "\(listing)_\(viewer)",
              !key.contains("/"), (row["id"] as? String ?? key) == key,
              (row["applicantUid"] as? String ?? viewer) == viewer,
              let status = row["status"] as? String, !status.isEmpty else { throw PPCommunityError.invalidResponse }
        id = key
        listingID = listing
        let info = row["organization"] as? [String: Any]
        organization = (info?["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        name = communityTitle(row)
        reference = adoptionCaseReference(row)
        updated = Self.date(row["updatedAt"] ?? row["submittedAt"] ?? row["createdAt"])
        let handover = row["handover"] as? [String: Any] ?? [:]
        let stage = handover["state"] as? String ?? ""
        let held = handover["held"] as? Bool == true || handover["escalated"] as? Bool == true
        let finished = ["rejected", "withdrawn", "completed", "not_selected", "listing_closed", "closed"].contains(status)
            || (status == "unavailable" && row["matchClosed"] as? Bool == true)
        let hasMessage = row["hasUnreadMessages"] as? Bool == true
        unread = hasMessage
        if held {
            group = .active
            state = PPAdoptLang("community_case_support_review")
            detail = ""
        } else if finished {
            group = .history
            state = communityStatus(row)
            detail = ""
        } else if status == "draft" {
            group = .drafts
            state = PPAdoptLang("adopt_inbox_continue")
            detail = ""
        } else {
            let action = status == "questions" || ["released", "proposed"].contains(stage)
            group = (hasMessage || action) ? .attention : .active
            switch stage {
            case "released": state = PPAdoptLang("adopt_inbox_receipt")
            case "proposed": state = PPAdoptLang("adopt_inbox_pickup")
            case "accepted": state = PPAdoptLang("community_org_accept_history")
            case "reschedule_requested": state = PPAdoptLang("community_org_reschedule_history")
            default: state = communityStatus(row)
            }
            if ["proposed", "accepted", "handover"].contains(stage), let date = Self.date(handover["startsAt"]) {
                detail = date.formatted(.dateTime.locale(Locale(identifier: Language.isRTL() ? "ar" : "en"))
                    .day().month().year().hour().minute().timeZone())
            } else {
                detail = ""
            }
        }
    }

    private static func date(_ raw: Any?) -> Date? {
        guard let string = raw as? String, !string.isEmpty else { return nil }
        return (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(string)) ??
               (try? Date.ISO8601FormatStyle().parse(string))
    }
}

@MainActor
private final class PPAdoptionInboxStore: ObservableObject {
    let viewer: String
    @Published private(set) var rows: [PPAdoptionSummary] = []
    @Published private(set) var loading = false
    @Published private(set) var loaded = false
    @Published private(set) var limited = false
    @Published private(set) var error: String?
    @Published private(set) var cursor: String?
    @Published private(set) var messagingEnabled = false
    private var generation = UUID()
    private var cursorTime: String?
    private var seenCursors = Set<String>()
    private var failedPage = false
    private var failedCase: String?

    init(viewer: String) { self.viewer = viewer }

    func clear() {
        generation = UUID()
        rows = []
        cursor = nil
        cursorTime = nil
        seenCursors.removeAll()
        failedPage = false
        failedCase = nil
        limited = false
        messagingEnabled = false
        loaded = false
        loading = false
        error = PPAdoptLang("community_error_sign_in_required")
    }

    private func handle(_ failure: Error, more: Bool = false, caseID: String? = nil) {
        guard viewer == PPCommunityService.customerUID else { clear(); return }
        if PPCommunityService.adoptionAccessLost(failure) {
            clear()
        } else {
            failedPage = more
            failedCase = caseID
        }
        error = PPCommunityService.adoptionError(failure)
    }

    func retry() async {
        if let failedCase { await refreshCase(failedCase) }
        else { await load(more: failedPage) }
    }

    // Do not replay the whole pagination chain after a chat or a decision.
    func refreshCase(_ id: String) async {
        guard viewer == PPCommunityService.customerUID else { clear(); return }
        guard !limited, let prior = rows.first(where: { $0.id == id }) else {
            await load()
            return
        }
        let token = UUID()
        generation = token
        loading = true
        error = nil
        failedCase = nil
        defer { if generation == token { loading = false } }
        do {
            let latest = try await PPCommunityService.shared.sentApplicationSummary(listingID: prior.listingID, viewer: viewer)
            guard generation == token, !Task.isCancelled else { return }
            guard viewer == PPCommunityService.customerUID else { clear(); return }
            if let latest, latest.id == id, let index = rows.firstIndex(where: { $0.id == id }) {
                rows[index] = latest
            } else {
                rows.removeAll { $0.id == id }
            }
        } catch {
            guard generation == token else { return }
            handle(error, caseID: id)
        }
    }

    func configureMessaging() async {
        let configuration = try? await PPCommunityService.shared.configuration()
        guard viewer == PPCommunityService.customerUID, !Task.isCancelled else { return }
        messagingEnabled = configuration?.messagingEnabled == true
    }

    // Publish only complete pages. A failed append keeps the cursor retryable.
    func load(more: Bool = false, foreground: Bool = false) async {
        guard viewer == PPCommunityService.customerUID else { clear(); return }
        guard !loading, !more || cursor != nil else { return }
        let current = UUID()
        generation = current
        loading = true
        error = nil
        failedCase = nil
        var seen: Set<String> = more ? seenCursors : []
        var entries: [PPAdoptionSummary] = more ? rows : []
        var indices = Dictionary(uniqueKeysWithValues: entries.enumerated().map { ($0.element.id, $0.offset) })
        defer { if current == generation { loading = false } }
        do {
            let result = try await PPCommunityService.shared.sentAdoptionApplications(
                viewer: viewer, cursor: more ? cursor : nil, cursorTime: more ? cursorTime : nil)
            guard current == generation, !Task.isCancelled else { return }
            guard viewer == PPCommunityService.customerUID else { clear(); return }
            for item in result.items {
                if let index = indices[item.id] { entries[index] = item }
                else { indices[item.id] = entries.count; entries.append(item) }
            }
            if let next = result.next, !seen.insert(next + "/" + (result.nextTime ?? "")).inserted {
                // A server without a timestamp anchor may return an older boundary after a status change.
                // Drop only the continuation and offer a fresh first page on retry.
                cursor = nil
                cursorTime = nil
                failedPage = false
                error = PPAdoptLang("community_application_refresh_required")
                return
            }
            if foreground, !result.limited, result.next != nil, rows.count > result.items.count {
                // Keep older pages and the tail cursor. The new first page wins on overlapping IDs.
                let older = rows.filter { indices[$0.id] == nil }
                rows = entries + older
            } else {
                rows = entries
                cursor = result.next
                cursorTime = result.nextTime
                seenCursors = seen
            }
            limited = result.limited
            loaded = true
        } catch {
            guard current == generation, !Task.isCancelled else { return }
            handle(error, more: more)
        }
    }
}

private struct PPAdoptionInbox: View {
    @StateObject private var store: PPAdoptionInboxStore
    let initialID: String?
    let close: () -> Void
    @State private var selected = ""
    @State private var showCase = false
    @State private var consumedInitial = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type

    init(viewer: String, initialID: String?, close: @escaping () -> Void) {
        _store = StateObject(wrappedValue: PPAdoptionInboxStore(viewer: viewer))
        self.initialID = initialID
        self.close = close
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                HStack(spacing: PPSpace.sm) {
                    Button(action: close) {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 17, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(PPAdoptLang("Back"))
                    Text(PPAdoptLang("adopt_inbox_title"))
                        .font(CommunityFont.bold(24, relativeTo: .title2))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Color.ppTextPrimary)
                .padding(.horizontal, PPSpace.sm)
                .padding(.vertical, PPSpace.sm)
                .background(Color.ppSurface)
                .accessibilityIdentifier("adoption.inbox.header")
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PPSpace.base) {
                        content
                    }
                    .frame(maxWidth: 720, alignment: .leading)
                    .padding(PPSpace.screenMargin)
                    .frame(maxWidth: .infinity)
                }
                .refreshable { await store.load() }
            }
            .background(Color.ppBackground.ignoresSafeArea())
            .background {
                NavigationLink(isActive: $showCase) {
                    CommunityAdoptionApplicationDetailScreen(
                        item: ["applicationId": selected, "routeRecipient": store.viewer],
                        messagingEnabled: store.messagingEnabled, onChanged: {}
                    )
                    .id(selected)
                    .ppSwipe()
                } label: { EmptyView() }
                .hidden()
            }
            .navigationBarHidden(true)
            .onAppear {
                guard !consumedInitial else { return }
                consumedInitial = true
                if let initialID, !initialID.isEmpty { open(initialID) }
                else { Task { await store.load() } }
            }
            .onChange(of: showCase) { open in
                if !open { Task { await store.refreshCase(selected) } }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .tint(Color.ppAdoptionInk)
        .task { await store.configureMessaging() }
        .onChange(of: phase) { state in
            guard state == .active else { return }
            guard PPCommunityService.customerUID == store.viewer else { store.clear(); close(); return }
            if !showCase { Task { await store.load(foreground: true) } }
        }
        .onReceive(NotificationCenter.default.publisher(for: Notification.Name("PPUserManagerDidSignOutNotification"))) { _ in
            store.clear()
            close()
        }
    }

    private func open(_ id: String) {
        guard !showCase, PPCommunityService.customerUID == store.viewer else { return }
        selected = id
        showCase = true
    }

    @ViewBuilder private var content: some View {
        if store.limited {
            Text(PPAdoptLang("adopt_inbox_recent"))
                .font(CommunityFont.regular(16))
                .foregroundStyle(Color.ppTextSecondary)
        }
        if let failure = store.error {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(PPAdoptLang(store.rows.isEmpty ? "adopt_inbox_failed" : "adopt_inbox_stale"))
                    .font(CommunityFont.bold(18, relativeTo: .headline))
                Text(failure).font(CommunityFont.regular(16)).foregroundStyle(Color.ppTextSecondary)
                Button(PPAdoptLang("Retry")) { Task { await store.retry() } }
                    .frame(minHeight: 44)
            }
            .foregroundColor(.ppTextPrimary)
        }
        if store.loaded && store.rows.isEmpty && store.cursor == nil && store.error == nil {
            CommunityStateView(symbol: "doc.text", title: PPAdoptLang("adopt_inbox_empty"),
                               message: PPAdoptLang("adopt_inbox_empty_body"))
                .padding(.top, PPSpace.xl)
        }
        ForEach(PPAdoptionSummary.Group.allCases, id: \.self) { group in
            let cases = store.rows.filter { $0.group == group }
            if !cases.isEmpty {
                Text(group.title)
                    .font(CommunityFont.bold(19, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, PPSpace.xs)
                ForEach(cases) { item in
                    Button { open(item.id) } label: { row(item) }
                        .buttonStyle(CommunityPressStyle())
                        .accessibilityHint(PPAdoptLang("community_application_open_details"))
                        .accessibilityIdentifier("adoption.inbox.case")
                }
            }
        }
        if store.loading || (!store.loaded && store.error == nil) {
            ProgressView(PPAdoptLang("community_loading_title"))
                .frame(maxWidth: .infinity).padding(.vertical, PPSpace.xl)
        } else if store.cursor != nil && store.error == nil {
            Button(PPAdoptLang("adopt_inbox_more")) { Task { await store.load(more: true) } }
                .font(CommunityFont.bold(17))
                .frame(maxWidth: .infinity, minHeight: 48)
                .accessibilityIdentifier("adoption.inbox.more")
        }
    }

    private func row(_ item: PPAdoptionSummary) -> some View {
        HStack(spacing: PPSpace.md) {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                Text(verbatim: item.name)
                    .font(CommunityFont.bold(22, relativeTo: .title3))
                    .foregroundStyle(Color.ppTextPrimary)
                if !item.organization.isEmpty {
                    Text(verbatim: item.organization)
                        .font(CommunityFont.regular(16)).foregroundStyle(Color.ppTextSecondary)
                }
                Text(item.state)
                    .font(CommunityFont.bold(17, relativeTo: .headline))
                    .foregroundStyle(item.group == .attention ? Color.ppAdoptionInk : Color.ppTextPrimary)
                    .padding(.top, PPSpace.xs)
                if !item.detail.isEmpty { Text(item.detail).font(CommunityFont.medium(16)) }
                if item.unread {
                    Label(PPAdoptLang("adopt_inbox_unread"), systemImage: "bubble.left.fill")
                        .font(CommunityFont.bold(16)).foregroundStyle(Color.ppAdoptionInk)
                }
                if let updated = item.updated {
                    Text(String(format: PPAdoptLang("adopt_inbox_updated"),
                                updated.formatted(.dateTime.locale(Locale(identifier: Language.isRTL() ? "ar" : "en"))
                                    .day().month().year().hour().minute())))
                        .font(CommunityFont.regular(14, relativeTo: .footnote)).foregroundStyle(Color.ppTextSecondary)
                }
                if let reference = item.reference {
                    Text(String(format: PPAdoptLang("community_case_reference"), reference))
                        .font(CommunityFont.regular(14, relativeTo: .footnote)).foregroundStyle(Color.ppTextSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            if !type.isAccessibilitySize {
                Image(systemName: "chevron.forward")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ppTextSecondary)
                    .accessibilityHidden(true)
            }
        }
        .padding(PPSpace.base)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

@objc(PPAdoptionApplicationsController)
final class PPAdoptionApplicationsController: UIViewController {
    private let viewer: String
    private let initialID: String?
    private var previousHidden = false
    private var accountObserver: AuthStateDidChangeListenerHandle?

    init(viewer: String, applicationID: String? = nil) {
        self.viewer = viewer
        self.initialID = applicationID
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }

    required init?(coder: NSCoder) { nil }
    deinit { if let accountObserver { Auth.auth().removeStateDidChangeListener(accountObserver) } }

    @objc(openFrom:)
    static func open(from source: UIViewController) {
        if let viewer = PPCommunityService.customerUID {
            push(from: source, viewer: viewer)
        } else {
            PPUserSigningManager.presentSignIn(from: source, success: { [weak source] _ in
                DispatchQueue.main.async {
                    guard let source, let viewer = PPCommunityService.customerUID else { return }
                    push(from: source, viewer: viewer)
                }
            }, failure: nil, cancelled: nil)
        }
    }

    static func push(from source: UIViewController, viewer: String, id: String? = nil) {
        guard viewer == PPCommunityService.customerUID, let nav = source.navigationController,
              nav.topViewController === source, !source.isMovingFromParent, !nav.isBeingDismissed else { return }
        let show = { [weak nav, weak source] in
            guard let nav, let source, nav.topViewController === source, source.presentedViewController == nil,
                  viewer == PPCommunityService.customerUID else { return }
            nav.pushViewController(PPAdoptionApplicationsController(viewer: viewer, applicationID: id),
                                   animated: !UIAccessibility.isReduceMotionEnabled)
        }
        if let coordinator = source.presentedViewController?.transitionCoordinator ?? nav.transitionCoordinator,
           coordinator.animate(alongsideTransition: nil, completion: { _ in show() }) { return }
        show()
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .ppBackground
        let direction = Language.semanticAttributeForCurrentLanguage()
        view.semanticContentAttribute = direction
        let screen = PPAdoptionInbox(viewer: viewer, initialID: initialID,
                                     close: { [weak self] in self?.close() })
            .environment(\.communityHost, { [weak self] in self })
            .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
            .environment(\.locale, Locale(identifier: Language.isRTL() ? "ar" : "en"))
        let child = UIHostingController(rootView: screen)
        addChild(child)
        child.view.semanticContentAttribute = direction
        child.view.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(child.view)
        NSLayoutConstraint.activate([
            child.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            child.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            child.view.topAnchor.constraint(equalTo: view.topAnchor),
            child.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        child.didMove(toParent: self)
        accountObserver = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            guard let self, user?.uid != self.viewer else { return }
            self.viewIfLoaded?.isHidden = true
            self.close()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        previousHidden = navigationController?.isNavigationBarHidden ?? false
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if viewer != PPCommunityService.customerUID { close() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if !previousHidden { navigationController?.setNavigationBarHidden(false, animated: animated) }
    }

    private func close() {
        guard let nav = navigationController, nav.topViewController === self else { return }
        nav.popViewController(animated: !UIAccessibility.isReduceMotionEnabled)
    }
}
