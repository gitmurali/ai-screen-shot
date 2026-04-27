import AppKit
import Foundation

class DesktopIconsManager {
    static let shared = DesktopIconsManager()
    private init() {}

    private var iconsHidden = false

    func toggle() {
        iconsHidden ? show() : hide()
    }

    func hide() {
        setDesktopIcons(visible: false)
        iconsHidden = true
    }

    func show() {
        setDesktopIcons(visible: true)
        iconsHidden = false
    }

    var areIconsHidden: Bool { iconsHidden }

    private func setDesktopIcons(visible: Bool) {
        let defaults = UserDefaults(suiteName: "com.apple.finder")
        defaults?.set(!visible, forKey: "CreateDesktop")
        defaults?.synchronize()
        restartFinder()
    }

    private func restartFinder() {
        let script = """
        tell application "Finder" to quit
        delay 1
        activate application "Finder"
        """
        if let appleScript = NSAppleScript(source: script) {
            var error: NSDictionary?
            appleScript.executeAndReturnError(&error)
        }
    }
}
