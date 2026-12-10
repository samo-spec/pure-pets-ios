import SwiftUI
import UIKit

@objc(PPPublicProfileOmegaPreviewHostingController)
public final class PPPublicProfileOmegaPreviewHostingController: UIViewController {
    @objc public var conceptIndex: Int = 1
    @objc public var previewRTL: Bool = true
    @objc public var previewDark: Bool = false
    @objc public var previewLargeText: Bool = false

    private var host: UIHostingController<PPPublicProfileOmegaPreviewView>?

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.ppBackground

        let root = PPPublicProfileOmegaPreviewView(
            conceptIndex: min(6, max(1, conceptIndex)),
            isRTL: previewRTL,
            isDark: previewDark,
            largeText: previewLargeText
        )
        let controller = UIHostingController(rootView: root)
        controller.view.backgroundColor = .clear
        addChild(controller)
        view.addSubview(controller.view)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            controller.view.topAnchor.constraint(equalTo: view.topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        controller.didMove(toParent: self)
        host = controller
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: false)
    }
}

private struct PPPublicProfileOmegaPreviewView: View {
    let conceptIndex: Int
    let isRTL: Bool
    let isDark: Bool
    let largeText: Bool

    @State private var selectedCategory = "All"

    private let posts: [PPProfilePreviewPost] = [
        .init(title: "White Gyr Falcon", subtitle: "Bird · 8 months", price: "12,000 ج.م", image: "homeLensFalcon", category: "Birds"),
        .init(title: "Green-cheek Conure", subtitle: "Bird · 4 months", price: "4,500 ج.م", image: "PuryV1", category: "Birds"),
        .init(title: "Young Budgerigar", subtitle: "Bird · 3 months", price: "1,200 ج.م", image: "place1", category: "Birds"),
        .init(title: "Hand-raised Cockatiel", subtitle: "Bird · 6 months", price: "3,000 ج.م", image: "homeLensFalcon", category: "Birds")
    ]

    private var pageTitle: String { isRTL ? "الملف الشخصي" : "Public profile" }
    private var displayName: String { isRTL ? "مريم حسن" : "Mariam Hassan" }
    private var country: String { isRTL ? "القاهرة، مصر" : "Cairo, Egypt" }
    private var about: String {
        isRTL
            ? "محبة للطيور وتهتم بالرعاية المسؤولة واختيار البيت المناسب لكل حيوان أليف."
            : "Bird lover focused on responsible care and finding the right home for every pet."
    }
    private var postsTitle: String { isRTL ? "إعلانات عامة" : "Public ads" }
    private var bodySize: CGFloat { largeText ? 19 : 15 }
    private var titleSize: CGFloat { largeText ? 29 : 23 }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView(showsIndicators: false) {
                Group {
                    switch conceptIndex {
                    case 1: identityFirst
                    case 2: catalogFirst
                    case 3: editorial
                    case 4: chronological
                    case 5: categorySliced
                    default: featuredLatest
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 12)
                .padding(.bottom, 34)
            }
            .background(Color.ppBackground)
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .environment(\.layoutDirection, isRTL ? .rightToLeft : .leftToRight)
        .preferredColorScheme(isDark ? .dark : .light)
        .environment(\.dynamicTypeSize, largeText ? .xxxLarge : .large)
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Image(systemName: "chevron.backward")
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 44)
                .foregroundStyle(Color.ppTextPrimary)
            Spacer()
            Text(pageTitle)
                .font(.custom("Beiruti-Bold", size: 18, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .background(Color.ppBackground)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.ppSeparator.opacity(0.55)).frame(height: 0.5)
        }
    }

    private var identityFirst: some View {
        VStack(alignment: .leading, spacing: 20) {
            identityMasthead
            aboutSurface
            sectionHeading(postsTitle, count: posts.count)
            gallery(posts)
        }
    }

    private var catalogFirst: some View {
        VStack(alignment: .leading, spacing: 18) {
            compactIdentity
            sectionHeading(postsTitle, count: posts.count)
            gallery(posts)
            aboutSurface
        }
    }

    private var editorial: some View {
        VStack(alignment: .leading, spacing: 22) {
            identityMasthead
            VStack(alignment: .leading, spacing: 10) {
                Text(isRTL ? "نبذة عني" : "About")
                    .font(.custom("Beiruti-Bold", size: 20, relativeTo: .title3))
                    .foregroundStyle(Color.ppTextPrimary)
                Text(about)
                    .font(.custom("Beiruti-Regular", size: bodySize, relativeTo: .body))
                    .lineSpacing(5)
                    .foregroundStyle(Color.ppTextSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 7) {
                    Image(systemName: "mappin.and.ellipse")
                        .font(.system(size: 12, weight: .medium))
                    Text(country)
                        .font(.custom("Beiruti-Medium", size: bodySize - 1, relativeTo: .subheadline))
                }
                .foregroundStyle(Color.ppTextTertiary)
            }
            .padding(.vertical, 4)
            Rectangle().fill(Color.ppSeparator).frame(height: 0.5)
            sectionHeading(postsTitle, count: posts.count)
            gallery(posts)
        }
    }

    private var chronological: some View {
        VStack(alignment: .leading, spacing: 18) {
            compactIdentity
            sectionHeading(isRTL ? "أحدث الإعلانات" : "Latest ads", count: posts.count)
            LazyVStack(spacing: 14) {
                ForEach(posts) { post in
                    streamRow(post)
                }
            }
        }
    }

    private var categorySliced: some View {
        VStack(alignment: .leading, spacing: 18) {
            identityMasthead
            categorySelector
            sectionHeading(postsTitle, count: filteredPosts.count)
            if filteredPosts.isEmpty {
                emptyCategory
            } else {
                gallery(filteredPosts)
            }
        }
    }

    private var featuredLatest: some View {
        VStack(alignment: .leading, spacing: 18) {
            identityMasthead
            sectionHeading(isRTL ? "أحدث إعلان" : "Latest listing", count: 1)
            featuredPost(posts[0])
            sectionHeading(isRTL ? "المزيد من الإعلانات" : "More public ads", count: posts.count - 1)
            gallery(Array(posts.dropFirst()))
        }
    }

    private var identityMasthead: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                avatar(size: 78)
                VStack(alignment: .leading, spacing: 4) {
                    Text(displayName)
                        .font(.custom("Beiruti-Bold", size: titleSize, relativeTo: .title2))
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 12, weight: .medium))
                        Text(country)
                            .font(.custom("Beiruti-Medium", size: bodySize - 1, relativeTo: .subheadline))
                    }
                    .foregroundStyle(Color.ppTextSecondary)
                }
                Spacer(minLength: 0)
            }
            Text(about)
                .font(.custom("Beiruti-Regular", size: bodySize, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .lineSpacing(3)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.ppSurfaceBorder, lineWidth: 0.7))
    }

    private var compactIdentity: some View {
        HStack(spacing: 11) {
            avatar(size: 44)
            VStack(alignment: .leading, spacing: 1) {
                Text(displayName)
                    .font(.custom("Beiruti-Bold", size: 19, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(1)
                Text(country)
                    .font(.custom("Beiruti-Medium", size: bodySize - 2, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.ppTextTertiary)
        }
        .padding(.vertical, 8)
    }

    private var aboutSurface: some View {
        HStack(alignment: .top, spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(Color.ppPrimary).frame(width: 3)
            VStack(alignment: .leading, spacing: 5) {
                Text(isRTL ? "نبذة" : "About")
                    .font(.custom("Beiruti-Bold", size: 16, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                Text(about)
                    .font(.custom("Beiruti-Regular", size: bodySize - 1, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineSpacing(3)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var categorySelector: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(["All", "Birds", "Cats"], id: \.self) { category in
                    Button {
                        selectedCategory = category
                    } label: {
                        Text(category == "All" ? (isRTL ? "الكل" : "All") :
                                category == "Birds" ? (isRTL ? "طيور" : "Birds") :
                                (isRTL ? "قطط" : "Cats"))
                            .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                            .foregroundStyle(selectedCategory == category ? Color.white : Color.ppTextSecondary)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 40)
                            .background(selectedCategory == category ? Color.ppPrimary : Color.ppSurface,
                                        in: Capsule())
                            .overlay(Capsule().stroke(selectedCategory == category ? Color.clear : Color.ppSurfaceBorder, lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var filteredPosts: [PPProfilePreviewPost] {
        selectedCategory == "All" ? posts : posts.filter { $0.category == selectedCategory }
    }

    private var emptyCategory: some View {
        VStack(spacing: 8) {
            Image(systemName: "pawprint")
                .font(.system(size: 28, weight: .regular))
                .foregroundStyle(Color.ppTextTertiary)
            Text(isRTL ? "لا توجد إعلانات في هذا التصنيف" : "No ads in this category")
                .font(.custom("Beiruti-Medium", size: bodySize, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 38)
    }

    private func sectionHeading(_ title: String, count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.custom("Beiruti-Bold", size: 20, relativeTo: .title3))
                .foregroundStyle(Color.ppTextPrimary)
            Spacer()
            Text(String(count))
                .font(.custom("Beiruti-Medium", size: 13, relativeTo: .caption))
                .foregroundStyle(Color.ppTextTertiary)
        }
    }

    private func gallery(_ items: [PPProfilePreviewPost]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
            ForEach(items) { post in
                listingTile(post)
            }
        }
    }

    private func listingTile(_ post: PPProfilePreviewPost) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            postImage(post)
                .frame(height: largeText ? 158 : 142)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(post.title)
                .font(.custom("Beiruti-Bold", size: largeText ? 18 : 16, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(1)
            Text(post.price)
                .font(.custom("Beiruti-Bold", size: largeText ? 17 : 15, relativeTo: .subheadline))
                .foregroundStyle(Color.ppPrimary)
                .lineLimit(1)
        }
        .padding(8)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.ppSurfaceBorder, lineWidth: 0.7))
    }

    private func streamRow(_ post: PPProfilePreviewPost) -> some View {
        HStack(spacing: 12) {
            postImage(post)
                .frame(width: 138, height: 126)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text(post.title)
                    .font(.custom("Beiruti-Bold", size: 18, relativeTo: .headline))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(2)
                Text(post.subtitle)
                    .font(.custom("Beiruti-Medium", size: 13, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                Spacer(minLength: 0)
                Text(post.price)
                    .font(.custom("Beiruti-Bold", size: 17, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(9)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.ppSurfaceBorder, lineWidth: 0.7))
    }

    private func featuredPost(_ post: PPProfilePreviewPost) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            postImage(post)
                .frame(height: 300)
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(post.title)
                        .font(.custom("Beiruti-Bold", size: 22, relativeTo: .title2))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(post.subtitle)
                        .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                }
                Spacer()
                Text(post.price)
                    .font(.custom("Beiruti-Bold", size: 18, relativeTo: .headline))
                    .foregroundStyle(Color.ppPrimary)
            }
        }
        .padding(10)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.ppSurfaceBorder, lineWidth: 0.7))
    }

    private func postImage(_ post: PPProfilePreviewPost) -> some View {
        GeometryReader { proxy in
            Image(post.image)
                .resizable()
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "pawprint.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .padding(8)
                        .background(Color.black.opacity(0.30), in: Circle())
                        .padding(8)
                }
        }
    }

    private func avatar(size: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color.ppPrimary.opacity(0.10))
            Image("maleNew")
                .resizable()
                .scaledToFill()
                .clipShape(Circle())
            Circle().stroke(Color.ppSurfaceBorder, lineWidth: 1)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

private struct PPProfilePreviewPost: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let price: String
    let image: String
    let category: String

    init(title: String, subtitle: String, price: String, image: String, category: String) {
        self.id = title
        self.title = title
        self.subtitle = subtitle
        self.price = price
        self.image = image
        self.category = category
    }
}

// MARK: - Production public other-user profile

private struct PPPublicUserProfileIdentity {
    let uid: String
    let displayName: String
    let about: String
    let avatarURL: URL?
    let countryName: String

    init?(record: [String: Any]) {
        let uid = (record["uid"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (record["displayName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !uid.isEmpty, !name.isEmpty else { return nil }
        self.uid = uid
        self.displayName = name
        self.about = (record["about"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawAvatar = (record["avatarURL"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: rawAvatar), ["https", "http"].contains(url.scheme?.lowercased() ?? "") {
            self.avatarURL = url
        } else {
            self.avatarURL = nil
        }
        let publicCountry = (record["countryName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let countryID = (record["countryID"] as? NSNumber)?.intValue ?? 0
        self.countryName = publicCountry.isEmpty
            ? CountryModel.profileCountryName(forID: countryID)
            : publicCountry
    }
}

private func PPPublicProfileText(_ key: String, arabic: String, english: String) -> String {
    PPPetAdLocalization.text(key, fallback: Language.isRTL() ? arabic : english)
}

@MainActor
private final class PPPublicUserProfileStore: ObservableObject {
    @Published private(set) var profile: PPPublicUserProfileIdentity?
    @Published private(set) var profileLoading = true
    @Published private(set) var profileError: String?
    @Published private(set) var ads: [PetAd] = []
    @Published private(set) var adsLoading = true
    @Published private(set) var adsError: String?

    let userID: String
    private var profileRequestID = UUID()
    private var adsRequestID = UUID()
    private var didStart = false

    init(userID: String) {
        self.userID = userID.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func loadIfNeeded() {
        guard !didStart else { return }
        didStart = true
        loadProfile()
        loadAds()
    }

    func retryProfile() { loadProfile() }
    func retryAds() { loadAds() }

    private func loadProfile() {
        guard !userID.isEmpty else {
            profileLoading = false
            profileError = PPPublicProfileText("public_profile_unavailable", arabic: "هذا الملف الشخصي غير متاح", english: "This public profile is unavailable")
            return
        }
        let requestID = UUID()
        profileRequestID = requestID
        profileLoading = true
        profileError = nil
        UserManager.shared().fetchPublicProfile(uid: userID) { [weak self] record, error in
            DispatchQueue.main.async {
                guard let self, self.profileRequestID == requestID else { return }
                self.profileLoading = false
                if let error {
                    self.profile = nil
                    self.profileError = error.localizedDescription
                    return
                }
                guard let record,
                      let identity = PPPublicUserProfileIdentity(record: record),
                      identity.uid == self.userID else {
                    self.profile = nil
                    self.profileError = PPPublicProfileText("public_profile_unavailable", arabic: "هذا الملف الشخصي غير متاح", english: "This public profile is unavailable")
                    return
                }
                self.profile = identity
            }
        }
    }

    private func loadAds() {
        guard !userID.isEmpty else {
            adsLoading = false
            adsError = PPPublicProfileText("public_profile_ads_error", arabic: "تعذر تحميل الإعلانات العامة", english: "Could not load public ads")
            return
        }
        let requestID = UUID()
        adsRequestID = requestID
        adsLoading = true
        adsError = nil
        PetAdManager.shared().fetchPublicVisibleAds(userID: userID) { [weak self] ads, error in
            DispatchQueue.main.async {
                guard let self, self.adsRequestID == requestID else { return }
                self.adsLoading = false
                if let error {
                    self.ads = []
                    self.adsError = error.localizedDescription
                    return
                }
                self.ads = (ads ?? []).filter { $0.ownerID == self.userID }
                self.adsError = nil
            }
        }
    }
}

@objc(PPPublicUserProfileHostingController)
public final class PPPublicUserProfileHostingController: UIViewController {
    private let userID: String
    private var host: UIHostingController<PPPublicUserProfileView>?
    private var previousNavigationBarHidden = false

    @objc public init(userID: String) {
        self.userID = userID.trimmingCharacters(in: .whitespacesAndNewlines)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("PPPublicUserProfileHostingController is programmatic.")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.ppBackground
        let root = PPPublicUserProfileView(
            store: PPPublicUserProfileStore(userID: userID),
            onBack: { [weak self] in self?.pp_closeProfile() },
            onOpenAd: { [weak self] ad in
                guard let self else { return }
                PPPetAdViewerLegacyBridge.openPetAd(ad, from: self)
            }
        )
        let controller = UIHostingController(rootView: root)
        controller.view.backgroundColor = .clear
        addChild(controller)
        view.addSubview(controller.view)
        controller.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            controller.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            controller.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            controller.view.topAnchor.constraint(equalTo: view.topAnchor),
            controller.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        controller.didMove(toParent: self)
        host = controller
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        previousNavigationBarHidden = navigationController?.isNavigationBarHidden ?? false
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent || isBeingDismissed {
            navigationController?.setNavigationBarHidden(previousNavigationBarHidden, animated: animated)
        }
    }

    private func pp_closeProfile() {
        if let navigationController, navigationController.viewControllers.first != self {
            navigationController.popViewController(animated: true)
        } else if presentingViewController != nil || navigationController?.presentingViewController != nil {
            dismiss(animated: true)
        } else {
            navigationController?.popViewController(animated: true)
        }
    }
}

@MainActor
private struct PPPublicUserProfileView: View {
    @StateObject private var store: PPPublicUserProfileStore
    let onBack: () -> Void
    let onOpenAd: (PetAd) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        store: PPPublicUserProfileStore,
        onBack: @escaping () -> Void,
        onOpenAd: @escaping (PetAd) -> Void
    ) {
        _store = StateObject(wrappedValue: store)
        self.onBack = onBack
        self.onOpenAd = onOpenAd
    }

    var body: some View {
        VStack(spacing: 0) {
            navigationBar
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 22) {
                    profileSection
                    adsSection
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, 36)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .background(Color.ppBackground)
        }
        .background(Color.ppBackground.ignoresSafeArea())
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .task { store.loadIfNeeded() }
        .accessibilityIdentifier("pp.publicProfile.screen")
    }

    private var navigationBar: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PPPublicProfileText("back", arabic: "رجوع", english: "Back"))
            Spacer(minLength: 8)
            Text(PPPublicProfileText("public_profile_title", arabic: "الملف الشخصي", english: "Public profile"))
                .font(.custom("Beiruti-Bold", size: 18, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
            Spacer(minLength: 8)
            Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .background(Color.ppBackground)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.ppSeparator.opacity(0.55)).frame(height: 0.5)
        }
    }

    @ViewBuilder
    private var profileSection: some View {
        if store.profileLoading {
            profileSkeleton
        } else if let profile = store.profile {
            identityMasthead(profile)
        } else {
            profileErrorState
        }
    }

    private func identityMasthead(_ profile: PPPublicUserProfileIdentity) -> some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center, spacing: 14) {
                avatar(profile, size: 76)
                VStack(alignment: .leading, spacing: 5) {
                    Text(profile.displayName)
                        .font(.custom("Beiruti-Bold", size: dynamicTypeSize.isAccessibilitySize ? 25 : 23, relativeTo: .title2))
                        .foregroundStyle(Color.ppTextPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if !profile.countryName.isEmpty {
                        Label(profile.countryName, systemImage: "mappin.and.ellipse")
                            .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                            .foregroundStyle(Color.ppTextSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            if !profile.about.isEmpty {
                Text(profile.about)
                    .font(.custom("Beiruti-Regular", size: 15, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.ppSurfaceBorder, lineWidth: 0.7)
                .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private func avatar(_ profile: PPPublicUserProfileIdentity, size: CGFloat) -> some View {
        Group {
            if let url = profile.avatarURL {
                AppRemoteImage(
                    url: url,
                    cacheKey: profile.uid,
                    displaySize: CGSize(width: size, height: size),
                    contentMode: .fill,
                    showsRetryAction: false
                ) {
                    avatarPlaceholder(size: size)
                } failurePlaceholder: {
                    avatarPlaceholder(size: size)
                }
            } else {
                avatarPlaceholder(size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.ppSurfaceBorder, lineWidth: 1))
        .accessibilityHidden(true)
    }

    private func avatarPlaceholder(size: CGFloat) -> some View {
        ZStack {
            Circle().fill(Color.ppPrimary.opacity(0.10))
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: size * 0.48, weight: .regular))
                .foregroundStyle(Color.ppPrimary)
        }
        .frame(width: size, height: size)
    }

    private var profileSkeleton: some View {
        HStack(spacing: 14) {
            Circle().fill(Color.ppSurfaceBorder.opacity(0.55)).frame(width: 76, height: 76)
            VStack(alignment: .leading, spacing: 9) {
                RoundedRectangle(cornerRadius: 5).fill(Color.ppSurfaceBorder.opacity(0.55)).frame(width: 150, height: 18)
                RoundedRectangle(cornerRadius: 5).fill(Color.ppSurfaceBorder.opacity(0.4)).frame(width: 105, height: 13)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .redacted(reason: .placeholder)
        .accessibilityLabel(PPPublicProfileText("public_profile_loading", arabic: "جارٍ تحميل الملف الشخصي", english: "Loading public profile"))
    }

    private var profileErrorState: some View {
        VStack(alignment: .leading, spacing: 9) {
            Label(PPPublicProfileText("public_profile_unavailable", arabic: "هذا الملف الشخصي غير متاح", english: "This public profile is unavailable"), systemImage: "person.crop.circle.badge.exclamationmark")
                .font(.custom("Beiruti-Bold", size: 17, relativeTo: .headline))
                .foregroundStyle(Color.ppTextPrimary)
            Button(action: store.retryProfile) {
                Text(PPPublicProfileText("try_again", arabic: "حاول مرة أخرى", english: "Try again"))
                    .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppPrimary)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var adsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text(PPPublicProfileText("public_profile_ads", arabic: "الإعلانات العامة", english: "Public ads"))
                    .font(.custom("Beiruti-Bold", size: 20, relativeTo: .title3))
                    .foregroundStyle(Color.ppTextPrimary)
                Spacer(minLength: 8)
                if !store.adsLoading && store.adsError == nil {
                    Text(store.ads.count.formatted())
                        .font(.custom("Beiruti-Medium", size: 13, relativeTo: .caption))
                        .foregroundStyle(Color.ppTextTertiary)
                }
            }
            if store.adsLoading {
                adsSkeleton
            } else if store.adsError != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text(PPPublicProfileText("public_profile_ads_error", arabic: "تعذر تحميل الإعلانات العامة", english: "Could not load public ads"))
                        .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                        .foregroundStyle(Color.ppTextSecondary)
                    Button(action: store.retryAds) {
                        Text(PPPublicProfileText("try_again", arabic: "حاول مرة أخرى", english: "Try again"))
                            .font(.custom("Beiruti-Medium", size: 14, relativeTo: .subheadline))
                            .foregroundStyle(Color.ppPrimary)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else if store.ads.isEmpty {
                VStack(spacing: 9) {
                    Image(systemName: "pawprint")
                        .font(.system(size: 26, weight: .regular))
                        .foregroundStyle(Color.ppTextTertiary)
                    Text(PPPublicProfileText("public_profile_ads_empty", arabic: "لا توجد إعلانات عامة حتى الآن", english: "No public ads yet"))
                        .font(.custom("Beiruti-Medium", size: 15, relativeTo: .body))
                        .foregroundStyle(Color.ppTextSecondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 32)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
                    ForEach(store.ads, id: \.adID) { ad in
                        publicAdCard(ad)
                    }
                }
            }
        }
    }

    private var adsSkeleton: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 14) {
            ForEach(0..<4, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.ppSurfaceBorder.opacity(0.45))
                    .aspectRatio(0.76, contentMode: .fit)
                    .redacted(reason: .placeholder)
            }
        }
        .accessibilityLabel(PPPublicProfileText("public_profile_loading", arabic: "جارٍ تحميل الملف الشخصي", english: "Loading public profile"))
    }

    private func publicAdCard(_ ad: PetAd) -> some View {
        let imageURL = ad.imageURLs?.first.flatMap { URL(string: $0) }
        let model = PPUniversalCardModel(
            id: ad.adID,
            title: ad.adTitle ?? PPPublicProfileText("pet_ad_viewer_untitled_ad", arabic: "إعلان بدون عنوان", english: "Untitled ad"),
            subtitle: ad.locationName,
            imageURL: imageURL,
            priceText: ad.formattedPrice,
            currencyCode: "QAR",
            isOwner: false,
            isPubliclyVisible: true,
            preferredAspectRatio: 0.98
        )
        let actions = PPUniversalCardActions(onTap: { _ in onOpenAd(ad) })
        return PPUniversalCardView(
            model: model,
            context: .ads,
            layout: .pinterest,
            actions: actions
        )
        .frame(maxWidth: .infinity)
        .id(ad.adID)
    }
}
