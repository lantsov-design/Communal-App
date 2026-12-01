import AppKit
import SwiftUI
import CommunalCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        guard let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
              let icon = NSImage(contentsOf: iconURL) else { return }
        NSApp.applicationIconImage = icon
    }
}

@main
struct CommunalCalculationsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            MainWindow()
                .environmentObject(model)
                .frame(minWidth: 1050, minHeight: 680)
        }
        .windowStyle(.titleBar)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("О приложении Коммунальные расчёты") {
                    var options: [NSApplication.AboutPanelOptionKey: Any] = [
                        .version: "v2.0.1b",
                        .credits: NSAttributedString(
                            string: "Автор: Александр Ланцов\nРазработка: AI assistant using Copilot SDK in VS Code\nЛицензия: MIT\n© 2026 Александр Ланцов"
                        )
                    ]
                    if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
                       let icon = NSImage(contentsOf: iconURL) {
                        options[.applicationIcon] = icon
                        NSApp.applicationIconImage = icon
                    }
                    NSApp.orderFrontStandardAboutPanel(options: options)
                }
            }
        }
    }
}
