// Modified 2026-12-22 and 2026-12-24 for RideMonitor, an unofficial derivative of NinebotDash.
import XCTest

/// Runs only in the isolated report QA app prepared by verify-ride-report-ui.py.
/// The fixture is synthetic; no live Bluetooth connection or vehicle action is performed.
final class RideReportUITests: XCTestCase {
    private let bundle = "com.gushi.ridemonitor.reportqa44"
    private func element(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }
    private func onScreen(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        guard !frame.isEmpty, !frame.isNull, !frame.isInfinite else { return false }
        return app.frame.insetBy(dx: 0, dy: 44).contains(CGPoint(x: frame.midX, y: frame.midY))
    }
    private func visible(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        onScreen(element, in: app) && element.isHittable
    }
    private func capture(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
    private func scrollToFooter(_ app: XCUIApplication, maxSwipes: Int) {
        let scroll = app.scrollViews["ride-report-scroll"]
        let footer = element(app, "ride-report-end")
        XCTAssertTrue(scroll.exists, "Report must have one accessible scroll view")
        for _ in 0..<maxSwipes {
            if onScreen(footer, in: app) { break }
            // Gesture starts within the report body (including chart areas).
            scroll.swipeUp(velocity: .fast)
            Thread.sleep(forTimeInterval: 0.25)
        }
        XCTAssertTrue(onScreen(footer, in: app), "A physical upward swipe must reach the report footer")
    }
    private func swipeBack(to target: XCUIElement, in app: XCUIApplication, maxSwipes: Int = 25) {
        let scroll = app.scrollViews["ride-report-scroll"]
        for _ in 0..<maxSwipes {
            if visible(target, in: app) { break }
            scroll.swipeDown(velocity: .fast)
        }
        XCTAssertTrue(visible(target, in: app), "Expected control must be reachable by physical swipes")
    }
    private func byLabel(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", label)).firstMatch
    }

    private func assertInstrumentTapTarget(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(app.buttons["home-fullscreen-instrument"].exists, file: file, line: line)
        XCTAssertFalse(app.staticTexts["全屏仪表"].exists, file: file, line: line)
        let preview = app.buttons["home-instrument-preview"]
        XCTAssertTrue(preview.exists && preview.isHittable, file: file, line: line)
    }

    private func openAndExitInstrument(_ app: XCUIApplication) {
        let plane = element(app, "home-instrument-plane")
        // Tap within the visible canvas, not the footer or an AX-only action.
        plane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.40)).tap()
        let exit = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "退出全屏")).firstMatch
        if !exit.waitForExistence(timeout: 3) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        XCTAssertTrue(exit.waitForExistence(timeout: 5), "Tapping the projected preview must actually enter full screen.")
        capture(app, "Instrument-direct-tap-fullscreen")
        // The real controls auto-hide after 3.5 seconds. Wait for that
        // cycle, reveal them again, then exit before the next timeout.
        XCTAssertTrue(exit.waitForNonExistence(timeout: 7))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(exit.waitForExistence(timeout: 2))
        exit.tap()
        XCTAssertTrue(app.buttons["home-instrument-preview"].waitForExistence(timeout: 10))
    }

    func testProtectionBoardOnlyOnHome() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideDualBatteryQA", "-rm_auto_connect_saved_devices", "NO", "-nd_panel_appearance", "light"]
        app.launch()
        let board = app.staticTexts["保护板"].firstMatch
        let meter = app.staticTexts["计量器"].firstMatch
        let instrument = app.buttons["home-instrument-preview"]
        let scroll = app.scrollViews["home-dashboard-scroll"]
        XCTAssertTrue(board.waitForExistence(timeout: 10))
        XCTAssertTrue(instrument.exists && scroll.exists)
        let pinned = element(app, "home-pinned-instrument")
        let plane = element(app, "home-instrument-plane")
        XCTAssertTrue(plane.exists)
        let startHeight = plane.frame.height
        let startY = plane.frame.minY
        let startWidth = plane.frame.width
        let mos = byLabel(app, "MOS 温度")
        XCTAssertTrue(visible(mos, in: app), "Protection-board MOS must be visible on initial home screen")
        XCTAssertTrue(byLabel(app, "0.003").exists)
        XCTAssertFalse(meter.exists, "Meter remains connected in the fixture but must not appear on home")
        XCTAssertFalse(element(app, "home-live-meter").exists)
        XCTAssertFalse(byLabel(app, "-51.20").exists)
        XCTAssertFalse(byLabel(app, "0.029").exists)
        assertInstrumentTapTarget(app)
        capture(app, "Compact-home-light")
        let cells = app.buttons["home-protection-cells"]
        XCTAssertTrue(cells.waitForExistence(timeout: 5))
        cells.tap()
        XCTAssertTrue(byLabel(app, "单体 21").waitForExistence(timeout: 5))
        capture(app, "Compact-home-expanded-cells")
        // Scroll a short distance and release: the instrument must stay at
        // that exact partial height, with the same gap to the first card.
        let boardStartY = board.frame.minY
        let smallStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.70))
        let smallEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
        smallStart.press(forDuration: 0.05, thenDragTo: smallEnd,
                         withVelocity: .slow, thenHoldForDuration: 0.6)
        Thread.sleep(forTimeInterval: 0.5)
        let partialHeight = plane.frame.height
        let partialBoardY = board.frame.minY
        XCTAssertLessThan(partialHeight, startHeight - 8)
        XCTAssertGreaterThan(partialHeight, startHeight / 3 + 8)
        XCTAssertEqual(startHeight - partialHeight, boardStartY - partialBoardY, accuracy: 5,
                       "Instrument footer and first card must travel the same distance.")
        XCTAssertEqual(plane.frame.minY, startY, accuracy: 4)
        Thread.sleep(forTimeInterval: 0.7)
        XCTAssertEqual(plane.frame.height, partialHeight, accuracy: 3,
                       "A partial scroll must not snap to an endpoint on release.")
        assertInstrumentTapTarget(app)
        capture(app, "Home-instrument-partial-scroll")
        let upStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
        let upEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.49))
        upStart.press(forDuration: 0.05, thenDragTo: upEnd,
                      withVelocity: .slow, thenHoldForDuration: 0.2)
        let expand = app.buttons["home-expand-instrument"]
        XCTAssertTrue(expand.waitForExistence(timeout: 5))
        XCTAssertEqual(plane.frame.height / startHeight, 1.0 / 3.0, accuracy: 0.035,
                       "The fully folded instrument must occupy one third of its original height.")
        XCTAssertEqual(plane.frame.width, startWidth, accuracy: 4, "The bottom edge must retain full width.")
        XCTAssertEqual(plane.frame.minY, startY, accuracy: 4)
        XCTAssertTrue(instrument.exists)
        assertInstrumentTapTarget(app)
        capture(app, "Compact-home-pinned-after-scroll")
        // Move deeper into the list, then reverse a little. The header
        // must stay collapsed until the actual first card returns to it.
        let deepStart = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.80))
        let deepEnd = app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.40))
        deepStart.press(forDuration: 0.05, thenDragTo: deepEnd,
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        smallEnd.press(forDuration: 0.05, thenDragTo: smallStart,
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertEqual(plane.frame.height, startHeight / 3, accuracy: 5,
                       "A small downward drag deep in the list must not expand the instrument.")
        capture(app, "Home-instrument-deep-reverse")
        expand.tap()
        let restored = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            abs(plane.frame.height - startHeight) <= 4 && abs(board.frame.minY - boardStartY) <= 5
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 6), .completed,
                       "The expand button returns the list and instrument to the top together.")
        XCTAssertEqual(pinned.value as? String, "完整")
        XCTAssertFalse(expand.exists && expand.isHittable, "The compact-only action is not reachable when expanded.")
        assertInstrumentTapTarget(app)
        capture(app, "Home-instrument-restored")
        openAndExitInstrument(app)
    }

    func testCompactDashboardDarkMode() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideDualBatteryQA", "-rm_auto_connect_saved_devices", "NO", "-nd_panel_appearance", "dark"]
        app.launch()
        XCTAssertTrue(app.buttons["home-instrument-preview"].waitForExistence(timeout: 12))
        XCTAssertTrue(visible(byLabel(app, "MOS 温度"), in: app))
        XCTAssertFalse(app.staticTexts["计量器"].exists)
        XCTAssertFalse(byLabel(app, "-51.20").exists)
        assertInstrumentTapTarget(app)
        capture(app, "Compact-home-dark")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.78))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.52, dy: 0.49))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertTrue(app.buttons["home-expand-instrument"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home-floating-settings"].isHittable)
        assertInstrumentTapTarget(app)
        capture(app, "Compact-home-dark-scrolled")
        openAndExitInstrument(app)
    }

    func testCompactThemeGlassApply() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideDualBatteryQA", "-rm_auto_connect_saved_devices", "NO", "-nd_panel_appearance", "light"]
        app.launch()
        let themes = app.buttons["home-tab-themes"]
        XCTAssertTrue(themes.waitForExistence(timeout: 10))
        themes.tap()
        let apply = app.buttons["theme-gallery-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 12))
        XCTAssertTrue(apply.label.contains("当前已使用"))
        XCTAssertGreaterThanOrEqual(apply.frame.height, 44)
        capture(app, "Theme-glass-current")
        let next = app.buttons["下一个主题"].firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        for _ in 0..<4 {
            if apply.isEnabled { break }
            next.tap()
        }
        XCTAssertTrue(apply.isEnabled)
        XCTAssertTrue(apply.label.contains("应用「"))
        XCTAssertTrue(apply.label.hasSuffix("」"))
        XCTAssertLessThan(apply.frame.width, app.frame.width - 32, "A normal title must not fill the screen.")
        XCTAssertGreaterThanOrEqual(apply.frame.height, 44)
        capture(app, "Theme-glass-apply")
        apply.tap()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "当前已使用"), object: apply)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        XCTAssertFalse(apply.isEnabled)
        capture(app, "Theme-glass-applied")
    }

    func testLongThemeGlassApplyDark() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideDualBatteryQA", "-rm_auto_connect_saved_devices", "NO", "-nd_panel_appearance", "dark"]
        app.launch()
        let themes = app.buttons["home-tab-themes"]
        XCTAssertTrue(themes.waitForExistence(timeout: 10))
        themes.tap()
        let apply = app.buttons["theme-gallery-apply"]
        XCTAssertTrue(apply.waitForExistence(timeout: 12))
        let previous = app.buttons["上一个主题"].firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 5))
        let exact = "六星通缉 SIX STARS"
        for _ in 0..<12 {
            if apply.label.contains(exact) { break }
            previous.tap()
        }
        XCTAssertTrue(apply.label.contains(exact), "Inspect the exact long title from the real device.")
        XCTAssertTrue(apply.label.hasSuffix("」"))
        XCTAssertLessThan(apply.frame.width, app.frame.width - 32)
        XCTAssertGreaterThanOrEqual(apply.frame.height, 44)
        capture(app, "Theme-six-stars-dark-glass")
    }

    func testSettingsSheet() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideDualBatteryQA", "-rm_auto_connect_saved_devices", "NO", "-nd_panel_appearance", "light"]
        app.launch()
        let settings = app.buttons["home-floating-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(settings.frame.midX, app.frame.width * 0.75)
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.025, dy: 0.55))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.68, dy: 0.55))
        start.press(forDuration: 0.06, thenDragTo: end)
        let done = app.buttons["完成"].firstMatch
        XCTAssertFalse(done.waitForExistence(timeout: 2), "Edge swipe must not open settings.")
        settings.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        capture(app, "Home-native-settings-sheet")
        let batteryRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "电量与电压、")).firstMatch
        XCTAssertTrue(batteryRow.waitForExistence(timeout: 5))
        batteryRow.tap()
        XCTAssertTrue(app.navigationBars["电量源与 BMS / 计量模块"].waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        XCTAssertTrue(done.waitForExistence(timeout: 5))
        done.tap()
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.tap()
        XCTAssertTrue(done.waitForExistence(timeout: 5), "The accessible settings button reopens the native sheet.")
        done.tap()
        capture(app, "Home-sheet-closed")
    }

    func testReportScrollAndExpandedGroups() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideReportScrollQA", "-nd_panel_appearance", "light"]
        app.launch()
        let reports = app.buttons["ride-home-reports"]
        XCTAssertTrue(reports.waitForExistence(timeout: 15))
        reports.tap()
        let history = element(app, "ride-report-history-row")
        XCTAssertTrue(history.waitForExistence(timeout: 12))
        history.tap()
        XCTAssertTrue(app.scrollViews["ride-report-scroll"].waitForExistence(timeout: 12))
        capture(app, "Report-overview")
        scrollToFooter(app, maxSwipes: 24)
        capture(app, "Report-footer-physical-swipe")

        let lastGroup = app.buttons["ride-report-group-other"]
        swipeBack(to: lastGroup, in: app)
        lastGroup.tap()
        XCTAssertEqual(lastGroup.value as? String, "已展开")
        scrollToFooter(app, maxSwipes: 24)
        capture(app, "Report-footer-expanded-last-group")

        // All 64 cells and other metrics are expanded at once. Verify the direct
        // bottom shortcut, then swipe away and back while those rows are expanded.
        let expand = app.buttons["ride-report-expand-all"]
        swipeBack(to: expand, in: app)
        expand.tap()
        let jumpEnd = app.buttons["ride-report-jump-end"]
        XCTAssertTrue(jumpEnd.waitForExistence(timeout: 5))
        jumpEnd.tap()
        let footer = element(app, "ride-report-end")
        XCTAssertTrue(footer.waitForExistence(timeout: 8))
        XCTAssertTrue(onScreen(footer, in: app))
        app.scrollViews["ride-report-scroll"].swipeDown()
        scrollToFooter(app, maxSwipes: 12)
        capture(app, "Report-footer-with-all-groups-expanded")
    }
    func testFocusedReportChartNavigation() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideReportScrollQA", "-nd_panel_appearance", "light"]
        app.launch()
        let reports = app.buttons["ride-home-reports"]
        XCTAssertTrue(reports.waitForExistence(timeout: 15))
        reports.tap()
        let row = element(app, "ride-report-history-row")
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        row.tap()
        let scroll = app.scrollViews["ride-report-scroll"]
        XCTAssertTrue(scroll.waitForExistence(timeout: 12))
        XCTAssertTrue(byLabel(app, "GPS 车速").exists, "A longer-lived measured source should be used in the summary.")
        capture(app, "Report-overview-source-coverage")
        let group = app.buttons["ride-report-group-cells"]
        for _ in 0..<20 {
            if visible(group, in: app) { break }
            scroll.swipeUp(velocity: .fast)
        }
        XCTAssertTrue(visible(group, in: app))
        group.tap()
        XCTAssertEqual(group.value as? String, "已展开")
        let picker = element(app, "ride-report-metric-picker-cells")
        for _ in 0..<5 {
            if visible(picker, in: app) { break }
            scroll.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(visible(picker, in: app), app.debugDescription)
        XCTAssertTrue(picker.label.contains("单体 1"), picker.debugDescription)
        let next = app.buttons["下一个指标"]
        XCTAssertTrue(next.exists)
        next.tap()
        XCTAssertTrue(picker.label.contains("单体 2"))
        picker.tap()
        let cell = app.buttons["ride-report-choose-cell21"].firstMatch
        let list = app.collectionViews.firstMatch
        for _ in 0..<12 {
            if visible(cell, in: app) { break }
            if list.exists { list.swipeUp(velocity: .fast) } else { app.swipeUp() }
        }
        XCTAssertTrue(visible(cell, in: app), app.debugDescription)
        cell.tap()
        XCTAssertTrue(picker.label.contains("单体 21"))
        let slider = app.sliders["ride-report-time-slider"].firstMatch
        for _ in 0..<5 {
            if visible(slider, in: app) { break }
            scroll.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(visible(slider, in: app))
        slider.adjust(toNormalizedSliderPosition: 0.1)
        capture(app, "Focused-cell-chart-selected-sample")
        slider.adjust(toNormalizedSliderPosition: 0.4)
        XCTAssertTrue(app.staticTexts["此处无采样"].waitForExistence(timeout: 4))
        capture(app, "Focused-cell-chart-gap")
        // A narrower time window reveals individual samples without changing
        // the raw export or introducing a line across the missing interval.
        let zoom = app.buttons["1 分钟"].firstMatch
        if !visible(zoom, in: app) { scroll.swipeDown(velocity: .slow) }
        XCTAssertTrue(visible(zoom, in: app))
        zoom.tap()
        XCTAssertTrue(app.staticTexts["此处无采样"].exists)
        capture(app, "Focused-cell-zoom-1minute")
        scrollToFooter(app, maxSwipes: 24)
    }

    func testExportReportShareSheet() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideReportScrollQA", "-nd_panel_appearance", "light"]
        app.launch()
        let reports = app.buttons["ride-home-reports"]
        XCTAssertTrue(reports.waitForExistence(timeout: 15))
        reports.tap()
        let row = element(app, "ride-report-history-row")
        XCTAssertTrue(row.waitForExistence(timeout: 12))
        row.tap()
        let export = app.buttons["ride-report-export"]
        XCTAssertTrue(export.waitForExistence(timeout: 12))
        export.tap()
        let shareFile = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "RideMonitor-")).firstMatch
        XCTAssertTrue(shareFile.waitForExistence(timeout: 15), app.debugDescription)
        capture(app, "Share-ride-record")
    }
    func testAutomaticRideEndsOnlyWhenIgnitionOff() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideAutoEndQA", "-nd_panel_appearance", "light"]
        app.launch()
        let toggle = app.buttons["ride-home-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15))
        let started = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "结束检测"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 15), .completed)
        capture(app, "Ride-auto-end-recording")
        // Remains active during stationary, powered-on period; then finishes on real-shaped power-off frames.
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "开始录制"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 25), .completed)
        app.buttons["ride-home-reports"].tap()
        let history = element(app, "ride-report-history-row")
        XCTAssertTrue(history.waitForExistence(timeout: 10))
        capture(app, "Ride-auto-end-history")
        history.tap()
        XCTAssertTrue(app.scrollViews["ride-report-scroll"].waitForExistence(timeout: 10))
    }

    func testProximityColdRelaunchUsesPersistedCalibration() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        func openCalibration() {
            let settings = app.buttons["home-floating-settings"]
            XCTAssertTrue(settings.waitForExistence(timeout: 15))
            settings.tap()
            let ble = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "九号车辆蓝牙")).firstMatch
            XCTAssertTrue(ble.waitForExistence(timeout: 10))
            ble.tap()
            let calibration = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "车头一米信号校准")).firstMatch
            XCTAssertTrue(calibration.waitForExistence(timeout: 10))
            calibration.tap()
            XCTAssertTrue(app.navigationBars["无感连接校准"].waitForExistence(timeout: 10))
        }
        app.launchArguments = ["-rideProximityColdQA", "-nd_panel_appearance", "light"]
        app.launch()
        openCalibration()
        XCTAssertTrue(app.staticTexts["-60 dBm"].exists)
        app.terminate()
        app.launchArguments = ["-rideProximityColdQA", "-qaFeedProbe", "-nd_panel_appearance", "light"]
        app.launch()
        openCalibration()
        XCTAssertTrue(app.staticTexts["-60 dBm"].exists)
        let result = app.staticTexts["信号达到校准条件，正在连接"]
        XCTAssertTrue(result.waitForExistence(timeout: 20), app.debugDescription)
        capture(app, "Cold-relaunch-probe-promotion")
    }

    func testProximityCalibrationScreenReachable() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideProximityQA", "-nd_panel_appearance", "light"]
        app.launch()
        let settings = app.buttons["home-floating-settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 15))
        settings.tap()
        let ble = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "九号车辆蓝牙")).firstMatch
        XCTAssertTrue(ble.waitForExistence(timeout: 10))
        ble.tap()
        XCTAssertTrue(app.navigationBars["九号蓝牙连接"].waitForExistence(timeout: 10))
        let calibration = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "车头一米信号校准")).firstMatch
        XCTAssertTrue(calibration.waitForExistence(timeout: 10))
        calibration.tap()
        XCTAssertTrue(app.navigationBars["无感连接校准"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["站在车头前约 1 米"].exists)
        let button = app.buttons["proximity-calibrate"]
        XCTAssertTrue(button.exists)
        XCTAssertFalse(button.isEnabled, "Must not start calibration without the real authenticated vehicle.")
        capture(app, "Proximity-calibration-no-connected-vehicle")
    }

    func testAutomaticRideRecordingFromVehicleMotion() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-rideAutoQA", "-nd_panel_appearance", "light"]
        app.launch()
        let toggle = app.buttons["ride-home-toggle"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15))
        let started = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "结束检测"), object: toggle)
        XCTAssertEqual(XCTWaiter.wait(for: [started], timeout: 20), .completed)
        capture(app, "Automatic-recording")
        toggle.tap()
        let confirm = app.buttons["ride-home-confirm-finish"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 8))
        confirm.tap()
        XCTAssertTrue(app.scrollViews["ride-report-scroll"].waitForExistence(timeout: 12))
        app.buttons["关闭"].tap()
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        // Vehicle continues sending moving frames after explicit finish.
        let unexpected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "结束检测"), object: toggle)
        unexpected.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [unexpected], timeout: 3), .completed)
        XCTAssertEqual(toggle.label, "开始录制")
        app.buttons["ride-home-reports"].tap()
        XCTAssertTrue(app.switches["移动时自动录制"].waitForExistence(timeout: 10))
        capture(app, "Automatic-recording-setting")
    }

    func testIconButtonsAndLeftFinishConfirmation() {
        continueAfterFailure = false
        let app = XCUIApplication(bundleIdentifier: bundle)
        app.launchArguments = ["-ridePopupQA", "-nd_panel_appearance", "light"]
        app.launch()
        let toggle = app.buttons["ride-home-toggle"]
        let report = app.buttons["ride-home-reports"]
        let stream = app.buttons["home-floating-stream"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 15))
        XCTAssertTrue(report.exists && stream.exists)
        XCTAssertLessThan(toggle.frame.midX, stream.frame.midX)
        XCTAssertLessThan(stream.frame.midX, report.frame.midX)
        XCTAssertEqual(toggle.label, "结束检测")
        toggle.tap()
        capture(app, "Finish-after-tap")
        let confirmByID = app.buttons["ride-home-confirm-finish"]
        let confirm = confirmByID.exists ? confirmByID : app.buttons["结束并查看报告"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertLessThan(confirm.frame.midX, stream.frame.midX)
        XCTAssertLessThan(confirm.frame.maxY, toggle.frame.minY)
        capture(app, "Left-finish-confirmation")
        XCTAssertFalse(app.buttons["取消"].exists)
        toggle.tap()
        XCTAssertFalse(confirm.exists)
        XCTAssertEqual(toggle.label, "结束检测")
        toggle.tap()
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.scrollViews["ride-report-scroll"].waitForExistence(timeout: 12))
    }
}
