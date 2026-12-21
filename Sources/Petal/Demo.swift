import Foundation

/// A made-up disk for README screenshots, so they never show anything from a real Mac.
/// Run with `PETAL_DEMO=1` (and `PETAL_APPEARANCE=dark` or `light`).
@MainActor
enum Demo {
    static let isEnabled = ProcessInfo.processInfo.environment["PETAL_DEMO"] == "1"

    static let location = Location(url: URL(fileURLWithPath: "/"), name: "Macintosh HD", kind: .volume)
    static let total: Int64 = 994_662_584_320
    /// Free space chosen so the made-up tree leaves a believable 28 GB of hidden space.
    static let capacity: Capacity = {
        let used = scannedSize + 28_400_000_000
        return Capacity(total: total, available: total - used, availableForImportantUsage: total - used + 31_700_000_000)
    }()
    private static let scannedSize: Int64 = {
        let tree = files(seed: 0x5EED_F00D)
        return tree.size
    }()
    static var volume: Volume { Volume(location: location, capacity: capacity, isInternal: true, isEjectable: false) }

    static func session() -> ScanSession {
        let session = ScanSession(location: location, capacity: capacity)
        let tree = files(seed: 0x5EED_F00D)
        let hidden = capacity.used - tree.size
        if hidden > 0 { tree.insertFinalized(Node(name: "Hidden space", kind: .hidden, size: hidden)) }
        session.loadDemo(tree)
        // PETAL_DEMO_PATH=Users/alex opens a folder inside the demo disk.
        if let path = ProcessInfo.processInfo.environment["PETAL_DEMO_PATH"],
           let folder = tree.descendant(atPath: "/" + path) {
            session.open(folder)
        }
        // PETAL_DEMO_COLLECT=Users/alex/Downloads,… puts items in the collector.
        if let paths = ProcessInfo.processInfo.environment["PETAL_DEMO_COLLECT"] {
            _ = session.collect(paths: paths.split(separator: ",").map { "/" + $0 })
        }
        return session
    }

    /// The made-up tree, the same every time for a given seed.
    private static func files(seed: UInt64) -> Node {
        random = Random(state: seed)
        return tree()
    }

    private static let gb: Int64 = 1_000_000_000
    private static let mb: Int64 = 1_000_000

    private struct Random {
        var state: UInt64
        mutating func next() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) / Double(1 << 53)
        }
        mutating func size(_ low: Int64, _ high: Int64) -> Int64 {
            Int64(Double(low) + (Double(high - low) * pow(next(), 2.2)))
        }
    }

    private static var random = Random(state: 0x5EED_F00D)

    private static func file(_ name: String, _ size: Int64) -> Node { Node(name: name, kind: .file, size: size) }

    private static func folder(_ name: String, _ children: [Node]) -> Node {
        let node = Node(name: name, kind: .folder)
        for child in children { child.parent = node }
        node.children = children
        return node
    }

    /// A folder of `count` files named after `pattern`, between `low` and `high` bytes.
    private static func files(_ pattern: String, _ count: Int, _ low: Int64, _ high: Int64) -> [Node] {
        (1...count).map { i in file(String(format: pattern, i), random.size(low, high)) }
    }

    private static func tree() -> Node {
        let library = folder("Library", [
            folder("Containers", [
                folder("com.apple.mail", files("Message %04d.emlx", 60, 20_000, 40 * mb)),
                folder("com.example.Notes", files("Attachment %03d.heic", 30, 2 * mb, 30 * mb)),
                folder("com.apple.Safari", files("Cache %03d.db", 12, 4 * mb, 300 * mb)),
            ]),
            folder("Caches", [
                folder("com.apple.Music", files("Artwork %04d.jpg", 80, 200_000, 4 * mb)),
                folder("com.example.Browser", [
                    folder("Cache_Data", files("f_%06d", 120, 30_000, 30 * mb)),
                    folder("Code Cache", files("js_%04d", 40, 1 * mb, 20 * mb)),
                ]),
                folder("Homebrew", files("downloads-%02d.tar.gz", 18, 20 * mb, 900 * mb)),
            ]),
            folder("Developer", [
                folder("Xcode", [
                    folder("DerivedData", [
                        folder("Sketchbook-abcdef", files("Build %02d.o", 40, 10 * mb, 400 * mb)),
                        folder("Orbit-ghijkl", files("Index %02d.db", 24, 20 * mb, 600 * mb)),
                    ]),
                    folder("iOS DeviceSupport", files("iPhone %d (Build)", 5, 2 * gb, 6 * gb)),
                    folder("Archives", files("Release %02d.xcarchive", 9, 80 * mb, 700 * mb)),
                ]),
                folder("CoreSimulator", [
                    folder("Devices", (1...6).map { i in
                        folder("Simulator \(i)", files("data-%02d.img", 8, 100 * mb, 1500 * mb))
                    }),
                    folder("Caches", files("dyld-%02d", 6, 300 * mb, 1200 * mb)),
                ]),
            ]),
            folder("Application Support", [
                folder("MobileSync", [folder("Backup", files("iPhone Backup %d", 3, 8 * gb, 22 * gb))]),
                folder("Steam", [folder("steamapps", files("Game %d.pak", 5, 4 * gb, 18 * gb))]),
                folder("Code", files("state-%02d.vscdb", 14, 1 * mb, 200 * mb)),
                folder("Slack", files("IndexedDB-%02d", 10, 5 * mb, 400 * mb)),
            ]),
            folder("Mobile Documents", [
                folder("iCloud Drive", files("Shared %02d.pdf", 30, 1 * mb, 80 * mb)),
            ]),
            folder("Messages", [folder("Attachments", files("IMG_%04d.HEIC", 120, 1 * mb, 12 * mb))]),
        ])

        let home = folder("alex", [
            library,
            folder("Movies", [
                folder("Final Cut Projects.fcpbundle", files("Render %03d.mov", 30, 200 * mb, 3 * gb)),
                file("Holiday 2026.mov", 14 * gb),
                file("Drone Footage.mp4", 7 * gb),
                file("Screen Recording.mov", 2 * gb),
            ]),
            folder("Pictures", [
                folder("Photos Library.photoslibrary", [
                    folder("originals", (0...9).map { i in
                        folder(String(format: "%X", i), files("IMG_%05d.HEIC", 60, 2 * mb, 40 * mb))
                    }),
                    folder("resources", files("derivative-%04d.jpg", 80, 100_000, 3 * mb)),
                    folder("database", files("Photos-%d.sqlite", 4, 50 * mb, 800 * mb)),
                ]),
                folder("Wallpapers", files("Wallpaper %02d.png", 24, 4 * mb, 40 * mb)),
            ]),
            folder("Music", [folder("Music", [folder("Media.localized", files("Track %04d.m4a", 200, 3 * mb, 12 * mb))])]),
            folder("Documents", [
                folder("Projects", [
                    folder("orbit", [
                        folder("node_modules", files("package-%03d", 90, 200_000, 60 * mb)),
                        folder(".git", files("pack-%02d.pack", 6, 10 * mb, 400 * mb)),
                        folder("Sources", files("File%03d.swift", 50, 2_000, 80_000)),
                    ]),
                    folder("sketchbook", files("Design %02d.sketch", 16, 20 * mb, 300 * mb)),
                    folder("vm-images", [file("Linux.utm", 24 * gb), file("Windows 11.pvm", 64 * gb)]),
                ]),
                folder("Taxes", files("Return %d.pdf", 8, 200_000, 6 * mb)),
                folder("Scans", files("Scan %03d.pdf", 40, 500_000, 20 * mb)),
            ]),
            folder("Downloads", [
                file("macOS Installer.dmg", 15 * gb),
                file("Xcode.xip", 9 * gb),
                file("Dataset.zip", 4 * gb),
                folder("Archive", files("download-%03d.zip", 40, 1 * mb, 600 * mb)),
            ] + files("Invoice %03d.pdf", 20, 100_000, 2 * mb)),
            folder("Desktop", files("Screenshot %03d.png", 40, 500_000, 8 * mb)),
        ])

        let applications = folder("Applications", [
            folder("Xcode.app", files("Contents %d", 6, 1 * gb, 4 * gb)),
            folder("Final Cut Pro.app", files("Contents %d", 3, 1 * gb, 2 * gb)),
            folder("Logic Pro.app", files("Contents %d", 3, 600 * mb, 1500 * mb)),
            folder("Pixelmator Pro.app", files("Contents %d", 2, 200 * mb, 500 * mb)),
            folder("Microsoft Word.app", files("Contents %d", 3, 300 * mb, 800 * mb)),
            folder("Docker.app", files("Contents %d", 2, 400 * mb, 900 * mb)),
            folder("Slack.app", files("Contents %d", 2, 100 * mb, 300 * mb)),
            folder("Visual Studio Code.app", files("Contents %d", 2, 100 * mb, 300 * mb)),
        ] + (1...30).map { i in folder("Utility \(i).app", files("Contents %d", 2, 5 * mb, 80 * mb)) })

        let root = folder("/", [
            folder("Users", [home, folder("Shared", files("Shared %02d", 10, 1 * mb, 300 * mb))]),
            applications,
            folder("System", [
                folder("Library", [
                    folder("Frameworks", files("Framework %03d.framework", 120, 1 * mb, 200 * mb)),
                    folder("PrivateFrameworks", files("Private %03d.framework", 200, 500_000, 90 * mb)),
                    folder("Assets", files("Asset %02d", 20, 50 * mb, 900 * mb)),
                ]),
                folder("Applications", files("System App %02d.app", 30, 10 * mb, 300 * mb)),
                folder("Volumes", [folder("VM", files("swapfile%d", 3, 1 * gb, 2 * gb))]),
            ]),
            folder("Library", [
                folder("Application Support", files("Support %02d", 20, 10 * mb, 900 * mb)),
                folder("Developer", [folder("CommandLineTools", files("SDK %d", 4, 600 * mb, 2 * gb))]),
                folder("Audio", files("Sound Library %02d", 12, 200 * mb, 3 * gb)),
            ]),
            folder("opt", [folder("homebrew", files("Cellar %03d", 60, 2 * mb, 300 * mb))]),
            folder("private", [folder("var", files("db %02d", 20, 1 * mb, 400 * mb))]),
            folder("usr", files("bin %02d", 20, 1 * mb, 80 * mb)),
        ])
        root.finalize()
        return root
    }
}

extension ScanSession {
    /// Shows a ready-made tree, as if it had just been scanned.
    func loadDemo(_ tree: Node) {
        demoFinish(tree)
    }
}
