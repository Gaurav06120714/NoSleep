import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var menuBarManager: MenuBarManager?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        menuBarManager = MenuBarManager()
        menuBarManager?.setup()
    }

    func applicationWillTerminate(_ notification: Notification) {
        menuBarManager?.teardown()
    }
}
