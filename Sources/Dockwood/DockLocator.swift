import AppKit

/// Where the Dock is on screen (screen-local coordinates, origin at bottom left)
struct Ground: Equatable {
    var minX: Double, maxX: Double, y: Double
    var isDock: Bool
}

enum DockLocator {
    static func locate(on screen: NSScreen) -> Ground {
        let f = screen.frame
        let inset = screen.visibleFrame.minY - f.minY
        // Dock hidden or on the left/right: use the bottom of the screen as the ground
        guard inset > 12 else { return Ground(minX: 0, maxX: f.width, y: 0, isDock: false) }
        let y = inset - Metrics.topGap
        if let r = accessibilityRange() {
            return Ground(minX: r.0 - f.minX, maxX: r.1 - f.minX, y: y, isDock: true)
        }
        let w = min(estimatedWidth(dockHeight: inset), f.width - 16)
        return Ground(minX: (f.width - w) / 2, maxX: (f.width + w) / 2, y: y, isDock: true)
    }

    enum Metrics {
        /// Gap between the bottom of visibleFrame and the visible top edge of the Dock
        static let topGap = 2.5
    }

    /// With Accessibility permission, read the true left and right edges of the Dock's icon list
    private static func accessibilityRange() -> (Double, Double)? {
        guard AXIsProcessTrusted(),
              let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first
        else { return nil }
        let app = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(app, 0.2)
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXChildrenAttribute as CFString, &v) == .success,
              let list = (v as? [AXUIElement])?.first else { return nil }
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(list, kAXPositionAttribute as CFString, &p) == .success,
              AXUIElementCopyAttributeValue(list, kAXSizeAttribute as CFString, &s) == .success,
              let p, let s else { return nil }
        var pt = CGPoint.zero, sz = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &pt)
        AXValueGetValue(s as! AXValue, .cgSize, &sz)
        return sz.width > 40 ? (pt.x, pt.x + sz.width) : nil
    }

    /// Without permission, estimate the width from the number of icons.
    /// Handoff icons and minimized windows can't be counted this way.
    private static func estimatedWidth(dockHeight: Double) -> Double {
        let d = UserDefaults(suiteName: "com.apple.dock")
        func bundleIDs(_ key: String) -> [String] {
            (d?.array(forKey: key) as? [[String: Any]] ?? []).compactMap {
                ($0["tile-data"] as? [String: Any])?["bundle-identifier"] as? String
            }
        }
        let pinned = d?.array(forKey: "persistent-apps")?.count ?? 10
        let others = d?.array(forKey: "persistent-others")?.count ?? 1
        // Recents can repeat a pinned app, so count occurrences instead of deduplicating
        var shown = bundleIDs("persistent-apps") + ["com.apple.finder"]
        var extra = 0
        if d?.object(forKey: "show-recents") as? Bool ?? true {
            let recent = bundleIDs("recent-apps")
            shown += recent
            extra = recent.count
        }
        var slots = Dictionary(shown.map { ($0, 1) }, uniquingKeysWith: +)
        for a in NSWorkspace.shared.runningApplications where a.activationPolicy == .regular {
            let id = a.bundleIdentifier ?? ""
            if slots[id, default: 0] > 0 { slots[id]! -= 1 } else { extra += 1 }
        }
        let icons = Double(pinned + others + extra + 2) // plus Finder and Trash
        let pitch = max(dockHeight - 22, 20)
        let separators = extra > 0 ? 2.0 : 1.0
        return icons * pitch + separators * 30 + 24
    }
}
