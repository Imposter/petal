import Darwin
import Foundation

/// Counters a running scan shares with the UI.
final class ScanProgress: @unchecked Sendable {
    struct Snapshot {
        var files = 0
        var folders = 0
        var bytes: Int64 = 0
        var unreadable = 0
        var currentPath = ""
    }

    private let lock = NSLock()
    private var state = Snapshot()
    private var cancelled = false

    func record(files: Int, bytes: Int64, folder: String) {
        lock.lock()
        state.files += files
        state.folders += 1
        state.bytes += bytes
        state.currentPath = folder
        lock.unlock()
    }

    func recordUnreadable() {
        lock.lock()
        state.unreadable += 1
        lock.unlock()
    }

    var snapshot: Snapshot {
        lock.lock()
        defer { lock.unlock() }
        return state
    }

    func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

/// Walks a folder tree in parallel with `getattrlistbulk(2)`, which returns the names, types and allocated
/// sizes of a whole directory in a few system calls, without a `stat` per file.
///
/// Workers share one stack of folders still to read. Each takes a folder, reads it, adds the folders it found
/// and takes the next, so a deep tree (a `node_modules`, a photo library) spreads over every core.
final class Scanner: @unchecked Sendable {
    struct Options {
        /// Folders on other devices are other volumes mounted inside this one, and are skipped, unless their
        /// device is listed here. Empty: only the device the root is on.
        var devices: Set<Int32> = []
        /// Full paths not to descend into.
        var skipping: Set<String> = []
    }

    let progress = ScanProgress()
    private let rootPath: String
    private var options: Options

    private let condition = NSCondition()
    private var pending: [(Node, String)] = []
    private var active = 0

    private let linkLock = NSLock()
    private var seenLinks = Set<FileKey>()

    private struct FileKey: Hashable {
        let device: Int32
        let file: UInt64
    }

    init(path: String, options: Options = Options()) {
        rootPath = path
        self.options = options
        if self.options.devices.isEmpty {
            var info = stat()
            if lstat(path, &info) == 0 { self.options.devices = [info.st_dev] }
        }
    }

    /// Scans the whole tree, blocking until it's done or cancelled. Call it off the main thread.
    func run() -> Node {
        Scanner.disableDatalessMaterialization()
        let root = Node(name: rootPath, kind: .folder)
        pending = [(root, rootPath)]
        let workers = max(4, min(12, ProcessInfo.processInfo.activeProcessorCount))
        let group = DispatchGroup()
        for _ in 0..<workers {
            group.enter()
            let thread = Thread { [self] in
                work()
                group.leave()
            }
            thread.stackSize = 1 << 20
            thread.qualityOfService = .userInitiated
            thread.start()
        }
        group.wait()
        root.finalize()
        return root
    }

    /// Lists folders that are evicted to iCloud (or another file provider) without downloading them.
    private static func disableDatalessMaterialization() {
        // IOPOL_TYPE_VFS_MATERIALIZE_DATALESS_FILES = 3, IOPOL_SCOPE_PROCESS = 0, IOPOL_MATERIALIZE_DATALESS_FILES_OFF = 1
        _ = setiopolicy_np(3, 0, 1)
    }

    private func work() {
        while true {
            condition.lock()
            while pending.isEmpty && active > 0 { condition.wait() }
            guard let job = pending.popLast() else {
                // Nothing left to read and nobody reading: wake the others so they can stop too.
                condition.broadcast()
                condition.unlock()
                return
            }
            active += 1
            condition.unlock()

            let found = progress.isCancelled ? [] : read(job.0, at: job.1)

            condition.lock()
            pending.append(contentsOf: found)
            active -= 1
            if !found.isEmpty || (active == 0 && pending.isEmpty) { condition.broadcast() }
            condition.unlock()
        }
    }

    private static let bufferSize = 256 * 1024

    private static let requested: attrlist = {
        var list = attrlist()
        list.bitmapcount = u_short(ATTR_BIT_MAP_COUNT)
        list.commonattr = attrgroup_t(truncatingIfNeeded: ATTR_CMN_RETURNED_ATTRS)
            | attrgroup_t(truncatingIfNeeded: ATTR_CMN_NAME)
            | attrgroup_t(truncatingIfNeeded: ATTR_CMN_DEVID)
            | attrgroup_t(truncatingIfNeeded: ATTR_CMN_OBJTYPE)
            | attrgroup_t(truncatingIfNeeded: ATTR_CMN_FILEID)
            | attrgroup_t(truncatingIfNeeded: ATTR_CMN_ERROR)
        list.fileattr = attrgroup_t(truncatingIfNeeded: ATTR_FILE_LINKCOUNT)
            | attrgroup_t(truncatingIfNeeded: ATTR_FILE_ALLOCSIZE)
        return list
    }()

    /// Reads one folder: adds its files and subfolders to `folder`, and returns the subfolders still to read.
    private func read(_ folder: Node, at path: String) -> [(Node, String)] {
        let fd = open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW)
        guard fd >= 0 else {
            folder.unreadable = true
            progress.recordUnreadable()
            return []
        }
        defer { close(fd) }

        let buffer = UnsafeMutableRawPointer.allocate(byteCount: Scanner.bufferSize, alignment: 16)
        defer { buffer.deallocate() }
        var list = Scanner.requested
        var subfolders: [(Node, String)] = []
        var files = 0
        var bytes: Int64 = 0
        let prefix = path.hasSuffix("/") ? path : path + "/"

        let errorBit = attrgroup_t(truncatingIfNeeded: ATTR_CMN_ERROR)
        let nameBit = attrgroup_t(truncatingIfNeeded: ATTR_CMN_NAME)
        let deviceBit = attrgroup_t(truncatingIfNeeded: ATTR_CMN_DEVID)
        let typeBit = attrgroup_t(truncatingIfNeeded: ATTR_CMN_OBJTYPE)
        let fileIDBit = attrgroup_t(truncatingIfNeeded: ATTR_CMN_FILEID)
        let linksBit = attrgroup_t(truncatingIfNeeded: ATTR_FILE_LINKCOUNT)
        let allocBit = attrgroup_t(truncatingIfNeeded: ATTR_FILE_ALLOCSIZE)

        while true {
            let count = getattrlistbulk(fd, &list, buffer, Scanner.bufferSize, 0)
            if count < 0 {
                if files == 0 && subfolders.isEmpty {
                    folder.unreadable = true
                    progress.recordUnreadable()
                }
                break
            }
            if count == 0 { break }

            var entry = buffer
            for _ in 0..<count {
                let length = Int(entry.load(as: UInt32.self))
                defer { entry += length }
                var field = entry + MemoryLayout<UInt32>.size
                let returned = field.loadUnaligned(as: attribute_set_t.self)
                field += MemoryLayout<attribute_set_t>.size

                // Attributes follow in a fixed order: the error first, then by bit value.
                if returned.commonattr & errorBit != 0 {
                    let error = field.loadUnaligned(as: UInt32.self)
                    field += MemoryLayout<UInt32>.size
                    if error != 0 { continue }
                }
                guard returned.commonattr & nameBit != 0 else { continue }
                let reference = field.loadUnaligned(as: attrreference_t.self)
                let name = String(cString: (field + Int(reference.attr_dataoffset)).assumingMemoryBound(to: CChar.self))
                field += MemoryLayout<attrreference_t>.size

                var device: Int32 = 0
                if returned.commonattr & deviceBit != 0 {
                    device = field.loadUnaligned(as: Int32.self)
                    field += MemoryLayout<Int32>.size
                }
                var type: UInt32 = 0
                if returned.commonattr & typeBit != 0 {
                    type = field.loadUnaligned(as: UInt32.self)
                    field += MemoryLayout<UInt32>.size
                }
                var fileID: UInt64 = 0
                if returned.commonattr & fileIDBit != 0 {
                    fileID = field.loadUnaligned(as: UInt64.self)
                    field += MemoryLayout<UInt64>.size
                }

                if type == 2 /* VDIR */ {
                    let childPath = prefix + name
                    // Another volume mounted here, or a folder we were asked to leave out.
                    if !options.devices.contains(device) || options.skipping.contains(childPath) { continue }
                    let child = Node(name: name, kind: .folder, parent: folder)
                    folder.children.append(child)
                    subfolders.append((child, childPath))
                    continue
                }

                var links: UInt32 = 1
                if returned.fileattr & linksBit != 0 {
                    links = field.loadUnaligned(as: UInt32.self)
                    field += MemoryLayout<UInt32>.size
                }
                var allocated: Int64 = 0
                if returned.fileattr & allocBit != 0 {
                    allocated = field.loadUnaligned(as: Int64.self)
                    field += MemoryLayout<Int64>.size
                }
                // A file with several hard links takes its space once, wherever it's found first.
                if links > 1 && allocated > 0 {
                    linkLock.lock()
                    let isNew = seenLinks.insert(FileKey(device: device, file: fileID)).inserted
                    linkLock.unlock()
                    if !isNew { allocated = 0 }
                }
                folder.children.append(Node(name: name, kind: .file, size: allocated, parent: folder))
                files += 1
                bytes += allocated
            }
        }
        progress.record(files: files, bytes: bytes, folder: path)
        return subfolders
    }
}
