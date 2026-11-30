import Foundation

/// Byte-pattern (AOB) scanner with `??` wildcards, e.g. "1F 20 03 D5 ?? ?? ?? ?? E0 03".
struct PatternScanner {

    struct Pattern {
        let bytes: [UInt8]
        let mask: [Bool]

        init?(_ text: String) {
            var b: [UInt8] = []
            var m: [Bool] = []
            for token in text.split(separator: " ") {
                if token == "??" || token == "?" {
                    b.append(0); m.append(false)
                } else if let v = UInt8(token, radix: 16) {
                    b.append(v); m.append(true)
                } else {
                    return nil
                }
            }
            guard b.count >= 6 else { return nil }
            bytes = b; mask = m
        }
    }

    /// Scans `buffer` and returns the absolute address of the first match.
    static func scan(_ buffer: Data, base: UInt64, pattern: Pattern) -> UInt64? {
        let n = buffer.count
        let pn = pattern.bytes.count
        guard n > pn else { return nil }
        return buffer.withUnsafeBytes { raw -> UInt64? in
            guard let p = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return nil }
            var i = 0
            let limit = n - pn
            while i < limit {
                var ok = true
                var j = 0
                while j < pn {
                    if pattern.mask[j] && p[i + j] != pattern.bytes[j] { ok = false; break }
                    j += 1
                }
                if ok { return base &+ UInt64(i) }
                i += 1
            }
            return nil
        }
    }
}