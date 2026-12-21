// Presses the buttons a player would press: opens the seed app and the GMHealth demo in the simulator and allows everything on
// Apple's permission screens. The demo's own self-test does the checking.
import XCTest

final class StoreTests: XCTestCase {
    /// The permission screen is drawn by another process. It may have several pages (saving, reading): on each, choose everything,
    /// then press the button that goes on. True when it was there and has gone.
    func allow(_ app: XCUIApplication, seconds: Double) -> Bool {
        let sheet = XCUIApplication(bundleIdentifier: "com.apple.HealthPrivacyService")
        let end = Date().addingTimeInterval(seconds)
        var pressed = 0, page = 0
        while Date() < end {
            RunLoop.current.run(until: Date().addingTimeInterval(0.7))
            guard sheet.navigationBars.firstMatch.exists else { // sheet.state is no help: it says "not running"
                if pressed > 0 { return true }
                continue
            }
            func press(_ e: XCUIElement) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() } // isHittable is false for all of this sheet
            let all = sheet.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Select All' OR label BEGINSWITH 'Turn On All'")).firstMatch
            if all.exists {
                press(all); RunLoop.current.run(until: Date().addingTimeInterval(1))
                page += 1; print("PRESSED all, page \(page)")
                let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot()); shot.name = "permission_\(page)"; shot.lifetime = .keepAlways; add(shot)
                continue
            }
            // Newer iOS versions ask on a page of its own how much: nothing goes on before one is chosen
            let much = sheet.staticTexts["All Recorded Data and Future Data"].firstMatch
            if much.exists, sheet.buttons["Allow"].firstMatch.exists, !sheet.buttons["Allow"].firstMatch.isEnabled {
                press(much); print("PRESSED all recorded data"); continue
            }
            // "Allow" is a button in a bar, or a row of text at the end of the list (rows off the screen claim to be at 142)
            var done = false
            for name in ["Allow", "Next", "Continue", "Done"] where !done {
                let button = sheet.buttons[name].firstMatch, text = sheet.staticTexts[name].firstMatch
                let e = button.exists ? button : text
                if e.exists && e.isEnabled && e.frame.midY < 860 && e.frame.midY > 200 { press(e); pressed += 1; done = true; print("PRESSED \(name)") }
            }
            if !done { sheet.swipeUp() }
        }
        print("SCREEN \(sheet.debugDescription.suffix(5000))")
        return false
    }

    func testStore() {
        continueAfterFailure = true
        let seed = XCUIApplication(bundleIdentifier: "com.kaguva.gmhealthseed")
        seed.launch()
        print("SEED ALLOWED \(allow(seed, seconds: 70))")
        let state = seed.staticTexts["state"]
        for _ in 0..<40 where !(state.label.contains("OK") || state.label.contains("FAILED")) { RunLoop.current.run(until: Date().addingTimeInterval(0.5)) }
        print(state.label)
        XCTAssertTrue(state.label.contains("SEED OK"))
        let game = XCUIApplication(bundleIdentifier: "com.kaguva.gmhealth")
        game.launch()
        let allowed = allow(game, seconds: 150)
        print("GAME ALLOWED \(allowed)")
        XCTAssertTrue(allowed)
        RunLoop.current.run(until: Date().addingTimeInterval(45)) // the self-test goes on; run_simulator.sh reads its log
    }
}
