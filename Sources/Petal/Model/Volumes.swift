import AppKit
import Foundation

/// A place Petal can scan: a mounted volume or a folder you picked.
struct Location: Hashable, Identifiable {
    enum Kind: Hashable { case volume, folder }

    let url: URL
    let name: String
    let kind: Kind

    var id: String { url.path }
    var path: String { url.path }
    var isBootVolume: Bool { kind == .volume && url.path == "/" }

    var icon: NSImage { NSWorkspace.shared.icon(forFile: url.path) }
}

/// How full a volume is.
struct Capacity: Hashable {
    var total: Int64
    /// Free right now.
    var available: Int64
    /// Free once macOS clears purgeable files (caches, iCloud copies, snapshots it can drop).
    var availableForImportantUsage: Int64

    var used: Int64 { max(0, total - available) }
    var purgeable: Int64 { max(0, availableForImportantUsage - available) }

    static func of(_ url: URL) -> Capacity? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityKey,
                                         .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? url.resourceValues(forKeys: keys), let total = values.volumeTotalCapacity,
              total > 0 else { return nil }
        let available = Int64(values.volumeAvailableCapacity ?? 0)
        let important = values.volumeAvailableCapacityForImportantUsage ?? available
        return Capacity(total: Int64(total), available: available, availableForImportantUsage: max(important, available))
    }
}

/// A mounted volume, for the sidebar.
struct Volume: Hashable, Identifiable {
    let location: Location
    var capacity: Capacity?
    let isInternal: Bool
    let isEjectable: Bool

    var id: String { location.id }

    /// The volumes worth scanning, the startup disk first.
    static func mounted() -> [Volume] {
        let keys: [URLResourceKey] = [.volumeLocalizedNameKey, .volumeIsInternalKey, .volumeIsEjectableKey,
                                      .volumeIsRemovableKey, .volumeIsBrowsableKey]
        let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys,
                                                         options: [.skipHiddenVolumes]) ?? []
        var volumes: [Volume] = []
        for url in urls {
            let values = try? url.resourceValues(forKeys: Set(keys))
            if values?.volumeIsBrowsable == false { continue }
            // The startup disk's data volume is part of "/".
            if url.path.hasPrefix("/System/Volumes") { continue }
            let name = values?.volumeLocalizedName ?? url.lastPathComponent
            volumes.append(Volume(location: Location(url: url, name: name, kind: .volume),
                                  capacity: Capacity.of(url),
                                  isInternal: values?.volumeIsInternal ?? false,
                                  isEjectable: (values?.volumeIsEjectable ?? false) || (values?.volumeIsRemovable ?? false)))
        }
        return volumes.sorted { a, b in
            if a.location.isBootVolume != b.location.isBootVolume { return a.location.isBootVolume }
            if a.isInternal != b.isInternal { return a.isInternal }
            return a.location.name.localizedStandardCompare(b.location.name) == .orderedAscending
        }
    }
}

extension Scanner.Options {
    /// What to scan for a location. The startup disk is a sealed system volume with the data volume and a
    /// few helper volumes in the same APFS container; Petal reads them all, and reaches the data volume
    /// through the firmlinks in "/" (/Users, /Applications, …) rather than a second time at its mount point.
    static func `for`(_ location: Location) -> Scanner.Options {
        var options = Scanner.Options()
        guard location.isBootVolume else { return options }
        for path in ["/", "/System/Volumes/Data", "/System/Volumes/VM", "/System/Volumes/Preboot",
                     "/System/Volumes/Update"] {
            var info = stat()
            if lstat(path, &info) == 0 { options.devices.insert(info.st_dev) }
        }
        options.skipping = ["/System/Volumes/Data"]
        return options
    }
}

/// Whether Petal has Full Disk Access, which it needs to measure Mail, Messages, Safari and other
/// protected folders. There's no API to ask; reading a file only that permission opens is the usual test.
enum Permissions {
    static var hasFullDiskAccess: Bool {
        let probes = ["/Library/Application Support/com.apple.TCC/TCC.db",
                      NSHomeDirectory() + "/Library/Application Support/com.apple.TCC/TCC.db",
                      NSHomeDirectory() + "/Library/Safari/Bookmarks.plist"]
        for path in probes {
            let fd = open(path, O_RDONLY)
            if fd >= 0 {
                close(fd)
                return true
            }
            if errno == ENOENT { continue }
        }
        return false
    }

    static func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }
}
