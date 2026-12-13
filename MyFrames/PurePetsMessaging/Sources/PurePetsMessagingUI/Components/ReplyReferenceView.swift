import SwiftUI

struct ReplyReferenceView: View {
  let reference: ReplyReference
  let onOpen: () -> Void

  @Environment(\.layoutDirection) private var layoutDirection
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    Button(action: onOpen) {
      HStack(spacing: 9) {
        VStack(alignment: .leading, spacing: 2) {
          if !reference.senderDisplayName.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              Text(reference.senderDisplayName)
                .font(.ppBeirutiSemiBold(size: 14, relativeTo: .subheadline))
                .foregroundStyle(PurePetsMessagingTheme.signal)
                .lineLimit(typeSize.isAccessibilitySize ? 2 : 1)
              if let date = reference.sentAt, !typeSize.isAccessibilitySize {
                Text(date, style: .time)
                  .font(.ppBeirutiRegular(size: 12, relativeTo: .caption))
                  .foregroundStyle(.secondary)
                  .fixedSize()
              }
            }
          }
          HStack(spacing: 5) {
            if case .image = reference.preview, reference.imageCaption != nil {
              Image(systemName: "photo").font(.caption).accessibilityHidden(true)
            }
            Text(previewText)
              .font(.ppBeirutiRegular(size: 15, relativeTo: .subheadline))
              .lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
              .multilineTextAlignment(.leading)
              .environment(\.layoutDirection, PurePetsMessageTextDirection.resolve(
                previewText, fallback: layoutDirection
              ))
          }
          .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 10)
        .overlay(alignment: .leading) {
          Capsule().fill(PurePetsMessagingTheme.signal).frame(width: 3)
            .accessibilityHidden(true)
        }

        Image(systemName: "arrow.turn.up.backward")
          .font(.caption.weight(.semibold))
          .foregroundStyle(.secondary)
          .accessibilityHidden(true)
      }
      .frame(minHeight: 44)
      .contentShape(Rectangle())
    }
    .buttonStyle(PurePetsMessagingPressButtonStyle())
    .accessibilityElement(children: .combine)
    .accessibilityHint(localized("chat_jump_to_original"))
  }

  private var previewText: String {
    switch reference.preview {
    case .text(let text): text
    case .voice: localized("chat_reply_audio")
    case .image: reference.imageCaption ?? localized("chat_reply_image")
    case .video: localized("chat_reply_video")
    case .sticker: localized("chat_reply_sticker")
    case .deleted: localized("chat_message_unsent")
    case .unsupported: localized("chat_view_original")
    }
  }

  private func localized(_ key: String) -> String {
    NSLocalizedString(key, comment: "")
  }
}
