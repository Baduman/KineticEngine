import SwiftUI
import AppKit

// SPM executable'ı .app bundle olmadığı için macOS onu varsayılan olarak
// bir agent process gibi davranır (pencere ve menü çubuğu görünmez).
// AppDelegate ile aktivasyon policy'sini regular yapıyoruz.
final class KineticAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        // İlk pencereyi öne getir
        if let window = NSApp.windows.first {
            window.makeKeyAndOrderFront(nil)
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct KineticApp: App {
    @NSApplicationDelegateAdaptor(KineticAppDelegate.self) var appDelegate
    @StateObject private var scene = KScene.demoScene()

    var body: some SwiftUI.Scene {
        WindowGroup("KINETIC Cine-Engine") {
            EditorView()
                .environmentObject(scene)
                .frame(minWidth: 1100, minHeight: 700)
        }
        .windowStyle(.titleBar)
        .commands {
            FileCommands(scene: scene)
        }
    }
}
