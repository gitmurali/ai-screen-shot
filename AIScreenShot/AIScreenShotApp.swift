import SwiftUI

@main
struct AIScreenShotApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Settings window opened via ⌘, or menu
        Settings {
            SettingsView()
                .environmentObject(appDelegate.settingsStore)
        }
    }
}
