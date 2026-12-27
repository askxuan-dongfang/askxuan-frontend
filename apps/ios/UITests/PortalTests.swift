import XCTest

@MainActor
final class PortalTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    func testRoleNavigation() throws {
        app.launchEnvironment["ASKXUAN_IOS_TEST_ORIGIN"] = "http://127.0.0.1:18766"
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launch()
        #if CUSTOMER || MASTER
        let tabs = app.tabBars["personal.tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 20))
        #if CUSTOMER
        let paths = ["/c", "/c/chats", "/c/ai", "/c/shop", "/c/profile"]
        #else
        let paths = ["/m", "/m/bookings", "/m/chats", "/m/profile"]
        #endif
        for path in paths {
            let item = tabs.buttons[path]
            XCTAssertTrue(item.waitForExistence(timeout: 8), path)
            XCTAssertTrue(item.isHittable, path)
            item.tap()
            XCTAssertTrue(item.wait(for: \.isSelected, toEqual: true, timeout: 5), path)
        }
        tabs.buttons[paths.last!].press(forDuration: 0.8)
        #else
        let search = app.buttons["management.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 20))
        search.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6))
        field.tap()
        #if PLATFORM
        field.typeText("发货")
        #else
        field.typeText("排班")
        #endif
        let result = app.collectionViews.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'management.destination.'")).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 8))
        result.tap()
        XCTAssertTrue(search.waitForExistence(timeout: 5))
        let back = app.buttons["management.back"]
        XCTAssertTrue(back.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        back.tap()
        let forward = app.buttons["management.forward"]
        XCTAssertTrue(forward.wait(for: \.isEnabled, toEqual: true, timeout: 8))
        forward.tap()
        app.buttons["management.tools"].tap()
        #endif
        let find = app.buttons["portal.find"]
        XCTAssertTrue(find.waitForExistence(timeout: 5))
        find.tap()
        XCTAssertTrue(find.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.webViews.firstMatch.exists)
    }
}
