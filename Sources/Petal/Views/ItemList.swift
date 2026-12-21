import SwiftUI
import UniformTypeIdentifiers

/// The contents of the folder at the center of the map, largest first.
struct ItemList: View {
    @Bindable var session: ScanSession
    let folder: Node
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let _ = session.version
        let rows = folder.children
        let colors = Self.colors(for: rows, in: folder, dark: colorScheme == .dark)
        List(selection: $session.selection) {
            Section {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, node in
                    ItemRow(session: session, node: node, parentSize: folder.size, color: colors[index])
                        .tag(node.id)
                        .onHover { inside in
                            if inside { session.hovered = node } else if session.hovered === node { session.hovered = nil }
                        }
                        .onDrag {
                            guard session.canCollect(node) else { return NSItemProvider() }
                            return NSItemProvider(object: node.path as NSString)
                        }
                }
            } header: {
                HStack {
                    Text(Format.items(rows.count))
                    Spacer()
                    Text(Format.bytes(folder.size)).monospacedDigit()
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .contextMenu(forSelectionType: ObjectIdentifier.self) { ids in
            NodeMenu(session: session, nodes: folder.children.filter { ids.contains($0.id) })
        } primaryAction: { ids in
            let nodes = folder.children.filter { ids.contains($0.id) }
            if nodes.count == 1, let node = nodes.first, node.isFolder {
                session.open(node)
            } else {
                NSWorkspace.shared.open(nodes.first?.url ?? folder.url)
            }
        }
        .onKeyPress(.space) {
            guard let node = session.selectedNodes.first else { return .ignored }
            session.previewURL = session.previewURL == nil ? node.url : nil
            return .handled
        }
        .onKeyPress(.return) {
            guard let node = session.selectedNodes.first, node.isFolder else { return .ignored }
            session.open(node)
            return .handled
        }
        .overlay {
            if rows.isEmpty {
                ContentUnavailableView(folder.unreadable ? "Couldn't Read This Folder" : "Empty Folder",
                                       systemImage: folder.unreadable ? "lock" : "folder",
                                       description: Text(folder.unreadable ? "Give Petal Full Disk Access to measure it." : ""))
            }
        }
    }
}

extension ItemList {
    /// The colors the rows have on the map: one pass over the folder, since each arc's place depends on
    /// everything before it.
    static func colors(for rows: [Node], in folder: Node, dark: Bool) -> [Color] {
        let total = Double(max(folder.size, 1))
        var start = 0.0
        return rows.map { node in
            let end = start + Double(node.size) / total
            defer { start = end }
            if end - start < SunburstLayout.smallest { return Color(white: dark ? 0.32 : 0.78) }
            let segment = Segment(node: node, parent: folder, depth: 1, start: start, end: end, size: node.size, groupCount: 0)
            return Palette.color(for: segment, dark: dark, lit: false)
        }
    }
}

struct ItemRow: View {
    let session: ScanSession
    let node: Node
    let parentSize: Int64
    let color: Color

    var body: some View {
        let fraction = Double(node.size) / Double(max(parentSize, 1))
        HStack(spacing: 8) {
            NodeIcon(node: node)
                .frame(width: 22, height: 22)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline) {
                    Text(node.name)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if node.unreadable {
                        Image(systemName: "lock.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .help("Petal couldn't read this folder")
                    }
                    Spacer(minLength: 6)
                    Text(Format.bytes(node.size))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.quaternary)
                        Capsule().fill(color)
                            .frame(width: max(3, proxy.size.width * fraction))
                    }
                }
                .frame(height: 4)
            }
        }
        .padding(.vertical, 2)
        .opacity(session.collected.contains { node.isDescendant(of: $0) } ? 0.45 : 1)
        .help(node.kind == .hidden
              ? "Space used by files Petal can't see: system data, local snapshots, other users' files and purgeable caches."
              : node.path)
    }
}

/// The Finder icon of a file or folder.
struct NodeIcon: View {
    let node: Node

    var body: some View {
        if node.kind == .hidden {
            Image(systemName: "eye.slash.circle.fill")
                .resizable()
                .foregroundStyle(.secondary)
        } else {
            Image(nsImage: IconCache.icon(for: node))
                .resizable()
        }
    }
}

@MainActor
enum IconCache {
    private static var cache: [String: NSImage] = [:]
    private static let folder = NSWorkspace.shared.icon(for: .folder)

    static func icon(for node: Node) -> NSImage {
        // Plain folders and files share icons by type; packages and apps have their own.
        if node.isFolder && !node.isPackage { return folder }
        let key = node.isPackage ? node.path : (node.name as NSString).pathExtension.lowercased()
        if let hit = cache[key] { return hit }
        let image: NSImage
        if node.isPackage {
            image = NSWorkspace.shared.icon(forFile: node.path)
        } else {
            let type = UTType(filenameExtension: key) ?? .data
            image = NSWorkspace.shared.icon(for: type)
        }
        if cache.count > 2000 { cache.removeAll() }
        cache[key] = image
        return image
    }
}

/// The actions for one or more items, in context menus and the menu bar.
struct NodeMenu: View {
    let session: ScanSession
    let nodes: [Node]

    var body: some View {
        let real = nodes.filter { $0.kind != .hidden }
        if real.count == 1, let node = real.first, node.isFolder {
            Button("Open") { session.open(node) }
        }
        if !real.isEmpty {
            Button("Reveal in Finder") { session.reveal(real) }
            if real.count == 1, let node = real.first {
                Button("Quick Look") { session.quickLook(node) }
            }
            Button(real.count == 1 ? "Copy Path" : "Copy Paths") { session.copyPaths(real) }
            Divider()
            let collectable = real.filter(session.canCollect)
            Button("Add to Collector") { session.collect(collectable) }
                .disabled(collectable.isEmpty)
        }
    }
}
