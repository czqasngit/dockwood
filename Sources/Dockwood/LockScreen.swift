import AppKit

/// Puts windows into a private window-server space that sits above the lock screen.
/// Undocumented SkyLight calls; `isAvailable` is false if a future macOS drops them.
enum LockScreen {
    private typealias Connection = @convention(c) () -> Int32
    private typealias Create = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias SetLevel = @convention(c) (Int32, Int32, Int32) -> Int32
    private typealias Show = @convention(c) (Int32, CFArray) -> Int32
    private typealias AddWindows = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32

    /// The lock screen itself is at 300; notifications shown on top of it are at 400
    private static let level: Int32 = 400

    private static let space: (connection: Int32, id: Int32, add: AddWindows)? = {
        guard let h = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY),
              let a = dlsym(h, "SLSMainConnectionID"), let b = dlsym(h, "SLSSpaceCreate"), let c = dlsym(h, "SLSSpaceSetAbsoluteLevel"),
              let d = dlsym(h, "SLSShowSpaces"), let e = dlsym(h, "SLSSpaceAddWindowsAndRemoveFromSpaces") else { return nil }
        let connection = unsafeBitCast(a, to: Connection.self)()
        let id = unsafeBitCast(b, to: Create.self)(connection, 1, 0)
        guard id != 0 else { return nil }
        _ = unsafeBitCast(c, to: SetLevel.self)(connection, id, level)
        _ = unsafeBitCast(d, to: Show.self)(connection, [id] as CFArray)
        return (connection, id, unsafeBitCast(e, to: AddWindows.self))
    }()

    static var isAvailable: Bool { space != nil }

    static func raise(_ window: NSWindow) {
        guard let space else { return }
        _ = space.add(space.connection, space.id, [window.windowNumber] as CFArray, 7)
    }
}
