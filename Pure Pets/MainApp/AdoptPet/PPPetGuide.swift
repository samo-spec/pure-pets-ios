//
// PPPetGuide.swift
// Pure Pets
//
// Presentation shared by the four post editors. The owning editor retains its
// draft, media identities, validation rules and submission lifecycle.
//

import SwiftUI
import UIKit

enum PPPetGuideStyle {
    static let action = Color.ppPrimary
    static let ink = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return (traits.accessibilityContrast == .high ? UIColor.ppTextPrimary : UIColor.ppAccentText).resolvedColor(with: traits)
        }
        return UIColor.ppPressedAction.resolvedColor(with: traits)
    })

    static func bold(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Bold", size: size, relativeTo: style)
    }

    static func regular(_ size: CGFloat, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom("Beiruti-Medium", size: size, relativeTo: style)
    }
}

private func guideText(_ key: String) -> String {
    let full = "pp.guide." + key
    return Language.get(full, alter: full) ?? full
}

private func guideNumber(_ number: Int) -> String {
    number.formatted(.number.locale(Locale(identifier: Language.isRTL() ? "ar_EG" : "en_US")))
}

private func guideFormat(_ key: String, _ numbers: Int...) -> String {
    String(format: guideText(key), arguments: numbers.map { guideNumber($0) as CVarArg })
}

struct PPPetGuideNavigation: View {
    let title: String
    let close: () -> Void
    var draftTitle: String? = nil
    var draft: (() -> Void)? = nil

    @Environment(\.dynamicTypeSize) private var typeSize

    private var heading: some View {
        Text(title)
            .font(PPPetGuideStyle.bold(19, relativeTo: .headline))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .accessibilityAddTraits(.isHeader)
    }

    private var closeButton: some View {
        Button(action: close) {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .medium))
                .frame(width: 44, height: 44)
                .background(Color(uiColor: .secondarySystemBackground), in: Circle())
        }
        .accessibilityLabel(guideText("close"))
        .accessibilityIdentifier("petGuide.close")
    }

    @ViewBuilder private var draftButton: some View {
        if let draftTitle, let draft {
            Button(action: draft) {
                Text(draftTitle)
                    .font(PPPetGuideStyle.bold(17))
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundColor(PPPetGuideStyle.ink)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .accessibilityIdentifier("petGuide.draft")
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            if typeSize >= .xxLarge {
                HStack(spacing: 12) {
                    closeButton
                    Spacer(minLength: 0)
                    draftButton
                }
                heading
            } else {
                HStack(spacing: 4) {
                    closeButton.frame(width: 74, alignment: .leading)
                    heading
                    HStack(spacing: 0) {
                        Spacer(minLength: 0)
                        draftButton
                    }.frame(width: 74)
                }
            }
        }
        .frame(minHeight: 52)
        .padding(.horizontal, 16)
        .padding(.vertical, 3)
        .foregroundColor(.primary)
        .buttonStyle(.plain)
        .background(Color(uiColor: .systemBackground))
    }
}

// The trail terminates toward the heading. Draw it independently of font
// scaling so a large accessibility heading always gets the available width.
private struct GuidePaw: View {
    @Environment(\.layoutDirection) private var direction

    var body: some View {
        Canvas { context, size in
            context.scaleBy(x: size.width / 86, y: size.height / 58)
            let ink = GraphicsContext.Shading.color(PPPetGuideStyle.ink)
            var trail = Path()
            trail.move(to: CGPoint(x: 26, y: 28))
            trail.addCurve(to: CGPoint(x: 67, y: 32), control1: CGPoint(x: 40, y: 36), control2: CGPoint(x: 66, y: 19))
            trail.addCurve(to: CGPoint(x: 60, y: 34), control1: CGPoint(x: 68, y: 45), control2: CGPoint(x: 54, y: 42))
            trail.addQuadCurve(to: CGPoint(x: 81, y: 43), control: CGPoint(x: 79, y: 20))
            context.stroke(trail, with: ink, style: StrokeStyle(lineWidth: 2.3, lineCap: .round, dash: [3.5, 4.5]))

            var rays = Path()
            rays.move(to: CGPoint(x: 12, y: 41))
            rays.addLine(to: CGPoint(x: 7, y: 47))
            rays.move(to: CGPoint(x: 21, y: 42))
            rays.addLine(to: CGPoint(x: 21, y: 51))
            rays.move(to: CGPoint(x: 30, y: 41))
            rays.addLine(to: CGPoint(x: 35, y: 47))
            context.stroke(rays, with: ink, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))

            context.translateBy(x: 21, y: 21)
            context.rotate(by: .degrees(-15))
            context.scaleBy(x: 1.42, y: 1.42)
            context.translateBy(x: -12, y: -12)
            var paw = Path()
            for toe in [CGRect(x: 1.4, y: 6.65, width: 5.2, height: 6.7),
                        CGRect(x: 6.45, y: 2.55, width: 5.1, height: 6.7),
                        CGRect(x: 12.95, y: 2.55, width: 5.1, height: 6.7),
                        CGRect(x: 18, y: 7.25, width: 5, height: 6.5)] {
                paw.addEllipse(in: toe)
            }
            paw.move(to: CGPoint(x: 5, y: 17))
            paw.addQuadCurve(to: CGPoint(x: 19, y: 17), control: CGPoint(x: 12, y: 4))
            paw.addQuadCurve(to: CGPoint(x: 14, y: 21), control: CGPoint(x: 22, y: 23))
            paw.addQuadCurve(to: CGPoint(x: 10, y: 21), control: CGPoint(x: 12, y: 20))
            paw.addQuadCurve(to: CGPoint(x: 5, y: 17), control: CGPoint(x: 3, y: 23))
            paw.closeSubpath()
            context.fill(paw, with: ink)
        }
        .aspectRatio(86.0 / 58.0, contentMode: .fit)
        .scaleEffect(x: direction == .rightToLeft ? 1 : -1, y: 1)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

struct PPPetGuideHeader: View {
    let step: Int
    let title: String
    let subtitle: String
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var readingHeader: Bool

    private var progress: String {
        step >= 4 ? guideText("review") : guideFormat("progress", step + 1, 4)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                ForEach(0..<4, id: \.self) { position in
                    Capsule()
                        .fill(position <= step ? PPPetGuideStyle.action : Color(uiColor: .systemGray5))
                        .frame(maxWidth: .infinity)
                        .frame(height: 4)
                }
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: step)
            .accessibilityHidden(true)

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(progress)
                        .font(PPPetGuideStyle.bold(15, relativeTo: .subheadline))
                        .foregroundColor(PPPetGuideStyle.ink)
                    Text(title)
                        .font(PPPetGuideStyle.bold(28, relativeTo: .title))
                        .foregroundColor(.primary)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(PPPetGuideStyle.regular(17))
                            .foregroundColor(Color(uiColor: .ppTextSecondary))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !typeSize.isAccessibilitySize {
                    GuidePaw().frame(width: typeSize >= .xxLarge ? 48 : 72)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.top, 10)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        .accessibilityIdentifier("petGuide.step.\(step)")
        .accessibilityFocused($readingHeader)
        .onAppear {
            if UIAccessibility.isVoiceOverRunning { readingHeader = true }
        }
        .onChange(of: step) { _ in readingHeader = true }
    }
}

struct PPPetGuideFooter: View {
    let step: Int
    let nextTitle: String
    let enabled: Bool
    let back: () -> Void
    let next: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 12) {
                if step > 0 {
                    Button(action: back) {
                        Image(systemName: "chevron.backward")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(width: 48, height: 48)
                            .background(Color(uiColor: .secondarySystemBackground), in: Circle())
                    }
                    .foregroundColor(.primary)
                    .accessibilityLabel(guideText("back"))
                    .accessibilityIdentifier("petGuide.previous")
                }
                Button(action: next) {
                    HStack(spacing: 10) {
                        Text(nextTitle)
                            .font(PPPetGuideStyle.bold(19, relativeTo: .headline))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        if step < 4 && !typeSize.isAccessibilitySize {
                            Image(systemName: "arrow.forward")
                                .font(.system(size: 17, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundColor(enabled ? .white : .secondary)
                    .background(enabled ? PPPetGuideStyle.action : Color(uiColor: .systemGray5),
                                in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    .contentShape(Rectangle())
                }
                .disabled(!enabled)
                .accessibilityIdentifier(step >= 4 ? "petGuide.submit" : "petGuide.continue")
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea(edges: .bottom))
    }
}

// The grid does not own a second copy of the media. All mutations target the
// editor's real ordered array, so the leading asset is the submitted cover.
struct PPPetGuideGallery<Thumbnail: View>: View {
    let count: Int
    let limit: Int
    let allowsVideo: Bool
    let add: () -> Void
    let move: (Int, Int) -> Void
    let remove: (Int) -> Void
    let replace: ((Int) -> Void)?
    let undo: (() -> Void)?
    let open: ((Int) -> Void)?
    let itemDescription: (Int) -> String?
    let thumbnail: (Int) -> Thumbnail

    @State private var managing = false
    @State private var selection = 0
    @State private var pending: Request?
    @State private var removedPosition: Int?
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.layoutDirection) private var direction

    private enum Request {
        case add
        case open(Int)
        case replace(Int)
    }

    init(count: Int, limit: Int, allowsVideo: Bool = false,
         add: @escaping () -> Void, move: @escaping (Int, Int) -> Void,
         remove: @escaping (Int) -> Void, replace: ((Int) -> Void)? = nil,
         undo: (() -> Void)? = nil, open: ((Int) -> Void)? = nil,
         itemDescription: @escaping (Int) -> String? = { _ in nil },
         @ViewBuilder thumbnail: @escaping (Int) -> Thumbnail) {
        self.count = count
        self.limit = limit
        self.allowsVideo = allowsVideo
        self.add = add
        self.move = move
        self.remove = remove
        self.replace = replace
        self.undo = undo
        self.open = open
        self.itemDescription = itemDescription
        self.thumbnail = thumbnail
    }

    private var active: Int { min(max(0, selection), max(0, count - 1)) }
    private var canAdd: Bool { count < limit }
    private var galleryTitle: String { guideText(allowsVideo ? "media.arrange" : "photos.arrange") }
    private var addTitle: String { guideText(allowsVideo ? "media.add" : "photos.add") }
    private var countLabel: String { guideFormat(allowsVideo ? "media.count" : "photos.count", count, limit) }
    private var isLarge: Bool { typeSize.isAccessibilitySize }

    private func itemLabel(_ index: Int) -> String {
        let position = guideFormat(allowsVideo ? "media.position" : "photos.position", index + 1, count)
        let role = index == 0 ? guideText("cover") : nil
        let detail = (0..<count).contains(index) ? itemDescription(index) : nil
        return [role, position, detail].compactMap { $0 }.joined(separator: ", ")
    }

    private func manage(_ index: Int) {
        guard index >= 0, index < count else { return }
        selection = index
        pending = nil
        managing = true
    }

    // Let the system finish dismissing this sheet before asking the host to
    // present its camera, library or existing editor. No arbitrary delay.
    private func request(_ action: Request) {
        pending = action
        managing = false
    }

    private func completeRequest() {
        let action = pending
        pending = nil
        switch action {
        case .add where canAdd: add()
        case .open(let index) where index < count: open?(index)
        case .replace(let index) where index < count: replace?(index)
        default: break
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if count == 0 {
                emptyTile
                if let undo { undoButton(undo) }
            } else {
                mosaic
                if isLarge {
                    VStack(alignment: .leading, spacing: 0) {
                        counter
                        arrangeButton
                    }
                } else {
                    HStack(spacing: 8) {
                        counter
                        Spacer(minLength: 0)
                        arrangeButton
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .buttonStyle(.plain)
        .sheet(isPresented: $managing, onDismiss: completeRequest) {
            manager
                .environment(\.layoutDirection, direction)
        }
        .onChange(of: count) { newCount in
            selection = min(selection, max(0, newCount - 1))
        }
    }

    private var counter: some View {
        Text(countLabel)
            .font(PPPetGuideStyle.regular(16, relativeTo: .subheadline))
            .foregroundColor(Color(uiColor: .ppTextSecondary))
            .fixedSize(horizontal: false, vertical: true)
    }

    private var arrangeButton: some View {
        Button { manage(0) } label: {
            Label(galleryTitle, systemImage: "arrow.left.arrow.right")
                .font(PPPetGuideStyle.bold(16, relativeTo: .subheadline))
                .foregroundColor(PPPetGuideStyle.ink)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("petGuide.arrange")
    }

    private var photoPlus: some View {
        Image(systemName: "photo.fill")
            .font(.system(size: 28, weight: .medium))
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .background(Color(uiColor: .systemBackground), in: Circle())
                    .offset(x: 6, y: 3)
            }
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
    }

    private func tileSurface(radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return shape.fill(PPPetGuideStyle.ink.opacity(0.055))
            .overlay(shape.strokeBorder(PPPetGuideStyle.ink.opacity(contrast == .increased ? 1 : 0.62),
                                        style: StrokeStyle(lineWidth: 1.3, dash: [5.5, 4])))
    }

    private var emptyTile: some View {
        Button(action: add) {
            VStack(spacing: 8) {
                photoPlus.padding(.bottom, 5)
                Text(addTitle)
                    .font(PPPetGuideStyle.bold(22, relativeTo: .title3))
                Text(guideFormat(allowsVideo ? "media.range" : "photos.range", limit))
                    .font(PPPetGuideStyle.regular(17))
            }
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.center)
            .foregroundColor(PPPetGuideStyle.ink)
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 154)
            .background(tileSurface(radius: 22))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("petGuide.addFirst")
    }

    private var mosaic: some View {
        Color.clear
            .aspectRatio(1.46, contentMode: .fit)
            .overlay {
                GeometryReader { bounds in
                    let width = max(0, bounds.size.width)
                    let height = max(0, bounds.size.height)
                    let railWidth = min(width / 2, max(62, (width - 8) / 4.23))
                    let railHeight = count == 1 ? height : max(0, (height - 8) / 2)
                    HStack(spacing: 8) {
                        galleryPhoto(0)
                            .frame(width: max(0, width - railWidth - 8), height: height)
                        VStack(spacing: 8) {
                            if count > 1 {
                                galleryPhoto(1).frame(width: railWidth, height: railHeight)
                            }
                            Button {
                                if canAdd { add() } else { manage(0) }
                            } label: {
                                VStack(spacing: 4) {
                                    if canAdd {
                                        photoPlus
                                    } else {
                                        Image(systemName: "photo.on.rectangle")
                                            .font(.system(size: 22, weight: .medium))
                                        if typeSize <= .large && railHeight > 70 {
                                            Text(guideText("manage"))
                                                .font(PPPetGuideStyle.bold(15))
                                                .lineLimit(1)
                                                .minimumScaleFactor(0.85)
                                        }
                                    }
                                }
                                .foregroundColor(PPPetGuideStyle.ink)
                                .frame(width: railWidth, height: railHeight)
                                .background(tileSurface(radius: 15))
                                .contentShape(Rectangle())
                            }
                            .accessibilityLabel(canAdd ? addTitle : galleryTitle)
                            .accessibilityIdentifier(canAdd ? "petGuide.add" : "petGuide.manage")
                        }
                    }
                }
            }
    }

    private func image(_ index: Int, radius: CGFloat) -> some View {
        Color(uiColor: .secondarySystemBackground)
            .overlay {
                if index >= 0 && index < count {
                    thumbnail(index)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .clipped()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .accessibilityHidden(true)
    }

    private func galleryPhoto(_ index: Int) -> some View {
        Button { manage(index) } label: {
            image(index, radius: index == 0 ? 23 : 15)
                .overlay(alignment: .bottomLeading) {
                    if index == 0 {
                        HStack(spacing: 6) {
                            Image(systemName: "photo.on.rectangle.fill")
                                .font(.system(size: 14, weight: .semibold))
                            if !isLarge {
                                Text(guideText("cover")).font(PPPetGuideStyle.bold(16))
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .foregroundColor(.white)
                        .background(Color.black.opacity(0.70), in: Capsule())
                        .padding(11)
                    }
                }
                .overlay {
                    if index == 1 && count > 2 {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(Color.black.opacity(0.52))
                        Text("+" + guideNumber(count - 2))
                            .font(PPPetGuideStyle.bold(21))
                            .foregroundColor(.white)
                            .environment(\.layoutDirection, .leftToRight)
                            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    }
                }
                .contentShape(Rectangle())
        }
        .accessibilityLabel(itemLabel(index))
        .accessibilityHint(galleryTitle)
        .accessibilityIdentifier("petGuide.photo.\(index)")
    }

    private var manager: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(galleryTitle)
                    .font(PPPetGuideStyle.bold(22, relativeTo: .title3))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { managing = false } label: {
                    Text(guideText("done"))
                        .font(PPPetGuideStyle.bold(18))
                        .frame(minWidth: 44, minHeight: 44)
                        .foregroundColor(PPPetGuideStyle.ink)
                }
                .accessibilityIdentifier("petGuide.done")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if count > 0 {
                        preview
                        filmstrip
                        controls
                    } else {
                        Button { request(.add) } label: {
                            Label(addTitle, systemImage: "plus")
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .foregroundColor(.white)
                                .background(PPPetGuideStyle.action, in: RoundedRectangle(cornerRadius: 16))
                        }
                    }
                    if let undo { undoButton(undo) }
                }
                .font(PPPetGuideStyle.bold(17))
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(.plain)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea())
    }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            image(active, radius: 20)
                .aspectRatio(1.12, contentMode: .fit)
                .frame(maxWidth: isLarge ? 200 : 350)
                .frame(maxWidth: .infinity)
            Text(itemLabel(active))
                .foregroundColor(PPPetGuideStyle.ink)
        }
    }

    private var filmstrip: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 58, maximum: 87), spacing: 10)], spacing: 10) {
            ForEach(0..<count, id: \.self) { index in
                Button { selection = index } label: {
                    image(index, radius: 12)
                        .aspectRatio(1, contentMode: .fit)
                        .padding(3)
                        .overlay {
                            if active == index {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .strokeBorder(PPPetGuideStyle.ink, lineWidth: 2.5)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(itemLabel(index))
                .accessibilityAddTraits(active == index ? [.isSelected] : [])
                .accessibilityIdentifier("petGuide.select.\(index)")
            }
        }
    }

    private func relocate(to target: Int) {
        let previous = active
        guard (0..<count).contains(previous), (0..<count).contains(target), previous != target else { return }
        move(previous, target)
        selection = target
        if UIAccessibility.isVoiceOverRunning {
            UIAccessibility.post(notification: .announcement, argument: itemLabel(target))
        }
    }

    private func control(_ text: String, symbol: String, color: Color = .primary,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(text)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 48)
            .foregroundColor(color)
            .background(Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
    }

    private var controls: some View {
        let index = active
        let layout = isLarge ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 142), spacing: 8)]
        return LazyVGrid(columns: layout, spacing: 8) {
            if index > 0 {
                control(guideText("makeCover"), symbol: "photo.on.rectangle", color: PPPetGuideStyle.ink) {
                    relocate(to: 0)
                }
            }
            if index > 1 {
                control(guideText("earlier"), symbol: "arrow.backward") { relocate(to: index - 1) }
            }
            if index + 1 < count {
                control(guideText("later"), symbol: "arrow.forward") { relocate(to: index + 1) }
            }
            if open != nil {
                control(guideText("view"), symbol: "arrow.up.left.and.arrow.down.right") {
                    request(.open(index))
                }
            }
            if replace != nil {
                control(guideText("replace"), symbol: "arrow.triangle.2.circlepath") {
                    request(.replace(index))
                }
            }
            if canAdd {
                control(addTitle, symbol: "plus", color: PPPetGuideStyle.ink) { request(.add) }
            }
            control(guideText("remove"), symbol: "trash", color: .red) {
                guard (0..<count).contains(index) else { return }
                removedPosition = index
                selection = min(index, max(0, count - 2))
                remove(index)
            }
        }
    }

    private func undoButton(_ action: @escaping () -> Void) -> some View {
        Button {
            let restored = removedPosition ?? 0
            action()
            selection = min(count, restored)
            removedPosition = nil
        } label: {
            Label(guideText("undo"), systemImage: "arrow.uturn.backward")
                .font(PPPetGuideStyle.bold(17))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundColor(PPPetGuideStyle.ink)
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("petGuide.undoRemove")
    }
}
