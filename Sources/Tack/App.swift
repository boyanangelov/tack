import AppKit
import SwiftUI

@main
struct TackApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Tack", id: "main") {
            MenuContent()
                .environmentObject(NoteStore.shared)
                .onAppear {
                    appDelegate.openMainWindow = { openWindow(id: "main") }
                }
        }
        .defaultSize(width: 900, height: 620)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Sticky") {
                    AppNavigation.shared.createNote(kind: .text)
                    openWindow(id: "main")
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("New Checklist") {
                    AppNavigation.shared.createNote(kind: .checklist)
                    openWindow(id: "main")
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])

                Button("New Separate Sticky") {
                    AppNavigation.shared.createNote(kind: .text, openInSeparateWindow: true)
                }
                .keyboardShortcut("n", modifiers: [.command, .option])
            }

            CommandGroup(after: .textEditing) {
                Button("Find…") {
                    openWindow(id: "main")
                    AppNavigation.shared.focusSearchTrigger += 1
                }
                .keyboardShortcut("f", modifiers: .command)
            }

            CommandGroup(after: .sidebar) {
                Button("Toggle Sidebar") {
                    openWindow(id: "main")
                    AppNavigation.shared.showSidebar.toggle()
                }
                .keyboardShortcut("s", modifiers: [.command, .option])
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var openMainWindow: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        MainActor.assumeIsolated {
            PinManager.shared.start()
            PasteRouter.install()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if let mainWindow = sender.windows.first(where: { !($0 is NoteWindow) && $0.canBecomeMain }) {
            mainWindow.deminiaturize(nil)
            mainWindow.makeKeyAndOrderFront(nil)
        } else {
            openMainWindow?()
        }
        sender.activate(ignoringOtherApps: true)
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { NoteStore.shared.saveNow() }
    }
}
