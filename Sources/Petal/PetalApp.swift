import SwiftUI

@main
struct PetalApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    private let model = AppModel.shared

    init() {
        if let path = ProcessInfo.processInfo.environment["PETAL_SCAN"] {
            CommandLineScan.run(path)
        }
    }

    var body: some Scene {
        Window("Petal", id: "main") {
            ContentView(model: model)
        }
        .defaultSize(width: 1240, height: 800)
        .commands { PetalCommands(model: model) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        switch ProcessInfo.processInfo.environment["PETAL_APPEARANCE"] {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct PetalCommands: Commands {
    let model: AppModel

    var body: some Commands {
        let session = model.selectedSession
        CommandGroup(replacing: .appInfo) {
            Button("About Petal") {
                let credits = NSAttributedString(
                    string: "See what's filling your disk.\nFree and open source under the MIT license.",
                    attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.secondaryLabelColor])
                NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
            }
        }
        CommandGroup(replacing: .newItem) {
            Button("Scan Folder…") { model.chooseFolder() }
                .keyboardShortcut("o")
        }
        CommandMenu("Go") {
            Button("Back") { session?.goBack() }
                .keyboardShortcut("[")
                .disabled(!(session?.canGoBack ?? false))
            Button("Forward") { session?.goForward() }
                .keyboardShortcut("]")
                .disabled(!(session?.canGoForward ?? false))
            Button("Enclosing Folder") { session?.goUp() }
                .keyboardShortcut(.upArrow, modifiers: .command)
                .disabled(!(session?.canGoUp ?? false))
            Button("Open Selected Folder") {
                if let node = session?.selectedNodes.first { session?.open(node) }
            }
            .keyboardShortcut(.downArrow, modifiers: .command)
            .disabled(!(session?.selectedNodes.first?.isFolder ?? false))
            Divider()
            Button(session?.root == nil ? "Scan" : "Scan Again") { session?.scan() }
                .keyboardShortcut("r")
                .disabled(session == nil || session?.state == .scanning)
            Button("Stop Scanning") { session?.cancel() }
                .keyboardShortcut(".")
                .disabled(session?.state != .scanning)
        }
        CommandGroup(after: .pasteboard) {
            Divider()
            Button("Add to Collector") {
                if let session { session.collect(session.selectedNodes) }
            }
            .keyboardShortcut("k")
            .disabled(session?.selectedNodes.isEmpty ?? true)
        }
        CommandGroup(replacing: .help) {
            Link("Petal on GitHub", destination: URL(string: "https://github.com/Imposter/petal")!)
            Link("Report an Issue", destination: URL(string: "https://github.com/Imposter/petal/issues")!)
        }
    }
}

/// `PETAL_SCAN=<path> Petal` scans a folder, prints what it found and quits. Handy for checking the scanner
/// against `du` and timing it.
enum CommandLineScan {
    static func run(_ path: String) -> Never {
        let location = Location(url: URL(fileURLWithPath: path), name: path, kind: path == "/" ? .volume : .folder)
        let started = Date()
        let root = Scanner(path: path, options: .for(location)).run()
        let elapsed = Date().timeIntervalSince(started)
        print("Scanned \(path) in \(Format.duration(elapsed))")
        print("  \(root.size) bytes (\(Format.bytes(root.size))), \(Format.count(root.items)) files")
        for child in root.children.prefix(15) {
            print("  \(Format.bytes(child.size).padding(toLength: 10, withPad: " ", startingAt: 0)) \(child.name)\(child.unreadable ? " (unreadable)" : "")")
        }
        exit(0)
    }
}
