import SwiftUI
import UIKit

/// Temporary artwork only. The caller owns the image request, mask, and terminal states.
struct PPPeekabooMedia: View {
    enum Kind: Equatable { case photo, sticker }
    let kind: Kind

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            ZStack(alignment: kind == .photo ? .topTrailing : .bottomTrailing) {
                Group {
                    switch kind {
                    case .photo:
                        photo(size: size)
                    case .sticker:
                        Image(decorative: "PPPeekabooSticker").resizable().scaledToFit()
                    }
                }
                .frame(width: size.width, height: size.height)
                .accessibilityHidden(true)

                // Keep the loading cue away from the faces, inside the existing bubble.
                if min(size.width, size.height) >= 44 {
                    ProgressView()
                        .controlSize(.small)
                        .tint(kind == .photo ? Color("PPPeekabooInitial") : .secondary)
                        .accessibilityLabel(Text("Loading"))
                        .padding(min(size.width, size.height) >= 100 ? 10 : 2)
                }
            }
        }
        .allowsHitTesting(false)
    }

    private func photo(size: CGSize) -> some View {
        // The approved drawing is 300 × 200. Extend the sky and sill for other ratios.
        let scale = min(size.width / 300, size.height / 200)
        return ZStack(alignment: .bottom) {
            LinearGradient(colors: [Color("PPPeekabooSky"), Color("PPPeekabooSun")],
                           startPoint: UnitPoint(x: 0.32, y: 0), endPoint: UnitPoint(x: 0.68, y: 1))
            Color("PPPeekabooSill").frame(height: 11.4 * scale)
            ZStack {
                Image(decorative: "PPPeekabooPhoto").resizable()
                PPPeekabooButterfly(scale: scale)
                    .position(x: 197 * scale, y: 37 * scale)
            }
            .frame(width: 300 * scale, height: 200 * scale)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

private struct PPPeekabooButterfly: View {
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var lifted = false

    var body: some View {
        let butterfly = Image(decorative: "PPPeekabooButterfly")
            .resizable().frame(width: 40 * scale, height: 32 * scale)
        if reduceMotion || scenePhase != .active || scale < 0.35 {
            butterfly
        } else {
            butterfly
                .rotationEffect(.degrees(lifted ? -10 : 0))
                .offset(x: lifted ? 11 * scale : 0, y: lifted ? -7 * scale : 0)
                .onAppear {
                    withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) {
                        lifted = true
                    }
                }
                .onDisappear { lifted = false }
        }
    }
}

struct PPPeekabooPet: View {
    var body: some View {
        Image(decorative: "PPPeekabooPet")
            .resizable().scaledToFit()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Both the UIKit editor and SwiftUI avatars use the same initial and illustration.
@objc(PPPeekabooAvatarView)
public final class PPPeekabooAvatarView: UIView {
    private let kitten = UIImageView(image: UIImage(named: "PPPeekabooUser"))
    private let initial = UILabel()

    @objc(initWithName:)
    public init(name: String?) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        clipsToBounds = true
        backgroundColor = UIColor(named: "PPPeekabooAvatarBase")
        addSubview(kitten)
        initial.textColor = UIColor(named: "PPPeekabooInitial")
        initial.textAlignment = .center
        initial.adjustsFontSizeToFitWidth = true
        initial.minimumScaleFactor = 0.5
        addSubview(initial)
        setName(name)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setName(_ name: String?) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        initial.text = String(trimmed.prefix(1).uppercased().prefix(1))
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let side = min(bounds.width, bounds.height)
        guard side > 0 else { return }
        let compact = side < 32
        kitten.isHidden = compact
        kitten.frame = bounds
        let fontSize = side * (compact ? 0.83 : 0.54)
        initial.font = UIFont(name: "Beiruti-Bold", size: fontSize) ?? .boldSystemFont(ofSize: fontSize)
        initial.bounds.size = CGSize(width: side * (compact ? 0.92 : 0.56), height: side)
        initial.center = CGPoint(x: side * (compact ? 0.50 : 0.39), y: side * (compact ? 0.47 : 0.35))
    }
}

struct PPPeekabooAvatar: UIViewRepresentable {
    let name: String

    func makeUIView(context: Context) -> PPPeekabooAvatarView {
        PPPeekabooAvatarView(name: name)
    }

    func updateUIView(_ view: PPPeekabooAvatarView, context: Context) {
        view.setName(name)
    }
}
