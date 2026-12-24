//
//  ChatBarView.swift
//  Pure Pets
//
//  Created by Shubham Singh on 08/08/20.
//  Copyright © 2020 Shubham Singh. All rights reserved.
//
//  Visual thesis: a single calm material composer whose microphone becomes
//  the recording instrument without adding another card or floating panel.
//  Structure thesis: intent first, progressive cancel and lock guidance
//  second, deliberate preview and send resolution last.
//  Motion thesis: immediate press compression, direct gesture-following
//  guidance, and controlled state morphs with no celebratory bounce.
//  Risk thesis: permission latency, gesture cancellation, interruptions, and
//  duplicate handoff must never leave a recorder running or misstate success.
//

import SwiftUI
import PurePetsMessagingUI
import AVFoundation
import UIKit

enum PPChatComposerPresentation {
    case assistant
    case messaging
}

enum PPChatComposerPalette {
    static let accent = Color(
        uiColor: UIColor { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                return UIColor(red: 0.710, green: 0.745, blue: 0.720, alpha: 1.0)
            }
            return UIColor(red: 0.145, green: 0.166, blue: 0.165, alpha: 1.0)
        }
    )

    static let fieldSurface = Color(
        uiColor: UIColor { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                return UIColor(white: 1.0, alpha: 0.085)
            }
            return UIColor(red: 0.955, green: 0.948, blue: 0.925, alpha: 0.82)
        }
    )

    /// Messaging ink follows the canonical Pure Pets brand token. The
    /// assistant presentation keeps its own legacy accent below.
    static let messagingAccent = Color(
        uiColor: .ppPrimary
    )

    static let messagingSurface = Color(
        uiColor: UIColor { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                return UIColor(red: 0.075, green: 0.082, blue: 0.085, alpha: 0.82)
            }
            return UIColor(red: 0.997, green: 0.991, blue: 0.976, alpha: 0.86)
        }
    )

    static let messagingFieldSurface = Color(
        uiColor: UIColor { traitCollection in
            if traitCollection.userInterfaceStyle == .dark {
                return UIColor(white: 1.0, alpha: 0.045)
            }
            return UIColor.clear
        }
    )

    static let messagingBorder = Color(
        uiColor: UIColor { traitCollection in
            let increasedContrast = traitCollection.accessibilityContrast == .high
            if traitCollection.userInterfaceStyle == .dark {
                return UIColor(white: 1.0, alpha: increasedContrast ? 0.42 : 0.16)
            }
            return UIColor(white: 0.08, alpha: increasedContrast ? 0.24 : 0.09)
        }
    )

    static let messagingOnAccent = Color(
        uiColor: .white
    )
}

private extension Color {
    static var ppChatAccent: Color { PPChatComposerPalette.accent }
    static var ppChatFieldSurface: Color { PPChatComposerPalette.fieldSurface }
}

/// Premium chat composer shared by user messaging and Nova hosts.
struct ChatBarView: View {

    // MARK: - Dependencies

    @ObservedObject var state: PPNovaChatBarState
    @StateObject private var recorder = PPVoiceRecorderController()
    @StateObject private var player = PPVoicePreviewPlayer()

    @FocusState private var isTextFieldFocused: Bool

    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL

    var presentation: PPChatComposerPresentation = .assistant
    var chatBarHeight: CGFloat = 54.0

    var onSendText: (String) -> Void
    var onCameraTap: () -> Void
    var onVideoTap: () -> Void
    var onContactTap: () -> Void
    var contactEnabled: Bool = false
    var onStickerTap: (PPChatSticker) -> Void = { _ in }
    var onStickerSend: (PPChatSticker, String, @escaping (Result<Void, Error>) -> Void) -> Void = { _, _, completion in
        completion(.failure(NSError(domain: "PPChatComposer", code: 1, userInfo: nil)))
    }
    var onPresentStickerPicker: (() -> Void)? = nil
    var onSendAudio: (URL, Double) -> Void
    var onCancelReply: () -> Void = {}
    var attachedPhoto: UIImage? = nil
    var onRemovePhoto: () -> Void = {}
    var onSendPhoto: ((UIImage, String) -> Bool)? = nil

    // MARK: - Composer State

    @State private var attachmentsExpanded = false
    @State private var stickerPickerPresented = false
    @State private var lastKeyboardDismissalAt: Date?
    @State private var pendingStickerPresentation: DispatchWorkItem?

    // MARK: - Recording Gesture State

    @State private var dragOffset: CGSize = .zero
    @State private var recordingGestureActive = false
    @State private var recordingPressBeganAt: Date?
    @State private var pendingLockAfterPreparation = false
    @State private var cancelArmed = false
    @State private var cancelThresholdFeedbackSent = false
    @State private var didLockDuringGesture = false
    @State private var isViewVisible = false

    private enum VoiceMetrics {
        static let controlSize: CGFloat = 38.0
        static let cancelDistance: CGFloat = 84.0
        static let lockDistance: CGFloat = 66.0
        static let cancelDisarmFraction: CGFloat = 0.72
        static let quickTapDuration: TimeInterval = 0.28
        static let compactWaveformCount = 32
        static let lockedWaveformCount = 44
    }

    /// The recorder has a distinct microphone-language at every real state.
    /// iOS 18+ gets the selected SF Symbol family from the supplied reference;
    /// older supported systems keep the same meaning with a safe native fallback.
    private enum VoiceSymbol {
        case idle
        case preparing
        case recordingMeter
        case cancel
        case discard
        case paused
        case pause
        case resume
        case finishRecording
        case preview
        case failure
    }

    // MARK: - Derived State

    private var trimmedMessage: String {
        state.message.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isRecorderCapturing: Bool {
        recorder.state == .recording || recorder.state == .locked
    }

    private var showsRecordControl: Bool {
        guard state.voiceEnabled else { return false }

        switch recorder.state {
        case .preparing, .recording:
            return true
        case .idle:
            return !state.thinking && trimmedMessage.isEmpty && attachedPhoto == nil
        case .locked, .paused, .previewing, .failed:
            return false
        }
    }

    private var logicalCancelDistance: CGFloat {
        if layoutDirection == .rightToLeft {
            return max(0.0, dragOffset.width)
        }
        return max(0.0, -dragOffset.width)
    }

    private var cancelProgress: CGFloat {
        min(max(logicalCancelDistance / VoiceMetrics.cancelDistance, 0.0), 1.0)
    }

    private var lockProgress: CGFloat {
        min(max(-dragOffset.height / VoiceMetrics.lockDistance, 0.0), 1.0)
    }

    private var microphoneLevel: CGFloat {
        CGFloat(recorder.levels.last ?? 0.06)
    }

    private var stateAnimation: Animation? {
        reduceMotion
            ? .easeOut(duration: 0.12)
            : .timingCurve(0.2, 0.0, 0.0, 1.0, duration: 0.30)
    }

    private var quickAnimation: Animation? {
        reduceMotion
            ? .easeOut(duration: 0.08)
            : .timingCurve(0.2, 0.0, 0.0, 1.0, duration: 0.16)
    }

    private var contentTransition: AnyTransition {
        reduceMotion
            ? .opacity
            : .asymmetric(
                insertion: .opacity.combined(with: .scale(scale: 0.985)),
                removal: .opacity.combined(with: .scale(scale: 0.992))
            )
    }

    private var replyPreviewHeight: CGFloat {
        dynamicTypeSize.isAccessibilitySize ? 58.0 : 46.0
    }

    private var resolvedChatBarHeight: CGFloat {
        usesMessagingPresentation && dynamicTypeSize.isAccessibilitySize
            ? max(chatBarHeight, 64.0)
            : chatBarHeight
    }

    private var textLaneHeight: CGFloat {
        usesMessagingPresentation && dynamicTypeSize.isAccessibilitySize ? 52.0 : 44.0
    }

    private var expandedComposerHeight: CGFloat {
        resolvedChatBarHeight + PPSpace.xs + replyPreviewHeight
    }

    private var containerHeight: CGFloat {
        state.hasReply ? expandedComposerHeight : chatBarHeight
    }

    private var usesMessagingPresentation: Bool {
        presentation == .messaging
    }

    private var composerAccent: Color {
        usesMessagingPresentation
            ? PPChatComposerPalette.messagingAccent
            : PPChatComposerPalette.accent
    }

    private var composerOnAccent: Color {
        if usesMessagingPresentation && colorScheme == .dark {
            // The dark palette uses a light coral primary.
            return .black
        }
        return usesMessagingPresentation ? PPChatComposerPalette.messagingOnAccent : .white
    }

    private var recordControlHitSize: CGFloat {
        usesMessagingPresentation ? Dock.hit : VoiceMetrics.controlSize
    }

    private var voiceActionHitSize: CGFloat {
        usesMessagingPresentation ? Dock.hit : 36.0
    }

    private var replyCancelHitSize: CGFloat {
        usesMessagingPresentation ? 44.0 : 32.0
    }

    private var composerFieldSurfaceColor: Color {
        usesMessagingPresentation
            ? PPChatComposerPalette.messagingFieldSurface
            : PPChatComposerPalette.fieldSurface
    }

    private var composerBorderColor: Color {
        usesMessagingPresentation
            ? PPChatComposerPalette.messagingBorder
            : Color.ppChatAccent.opacity(0.11)
    }

    private var composerTopHighlight: Color {
        let baseOpacity = colorScheme == .dark ? 0.10 : 0.72
        return Color.white.opacity(reduceTransparency ? 0 : baseOpacity)
    }

    private var composerSurfaceColor: Color {
        if usesMessagingPresentation {
            return PPChatComposerPalette.messagingSurface
        }
        return Color(
            uiColor: UIColor { traitCollection in
                if traitCollection.userInterfaceStyle == .dark {
                    return UIColor(red: 0.100, green: 0.110, blue: 0.118, alpha: 0.76)
                }
                return UIColor(red: 0.984, green: 0.977, blue: 0.958, alpha: 0.86)
            }
        )
    }

    private var replyPreviewSurfaceColor: Color {
        if usesMessagingPresentation {
            return Color(
                uiColor: UIColor { traitCollection in
                    if traitCollection.userInterfaceStyle == .dark {
                        return UIColor(red: 0.080, green: 0.096, blue: 0.094, alpha: 0.74)
                    }
                    return UIColor(red: 0.997, green: 0.990, blue: 0.970, alpha: 0.68)
                }
            )
        }
        return Color(
            uiColor: UIColor { traitCollection in
                if traitCollection.userInterfaceStyle == .dark {
                    return UIColor(red: 0.128, green: 0.138, blue: 0.144, alpha: 0.94)
                }
                return UIColor(red: 0.997, green: 0.991, blue: 0.972, alpha: 0.97)
            }
        )
    }

    private var replyPreviewBorderColor: Color {
        if usesMessagingPresentation {
            return PPChatComposerPalette.messagingBorder
        }
        return Color(
            uiColor: UIColor { traitCollection in
                if traitCollection.userInterfaceStyle == .dark {
                    return UIColor(white: 1.0, alpha: 0.16)
                }
                return UIColor(red: 0.145, green: 0.166, blue: 0.165, alpha: 0.12)
            }
        )
    }

    private var replyPreviewShadowColor: Color {
        Color(
            uiColor: UIColor { traitCollection in
                UIColor.black.withAlphaComponent(
                    traitCollection.userInterfaceStyle == .dark ? 0.22 : 0.095
                )
            }
        )
    }

    // MARK: - Body

    var body: some View {
        Group {
            if usesMessagingPresentation {
                messagingModularDock
            } else {
                assistantComposer
            }
        }
        .onAppear {
            isViewVisible = true
            if usesMessagingPresentation {
                handleFocusRequest(state.isFocusedTrigger)
            }
        }
        .onDisappear {
            isViewVisible = false
            pendingStickerPresentation?.cancel()
            pendingStickerPresentation = nil
            resetGestureTracking()
            recorder.cleanup()
            player.cleanup()
        }
        .onChange(of: state.isFocusedTrigger) { shouldFocus in
            handleFocusRequest(shouldFocus)
        }
        .onChange(of: isTextFieldFocused) { focused in
            if focused {
                pendingStickerPresentation?.cancel()
                pendingStickerPresentation = nil
                if usesMessagingPresentation && attachmentsExpanded {
                    closeAttachments()
                }
            } else {
                lastKeyboardDismissalAt = Date()
            }
        }
        .onChange(of: recorder.state) { newState in
            handleRecorderStateChange(newState)
        }
        .onChange(of: state.voiceEnabled) { enabled in
            guard !enabled else { return }
            discardRecording(announce: false)
        }
        .onChange(of: state.thinking) { thinking in
            if thinking { closeAttachments() }
        }
        .onChange(of: scenePhase) { phase in
            guard phase != .active else { return }
            resetGestureTracking()
            recorder.handleAppBecameInactive()
            player.pauseForInterruption()
        }
        .sheet(isPresented: $stickerPickerPresented) {
            if usesMessagingPresentation {
                PPMessageStickerStage { sticker, messageID, completion in
                    onStickerSend(sticker, messageID, completion)
                }
            } else {
                PPStickerPickerSheet { sticker in onStickerTap(sticker) }
            }
        }
    }

    private var assistantComposer: some View {
        VStack(spacing: PPSpace.xs) {
            if state.hasReply {
                replyPreview.transition(contentTransition)
            }

            ZStack(alignment: .trailing) {
                assistantStateContent.transition(contentTransition)
                if showsRecordControl {
                    recordControl
                        .padding(.trailing, PPSpace.sm)
                        .zIndex(4)
                }
            }
            .frame(height: chatBarHeight)
            .background {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(Color.ppElevatedSurface)
                    .overlay {
                        RoundedRectangle(cornerRadius: 19, style: .continuous)
                            .strokeBorder(Color.ppSurfaceBorder, lineWidth: 1)
                    }
            }
            .animation(stateAnimation, value: recorder.state)
            .animation(stateAnimation, value: attachmentsExpanded)
        }
        .frame(height: containerHeight, alignment: .bottom)
        .animation(stateAnimation, value: state.hasReply)
    }

    private var replyPreview: some View {
        HStack(spacing: PPSpace.sm) {
            Capsule()
                .fill(composerAccent)
                .frame(width: 3.0, height: 28.0)

            VStack(alignment: .leading, spacing: 1.0) {
                Text(state.replyTitle)
                    .font(.ppBeirutiSemiBold(size: 11, relativeTo: .caption2))
                    .foregroundStyle(Color.ppTextPrimary)
                    .lineLimit(1)
                Text(state.replySubtitle)
                    .font(.ppBeirutiRegular(size: 12, relativeTo: .caption))
                    .foregroundStyle(Color.ppTextSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            Button {
                onCancelReply()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11.0, weight: .bold))
                    .frame(width: 32.0, height: 32.0)
                    .frame(width: replyCancelHitSize, height: replyCancelHitSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(localized("chat_reply_cancel")))
        }
        .padding(.leading, PPSpace.md)
        .padding(.trailing, PPSpace.xs)
        .frame(
            height: usesMessagingPresentation ? nil : replyPreviewHeight
        )
        .frame(
            minHeight: usesMessagingPresentation ? replyPreviewHeight : nil
        )
        .background {
            ZStack {
                if reduceTransparency {
                    RoundedRectangle(cornerRadius: 16.0, style: .continuous)
                        .fill(Color.ppElevatedSurface)
                } else {
                    RoundedRectangle(cornerRadius: 16.0, style: .continuous)
                        .fill(.regularMaterial)
                }
                RoundedRectangle(cornerRadius: 16.0, style: .continuous)
                    .fill(replyPreviewSurfaceColor)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 16.0, style: .continuous)
                .strokeBorder(replyPreviewBorderColor, lineWidth: 1.0)
        }
        .shadow(
            color: replyPreviewShadowColor.opacity(usesMessagingPresentation ? 0.74 : 1),
            radius: usesMessagingPresentation ? 10.0 : 12.0,
            x: 0.0,
            y: 4.0
        )
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var assistantStateContent: some View {
        switch recorder.state {
        case .idle:
            idleComposer
        case .preparing, .recording:
            activeRecordingComposer
        case .locked, .paused:
            lockedRecordingComposer
        case .previewing:
            previewComposer
        case .failed:
            recordingFailureComposer
        }
    }

    // MARK: - Modular Dock · conversation presentation

    private enum Dock {
        static let inset: CGFloat = 6
        static let hit: CGFloat = 44
        static let gap: CGFloat = 8
        static let textInset: CGFloat = 10
        static let corner: CGFloat = 22
        static let actionCorner: CGFloat = 16
    }

    private var dockHasAction: Bool {
        state.thinking || attachedPhoto != nil || !trimmedMessage.isEmpty || showsRecordControl
    }

    private var dockControlTransition: AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.88))
    }

    /// The draft and the microphone each keep one SwiftUI identity. The lower
    /// corners stay anchored even when the draft lifts to make room for tools.
    private var messagingModularDock: some View {
        VStack(spacing: 0) {
            if state.hasReply {
                messagingReplyPreview
                dockDivider
            }
            ZStack(alignment: .bottomTrailing) {
                dockContent
                    .frame(maxWidth: .infinity, minHeight: textLaneHeight)
                dockPrimaryAction
            }
        }
        .padding(Dock.inset)
        .frame(minHeight: resolvedChatBarHeight)
        .background {
            RoundedRectangle(cornerRadius: Dock.corner, style: .continuous)
                .fill(Color.ppElevatedSurface)
        }
        .overlay {
            RoundedRectangle(cornerRadius: Dock.corner, style: .continuous)
                .strokeBorder(
                    isTextFieldFocused ? composerAccent.opacity(0.56) : composerBorderColor,
                    lineWidth: 1
                )
                .animation(quickAnimation, value: isTextFieldFocused)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var dockDivider: some View {
        Rectangle()
            .fill(composerBorderColor)
            .frame(height: 1)
            .padding(.horizontal, Dock.textInset)
            .padding(.bottom, 4)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var dockContent: some View {
        switch recorder.state {
        case .idle:
            dockEditor
        case .preparing:
            messagingPreparingComposer
        case .recording, .locked, .paused:
            dockCapture
        case .previewing:
            dockPreview
        case .failed:
            dockRecordingFailure
        }
    }

    private var dockEditor: some View {
        VStack(spacing: 0) {
            messagingTextInput
                .font(.ppBeirutiMedium(size: 18, relativeTo: .body))
                .environment(\.layoutDirection, PurePetsMessageTextDirection.resolve(state.message, fallback: layoutDirection))
                .multilineTextAlignment(.leading)
                .foregroundStyle(Color.ppTextPrimary)
                .tint(composerAccent)
                .focused($isTextFieldFocused)
                .disabled(state.thinking)
                .submitLabel(.send)
                .onSubmit(submitMessage)
                .accessibilityLabel(draftPlaceholder)
                .accessibilityIdentifier("pp.chat.composer.text")
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, minHeight: textLaneHeight)
                .background {
                    // Extend the tap area into the field's vertical margins
                    // without intercepting native cursor or selection gestures.
                    Button {
                        isTextFieldFocused = true
                    } label: {
                        Color.clear.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(state.thinking)
                    .accessibilityHidden(true)
                }
                .padding(.leading, attachmentsExpanded ? Dock.textInset : Dock.hit + Dock.gap)
                .padding(.trailing, attachmentsExpanded || !dockHasAction ? Dock.textInset : Dock.hit + Dock.gap)

            if attachmentsExpanded {
                dockDivider
                dockToolStrip
                    .modifier(PPDockToolEntrance(animation: reduceMotion ? nil : quickAnimation))
                    .padding(.leading, Dock.hit)
                    .padding(.trailing, dockHasAction ? Dock.hit : 0)
                    .transition(.identity)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let attachedPhoto {
                Button(action: onRemovePhoto) {
                    Image(uiImage: attachedPhoto)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 38, height: 38)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .frame(width: Dock.hit, height: Dock.hit)
                        .overlay(alignment: .topTrailing) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(Color.ppElevatedSurface, Color.ppTextPrimary)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
                .accessibilityLabel(localized("chat_photo_remove_attachment"))
                .accessibilityIdentifier("pp.chat.composer.removePhoto")
            } else {
                dockToolSwitch
            }
        }
        // A height animation here forces the transcript to lay out every frame.
        // Commit the new height once. Only the switch and action glyphs animate.
        .animation(nil, value: attachmentsExpanded)
    }

    private var dockToolSwitch: some View {
        Button {
            guard !state.thinking, recorder.state == .idle else { return }
            if isTextFieldFocused {
                isTextFieldFocused = false
                lastKeyboardDismissalAt = Date()
                UIApplication.shared.sendAction(
                    #selector(UIResponder.resignFirstResponder),
                    to: nil,
                    from: nil,
                    for: nil
                )
            } else {
                isTextFieldFocused = false
            }
            attachmentsExpanded.toggle()
            UISelectionFeedbackGenerator().selectionChanged()
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .medium))
                .rotationEffect(.degrees(attachmentsExpanded ? 45 : 0))
                .foregroundStyle(attachmentsExpanded ? composerAccent : Color.ppTextPrimary)
                .frame(width: Dock.hit, height: Dock.hit)
                .background {
                    RoundedRectangle(cornerRadius: Dock.actionCorner, style: .continuous)
                        .fill(composerAccent.opacity(attachmentsExpanded ? 0.10 : 0))
                }
                .animation(reduceMotion ? nil : quickAnimation, value: attachmentsExpanded)
                .contentShape(Rectangle())
        }
        .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
        .disabled(state.thinking)
        .accessibilityLabel(localized(attachmentsExpanded ? "chat_attachment_picker_close" : "chat_attachment_picker_title"))
        .accessibilityValue(localized(attachmentsExpanded ? "chat_attachment_picker_expanded" : "chat_attachment_picker_collapsed"))
        .accessibilityIdentifier("pp.chat.composer.attachments")
    }

    private var dockPrimaryAction: some View {
        ZStack {
            if showsRecordControl {
                recordControl
                    .transition(dockControlTransition)
            } else if recorder.state == .idle {
                if state.thinking {
                    ProgressView()
                        .tint(composerAccent)
                        .frame(width: Dock.hit, height: Dock.hit)
                        .accessibilityLabel(localized("chat_status_sending"))
                } else if attachedPhoto != nil || !trimmedMessage.isEmpty {
                    dockSendButton(label: attachedPhoto == nil ? "chat_send_message" : "chat_photo_send", action: submitMessage)
                        .accessibilityIdentifier("pp.chat.composer.send")
                        .transition(dockControlTransition)
                }
            }
        }
        .animation(quickAnimation, value: trimmedMessage.isEmpty)
        .animation(quickAnimation, value: state.thinking)
    }

    private func dockSendButton(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "arrow.up")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(composerOnAccent)
                .frame(width: Dock.hit, height: Dock.hit)
                .background(composerAccent, in: RoundedRectangle(cornerRadius: Dock.actionCorner, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(localized(label))
    }

    private var draftPlaceholder: String {
        localized(attachedPhoto == nil ? "chat_input_placeholder" : "chat_photo_caption")
    }

    @ViewBuilder private var messagingTextInput: some View {
        if #available(iOS 16.0, *) {
            TextField(draftPlaceholder, text: $state.message, axis: .vertical)
                .lineLimit(1...(dynamicTypeSize.isAccessibilitySize ? 2 : (attachmentsExpanded ? 3 : 5)))
        } else {
            // iOS 15 retains its native, horizontally scrolling text field.
            TextField(draftPlaceholder, text: $state.message)
        }
    }

    // Keep every tool at least 44 pt wide. Large windows can also show
    // names. A narrow split view can scroll this row without moving the ends.
    private var dockToolStrip: some View {
        Group {
            if #available(iOS 16.0, *), !dynamicTypeSize.isAccessibilitySize {
                ViewThatFits(in: .horizontal) {
                    dockTools(labeled: true)
                    dockTools(labeled: false)
                    scrollingDockTools
                }
            } else {
                scrollingDockTools
            }
        }
        .frame(maxWidth: .infinity, minHeight: Dock.hit)
        .accessibilityIdentifier("pp.chat.composer.tool-stage")
    }

    private var scrollingDockTools: some View {
        GeometryReader { bounds in
            ScrollView(.horizontal, showsIndicators: false) {
                dockTools(labeled: false)
                    .frame(minWidth: bounds.size.width)
            }
        }
        .frame(height: Dock.hit)
    }

    private func dockTools(labeled: Bool) -> some View {
        HStack(spacing: 0) {
            messagingTool("chat_attachment_photo_title", symbol: "camera", labeled: labeled) { onCameraTap() }
            messagingTool("chat_stickers_title", symbol: "face.smiling", labeled: labeled) { requestStickerPickerPresentation() }
            messagingTool("chat_attachment_video_title", symbol: "video", labeled: labeled) { onVideoTap() }
            if contactEnabled {
                messagingTool("chat_attachment_contact_title", symbol: "person.crop.rectangle", labeled: labeled) { onContactTap() }
            }
        }
    }

    private func requestStickerPickerPresentation() {
        let keyboardWasFocused = isTextFieldFocused
        let elapsedSinceDismissal = lastKeyboardDismissalAt.map { Date().timeIntervalSince($0) }
        let dismissalCooldown: TimeInterval = 0.28

        if keyboardWasFocused {
            isTextFieldFocused = false
            lastKeyboardDismissalAt = Date()
        }
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )

        let delay: TimeInterval
        if keyboardWasFocused {
            delay = dismissalCooldown
        } else if let elapsed = elapsedSinceDismissal, elapsed < dismissalCooldown {
            delay = max(0, dismissalCooldown - elapsed)
        } else {
            delay = 0
        }

        pendingStickerPresentation?.cancel()
        pendingStickerPresentation = nil

        let present: () -> Void = {
            pendingStickerPresentation = nil
            guard isViewVisible, recorder.state == .idle, !state.thinking else { return }
            if let onPresentStickerPicker {
                onPresentStickerPicker()
            } else {
                stickerPickerPresented = true
            }
        }

        if delay > 0 {
            let workItem = DispatchWorkItem(block: present)
            pendingStickerPresentation = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
        } else {
            present()
        }
    }

    private func messagingTool(
        _ key: String, symbol: String, labeled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button {
            guard attachmentsExpanded, recorder.state == .idle, !state.thinking else { return }
            closeAttachments()
            // Commit the collapsed layout before asking UIKit or the sticker
            // sheet to present, and discard taps from a departed conversation.
            DispatchQueue.main.async {
                guard isViewVisible, recorder.state == .idle, !state.thinking else { return }
                action()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .regular))
                if labeled {
                    Text(localized(key))
                        .font(.ppBeirutiSemiBold(size: 15, relativeTo: .subheadline))
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, labeled ? Dock.gap : 0)
            .frame(minWidth: Dock.hit, maxWidth: .infinity, minHeight: Dock.hit)
            .contentShape(Rectangle())
        }
        .foregroundStyle(Color.ppTextPrimary)
        .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(localized(key))
        .accessibilityShowsLargeContentViewer {
            Label(localized(key), systemImage: symbol)
        }
        .accessibilityIdentifier("pp.chat.tool.\(key)")
    }

    private var messagingReplyPreview: some View {
        HStack(spacing: Dock.gap) {
            VStack(alignment: .leading, spacing: 1) {
                Text(state.replyTitle)
                    .font(.ppBeirutiSemiBold(size: 14, relativeTo: .subheadline))
                    .foregroundStyle(composerAccent)
                    .lineLimit(1)
                Text(state.replySubtitle)
                    .environment(\.layoutDirection, PurePetsMessageTextDirection.resolve(state.replySubtitle, fallback: layoutDirection))
                    .font(.ppBeirutiRegular(size: 15, relativeTo: .subheadline))
                    .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                    .foregroundStyle(Color.ppTextSecondary)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 12)
            .overlay(alignment: .leading) {
                Capsule().fill(composerAccent).frame(width: 3).accessibilityHidden(true)
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
            Button(action: onCancelReply) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.ppTextSecondary)
                    .frame(width: Dock.hit, height: Dock.hit)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(localized("chat_reply_cancel"))
        }
        .padding(.leading, Dock.textInset)
        .padding(.bottom, 4)
        .accessibilityIdentifier("pp.chat.composer.reply")
    }

    // MARK: - Modular Dock · voice

    private var dockCapture: some View {
        let held = recorder.state == .recording
        let paused = recorder.state == .paused
        return VStack(spacing: 0) {
            HStack(spacing: Dock.gap) {
                recordingStatusDot
                Text(formatDuration(recorder.duration))
                    .font(.ppBeirutiSemiBold(size: 16, relativeTo: .subheadline))
                    .monospacedDigit()
                    .foregroundStyle(Color.ppTextPrimary)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
                PPVoiceWaveformView(
                    levels: Array(recorder.levels.suffix(VoiceMetrics.lockedWaveformCount)),
                    tint: paused ? Color.ppTextSecondary : composerAccent,
                    isActive: !paused
                )
                // Fixed-width waveform bars yield to the timer on narrow screens.
                .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
                .frame(height: 38)
                .clipped()
                .accessibilityHidden(true)
            }
            .frame(minHeight: Dock.hit)
            .padding(.horizontal, Dock.textInset)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(localized(recordControlStatusKey))
            .accessibilityValue(formatDuration(recorder.duration))

            dockDivider
            if held {
                recordingGuidance
                    .frame(maxWidth: .infinity, minHeight: Dock.hit, alignment: .leading)
                    .padding(.leading, Dock.textInset)
                    .padding(.trailing, Dock.hit + Dock.gap)
            } else {
                HStack(spacing: Dock.gap) {
                    dockDiscard
                    dockTransportButton(
                        symbol: paused ? "mic.fill" : "pause.fill",
                        key: paused ? "voice_resume" : "voice_pause",
                        action: toggleRecordingPause
                    )
                    Button(action: finishForPreview) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(composerAccent)
                            .frame(width: Dock.hit, height: Dock.hit)
                            .background(composerAccent.opacity(0.10), in: RoundedRectangle(cornerRadius: Dock.actionCorner, style: .continuous))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
                    .accessibilityLabel(localized("voice_preview"))
                }
            }
        }
    }

    private var dockPreview: some View {
        VStack(spacing: 0) {
            // The seek track already converts physical X to logical progress.
            // Give it one coordinate system to avoid mirroring twice in RTL.
            if dynamicTypeSize.isAccessibilitySize {
                dockPreviewTime
                dockSeekTrack
            } else {
                HStack(spacing: Dock.gap) {
                    dockPreviewTime
                    dockSeekTrack
                }
            }
            dockDivider
            HStack(spacing: Dock.gap) {
                dockDiscard
                dockTransportButton(
                    symbol: player.isPlaying ? "pause.fill" : "play.fill",
                    key: player.isPlaying ? "voice_pause" : "voice_play",
                    failed: player.playbackFailed,
                    action: togglePreviewPlayback
                )
                dockSendButton(label: "voice_send", action: commitRecordingForSend)
                    .disabled(state.thinking)
            }
        }
    }

    private var dockSeekTrack: some View {
        previewProgressTrack
            .environment(\.layoutDirection, .leftToRight)
            .frame(minWidth: Dock.hit, maxWidth: .infinity)
            .padding(.horizontal, Dock.textInset)
    }

    private var dockPreviewTime: some View {
        Text(previewTimeDescription)
            .font(.ppBeirutiMedium(size: 15, relativeTo: .subheadline))
            .monospacedDigit()
            .foregroundStyle(Color.ppTextSecondary)
            .lineLimit(1)
            .padding(.leading, Dock.textInset)
            .layoutPriority(1)
            .accessibilityHidden(true)
    }

    private var previewTimeDescription: String {
        String(format: "%@ / %@", formatDuration(player.currentTime),
               formatDuration(max(player.duration, recorder.duration)))
    }

    private var dockDiscard: some View {
        Button {
            discardRecording(announce: true)
        } label: {
            Image(systemName: "trash")
                .font(.system(size: 18, weight: .regular))
                .foregroundStyle(Color.ppTextSecondary)
                .frame(width: Dock.hit, height: Dock.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(localized("voice_discard"))
    }

    private func dockTransportButton(
        symbol: String, key: String, failed: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: Dock.gap) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .semibold))
                if !dynamicTypeSize.isAccessibilitySize {
                    Text(localized(key))
                        .font(.ppBeirutiSemiBold(size: 16, relativeTo: .body))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(failed ? Color.ppError : Color.ppTextPrimary)
            .frame(maxWidth: .infinity, minHeight: Dock.hit)
            .contentShape(Rectangle())
        }
        .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
        .accessibilityLabel(localized(key))
        .accessibilityShowsLargeContentViewer { Label(localized(key), systemImage: symbol) }
    }

    private var dockRecordingFailure: some View {
        let denied = recorder.failure == .permissionDenied
        return VStack(spacing: 0) {
            Text(localized(failureLocalizationKey))
                .font(.ppBeirutiMedium(size: 16, relativeTo: .body))
                .foregroundStyle(Color.ppTextPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Dock.textInset)
                .padding(.vertical, Dock.gap)
            dockDivider
            HStack(spacing: Dock.gap) {
                Button {
                    if denied {
                        openMicrophoneSettings()
                    } else {
                        recorder.resetFailure()
                    }
                } label: {
                    Text(localized(denied ? "voice_open_settings" : "voice_retry"))
                        .font(.ppBeirutiSemiBold(size: 16, relativeTo: .body))
                        .foregroundStyle(composerAccent)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, Dock.textInset)
                        .frame(maxWidth: .infinity, minHeight: Dock.hit, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
                Button {
                    recorder.resetFailure()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.ppTextSecondary)
                        .frame(width: Dock.hit, height: Dock.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PPVoiceActionButtonStyle(reduceMotion: reduceMotion))
                .accessibilityLabel(localized("voice_dismiss"))
            }
        }
    }

    private func openMicrophoneSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    private func toggleRecordingPause() {
        if recorder.state == .paused {
            recorder.resumeRecording()
        } else if recorder.state == .locked {
            recorder.pauseRecording()
        }
    }

    private func finishForPreview() {
        player.cleanup()
        _ = recorder.stopAndPreview()
    }

    private func togglePreviewPlayback() {
        guard let url = recorder.recordingURL else { return }
        if player.isPlaying {
            player.pausePlayback()
        } else {
            player.startPlayback(url: url)
        }
    }

    // MARK: - Assistant editor

    private var idleComposer: some View {
        HStack(spacing: PPSpace.xs) {
            AttachmentButton(
                needsRotation: $attachmentsExpanded,
                iconName: "plus",
                iconSize: 18,
                tint: composerAccent,
                selectedSurface: usesMessagingPresentation
                    ? composerAccent.opacity(0.10)
                    : .clear,
                expandedRotationDegrees: usesMessagingPresentation ? 45 : 137
            ) {
                guard !state.thinking else { return }
                isTextFieldFocused = false
                withAnimation(stateAnimation) {
                    attachmentsExpanded.toggle()
                }
            }
            .disabled(state.thinking)
            .opacity(state.thinking ? 0.46 : 1.0)
            .accessibilityLabel(
                localized(
                    attachmentsExpanded
                        ? "chat_attachment_picker_close"
                        : "chat_attachment_picker_title"
                )
            )
            .accessibilityValue(
                localized(
                    attachmentsExpanded
                        ? "chat_attachment_picker_expanded"
                        : "chat_attachment_picker_collapsed"
                )
            )
            .accessibilityIdentifier("pp.chat.composer.attachments")

            Group {
                if attachmentsExpanded {
                    attachmentActions
                } else {
                    textComposer
                }
            }
            .transition(contentTransition)
        }
        .padding(.leading, PPSpace.xs)
        .padding(
            .trailing,
            showsRecordControl ? recordControlHitSize + PPSpace.md : PPSpace.sm
        )
    }

    private var attachmentActions: some View {
        HStack(spacing: 0.0) {
            AttachmentButton(
                needsRotation: .constant(false),
                iconName: "camera",
                iconSize: 17,
                tint: composerAccent
            ) {
                closeAttachments()
                onCameraTap()
            }
            .accessibilityLabel(localized("chat_attachment_photo_title"))
            .accessibilityIdentifier("pp.chat.composer.photo")

            AttachmentButton(
                needsRotation: .constant(false),
                iconName: stickerIconName,
                iconSize: 17,
                tint: composerAccent
            ) {
                closeAttachments()
                requestStickerPickerPresentation()
            }
            .accessibilityLabel(Text(localized("chat_stickers_button_accessibility")))
            .accessibilityIdentifier("pp.chat.composer.stickers")

            AttachmentButton(
                needsRotation: .constant(false),
                iconName: "video.fill",
                iconSize: 17,
                tint: composerAccent
            ) {
                closeAttachments()
                onVideoTap()
            }
            .accessibilityLabel(localized("chat_attachment_video_title"))
            .accessibilityIdentifier("pp.chat.composer.video")

            Spacer(minLength: 0.0)
        }
    }

    private var textComposer: some View {
        HStack(spacing: PPSpace.xs) {
            TextField(
                localized("chat_input_placeholder"),
                text: $state.message
            )
            .font(.ppBeirutiMedium(size: 16, relativeTo: .body))
            .focused($isTextFieldFocused)
            .foregroundStyle(Color.ppTextPrimary)
            .tint(composerAccent)
            .submitLabel(.send)
            .disabled(state.thinking)
            .accessibilityIdentifier("pp.chat.composer.text")
            .onSubmit {
                submitMessage()
            }

            if state.thinking {
                ProgressView()
                    .tint(composerAccent)
                    .frame(width: 36.0, height: 36.0)
                    .accessibilityLabel(localized("nova_thinking"))
            } else if !trimmedMessage.isEmpty {
                voiceActionButton(
                    systemName: "arrow.up",
                    foreground: composerOnAccent,
                    background: composerAccent,
                    accessibilityLabel: localized("chat_send_message")
                ) {
                    submitMessage()
                }
                .accessibilityIdentifier("pp.chat.composer.send")
                .transition(.opacity.combined(with: .scale(scale: 0.88)))
            }
        }
        .padding(.leading, usesMessagingPresentation ? PPSpace.sm : PPSpace.md)
        .padding(.trailing, PPSpace.xs)
        .frame(height: textLaneHeight)
        .background {
            if !usesMessagingPresentation {
                Capsule(style: .continuous)
                    .fill(composerFieldSurfaceColor)
                    .overlay {
                        Capsule(style: .continuous)
                            .strokeBorder(
                                composerAccent.opacity(0.08),
                                lineWidth: 1.0 / UIScreen.main.scale
                            )
                    }
            }
        }
    }

    // MARK: - Active Hold Recording

    private var messagingPreparingComposer: some View {
        HStack(spacing: PPSpace.sm) {
            ProgressView()
                .controlSize(.small)
                .tint(composerAccent)
                .accessibilityHidden(true)

            Text(localized("voice_preparing"))
                .font(.ppBeirutiMedium(size: 14, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextSecondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
        .padding(.leading, Dock.textInset)
        .padding(.trailing, recordControlHitSize + Dock.gap)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var activeRecordingComposer: some View {
        HStack(spacing: PPSpace.sm) {
            if recorder.state == .preparing {
                Text(localized("voice_preparing"))
                    .font(.ppBeirutiMedium(size: 15, relativeTo: .subheadline))
                    .foregroundStyle(Color.ppTextSecondary)

                Spacer(minLength: 0.0)
            } else {
                recordingStatusDot

                Text(formatDuration(recorder.duration))
                    .font(.ppBeirutiMedium(size: 14, relativeTo: .caption))
                    .monospacedDigit()
                    .foregroundStyle(Color.ppError)
                    .frame(minWidth: 38.0, alignment: .leading)

                if !dynamicTypeSize.isAccessibilitySize {
                    PPVoiceWaveformView(
                        levels: Array(
                            recorder.levels.suffix(
                                VoiceMetrics.compactWaveformCount
                            )
                        ),
                        tint: composerAccent
                    )
                    .frame(width: 100.0)
                }

                Spacer(minLength: PPSpace.xs)
                recordingGuidance
            }
        }
        .padding(.leading, PPSpace.md)
        .padding(
            .trailing,
            recordControlHitSize + PPSpace.lg
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var recordingGuidance: some View {
        let isLockGuidance = lockProgress > 0.08 && !cancelArmed
        let textKey = isLockGuidance
            ? "voice_slide_up_to_lock"
            : (cancelArmed
               ? "voice_release_to_cancel"
               : "voice_slide_to_cancel")
        let color: Color =
            cancelArmed
            ? .ppError
            : (isLockGuidance && lockProgress > 0.72
               ? composerAccent
               : .ppTextSecondary)

        return HStack(spacing: PPSpace.xs) {
            Image(
                systemName: isLockGuidance
                ? (lockProgress > 0.72 ? "lock.fill" : "lock.open.fill")
                : (layoutDirection == .rightToLeft
                   ? "chevron.right"
                   : "chevron.left")
            )
            .font(.system(size: 12.0, weight: .semibold))

            Text(localized(textKey))
                .font(.ppBeirutiMedium(size: 13, relativeTo: .caption))
                .lineLimit(usesMessagingPresentation ? nil : (dynamicTypeSize.isAccessibilitySize ? 1 : 2))
                .multilineTextAlignment(.leading)
        }
        .foregroundStyle(color)
        .frame(maxWidth: usesMessagingPresentation ? .infinity : 118.0, alignment: usesMessagingPresentation ? .leading : .trailing)
        .offset(
            x: cancelVisualDirection * min(cancelProgress, 1.0) * 5.0,
            y: -min(lockProgress, 1.0) * 3.0
        )
    }

    // MARK: - Locked Recording

    private var lockedRecordingComposer: some View {
        HStack(spacing: PPSpace.xs) {
            voiceActionButton(
                systemName: voiceSymbol(.discard),
                foreground: .ppError,
                background: Color.ppError.opacity(0.10),
                accessibilityLabel: localized("voice_discard")
            ) {
                discardRecording(announce: true)
            }

            HStack(spacing: PPSpace.sm) {
                if recorder.state == .paused {
                    Image(systemName: voiceSymbol(.paused))
                        .font(.system(size: 15.0, weight: .semibold))
                        .foregroundStyle(Color.ppWarning)
                } else {
                    recordingStatusDot
                }

                Text(formatDuration(recorder.duration))
                    .font(.ppBeirutiMedium(size: 14, relativeTo: .caption))
                    .monospacedDigit()
                    .foregroundStyle(
                        recorder.state == .paused
                            ? Color.ppWarning
                            : Color.ppError
                    )

                if !dynamicTypeSize.isAccessibilitySize {
                    PPVoiceWaveformView(
                        levels: Array(
                            recorder.levels.suffix(
                                VoiceMetrics.lockedWaveformCount
                            )
                        ),
                        tint: composerAccent,
                        isActive: recorder.state == .locked
                    )
                    .frame(maxWidth: .infinity)
                } else {
                    Spacer(minLength: 0.0)
                }
            }
            .frame(maxWidth: .infinity)

            voiceActionButton(
                systemName: recorder.state == .paused
                    ? voiceSymbol(.resume)
                    : voiceSymbol(.pause),
                foreground: .ppTextPrimary,
                background: composerAccent.opacity(0.10),
                accessibilityLabel: localized(
                    recorder.state == .paused
                        ? "voice_resume"
                        : "voice_pause"
                )
            ) {
                toggleRecordingPause()
            }

            voiceActionButton(
                systemName: voiceSymbol(.finishRecording),
                foreground: .ppWarning,
                background: Color.ppWarning.opacity(0.11),
                accessibilityLabel: localized("voice_preview")
            ) {
                finishForPreview()
            }
        }
        .padding(.horizontal, PPSpace.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Preview

    private var previewComposer: some View {
        HStack(spacing: PPSpace.xs) {
            voiceActionButton(
                systemName: voiceSymbol(.discard),
                foreground: .ppError,
                background: Color.ppError.opacity(0.10),
                accessibilityLabel: localized("voice_discard")
            ) {
                discardRecording(announce: true)
            }

            voiceActionButton(
                systemName: player.isPlaying
                    ? voiceSymbol(.pause)
                    : voiceSymbol(.preview),
                foreground: player.playbackFailed ? .ppError : composerAccent,
                background: (
                    player.playbackFailed
                    ? Color.ppError
                    : composerAccent
                ).opacity(0.10),
                accessibilityLabel: localized(
                    player.isPlaying
                        ? "voice_pause"
                        : "voice_play"
                )
            ) {
                togglePreviewPlayback()
            }

            VStack(spacing: 1.0) {
                previewProgressTrack
                    .padding(.horizontal, 14.0)

                Text(previewTimeDescription)
                .font(.ppBeirutiMedium(size: 11.5, relativeTo: .caption2))
                .monospacedDigit()
                .foregroundStyle(Color.ppTextTertiary)
            }
            .frame(maxWidth: .infinity)

            voiceActionButton(
                systemName: "arrow.up",
                foreground: composerOnAccent,
                background: composerAccent,
                accessibilityLabel: localized("voice_send")
            ) {
                commitRecordingForSend()
            }
        }
        .padding(.horizontal, PPSpace.sm)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var previewProgressTrack: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width, 1.0)
            let progress = min(max(player.progress, 0.0), 1.0)
            let knobX = layoutDirection == .rightToLeft
                ? width - (width * progress)
                : width * progress

            ZStack(alignment: layoutDirection == .rightToLeft ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(Color(uiColor: .tertiarySystemFill))
                    .frame(height: 4.0)

                Capsule(style: .continuous)
                    .fill(composerAccent)
                    .frame(width: max(width * progress, progress > 0 ? 4.0 : 0.0), height: 4.0)

                Circle()
                    .fill(composerAccent)
                    .frame(width: 12.0, height: 12.0)
                    .shadow(
                        color: composerAccent.opacity(0.22),
                        radius: 3.0,
                        x: 0.0,
                        y: 1.0
                    )
                    .position(x: knobX, y: proxy.size.height * 0.5)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0.0)
                    .onChanged { gesture in
                        let rawProgress =
                            min(max(gesture.location.x / width, 0.0), 1.0)
                        let logicalProgress =
                            layoutDirection == .rightToLeft
                            ? 1.0 - rawProgress
                            : rawProgress
                        player.seek(to: logicalProgress)
                    }
            )
        }
        .frame(height: usesMessagingPresentation ? Dock.hit : 30.0)
        .accessibilityElement()
        .accessibilityLabel(localized("voice_preview_progress"))
        .accessibilityValue(previewTimeDescription)
        .accessibilityAdjustableAction { direction in
            let total = max(player.duration, recorder.duration)
            guard total > 0.0 else { return }
            let step = min(5.0 / total, 0.20)
            switch direction {
            case .increment:
                player.seek(to: min(player.progress + step, 1.0))
            case .decrement:
                player.seek(to: max(player.progress - step, 0.0))
            @unknown default:
                break
            }
        }
    }

    // MARK: - Failure

    private var recordingFailureComposer: some View {
        HStack(spacing: PPSpace.sm) {
            Image(systemName: voiceSymbol(.failure))
                .font(.system(size: 18.0, weight: .semibold))
                .foregroundStyle(Color.ppError)
                .accessibilityHidden(true)

            Text(localized(failureLocalizationKey))
                .font(.ppBeirutiMedium(size: 13, relativeTo: .subheadline))
                .foregroundStyle(Color.ppTextPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            if recorder.failure == .permissionDenied {
                voiceActionButton(
                    systemName: "gearshape.fill",
                    foreground: composerAccent,
                    background: composerAccent.opacity(0.10),
                    accessibilityLabel: localized("voice_open_settings")
                ) {
                    openMicrophoneSettings()
                }
            } else {
                voiceActionButton(
                    systemName: "arrow.clockwise",
                    foreground: composerAccent,
                    background: composerAccent.opacity(0.10),
                    accessibilityLabel: localized("voice_retry")
                ) {
                    recorder.resetFailure()
                }
            }

            voiceActionButton(
                systemName: voiceSymbol(.cancel),
                foreground: .ppTextSecondary,
                background: Color(uiColor: .tertiarySystemFill),
                accessibilityLabel: localized("voice_dismiss")
            ) {
                recorder.resetFailure()
            }
        }
        .padding(.horizontal, PPSpace.md)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Record Control

    private var recordControl: some View {
        let active =
            recorder.state == .recording || recorder.state == .preparing
        let controlColor: Color = cancelArmed ? .ppError : composerAccent
        let audioScale =
            recorder.state == .recording && !reduceMotion
            ? 1.0 + min(microphoneLevel, 1.0) * 0.10
            : 1.0
        let pressedScale = recordingGestureActive ? 0.94 : 1.0

        return ZStack {
            if active {
                Circle()
                    .stroke(
                        controlColor.opacity(0.18),
                        lineWidth: 2.0
                    )
                    .scaleEffect(
                        1.10 + (
                            reduceMotion
                            ? 0.0
                            : min(microphoneLevel, 1.0) * 0.08
                        )
                    )
                    .opacity(recorder.state == .preparing ? 0.52 : 1.0)
            }

            if usesMessagingPresentation && !active {
                RoundedRectangle(cornerRadius: Dock.actionCorner, style: .continuous)
                    .fill(controlColor.opacity(0.10))
            } else {
                Circle()
                    .fill(active ? controlColor : controlColor.opacity(0.11))
            }

            if recorder.state == .preparing {
                Image(systemName: voiceSymbol(.preparing))
                    .font(.system(size: 18.0, weight: .semibold))
                    .foregroundStyle(
                        usesMessagingPresentation
                            ? composerOnAccent
                            : composerAccent
                    )
                    .opacity(reduceMotion ? 1.0 : 0.82)
            } else {
                Image(
                    systemName: cancelArmed
                    ? voiceSymbol(.cancel)
                    : (recorder.state == .recording
                       ? voiceSymbol(.recordingMeter)
                       : voiceSymbol(.idle))
                )
                    .font(.system(size: 18.0, weight: .semibold))
                    .foregroundStyle(active ? composerOnAccent : controlColor)
            }

            if recorder.state == .recording {
                Circle()
                    .trim(from: 0.0, to: max(cancelProgress, lockProgress))
                    .stroke(
                        cancelProgress >= lockProgress
                            ? Color.ppError
                            : composerAccent,
                        style: StrokeStyle(
                            lineWidth: 2.0,
                            lineCap: .round
                        )
                    )
                    .rotationEffect(.degrees(-90.0))
                    .padding(2.0)
            }
        }
        .frame(
            width: active ? VoiceMetrics.controlSize : recordControlHitSize,
            height: active ? VoiceMetrics.controlSize : recordControlHitSize
        )
        .scaleEffect(reduceMotion ? 1.0 : pressedScale * audioScale)
        .offset(
            x: cancelVisualDirection * min(cancelProgress, 1.0) * 9.0,
            y: -min(lockProgress, 1.0) * 8.0
        )
        .frame(
            width: recordControlHitSize,
            height: recordControlHitSize
        )
        .contentShape(RoundedRectangle(cornerRadius: usesMessagingPresentation ? 0 : VoiceMetrics.controlSize / 2))
        .gesture(recordingGesture)
        .animation(quickAnimation, value: recordingGestureActive)
        .animation(quickAnimation, value: recorder.state)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: microphoneLevel)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(localized("voice_record_action"))
        .accessibilityIdentifier("pp.chat.composer.voice")
        .accessibilityValue(localized(recordControlStatusKey))
        .accessibilityHint(localized("voice_record_hint"))
        .accessibilityAction {
            beginAccessibleLockedRecording()
        }
    }

    private var recordingStatusDot: some View {
        Group {
            if usesMessagingPresentation {
                // The measured waveform already conveys live input; the
                // recording status remains legible without a second loop.
                Circle()
                    .fill(recorder.state == .paused ? Color.ppWarning : Color.ppError)
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
            } else {
                PPVoiceRecordingDot(active: recorder.state != .paused)
            }
        }
    }

    private var cancelVisualDirection: CGFloat {
        layoutDirection == .rightToLeft ? 1.0 : -1.0
    }

    private var recordControlStatusKey: String {
        switch recorder.state {
        case .preparing:
            return "voice_preparing"
        case .recording:
            return "voice_recording"
        case .locked:
            return "voice_locked_status"
        case .paused:
            return "voice_paused_status"
        case .previewing:
            return "voice_preview_ready"
        case .failed:
            return failureLocalizationKey
        case .idle:
            return "voice_record_action"
        }
    }

    // MARK: - Gesture State Machine

    private var recordingGesture: some Gesture {
        DragGesture(minimumDistance: 0.0, coordinateSpace: .local)
            .onChanged { value in
                handleRecordDragChanged(value)
            }
            .onEnded { value in
                handleRecordDragEnded(value)
            }
    }

    private func handleRecordDragChanged(
        _ value: DragGesture.Value
    ) {
        if didLockDuringGesture {
            return
        }

        if !recordingGestureActive {
            beginRecordGesture()
        }

        guard recordingGestureActive,
              recorder.state == .preparing ||
                recorder.state == .recording else {
            return
        }

        dragOffset = value.translation
        updateCancelArming()

        guard !cancelArmed,
              lockProgress >= 1.0,
              lockProgress >= cancelProgress else {
            return
        }

        if recorder.state == .preparing {
            pendingLockAfterPreparation = true
            return
        }

        if recorder.lockRecording() {
            didLockDuringGesture = true
            recordingGestureActive = false
            dragOffset = .zero
            cancelArmed = false
        }
    }

    private func handleRecordDragEnded(
        _ value: DragGesture.Value
    ) {
        dragOffset = value.translation
        updateCancelArming()

        if didLockDuringGesture {
            resetGestureTracking()
            return
        }

        if cancelArmed {
            if recorder.state == .preparing {
                recorder.cancelPendingStart()
            } else {
                recorder.cancelAndDiscard()
            }
            announce("voice_recording_cancelled")
            resetGestureTracking()
            return
        }

        if recorder.state == .preparing {
            // A released permission gesture becomes a safe hands-free record,
            // never a delayed runaway recorder and never an accidental send.
            pendingLockAfterPreparation = true
            recordingGestureActive = false
            dragOffset = .zero
            cancelArmed = false
            return
        }

        guard recorder.state == .recording else {
            resetGestureTracking()
            return
        }

        let elapsed =
            recordingPressBeganAt.map {
                Date().timeIntervalSince($0)
            } ?? 0.0

        if elapsed <= VoiceMetrics.quickTapDuration ||
            recorder.duration < recorder.minimumDuration {
            _ = recorder.lockRecording()
        } else {
            commitRecordingForSend()
        }

        resetGestureTracking()
    }

    private func beginRecordGesture() {
        guard state.voiceEnabled,
              !state.thinking,
              recorder.state == .idle || recorder.state == .failed else {
            return
        }

        if recorder.state == .failed {
            recorder.resetFailure()
        }

        player.cleanup()
        isTextFieldFocused = false
        closeAttachments()

        recordingGestureActive = true
        recordingPressBeganAt = Date()
        pendingLockAfterPreparation = false
        cancelArmed = false
        cancelThresholdFeedbackSent = false
        didLockDuringGesture = false
        dragOffset = .zero

        recorder.startRecording { started in
            guard started else {
                resetGestureTracking()
                return
            }

            guard pendingLockAfterPreparation else { return }
            pendingLockAfterPreparation = false
            _ = recorder.lockRecording()
            resetGestureTracking()
        }
    }

    private func beginAccessibleLockedRecording() {
        guard state.voiceEnabled, !state.thinking,
              recorder.state == .idle || recorder.state == .failed else {
            return
        }

        if recorder.state == .failed {
            recorder.resetFailure()
        }

        isTextFieldFocused = false
        closeAttachments()
        pendingLockAfterPreparation = true

        recorder.startRecording { started in
            guard started else {
                pendingLockAfterPreparation = false
                return
            }
            pendingLockAfterPreparation = false
            _ = recorder.lockRecording()
        }
    }

    private func updateCancelArming() {
        let shouldArm: Bool
        if cancelArmed {
            shouldArm =
                cancelProgress >= VoiceMetrics.cancelDisarmFraction
        } else {
            shouldArm = cancelProgress >= 1.0
        }

        if shouldArm && !cancelArmed && !cancelThresholdFeedbackSent {
            PPHapticManager.triggerSelection()
            cancelThresholdFeedbackSent = true
        } else if !shouldArm && cancelProgress < 0.40 {
            cancelThresholdFeedbackSent = false
        }
        cancelArmed = shouldArm
    }

    private func resetGestureTracking() {
        dragOffset = .zero
        recordingGestureActive = false
        recordingPressBeganAt = nil
        pendingLockAfterPreparation = false
        cancelArmed = false
        cancelThresholdFeedbackSent = false
        didLockDuringGesture = false
    }

    // MARK: - Voice Actions

    private func commitRecordingForSend() {
        player.cleanup()
        guard let (url, duration) = recorder.finishAndGetURL() else {
            return
        }
        onSendAudio(url, duration)
    }

    private func discardRecording(announce shouldAnnounce: Bool) {
        player.cleanup()
        if recorder.state == .preparing {
            recorder.cancelPendingStart()
        } else if recorder.state == .failed {
            recorder.resetFailure()
        } else {
            recorder.cancelAndDiscard()
        }
        resetGestureTracking()
        if shouldAnnounce {
            announce("voice_recording_cancelled")
        }
    }

    private func handleRecorderStateChange(
        _ newState: PPVoiceRecordingState
    ) {
        switch newState {
        case .idle:
            break
        case .preparing:
            break
        case .recording:
            announce("voice_recording")
        case .locked:
            resetGestureTracking()
            announce("voice_locked_status")
        case .paused:
            resetGestureTracking()
            announce("voice_paused_status")
        case .previewing:
            resetGestureTracking()
            if let url = recorder.recordingURL {
                player.preparePlayback(url: url)
            }
            announce("voice_preview_ready")
        case .failed:
            resetGestureTracking()
            player.cleanup()
            announce(failureLocalizationKey)
        }
    }

    private var failureLocalizationKey: String {
        switch recorder.failure {
        case .some(.permissionDenied):
            return "voice_microphone_permission"
        case .some(.tooShort):
            return "voice_recording_too_short"
        case .some(.interrupted):
            return "voice_recording_interrupted"
        case .some(.audioSessionUnavailable),
             .some(.recorderUnavailable),
             .none:
            return "voice_recording_failed"
        }
    }

    private func voiceSymbol(_ symbol: VoiceSymbol) -> String {
        switch symbol {
        case .idle:
            return selectedVoiceSymbol("microphone.fill", fallback: "mic.fill")
        case .preparing:
            return selectedVoiceSymbol("microphone.badge.plus.fill", fallback: "mic.fill")
        case .recordingMeter:
            return selectedVoiceSymbol("microphone.and.signal.meter.fill", fallback: "mic.fill")
        case .cancel, .discard, .failure:
            return selectedVoiceSymbol("microphone.badge.xmark.fill", fallback: "xmark")
        case .paused, .pause:
            return "mic.slash.fill"
        case .resume:
            return selectedVoiceSymbol("microphone.badge.plus", fallback: "mic.fill")
        case .finishRecording:
            return selectedVoiceSymbol("stop.fill", fallback: "stop.fill")
        case .preview:
            return selectedVoiceSymbol("play.fill", fallback: "play.fill")
        }
    }

    private func selectedVoiceSymbol(
        _ preferredName: String,
        fallback: String
    ) -> String {
        if #available(iOS 18.0, *), UIImage(systemName: preferredName) != nil {
            return preferredName
        }
        return fallback
    }

    private var stickerIconName: String {
        if UIImage(systemName: "sticker") != nil {
            return "sticker"
        }
        return "face.smiling"
    }

    // MARK: - Shared Controls

    private func voiceActionButton(
        systemName: String,
        foreground: Color,
        background: Color,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14.0, weight: .semibold))
                .foregroundStyle(foreground)
                .frame(width: 36.0, height: 36.0)
                .background(background, in: Circle())
                .frame(width: voiceActionHitSize, height: voiceActionHitSize)
                .contentShape(Circle())
        }
        .buttonStyle(
            PPVoiceActionButtonStyle(reduceMotion: reduceMotion)
        )
        .accessibilityLabel(accessibilityLabel)
    }

    // MARK: - Text / Attachment Actions

    private func closeAttachments() {
        if usesMessagingPresentation {
            attachmentsExpanded = false
        } else {
            withAnimation(stateAnimation) {
                attachmentsExpanded = false
            }
        }
    }

    private func handleFocusRequest(_ shouldFocus: Bool) {
        guard shouldFocus else { return }
        if !usesMessagingPresentation {
            isTextFieldFocused = true
            state.isFocusedTrigger = false
            return
        }
        guard recorder.state == .idle else {
            state.isFocusedTrigger = false
            return
        }

        closeAttachments()
        DispatchQueue.main.async {
            guard isViewVisible,
                  state.isFocusedTrigger,
                  recorder.state == .idle,
                  !state.thinking else {
                state.isFocusedTrigger = false
                return
            }
            isTextFieldFocused = true
            state.isFocusedTrigger = false
        }
    }

    private func submitMessage() {
        guard !state.thinking else { return }
        if let photo = attachedPhoto, usesMessagingPresentation {
            // Preserve the draft and reply until the host accepts the whole message.
            guard onSendPhoto?(photo, trimmedMessage) == true else { return }
        } else {
            guard !trimmedMessage.isEmpty else { return }
            onSendText(trimmedMessage)
        }
        if usesMessagingPresentation { closeAttachments() }
        state.message = ""
        if usesMessagingPresentation {
            UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.65)
        }
    }

    // MARK: - Formatting / Accessibility

    private func localized(_ key: String) -> String {
        Language.get(key, alter: key) ?? NSLocalizedString(key, comment: "")
    }

    private func formatDuration(_ duration: TimeInterval) -> String {
        let safeDuration = max(duration, 0.0)
        let minutes = Int(safeDuration) / 60
        let seconds = Int(safeDuration) % 60
        return String(format: "%d:%02d", minutes, seconds)
    }

    private func announce(_ key: String) {
        UIAccessibility.post(
            notification: .announcement,
            argument: localized(key)
        )
    }
}

// MARK: - Supporting Motion Components

/// Keep the entrance local to the inserted tool strip. The outer dock
/// never interpolates its measured height or moves a pressed microphone.
private struct PPDockToolEntrance: ViewModifier {
    let animation: Animation?
    @Environment(\.layoutDirection) private var direction
    @State private var appeared = false

    func body(content: Content) -> some View {
        let settled = appeared || animation == nil
        content
            .opacity(settled ? 1 : 0.45)
            .offset(x: settled ? 0 : (direction == .rightToLeft ? 6 : -6))
            .animation(animation, value: appeared)
            .onAppear { appeared = true }
    }
}

private struct PPVoiceActionButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressAnimation = reduceMotion
            ? Animation.easeOut(duration: 0.08)
            : Animation.timingCurve(
                0.2,
                0.0,
                0.0,
                1.0,
                duration: configuration.isPressed ? 0.09 : 0.18
            )

        configuration.label
            .scaleEffect(
                reduceMotion
                    ? 1.0
                    : (configuration.isPressed ? 0.94 : 1.0)
            )
            .opacity(configuration.isPressed ? 0.78 : 1.0)
            .animation(pressAnimation, value: configuration.isPressed)
    }
}

private struct PPVoiceRecordingDot: View {
    let active: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathes = false

    var body: some View {
        Circle()
            .fill(active ? Color.ppError : Color.ppWarning)
            .frame(width: 8.0, height: 8.0)
            .scaleEffect(
                active && !reduceMotion
                    ? (breathes ? 1.16 : 0.88)
                    : 1.0
            )
            .opacity(
                active && !reduceMotion
                    ? (breathes ? 1.0 : 0.58)
                    : 1.0
            )
            .onAppear {
                startBreathingIfNeeded()
            }
            .onChange(of: reduceMotion) { _ in
                startBreathingIfNeeded()
            }
            .onChange(of: active) { _ in
                startBreathingIfNeeded()
            }
            .accessibilityHidden(true)
    }

    private func startBreathingIfNeeded() {
        guard active, !reduceMotion else {
            breathes = false
            return
        }
        breathes = false
        withAnimation(
            .easeInOut(duration: 0.82)
                .repeatForever(autoreverses: true)
        ) {
            breathes = true
        }
    }
}

#Preview("Modular Dock") {
    ChatBarView(
        state: PPNovaChatBarState(),
        presentation: .messaging,
        onSendText: { _ in },
        onCameraTap: {},
        onVideoTap: {},
        onContactTap: {},
        contactEnabled: true,
        onSendAudio: { _, _ in }
    )
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, 20)
    .padding(.vertical, 8)
    .background(Color.ppBackground)
}

#Preview("Nova") {
    ChatBarView(
        state: PPNovaChatBarState(),
        onSendText: { _ in },
        onCameraTap: {},
        onVideoTap: {},
        onContactTap: {},
        onSendAudio: { _, _ in }
    )
    .padding()
}
