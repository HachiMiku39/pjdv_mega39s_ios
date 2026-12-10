import XCTest

/// Uses an isolated simulator app built from the production project, with generated XCI/key fixtures.
final class PickerLifecycleUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.local.pjdv.pickerqa")

    func testCancelThenSelectKeysAndXCI() throws {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        try tap(app.buttons["launcher.resources"])
        try cancelThenChoose("resources.chooseKeys", fixture: "QA-Fixture, keys")
        try statusContains(["キーを本体に保存", "密钥已保存在本机", "密鑰已儲存", "Keys saved"])
        try cancelThenChoose("resources.importXCI", fixture: "QA-Base.xci, xci")
        try statusContains(["読み込み完了", "导入完成", "匯入完成", "Import complete"])
    }

    private func cancelThenChoose(_ identifier: String, fixture: String) throws {
        try tap(app.buttons[identifier])
        let cancel = app.buttons["Cancel"].firstMatch
        try tap(cancel)
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 12), "Files remained open after cancellation")
        try statusContains(["選択をキャンセルしました", "已取消选择", "已取消選擇", "Selection canceled", "Selection cancelled"])
        try tap(app.buttons[identifier])
        XCTAssertTrue(cancel.waitForExistence(timeout: 12))
        let file = app.cells[fixture].firstMatch
        if !file.exists {
            try tap(app.cells["DOC.sidebar.item.On My iPad"])
            try tap(app.cells["PJDV M39, Container"])
            try tap(app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Picker QA")).firstMatch)
        }
        try tap(file)
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 12), "Files remained open after selecting \(fixture)")
    }

    private func tap(_ element: XCUIElement) throws {
        XCTAssertTrue(element.waitForExistence(timeout: 12), "Missing \(element)")
        element.tap()
    }

    private func statusContains(_ parts: [String]) throws {
        let status = app.staticTexts["resources.status"]
        let predicate = NSPredicate { _,_ in status.exists && parts.contains(where: {status.label.localizedCaseInsensitiveContains($0)}) }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: 15), .completed, status.label)
        let attachment = XCTAttachment(string: status.label)
        attachment.name = "Resource import status"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
