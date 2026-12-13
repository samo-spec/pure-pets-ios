import SwiftUI

/// The pan recognizer and the visible quote both use the original document ID.
/// Package IDs can be lossy when bridged from non-UUID Firestore documents.
public struct ConversationReplyRegions: PreferenceKey {
  public static var defaultValue: [String: Anchor<CGRect>] { [:] }

  public static func reduce(
    value: inout [String: Anchor<CGRect>],
    nextValue: () -> [String: Anchor<CGRect>]
  ) {
    value.merge(nextValue(), uniquingKeysWith: { _, next in next })
  }
}

public struct ConversationPassageRow: View {
  private let message: ChatMessage
  private let startsPassage: Bool
  private let audioCoordinator: ConversationAudioCoordinator
  private let actions: SmartMessageCell.Actions
  private let animatesEntrance: Bool
  private let isHighlighted: Bool
  private let replyOffset: CGFloat
  private let maximumWidth: CGFloat
  private let contentLayoutDirection: LayoutDirection
  private let documentID: String
  private let photo: UIImage?
  private let canReply: Bool
  private let isUnsending: Bool
  private let onEdit: (() -> Void)?

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Environment(\.scenePhase) private var scenePhase
  @State private var hasEntered = false

  public init(
    message: ChatMessage,
    startsPassage: Bool,
    audioCoordinator: ConversationAudioCoordinator,
    actions: SmartMessageCell.Actions,
    animatesEntrance: Bool,
    isHighlighted: Bool,
    replyOffset: CGFloat,
    maximumWidth: CGFloat,
    contentLayoutDirection: LayoutDirection,
    documentID: String? = nil,
    photo: UIImage? = nil,
    canReply: Bool = true,
    isUnsending: Bool = false,
    onEdit: (() -> Void)? = nil
  ) {
    self.message = message
    self.startsPassage = startsPassage
    self.audioCoordinator = audioCoordinator
    self.actions = actions
    self.animatesEntrance = animatesEntrance
    self.isHighlighted = isHighlighted
    self.replyOffset = max(0, replyOffset)
    self.maximumWidth = max(120, maximumWidth)
    self.contentLayoutDirection = contentLayoutDirection
    self.documentID = documentID ?? message.id.description
    self.photo = photo
    self.canReply = canReply && !isUnsending
    self.isUnsending = isUnsending
    self.onEdit = isUnsending ? nil : onEdit
  }

  public var body: some View {
    HStack(spacing: 0) {
      if outgoing { Spacer(minLength: laneInset) }
      passage.frame(maxWidth: maximumWidth, alignment: edge)
      if !outgoing { Spacer(minLength: laneInset) }
    }
    .frame(maxWidth: .infinity, alignment: edge)
    // Ownership lanes stay fixed. Only the content follows its reading order.
    .environment(\.layoutDirection, .leftToRight)
    .opacity(entering ? 0 : 1)
    .offset(y: entering ? 7 : 0)
    .onAppear {
      guard !hasEntered else { return }
      guard !reduceMotion, entering else {
        hasEntered = true
        return
      }
      withAnimation(.easeOut(duration: 0.19)) { hasEntered = true }
    }
    .onChange(of: scenePhase) { phase in
      if phase != .active { hasEntered = true }
    }
    .accessibilityElement(children: .contain)
  }

  private var passage: some View {
    VStack(alignment: outgoing ? .trailing : .leading, spacing: 3) {
      content
        .background {
          contour.fill(surface)
          if outgoing && !transparent {
            contour.fill(PurePetsMessagingTheme.replySurface)
          }
        }
        .overlay {
          contour.stroke(
            isHighlighted ? PurePetsMessagingTheme.signal : outline,
            lineWidth: isHighlighted ? 2 : 0.7
          )
          .allowsHitTesting(false)
        }
        .contentShape(contour)
        .contextMenu { actionMenu }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(outgoing ? localized("chat_passage_you") : message.sender.displayName)
        .accessibilityHint(canReply || canCopy || canUnsend ? localized("chat_message_actions_hint") : "")
        .modifier(PassageAction(key: "reply", perform: canReply ? actions.onReply : nil))
        .modifier(PassageAction(key: copyKey, perform: canCopy ? actions.onCopy : nil))
        .modifier(PassageAction(key: editKey, perform: onEdit))
        .modifier(PassageAction(key: "chat_unsend", perform: canUnsend ? actions.onDelete : nil))

      if !message.reactions.isEmpty {
        MessageReactionsView(reactions: message.reactions, onReactionTap: actions.onReactionTap)
          .environment(\.layoutDirection, contentLayoutDirection)
      }
      if showsMetadata {
        receipt
          .environment(\.layoutDirection, contentLayoutDirection)
          .padding(.horizontal, 6)
      }
    }
    .overlay(alignment: edge) {
      if canReply && replyOffset > 0 {
        Image(systemName: outgoing ? "arrowshape.turn.up.left.fill" : "arrowshape.turn.up.right.fill")
          .font(.system(size: 16, weight: .semibold))
          .foregroundStyle(PurePetsMessagingTheme.signal)
          .opacity(min(Double(replyOffset / 48), 1))
          .offset(x: reduceMotion ? (outgoing ? -10 : 10) : (outgoing ? 22 : -22))
          .accessibilityHidden(true)
          .allowsHitTesting(false)
      }
    }
    .offset(x: reduceMotion ? 0 : (outgoing ? -replyOffset : replyOffset))
    .anchorPreference(key: ConversationReplyRegions.self, value: .bounds) {
      canReply ? [documentID: $0] : [:]
    }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: isHighlighted)
  }

  private var content: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let reference = message.replyReference {
        ReplyReferenceView(reference: reference) { actions.onOpenReply(reference) }
          .padding(.top, 9)
          .padding(.horizontal, 13)
          .padding(.bottom, isPhoto ? 4 : 0)
      }

      payload
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, isPhoto ? 4 : 13)
        .padding(.vertical, isPhoto ? 4 : 8)
    }
    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
    .environment(\.layoutDirection, contentLayoutDirection)
  }

  @ViewBuilder private var payload: some View {
    switch message.payload {
    case .deleted(let removed) where removed.deletedBy == .sender:
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(localized(outgoing ? "chat_you_unsent" : "chat_message_unsent"))
          .font(.ppBeirutiRegular(size: 15, relativeTo: .subheadline))
        Text(message.sentAt, style: .time)
          .font(.ppBeirutiRegular(size: 12, relativeTo: .caption))
      }
      .foregroundStyle(.secondary)
      .accessibilityElement(children: .combine)
    case .image(let image):
      ImageMessageView(payload: image, localImage: photo) { actions.onOpenImage(image) }
    case .voice(let voice):
      VoiceMessageView(
        messageID: message.id, payload: voice,
        availableWidth: max(1, maximumWidth - 26), audioCoordinator: audioCoordinator
      )
    default:
      MessagePayloadView(
        message: message, audioCoordinator: audioCoordinator,
        onOpenImage: actions.onOpenImage, onOpenVideo: actions.onOpenVideo,
        onUpdateApp: actions.onUpdateApp
      )
    }
  }

  @ViewBuilder private var receipt: some View {
    if isUnsending {
      HStack(spacing: 6) {
        ProgressView().controlSize(.small).accessibilityHidden(true)
        Text(localized("chat_unsending"))
          .font(.ppBeirutiRegular(size: 13, relativeTo: .caption))
      }
      .foregroundStyle(.secondary)
    } else if failed {
      Button(action: actions.onRetry) {
        Label(localized("chat_passage_retry"), systemImage: "arrow.clockwise")
          .font(.ppBeirutiSemiBold(size: 15, relativeTo: .subheadline))
          .foregroundStyle(PurePetsMessagingTheme.danger)
          .frame(minHeight: 44)
          .contentShape(Rectangle())
      }
      .buttonStyle(PurePetsMessagingPressButtonStyle())
      .accessibilityHint(localized("chat_retry_send_message"))
    } else {
      DeliveryStatusView(
        direction: message.direction, timestamp: message.sentAt,
        isEdited: isEdited, onRetry: actions.onRetry
      )
    }
  }

  @ViewBuilder private var actionMenu: some View {
    if canReply {
      Button(action: actions.onReply) {
        Label(localized("reply"), systemImage: "arrowshape.turn.up.left")
      }
    }
    if canCopy {
      Button(action: actions.onCopy) { Label(localized(copyKey), systemImage: "doc.on.doc") }
    }
    if let onEdit {
      Button(action: onEdit) { Label(localized(editKey), systemImage: "pencil") }
    }
    if failed {
      Button(action: actions.onRetry) {
        Label(localized("chat_passage_retry"), systemImage: "arrow.clockwise")
      }
    }
    if canUnsend {
      Button(role: .destructive, action: actions.onDelete) {
        Label(localized("chat_unsend"), systemImage: "arrow.uturn.backward")
      }
    }
  }

  private var outgoing: Bool { message.direction.isOutgoing }
  private var edge: Alignment { outgoing ? .trailing : .leading }
  private var laneInset: CGFloat { dynamicTypeSize.isAccessibilitySize ? 8 : 32 }
  private var canCopy: Bool { !isUnsending && message.payload.canCopy }
  private var canUnsend: Bool { !isUnsending && actions.canDelete }
  private var copyKey: String { isPhoto ? "chat_copy_caption" : "copy" }
  private var editKey: String { isPhoto ? "chat_edit_caption" : "chat_edit_message" }
  private var entering: Bool { animatesEntrance && !hasEntered && !reduceMotion && scenePhase == .active }
  private var failed: Bool {
    if case .outgoing(.failed) = message.direction { return true }
    return false
  }
  private var isPhoto: Bool {
    if case .image = message.payload { return true }
    return false
  }
  private var isEdited: Bool {
    switch message.payload {
    case .text(let text): text.isEdited
    case .image(let image): image.caption?.isEdited == true
    default: false
    }
  }
  private var showsMetadata: Bool {
    if case .deleted = message.payload { return false }
    if isEdited || isUnsending || message.groupPosition == .last || message.groupPosition == .isolated { return true }
    guard case .outgoing(let state) = message.direction else { return false }
    switch state {
    case .queued, .uploading, .failed: return true
    case .sent, .delivered, .read: return false
    }
  }
  private var transparent: Bool {
    if case .deleted = message.payload { return true }
    return message.payload.usesTransparentChrome && message.replyReference == nil
  }
  private var surface: Color {
    if transparent { return .clear }
    return outgoing ? PurePetsMessagingTheme.surfaceRaised : PurePetsMessagingTheme.incomingSurface
  }
  private var outline: Color {
    if transparent { return .clear }
    return differentiate ? Color.secondary : PurePetsMessagingTheme.surfaceStroke
  }
  private var contour: PassageContour { PassageContour(outgoing: outgoing, starts: startsPassage) }
  private func localized(_ key: String) -> String { NSLocalizedString(key, comment: "") }
}

private struct PassageAction: ViewModifier {
  let key: String
  let perform: (() -> Void)?

  @ViewBuilder func body(content: Content) -> some View {
    if let perform {
      content.accessibilityAction(named: Text(NSLocalizedString(key, comment: "")), perform)
    } else {
      content
    }
  }
}

/// Only corners along the sender's edge tighten as consecutive messages join.
private struct PassageContour: Shape {
  let outgoing: Bool
  let starts: Bool

  func path(in rect: CGRect) -> Path {
    let large = min(20, min(rect.height, rect.width) / 2)
    let small = min(6, large)
    let top = starts ? large : small
    let tl = outgoing ? large : top
    let tr = outgoing ? top : large
    let bl = outgoing ? large : small
    let br = outgoing ? small : large
    let x = rect.minX, y = rect.minY, r = rect.maxX, b = rect.maxY
    var path = Path()
    path.move(to: CGPoint(x: x + tl, y: y))
    path.addLine(to: CGPoint(x: r - tr, y: y))
    path.addQuadCurve(to: CGPoint(x: r, y: y + tr), control: CGPoint(x: r, y: y))
    path.addLine(to: CGPoint(x: r, y: b - br))
    path.addQuadCurve(to: CGPoint(x: r - br, y: b), control: CGPoint(x: r, y: b))
    path.addLine(to: CGPoint(x: x + bl, y: b))
    path.addQuadCurve(to: CGPoint(x: x, y: b - bl), control: CGPoint(x: x, y: b))
    path.addLine(to: CGPoint(x: x, y: y + tl))
    path.addQuadCurve(to: CGPoint(x: x + tl, y: y), control: CGPoint(x: x, y: y))
    path.closeSubpath()
    return path
  }
}
