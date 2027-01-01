import AppKit

/// A window on screen, in screen-local coordinates with the origin at the bottom left
struct WindowFrame { let id: Int, rect: CGRect }

/// The top edge of a window. `spans` are the visible parts, for falling particles to land on; none when other windows cover it
struct Ledge { let id: Int, y: Double, left: Double, width: Double, spans: [ClosedRange<Double>]; var vx = 0.0, vy = 0.0 }

/// Reads window positions only: no titles, no contents, no permission needed
enum WindowReader {
    /// Front to back; nil when the system doesn't answer, which doesn't mean that the windows are gone
    static func read(screen f: CGRect) -> [WindowFrame]? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return nil }
        let me = Int(ProcessInfo.processInfo.processIdentifier)
        return list.compactMap { w in
            guard let layer = w[kCGWindowLayer as String] as? Int, layer == 0 || layer == 3, w[kCGWindowOwnerPID as String] as? Int != me,
                  (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.5, let id = w[kCGWindowNumber as String] as? Int,
                  let d = w[kCGWindowBounds as String], let b = CGRect(dictionaryRepresentation: d as! CFDictionary) else { return nil }
            return WindowFrame(id: id, rect: CGRect(x: b.minX - f.minX, y: f.height - b.maxY, width: b.width, height: b.height))
        }
    }
}

/// Snow, icicles and water on the top edges of windows. They follow the window, get shaken off by fast moves
/// and drop when the window closes.
final class WindowLedges {
    let layer = CALayer()
    private(set) var ledges: [Ledge] = []
    /// Something moved recently, so positions should be read every frame
    private(set) var isMoving = false
    /// How far ahead to place things on a moving window. What we draw now appears a frame later, when the window has moved on.
    var lead = 1.0 / 60
    var trees = Trees.few, cursor: CGPoint?
    /// Top of the usable screen
    var ceiling = Double.infinity

    private final class Item {
        let id: Int, holder = CALayer(), mask = CAShapeLayer(), surface = DockSurface(corner: 14, drips: 0.62)
        var rect = CGRect.zero, spans: [ClosedRange<Double>] = [], speed = 0.0, still = 1.0, v = CGVector.zero, shown = CGPoint.zero
        init(_ id: Int) { self.id = id; holder.addSublayer(surface.layer); holder.mask = mask }
    }
    private var items: [Item] = []

    private struct Clump { let layer: CALayer; var x = 0.0, y = 0.0, vx = 0.0, vy = 0.0, life = 0.0 }
    private var clumps: [Clump] = [], next = 0
    private let scale: Double
    private static let base = 80.0 // room below the edge inside each holder
    private static let limit = 8

    init(scale: Double) {
        self.scale = scale
        for _ in 0..<110 {
            let l = CALayer()
            l.backgroundColor = CGColor(srgbRed: 0.97, green: 0.985, blue: 1, alpha: 1)
            l.borderColor = CGColor(srgbRed: 0.62, green: 0.74, blue: 0.9, alpha: 0.7); l.borderWidth = 0.5; l.isHidden = true
            layer.addSublayer(l)
            clumps.append(Clump(layer: l))
        }
    }

    func clear() {
        items.forEach { $0.holder.removeFromSuperlayer() }
        items = []; ledges = []; isMoving = false
    }

    /// Where each window's top edge can be seen; covered windows are listed without spans
    static func visibleSpans(_ windows: [WindowFrame], width: Double, floor: Double) -> [(window: WindowFrame, spans: [ClosedRange<Double>])] {
        var out: [(window: WindowFrame, spans: [ClosedRange<Double>])] = [], seen = 0
        for (i, w) in windows.enumerated() where w.rect.width >= 180 && w.rect.height >= 110 && w.rect.maxY > floor {
            var free = [max(0, w.rect.minX)...max(max(0, w.rect.minX), min(width, w.rect.maxX))]
            for o in windows[..<i] where o.rect.minY < w.rect.maxY - 4 && o.rect.maxY > w.rect.maxY - 1 {
                free = free.flatMap { s -> [ClosedRange<Double>] in
                    if o.rect.maxX <= s.lowerBound || o.rect.minX >= s.upperBound { return [s] }
                    var r: [ClosedRange<Double>] = []
                    if o.rect.minX > s.lowerBound { r.append(s.lowerBound...o.rect.minX) }
                    if o.rect.maxX < s.upperBound { r.append(o.rect.maxX...s.upperBound) }
                    return r
                }
            }
            free.removeAll { $0.upperBound - $0.lowerBound < 24 }
            if free.isEmpty || seen == limit { out.append((w, [])) } else { out.append((w, free)); seen += 1 }
        }
        return out
    }

    /// `windows` is nil on frames where the positions were not read again
    func update(dt: Double, windows: [WindowFrame]?, elapsed: Double, width: Double, floor: Double, weather: Weather, density: Density, depth: Double) {
        if let windows { place(Self.visibleSpans(windows, width: width, floor: floor), elapsed) }
        for i in items where !i.spans.isEmpty { // behind other windows the snow just waits
            i.surface.depth = depth; i.surface.trees = trees; i.surface.room = ceiling - i.rect.maxY
            i.surface.cursor = cursor.map { CGPoint(x: $0.x - i.shown.x, y: $0.y - i.shown.y + Self.base) }
            i.surface.update(dt: dt, weather: weather, density: density)
        }
        for i in clumps.indices where clumps[i].life > 0 {
            clumps[i].life -= dt; clumps[i].vy -= 620 * dt
            clumps[i].x += clumps[i].vx * dt; clumps[i].y += clumps[i].vy * dt
            clumps[i].layer.position = CGPoint(x: clumps[i].x, y: clumps[i].y)
            clumps[i].layer.opacity = Float(min(1, clumps[i].life * 2.5))
            if clumps[i].life <= 0 || clumps[i].y < 0 { clumps[i].life = 0; clumps[i].layer.isHidden = true }
        }
    }

    private func place(_ all: [(window: WindowFrame, spans: [ClosedRange<Double>])], _ dt: Double) {
        // A window that gets covered keeps its snow for when it comes back to the front
        let found = all.filter { f in !f.spans.isEmpty || items.contains { $0.id == f.window.id } }
        for i in items where !found.contains(where: { $0.window.id == i.id }) {
            crumble(i, 1)
            i.holder.removeFromSuperlayer()
        }
        items = found.map { f in
            let r = f.window.rect
            let i = items.first { $0.id == f.window.id } ?? {
                let n = Item(f.window.id)
                n.rect = r
                n.surface.setScale(scale)
                layer.insertSublayer(n.holder, at: 0)
                return n
            }()
            let moved = hypot(r.minX - i.rect.minX, r.maxY - i.rect.maxY)
            i.still = moved > 0.5 ? 0 : i.still + dt
            i.speed = i.speed * 0.6 + 0.4 * moved / max(dt, 0.004)
            // Gentle moves keep the snow; quick ones shake it off
            if i.speed > 420, moved > 0.5 { crumble(i, min(0.5, (i.speed - 420) / 900 * 4 * dt)) }
            // Follow the speed closely, but even out the uneven rhythm of mouse events
            let v = CGVector(dx: (r.minX - i.rect.minX) / max(dt, 0.004), dy: (r.maxY - i.rect.maxY) / max(dt, 0.004))
            if moved < 0.01 || dt > 0.1 { i.v = .zero } else { i.v = CGVector(dx: mix(i.v.dx, v.dx, 0.6), dy: mix(i.v.dy, v.dy, 0.6)) }
            i.shown = CGPoint(x: r.minX + i.v.dx * lead, y: r.maxY + i.v.dy * lead)
            i.rect = r; i.spans = f.spans
            i.surface.setGround(Ground(minX: 0, maxX: r.width, y: Self.base, isDock: true))
            i.holder.position = CGPoint(x: i.shown.x, y: i.shown.y - Self.base)
            let p = CGMutablePath()
            for s in f.spans { p.addRect(CGRect(x: s.lowerBound - r.minX, y: -20, width: s.upperBound - s.lowerBound, height: Self.base + 120)) }
            i.mask.path = p
            i.holder.isHidden = f.spans.isEmpty
            return i
        }
        isMoving = items.contains { $0.still < 0.6 }
        ledges = items.map { i in
            let d = i.shown.x - i.rect.minX
            return Ledge(id: i.id, y: i.shown.y, left: i.shown.x, width: i.rect.width, spans: i.spans.map { $0.lowerBound + d...$0.upperBound + d }, vx: i.v.dx, vy: i.v.dy)
        }
    }

    /// Part of the snow comes loose and falls
    private func crumble(_ i: Item, _ share: Double) {
        for s in i.spans {
            let n = Double(s.upperBound - s.lowerBound) / 16 * share * min(1, i.surface.fullness * 1.5)
            for _ in 0..<Int(n + .random(in: 0...1)) {
                let x = Double.random(in: s), h = i.surface.snowHeight(at: x - i.rect.minX)
                guard h > 0.8 else { continue }
                let c = next, d = Double.random(in: 2...min(8, 3 + h))
                next = (next + 1) % clumps.count
                clumps[c].x = x; clumps[c].y = i.rect.maxY + h / 2; clumps[c].vx = .random(in: -25...25); clumps[c].vy = .random(in: -20...40); clumps[c].life = .random(in: 0.7...1.5)
                clumps[c].layer.bounds = CGRect(x: 0, y: 0, width: d * 1.2, height: d); clumps[c].layer.cornerRadius = d / 2; clumps[c].layer.isHidden = false
            }
        }
        i.surface.shake(share)
    }

    func snowHeight(id: Int, x: Double) -> Double { items.first { $0.id == id }.map { $0.surface.snowHeight(at: x - $0.rect.minX) } ?? 0 }
    func press(id: Int, x: Double) { items.first { $0.id == id }.map { $0.surface.press(x: x - $0.rect.minX) } }
    func water(id: Int, x: Double) { items.first { $0.id == id }.map { $0.surface.water(x: x - $0.rect.minX) } }
    func hit(_ kind: Weather, id: Int, x: Double) { items.first { $0.id == id }.map { $0.surface.hit(kind, x: x - $0.rect.minX) } }
}
