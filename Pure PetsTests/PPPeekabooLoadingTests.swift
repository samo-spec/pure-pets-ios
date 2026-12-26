import XCTest
@testable import Pure_Pets

@MainActor
final class PPPeekabooLoadingTests: XCTestCase {
    func testAvatarInitialExtractsTrimmedFirstCharacterForEnglishAndArabic() {
        XCTAssertEqual(PPPeekabooPolicy.avatarInitial(for: "  sarah "), "S")
        XCTAssertEqual(PPPeekabooPolicy.avatarInitial(for: "  محمد أحمد "), "م")
        XCTAssertEqual(PPPeekabooPolicy.avatarInitial(for: "   "), "")
        XCTAssertEqual(PPPeekabooPolicy.avatarInitial(for: nil), "")
    }

    func testCompactAvatarThresholdMatches32ptBoundary() {
        XCTAssertTrue(PPPeekabooPolicy.isCompactAvatar(side: 24))
        XCTAssertTrue(PPPeekabooPolicy.isCompactAvatar(side: 31.9))
        XCTAssertFalse(PPPeekabooPolicy.isCompactAvatar(side: 32))
        XCTAssertFalse(PPPeekabooPolicy.isCompactAvatar(side: 64))
    }

    func testSpinnerVisibilityAndPaddingScaleSafely() {
        XCTAssertFalse(PPPeekabooPolicy.showsSpinner(for: CGSize(width: 40, height: 40)))
        XCTAssertFalse(PPPeekabooPolicy.showsSpinner(for: CGSize(width: 120, height: 36)))
        XCTAssertTrue(PPPeekabooPolicy.showsSpinner(for: CGSize(width: 44, height: 44)))
        XCTAssertEqual(PPPeekabooPolicy.spinnerPadding(for: CGSize(width: 60, height: 60)), 2)
        XCTAssertEqual(PPPeekabooPolicy.spinnerPadding(for: CGSize(width: 100, height: 100)), 10)
    }

    func testButterflyAnimationRespectsReduceMotionLifecycleAndScale() {
        XCTAssertTrue(PPPeekabooPolicy.animatesButterfly(scale: 0.5, reduceMotion: false, isActive: true))
        XCTAssertFalse(PPPeekabooPolicy.animatesButterfly(scale: 0.5, reduceMotion: true, isActive: true))
        XCTAssertFalse(PPPeekabooPolicy.animatesButterfly(scale: 0.5, reduceMotion: false, isActive: false))
        XCTAssertFalse(PPPeekabooPolicy.animatesButterfly(scale: 0.34, reduceMotion: false, isActive: true))
        XCTAssertEqual(PPPeekabooPolicy.photoScale(for: CGSize(width: 300, height: 200)), 1.0, accuracy: 0.001)
        XCTAssertEqual(PPPeekabooPolicy.photoScale(for: .zero), 0)
    }

    func testAvatarViewReusesUpdatedNameAndDisablesHitTesting() {
        let view = PPPeekabooAvatarView(name: "amina")
        XCTAssertFalse(view.isUserInteractionEnabled)
        XCTAssertTrue(view.accessibilityElementsHidden)
        view.setName("خالد")
        view.frame = CGRect(x: 0, y: 0, width: 48, height: 48)
        view.layoutSubviews()
        XCTAssertEqual(view.bounds.width, 48)
    }
}
