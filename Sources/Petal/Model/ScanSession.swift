import AppKit
import Observation

/// Everything about one location: its scan, where you are in it, and what you've collected to delete.
@Observable
@MainActor
final class ScanSession {
    enum State: Equatable {
        case idle
        case scanning
        case done
        case failed(String)
    }

    let location: Location
    var capacity: Capacity?
    private(set) var state: State = .idle
    private(set) var progress = ScanProgress.Snapshot()
    private(set) var scanStarted: Date?
    private(set) var scanDuration: TimeInterval = 0

    private(set) var root: Node?
    /// The folder at the center of the map.
    private(set) var current: Node?
    private(set) var history: [Node] = []
    private(set) var future: [Node] = []
    /// Bumped whenever the tree changes, so views that cache layouts redraw.
    private(set) var version = 0

    /// Under the pointer, on the map or in the list.
    var hovered: Node?
    var selection: Set<ObjectIdentifier> = []
    var collected: [Node] = []
    var previewURL: URL?
    var lastMessage: String?

    @ObservationIgnored private var scanner: Scanner?

    var id: String { location.id }

    init(location: Location, capacity: Capacity? = nil) {
        self.location = location
        self.capacity = capacity
    }

    var displayName: String { location.name }

    /// The name to show for a node: the location's name for the root.
    func name(of node: Node) -> String {
        node.isRoot ? displayName : node.name
    }

    // MARK: Scanning

    func scan() {
        guard state != .scanning else { return }
        state = .scanning
        progress = .init()
        scanStarted = Date()
        collected = []
        selection = []
        hovered = nil
        let path = location.url.resolvingSymlinksInPath().path
        let scanner = Scanner(path: path, options: .for(location))
        self.scanner = scanner

        Task { [weak self] in
            while let self, self.state == .scanning, self.scanner === scanner {
                self.progress = scanner.progress.snapshot
                try? await Task.sleep(for: .milliseconds(80))
            }
        }

        let thread = Thread { [weak self] in
            let tree = scanner.run()
            Task { @MainActor [weak self] in self?.finish(tree, from: scanner) }
        }
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    func cancel() {
        scanner?.progress.cancel()
    }

    private func finish(_ tree: Node, from scanner: Scanner) {
        guard self.scanner === scanner else { return }
        self.scanner = nil
        progress = scanner.progress.snapshot
        scanDuration = Date().timeIntervalSince(scanStarted ?? Date())
        if scanner.progress.isCancelled {
            state = root == nil ? .idle : .done
            return
        }
        if tree.unreadable && tree.children.isEmpty {
            state = .failed("Petal couldn't read \(location.path).")
            return
        }
        if location.kind == .volume, let fresh = Capacity.of(location.url) {
            capacity = fresh
            let hidden = fresh.used - tree.size
            // Ignore rounding-sized differences.
            if hidden > max(fresh.used / 500, 1_000_000) {
                tree.insertFinalized(Node(name: "Hidden space", kind: .hidden, size: hidden))
            }
        }
        root = tree
        current = tree
        history = []
        future = []
        version += 1
        state = .done
    }

    /// Shows a tree that didn't come from a scan (the demo disk).
    func demoFinish(_ tree: Node) {
        root = tree
        current = tree
        progress = .init(files: tree.items, folders: tree.items / 12, bytes: tree.size)
        scanDuration = 6.4
        version += 1
        state = .done
    }

    /// Frees the scanned tree.
    func forget() {
        cancel()
        scanner = nil
        root = nil
        current = nil
        history = []
        future = []
        collected = []
        selection = []
        hovered = nil
        state = .idle
        version += 1
    }

    // MARK: Navigation

    func open(_ node: Node) {
        guard node.isFolder, node !== current, node.isAlive else { return }
        if let current { history.append(current) }
        future = []
        current = node
        selection = []
        hovered = nil
    }

    func goUp() {
        guard let parent = current?.parent else { return }
        open(parent)
    }

    var canGoBack: Bool { !history.isEmpty }
    var canGoForward: Bool { !future.isEmpty }
    var canGoUp: Bool { current?.parent != nil }

    func goBack() {
        guard let previous = history.popLast() else { return }
        if let current { future.append(current) }
        current = previous
        selection = []
        hovered = nil
    }

    func goForward() {
        guard let next = future.popLast() else { return }
        if let current { history.append(current) }
        current = next
        selection = []
        hovered = nil
    }

    /// The children of the current folder that are selected in the list.
    var selectedNodes: [Node] {
        guard let current, !selection.isEmpty else { return [] }
        return current.children.filter { selection.contains($0.id) }
    }

    // MARK: Actions

    func reveal(_ nodes: [Node]) {
        let urls = nodes.filter { $0.kind != .hidden }.map(\.url)
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    func quickLook(_ node: Node) {
        guard node.kind != .hidden else { return }
        previewURL = node.url
    }

    func copyPaths(_ nodes: [Node]) {
        let paths = nodes.filter { $0.kind != .hidden }.map(\.path)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(paths.joined(separator: "\n"), forType: .string)
    }

    // MARK: Collector

    /// Whether a node can go in the collector: real files and folders, but not the scanned location itself.
    func canCollect(_ node: Node) -> Bool {
        node.kind != .hidden && !node.isRoot && node.isAlive
    }

    func collect(_ nodes: [Node]) {
        for node in nodes where canCollect(node) {
            // Already covered by a folder in the collector.
            if collected.contains(where: { node.isDescendant(of: $0) }) { continue }
            // A folder replaces anything inside it.
            collected.removeAll { $0.isDescendant(of: node) }
            collected.append(node)
        }
    }

    func collect(paths: [String]) -> Bool {
        guard let root else { return false }
        let nodes = paths.compactMap { root.descendant(atPath: $0) }
        collect(nodes)
        return !nodes.isEmpty
    }

    func uncollect(_ node: Node) {
        collected.removeAll { $0 === node }
    }

    var collectedSize: Int64 { collected.reduce(0) { $0 + $1.size } }

    /// Moves everything in the collector to the Trash, or deletes it for good, then takes it out of the map.
    func deleteCollected(permanently: Bool) async {
        let nodes = collected
        guard !nodes.isEmpty else { return }
        let urls = nodes.map(\.url)
        // The demo disk is made up: never touch real files with the same paths.
        let simulate = Demo.isEnabled
        let failures: [(Int, String)] = await Task.detached(priority: .userInitiated) {
            var failed: [(Int, String)] = []
            for (index, url) in urls.enumerated() where !simulate {
                do {
                    if permanently {
                        try FileManager.default.removeItem(at: url)
                    } else {
                        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                    }
                } catch {
                    failed.append((index, error.localizedDescription))
                }
            }
            return failed
        }.value

        let failedIndexes = Set(failures.map(\.0))
        var freed: Int64 = 0
        var removed = 0
        for (index, node) in nodes.enumerated() where !failedIndexes.contains(index) {
            freed += node.size
            removed += 1
            node.detach()
        }
        collected = nodes.enumerated().filter { failedIndexes.contains($0.offset) }.map(\.element)
        repairNavigation()
        version += 1
        if let fresh = Capacity.of(location.url) { capacity = fresh }

        var message = permanently
            ? "Deleted \(Format.items(removed)), freeing \(Format.bytes(freed))."
            : "Moved \(Format.items(removed)) (\(Format.bytes(freed))) to the Trash."
        if let first = failures.first {
            message += " \(failures.count) couldn't be removed: \(first.1)"
        }
        lastMessage = message
        if !permanently && removed > 0 {
            if NSSound(named: "dragToTrash")?.play() != true { NSSound.beep() }
        }
    }

    /// After a deletion: move off anything that's gone.
    private func repairNavigation() {
        if let node = current, !node.isAlive {
            var survivor = node.parent
            while let s = survivor, !s.isAlive { survivor = s.parent }
            current = survivor ?? root
        }
        history.removeAll { !$0.isAlive }
        future.removeAll { !$0.isAlive }
        if let hovered, !hovered.isAlive { self.hovered = nil }
        selection = []
    }
}
