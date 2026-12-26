import SwiftUI

private enum MediaLoadingArtworkKey: EnvironmentKey {
  static var defaultValue: AnyView? { nil }
}

public extension EnvironmentValues {
  /// Optional host artwork, only while a remote media request is pending.
  var ppMediaLoadingArtwork: AnyView? {
    get { self[MediaLoadingArtworkKey.self] }
    set { self[MediaLoadingArtworkKey.self] = newValue }
  }
}

struct RemoteMediaImage<Placeholder: View>: View {
  let url: URL?
  let contentMode: ContentMode
  @ViewBuilder let placeholder: () -> Placeholder
  @Environment(\.ppMediaLoadingArtwork) private var loadingArtwork
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    if let url {
      AsyncImage(url: url, transaction: .init(animation: reduceMotion ? nil : .easeInOut(duration: 0.18))) { phase in
        switch phase {
        case .success(let image):
          image
            .resizable()
            .aspectRatio(contentMode: contentMode)
            .transition(.opacity)
        case .empty:
          if let loadingArtwork {
            loadingArtwork
          } else {
            placeholder().overlay { ProgressView() }
          }
        case .failure:
          placeholder()
            .overlay {
              Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(PurePetsMessagingTheme.danger)
            }
        @unknown default:
          placeholder()
        }
      }
    } else {
      placeholder()
    }
  }
}
