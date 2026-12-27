#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import PPChatCellCore

private enum AvatarLoadingArtworkKey: EnvironmentKey {
    static var defaultValue: AnyView? { nil }
}

public extension EnvironmentValues {
    var ppChatAvatarLoadingArtwork: AnyView? {
        get { self[AvatarLoadingArtworkKey.self] }
        set { self[AvatarLoadingArtworkKey.self] = newValue }
    }
}

struct PPChatAvatarView: View {
    let thread: PPChatThreadSnapshot
    let isUnread: Bool
    let style: PPChatCellStyle

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.displayScale) private var displayScale
    @Environment(\.ppChatAvatarLoadingArtwork) private var loadingArtwork
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @StateObject private var loader: PPAvatarImageLoader

    init(
        thread: PPChatThreadSnapshot,
        isUnread: Bool,
        style: PPChatCellStyle,
        pipeline: any PPAvatarImageProviding
    ) {
        self.thread = thread
        self.isUnread = isUnread
        self.style = style
        _loader = StateObject(wrappedValue: PPAvatarImageLoader(pipeline: pipeline))
    }

    private var avatarShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
    }

    var body: some View {
        ZStack {
            avatarShape
                .fill(haloColor)
                .frame(width: style.avatarSize + 6, height: style.avatarSize + 6)

            avatarContent
                .frame(width: style.avatarSize, height: style.avatarSize)
                .clipShape(avatarShape)
                .overlay {
                    avatarShape
                        .stroke(
                            isUnread
                            ? style.brand.opacity(colorScheme == .dark ? 0.72 : 0.52)
                            : Color.white.opacity(colorScheme == .dark ? 0.12 : 0.76),
                            lineWidth: isUnread ? 1.5 : 1
                        )
                }
        }
        .overlay(alignment: .bottomTrailing) {
            PPPresenceGlyph(
                presence: thread.presence,
                differentiateWithoutColor: differentiateWithoutColor,
                surfaceColor: style.opaqueSurface
            )
            .padding(1)
        }
        .accessibilityHidden(true)
        .onAppear(perform: load)
        .onChange(of: thread.avatarURL) { _ in load() }
        .onChange(of: displayScale) { _ in load() }
        .onDisappear { loader.cancel() }
    }

    @ViewBuilder
    private var avatarContent: some View {
        switch loader.state {
        case let .success(image):
            Image(uiImage: image)
                .resizable()
                .scaledToFill()

        case .loading:
            if let loadingArtwork {
                loadingArtwork
            } else {
                fallback.overlay {
                    ProgressView().controlSize(.small).tint(.secondary)
                }
            }

        case .empty, .failure:
            fallback
        }
    }

    private var fallback: some View {
        ZStack {
            avatarShape
                .fill(style.brand.opacity(colorScheme == .dark ? 0.18 : 0.10))

            Text(thread.initials)
                .font(Font.ppBeirutiSemiBold(size: 14, relativeTo: .subheadline))
                .foregroundStyle(style.brand)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
                .padding(6)
        }
    }

    private var haloColor: Color {
        if isUnread {
            return style.brand.opacity(colorScheme == .dark ? 0.18 : 0.09)
        }

        switch thread.presence {
        case .online:
            return Color(uiColor: .systemGreen).opacity(colorScheme == .dark ? 0.12 : 0.07)
        case .away:
            return Color(uiColor: .systemOrange).opacity(colorScheme == .dark ? 0.11 : 0.06)
        case .offline:
            return style.quietFill
        }
    }

    private func load() {
        loader.load(
            url: thread.avatarURL,
            targetSize: CGSize(width: style.avatarSize, height: style.avatarSize),
            scale: displayScale
        )
    }
}

private struct PPPresenceGlyph: View {
    let presence: PPChatPresence
    let differentiateWithoutColor: Bool
    let surfaceColor: Color

    var body: some View {
        ZStack {
            Circle()
                .fill(surfaceColor)
                .frame(width: 17, height: 17)

            if differentiateWithoutColor {
                Image(systemName: symbolName)
                    .font(.system(size: 8, weight: .black))
                    .foregroundStyle(tint)
                    .frame(width: 13, height: 13)
                    .background(Circle().fill(surfaceColor))
                    .overlay(Circle().stroke(tint, lineWidth: 1.4))
            } else {
                Circle()
                    .fill(tint)
                    .frame(width: 13, height: 13)
                    .overlay(Circle().stroke(surfaceColor, lineWidth: 2.5))
            }
        }
    }

    private var tint: Color {
        switch presence {
        case .online:
            return Color(uiColor: .systemGreen)
        case .away:
            return Color(uiColor: .systemOrange)
        case .offline:
            return Color(uiColor: .systemGray3)
        }
    }

    private var symbolName: String {
        switch presence {
        case .online:
            return "checkmark"
        case .away:
            return "minus"
        case .offline:
            return "xmark"
        }
    }
}

struct PPChatActivityPreviewView: View {
    let activity: PPChatLastActivity
    let optimisticMessage: String?
    let copy: PPChatCellCopy
    let isUnread: Bool
    let brand: Color
    let primaryText: Color
    let secondaryText: Color
    var animationsEnabled = true
    var lineLimit: Int = 1
    var messageSize: CGFloat = 14

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            if let iconName {
                Image(systemName: iconName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isTyping ? brand : secondaryText)
                    .accessibilityHidden(true)
            }

            if let sender = displayedSender, !sender.isEmpty {
                Text(sender)
                    .font(Font.ppBeirutiSemiBold(size: 14, relativeTo: .subheadline))
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(1)
            }

            Text(displayedMessage)
                .font(isUnread ? Font.ppBeirutiMedium(size: messageSize, relativeTo: .subheadline) : Font.ppBeirutiRegular(size: messageSize, relativeTo: .subheadline))
                .foregroundStyle(textColor)
                .lineLimit(lineLimit)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                // The UIKit inbox opts out of motion. Keep a stable identity
                // there so SwiftUI updates the text in place instead of briefly
                // rendering an outgoing/incoming pair during a quick reply.
                .id(shouldAnimate ? displayedMessage : "pp.chat.activity.static")
                .transition(messageTransition)
        }
        .animation(
            shouldAnimate ? .easeOut(duration: 0.20) : nil,
            value: displayedMessage
        )
        .accessibilityElement(children: .combine)
    }

    private var shouldAnimate: Bool {
        animationsEnabled && !reduceMotion
    }

    private var messageTransition: AnyTransition {
        guard shouldAnimate else { return .identity }
        return .opacity.combined(with: .move(edge: .bottom))
    }

    private var displayedSender: String? {
        if optimisticMessage != nil { return copy.you }
        return activity.sender
    }

    private var displayedMessage: String {
        if let optimisticMessage { return optimisticMessage }

        switch activity {
        case let .text(_, text):
            return text
        case .typing:
            return copy.typing
        case .photo:
            return copy.photo
        case .video:
            return copy.video
        case let .voice(_, duration):
            guard let duration else { return copy.voiceMessage }
            return "\(copy.voiceMessage) · \(Self.durationText(duration))"
        case .deleted:
            return copy.deletedMessage
        case .none:
            return copy.noMessagesYet
        }
    }

    private var iconName: String? {
        if optimisticMessage != nil { return "arrow.up.circle.fill" }
        switch activity {
        case .text:
            return nil
        case .typing:
            return "ellipsis.bubble.fill"
        case .photo:
            return "photo.fill"
        case .video:
            return "video.fill"
        case .voice:
            return "waveform"
        case .deleted:
            return "nosign"
        case .none:
            return "bubble.left"
        }
    }

    private var isTyping: Bool {
        if case .typing = activity, optimisticMessage == nil { return true }
        return false
    }

    private var textColor: Color {
        if isTyping { return brand }
        return isUnread ? primaryText.opacity(0.90) : secondaryText
    }

    private static func durationText(_ interval: TimeInterval) -> String {
        let total = max(0, Int(interval.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct PPUnreadBadge: View {
    let count: Int
    let brand: Color

    var body: some View {
        Text(count > 99 ? "99+" : "\(count)")
            .font(Font.ppBeirutiBold(size: 11, relativeTo: .caption2))
            .foregroundStyle(Color.white)
            .monospacedDigit()
            .padding(.horizontal, 8)
            .frame(minWidth: 24, minHeight: 24)
            .background(Capsule().fill(brand))
            .overlay {
                Capsule()
                    .stroke(Color.white.opacity(0.22), lineWidth: 1)
            }
            .accessibilityHidden(true)
    }
}

struct PPChatSurfaceButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.78 : 1)
            .scaleEffect(reduceMotion || !configuration.isPressed ? 1 : 0.988)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.12),
                value: configuration.isPressed
            )
    }
}

struct PPChatIconButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.76 : 1)
            .scaleEffect(reduceMotion || !configuration.isPressed ? 1 : 0.92)
            .animation(
                reduceMotion ? nil : .easeOut(duration: 0.12),
                value: configuration.isPressed
            )
    }
}

enum PPChatHaptics {
    static func selection() {
        let generator = UISelectionFeedbackGenerator()
        generator.prepare()
        generator.selectionChanged()
    }

    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }

    static func notification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(type)
    }
}
#endif
