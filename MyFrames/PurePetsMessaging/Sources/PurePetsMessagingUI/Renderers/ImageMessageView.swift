import SwiftUI

struct ImageMessageView: View {
  let payload: ImagePayload
  var localImage: UIImage? = nil
  let onOpen: () -> Void

  @Environment(\.layoutDirection) private var fallbackDirection

  var body: some View {
    VStack(spacing: 0) {
      Button(action: onOpen) {
        // The mat sets the footprint once. Remote loading or a local preview
        // cannot change the height or the swipe hit region after reuse.
        Rectangle()
          .fill(PurePetsMessagingTheme.replySurface)
          .aspectRatio(aspectRatio, contentMode: .fit)
          .frame(maxWidth: 284)
          .overlay {
            if let localImage {
              Image(uiImage: localImage).resizable().scaledToFill()
            } else if let url = payload.thumbnailURL ?? payload.imageURL {
              RemoteMediaImage(url: url, contentMode: .fill) { Color.clear }
                .id(url)
            } else {
              Image(systemName: "photo")
                .font(.title2)
                .foregroundStyle(.secondary)
            }
          }
          .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
          .contentShape(Rectangle())
      }
      .buttonStyle(PurePetsMessagingPressButtonStyle())
      .disabled(!hasImage)
      .accessibilityLabel(payload.accessibilityDescription)
      .accessibilityHint(hasImage ? localized("chat_image_open_accessibility_hint") : "")

      if let caption = payload.caption, !caption.text.isEmpty {
        TextMessageView(payload: caption)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 9)
          .padding(.vertical, 6)
          .environment(\.layoutDirection, PurePetsMessageTextDirection.resolve(
            caption.text, fallback: fallbackDirection
          ))
      }
    }
    .frame(maxWidth: 284)
  }

  private var hasImage: Bool {
    localImage != nil || payload.imageURL != nil || payload.thumbnailURL != nil
  }

  private var aspectRatio: CGFloat {
    guard hasImage else { return 2.6 }
    return CGFloat(min(max(payload.dimensions.aspectRatio, 0.82), 1.9))
  }

  private func localized(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
  }
}
