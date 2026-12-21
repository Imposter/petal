import SwiftUI

/// The tray along the bottom of the map: drop files and folders on it, check the total, then delete them
/// all at once.
struct CollectorBar: View {
    @Bindable var session: ScanSession
    @Local private var targeted = false
    @Local private var confirming = false
    @Local private var deleting = false
    @Namespace private var glass

    var body: some View {
        GlassGroup(spacing: 10) {
            HStack(spacing: 10) {
                Group {
                    if session.collected.isEmpty {
                        placeholder
                    } else {
                        chips
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 14)
                .glassSurface(in: .rect(cornerRadius: 22), tint: targeted ? .accentColor.opacity(0.35) : nil)
                .glassID("tray", in: glass)

                if !session.collected.isEmpty {
                    Button(role: .destructive) {
                        confirming = true
                    } label: {
                        Label("Delete \(Format.bytes(session.collectedSize))", systemImage: "trash")
                            .padding(.horizontal, 4)
                            .frame(minHeight: 30)
                    }
                    .glassButtonStyle(prominent: true)
                    .tint(.red)
                    .controlSize(.large)
                    .disabled(deleting)
                    .keyboardShortcut(.delete, modifiers: .command)
                    .glassID("delete", in: glass)
                    .transition(.scale.combined(with: .opacity))
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: session.collected.isEmpty)
        .dropDestination(for: String.self) { paths, _ in
            withAnimation(.smooth) { session.collect(paths: paths) }
        } isTargeted: { targeted = $0 }
        .confirmationDialog(confirmTitle, isPresented: $confirming, titleVisibility: .visible) {
            Button("Move to Trash") { delete(permanently: false) }
            Button("Delete Immediately", role: .destructive) { delete(permanently: true) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Items moved to the Trash still take up space until you empty it. Deleting immediately can't be undone.")
        }
    }

    private var confirmTitle: String {
        let count = session.collected.count
        let what = count == 1 ? "“\(session.collected[0].name)”" : "\(count) items"
        return "Remove \(what) (\(Format.bytes(session.collectedSize)))?"
    }

    private func delete(permanently: Bool) {
        deleting = true
        Task {
            await session.deleteCollected(permanently: permanently)
            deleting = false
        }
    }

    private var placeholder: some View {
        HStack(spacing: 8) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 15, weight: .medium))
            Text("Drag files and folders here to collect them for deletion")
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
    }

    private var chips: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(session.collected) { node in
                        CollectedChip(node: node) {
                            withAnimation(.smooth) { session.uncollect(node) }
                        }
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(.vertical, 6)
            }
            Text(Format.items(session.collected.count))
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize()
            Button {
                withAnimation(.smooth) { session.collected = [] }
            } label: {
                Image(systemName: "xmark.circle.fill")
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Empty the collector")
        }
    }
}

struct CollectedChip: View {
    let node: Node
    let remove: () -> Void
    @Local private var hovering = false

    var body: some View {
        HStack(spacing: 5) {
            NodeIcon(node: node).frame(width: 16, height: 16)
            Text(node.name).lineLimit(1).truncationMode(.middle).frame(maxWidth: 160, alignment: .leading)
            Text(Format.bytes(node.size)).monospacedDigit().foregroundStyle(.secondary)
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .frame(width: 14, height: 14)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .opacity(hovering ? 1 : 0.5)
        }
        .font(.callout)
        .padding(.leading, 6)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
        .background(.quaternary.opacity(hovering ? 0.9 : 0.6), in: Capsule())
        .onHover { hovering = $0 }
        .help(node.path)
        .contextMenu {
            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([node.url]) }
            Button("Remove from Collector", action: remove)
        }
    }
}

/// The folders from the scanned location down to the one at the center of the map.
struct PathBar: View {
    let session: ScanSession
    let folder: Node

    var body: some View {
        // Hugs its folders, and scrolls when they don't fit.
        ViewThatFits(in: .horizontal) {
            crumbs
            ScrollView(.horizontal, showsIndicators: false) { crumbs }
                .defaultScrollAnchor(.trailing)
        }
        .glassSurface(in: Capsule())
    }

    private var crumbs: some View {
        let chain = folder.lineage
        return HStack(spacing: 2) {
            ForEach(Array(chain.enumerated()), id: \.element.id) { index, node in
                if index > 0 {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }
                Button {
                    session.open(node)
                } label: {
                    HStack(spacing: 5) {
                        if index == 0 {
                            Image(nsImage: session.location.icon).resizable().frame(width: 16, height: 16)
                        }
                        Text(session.name(of: node)).lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .contentShape(Capsule())
                    .fontWeight(node === folder ? .semibold : .regular)
                    .foregroundStyle(node === folder ? .primary : .secondary)
                }
                .buttonStyle(.plain)
                .disabled(node === folder)
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .fixedSize()
    }
}
