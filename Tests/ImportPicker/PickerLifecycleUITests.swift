import XCTest

/// Uses an isolated simulator app built from the production project, with generated XCI/key fixtures.
final class PickerLifecycleUITests: XCTestCase {
    private var app = XCUIApplication(bundleIdentifier: "com.local.pjdv.pickerqa")

    func testCancelThenSelectKeysAndXCI() throws {
        try openResources()
        try cancelThenChoose("resources.chooseKeys", fixture: "QA-Fixture, keys")
        try statusContains(["キーを本体に保存", "密钥已保存在本机", "密鑰已儲存", "Keys saved"])
        try cancelThenChoose("resources.importXCI", fixture: "QA-Base.xci, xci")
        try statusContains(["読み込み完了", "导入完成", "匯入完成", "Import complete"])
    }

    func testXCIBeforeKeysResumesAfterCancellation() throws {
        guard let id = ProcessInfo.processInfo.environment["PJDV_FRESH_PICKER_BUNDLE"] else {
            throw XCTSkip("Requires a separately installed simulator app with no saved keys.")
        }
        guard id.hasPrefix("com.local.pjdv.pickerfresh") else {
            XCTFail("Use an isolated first-run QA app for the synthetic keys.")
            return
        }
        app = XCUIApplication(bundleIdentifier: id)
        try openResources()
        try choose("resources.importXCI", fixture: "QA-Base.xci, xci")
        try statusContains(["QA-Base.xci"])
        try tap(app.buttons["resources.chooseKeys"])
        let cancel = app.buttons["Cancel"].firstMatch
        try tap(cancel)
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 12))
        try statusContains(["QA-Base.xci"])
        try choose("resources.chooseKeys", fixture: "QA-Fixture, keys")
        try statusContains(["読み込み完了", "导入完成", "匯入完成", "Import complete"])
    }

    func testOpenFolderWithXCIAndKeys() throws {
        guard let id = ProcessInfo.processInfo.environment["PJDV_FOLDER_PICKER_BUNDLE"] else {
            throw XCTSkip("Requires an isolated installation with no saved keys for the paired-folder scenario.")
        }
        guard id.hasPrefix("com.local.pjdv.pickerfresh") else {
            XCTFail("Use an isolated first-run QA app for the synthetic keys.")
            return
        }
        app = XCUIApplication(bundleIdentifier: id)
        try openResources()
        try tap(app.buttons["resources.xciFolder"])
        let open = app.buttons["Open"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 12))
        if !app.cells["QA-Base.xci, xci"].exists {
            try openFixtureFolder()
        }
        try tap(open)
        XCTAssertTrue(open.waitForNonExistence(timeout: 12))
        try statusContains(["読み込み完了", "导入完成", "匯入完成", "Import complete"])
    }

    private func openResources() throws {
        continueAfterFailure = false
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        try tap(app.buttons["launcher.resources"])
    }

    private func cancelThenChoose(_ identifier: String, fixture: String) throws {
        try tap(app.buttons[identifier])
        let cancel = app.buttons["Cancel"].firstMatch
        try tap(cancel)
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 12), "Files remained open after cancellation")
        try statusContains(["選択をキャンセルしました", "已取消选择", "已取消選擇", "Selection canceled", "Selection cancelled"])
        try choose(identifier, fixture: fixture)
    }

    private func choose(_ identifier: String, fixture: String) throws {
        try tap(app.buttons[identifier])
        let cancel = app.buttons["Cancel"].firstMatch
        XCTAssertTrue(cancel.waitForExistence(timeout: 12))
        let file = app.cells[fixture].firstMatch
        if !file.exists {
            try openFixtureFolder()
        }
        try tap(file)
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 12), "Files remained open after selecting \(fixture)")
    }

    private func openFixtureFolder() throws {
        let local = app.cells["DOC.sidebar.item.On My iPad"]
        try tap(local)
        let containers = app.cells.matching(identifier: "PJDV M39, Container")
        XCTAssertTrue(containers.firstMatch.waitForExistence(timeout: 12))
        let folder = app.cells.matching(NSPredicate(format: "label BEGINSWITH %@", "Picker QA")).firstMatch
        for index in 0..<containers.count {
            try tap(containers.element(boundBy: index))
            if folder.waitForExistence(timeout: 3) {
                try tap(folder)
                return
            }
            try tap(local)
        }
        XCTFail("Picker QA folder is missing from On My iPad.")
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
