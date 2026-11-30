import Foundation
import CoreGraphics

/// Posts synthetic touch events into the system HID stream.
final class HIDInjector {
    static let shared = HIDInjector()

    private typealias CreateClientFn = @convention(c) (CFAllocator?, UInt32, CFDictionary?) -> UnsafeMutableRawPointer?
    private typealias CreateFingerFn = @convention(c) (CFAllocator?, UInt64, UInt32, UInt32,
                                                      Double, Double, Double, Double, Double,
                                                      Double, Bool, UInt32) -> UnsafeMutableRawPointer?
    private typealias SetFloatFn = @convention(c) (UnsafeMutableRawPointer?, UInt32, Double) -> Void
    private typealias SetIntFn = @convention(c) (UnsafeMutableRawPointer?, UInt32, Int64) -> Void
    private typealias DispatchFn = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void
    private typealias SetSenderFn = @convention(c) (UnsafeMutableRawPointer?, UInt64) -> Void

    private var client: UnsafeMutableRawPointer?
    private var createFinger: CreateFingerFn?
    private var setFloat: SetFloatFn?
    private var setInt: SetIntFn?
    private var dispatch: DispatchFn?
    private var setSender: SetSenderFn?

    private let fieldX: UInt32 = 0xB0004
    private let fieldY: UInt32 = 0xB0005
    private let fieldIntegrated: UInt32 = 0xB000B

    var available: Bool { client != nil }

    func start() {
        guard client == nil else { return }
        let h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY)
        guard let h = h else { Log.d("hid: IOKit dlopen failed"); return }

        func sym<T>(_ name: String, _ type: T.Type) -> T? {
            guard let p = dlsym(h, name) else { return nil }
            return unsafeBitCast(p, to: T.self)
        }

        let createClient = sym("IOHIDEventSystemClientCreateWithType", CreateClientFn.self)
            ?? sym("IOHIDEventSystemClientCreate", (@convention(c) (CFAllocator?) -> UnsafeMutableRawPointer?).self).map { f in
                { alloc, _, _ in f(alloc) } as CreateClientFn
            }
        createFinger = sym("IOHIDEventCreateDigitizerFingerEvent", CreateFingerFn.self)
        setFloat = sym("IOHIDEventSetFloatValue", SetFloatFn.self)
        setInt = sym("IOHIDEventSetIntegerValue", SetIntFn.self)
        dispatch = sym("IOHIDEventSystemClientDispatchEvent", DispatchFn.self)
        setSender = sym("IOHIDEventSetSenderID", SetSenderFn.self)

        guard let cc = createClient, createFinger != nil, dispatch != nil else {
            Log.d("hid: missing symbols")
            return
        }
        client = cc(kCFAllocatorDefault, 3, nil)
        Log.d("hid: client=\(client != nil)")
    }

    func stop() { client = nil }

    /// Point in normalized screen coordinates (0..1).
    func touch(_ p: CGPoint, down: Bool, index: UInt32 = 0) {
        guard let client = client, let cf = createFinger, let disp = dispatch else { return }
        let ts = mach_absolute_time()
        guard let ev = cf(kCFAllocatorDefault, ts, index, index,
                          Double(p.x), Double(p.y), 0, down ? 1 : 0, 0, 0, down, 0) else { return }
        setFloat?(ev, fieldX, Double(p.x))
        setFloat?(ev, fieldY, Double(p.y))
        setInt?(ev, fieldIntegrated, 1)
        setSender?(ev, 0x80000000)
        disp(client, ev)
    }

    func move(to p: CGPoint) { touch(p, down: true) }
    func lift(at p: CGPoint) { touch(p, down: false) }
}