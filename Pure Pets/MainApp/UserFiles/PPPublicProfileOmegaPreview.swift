import SwiftUI
import UIKit
import FirebaseFunctions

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

    var isOfficialStore: Bool {
        uid == ChatThreadModel.purePetsOfficialSupportUserID()
    }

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

private struct PPPublicProfileAlert: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

@MainActor
private final class PPPublicUserProfileStore: ObservableObject {
    @Published private(set) var profile: PPPublicUserProfileIdentity?
    @Published private(set) var profileLoading = true
    @Published private(set) var profileError: String?
    @Published private(set) var ads: [PetAd] = []
    @Published private(set) var adsLoading = true
    @Published private(set) var adsError: String?
    @Published private(set) var ownerRatingValue = 0.0
    @Published private(set) var ownerReviewCount = 0
    @Published private(set) var ratingSummaryLoaded = false
    @Published private(set) var isCheckingOwnerRatingEligibility = false
    @Published private(set) var isSubmittingOwnerReview = false
    @Published private(set) var isStartingOwnerChat = false
    @Published private(set) var hasExistingOwnerReview = false
    @Published private(set) var canRateOwner = false
    @Published var selectedRating = 0
    @Published var reviewComment = ""
    @Published var showsRatingSheet = false
    @Published var alert: PPPublicProfileAlert?

    let userID: String
    private var profileRequestID = UUID()
    private var adsRequestID = UUID()
    private var ratingSummaryRequestID = UUID()
    private var didStart = false

    var isOwnProfile: Bool {
        let currentID = PPPetAdViewerLegacyBridge.currentUserID() ?? ""
        return !currentID.isEmpty && currentID == userID
    }

    var isOfficialStore: Bool {
        userID == ChatThreadModel.purePetsOfficialSupportUserID()
    }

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

    func showMessageError(_ error: NSError? = nil) {
        let fallbackTitle = PPPublicProfileText(
            "public_profile_message_error_title",
            arabic: "تعذر بدء المحادثة",
            english: "Couldn't start conversation"
        )
        let fallbackMessage = PPPublicProfileText(
            "public_profile_message_error_message",
            arabic: "حاول مرة أخرى بعد قليل.",
            english: "Please try again in a moment."
        )

        let title = error.map {
            PPFirebaseSessionBridge.publicChatTitle(forError: $0)
        } ?? fallbackTitle
        let message = error.map {
            PPFirebaseSessionBridge.publicChatMessage(
                forError: $0,
                fallbackKey: "chat_start_failed_message"
            )
        } ?? fallbackMessage

        alert = PPPublicProfileAlert(title: title, message: message)
    }

    func setOwnerChatLoading(_ isLoading: Bool) {
        isStartingOwnerChat = isLoading
    }

    func loadOwnerRatingSummary() {
        guard !userID.isEmpty, PPPetAdViewerLegacyBridge.isSignedIn() else { return }
        let requestID = UUID()
        ratingSummaryRequestID = requestID
        Functions.functions(region: "us-central1")
            .httpsCallable("getProviderReviewSummaries")
            .call(["providerIDs": [userID]]) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self, self.ratingSummaryRequestID == requestID else { return }
                    guard error == nil,
                          let payload = result?.data as? [String: Any],
                          let summaries = payload["summaries"] as? [String: Any],
                          let summary = summaries[self.userID] as? [String: Any] else {
                        return
                    }
                    self.ownerRatingValue = min(
                        max((summary["providerRatingValue"] as? NSNumber)?.doubleValue ?? 0, 0),
                        5
                    )
                    self.ownerReviewCount = max(
                        (summary["providerReviewCount"] as? NSNumber)?.intValue ?? 0,
                        0
                    )
                    self.ratingSummaryLoaded = true
                }
            }
    }

    func beginOwnerRating() {
        guard !isOwnProfile,
              !isOfficialStore,
              !userID.isEmpty,
              !isCheckingOwnerRatingEligibility,
              !isSubmittingOwnerReview else { return }

        ratingSummaryRequestID = UUID()
        isCheckingOwnerRatingEligibility = true
        Functions.functions(region: "us-central1")
            .httpsCallable("getProviderReviewEligibility")
            .call(["providerID": userID]) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isCheckingOwnerRatingEligibility = false
                    guard error == nil, let data = result?.data as? [String: Any] else {
                        self.alert = PPPublicProfileAlert(
                            title: PPPublicProfileText("public_profile_rating_check_error_title", arabic: "التقييم غير متاح", english: "Rating unavailable"),
                            message: PPPublicProfileText("public_profile_rating_check_error_message", arabic: "تعذر التحقق من أهلية التقييم. حاول مرة أخرى.", english: "We couldn't verify your rating eligibility. Please try again.")
                        )
                        return
                    }

                    self.ownerRatingValue = min(
                        max((data["providerRatingValue"] as? NSNumber)?.doubleValue ?? self.ownerRatingValue, 0),
                        5
                    )
                    self.ownerReviewCount = max(
                        (data["providerReviewCount"] as? NSNumber)?.intValue ?? self.ownerReviewCount,
                        0
                    )
                    self.ratingSummaryLoaded = true
                    self.canRateOwner = data["eligible"] as? Bool ?? false
                    self.hasExistingOwnerReview = data["hasReview"] as? Bool ?? false

                    guard self.canRateOwner else {
                        self.alert = PPPublicProfileAlert(
                            title: PPPublicProfileText("public_profile_rating_purchase_required_title", arabic: "يلزم وجود عملية شراء موثقة", english: "Verified purchase required"),
                            message: PPPublicProfileText("public_profile_rating_purchase_required", arabic: "يمكنك تقييم صاحب الإعلان بعد إتمام عملية شراء موثقة منه.", english: "You can rate this owner after completing a verified marketplace purchase from them.")
                        )
                        return
                    }

                    self.selectedRating = min(max((data["rating"] as? NSNumber)?.intValue ?? 0, 0), 5)
                    self.reviewComment = data["comment"] as? String ?? ""
                    self.showsRatingSheet = true
                }
            }
    }

    func submitOwnerRating() {
        guard canRateOwner,
              !isOwnProfile,
              !isOfficialStore,
              (1...5).contains(selectedRating),
              !isSubmittingOwnerReview else { return }

        isSubmittingOwnerReview = true
        Functions.functions(region: "us-central1")
            .httpsCallable("submitProviderReview")
            .call([
                "providerID": userID,
                "rating": selectedRating,
                "comment": reviewComment.trimmingCharacters(in: .whitespacesAndNewlines),
                "platform": "ios"
            ]) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.isSubmittingOwnerReview = false
                    guard error == nil,
                          let payload = result?.data as? [String: Any],
                          payload["ok"] as? Bool == true,
                          payload["verifiedPurchase"] as? Bool == true else {
                        self.alert = PPPublicProfileAlert(
                            title: PPPublicProfileText("public_profile_rating_error_title", arabic: "تعذر إرسال التقييم", english: "Couldn't submit rating"),
                            message: PPPublicProfileText("public_profile_rating_error_message", arabic: "حاول مرة أخرى بعد قليل.", english: "Please try again in a moment.")
                        )
                        return
                    }

                    self.showsRatingSheet = false
                    self.hasExistingOwnerReview = true
                    self.alert = PPPublicProfileAlert(
                        title: PPPublicProfileText("public_profile_rating_success_title", arabic: "تم إرسال التقييم", english: "Rating submitted"),
                        message: PPPublicProfileText("public_profile_rating_success_message", arabic: "شكراً لمشاركة تجربتك بعد عملية شراء موثقة.", english: "Thank you for sharing your verified purchase experience.")
                    )
                    self.loadOwnerRatingSummary()
                }
            }
    }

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
                if !identity.isOfficialStore {
                    self.loadOwnerRatingSummary()
                }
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
    private let sourceAd: PetAd?
    private var host: UIHostingController<PPPublicUserProfileView>?
    private var profileStore: PPPublicUserProfileStore?
    private var previousNavigationBarHidden = false

    @objc public init(userID: String) {
        self.userID = userID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.sourceAd = nil
        super.init(nibName: nil, bundle: nil)
    }

    public init(userID: String, sourceAd: PetAd?) {
        let normalizedUserID = userID.trimmingCharacters(in: .whitespacesAndNewlines)
        self.userID = normalizedUserID

        if let sourceAd {
            self.sourceAd = sourceAd
        } else {
            self.sourceAd = nil
        }

        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("PPPublicUserProfileHostingController is programmatic.")
    }

    public override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor.ppBackground
        let profileStore = PPPublicUserProfileStore(userID: userID)
        self.profileStore = profileStore
        let root = PPPublicUserProfileView(
            store: profileStore,
            onBack: { [weak self] in self?.pp_closeProfile() },
            onMessageOwner: { [weak self] in self?.pp_messageOwner() },
            onRateOwner: { [weak self] in self?.pp_rateOwner() },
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

    private func pp_performAuthenticatedAction(_ action: @escaping () -> Void) {
        guard PPPetAdViewerLegacyBridge.isSignedIn() else {
            PPPetAdViewerLegacyBridge.presentSignIn(from: self) { [weak self] didSignIn in
                guard let self, didSignIn else { return }
                DispatchQueue.main.async {
                    if self.profileStore?.isOfficialStore != true {
                        self.profileStore?.loadOwnerRatingSummary()
                    }
                    action()
                }
            }
            return
        }
        action()
    }

    private func pp_messageOwner() {
        guard !userID.isEmpty,
              userID != (PPPetAdViewerLegacyBridge.currentUserID() ?? "") else { return }

        pp_performAuthenticatedAction { [weak self] in
            guard let self, let store = self.profileStore else { return }
            if store.isOfficialStore {
                PPPetAdViewerLegacyBridge.openOfficialSupportChat(from: self)
                return
            }
            guard !store.isStartingOwnerChat else { return }
            store.setOwnerChatLoading(true)
            PPPetAdViewerLegacyBridge.fetchOwner(id: self.userID) { [weak self] user, error in
                guard let self else { return }
                guard error == nil, let user else {
                    DispatchQueue.main.async { [weak self] in
                        self?.profileStore?.setOwnerChatLoading(false)
                    }
                    self.pp_showMessageError(error as NSError?)
                    return
                }

                let finishChat: @Sendable (Error?) -> Void = { [weak self] chatError in
                    DispatchQueue.main.async { [weak self] in
                        guard let self else { return }
                        self.profileStore?.setOwnerChatLoading(false)
                        if let chatError {
                            self.pp_showMessageError(chatError as NSError)
                        }
                    }
                }

                if let sourceAd = self.sourceAd {
                    PPPetAdViewerLegacyBridge.openChat(
                        for: user,
                        ad: sourceAd,
                        from: self,
                        completion: finishChat
                    )
                } else {
                    PPPetAdViewerLegacyBridge.openChat(
                        for: user,
                        from: self,
                        completion: finishChat
                    )
                }
            }
        }
    }

    private func pp_rateOwner() {
        guard !userID.isEmpty,
              userID != (PPPetAdViewerLegacyBridge.currentUserID() ?? "") else { return }
        pp_performAuthenticatedAction { [weak self] in
            self?.profileStore?.beginOwnerRating()
        }
    }

    private func pp_showMessageError(_ error: NSError? = nil) {
        DispatchQueue.main.async { [weak self] in
            self?.profileStore?.showMessageError(error)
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
    let onMessageOwner: () -> Void
    let onRateOwner: () -> Void
    let onOpenAd: (PetAd) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        store: PPPublicUserProfileStore,
        onBack: @escaping () -> Void,
        onMessageOwner: @escaping () -> Void,
        onRateOwner: @escaping () -> Void,
        onOpenAd: @escaping (PetAd) -> Void
    ) {
        _store = StateObject(wrappedValue: store)
        self.onBack = onBack
        self.onMessageOwner = onMessageOwner
        self.onRateOwner = onRateOwner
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
        .sheet(isPresented: $store.showsRatingSheet) {
            PPPublicProfileRatingSheet(store: store)
        }
        .alert(item: $store.alert) { alert in
            Alert(
                title: Text(alert.title),
                message: Text(alert.message),
                dismissButton: .default(Text(PPPublicProfileText("ok", arabic: "حسنًا", english: "OK")))
            )
        }
        .accessibilityIdentifier("pp.publicProfile.screen")
    }

    private var navigationBar: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.ppTextPrimary)
                    .frame(width: 44, height: 44)
                    .background(Color.ppSurface, in: Circle())
                    .overlay(Circle().stroke(Color.ppSurfaceBorder, lineWidth: 0.8))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(PPPublicProfileText("back", arabic: "رجوع", english: "Back"))
            Spacer(minLength: 8)
            Text(store.isOfficialStore
                 ? PPPublicProfileText("public_profile_store_title", arabic: "متجر بيور بتس", english: "Pure Pets Store")
                 : PPPublicProfileText("public_profile_owner_title", arabic: "صاحب الإعلان", english: "Pet owner"))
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
        VStack(alignment: .leading, spacing: 17) {
            HStack(alignment: .center, spacing: 14) {
                avatar(profile, size: 86)
                VStack(alignment: .leading, spacing: 6) {
                    Text(profile.isOfficialStore
                         ? PPPublicProfileText("public_profile_official_store_role", arabic: "المتجر الرسمي", english: "OFFICIAL STORE")
                         : PPPublicProfileText("public_profile_owner_role", arabic: "صاحب الإعلان", english: "PET AD OWNER"))
                        .font(.custom("Beiruti-Bold", size: 12, relativeTo: .caption))
                        .foregroundStyle(Color.ppPrimary)
                        .tracking(0.35)

                    if profile.isOfficialStore {
                        Text("متجر بيور بتس")
                            .font(.custom("Beiruti-Bold", size: dynamicTypeSize.isAccessibilitySize ? 25 : 23, relativeTo: .title2))
                            .foregroundStyle(Color.ppTextPrimary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Pure Pets Store")
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                            .tracking(0.2)
                            .foregroundStyle(Color.ppTextSecondary)
                            .environment(\.layoutDirection, .leftToRight)
                    } else {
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
                }
                Spacer(minLength: 0)
            }

            if profile.isOfficialStore {
                Text(PPPublicProfileText(
                    "public_profile_official_store_description",
                    arabic: "تصفّح إعلانات المتجر وتواصل مع فريق الدعم مباشرة من داخل التطبيق.",
                    english: "Browse store listings and contact our support team directly in the app."
                ))
                .font(.custom("Beiruti-Regular", size: 15, relativeTo: .body))
                .foregroundStyle(Color.ppTextSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            } else if !profile.about.isEmpty {
                Text(profile.about)
                    .font(.custom("Beiruti-Regular", size: 15, relativeTo: .body))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 10) {
                if !store.adsLoading && store.adsError == nil {
                    HStack(spacing: 5) {
                        Image(systemName: "pawprint.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Color.ppTextTertiary)
                            .accessibilityHidden(true)
                        Text(store.ads.count.formatted())
                            .font(.custom("Beiruti-Bold", size: 13, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextPrimary)
                        Text(PPPublicProfileText("public_profile_ads_metric_label", arabic: "إعلان عام", english: "public ads"))
                            .font(.custom("Beiruti-Medium", size: 12, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)
                    }
                }

                if profile.isOfficialStore {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack(spacing: 7) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(Color.ppPrimary)
                                .accessibilityHidden(true)
                            Text(PPPublicProfileText(
                                "public_profile_official_account",
                                arabic: "الحساب الرسمي لبيور بتس",
                                english: "Official Pure Pets account"
                            ))
                            .font(.custom("Beiruti-Medium", size: 13, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)
                        }
                        HStack(spacing: 7) {
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.ppTextTertiary)
                                .accessibilityHidden(true)
                            Text(PPPublicProfileText(
                                "public_profile_official_support",
                                arabic: "دعم العملاء عبر المحادثة داخل التطبيق",
                                english: "Customer support through in-app chat"
                            ))
                            .font(.custom("Beiruti-Medium", size: 13, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                } else if store.ratingSummaryLoaded {
                    HStack(spacing: 5) {
                        Image(systemName: store.ownerReviewCount > 0 ? "star.fill" : "star")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(store.ownerReviewCount > 0 ? Color.ppPrimary : Color.ppTextTertiary)
                            .accessibilityHidden(true)
                        if store.ownerReviewCount > 0 {
                            Text(store.ownerRatingValue.formatted(
                                .number.precision(.fractionLength(1)).locale(Locale(identifier: Language.isRTL() ? "ar" : "en"))
                            ))
                            .font(.custom("Beiruti-Bold", size: 13, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextPrimary)
                            Text(store.ownerReviewCount.formatted())
                                .font(.custom("Beiruti-Bold", size: 12, relativeTo: .caption))
                                .foregroundStyle(Color.ppTextPrimary)
                            Text(PPPublicProfileText("public_profile_verified_reviews_label", arabic: "تقييم موثق", english: "verified reviews"))
                                .font(.custom("Beiruti-Medium", size: 12, relativeTo: .caption))
                                .foregroundStyle(Color.ppTextSecondary)
                        } else {
                            Text(PPPublicProfileText(
                                "public_profile_no_ratings",
                                arabic: "لا توجد تقييمات موثقة بعد",
                                english: "No verified ratings yet"
                            ))
                            .font(.custom("Beiruti-Medium", size: 12, relativeTo: .caption))
                            .foregroundStyle(Color.ppTextSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if !store.isOwnProfile {
                HStack(spacing: 10) {
                    Button(action: onMessageOwner) {
                        HStack(spacing: 8) {
                            if store.isStartingOwnerChat {
                                ProgressView().tint(Color.white)
                            } else {
                                Image(systemName: "bubble.left.and.bubble.right.fill")
                                    .font(.system(size: 14, weight: .semibold))
                                Text(profile.isOfficialStore
                                     ? PPPublicProfileText("public_profile_contact_store", arabic: "تواصل مع المتجر", english: "Contact the store")
                                     : PPPublicProfileText("public_profile_message_owner", arabic: "راسل صاحب الإعلان", english: "Message owner"))
                                    .font(.custom("Beiruti-Bold", size: 14, relativeTo: .subheadline))
                            }
                        }
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(store.isStartingOwnerChat)
                    .accessibilityLabel(profile.isOfficialStore
                        ? PPPublicProfileText("public_profile_contact_store", arabic: "تواصل مع المتجر", english: "Contact the store")
                        : PPPublicProfileText("public_profile_message_owner", arabic: "راسل صاحب الإعلان", english: "Message owner"))
                    .accessibilityIdentifier("pp.publicProfile.messageOwner")

                    if !profile.isOfficialStore {
                        Button(action: onRateOwner) {
                            HStack(spacing: 7) {
                                if store.isCheckingOwnerRatingEligibility {
                                    ProgressView()
                                        .tint(Color.ppPrimary)
                                } else {
                                    Image(systemName: "star")
                                        .font(.system(size: 15, weight: .semibold))
                                }
                                Text(PPPublicProfileText(
                                    store.hasExistingOwnerReview ? "public_profile_update_rating" : "public_profile_rate_owner",
                                    arabic: store.hasExistingOwnerReview ? "تحديث تقييمك" : "قيّم صاحب الإعلان",
                                    english: store.hasExistingOwnerReview ? "Update your rating" : "Rate owner"
                                ))
                                .font(.custom("Beiruti-Bold", size: 14, relativeTo: .subheadline))
                            }
                            .foregroundStyle(Color.ppPrimary)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Color.ppPrimary.opacity(0.08), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .stroke(Color.ppPrimary.opacity(0.22), lineWidth: 0.9)
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(store.isCheckingOwnerRatingEligibility || store.isSubmittingOwnerReview)
                        .opacity(store.isCheckingOwnerRatingEligibility || store.isSubmittingOwnerReview ? 0.72 : 1)
                        .accessibilityIdentifier("pp.publicProfile.rateOwner")
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.ppSurfaceBorder, lineWidth: 0.8)
                .allowsHitTesting(false)
        }
        .accessibilityIdentifier("pp.publicProfile.ownerHero")
    }

    @ViewBuilder
    private func avatar(_ profile: PPPublicUserProfileIdentity, size: CGFloat) -> some View {
        Group {
            if profile.isOfficialStore {
                ZStack {
                    Circle().fill(Color.ppPrimary.opacity(0.08))
                    Image("newlogo")
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.15)
                }
                .frame(width: size, height: size)
            } else if let url = profile.avatarURL {
                AppRemoteImage(
                    url: url,
                    cacheKey: profile.uid,
                    displaySize: CGSize(width: size, height: size),
                    contentMode: .fill,
                    showsRetryAction: false
                ) {
                    PPPeekabooAvatar(name: profile.displayName)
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
        VStack(alignment: .leading, spacing: 17) {
            HStack(spacing: 14) {
                Circle()
                    .fill(Color.ppSurfaceBorder.opacity(0.55))
                    .frame(width: 86, height: 86)
                VStack(alignment: .leading, spacing: 8) {
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.ppSurfaceBorder.opacity(0.45))
                        .frame(width: 82, height: 11)
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.ppSurfaceBorder.opacity(0.58))
                        .frame(width: 158, height: 21)
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.ppSurfaceBorder.opacity(0.4))
                        .frame(width: 96, height: 13)
                }
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 7) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.ppSurfaceBorder.opacity(0.42))
                    .frame(maxWidth: 255, minHeight: 13, maxHeight: 13)
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.ppSurfaceBorder.opacity(0.32))
                    .frame(maxWidth: 185, minHeight: 13, maxHeight: 13)
            }
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.ppSurfaceBorder.opacity(0.42))
                    .frame(width: 88, height: 13)
                RoundedRectangle(cornerRadius: 5)
                    .fill(Color.ppSurfaceBorder.opacity(0.35))
                    .frame(width: 118, height: 13)
                Spacer(minLength: 0)
            }
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 15)
                    .fill(Color.ppSurfaceBorder.opacity(0.48))
                    .frame(maxWidth: .infinity, minHeight: 50)
                RoundedRectangle(cornerRadius: 15)
                    .fill(Color.ppSurfaceBorder.opacity(0.38))
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(Color.ppSurfaceBorder, lineWidth: 0.8)
                .allowsHitTesting(false)
        }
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

@MainActor
private struct PPPublicProfileRatingSheet: View {
    @ObservedObject var store: PPPublicUserProfileStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var reviewCommentBinding: Binding<String> {
        Binding(
            get: { store.reviewComment },
            set: { store.reviewComment = String($0.prefix(600)) }
        )
    }

    private var ratingDescriptor: String {
        switch store.selectedRating {
        case 1: return PPPublicProfileText("rating_score_1_desc", arabic: "بحاجة إلى تحسين", english: "Needs improvement")
        case 2: return PPPublicProfileText("rating_score_2_desc", arabic: "مقبول", english: "Fair")
        case 3: return PPPublicProfileText("rating_score_3_desc", arabic: "جيد", english: "Good")
        case 4: return PPPublicProfileText("rating_score_4_desc", arabic: "تجربة ممتازة", english: "Great experience")
        case 5: return PPPublicProfileText("rating_score_5_desc", arabic: "استثنائي وموصى به", english: "Exceptional")
        default: return PPPublicProfileText("public_profile_rating_subtitle", arabic: "شارك تجربتك بعد عملية شراء موثقة من صاحب الإعلان.", english: "Share your experience after a verified purchase from this owner.")
        }
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            ratingForm
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        } else {
            ratingForm
        }
    }

    private var ratingForm: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(PPPublicProfileText("public_profile_rate_owner_title", arabic: "قيّم صاحب الإعلان", english: "Rate this owner"))
                        .font(.custom("Beiruti-Bold", size: 20, relativeTo: .headline))
                        .foregroundStyle(Color.ppTextPrimary)
                    Text(PPPublicProfileText("public_profile_rating_subtitle", arabic: "شارك تجربتك بعد عملية شراء موثقة من صاحب الإعلان.", english: "Share your experience after a verified purchase from this owner."))
                        .font(.custom("Beiruti-Regular", size: 13, relativeTo: .subheadline))
                        .foregroundStyle(Color.ppTextSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Button {
                    store.showsRatingSheet = false
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.ppTextSecondary)
                        .frame(width: 44, height: 44)
                        .background(Color.ppSurface, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(PPPublicProfileText("close", arabic: "إغلاق", english: "Close"))
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 12)

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(ratingDescriptor)
                            .font(.custom("Beiruti-Bold", size: 18, relativeTo: .headline))
                            .foregroundStyle(Color.ppTextPrimary)
                            .fixedSize(horizontal: false, vertical: true)

                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: dynamicTypeSize.isAccessibilitySize ? 2 : 5),
                            spacing: 8
                        ) {
                            ForEach(1...5, id: \.self) { value in
                                let selected = value <= store.selectedRating
                                Button {
                                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) {
                                        store.selectedRating = value
                                    }
                                } label: {
                                    VStack(spacing: 5) {
                                        Image(systemName: selected ? "star.fill" : "star")
                                            .font(.system(size: 21, weight: .semibold))
                                            .foregroundStyle(selected ? Color.ppPrimary : Color.ppTextSecondary)
                                        Text(value.formatted())
                                            .font(.custom("Beiruti-Bold", size: 14, relativeTo: .caption))
                                            .foregroundStyle(Color.ppTextPrimary)
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 62)
                                    .background(
                                        selected ? Color.ppPrimary.opacity(0.08) : Color.ppSurface,
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    )
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .stroke(selected ? Color.ppPrimary.opacity(0.42) : Color.ppSurfaceBorder, lineWidth: 1)
                                    }
                                }
                                .buttonStyle(.plain)
                                .disabled(store.isSubmittingOwnerReview)
                                .accessibilityLabel(PPPublicProfileText(
                                    "public_profile_rating_star_accessibility_\(value)",
                                    arabic: "\(value) نجوم",
                                    english: "\(value) stars"
                                ))
                                .accessibilityAddTraits(selected ? .isSelected : [])
                            }
                        }
                    }
                    .padding(16)
                    .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.ppSurfaceBorder, lineWidth: 0.8)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text(PPPublicProfileText("public_profile_rating_comment", arabic: "تجربتك (اختياري)", english: "Your experience (optional)"))
                            .font(.custom("Beiruti-Bold", size: 16, relativeTo: .headline))
                            .foregroundStyle(Color.ppTextPrimary)
                        TextEditor(text: reviewCommentBinding)
                            .font(.custom("Beiruti-Regular", size: 15, relativeTo: .body))
                            .ppPublicProfileHideScrollContentBackgroundCompat()
                            .frame(minHeight: 124)
                            .padding(8)
                            .background(Color.ppSurface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color.ppSurfaceBorder, lineWidth: 0.8)
                            }
                            .disabled(store.isSubmittingOwnerReview)
                            .accessibilityLabel(PPPublicProfileText("public_profile_rating_comment", arabic: "تجربتك (اختياري)", english: "Your experience (optional)"))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }

            Button(action: store.submitOwnerRating) {
                Group {
                    if store.isSubmittingOwnerReview {
                        ProgressView().tint(Color.white)
                    } else {
                        Text(PPPublicProfileText("public_profile_rating_submit", arabic: "إرسال التقييم", english: "Submit rating"))
                            .font(.custom("Beiruti-Bold", size: 16, relativeTo: .headline))
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .foregroundStyle(Color.white)
                .background(Color.ppPrimary, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(store.selectedRating == 0 || store.isSubmittingOwnerReview)
            .opacity(store.selectedRating == 0 || store.isSubmittingOwnerReview ? 0.5 : 1)
            .padding(20)
            .background(Color.ppBackground)
            .accessibilityIdentifier("pp.publicProfile.rating.submit")
        }
        .foregroundStyle(Color.ppTextPrimary)
        .background(Color.ppBackground.ignoresSafeArea())
        .environment(\.layoutDirection, Language.isRTL() ? .rightToLeft : .leftToRight)
        .accessibilityIdentifier("pp.publicProfile.rating.sheet")
    }
}

private extension View {
    @ViewBuilder
    func ppPublicProfileHideScrollContentBackgroundCompat() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }
}
