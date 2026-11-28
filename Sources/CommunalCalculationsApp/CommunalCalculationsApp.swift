import AppKit
import SwiftUI
import CommunalCore

@main
struct CommunalCalculationsApp: App {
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
                    NSApp.orderFrontStandardAboutPanel(options: [
                        NSApplication.AboutPanelOptionKey.credits: NSAttributedString(
                            string: "Версия 2.0.1\nАвтор: Александр Ланцов\nРазработка: AI assistant using Copilot SDK in VS Code\nЛицензия: MIT\n© 2026 Александр Ланцов"
                        )
                    ])
                }
            }
        }
    }
}
