import XCTest

/// Drives the app from the command line and takes screenshots, to see a screen that needs a finger to reach.
/// `ui.sh` runs it: the launch arguments, the steps and the folder of the screenshots come in the environment.
///
/// Steps, separated by ";":
///   shot:name            a screenshot, saved as name.png
///   screen:name          a screenshot of the whole screen, the way the device is held
///   tap:label            a tap on the button, the tab or the text of that label
///   search               a tap on the search field
///   type:text            typed in the field that has the focus
///   swipeUp, swipeDown, swipeLeft, swipeRight   on the middle of the screen
///   drag:x1,y1,x2,y2     a slow drag between two points, in fractions of the screen
///   press:x,y            a tap at a point, in fractions of the screen
///   double:x,y           two taps at a point
///   dump:name            what is on screen, as the accessibility tree, saved as name.txt
///   turn:landscape       the device on its side (or portrait): an iPad's other layout
///   back                 the back button
///   wait:seconds
final class Walkthrough: XCTestCase {
    @MainActor func testWalkthrough() throws {
        let environment = ProcessInfo.processInfo.environment
        let out = URL(fileURLWithPath: environment["UI_OUT"] ?? NSTemporaryDirectory())
        let app = XCUIApplication()
        app.launchArguments = (environment["UI_ARGS"] ?? "").split(separator: " ").map(String.init)
        app.launch()
        sleep(4)

        let window = app.windows.firstMatch
        func point(_ x: Double, _ y: Double) -> XCUICoordinate {
            window.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        }
        for step in (environment["UI_STEPS"] ?? "shot:screen").split(separator: ";") {
            let parts = step.split(separator: ":", maxSplits: 1).map(String.init)
            let argument = parts.count > 1 ? parts[1] : ""
            switch parts[0] {
            case "shot":
                // The app's own picture: on the open iPhone Duo the main screen is the cover's, which is dark.
                try app.screenshot().pngRepresentation.write(to: out.appendingPathComponent("\(argument).png"))
            case "screen":
                try XCUIScreen.main.screenshot().pngRepresentation.write(to: out.appendingPathComponent("\(argument).png"))
            case "tap":
                let found = [app.buttons[argument], app.links[argument], app.staticTexts[argument], app.searchFields[argument],
                             app.textFields[argument], app.otherElements[argument]]
                    .first { $0.firstMatch.waitForExistence(timeout: 2) }
                XCTAssertNotNil(found, "Nothing to tap named \(argument)")
                found?.firstMatch.tap()
                sleep(2)
            case "dump":
                try app.debugDescription.write(to: out.appendingPathComponent("\(argument).txt"), atomically: true, encoding: .utf8)
            case "search":
                XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 3), "No search field")
                app.searchFields.firstMatch.tap()
                sleep(1)
            case "type":
                app.typeText(argument)
                sleep(2)
            case "swipeUp": point(0.5, 0.7).press(forDuration: 0.05, thenDragTo: point(0.5, 0.25)); sleep(1)
            case "swipeDown": point(0.5, 0.35).press(forDuration: 0.05, thenDragTo: point(0.5, 0.8)); sleep(1)
            case "swipeLeft": point(0.85, 0.6).press(forDuration: 0.05, thenDragTo: point(0.15, 0.6)); sleep(2)
            case "swipeRight": point(0.15, 0.6).press(forDuration: 0.05, thenDragTo: point(0.85, 0.6)); sleep(2)
            case "drag":
                let n = argument.split(separator: ",").compactMap { Double($0) }
                guard n.count == 4 else { continue }
                point(n[0], n[1]).press(forDuration: 0.6, thenDragTo: point(n[2], n[3]), withVelocity: .slow, thenHoldForDuration: 1.5)
            case "press":
                let n = argument.split(separator: ",").compactMap { Double($0) }
                guard n.count == 2 else { continue }
                point(n[0], n[1]).tap()
                sleep(2)
            case "double":
                let n = argument.split(separator: ",").compactMap { Double($0) }
                guard n.count == 2 else { continue }
                point(n[0], n[1]).doubleTap()
                sleep(2)
            case "turn":
                XCUIDevice.shared.orientation = argument == "portrait" ? .portrait : .landscapeLeft
                sleep(3)
            case "back":
                app.navigationBars.buttons.firstMatch.tap()
                sleep(1)
            case "wait":
                sleep(UInt32(argument) ?? 1)
            default:
                XCTFail("Unknown step \(step)")
            }
        }
    }
}
