import AppKit

/// Just enough of a Windows .exe/.dll reader to know what a game needs: 32 or 64 bit,
/// which graphics API it uses, its icon and its product name.
struct PEFile {
    let data: Data
    let is64: Bool
    private let sections: [(va: Int, size: Int, raw: Int)]
    private let dirs: Int       // file offset of the data directories
    private let dirCount: Int

    init?(_ url: URL) {
        guard let d = try? Data(contentsOf: url, options: .alwaysMapped), d.count > 0x100,
              d[0] == 0x4D, d[1] == 0x5A else { return nil }
        data = d
        func u16(_ o: Int) -> Int { o >= 0 && o + 2 <= d.count ? Int(d[o]) | Int(d[o + 1]) << 8 : 0 }
        func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
        let pe = u32(0x3C)
        guard u32(pe) == 0x4550 else { return nil }
        let nSections = u16(pe + 6), optSize = u16(pe + 20), opt = pe + 24
        is64 = u16(opt) == 0x20B
        dirs = opt + (is64 ? 112 : 96)
        dirCount = u32(dirs - 4)
        var s: [(Int, Int, Int)] = []
        for i in 0..<min(nSections, 96) {
            let o = opt + optSize + i * 40
            s.append((u32(o + 12), max(u32(o + 8), u32(o + 16)), u32(o + 20)))
        }
        sections = s.map { (va: $0.0, size: $0.1, raw: $0.2) }
    }

    private func u16(_ o: Int) -> Int { o >= 0 && o + 2 <= data.count ? Int(data[o]) | Int(data[o + 1]) << 8 : 0 }
    private func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }

    private func offset(_ rva: Int) -> Int? {
        for s in sections where rva >= s.va && rva < s.va + s.size { return s.raw + rva - s.va }
        return nil
    }
    private func directory(_ i: Int) -> Int? {
        guard i < dirCount else { return nil }
        let rva = u32(dirs + i * 8)
        return rva == 0 ? nil : offset(rva)
    }
    private func cString(_ rva: Int) -> String? {
        guard let o = offset(rva), o < data.count else { return nil }
        var bytes: [UInt8] = []
        var i = o
        while i < data.count, data[i] != 0, bytes.count < 260 { bytes.append(data[i]); i += 1 }
        return String(bytes: bytes, encoding: .ascii)
    }

    /// Lowercased names of every DLL the file links to, including delay-loaded ones.
    var imports: Set<String> {
        var out = Set<String>()
        for (dir, stride, nameAt) in [(1, 20, 12), (13, 32, 4)] {
            guard var o = directory(dir) else { continue }
            for _ in 0..<512 {
                let name = u32(o + nameAt)
                if name == 0 { break }
                if let s = cString(name) { out.insert(s.lowercased()) }
                o += stride
            }
        }
        return out
    }

    // MARK: resources

    private func resource(type: Int, id: Int? = nil) -> Data? {
        guard let base = directory(2) else { return nil }
        func child(_ table: Int, _ want: Int?) -> Int? {
            let n = u16(table + 12) + u16(table + 14)
            for i in 0..<min(n, 4096) {
                let e = table + 16 + i * 8
                if want == nil || u32(e) == want { return u32(e + 4) }
            }
            return nil
        }
        guard let t = child(base, type), t & 0x8000_0000 != 0,
              let n = child(base + (t & 0x7FFF_FFFF), id), n & 0x8000_0000 != 0,
              let l = child(base + (n & 0x7FFF_FFFF), nil), l & 0x8000_0000 == 0,
              let o = offset(u32(base + l)) else { return nil }
        let size = u32(base + l + 4)
        guard size > 0, o + size <= data.count else { return nil }
        return data.subdata(in: o..<(o + size))
    }

    /// The largest icon in the file.
    var icon: NSImage? {
        guard let group = resource(type: 14), group.count >= 6 else { return nil }
        let n = Int(group[4]) | Int(group[5]) << 8
        var best: (score: Int, entry: Int)?
        for i in 0..<n where 6 + i * 14 + 14 <= group.count {
            let e = 6 + i * 14
            let w = group[e] == 0 ? 256 : Int(group[e])
            let score = w * 100 + Int(group[e + 6])
            if best == nil || score > best!.score { best = (score, e) }
        }
        guard let e = best?.entry,
              let image = resource(type: 3, id: Int(group[e + 12]) | Int(group[e + 13]) << 8) else { return nil }
        var ico = Data([0, 0, 1, 0, 1, 0])
        ico.append(group.subdata(in: e..<(e + 8)))
        withUnsafeBytes(of: UInt32(image.count).littleEndian) { ico.append(contentsOf: $0) }
        withUnsafeBytes(of: UInt32(22).littleEndian) { ico.append(contentsOf: $0) }
        ico.append(image)
        return NSImage(data: ico)
    }

    /// ProductName or FileDescription from the version resource.
    var productName: String? {
        guard let v = resource(type: 16) else { return nil }
        for key in ["ProductName", "FileDescription"] {
            guard let k = (key + "\0").data(using: .utf16LittleEndian), let r = v.range(of: k) else { continue }
            var i = r.upperBound
            while i + 1 < v.endIndex, v[i] == 0, v[i + 1] == 0 { i += 2 }
            var chars: [UInt16] = []
            while i + 1 < v.endIndex, chars.count < 120 {
                let c = UInt16(v[i]) | UInt16(v[i + 1]) << 8
                if c == 0 { break }
                chars.append(c); i += 2
            }
            let s = String(decoding: chars, as: UTF16.self).trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { return s }
        }
        return nil
    }
}

/// Reads the target out of a Windows .lnk shortcut.
func shortcutTarget(_ url: URL) -> String? {
    guard let d = try? Data(contentsOf: url), d.count > 0x4C, d[0] == 0x4C else { return nil }
    func u16(_ o: Int) -> Int { o + 2 <= d.count ? Int(d[o]) | Int(d[o + 1]) << 8 : 0 }
    func u32(_ o: Int) -> Int { u16(o) | u16(o + 2) << 16 }
    let flags = u32(0x14)
    var o = 0x4C
    if flags & 1 != 0 { o += 2 + u16(o) }
    guard flags & 2 != 0, o + 28 <= d.count, u32(o + 8) & 1 != 0 else { return nil }
    if u32(o + 4) >= 0x24, u32(o + 28) != 0 {
        var i = o + u32(o + 28), chars: [UInt16] = []
        while i + 1 < d.count, u16(i) != 0 { chars.append(UInt16(u16(i))); i += 2 }
        if !chars.isEmpty { return String(decoding: chars, as: UTF16.self) }
    }
    var i = o + u32(o + 16), bytes: [UInt8] = []
    while i < d.count, d[i] != 0 { bytes.append(d[i]); i += 1 }
    return bytes.isEmpty ? nil : String(bytes: bytes, encoding: .windowsCP1252)
}
