import QuickLook
import SwiftUI

/// What the main area shows for a location: its overview, the scan in progress, or the map.
struct SessionDetail: View {
    @Bindable var session: ScanSession
    let hasFullDiskAccess: Bool
    @AppStorage("showList") private var showList = true

    var body: some View {
        Group {
            switch session.state {
            case .idle:
                OverviewView(session: session, hasFullDiskAccess: hasFullDiskAccess)
            case .scanning:
                ScanningView(session: session)
            case .failed(let message):
                ContentUnavailableView {
                    Label("Couldn't Scan \(session.displayName)", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try Again") { session.scan() }
                        .glassButtonStyle(prominent: true)
                }
            case .done:
                if let root = session.root {
                    ResultView(session: session, root: root, showList: $showList, hasFullDiskAccess: hasFullDiskAccess)
                }
            }
        }
        .navigationTitle(title)
        .navigationSubtitle(subtitle)
        .toolbar { toolbar }
    }

    private var title: String {
        guard session.state == .done, let current = session.current else { return session.displayName }
        return session.name(of: current)
    }

    private var subtitle: String {
        switch session.state {
        case .done:
            guard let current = session.current else { return "" }
            return "\(Format.bytes(current.size)) · \(Format.items(current.items))"
        case .scanning:
            return "Scanning…"
        default:
            guard let capacity = session.capacity else { return session.location.path }
            return "\(Format.bytes(capacity.available)) free of \(Format.bytes(capacity.total))"
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            ControlGroup {
                Button { session.goBack() } label: { Label("Back", systemImage: "chevron.left") }
                    .disabled(!session.canGoBack)
                    .help("Back")
                Button { session.goForward() } label: { Label("Forward", systemImage: "chevron.right") }
                    .disabled(!session.canGoForward)
                    .help("Forward")
            }
            .controlGroupStyle(.navigation)
            .disabled(session.state != .done)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if session.state == .scanning {
                Button { session.cancel() } label: { Label("Stop", systemImage: "stop.fill") }
                    .help("Stop scanning")
            } else {
                Button { session.scan() } label: {
                    Label(session.root == nil ? "Scan" : "Rescan", systemImage: "arrow.clockwise")
                }
                .help(session.root == nil ? "Scan \(session.displayName)" : "Scan \(session.displayName) again")
            }
            Button {
                session.reveal([session.current ?? Node(name: session.location.path, kind: .folder)])
            } label: { Label("Reveal in Finder", systemImage: "finder") }
                .help("Show the current folder in the Finder")
        }
        if session.state == .done {
            ToolbarItem(placement: .primaryAction) {
                Button { showList.toggle() } label: { Label("Contents", systemImage: "sidebar.trailing") }
                    .help(showList ? "Hide the folder's contents" : "Show the folder's contents")
            }
        }
    }
}

// MARK: - Map

struct ResultView: View {
    @Bindable var session: ScanSession
    let root: Node
    @Binding var showList: Bool
    let hasFullDiskAccess: Bool

    var body: some View {
        let folder = session.current ?? root
        SunburstView(session: session, root: folder)
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack(alignment: .center, spacing: 10) {
                    PathBar(session: session, folder: folder)
                    Spacer(minLength: 0)
                    if session.progress.unreadable > 0 {
                        UnreadableBadge(count: session.progress.unreadable, hasFullDiskAccess: hasFullDiskAccess)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CollectorBar(session: session)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 14)
            }
            .overlay(alignment: .bottom) {
                if let message = session.lastMessage {
                    Toast(text: message) { session.lastMessage = nil }
                        .padding(.bottom, 80)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.smooth, value: session.lastMessage)
            .inspector(isPresented: $showList) {
                ItemList(session: session, folder: folder)
                    .inspectorColumnWidth(min: 260, ideal: 340, max: 560)
            }
            .quickLookPreview($session.previewURL)
    }
}

struct UnreadableBadge: View {
    let count: Int
    let hasFullDiskAccess: Bool
    @Local private var showing = false

    var body: some View {
        Button {
            showing.toggle()
        } label: {
            Label("\(Format.count(count)) unreadable", systemImage: "lock.fill")
                .font(.callout)
        }
        .glassButtonStyle()
        .popover(isPresented: $showing, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Some folders couldn't be read").font(.headline)
                Text(hasFullDiskAccess
                     ? "\(Format.count(count)) folders belong to the system or to other users. Their space is counted as Hidden space."
                     : "\(Format.count(count)) folders are protected. Give Petal Full Disk Access to measure Mail, Messages, Safari and other apps' data, then scan again.")
                    .fixedSize(horizontal: false, vertical: true)
                if !hasFullDiskAccess {
                    Button("Open Privacy & Security Settings") { Permissions.openFullDiskAccessSettings() }
                }
            }
            .padding(16)
            .frame(width: 300)
        }
    }
}

struct Toast: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text(text).lineLimit(2)
            Button(action: dismiss) { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .glassSurface(in: Capsule())
        .task(id: text) {
            try? await Task.sleep(for: .seconds(6))
            dismiss()
        }
    }
}

// MARK: - Before a scan

struct OverviewView: View {
    let session: ScanSession
    let hasFullDiskAccess: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 22) {
                Spacer(minLength: 30)
                Image(nsImage: session.location.icon)
                    .resizable()
                    .frame(width: 128, height: 128)
                    .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                VStack(spacing: 6) {
                    Text(session.displayName)
                        .font(.largeTitle.weight(.bold))
                    Text(session.location.kind == .volume ? "Volume" : session.location.path)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                if let capacity = session.capacity {
                    VStack(spacing: 12) {
                        CapacityBar(capacity: capacity)
                            .frame(height: 14)
                        CapacityLegend(capacity: capacity)
                    }
                    .frame(maxWidth: 460)
                }
                Button {
                    session.scan()
                } label: {
                    Label("Scan", systemImage: "sparkle.magnifyingglass")
                        .font(.title3.weight(.semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 4)
                }
                .glassButtonStyle(prominent: true)
                .controlSize(.extraLarge)
                .keyboardShortcut(.defaultAction)

                if !hasFullDiskAccess && session.location.kind == .volume {
                    FullDiskAccessNotice()
                        .frame(maxWidth: 460)
                }
                Spacer(minLength: 30)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
    }
}

struct FullDiskAccessNotice: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lock.shield")
                .font(.title2)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 6) {
                Text("See everything with Full Disk Access").font(.headline)
                Text("Without it, macOS hides Mail, Messages, Safari and other apps' data from Petal, and that space shows up as Hidden space.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open Privacy & Security Settings") { Permissions.openFullDiskAccessSettings() }
                    .glassButtonStyle()
                    .padding(.top, 2)
            }
        }
        .padding(16)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 18))
    }
}

/// Used, purgeable and free space as one bar.
struct CapacityBar: View {
    let capacity: Capacity

    var body: some View {
        GeometryReader { proxy in
            let total = Double(max(capacity.total, 1))
            let used = Double(capacity.used - capacity.purgeable) / total
            let purgeable = Double(capacity.purgeable) / total
            HStack(spacing: 0) {
                Rectangle()
                    .fill(LinearGradient(colors: [Color(hue: 0.56, saturation: 0.7, brightness: 0.95),
                                                  Color(hue: 0.78, saturation: 0.6, brightness: 0.92)],
                                         startPoint: .leading, endPoint: .trailing))
                    .frame(width: proxy.size.width * max(used, 0))
                Rectangle()
                    .fill(Color(hue: 0.78, saturation: 0.35, brightness: 0.95))
                    .frame(width: proxy.size.width * purgeable)
                Rectangle().fill(.quaternary)
            }
            .clipShape(Capsule())
        }
    }
}

struct CapacityLegend: View {
    let capacity: Capacity

    var body: some View {
        HStack(spacing: 18) {
            entry(Color(hue: 0.62, saturation: 0.7, brightness: 0.95), "Used", capacity.used - capacity.purgeable)
            if capacity.purgeable > 0 {
                entry(Color(hue: 0.78, saturation: 0.35, brightness: 0.95), "Purgeable", capacity.purgeable)
            }
            entry(Color.secondary.opacity(0.35), "Free", capacity.available)
            Spacer(minLength: 0)
            Text(Format.bytes(capacity.total))
                .foregroundStyle(.secondary)
        }
        .font(.callout)
        .monospacedDigit()
    }

    private func entry(_ color: Color, _ label: String, _ bytes: Int64) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(label).foregroundStyle(.secondary)
            Text(Format.bytes(bytes)).fontWeight(.medium)
        }
        .lineLimit(1)
        .fixedSize()
    }
}

// MARK: - Scanning

struct ScanningView: View {
    let session: ScanSession

    var body: some View {
        let progress = session.progress
        VStack(spacing: 24) {
            ScanPulse()
                .frame(width: 180, height: 180)
            VStack(spacing: 6) {
                Text("Scanning \(session.displayName)…")
                    .font(.title2.weight(.semibold))
                Text(progress.currentPath.isEmpty ? " " : progress.currentPath)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 520)
            }
            HStack(spacing: 34) {
                stat(Format.bytes(progress.bytes), "found")
                stat(Format.count(progress.files), "files")
                stat(Format.count(progress.folders), "folders")
                if let capacity = session.capacity, capacity.used > 0, session.location.kind == .volume {
                    stat(Format.percent(min(1, Double(progress.bytes) / Double(capacity.used))), "of used space")
                }
            }
            Button("Stop") { session.cancel() }
                .glassButtonStyle()
                .controlSize(.large)
                .keyboardShortcut(.cancelAction)
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .contentTransition(.numericText())
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 80)
    }
}

/// Rings of petals turning while a scan runs.
struct ScanPulse: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        TimelineView(.animation) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let geometry = SunburstGeometry(size: size)
                let dark = colorScheme == .dark
                for ring in 1...3 {
                    let count = 3 + ring * 3
                    let speed = (ring % 2 == 0 ? -1.0 : 1.0) * (0.06 + Double(ring) * 0.025)
                    let offset = (time * speed).truncatingRemainder(dividingBy: 1)
                    let ringWidth = (geometry.outer - geometry.hole) / 3
                    let inner = geometry.hole + CGFloat(ring - 1) * ringWidth
                    for i in 0..<count {
                        let breathe = 0.5 + 0.5 * sin(time * 2.2 + Double(i) * 0.9 + Double(ring))
                        let start = offset + Double(i) / Double(count)
                        let end = start + 1 / Double(count) * (0.55 + 0.35 * breathe)
                        let hue = Palette.hue(at: (start + 1).truncatingRemainder(dividingBy: 1))
                        let path = SunburstView.arc(center: geometry.center, inner: inner + 2, outer: inner + ringWidth - 2,
                                                    start: start, end: end)
                        context.fill(path, with: .color(Color(hue: hue, saturation: 0.55 - Double(ring) * 0.08,
                                                              brightness: dark ? 0.85 : 0.92)
                                                            .opacity(0.45 + 0.5 * breathe)))
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}
