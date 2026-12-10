#if DEBUG
import SwiftUI
import UIKit

@objc(PPPublicProfileOmegaPreviewHostingController)
final class PPPublicProfileOmegaPreviewHostingController: UIViewController {
    @objc var conceptIndex: Int = 1
    @objc var previewRTL: Bool = true
    @objc var previewDark: Bool = false
    @objc var previewLargeText: Bool = false

    private var host: UIHostingController<PPPublicProfileOmegaPreviewView>?

    override func viewDidLoad() {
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

    override func viewWillAppear(_ animated: Bool) {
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
#endif
