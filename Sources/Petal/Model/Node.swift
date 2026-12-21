import Foundation

/// One file or folder in a scanned tree.
///
/// A full disk holds millions of these, so they stay small: a name rather than a path, an unowned parent
/// (the root owns the whole tree through `children`), and no per-node observation. Views learn about changes
/// through their session's `version`.
final class Node: Identifiable {
    enum Kind: UInt8 {
        case file
        case folder
        /// Space Petal couldn't attribute to any file it could read: system data, snapshots, other users' files.
        case hidden
    }

    /// The file name; for the root of a scan, its full path.
    let name: String
    let kind: Kind
    unowned(unsafe) var parent: Node?
    /// Largest first, once the scan finishes.
    var children: [Node] = []
    /// Bytes allocated on disk: for a folder, everything inside it.
    var size: Int64
    /// Files inside a folder, counting nested folders' files; 1 for a file.
    var items: Int
    /// Set on a folder whose contents couldn't be read.
    var unreadable = false
    /// Set once the item has been moved to the Trash or deleted.
    var isDeleted = false

    init(name: String, kind: Kind, size: Int64 = 0, parent: Node? = nil) {
        self.name = name
        self.kind = kind
        self.size = size
        self.items = kind == .file ? 1 : 0
        self.parent = parent
    }

    var id: ObjectIdentifier { ObjectIdentifier(self) }
    var isFolder: Bool { kind == .folder }
    var isRoot: Bool { parent == nil }

    var path: String {
        guard let parent else { return name }
        let base = parent.path
        return base.hasSuffix("/") ? base + name : base + "/" + name
    }

    var url: URL { URL(fileURLWithPath: path, isDirectory: isFolder) }

    /// Folders that look like single files in the Finder.
    var isPackage: Bool {
        guard isFolder, let dot = name.lastIndex(of: ".") else { return false }
        return Node.packageExtensions.contains(name[name.index(after: dot)...].lowercased())
    }

    private static let packageExtensions: Set<String> = [
        "app", "bundle", "framework", "plugin", "kext", "photoslibrary", "musiclibrary", "tvlibrary",
        "logicx", "band", "fcpbundle", "imovielibrary", "xcarchive", "pkg", "mpkg", "rtfd", "pages",
        "numbers", "key", "sparsebundle", "vmwarevm", "pvm", "utm", "playground", "xcodeproj", "xcworkspace",
        "lrlibrary", "lrdata", "aplibrary", "theater", "scptd", "appex", "saver", "prefPane", "qlgenerator",
        "mdimporter", "photoboothlibrary", "dtBase2", "docarchive",
    ].reduce(into: Set<String>()) { $0.insert($1.lowercased()) }

    /// The chain from the root down to this node, root first.
    var lineage: [Node] {
        var chain: [Node] = []
        var node: Node? = self
        while let n = node { chain.append(n); node = n.parent }
        return chain.reversed()
    }

    func isDescendant(of ancestor: Node) -> Bool {
        var node: Node? = self
        while let n = node {
            if n === ancestor { return true }
            node = n.parent
        }
        return false
    }

    /// Whether the node is still part of its tree (neither it nor a folder above it was deleted).
    var isAlive: Bool {
        var node: Node? = self
        while let n = node {
            if n.isDeleted { return false }
            node = n.parent
        }
        return true
    }

    /// The node at `path`, if it's this node or below it.
    func descendant(atPath target: String) -> Node? {
        let base = path
        if target == base { return self }
        let prefix = base.hasSuffix("/") ? base : base + "/"
        guard target.hasPrefix(prefix) else { return nil }
        var node = self
        for part in target.dropFirst(prefix.count).split(separator: "/") {
            guard let next = node.children.first(where: { $0.name == part }) else { return nil }
            node = next
        }
        return node
    }

    /// Adds up sizes and item counts bottom-up and sorts every folder's children, largest first.
    func finalize() {
        guard kind == .folder else { return }
        var total: Int64 = 0
        var count = 0
        for child in children {
            child.finalize()
            total += child.size
            count += child.items
        }
        size = total
        items = count
        children.sort { $0.size > $1.size }
    }

    /// Takes the node out of its parent, updating the sizes of every folder above it.
    func detach() {
        guard let parent else { return }
        parent.children.removeAll { $0 === self }
        var node: Node? = parent
        while let n = node {
            n.size -= size
            n.items -= items
            node = n.parent
        }
        isDeleted = true
    }

    /// Adds a child to an already finalized folder, keeping the order and the sizes above it right.
    func insertFinalized(_ child: Node) {
        child.parent = self
        let index = children.firstIndex { $0.size < child.size } ?? children.endIndex
        children.insert(child, at: index)
        var node: Node? = self
        while let n = node {
            n.size += child.size
            n.items += child.items
            node = n.parent
        }
    }
}
