#if canImport(UIKit)
import PureLensCore
import SwiftUI
import UIKit

@available(iOS 16.4, *)
public struct PureLensView: View {
    @StateObject private var store: PureLensStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @MainActor
    public init(module: PureLensModule) {
        _store = StateObject(wrappedValue: PureLensStore(module: module))
    }

    public var body: some View {
        Group {
            if store.cameraAuthorization == .authorized {
                // Keep the live camera dark without changing the modal host's
                // preferred appearance when a detection presents its sheet.
                lensExperience
                    .environment(\.colorScheme, .dark)
            } else {
                LensPermissionView(
                    authorization: store.cameraAuthorization,
                    theme: store.theme,
                    localeIdentifier: store.localeIdentifier,
                    openSettings: openSettings,
                    dismiss: dismissFeature
                )
            }
        }
        .environment(\.locale, Locale(identifier: store.localeIdentifier))
        .environment(\.layoutDirection, store.isRightToLeft ? .rightToLeft : .leftToRight)
        // Do not change the modal host's preferred color scheme when a
        // detection opens: a host appearance transition may dismiss the sheet.
        .task {
            await store.start()
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                store.appBecameActive()
            case .inactive, .background:
                store.suspendForBackground()
            @unknown default:
                break
            }
        }
        .sheet(item: $store.presentation, onDismiss: store.dismissPresentation) { _ in
            LensResultSheet(store: store)
        }
        .alert(
            store.localized("lens.privacy.consent.title"),
            isPresented: cameraConsentPresentation
        ) {
            Button(store.localized("lens.cancel"), role: .cancel) {
                store.cancelRemoteProcessing()
            }
            Button(store.localized("lens.privacy.consent.continue")) {
                store.confirmRemoteProcessing()
            }
        } message: {
            Text(store.remoteProcessingDisclosure)
        }
    }

    private var lensExperience: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 560
            let safeTop = max(proxy.safeAreaInsets.top, isCompactHeight ? 34 : 48)
            let safeBottom = max(proxy.safeAreaInsets.bottom, 12)
            let panelBudget = promptBudget(in: proxy.size.height)
            let reservedTop = safeTop + (isCompactHeight ? 58 : 72)
            let reservedBottom = panelBudget + safeBottom + (isCompactHeight ? 20 : 24)

            ZStack {
                LensCameraScene(
                    store: store,
                    reduceMotion: reduceMotion,
                    differentiateWithoutColor: differentiateWithoutColor,
                    reservedTopInset: reservedTop,
                    reservedBottomInset: reservedBottom
                )
                .frame(width: proxy.size.width, height: proxy.size.height)
                .ignoresSafeArea()

                VStack(spacing: 0) {
                    LensTopNavigation(
                        theme: store.theme,
                        title: store.localized("lens.camera.title"),
                        subtitle: store.localized("lens.camera.subtitle"),
                        closeLabel: store.localized("lens.close"),
                        reduceMotion: reduceMotion,
                        increasedContrast: colorSchemeContrast == .increased,
                        dismiss: dismissFeature
                    )
                    .frame(maxWidth: 620)

                    Spacer(minLength: 14)

                    instructionPanel(maximumHeight: panelBudget)
                        .frame(maxWidth: 620)
                }
                .padding(.horizontal, 18)
                .padding(.top, safeTop + 8)
                .padding(.bottom, safeBottom + 10)
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
            .background(store.theme.cameraChrome)
            .accessibilityElement(children: .contain)
        }
        .ignoresSafeArea()
        .background(store.theme.cameraChrome.ignoresSafeArea())
        .animation(
            reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.88),
            value: store.scanPhase
        )
    }

    private func promptBudget(in height: CGFloat) -> CGFloat {
        if dynamicTypeSize.isAccessibilitySize {
            return max(0, height * 0.68)
        }
        // Keep the camera crop stable while acquiring. Recovery states get
        // extra room for candidate choices and explicit next actions.
        let needsRecovery: Bool
        switch store.scanPhase {
        case .unsupported, .uncertain, .notAnimal, .taxonomyUnavailable, .validationFailed:
            needsRecovery = true
        default:
            needsRecovery = store.didDeclineRemoteProcessingForCurrentDetection
                || store.isCameraInterrupted
        }
        let isCompactHeight = height < 560
        let fraction = isCompactHeight
            ? (needsRecovery ? 0.46 : 0.30)
            : (needsRecovery ? 0.48 : 0.33)
        let cap: CGFloat = isCompactHeight
            ? (needsRecovery ? 180 : 132)
            : (needsRecovery ? 300 : 208)
        return max(0, min(height * fraction, cap))
    }

    private func instructionPanel(maximumHeight: CGFloat) -> some View {
        LensBottomPrompt(
            store: store,
            reduceMotion: reduceMotion,
            reduceTransparency: reduceTransparency,
            differentiateWithoutColor: differentiateWithoutColor,
            maximumHeight: max(0, maximumHeight),
            fillsAvailableHeight: false
        )
    }

    // Show consent on the camera only before the discovery sheet exists.
    // Once discovery begins, the sheet owns the consent presentation.
    private var cameraConsentPresentation: Binding<Bool> {
        Binding(
            get: { store.presentation == nil && store.showsRemoteProcessingConsent },
            set: { newValue in
                guard store.presentation == nil else { return }
                store.showsRemoteProcessingConsent = newValue
            }
        )
    }

    private func dismissFeature() {
        store.presentation = nil
        store.cancelActiveWork()
        store.pauseCamera()
        dismiss()
    }

    private func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }
}

private struct LensTopNavigation: View {
    let theme: PureLensTheme
    let title: String
    let subtitle: String
    let closeLabel: String
    let reduceMotion: Bool
    let increasedContrast: Bool
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(theme.typography.title2)
                    .foregroundStyle(theme.textOnCamera)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(theme.typography.caption)
                    .foregroundStyle(theme.textOnCamera.opacity(increasedContrast ? 0.94 : 0.76))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)

            let buttonShape = RoundedRectangle(cornerRadius: 14, style: .continuous)
            Button(action: dismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.textOnCamera)
                    .frame(width: 44, height: 44)
                    .background(theme.textOnCamera.opacity(0.09), in: buttonShape)
                    .overlay {
                        buttonShape.stroke(
                            theme.textOnCamera.opacity(increasedContrast ? 0.56 : 0.20),
                            lineWidth: 1
                        )
                    }
                    .contentShape(buttonShape)
            }
            .buttonStyle(LensChromeButtonStyle(reduceMotion: reduceMotion))
            .accessibilityLabel(closeLabel)
            .keyboardShortcut(.cancelAction)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(
            theme.cameraChrome.opacity(0.84),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    theme.textOnCamera.opacity(increasedContrast ? 0.48 : 0.14),
                    lineWidth: 1
                )
        }
        .accessibilityElement(children: .contain)
    }
}

private struct LensChromeButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.72 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
#endif
