import XCTest

final class LUMIStudyUITests: XCTestCase {
    var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication(); app.launchArguments = ["--uitest"]
        app.launchEnvironment["LUMI_TEST_ID"] = UUID().uuidString; app.launch()
    }
    func testCreateFocusPauseEndAndPersistWithoutCompletingTask() {
        let first = app.buttons["today.addFirst"]; XCTAssertTrue(first.waitForExistence(timeout: 15)); first.tap()
        let title = app.textFields["task.title"]; XCTAssertTrue(title.waitForExistence(timeout: 5)); title.tap(); title.typeText("On dien phan")
        let topic = app.textFields["Chủ đề"]; topic.tap(); topic.typeText("Dien phan")
        app.buttons["task.save"].tap()
        let start = app.buttons["today.start"]; XCTAssertTrue(start.waitForExistence(timeout: 8)); start.tap()
        let pause = app.buttons["focus.pause"]; XCTAssertTrue(pause.waitForExistence(timeout: 8)); pause.tap()
        let resume = app.buttons["focus.resume"]; XCTAssertTrue(resume.waitForExistence(timeout: 5)); resume.tap()
        app.buttons["focus.finish"].tap(); app.buttons["Kết thúc phiên"].tap()
        let skip = app.buttons["Bỏ qua"]; XCTAssertTrue(skip.waitForExistence(timeout: 5)); skip.tap()
        app.tabBars.buttons["Hôm nay"].tap()
        XCTAssertTrue(app.staticTexts["Đang dang dở"].waitForExistence(timeout: 5))
        app.terminate(); app.launch()
        XCTAssertTrue(app.buttons["today.start"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["focus.pause"].exists)
    }
    func testNoPracticeDataDoesNotInventMastery() {
        XCTAssertTrue(app.buttons["today.addFirst"].waitForExistence(timeout: 15))
        app.tabBars.buttons["Tiến bộ"].tap()
        app.swipeUp(); app.swipeUp()
        XCTAssertTrue(app.staticTexts["Chưa đủ dữ liệu"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Tương đối vững"].exists)
    }
}
