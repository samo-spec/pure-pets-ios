import SwiftUI
import UIKit

struct PPPetAdRemoteImageView: View {
    let urlString: String?
    let blurHash: String?
    let contentMode: ContentMode
    let accessibilityLabel: String
    let showsRetryOnFailure: Bool
    let cacheKey: String?
    let displaySize: CGSize?
    let usesPetFocus: Bool
    let avatarName: String?
    let usesPeekabooFailurePlaceholder: Bool

    init(
        urlString: String?,
        blurHash: String?,
        contentMode: ContentMode,
        accessibilityLabel: String,
        showsRetryOnFailure: Bool = true,
        cacheKey: String? = nil,
        displaySize: CGSize? = nil,
        usesPetFocus: Bool = false,
        avatarName: String? = nil,
        usesPeekabooFailurePlaceholder: Bool = false
    ) {
        self.urlString = urlString
        self.blurHash = blurHash
        self.contentMode = contentMode
        self.accessibilityLabel = accessibilityLabel
        self.showsRetryOnFailure = showsRetryOnFailure
        self.cacheKey = cacheKey
        self.displaySize = displaySize
        self.usesPetFocus = usesPetFocus
        self.avatarName = avatarName
        self.usesPeekabooFailurePlaceholder = usesPeekabooFailurePlaceholder
    }

    var body: some View {
        PPPetAdRemoteImageContent(
            urlString: normalizedURLString,
            blurHash: normalizedBlurHash,
            contentMode: contentMode,
            showsRetryOnFailure: showsRetryOnFailure,
            cacheKey: cacheKey,
            displaySize: displaySize,
            usesPetFocus: usesPetFocus,
            avatarName: avatarName,
            usesPeekabooFailurePlaceholder: usesPeekabooFailurePlaceholder
        )
        .id(contentIdentity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isImage)
    }

    private var normalizedURLString: String? {
        normalized(urlString)
    }

    private var normalizedBlurHash: String? {
        normalized(blurHash)
    }

    private var contentIdentity: String {
        [
            normalizedURLString ?? "invalid",
            normalizedBlurHash ?? "no-blurhash",
            cacheKey ?? "default-cache",
            usesPetFocus ? "focused" : "centered"
        ]
        .joined(separator: "|")
    }

    private func normalized(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }
}

private struct PPPetAdRemoteImageContent: View {
    let urlString: String?
    let blurHash: String?
    let contentMode: ContentMode
    let showsRetryOnFailure: Bool
    let cacheKey: String?
    let displaySize: CGSize?
    let usesPetFocus: Bool
    let avatarName: String?
    let usesPeekabooFailurePlaceholder: Bool

    @State private var blurHashImage: UIImage?
    @State private var loadedImage: UIImage?

    var body: some View {
        ZStack {
            AppRemoteImage(
                urlString: urlString,
                cacheKey: cacheKey,
                displaySize: displaySize,
                contentMode: contentMode,
                showsRetryAction: showsRetryOnFailure,
                onImageLoaded: { image in
                    loadedImage = image
                }
            ) {
                ZStack {
                    if let avatarName {
                        PPPeekabooAvatar(name: avatarName)
                    } else if let blurHashImage {
                        Image(uiImage: blurHashImage)
                            .resizable()
                            .aspectRatio(contentMode: contentMode)
                        ProgressView()
                            .tint(Color.ppPrimary)
                            .accessibilityLabel(
                                PPPetAdLocalization.text(
                                    "loading_images",
                                    fallback: "Loading image"
                                )
                            )
                    } else {
                        PPPeekabooMedia(kind: .photo)
                    }
                }
            } failurePlaceholder: {
                if showsRetryOnFailure {
                    if usesPeekabooFailurePlaceholder {
                        ZStack(alignment: .top) {
                            PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)
                            HStack(spacing: PPSpace.xs) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 13, weight: .semibold))
                                Text(
                                    PPPetAdLocalization.text(
                                        "Retry",
                                        fallback: "Retry"
                                    )
                                )
                                .font(
                                    .custom(
                                        "Beiruti-Bold",
                                        size: 13,
                                        relativeTo: .footnote
                                    )
                                )
                            }
                            .foregroundStyle(Color.ppTextPrimary)
                            .padding(.horizontal, PPSpace.md)
                            .padding(.vertical, 8)
                            .background(Color.ppSurface.opacity(0.88), in: Capsule())
                            .padding(.top, PPSpace.md)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    } else {
                        VStack(spacing: PPSpace.sm) {
                            Image(systemName: "photo.badge.exclamationmark")
                                .font(.system(size: 26, weight: .semibold))
                            Text(
                                PPPetAdLocalization.text(
                                    "Retry",
                                    fallback: "Retry"
                                )
                            )
                            .font(
                                .custom(
                                    "Beiruti-Bold",
                                    size: 14,
                                    relativeTo: .callout
                                )
                            )
                        }
                        .foregroundStyle(Color.ppTextSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                    }
                } else if usesPeekabooFailurePlaceholder {
                    PPPeekabooMedia(kind: .photo, showsLoadingIndicator: false)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    placeholder
                }
            }
            .opacity(usesPetFocus && loadedImage != nil ? 0 : 1)

            if usesPetFocus, let loadedImage {
                PPPetAdTopAnchoredFillImage(image: loadedImage)
            }
        }
        .background(Color.ppForeground)
        .clipped()
        .onAppear {
            decodeBlurHashIfNeeded()
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.ppForeground,
                    Color.ppTextTertiary.opacity(0.08),
                    Color.ppForeground
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "photo")
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(Color.ppTextTertiary.opacity(0.42))
        }
    }

    private func decodeBlurHashIfNeeded() {
        guard let blurHash else {
            blurHashImage = nil
            return
        }

        PPBlurHashBridge.image(
            from: blurHash,
            size: CGSize(width: 40, height: 40),
            punch: 1
        ) { image in
            blurHashImage = image
        }
    }
}
