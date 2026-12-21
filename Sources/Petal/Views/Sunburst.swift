import SwiftUI

/// One arc of the map.
struct Segment {
    /// The file or folder, or nil for the "smaller items" a folder's tiny children are grouped into.
    let node: Node?
    let parent: Node?
    /// 0 is the folder at the center; 1 the first ring.
    let depth: Int
    /// Where the arc starts and ends, as fractions of a turn clockwise from the top.
    let start: Double
    let end: Double
    let size: Int64
    /// For a group of smaller items, how many it holds.
    let groupCount: Int

    var mid: Double { (start + end) / 2 }
    var isGroup: Bool { node == nil }
    var isFile: Bool { node?.kind == .file }
    var isHidden: Bool { node?.kind == .hidden }
}

/// Where every arc of the map goes, for one folder at the center.
struct SunburstLayout {
    static let rings = 6
    /// Arcs thinner than this (half a degree) are grouped into "smaller items".
    static let smallest = 1.0 / 720

    let root: Node
    private(set) var segments: [Segment] = []

    init(root: Node) {
        self.root = root
        segments.reserveCapacity(1024)
        segments.append(Segment(node: root, parent: root.parent, depth: 0, start: 0, end: 1, size: root.size, groupCount: 0))
        place(root, depth: 1, start: 0, span: 1)
    }

    private mutating func place(_ folder: Node, depth: Int, start: Double, span: Double) {
        guard depth <= Self.rings, folder.size > 0 else { return }
        let total = Double(folder.size)
        var angle = start
        var placed: Int64 = 0
        for (index, child) in folder.children.enumerated() {
            let width = Double(child.size) / total * span
            if width < Self.smallest {
                // Children are sorted largest first: the rest are all this small.
                let rest = folder.size - placed
                let restWidth = start + span - angle
                if rest > 0 && restWidth > Self.smallest / 4 {
                    segments.append(Segment(node: nil, parent: folder, depth: depth, start: angle, end: start + span,
                                            size: rest, groupCount: folder.children.count - index))
                }
                return
            }
            segments.append(Segment(node: child, parent: folder, depth: depth, start: angle, end: angle + width,
                                    size: child.size, groupCount: 0))
            if child.isFolder { place(child, depth: depth + 1, start: angle, span: width) }
            angle += width
            placed += child.size
        }
    }

    /// Where `node` sits in the map of `ancestor`: its arc and ring.
    static func position(of node: Node, in ancestor: Node) -> (start: Double, end: Double, depth: Int)? {
        guard node !== ancestor, node.isDescendant(of: ancestor) else { return nil }
        let chain = node.lineage.drop { $0 !== ancestor }.dropFirst()
        var start = 0.0, span = 1.0, depth = 0
        var parent = ancestor
        for step in chain {
            guard parent.size > 0 else { return nil }
            let total = Double(parent.size)
            var before: Int64 = 0
            for child in parent.children {
                if child === step { break }
                before += child.size
            }
            start += span * Double(before) / total
            span *= Double(step.size) / total
            depth += 1
            parent = step
        }
        return (start, start + span, depth)
    }
}

/// The colors of the map. Each arc takes its hue from where it sits around the circle, so a folder's
/// contents share its color; deeper rings get lighter, and files are paler than folders.
enum Palette {
    static func hue(at fraction: Double) -> Double {
        (0.56 + fraction * 0.92).truncatingRemainder(dividingBy: 1)
    }

    static func color(for segment: Segment, dark: Bool, lit: Bool) -> Color {
        if segment.isHidden { return Color(white: dark ? 0.34 : 0.70) }
        if segment.isGroup { return Color(white: dark ? 0.42 : 0.80) }
        let ring = Double(max(segment.depth - 1, 0))
        var saturation = max(0.22, 0.68 - ring * 0.075)
        var brightness = min(1, (dark ? 0.78 : 0.86) + ring * 0.03)
        if segment.isFile {
            saturation *= 0.55
            brightness = min(1, brightness + 0.05)
        }
        if lit {
            saturation = min(1, saturation + 0.12)
            brightness = min(1, brightness + 0.1)
        }
        return Color(hue: hue(at: segment.mid), saturation: saturation, brightness: brightness)
    }
}

/// How the map moves when you open a folder or go back up: the arcs of the new center swing out from where
/// they were to fill the circle (or the other way round).
struct ZoomTransition {
    /// At the start, an arc at fraction f of the new map is drawn at alpha + beta·f.
    var alpha = 0.0
    var beta = 1.0
    /// At the start, rings are drawn this many rings further out.
    var shift = 0.0
    /// Arcs outside this subtree fade in (going up).
    var focus: Node?
    /// Everything fades in (going back to a folder in another branch).
    var fadeAll = false
    var began = Date.distantPast
    static let duration: TimeInterval = 0.42

    func progress(at date: Date) -> Double {
        let t = min(max(date.timeIntervalSince(began) / Self.duration, 0), 1)
        // Ease out, quickly at first.
        return 1 - pow(1 - t, 3)
    }

    static func between(_ old: Node?, _ new: Node) -> ZoomTransition {
        var zoom = ZoomTransition(began: Date())
        guard let old, old !== new else { zoom.began = .distantPast; return zoom }
        if let place = SunburstLayout.position(of: new, in: old), place.end > place.start {
            // Opening a folder: its arc swings out to the whole circle.
            zoom.alpha = place.start
            zoom.beta = place.end - place.start
            zoom.shift = Double(place.depth)
        } else if let place = SunburstLayout.position(of: old, in: new), place.end > place.start {
            // Going up: the old center shrinks back into its arc.
            let span = place.end - place.start
            zoom.alpha = -place.start / span
            zoom.beta = 1 / span
            zoom.shift = -Double(place.depth)
            zoom.focus = old
        } else {
            zoom.fadeAll = true
        }
        return zoom
    }
}

/// The ring geometry for a given view size.
struct SunburstGeometry {
    let center: CGPoint
    let outer: CGFloat
    let hole: CGFloat
    let ring: CGFloat

    init(size: CGSize) {
        center = CGPoint(x: size.width / 2, y: size.height / 2)
        outer = max(40, min(size.width, size.height) / 2 - 16)
        hole = outer * 0.27
        ring = (outer - hole) / CGFloat(SunburstLayout.rings)
    }

    /// The ring and turn fraction under a point; ring 0 is the center.
    func locate(_ point: CGPoint) -> (ring: Int, fraction: Double)? {
        let dx = point.x - center.x, dy = point.y - center.y
        let distance = (dx * dx + dy * dy).squareRoot()
        if distance > outer { return nil }
        if distance < hole { return (0, 0) }
        var angle = atan2(Double(dx), Double(-dy))
        if angle < 0 { angle += 2 * .pi }
        return (Int((distance - hole) / ring) + 1, angle / (2 * .pi))
    }
}

/// Keeps the last layout, so hovering doesn't recompute it. A class, so updating it doesn't redraw.
final class LayoutCache {
    private var layout: SunburstLayout?
    private var version = -1

    func layout(for root: Node, version: Int) -> SunburstLayout {
        if let layout, layout.root === root, self.version == version { return layout }
        let fresh = SunburstLayout(root: root)
        layout = fresh
        self.version = version
        return fresh
    }
}

/// The interactive map: hover to see what an arc is, click a folder to open it, click the center to go up,
/// drag an arc to the collector.
struct SunburstView: View {
    @Bindable var session: ScanSession
    let root: Node
    @Environment(\.colorScheme) private var colorScheme
    @Local private var cache = LayoutCache()
    @Local private var zoom = ZoomTransition()
    @Local private var hoveredGroup: Segment?
    @Local private var animating = false

    var body: some View {
        GeometryReader { proxy in
            let geometry = SunburstGeometry(size: proxy.size)
            let layout = cache.layout(for: root, version: session.version)
            ZStack {
                TimelineView(.animation(paused: !animating)) { timeline in
                    let t = zoom.progress(at: timeline.date)
                    Canvas(rendersAsynchronously: false) { context, _ in
                        draw(layout, in: &context, geometry: geometry, t: t)
                    }
                }
                .contentShape(Circle().inset(by: 16))
                .onContinuousHover(coordinateSpace: .local) { phase in
                    switch phase {
                    case .active(let point): hover(at: point, layout: layout, geometry: geometry)
                    case .ended: clearHover()
                    }
                }
                .onTapGesture(coordinateSpace: .local) { point in
                    click(at: point, layout: layout, geometry: geometry)
                }
                .onDrag {
                    guard let node = session.hovered, session.canCollect(node) else { return NSItemProvider() }
                    return NSItemProvider(object: node.path as NSString)
                }
                .contextMenu {
                    if let node = session.hovered, node.kind != .hidden {
                        NodeMenu(session: session, nodes: [node])
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Map of \(session.name(of: root))")
                .accessibilityValue(Format.bytes(root.size))

                CenterBadge(session: session, root: root, group: hoveredGroup, diameter: geometry.hole * 2 - 10)
                    .position(geometry.center)
            }
        }
        .onChange(of: ObjectIdentifier(root)) { oldValue, _ in
            startZoom()
        }
        .onAppear { previousRoot = root }
    }

    @Local private var previousRoot: Node?

    private func startZoom() {
        zoom = ZoomTransition.between(previousRoot, root)
        previousRoot = root
        hoveredGroup = nil
        animating = true
        DispatchQueue.main.asyncAfter(deadline: .now() + ZoomTransition.duration + 0.05) {
            if Date().timeIntervalSince(zoom.began) >= ZoomTransition.duration { animating = false }
        }
    }

    // MARK: Drawing

    private func draw(_ layout: SunburstLayout, in context: inout GraphicsContext, geometry g: SunburstGeometry, t: Double) {
        let dark = colorScheme == .dark
        let separator = Color(nsColor: .windowBackgroundColor)
        let shift = zoom.shift * (1 - t)
        let lit = session.hovered
        let moving = t < 1
        let collected = Set(session.collected.map(\.id))

        for segment in layout.segments {
            let ring = Double(segment.depth) + shift
            var inner = g.hole + CGFloat(ring - 1) * g.ring
            let outerRadius = inner + g.ring
            if outerRadius <= g.hole + 0.5 || inner >= g.outer { continue }
            inner = max(inner, g.hole)

            var start = segment.start, end = segment.end
            if moving {
                start = (zoom.alpha + zoom.beta * start) * (1 - t) + start * t
                end = (zoom.alpha + zoom.beta * end) * (1 - t) + end * t
                start = max(start, 0)
                end = min(end, 1)
                if end <= start { continue }
            }

            var opacity = 1.0
            if moving, let focus = zoom.focus, !(segment.node?.isDescendant(of: focus) ?? segment.parent?.isDescendant(of: focus) ?? false) {
                opacity = t
            }
            if moving, zoom.fadeAll { opacity = t }
            if moving, segment.depth == 0 { opacity = min(opacity, 1 - t) }

            let isLit: Bool
            if let lit, !moving {
                isLit = segment.node.map { $0.isDescendant(of: lit) } ?? false
            } else {
                isLit = false
            }
            let isGroupLit = hoveredGroup.map { $0.parent === segment.parent && $0.start == segment.start && segment.isGroup } ?? false
            if lit != nil && !isLit && !moving && segment.depth > 0 { opacity *= 0.72 }

            // Collected items fade back, so you can see what's left.
            if !collected.isEmpty, Self.isCollected(segment, in: collected) { opacity *= 0.28 }

            let path = Self.arc(center: g.center, inner: inner, outer: min(outerRadius, g.outer), start: start, end: end)
            context.opacity = opacity
            context.fill(path, with: .color(Palette.color(for: segment, dark: dark, lit: isLit || isGroupLit)))
            context.stroke(path, with: .color(separator), lineWidth: end - start > 0.01 ? 1.2 : 0.6)
        }
        context.opacity = 1
    }

    private static func isCollected(_ segment: Segment, in collected: Set<ObjectIdentifier>) -> Bool {
        var node: Node? = segment.node ?? segment.parent
        while let n = node {
            if collected.contains(n.id) { return true }
            node = n.parent
        }
        return false
    }

    static func arc(center: CGPoint, inner: CGFloat, outer: CGFloat, start: Double, end: Double) -> Path {
        let a0 = Angle.radians(-.pi / 2 + start * 2 * .pi)
        let a1 = Angle.radians(-.pi / 2 + end * 2 * .pi)
        var path = Path()
        if end - start >= 0.9999 {
            path.addEllipse(in: CGRect(x: center.x - outer, y: center.y - outer, width: outer * 2, height: outer * 2))
            path.addEllipse(in: CGRect(x: center.x - inner, y: center.y - inner, width: inner * 2, height: inner * 2))
            return path.normalized(eoFill: true)
        }
        path.addArc(center: center, radius: outer, startAngle: a0, endAngle: a1, clockwise: false)
        path.addArc(center: center, radius: inner, startAngle: a1, endAngle: a0, clockwise: true)
        path.closeSubpath()
        return path
    }

    // MARK: Pointer

    private func segment(at point: CGPoint, layout: SunburstLayout, geometry: SunburstGeometry) -> Segment? {
        guard !animating, let spot = geometry.locate(point), spot.ring > 0 else { return nil }
        return layout.segments.first { $0.depth == spot.ring && $0.start <= spot.fraction && spot.fraction < $0.end }
    }

    private func hover(at point: CGPoint, layout: SunburstLayout, geometry: SunburstGeometry) {
        let found = segment(at: point, layout: layout, geometry: geometry)
        if let node = found?.node {
            if session.hovered !== node { session.hovered = node }
            if hoveredGroup != nil { hoveredGroup = nil }
        } else if let found, found.isGroup {
            if session.hovered != nil { session.hovered = nil }
            hoveredGroup = found
        } else {
            clearHover()
        }
    }

    private func clearHover() {
        if session.hovered != nil { session.hovered = nil }
        if hoveredGroup != nil { hoveredGroup = nil }
    }

    private func click(at point: CGPoint, layout: SunburstLayout, geometry: SunburstGeometry) {
        guard let found = segment(at: point, layout: layout, geometry: geometry) else { return }
        if let node = found.node {
            if node.isFolder {
                session.open(node)
            } else if node.kind == .file, let parent = node.parent {
                // Show a file in its folder, selected in the list.
                if parent !== session.current { session.open(parent) }
                session.selection = [node.id]
            }
        } else if let parent = found.parent, parent !== session.current {
            session.open(parent)
        }
    }
}

/// The glass disc in the middle of the map: what's under the pointer, or the folder you're in.
/// Click it to go up a level.
struct CenterBadge: View {
    let session: ScanSession
    let root: Node
    let group: Segment?
    let diameter: CGFloat

    var body: some View {
        // Sizes change after a deletion; nodes aren't observable, the session's version is.
        let _ = session.version
        let shown = session.hovered
        Button {
            session.goUp()
        } label: {
            VStack(spacing: 3) {
                if let group {
                    title("\(Format.count(group.groupCount)) smaller items")
                    size(group.size)
                    detail(Format.percent(Double(group.size) / Double(max(root.size, 1))))
                } else if let shown {
                    title(session.name(of: shown))
                    size(shown.size)
                    detail(shown.isFolder
                           ? "\(Format.items(shown.items)) · \(Format.percent(Double(shown.size) / Double(max(root.size, 1))))"
                           : Format.percent(Double(shown.size) / Double(max(root.size, 1))))
                } else {
                    if root.parent != nil {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                    title(session.name(of: root))
                    size(root.size)
                    detail(Format.items(root.items))
                }
            }
            .padding(diameter * 0.12)
            .frame(width: max(diameter, 60), height: max(diameter, 60))
            .contentShape(Circle())
            .glassSurface(in: Circle(), interactive: root.parent != nil)
        }
        .buttonStyle(.plain)
        .disabled(root.parent == nil)
        .help(root.parent == nil ? "" : "Go up to the enclosing folder")
        .animation(.snappy(duration: 0.18), value: shown.map(ObjectIdentifier.init))
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.system(size: max(11, diameter * 0.075), weight: .semibold))
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.7)
    }

    private func size(_ bytes: Int64) -> some View {
        Text(Format.bytes(bytes))
            .font(.system(size: max(15, diameter * 0.13), weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText())
    }

    private func detail(_ text: String) -> some View {
        Text(text)
            .font(.system(size: max(10, diameter * 0.058)))
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }
}
