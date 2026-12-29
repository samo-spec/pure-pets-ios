#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import SwiftUI
import UIKit
import PPChatCellCore

/// The embedding app supplies dynamic colors and strings. Other package
/// clients retain the standard row when they don't opt into an inbox tag.
public struct PPInboxTagPalette {
    public let canvas, card, honey, metal, ink, secondary: Color

    public init(canvas: Color, card: Color, honey: Color, metal: Color, ink: Color, secondary: Color) {
        self.canvas = canvas
        self.card = card
        self.honey = honey
        self.metal = metal
        self.ink = ink
        self.secondary = secondary
    }
}

public struct PPChatInboxTag {
    let featured: Bool
    let palette: PPInboxTagPalette
    let replyTitle, optionsTitle, deleteTitle: String
    let resumeTitle, discardTitle: String
    let reply: Binding<PPQuickReplyStateMachine>
    let requestDeletion: () -> Void

    public init(featured: Bool, palette: PPInboxTagPalette,
                replyTitle: String, optionsTitle: String, deleteTitle: String,
                resumeTitle: String, discardTitle: String,
                reply: Binding<PPQuickReplyStateMachine>, requestDeletion: @escaping () -> Void) {
        self.featured = featured
        self.palette = palette
        self.replyTitle = replyTitle
        self.optionsTitle = optionsTitle
        self.deleteTitle = deleteTitle
        self.resumeTitle = resumeTitle
        self.discardTitle = discardTitle
        self.reply = reply
        self.requestDeletion = requestDeletion
    }
}

/// The stitch and the two cut-outs share a baseline even when the text grows.
public struct PPInboxTagFold: View {
    private let palette: PPInboxTagPalette

    public init(palette: PPInboxTagPalette) { self.palette = palette }

    public var body: some View {
        HStack(spacing: 6) {
            Circle().fill(palette.canvas).frame(width: 18, height: 18)
            GeometryReader { proxy in
                Path { path in
                    path.move(to: .zero)
                    path.addLine(to: CGPoint(x: proxy.size.width, y: 0))
                }
                .stroke(palette.metal.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
            .frame(height: 1)
            Circle().fill(palette.canvas).frame(width: 18, height: 18)
        }
        .padding(.horizontal, -9)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

public struct PPInboxTagPortrait<Content: View>: View {
    let featured: Bool
    let palette: PPInboxTagPalette
    let content: Content
    @Environment(\.layoutDirection) private var direction

    public init(featured: Bool, palette: PPInboxTagPalette, @ViewBuilder content: () -> Content) {
        self.featured = featured
        self.palette = palette
        self.content = content()
    }

    public var body: some View {
        content
            .overlay(alignment: .top) {
                Circle()
                    .fill(palette.card)
                    .overlay(Circle().strokeBorder(palette.metal, lineWidth: 1.8))
                    .frame(width: 10, height: 10)
                    .overlay(alignment: .bottom) {
                        if featured {
                            Capsule().fill(palette.metal)
                                .frame(width: 2, height: 27)
                                .rotationEffect(.degrees(direction == .rightToLeft ? -15 : 15), anchor: .bottom)
                                .offset(y: -4)
                        }
                    }
                    .offset(y: featured ? 0 : -3)
            }
            .rotationEffect(.degrees((featured ? 6.0 : -4.0) * (direction == .rightToLeft ? 1.0 : -1.0)))
            .accessibilityHidden(true)
    }
}

extension PPExpandableChatCell {
    private func taggedPreview(_ tag: PPChatInboxTag) -> some View {
        PPChatActivityPreviewView(
            activity: thread.lastActivity, optimisticMessage: replyState.optimisticMessage,
            copy: copy, isUnread: effectiveUnreadCount > 0, brand: style.brand,
            primaryText: tag.palette.ink, secondaryText: tag.featured ? tag.palette.ink : tag.palette.secondary,
            animationsEnabled: animationsEnabled,
            lineLimit: dynamicTypeSize.isAccessibilitySize ? 8 : (tag.featured ? 4 : 2),
            messageSize: tag.featured ? 20 : 17
        )
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func taggedIdentity(_ tag: PPChatInboxTag) -> some View {
        let portrait = PPInboxTagPortrait(featured: tag.featured, palette: tag.palette) {
            PPChatAvatarView(thread: thread, isUnread: effectiveUnreadCount > 0,
                             style: style, pipeline: avatarPipeline)
        }
        let identity = VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text(thread.displayName)
                    .font(.ppBeirutiBold(size: tag.featured ? 22 : 19, relativeTo: .headline))
                    .foregroundStyle(tag.palette.ink)
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                if thread.isVerified {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(style.brand)
                        .accessibilityLabel(copy.verified)
                }
            }
            if tag.featured, case .online = thread.presence {
                Text(copy.onlineNow)
                    .font(.ppBeirutiMedium(size: 15, relativeTo: .subheadline))
                    .foregroundStyle(tag.palette.secondary)
            }
            if !tag.featured { taggedPreview(tag) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        let details = VStack(alignment: .trailing, spacing: 6) {
            Text(timestampText)
                .font(.ppBeirutiMedium(size: 14, relativeTo: .caption))
                .foregroundStyle(tag.palette.secondary)
                .monospacedDigit()
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            if effectiveUnreadCount > 0 {
                PPUnreadBadge(count: effectiveUnreadCount, brand: style.brand)
            }
        }
        if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 9) {
                portrait
                identity
                details
            }
        } else {
            HStack(spacing: 11) {
                portrait
                identity
                details.frame(maxWidth: 74, alignment: .trailing)
            }
        }
    }

    private func taggedOpen(_ tag: PPChatInboxTag) -> some View {
        Button(action: openChat) {
            VStack(alignment: .leading, spacing: 13) {
                taggedIdentity(tag)
                if tag.featured { taggedPreview(tag) }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: style.minimumTouchTarget, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPChatSurfaceButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(summaryAccessibilityLabel)
        .accessibilityValue(unreadAccessibilityValue)
        .accessibilityHint(copy.openConversationHint)
        .accessibilityIdentifier("pp.chat.open.\(thread.id.rawValue)")
    }

    private func taggedReply(_ tag: PPChatInboxTag) -> some View {
        Button(action: toggleExpanded) {
            HStack(spacing: 7) {
                Image(systemName: isExpanded ? "chevron.up" : "arrowshape.turn.up.backward")
                    .font(.system(size: 17, weight: .semibold))
                if tag.featured {
                    Text(isExpanded ? copy.collapseReply : tag.replyTitle)
                        .font(.ppBeirutiBold(size: 17, relativeTo: .headline))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(tag.featured ? tag.palette.card : style.brand)
            .padding(.horizontal, tag.featured ? 16 : 0)
            .padding(.vertical, tag.featured ? 6 : 0)
            .frame(minWidth: style.minimumTouchTarget, minHeight: style.minimumTouchTarget)
            .background(Capsule().fill(tag.featured ? tag.palette.ink : Color.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(PPChatIconButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(isExpanded ? copy.collapseReply : copy.expandReply)
        .accessibilityHint(copy.inlineReplyHint)
        .accessibilityValue(isExpanded ? copy.expanded : copy.collapsed)
        .accessibilityIdentifier("pp.chat.expand.\(thread.id.rawValue)")
    }

    func draftActions(_ tag: PPChatInboxTag) -> some View {
        let resume = Button(action: toggleExpanded) {
            Label(tag.resumeTitle, systemImage: "pencil")
                .frame(minHeight: style.minimumTouchTarget)
        }
        let discard = Button {
            guard !replyState.phase.isSending else { return }
            replyState = PPQuickReplyStateMachine()
        } label: {
            Text(tag.discardTitle)
                .frame(minWidth: style.minimumTouchTarget, minHeight: style.minimumTouchTarget)
        }
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 2) {
                    resume
                    discard
                }
            } else {
                HStack {
                    resume
                    Spacer(minLength: 6)
                    discard
                }
            }
        }
        .buttonStyle(.plain)
        .font(.ppBeirutiBold(size: 16, relativeTo: .body))
        .foregroundStyle(tag.palette.ink)
        .padding(.horizontal, 18)
        .padding(.bottom, 6)
    }

    @ViewBuilder
    func taggedSummary(_ tag: PPChatInboxTag) -> some View {
        if tag.featured {
            VStack(spacing: 6) {
                taggedOpen(tag)
                    .padding(.horizontal, 20)
                    .padding(.top, 18)
                PPInboxTagFold(palette: tag.palette)
                HStack {
                    taggedReply(tag)
                    Spacer(minLength: 8)
                    Menu {
                        Button(role: .destructive, action: tag.requestDeletion) {
                            Label(tag.deleteTitle, systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(tag.palette.secondary)
                            .frame(width: style.minimumTouchTarget, height: style.minimumTouchTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(tag.optionsTitle)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 12)
            }
        } else if dynamicTypeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 6) {
                taggedOpen(tag)
                taggedReply(tag)
            }
            .padding(style.horizontalPadding)
        } else {
            HStack(spacing: 4) {
                taggedOpen(tag)
                taggedReply(tag)
            }
            .padding(.leading, style.horizontalPadding)
            .padding(.trailing, 5)
            .padding(.vertical, 13)
        }
    }
}

extension PPExpandableChatCell {
    // MARK: - Summary

    var summaryRow: some View {
        HStack(spacing: style.rowSpacing) {
            Button(action: openChat) {
                HStack(spacing: style.rowSpacing) {
                    PPChatAvatarView(
                        thread: thread,
                        isUnread: effectiveUnreadCount > 0,
                        style: style,
                        pipeline: avatarPipeline
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        displayName

                        PPChatActivityPreviewView(
                            activity: thread.lastActivity,
                            optimisticMessage: replyState.optimisticMessage,
                            copy: copy,
                            isUnread: effectiveUnreadCount > 0,
                            brand: style.brand,
                            primaryText: style.primaryText,
                            secondaryText: style.secondaryText,
                            animationsEnabled: animationsEnabled,
                            lineLimit: 2
                        )

                        timestamp
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if effectiveUnreadCount > 0 {
                        PPUnreadBadge(count: effectiveUnreadCount, brand: style.brand)
                            .transition(
                                reduceMotion
                                ? .opacity
                                : .opacity.combined(with: .scale(scale: 0.82))
                            )
                    }
                }
                .frame(maxWidth: .infinity, minHeight: style.minimumSummaryHeight)
                .contentShape(Rectangle())
            }
            .buttonStyle(PPChatSurfaceButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(summaryAccessibilityLabel)
            .accessibilityValue(unreadAccessibilityValue)
            .accessibilityHint(copy.openConversationHint)
            .accessibilityIdentifier("pp.chat.open.\(thread.id.rawValue)")

            Button(action: toggleExpanded) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isExpanded ? style.brandSoft : style.quietFill)
                        .frame(width: 38, height: 38)

                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isExpanded
                            ? style.brand.opacity(0.38)
                            : style.separator.opacity(borderOpacity),
                            lineWidth: borderWidth
                        )
                        .frame(width: 38, height: 38)

                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isExpanded ? style.brand : style.secondaryText)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .frame(width: style.minimumTouchTarget, height: style.minimumTouchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(PPChatIconButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(isExpanded ? copy.collapseReply : copy.expandReply)
            .accessibilityHint(copy.inlineReplyHint)
            .accessibilityValue(isExpanded ? copy.expanded : copy.collapsed)
            .accessibilityIdentifier("pp.chat.expand.\(thread.id.rawValue)")
        }
        .padding(.leading, style.horizontalPadding)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
    }

    var displayName: some View {
        HStack(spacing: 5) {
            Text(thread.displayName)
                .font(effectiveUnreadCount > 0 ? Font.ppBeirutiBold(size: 16, relativeTo: .headline) : Font.ppBeirutiSemiBold(size: 16, relativeTo: .headline))
                .foregroundStyle(style.primaryText)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                .multilineTextAlignment(.leading)

            if thread.isVerified {
                Image(systemName: "checkmark.seal.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(style.brand)
                    .accessibilityLabel(copy.verified)
            }
        }
    }

    var timestamp: some View {
        Text(timestampText)
            .font(Font.ppBeirutiRegular(size: 12, relativeTo: .caption))
            .foregroundStyle(effectiveUnreadCount > 0 ? style.primaryText : style.secondaryText)
            .monospacedDigit()
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
    }

}
#endif
