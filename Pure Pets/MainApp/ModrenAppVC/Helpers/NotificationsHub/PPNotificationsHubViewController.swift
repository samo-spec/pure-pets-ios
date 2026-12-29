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
    // Declaration order drives the tabs. Raw values keep selection and accessibility IDs stable.
    case notifications = 2
    case chats = 0
    case reminders = 1

    var titleKey: String {
        switch self {
        case .chats: return "pet_chats_tab"
        case .reminders: return "pet_reminders_tab"
        case .notifications: return "notifications_inbox_tab"
        }
    }

    var artwork: String {
        switch self {
        case .chats: return "PPAuthMessenger"
        case .reminders: return "HomeCompanionPassport"
        case .notifications: return "PPAuthPaperMessenger"
        }
    }

    var headerAction: (titleKey: String, symbol: String)? {
        switch self {
        case .chats: return nil
        case .reminders: return ("pet_reminder_add", "plus")
        case .notifications: return ("empty_retry_button", "arrow.clockwise")
        }
    }
}

// MARK: - Model

@MainActor
final class PPNotificationsHubModel: ObservableObject {
    @Published var selectedTab: PPNotificationsHubTab = .notifications
    @Published var bottomClearance: CGFloat = PPHubMetrics.listBaseBottomInset
    /// Bumped on language change so every `PPHubText(...)` call re-resolves.
    @Published private(set) var languageRevision: Int = 0

    let inboxStore = PPNotificationsInboxStore()

    let chatsController: UserChatsViewController = {
        let controller = UserChatsViewController()
        controller.shouldHideStories = true
        return controller
    }()

    let remindersController: PPPetRemindersViewController = {
        let controller = PPPetRemindersViewController()
        controller.usesInboxTags = true
        return controller
    }()

    @Published private(set) var hasChats = false
    @Published var showsSearch = false
    @Published var searchQuery = "" {
        didSet { chatsController.inboxSearchText = searchQuery }
    }

    private var notificationTokens: [NSObjectProtocol] = []

    init() {
        chatsController.inboxAvailabilityChanged = { [weak self] available in
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.hasChats = available
                if !available { self.endSearch() }
            }
        }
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
                title: PPHubText(tab.titleKey)
            )
        }
    }

    func endSearch() {
        if !searchQuery.isEmpty { searchQuery = "" }
        if showsSearch { showsSearch = false }
    }

    func select(_ tab: PPNotificationsHubTab) {
        selectedTab = tab
        if tab == .notifications {
            if inboxStore.hasActivated {
                inboxStore.reloadNotifications()
            } else {
                inboxStore.activate()
            }
        }
    }

    func performPrimaryAction() {
        switch selectedTab {
        case .chats:
            return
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
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 36
    @ScaledMetric(relativeTo: .headline) private var actionSize: CGFloat = 18
    @FocusState private var searchFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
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
        .background(PPStitchedStatusBar())
        .background(Color(uiColor: PPInboxPalette.canvas).ignoresSafeArea())
        .environment(\.layoutDirection, layoutDirection)
    }

    // MARK: Communication header

    private func boundedHeader(in size: CGSize) -> some View {
        // Keep part of the list reachable above the deck even in landscape at large type.
        let limit = max(2 * PPHubMetrics.touchTargetMin,
                        size.height - model.bottomClearance - PPHubMetrics.minimumContentHeight)
        let header = communicationHeader(width: min(size.width, PPStitchedHero.contentWidth))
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
        VStack(spacing: PPSpace.md) {
            titleRow(width: width - 2 * PPSpace.lg)
                .ppCompactStitchedHero()

            PPHubTopTabsView(
                items: model.segmentItems,
                selectedIndex: model.selectedTab.rawValue,
                availableWidth: width - 2 * PPHubMetrics.trackInset
            ) { index in
                guard let tab = PPNotificationsHubTab(rawValue: index) else { return }
                model.select(tab)
            }
            .padding(.horizontal, PPHubMetrics.trackInset)
            .frame(maxWidth: width)

            if model.selectedTab == .chats && model.showsSearch {
                HStack(spacing: PPSpace.sm) {
                    Image(systemName: "magnifyingglass").accessibilityHidden(true)
                    TextField(PPHubText("inbox_tags_search_hint"), text: $model.searchQuery)
                        .font(.custom("Beiruti-Medium", size: 18, relativeTo: .body))
                        .foregroundStyle(Color.ppTextPrimary)
                        .focused($searchFocused)
                        .submitLabel(.search)
                        .onSubmit { searchFocused = false }
                        .accessibilityLabel(PPHubText("inbox_tags_search"))
                        .accessibilityIdentifier("notificationsHub.searchField")
                        .onAppear { searchFocused = true }
                    if !model.searchQuery.isEmpty {
                        Button { model.searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .frame(width: PPHubMetrics.touchTargetMin, height: PPHubMetrics.touchTargetMin)
                        }
                        .accessibilityLabel(PPHubText("inbox_tags_clear_search"))
                    }
                }
                .foregroundStyle(Color.ppTextSecondary)
                .padding(.horizontal, PPSpace.md)
                .frame(minHeight: PPHubMetrics.touchTargetMin)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(searchFocused ? Color.ppAccentText : Color.ppSeparator,
                                      lineWidth: searchFocused ? 1.5 : 0.5)
                        .allowsHitTesting(false)
                }
                .padding(.horizontal, PPHubMetrics.trackInset)
                .padding(.bottom, PPSpace.sm)
                .frame(maxWidth: width)
            }
        }
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: .bottom) { Divider().accessibilityHidden(true) }
    }

    @ViewBuilder
    private func titleRow(width: CGFloat) -> some View {
        let title = PPHubText("root_tab_inbox")
        let font = PPHubTypography.headerFont(titleSize)
        let space = width - PPHubTypography.width(of: title, font: font)
            - PPHubMetrics.touchTargetMin - 2 * PPSpace.md
        let illustrate = !dynamicTypeSize.isAccessibilitySize && verticalSizeClass != .compact && space >= 90
        let heading = Text(title)
            .font(Font(font))
            .foregroundStyle(Color.ppTextPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
        if let command = model.selectedTab.headerAction, dynamicTypeSize.isAccessibilitySize || space < 0 {
            commandRow(heading: heading, command: command, available: space + PPHubMetrics.touchTargetMin + PPSpace.md)
        } else {
            HStack(spacing: PPSpace.md) {
                heading
                if let command = model.selectedTab.headerAction {
                    headerButton(symbol: command.symbol, label: PPHubText(command.titleKey),
                                 identifier: "notificationsHub.primaryAction") {
                        model.performPrimaryAction()
                    }
                } else if model.hasChats || model.showsSearch {
                    headerButton(symbol: model.showsSearch ? "xmark" : "magnifyingglass",
                                 label: PPHubText(model.showsSearch ? "Cancel" : "inbox_tags_search"),
                                 identifier: "notificationsHub.search") {
                        if model.showsSearch {
                            searchFocused = false
                            model.endSearch()
                        } else {
                            model.showsSearch = true
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: illustrate ? 74 : PPHubMetrics.touchTargetMin)
            .overlay(alignment: .trailing) {
                if illustrate {
                    let artWidth = min(124, space)
                    HStack(spacing: 0) {
                        if space >= artWidth + 55 {
                            Path { path in
                                path.move(to: CGPoint(x: 1, y: 18))
                                path.addCurve(to: CGPoint(x: 26, y: 11),
                                              control1: CGPoint(x: 16, y: 27), control2: CGPoint(x: 32, y: 23))
                                path.addCurve(to: CGPoint(x: 55, y: 14),
                                              control1: CGPoint(x: 15, y: -5), control2: CGPoint(x: 12, y: 35))
                            }
                            .stroke(Color.ppAccentText.opacity(0.46), style: StrokeStyle(lineWidth: 1.25, lineCap: .round, dash: [2, 5]))
                            .frame(width: 55, height: 30)
                            .scaleEffect(x: layoutDirection == .rightToLeft ? -1 : 1)
                        }
                        Image(model.selectedTab.artwork)
                            .resizable().scaledToFit()
                            .frame(width: artWidth, height: 78)
                            .scaleEffect(x: layoutDirection == .leftToRight && model.selectedTab != .reminders ? -1 : 1)
                            .id(model.selectedTab)
                            .transition(.opacity)
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: model.selectedTab)
                }
            }
        }
    }

    private func headerButton(symbol: String, label: String, identifier: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: min(actionSize, 24), weight: .semibold))
                .foregroundStyle(model.selectedTab == .chats ? Color.ppTextPrimary : Color.ppAccentText)
                .frame(width: PPHubMetrics.touchTargetMin, height: PPHubMetrics.touchTargetMin)
                .background(Color.ppSurface, in: Circle())
                .overlay(Circle().strokeBorder(Color.ppBorder.opacity(0.5), lineWidth: 0.75))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private func commandRow(heading: some View, command descriptor: (titleKey: String, symbol: String),
                            available: CGFloat) -> some View {
        let action = PPHubText(descriptor.titleKey)
        let actionFont = PPHubTypography.headerFont(actionSize)
        let actionWidth = PPNotificationsHubTab.allCases.compactMap(\.headerAction).map {
            PPHubTypography.width(of: PPHubText($0.titleKey), font: actionFont)
        }.max() ?? 0
        let showIcon = !dynamicTypeSize.isAccessibilitySize
            && available >= actionWidth + PPHubMetrics.symbolSize + PPSpace.sm

        let commandLabel = HStack(spacing: PPSpace.sm) {
            if showIcon {
                Image(systemName: descriptor.symbol)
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

        view.backgroundColor = PPInboxPalette.canvas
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
                controller.view.backgroundColor = PPInboxPalette.canvas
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
        model.endSearch()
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
