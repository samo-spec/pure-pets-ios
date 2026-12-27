//
//  PPNotificationsHubViewController.swift
//  Pure Pets
//
//  SwiftUI replacement for the Objective-C `PPNotificationsHubViewController`.
//
//  Ownership contract preserved from the legacy screen:
//  • The hub owns tab selection and the contextual action.
//  • Chats and Reminders remain UIKit view controllers, created once and reused
//    across tab switches, so their state survives exactly as it did when the
//    legacy hub added and removed them as children.
//  • Navigation stays host-owned: pushes go through the real
//    `UINavigationController`, never a SwiftUI-managed stack.
//

import SwiftUI
import UIKit

// MARK: - Tab identity

enum PPNotificationsHubTab: Int, CaseIterable {
    case chats = 0
    case reminders = 1
    case notifications = 2

    var titleKey: String {
        switch self {
        case .chats: return "pet_chats_tab"
        case .reminders: return "pet_reminders_tab"
        case .notifications: return "notifications_inbox_tab"
        }
    }

    var segmentSymbol: String {
        switch self {
        case .chats: return "bubble.left.and.bubble.right"
        case .reminders: return "calendar"
        case .notifications: return "bell"
        }
    }

    var actionSymbol: String {
        switch self {
        case .chats: return "square.and.pencil"
        case .reminders: return "plus"
        case .notifications: return "arrow.clockwise"
        }
    }

    var actionTitleKey: String {
        switch self {
        case .chats: return "empty_chats_button"
        case .reminders: return "pet_reminder_add"
        case .notifications: return "empty_retry_button"
        }
    }
}

// MARK: - Model

@MainActor
final class PPNotificationsHubModel: ObservableObject {
    @Published var selectedTab: PPNotificationsHubTab = .chats
    @Published var bottomClearance: CGFloat = PPHubMetrics.listBaseBottomInset
    /// Bumped on language change so every `PPHubText(...)` call re-resolves.
    @Published private(set) var languageRevision: Int = 0

    let inboxStore = PPNotificationsInboxStore()

    let chatsController: UserChatsViewController = {
        let controller = UserChatsViewController()
        controller.shouldHideStories = true
        return controller
    }()

    let remindersController = PPPetRemindersViewController()

    private var notificationTokens: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        // `PPLanguageDidChangeNotification` is a header-level C constant and is
        // therefore invisible to Swift; its literal value is used directly.
        for name in ["LanguageDidChangeNotification", "PPLanguageDidChangeNotification"] {
            let token = center.addObserver(
                forName: Notification.Name(name),
                object: nil,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.languageRevision += 1 }
            }
            notificationTokens.append(token)
        }
    }

    deinit {
        notificationTokens.forEach { NotificationCenter.default.removeObserver($0) }
    }

    var segmentItems: [PPHubTopTabItem] {
        PPNotificationsHubTab.allCases.map { tab in
            PPHubTopTabItem(
                id: tab.rawValue,
                title: PPHubText(tab.titleKey),
                systemImage: tab.segmentSymbol
            )
        }
    }

    func select(_ tab: PPNotificationsHubTab) {
        selectedTab = tab
        if tab == .notifications {
            inboxStore.reloadNotifications()
        }
    }

    func performPrimaryAction() {
        switch selectedTab {
        case .chats:
            chatsController.startNewChat()
        case .reminders:
            remindersController.pp_addReminder()
        case .notifications:
            inboxStore.reloadNotifications()
        }
    }
}

// MARK: - UIKit child bridge

/// Presents an already-instantiated UIKit view controller. The instance is
/// owned by `PPNotificationsHubModel`, so switching tabs detaches and
/// re-attaches the same controller instead of rebuilding it — matching the
/// legacy `addChildViewController` / `removeFromParentViewController` cycle.
private struct PPHubChildControllerView: UIViewControllerRepresentable {
    let controller: UIViewController

    func makeUIViewController(context: Context) -> UIViewController {
        controller
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}
}

// MARK: - Screen

private struct PPHubHeaderHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

struct PPNotificationsHubView: View {
    @ObservedObject var model: PPNotificationsHubModel

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 30
    @ScaledMetric(relativeTo: .headline) private var actionSize: CGFloat = 18
    @State private var headerHeight: CGFloat = 0

    private var layoutDirection: LayoutDirection {
        Language.isRTL() ? .rightToLeft : .leftToRight
    }

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                boundedHeader(in: geometry.size)

                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.ppBackground)
        .environment(\.layoutDirection, layoutDirection)
    }

    // MARK: Communication header

    private func boundedHeader(in size: CGSize) -> some View {
        // Keep part of the list reachable above the deck even in landscape at large type.
        let limit = max(2 * PPHubMetrics.touchTargetMin,
                        size.height - model.bottomClearance - PPHubMetrics.minimumContentHeight)
        let header = communicationHeader(width: size.width)
            .background {
                GeometryReader { proxy in
                    Color.clear.preference(key: PPHubHeaderHeightKey.self, value: proxy.size.height)
                }
            }

        return Group {
            if headerHeight > limit {
                ScrollView(.vertical) { header }
                    .frame(height: limit)
            } else {
                header
            }
        }
        .onPreferenceChange(PPHubHeaderHeightKey.self) { height in
            if height > 0 && abs(headerHeight - height) > 0.5 {
                headerHeight = height
            }
        }
    }

    private func communicationHeader(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: PPSpace.sm) {
            titleRow(width: width - 2 * PPHubMetrics.titleInset)
                .padding(.horizontal, PPHubMetrics.titleInset)

            PPHubTopTabsView(
                items: model.segmentItems,
                selectedIndex: model.selectedTab.rawValue,
                availableWidth: width - 2 * PPHubMetrics.trackInset
            ) { index in
                guard let tab = PPNotificationsHubTab(rawValue: index) else { return }
                model.select(tab)
            }
            .padding(.horizontal, PPHubMetrics.trackInset)
        }
        .padding(.top, PPSpace.xxs)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func titleRow(width: CGFloat) -> some View {
        let title = PPHubText("notifications_hub_hero_eyebrow")
        let action = PPHubText(model.selectedTab.actionTitleKey)
        let titleFont = PPHubTypography.headerFont(titleSize)
        let actionFont = PPHubTypography.headerFont(actionSize)
        let titleWidth = PPHubTypography.width(of: title, font: titleFont)
        // Use the widest localized command so changing channels won't move the list.
        let actionWidth = PPNotificationsHubTab.allCases.map {
            PPHubTypography.width(of: PPHubText($0.actionTitleKey), font: actionFont)
        }.max() ?? 0
        let available = width - titleWidth - PPSpace.md
        let showIcon = !dynamicTypeSize.isAccessibilitySize
            && available >= actionWidth + PPHubMetrics.symbolSize + PPSpace.sm

        let heading = Text(title)
            .font(Font(titleFont))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)

        let commandLabel = HStack(spacing: PPSpace.sm) {
            if showIcon {
                Image(systemName: model.selectedTab.actionSymbol)
                    .resizable()
                    .scaledToFit()
                    .frame(width: PPHubMetrics.symbolSize, height: PPHubMetrics.symbolSize)
                    .accessibilityHidden(true)
            }
            Text(action)
                .font(Font(actionFont))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.ppAccentText)
        .frame(minWidth: PPHubMetrics.touchTargetMin, minHeight: PPHubMetrics.touchTargetMin)
        .contentShape(Rectangle())

        let command = Button {
            model.performPrimaryAction()
        } label: {
            commandLabel
        }
        .buttonStyle(.plain)
        .accessibilityLabel(action)
        .accessibilityIdentifier("notificationsHub.primaryAction")

        if available < max(PPHubMetrics.touchTargetMin, actionWidth) {
            VStack(alignment: .leading, spacing: PPSpace.xs) {
                heading
                command
            }
        } else {
            HStack(spacing: PPSpace.md) {
                heading
                command.layoutPriority(1)
            }
        }
    }

    // MARK: Content

    private var content: some View {
        ZStack {
            switch model.selectedTab {
            case .chats:
                PPHubChildControllerView(controller: model.chatsController)
            case .reminders:
                PPHubChildControllerView(controller: model.remindersController)
            case .notifications:
                PPNotificationsInboxView(
                    store: model.inboxStore,
                    bottomClearance: model.bottomClearance
                )
            }
        }
    }
}

// MARK: - Hosting controller

@MainActor
@objc(PPNotificationsHubViewController)
final class PPNotificationsHubViewController: UIViewController {

    private let model = PPNotificationsHubModel()
    private var hostingController: UIHostingController<PPNotificationsHubView>?
    private var hasStoredPreviousNavigationBarHidden = false
    private var previousNavigationBarHidden = false

    // MARK: Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .ppBackground
        view.semanticContentAttribute = Language.isRTL() ? .forceRightToLeft : .forceLeftToRight

        model.inboxStore.hostViewController = self

        let hosting = UIHostingController(rootView: PPNotificationsHubView(model: model))
        hosting.view.backgroundColor = .clear
        hosting.view.frame = view.bounds
        hosting.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addChild(hosting)
        view.addSubview(hosting.view)
        hosting.didMove(toParent: self)
        hostingController = hosting

        applyNavigationItems()

        if #available(iOS 17.0, *) {
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (controller: Self, _) in
                controller.view.backgroundColor = .ppBackground
            }
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if !hasStoredPreviousNavigationBarHidden {
            previousNavigationBarHidden = navigationController?.isNavigationBarHidden ?? false
            hasStoredPreviousNavigationBarHidden = true
        }
        navigationController?.setNavigationBarHidden(true, animated: animated)
        applyNavigationItems()
        model.inboxStore.setHostVisible(true)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if model.selectedTab == .notifications {
            model.inboxStore.handleHostDidAppear()
        }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        model.inboxStore.setHostVisible(false)
        if hasStoredPreviousNavigationBarHidden {
            navigationController?.setNavigationBarHidden(previousNavigationBarHidden, animated: animated)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updateBottomClearance()
    }

    @objc func pp_showNotificationsInbox() {
        model.select(.notifications)
    }

    @objc(pp_openReportReceipt:ownerUID:)
    func openReportReceipt(_ documentID: String, ownerUID: String) {
        model.inboxStore.openReportReceipt(documentID: documentID, ownerUID: ownerUID)
    }

    @objc func pp_showChats() {
        model.select(.chats)
    }

    // MARK: Chrome

    private func applyNavigationItems() {
        navigationItem.title = nil
        navigationItem.titleView = nil
    }

    /// The root tab controller owns the floating Command Deck clearance. Reading
    /// it here keeps a single source of truth instead of hard-coding a dock
    /// height, and lets a hidden or shrunken deck reclaim the space.
    private func updateBottomClearance() {
        var clearance = PPHubMetrics.listBaseBottomInset
        if let root = tabBarController as? PPRootTabBarController {
            clearance = max(clearance, root.pp_currentBottomNavigationContentClearance())
        }
        if abs(model.bottomClearance - clearance) > 0.5 {
            model.bottomClearance = clearance
        }
    }
}
