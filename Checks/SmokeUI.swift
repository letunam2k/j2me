import XCTest

final class SmokeUI: XCTestCase {
    func testImportAndSkins() throws {
        let app = XCUIApplication()
        app.launch()
        let add = app.buttons["Thêm game"]
        XCTAssertTrue(add.waitForExistence(timeout: 15))
        sleep(3)
        for name in ["AnPiProbe", "AnPiArchive"] {
            add.tap()
            let file = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
            XCTAssertTrue(file.waitForExistence(timeout: 20), app.debugDescription)
            file.tap()
            if name == "AnPiProbe" {
                XCTAssertTrue(app.staticTexts["AnPi Key Probe"].waitForExistence(timeout: 15))
            } else {
                XCTAssertTrue(app.navigationBars["Chọn JAR"].waitForExistence(timeout: 15))
                app.buttons["second.jar"].tap()
                XCTAssertTrue(app.staticTexts["AnPi ZIP Probe"].waitForExistence(timeout: 15))
            }
        }
        app.buttons["Bàn phím"].tap()
        for name in ["Noel", "Tết cổ truyền", "Mùa xuân", "Mùa hè", "Mùa thu"] {
            let item = app.buttons.containing(NSPredicate(format:"label CONTAINS %@",name)).firstMatch
            let button = app.buttons.matching(NSPredicate(format:"label CONTAINS %@",name)).firstMatch
            XCTAssertTrue(button.exists || item.exists)
            XCTAssertFalse(app.staticTexts["Thiếu ảnh " + name].exists)
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "Năm bàn phím"
        shot.lifetime = .keepAlways
        addAttachment(shot)
    }
    private func addAttachment(_ attachment: XCTAttachment) { add(attachment) }
}
