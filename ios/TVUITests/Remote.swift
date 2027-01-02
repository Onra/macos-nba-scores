import XCTest

/// Drives the Apple TV app with the remote from the command line and takes screenshots.
/// `tvui.sh` runs it: the launch arguments, the steps and the folder of the screenshots come in the environment.
///
/// Steps, separated by ";":
///   shot:name                     a screenshot, saved as name.png
///   up, down, left, right         the remote's ring; "down:4" presses four times
///   select                        its centre
///   menu                          its back button
///   play                          its play button
///   to:down:Pelicans              presses that way until the remote is on something whose label has the word
///   type:text                     typed on the keyboard on screen
///   dump:name                     what is on screen, as the accessibility tree, saved as name.txt
///   wait:seconds
final class Remote: XCTestCase {
    @MainActor func testRemote() throws {
        let environment = ProcessInfo.processInfo.environment
        let out = URL(fileURLWithPath: environment["UI_OUT"] ?? NSTemporaryDirectory())
        let app = XCUIApplication()
        app.launchArguments = (environment["UI_ARGS"] ?? "").split(separator: " ").map(String.init)
        app.launch()
        sleep(UInt32(environment["UI_WAIT"] ?? "") ?? 6)

        let remote = XCUIRemote.shared
        let buttons: [String: XCUIRemote.Button] = ["up": .up, "down": .down, "left": .left, "right": .right,
                                                    "select": .select, "menu": .menu, "play": .playPause]
        for step in (environment["UI_STEPS"] ?? "shot:screen").split(separator: ";") {
            let parts = step.split(separator: ":", maxSplits: 1).map(String.init)
            let argument = parts.count > 1 ? parts[1] : ""
            switch parts[0] {
            case "shot":
                try XCUIScreen.main.screenshot().pngRepresentation.write(to: out.appendingPathComponent("\(argument).png"))
            case "dump":
                try app.debugDescription.write(to: out.appendingPathComponent("\(argument).txt"), atomically: true, encoding: .utf8)
            case "type":
                app.typeText(argument)
                sleep(2)
            case "to":
                let target = argument.split(separator: ":", maxSplits: 1).map(String.init)
                guard target.count == 2, let button = buttons[target[0]] else { XCTFail("Unknown step \(step)"); continue }
                let focused = app.descendants(matching: .any).matching(NSPredicate(format: "hasFocus == true"))
                var found = false
                for _ in 0..<40 {
                    if focused.firstMatch.exists, focused.firstMatch.label.localizedCaseInsensitiveContains(target[1]) { found = true; break }
                    remote.press(button)
                    usleep(400_000)
                }
                XCTAssertTrue(found, "The remote never reached \(target[1])")
            case "wait":
                sleep(UInt32(argument) ?? 1)
            default:
                guard let button = buttons[parts[0]] else { XCTFail("Unknown step \(step)"); continue }
                for _ in 0..<(Int(argument) ?? 1) {
                    remote.press(button)
                    usleep(450_000)
                }
                if parts[0] == "select" || parts[0] == "menu" { sleep(2) }
            }
        }
    }
}
