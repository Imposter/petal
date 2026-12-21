import AppKit
import Observation

/// The volumes and folders in the sidebar, each with its own scan.
@Observable
@MainActor
final class AppModel {
    static let shared = AppModel()

    private(set) var volumes: [Volume] = []
    private(set) var folders: [Location] = []
    private(set) var sessions: [String: ScanSession] = [:]
    var selection: String?
    private(set) var hasFullDiskAccess = Permissions.hasFullDiskAccess

    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        if Demo.isEnabled {
            let session = Demo.session()
            volumes = [Demo.volume]
            sessions[session.id] = session
            selection = session.id
            hasFullDiskAccess = true
            return
        }
        refreshVolumes()
        selection = volumes.first?.id
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { AppModel.shared.refreshVolumes() }
            })
        }
        observers.append(NotificationCenter.default.addObserver(forName: NSApplication.didBecomeActiveNotification,
                                                                object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { AppModel.shared.refreshPermissions() }
        })
    }

    var selectedSession: ScanSession? { selection.flatMap { sessions[$0] } }

    func refreshVolumes() {
        guard !Demo.isEnabled else { return }
        let mounted = Volume.mounted()
        volumes = mounted
        for volume in mounted {
            if let session = sessions[volume.id] {
                if session.state != .scanning { session.capacity = volume.capacity }
            } else {
                sessions[volume.id] = ScanSession(location: volume.location, capacity: volume.capacity)
            }
        }
        // Drop the scans of volumes that went away, unless one is still running.
        let mountedIDs = Set(mounted.map(\.id))
        let folderIDs = Set(folders.map(\.id))
        for (id, session) in sessions where session.location.kind == .volume && !mountedIDs.contains(id) {
            session.forget()
            sessions[id] = nil
        }
        if let selection, !mountedIDs.contains(selection) && !folderIDs.contains(selection) {
            self.selection = mounted.first?.id
        }
    }

    func refreshPermissions() {
        guard !Demo.isEnabled else { return }
        hasFullDiskAccess = Permissions.hasFullDiskAccess
    }

    func volume(for id: String) -> Volume? { volumes.first { $0.id == id } }

    // MARK: Folders

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan"
        panel.message = "Choose a folder to scan."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        scan(folder: url)
    }

    /// Selects and scans a folder, or the volume it is the root of.
    func scan(folder url: URL) {
        let url = url.standardizedFileURL
        if let volume = volumes.first(where: { $0.location.url.standardizedFileURL.path == url.path }) {
            selection = volume.id
            if let session = sessions[volume.id], session.state == .idle { session.scan() }
            return
        }
        let id = url.path
        if sessions[id] == nil {
            let name = FileManager.default.displayName(atPath: url.path)
            let location = Location(url: url, name: name, kind: .folder)
            folders.append(location)
            sessions[id] = ScanSession(location: location)
        }
        selection = id
        if let session = sessions[id], session.state == .idle { session.scan() }
    }

    func remove(folder id: String) {
        sessions[id]?.forget()
        sessions[id] = nil
        folders.removeAll { $0.id == id }
        if selection == id { selection = volumes.first?.id }
    }
}
