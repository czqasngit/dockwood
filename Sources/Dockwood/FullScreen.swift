import AppKit

/// Tells whether the main screen is currently showing a full-screen space.
/// visibleFrame still reports the Dock's height in full screen, so public API can't tell; use SkyLight's space type instead (4 = full screen).
/// Returns false when the interface is unavailable, which falls back to always showing.
enum FullScreen {
    private typealias Connection = @convention(c) () -> Int32
    private typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    private static let api: (Connection, CopySpaces)? = {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let a = dlsym(h, "SLSMainConnectionID"), let b = dlsym(h, "SLSCopyManagedDisplaySpaces") else { return nil }
        return (unsafeBitCast(a, to: Connection.self), unsafeBitCast(b, to: CopySpaces.self))
    }()

    static func isActive(on screen: NSScreen) -> Bool {
        guard let api, let displays = api.1(api.0())?.takeRetainedValue() as? [[String: Any]] else { return false }
        var uuid: String?
        if let n = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
           let u = CGDisplayCreateUUIDFromDisplayID(n)?.takeRetainedValue() { uuid = CFUUIDCreateString(nil, u) as String }
        let d = displays.first { $0["Display Identifier"] as? String == uuid } ?? displays.first
        return (d?["Current Space"] as? [String: Any])?["type"] as? Int == 4
    }
}
