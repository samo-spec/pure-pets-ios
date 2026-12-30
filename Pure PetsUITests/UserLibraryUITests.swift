import XCTest

/// Uses the signed-in account without editing saved items, listings or the cart.
@MainActor
final class UserLibraryUITests: XCTestCase {
    private func open(_ english: String, _ arabic: String) throws -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        let menu = app.buttons["pp.commandDeck.menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 30))
        menu.tap()
        let target = app.buttons.matching(NSPredicate(
            format: "label BEGINSWITH[c] %@ OR label BEGINSWITH %@", english, arabic
        )).firstMatch
        for _ in 0..<4 {
            if target.waitForExistence(timeout: 2), target.isHittable { break }
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(target.exists && target.isHittable, "Missing menu route for \(english)")
        target.tap()
        return app
    }

    private func control(_ id: String, in app: XCUIApplication) -> XCUIElement {
        let item = app.descendants(matching: .any).matching(identifier: id).firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 12), "Missing \(id)")
        return item
    }

    private func capture(_ app: XCUIApplication, _ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    private func checkFilters(in app: XCUIApplication, screen: String, option: String) {
        let all = control("pp.\(screen).filter.all", in: app)
        XCTAssertTrue(all.isSelected)
        let choice = control("pp.\(screen).filter.\(option)", in: app)
        choice.tap()
        XCTAssertTrue(choice.isSelected)
        XCTAssertFalse(all.isSelected)
        capture(app, "\(screen)-\(option)")
        all.tap()
        XCTAssertTrue(all.isSelected)
        capture(app, "\(screen)-all")
    }

    func testFavorites() throws {
        let app = try open("Favorites", "المفضلة")
        checkFilters(in: app, screen: "favorites", option: "ads")
        control("pp.favorites.back", in: app).tap()
        XCTAssertTrue(app.buttons["menu.hero.portrait"].waitForExistence(timeout: 10))
    }

    func testAds() throws {
        let app = try open("My ads", "إعلاناتي")
        checkFilters(in: app, screen: "myads", option: "active")
        control("pp.myads.create", in: app).tap()
        capture(app, "myads-presenting")
        let cancel = control("pp.myads.sheet.cancel", in: app)
        XCTAssertTrue(control("pp.myads.sheet.classified", in: app).isHittable)
        XCTAssertTrue(control("pp.myads.sheet.adoption", in: app).isHittable)
        capture(app, "myads-new")
        cancel.tap()
        XCTAssertTrue(control("pp.myads.back", in: app).isHittable)
        app.buttons["pp.myads.back"].tap()
        XCTAssertTrue(app.buttons["menu.hero.portrait"].waitForExistence(timeout: 10))
    }

    func testPurchases() throws {
        let app = try open("Purchases", "المشتريات")
        let content = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier IN %@", ["pp.purchases.filter.all", "pp.purchases.explore"]
        )).firstMatch
        XCTAssertTrue(content.waitForExistence(timeout: 35), "Neither a loaded history nor a confirmed empty state")
        if content.identifier == "pp.purchases.explore" {
            XCTAssertTrue(content.isHittable)
            capture(app, "purchases-empty")
        } else {
            checkFilters(in: app, screen: "purchases", option: "popular")
        }
        control("pp.purchases.back", in: app).tap()
        XCTAssertTrue(app.buttons["menu.hero.portrait"].waitForExistence(timeout: 10))
    }
}
