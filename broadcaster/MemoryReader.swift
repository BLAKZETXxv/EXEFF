import Foundation
import Darwin

/// Reads another process' memory through a task port.
final class MemoryReader {
    private(set) var pid: pid_t = 0
    private(set) var task: mach_port_t = 0
    private(set) var mainImage: UInt64 = 0
    private(set) var mainImageSize: UInt64 = 0
    private(set) var slide: UInt64 = 0
    private var pageSize: UInt64 = 0x4000

    static let shared = MemoryReader()

    func attach() -> Bool {
        guard task == 0 else { return true }
        guard let found = findFreeFire() else {
            Log.d("attach: Free Fire process not found")
            return false
        }
        var t: mach_port_t = 0
        let kr = task_for_pid(mach_task_self_, found, &t)
        guard kr == KERN_SUCCESS, t != 0 else {
            Log.d("attach: task_for_pid failed kr=\(kr)")
            return false
        }
        pid = found
        task = t
        guard let (base, size) = firstExecutableRegion() else {
            Log.d("attach: no executable region")
            return false
        }
        mainImage = base
        mainImageSize = size
        guard readU32(base) == 0xFEEDFACF else {
            Log.d("attach: bad mach magic at 0x\(String(base, radix: 16))")
            return false
        }
        slide = base &- 0x100000000
        Log.d("attach: ok pid=\(pid) base=0x\(String(base, radix: 16)) size=0x\(String(size, radix: 16))")
        return true
    }

    func detach() {
        if task != 0 { mach_port_deallocate(mach_task_self_, task) }
        task = 0
        pid = 0
        mainImage = 0
    }

    private func findFreeFire() -> pid_t? {
        let want = ["freefire", "garena", "com.dts"]
        var pids = [pid_t](repeating: 0, count: 4096)
        let n = proc_listpids(UInt32(PROC_ALL_PIDS), 0, &pids,
                              Int32(MemoryLayout<pid_t>.size * pids.count))
        guard n > 0 else { return nil }
        let count = Int(n) / MemoryLayout<pid_t>.size
        for i in 0..<count {
            let p = pids[i]
            guard p > 0, p != getpid() else { continue }
            var buf = [CChar](repeating: 0, count: 4 * MAXPATHLEN)
            guard proc_pidpath(p, &buf, UInt32(buf.count)) > 0 else { continue }
            let path = String(cString: buf).lowercased()
            if want.contains(where: { path.contains($0) }) { return p }
        }
        return nil
    }

    private func firstExecutableRegion() -> (UInt64, UInt64)? {
        var addr: UInt64 = 0x100000000
        for _ in 0..<512 {
            var info = vm_region_submap_info_64()
            var size: mach_vm_size_t = 0
            var depth: natural_t = 0
            var count = mach_msg_type_number_t(MemoryLayout<vm_region_submap_info_64>.size / 4)
            let kr = withUnsafeMutablePointer(to: &info) { ptr -> kern_return_t in
                ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    mach_vm_region_recurse(task, &addr, &size, &depth, $0, &count)
                }
            }
            guard kr == KERN_SUCCESS, size > 0 else { return nil }
            if info.is_submap == 0,
               info.protection & UInt32(VM_PROT_EXECUTE) != 0,
               size > 1_000_000 {
                return (addr, UInt64(size))
            }
            addr = addr &+ size
        }
        return nil
    }

    func read(_ addr: UInt64, _ len: Int) -> Data? {
        guard task != 0, addr != 0, len > 0 else { return nil }
        var out = Data(count: len)
        var readBytes: mach_vm_size_t = 0
        let kr = out.withUnsafeMutableBytes { raw -> kern_return_t in
            mach_vm_read_overwrite(task, addr, mach_vm_size_t(len),
                                   UInt64(UInt(bitPattern: raw.baseAddress!)), &readBytes)
        }
        guard kr == KERN_SUCCESS, readBytes == mach_vm_size_t(len) else { return nil }
        return out
    }

    func readU32(_ addr: UInt64) -> UInt32? {
        guard let d = read(addr, 4) else { return nil }
        return d.withUnsafeBytes { $0.load(as: UInt32.self) }
    }

    func readU64(_ addr: UInt64) -> UInt64? {
        guard let d = read(addr, 8) else { return nil }
        return d.withUnsafeBytes { $0.load(as: UInt64.self) }
    }

    func readVec3(_ addr: UInt64) -> Vec3? {
        guard let d = read(addr, 12) else { return nil }
        return d.withUnsafeBytes { r in
            Vec3(x: r.load(fromByteOffset: 0, as: Float.self),
                 y: r.load(fromByteOffset: 4, as: Float.self),
                 z: r.load(fromByteOffset: 8, as: Float.self))
        }
    }

    func readMat4(_ addr: UInt64) -> Mat4? {
        guard let d = read(addr, 64) else { return nil }
        var a = [Float](repeating: 0, count: 16)
        d.withUnsafeBytes { r in
            for i in 0..<16 { a[i] = r.load(fromByteOffset: i * 4, as: Float.self) }
        }
        return Mat4(a)
    }

    /// Resolve a pointer chain: base + offsets[0] -> deref -> + offsets[1] ...
    func chain(_ base: UInt64, _ offsets: [Int64]) -> UInt64? {
        var cur = base
        for (i, off) in offsets.enumerated() {
            let addr = cur &+ UInt64(bitPattern: off)
            if i == offsets.count - 1 { return addr }
            guard let next = readU64(addr), next > 0x100000000 else { return nil }
            cur = next
        }
        return nil
    }
}