import SwiftUI

struct ContentView: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationSplitView {
            SidebarView(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 340)
        } detail: {
            if let session = model.selectedSession {
                SessionDetail(session: session, hasFullDiskAccess: model.hasFullDiskAccess)
                    .id(session.id)
            } else {
                ContentUnavailableView("Choose a Disk", systemImage: "internaldrive",
                                       description: Text("Pick a disk in the sidebar, or drop a folder here to scan it."))
            }
        }
        .frame(minWidth: 960, minHeight: 640)
        .dropDestination(for: URL.self) { urls, _ in
            guard let url = urls.first(where: \.hasDirectoryPath) else { return false }
            model.scan(folder: url)
            return true
        }
    }
}

struct SidebarView: View {
    @Bindable var model: AppModel

    var body: some View {
        List(selection: $model.selection) {
            Section("Disks") {
                ForEach(model.volumes) { volume in
                    SidebarRow(location: volume.location, capacity: volume.capacity, session: model.sessions[volume.id])
                        .tag(volume.id)
                        .contextMenu { menu(for: volume.location) }
                }
            }
            if !model.folders.isEmpty {
                Section("Folders") {
                    ForEach(model.folders) { folder in
                        SidebarRow(location: folder, capacity: nil, session: model.sessions[folder.id])
                            .tag(folder.id)
                            .contextMenu {
                                menu(for: folder)
                                Divider()
                                Button("Remove from Sidebar") { model.remove(folder: folder.id) }
                            }
                    }
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 10) {
                if !model.hasFullDiskAccess {
                    Button {
                        Permissions.openFullDiskAccessSettings()
                    } label: {
                        Label("Allow Full Disk Access", systemImage: "lock.shield")
                            .frame(maxWidth: .infinity)
                    }
                    .glassButtonStyle()
                    .help("Lets Petal measure Mail, Messages, Safari and other protected folders")
                }
                Button {
                    model.chooseFolder()
                } label: {
                    Label("Scan Folder…", systemImage: "folder.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .glassButtonStyle()
                .help("Choose a folder to scan (⌘O), or drop one on the window")
            }
            .controlSize(.large)
            .padding(12)
        }
    }

    @ViewBuilder
    private func menu(for location: Location) -> some View {
        if let session = model.sessions[location.id] {
            Button(session.root == nil ? "Scan" : "Scan Again") { session.scan() }
                .disabled(session.state == .scanning)
            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([location.url]) }
            if session.root != nil {
                Button("Forget Scan Results") { session.forget() }
            }
        }
    }
}

struct SidebarRow: View {
    let location: Location
    let capacity: Capacity?
    let session: ScanSession?

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: location.icon)
                .resizable()
                .frame(width: 30, height: 30)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(location.name).lineLimit(1)
                    Spacer(minLength: 0)
                    if session?.state == .scanning {
                        ProgressView().controlSize(.mini)
                    } else if session?.state == .done {
                        Image(systemName: "chart.pie.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .help("Scanned")
                    }
                }
                if let capacity {
                    CapacityBar(capacity: capacity)
                        .frame(height: 4)
                    Text("\(Format.bytes(capacity.available)) free of \(Format.bytes(capacity.total))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else if let root = session?.root {
                    Text(Format.bytes(root.size))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                } else {
                    Text(location.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
