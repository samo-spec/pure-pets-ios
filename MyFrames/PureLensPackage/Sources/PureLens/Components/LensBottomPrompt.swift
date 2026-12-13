#if canImport(UIKit)
import PureLensCore
import SwiftUI

@available(iOS 16.4, *)
struct LensBottomPrompt: View {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @State private var contentHeight: CGFloat = 0

    @ObservedObject var store: PureLensStore
    let reduceMotion: Bool
    let reduceTransparency: Bool
    let differentiateWithoutColor: Bool
    let maximumHeight: CGFloat
    var fillsAvailableHeight: Bool = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: contentHeight + 36 > maximumHeight) {
            promptContent
                .fixedSize(horizontal: false, vertical: true)
                .background {
                    GeometryReader { proxy in
                        Color.clear.preference(key: LensPromptHeightKey.self, value: proxy.size.height)
                    }
                }
                .padding(18)
        }
        .frame(height: fillsAvailableHeight
            ? max(0, maximumHeight)
            : min(contentHeight + 36, max(0, maximumHeight)))
        .scrollBounceBehavior(.basedOnSize)
        .onPreferenceChange(LensPromptHeightKey.self) { contentHeight = $0 }
        .background(
            store.theme.surfaceRaised.opacity(reduceTransparency ? 1 : 0.98),
            in: RoundedRectangle(cornerRadius: 26, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(
                    store.theme.separator.opacity(increasedContrast ? 0.88 : 0.58),
                    lineWidth: increasedContrast ? 1.5 : 1
                )
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .animation(
            motionDisabled ? nil : .spring(response: 0.32, dampingFraction: 0.88),
            value: store.scanPhase
        )
    }

    private var promptContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: statusSymbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(indicatorTint)
                    .frame(width: 34, height: 34)
                    .background(indicatorTint.opacity(0.12), in: RoundedRectangle(cornerRadius: 11))
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text(statusCaption)
                        .font(store.theme.typography.captionEmphasized)
                        .foregroundStyle(store.theme.textSecondary)
                    Text(promptTitle)
                        .font(store.theme.typography.headline)
                        .foregroundStyle(store.theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)

                if store.scanPhase == .validating || store.scanPhase == .discovering {
                    ProgressView()
                        .controlSize(.small)
                        .tint(store.theme.brandStrong)
                        .accessibilityLabel(promptTitle)
                }
            }
            .accessibilitySortPriority(3)

            Text(promptDetail)
                .font(store.theme.typography.subheadline)
                .foregroundStyle(store.theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if let liveBirdHint {
                HStack(spacing: 8) {
                    Text(store.localized("lens.prompt.local_hint"))
                        .font(store.theme.typography.caption)
                        .foregroundStyle(store.theme.textSecondary)
                    Text(liveBirdHint)
                        .font(store.theme.typography.subheadlineEmphasized)
                        .foregroundStyle(store.theme.brandStrong)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(store.theme.brandSoft, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityElement(children: .combine)
            }

            recognitionProgress

            if store.isCameraInterrupted {
                Label(store.localized("lens.camera.interrupted"), systemImage: "video.slash.fill")
                    .font(store.theme.typography.footnoteEmphasized)
                    .foregroundStyle(store.theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            terminalIdentitySummary

            if !store.identityCandidates.isEmpty {
                candidateChoices
            }

            recoveryActions

            if store.configuration.showsPrivacyNotice {
                VStack(alignment: .leading, spacing: 8) {
                    Rectangle()
                        .fill(store.theme.separator)
                        .frame(height: 1)
                        .accessibilityHidden(true)
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "lock.shield")
                            .font(.system(size: 12, weight: .medium))
                            .accessibilityHidden(true)
                        Text(privacyMessage)
                            .font(store.theme.typography.caption)
                            .foregroundStyle(store.theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityElement(children: .combine)
                .accessibilitySortPriority(1)
            }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var liveBirdHint: String? {
        guard store.scanPhase == .candidateFound || store.scanPhase == .confirming,
              let recognition = store.liveRecognition,
              recognition.species.caseInsensitiveCompare("Bird") == .orderedSame,
              let breed = recognition.breed,
              !breed.isEmpty else {
            return nil
        }
        return store.localizedIdentityName(fallback: breed)
    }

    @ViewBuilder
    private var recognitionProgress: some View {
        if !store.didDeclineRemoteProcessingForCurrentDetection && !store.isCameraInterrupted {
            if store.scanPhase == .candidateFound || store.scanPhase == .confirming {
                ProgressView(value: min(1, max(0, store.detectorProgress)))
                    .progressViewStyle(.linear)
                    .tint(differentiateWithoutColor ? store.theme.textPrimary : indicatorTint)
                    .animation(motionDisabled ? nil : .easeOut(duration: 0.20), value: store.detectorProgress)
                    .accessibilityLabel(store.localized("lens.detector.stabilizing"))
            } else if (store.scanPhase == .validating || store.scanPhase == .discovering) && !motionDisabled {
                ProgressView()
                    .progressViewStyle(.linear)
                    .tint(differentiateWithoutColor ? store.theme.textPrimary : indicatorTint)
                    .accessibilityLabel(promptTitle)
            }
        }
    }

    @ViewBuilder
    private var recoveryActions: some View {
        if store.didDeclineRemoteProcessingForCurrentDetection || isTerminalState {
            VStack(spacing: 8) {
                if canResumeConsentedFrame {
                    Button(action: store.requestRemoteProcessingConsentAgain) {
                        Label(store.localized("lens.privacy.consent.resume"), systemImage: "arrow.forward.circle")
                            .font(store.theme.typography.headline)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(LensPrimaryButtonStyle(theme: store.theme, reduceMotion: motionDisabled))
                    .accessibilityHint(store.localized("lens.privacy.consent.resume.hint"))
                }

                if store.scanPhase == .unsupported && store.canOpenGuidance {
                    Button(action: store.openGuidance) {
                        HStack(spacing: 10) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 16, weight: .semibold))
                            Text(store.localized("lens.unsupported.ask_nova"))
                                .font(store.theme.typography.headline)
                        }
                        .foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                        .frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(LensPrimaryButtonStyle(theme: store.theme, reduceMotion: motionDisabled))
                    .accessibilityHint(store.localized("lens.unsupported.ask_nova.hint"))
                }

                Button(action: store.scanAgain) {
                    Label(store.localized("lens.scan_again"), systemImage: "viewfinder")
                        .font(store.theme.typography.headline)
                        .foregroundStyle(store.theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(
                            store.theme.surfaceElevated,
                            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(store.theme.separator.opacity(increasedContrast ? 0.92 : 0.76))
                        }
                }
                .buttonStyle(.plain)
                .accessibilityHint(store.localized("lens.scan_again.hint"))
            }
            .accessibilitySortPriority(2)
        }
    }

    private var canResumeConsentedFrame: Bool {
        // Declining initial identity consent releases the frame. Only the later
        // image-discovery path retains a frame the existing retry can consume.
        store.didDeclineRemoteProcessingForCurrentDetection && store.animalContext != nil
    }

    private var isTerminalState: Bool {
        switch store.scanPhase {
        case .unsupported, .uncertain, .notAnimal, .taxonomyUnavailable, .validationFailed:
            return true
        default:
            return false
        }
    }

    @ViewBuilder
    private var terminalIdentitySummary: some View {
        if store.scanPhase == .unsupported {
            let identity = store.animalIdentification
            let hasScientific = !(identity?.scientificName?.isEmpty ?? true)
            let hasGroup = !(identity?.animalGroup?.isEmpty ?? true)
            let hasConfidence = identity?.speciesConfidence != nil
            if hasScientific || hasGroup || hasConfidence {
                VStack(alignment: .leading, spacing: 6) {
                    if let scientific = identity?.scientificName, !scientific.isEmpty {
                        Text(store.localizedFormat("lens.identity.scientific_name", isolatedScientificName(scientific)))
                            .font(store.theme.typography.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let group = identity?.animalGroup, !group.isEmpty {
                        Text(store.localizedFormat("lens.identity.group", store.localizedAnimalGroup(group)))
                            .font(store.theme.typography.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let breed = identity?.breed, !breed.isEmpty,
                       breed.lowercased() != identity?.canonicalSpecies.lowercased() {
                        Text(store.localizedFormat("lens.identity.breed", breed))
                            .font(store.theme.typography.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let confidence = identity?.speciesConfidence {
                        Text(store.localizedFormat("lens.identity.confidence", Int((confidence * 100).rounded())))
                            .font(store.theme.typography.caption2Medium.monospacedDigit())
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .foregroundStyle(store.theme.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                .accessibilitySortPriority(2.5)
            }
        }
    }

    private var candidateChoices: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(store.localized("lens.identity.possibilities"))
                .font(store.theme.typography.subheadlineEmphasized)
                .foregroundStyle(store.theme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            ForEach(store.identityCandidates, id: \.canonicalSpecies) { candidate in
                Button {
                    store.selectIdentityCandidate(candidate)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.localizedCandidateName(candidate))
                                .font(store.theme.typography.subheadlineEmphasized)
                                .foregroundStyle(store.theme.textPrimary)
                                .fixedSize(horizontal: false, vertical: true)
                            if let scientific = candidate.scientificName, !scientific.isEmpty {
                                Text(isolatedScientificName(scientific))
                                    .font(store.theme.typography.caption)
                                    .foregroundStyle(store.theme.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: store.isRightToLeft ? "chevron.left" : "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(store.theme.textSecondary)
                            .accessibilityHidden(true)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .background(
                        store.theme.surfaceElevated,
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(store.theme.separator.opacity(increasedContrast ? 0.90 : 0.72))
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint(store.localized("lens.identity.candidate.hint"))
            }

            Button(action: store.rejectIdentityCandidates) {
                Text(store.localized("lens.identity.none"))
                    .font(store.theme.typography.subheadlineEmphasized)
                    .foregroundStyle(store.theme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(store.localized("lens.identity.none.hint"))
        }
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(2.5)
    }

    private func isolatedScientificName(_ value: String) -> String {
        "\u{2066}\(value)\u{2069}"
    }

    private var motionDisabled: Bool { reduceMotion || systemReduceMotion }
    private var increasedContrast: Bool { colorSchemeContrast == .increased }

    private var statusCaption: String {
        if store.didDeclineRemoteProcessingForCurrentDetection || store.isCameraInterrupted {
            return store.localized("lens.stage.paused")
        }
        switch store.scanPhase {
        case .searching:
            return store.localized("lens.detector.searching")
        case .candidateFound, .confirming:
            return store.localized("lens.stage.recognition")
        case .confirmed, .discovering, .results:
            return store.localized("lens.stage.discovery")
        case .unsupported:
            return store.localized("lens.prompt.unsupported.badge")
        default:
            return store.localized("lens.stage.recognition")
        }
    }

    private var statusSymbol: String {
        if store.didDeclineRemoteProcessingForCurrentDetection || store.isCameraInterrupted {
            return "pause.circle"
        }
        switch store.scanPhase {
        case .searching: return "viewfinder"
        case .candidateFound, .confirming: return "scope"
        case .validating: return "hourglass"
        case .confirmed, .discovering, .results: return "checkmark.seal"
        case .unsupported: return "pawprint"
        case .uncertain, .notAnimal: return "questionmark.circle"
        case .taxonomyUnavailable: return "wifi.exclamationmark"
        case .validationFailed: return "exclamationmark.octagon"
        }
    }

    private var indicatorTint: Color {
        if store.didDeclineRemoteProcessingForCurrentDetection || store.isCameraInterrupted {
            return store.theme.textPrimary
        }
        switch store.scanPhase {
        case .unsupported, .uncertain, .taxonomyUnavailable:
            return store.theme.warning
        case .notAnimal:
            return store.theme.textPrimary
        case .validationFailed:
            return store.theme.danger
        default:
            return store.theme.recognition
        }
    }

    private var promptTitle: String {
        if store.didDeclineRemoteProcessingForCurrentDetection {
            return store.localized("lens.prompt.consent_paused")
        }
        switch store.scanPhase {
        case .searching:
            return store.localized("lens.prompt.ready")
        case .candidateFound:
            return store.localized("lens.prompt.candidate")
        case .confirming:
            return store.localized("lens.prompt.stabilizing")
        case .validating:
            return store.localized("lens.prompt.validating")
        case .confirmed:
            return store.localized("lens.prompt.detected")
        case .discovering:
            return store.localized("lens.prompt.resolving")
        case .results:
            return store.localized("lens.prompt.results")
        case .unsupported:
            let name = store.localizedAnimalName
            return name.isEmpty ? store.localized("lens.prompt.unsupported") : name
        case .uncertain:
            return store.localized(
                store.hasDismissedIdentityCandidates
                    ? (store.didChooseIdentityCandidate
                        ? "lens.prompt.choice_unconfirmed"
                        : "lens.prompt.none")
                    : "lens.prompt.uncertain"
            )
        case .notAnimal:
            return store.localized("lens.prompt.not_animal")
        case .taxonomyUnavailable:
            return store.localized("lens.prompt.taxonomy_unavailable")
        case .validationFailed:
            return store.localized("lens.prompt.validation_failed")
        }
    }

    private var promptDetail: String {
        if store.didDeclineRemoteProcessingForCurrentDetection {
            return store.localized(
                canResumeConsentedFrame
                    ? "lens.prompt.consent_paused.detail"
                    : "lens.prompt.consent_paused.scan_again"
            )
        }
        switch store.scanPhase {
        case .searching:
            return store.localized("lens.prompt.ready.detail")
        case .candidateFound, .confirming:
            return store.localized("lens.prompt.stabilizing.detail")
        case .validating:
            return store.localized("lens.prompt.validating.detail")
        case .confirmed, .discovering:
            return store.localized("lens.prompt.resolving.detail")
        case .results:
            return store.localized("lens.prompt.results.detail")
        case .unsupported:
            guard let animal = store.unsupportedAnimalContext else {
                return store.localized("lens.prompt.unsupported.detail_fallback")
            }
            return store.localizedFormat(
                "lens.prompt.unsupported.detail",
                store.localizedIdentityName(fallback: animal.species)
            )
        case .uncertain:
            return store.localized(
                store.hasDismissedIdentityCandidates
                    ? (store.didChooseIdentityCandidate
                        ? "lens.prompt.choice_unconfirmed.detail"
                        : "lens.prompt.none.detail")
                    : (store.identityCandidates.isEmpty
                        ? "lens.prompt.uncertain.no_candidates"
                        : "lens.prompt.uncertain.detail")
            )
        case .notAnimal:
            return store.localized("lens.prompt.not_animal.detail")
        case .taxonomyUnavailable:
            return store.localized("lens.prompt.taxonomy_unavailable.detail")
        case .validationFailed:
            return store.localized("lens.prompt.validation_failed.detail")
        }
    }

    private var privacyMessage: String {
        if store.scanPhase == .unsupported
            || store.scanPhase == .uncertain
            || store.scanPhase == .notAnimal {
            return store.didShareSelectedFrameForAnimalIdentity
                ? store.localized("lens.prompt.identity_only")
                : store.localized("lens.prompt.unsupported.no_upload")
        }
        if store.scanPhase == .taxonomyUnavailable || store.scanPhase == .validationFailed {
            return store.didShareSelectedFrameForAnimalIdentity
                ? store.localized("lens.prompt.identity_only")
                : store.localized("lens.prompt.validation_failed.no_upload")
        }
        switch store.configuration.frameUploadPolicy {
        case .selectedFrame:
            return store.localized("lens.privacy.selected_frame")
        case .metadataOnly:
            return store.localized("lens.privacy.metadata_only")
        }
    }
}

struct LensPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    let theme: PureLensTheme
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.white)
            .background(
                (configuration.isPressed ? theme.brandPressed : theme.brandStrong)
                    .opacity(isEnabled ? 1 : 0.62),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.985 : 1)
            .opacity(isEnabled ? (configuration.isPressed ? 0.96 : 1) : 0.78)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private struct LensPromptHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

#endif
