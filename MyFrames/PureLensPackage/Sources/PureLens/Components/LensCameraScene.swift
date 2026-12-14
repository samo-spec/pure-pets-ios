#if canImport(UIKit)
import PureLensCore
import SwiftUI

struct LensCameraScene: View {
    @ObservedObject var store: PureLensStore
    let reduceMotion: Bool
    let differentiateWithoutColor: Bool
    var reservedTopInset: CGFloat = 0
    var reservedBottomInset: CGFloat = 0

    var body: some View {
        GeometryReader { proxy in
            let reticleRect = mappedAnimalRect(
                in: proxy.size,
                topInset: reservedTopInset,
                bottomInset: reservedBottomInset
            )

            ZStack {
                cameraContent
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()

                LensDetectionReticle(
                    rect: reticleRect,
                    phase: store.scanPhase,
                    progress: store.detectorProgress,
                    isInterrupted: store.isCameraInterrupted
                        || store.didDeclineRemoteProcessingForCurrentDetection,
                    theme: store.theme,
                    reduceMotion: reduceMotion,
                    differentiateWithoutColor: differentiateWithoutColor
                )
                // Focus taps continue to reach the existing AVCapture preview.
                .allowsHitTesting(false)
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
            .accessibilityElement(children: .contain)
        }
        .background(store.theme.cameraChrome)
    }

    @ViewBuilder
    private var cameraContent: some View {
        if store.configuration.isDemoMode {
            Image("lens-demo", bundle: .module)
                .resizable()
                .scaledToFill()
                .accessibilityHidden(true)
        } else {
            PureLensCameraPreview(camera: store.camera)
                // Start capture only after makeUIView has installed the preview
                // layer and attached the session. The store task may resolve
                // camera authorization before or after this appearance callback.
                .onAppear {
                    store.cameraPreviewDidAppear()
                }
                .onDisappear {
                    store.cameraPreviewDidDisappear()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(store.localized("lens.camera.accessibility"))
        }
    }

    private func mappedAnimalRect(
        in size: CGSize,
        topInset: CGFloat,
        bottomInset: CGFloat
    ) -> CGRect {
        let horizontalInset = min(24, min(size.width, size.height) * 0.08)
        let top = min(max(topInset, horizontalInset), max(size.height - horizontalInset, horizontalInset))
        let bottom = min(max(bottomInset, horizontalInset), max(0, size.height - top - horizontalInset))
        let available = CGRect(
            x: horizontalInset,
            y: top,
            width: max(0, size.width - horizontalInset * 2),
            height: max(0, size.height - top - bottom)
        )

        // Keep a stable focus window while searching; only stabilized tracking
        // or a high-confidence animal observation can move it.
        guard let normalized = store.liveRecognition?.boundingBox
            ?? store.detections.first(where: { $0.kind == .animal })?.boundingBox
        else {
            let width = min(available.width * 0.68, 440)
            let height = min(available.height * 0.60, width * 1.05)
            return CGRect(
                x: available.midX - width / 2,
                y: available.midY - height / 2,
                width: width,
                height: height
            )
        }

        let mapped = map(normalized, into: size).insetBy(dx: -18, dy: -18)
        let width = min(max(mapped.width, available.width * 0.38), available.width)
        let height = min(max(mapped.height, available.height * 0.34), available.height)
        return CGRect(
            x: min(max(mapped.midX - width / 2, available.minX), available.maxX - width),
            y: min(max(mapped.midY - height / 2, available.minY), available.maxY - height),
            width: width,
            height: height
        )
    }

    private func map(_ rect: LensNormalizedRect, into viewSize: CGSize) -> CGRect {
        let imageWidth = max(store.framePixelSize.width, 1)
        let imageHeight = max(store.framePixelSize.height, 1)
        let scale = max(viewSize.width / imageWidth, viewSize.height / imageHeight)
        let rendered = CGSize(width: imageWidth * scale, height: imageHeight * scale)
        let offsetX = (viewSize.width - rendered.width) / 2
        let offsetY = (viewSize.height - rendered.height) / 2

        return CGRect(
            x: offsetX + CGFloat(rect.x) * rendered.width,
            y: offsetY + CGFloat(1 - rect.y - rect.height) * rendered.height,
            width: CGFloat(rect.width) * rendered.width,
            height: CGFloat(rect.height) * rendered.height
        )
    }
}

private struct LensDetectionReticle: View {
    let rect: CGRect
    let phase: PureLensScanPhase
    let progress: Double
    let isInterrupted: Bool
    let theme: PureLensTheme
    let reduceMotion: Bool
    let differentiateWithoutColor: Bool

    var body: some View {
        ZStack(alignment: .topTrailing) {
            LensCornerBrackets(
                cornerLength: min(28, rect.width * 0.12),
                cornerRadius: 13
            )
            .stroke(
                accent,
                style: StrokeStyle(
                    lineWidth: differentiateWithoutColor ? 3.5 : 2,
                    lineCap: .round,
                    lineJoin: .round,
                    dash: differentiateWithoutColor && phase == .searching ? [7, 5] : []
                )
            )

            if phase == .candidateFound || phase == .confirming {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .trim(from: 0, to: max(0, min(progress, 1)))
                    .stroke(
                        theme.recognition,
                        style: StrokeStyle(lineWidth: 2, lineCap: .round)
                    )
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: progress)
            }

            if phase == .validating && !isInterrupted {
                ProgressView()
                    .controlSize(.small)
                    .tint(theme.recognition)
                    .frame(width: 30, height: 30)
                    .background(theme.cameraChrome.opacity(0.82), in: Circle())
                    .padding(8)
            }
        }
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
        .opacity(isInterrupted ? 0.34 : settledOpacity)
        // Only the reticle moves. The camera preview and its crop remain fixed.
        .animation(
            reduceMotion || isInterrupted
                ? nil
                : .spring(response: 0.28, dampingFraction: 0.92),
            value: rect
        )
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: phase)
        .accessibilityHidden(true)
    }

    private var accent: Color {
        switch phase {
        case .searching, .notAnimal:
            return theme.textOnCamera.opacity(0.84)
        case .candidateFound, .confirming, .validating, .confirmed, .discovering, .results:
            return theme.recognition
        case .unsupported, .uncertain, .taxonomyUnavailable:
            return theme.warningOnCamera
        case .validationFailed:
            return theme.danger
        }
    }

    private var settledOpacity: Double {
        switch phase {
        case .discovering, .results: return 0.74
        default: return 1
        }
    }
}

private struct LensCornerBrackets: Shape {
    let cornerLength: CGFloat
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        let length = min(cornerLength, min(rect.width, rect.height) / 2)
        let radius = min(cornerRadius, length)
        var path = Path()

        path.move(to: CGPoint(x: rect.minX, y: rect.minY + length))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + radius, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.minX + length, y: rect.minY))

        path.move(to: CGPoint(x: rect.maxX - length, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + radius),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + length))

        path.move(to: CGPoint(x: rect.maxX, y: rect.maxY - length))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - radius))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - radius, y: rect.maxY),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - length, y: rect.maxY))

        path.move(to: CGPoint(x: rect.minX + length, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + radius, y: rect.maxY))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - radius),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - length))
        return path
    }
}

#endif
