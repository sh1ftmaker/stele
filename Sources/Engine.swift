import Darwin
import Foundation

/// How a game's graphics are drawn. People only ever see "Automatic" or "Try another way".
enum Way: String, Codable, CaseIterable, Identifiable {
    case metal, dxmt, dxvk, classic
    var id: String { rawValue }
    var label: String {
        switch self {
        case .metal: "Newest games"
        case .dxmt: "Modern games"
        case .dxvk: "Older games"
        case .classic: "Classic games"
        }
    }
    var technical: String {
        switch self {
        case .metal: "Apple D3DMetal"
        case .dxmt: "DXMT"
        case .dxvk: "DXVK"
        case .classic: "WineD3D"
        }
    }
}

/// Everything that touches the Windows side lives here. There is one Windows setup, kept in
/// Application Support, and the engine ships inside the app.
enum Engine {
    static let fm = FileManager.default
    static let version = Bundle.main.object(forInfoDictionaryKey: "SteleEngineVersion") as? String ?? "dev"
    static let root: URL = {
        if let p = ProcessInfo.processInfo.environment["STELE_ENGINE"] { return URL(fileURLWithPath: p) }
        return Bundle.main.resourceURL!.appendingPathComponent("engine")
    }()
    static let support: URL = {
        if let p = ProcessInfo.processInfo.environment["STELE_HOME"] { return URL(fileURLWithPath: p) }
        return fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Stele")
    }()
    static let prefix = support.appendingPathComponent("Windows")
    static let driveC = prefix.appendingPathComponent("drive_c")
    static let rules = support.appendingPathComponent("graphics-rules.txt")
    static let runningDir = support.appendingPathComponent("Running")
    static let downloads = support.appendingPathComponent("Downloads")
    static let logs = fm.urls(for: .libraryDirectory, in: .userDomainMask)[0].appendingPathComponent("Logs/Stele")
    static let steamDir = driveC.appendingPathComponent("Program Files (x86)/Steam")
    static let steamExe = steamDir.appendingPathComponent("steam.exe")
    /// The Windows user's folder. The engine picks the name, so look it up.
    static var userDir: URL {
        let users = driveC.appendingPathComponent("users")
        let names = ((try? fm.contentsOfDirectory(atPath: users.path)) ?? []).filter { $0 != "Public" && !$0.hasPrefix(".") }
        return users.appendingPathComponent(names.contains("crossover") ? "crossover" : names.first ?? "crossover")
    }

    static var wine: URL { root.appendingPathComponent("lib/wine/x86_64-unix/wine") }
    static var wineserver: URL { root.appendingPathComponent("bin/wineserver") }
    private static var stamp: URL { prefix.appendingPathComponent(".stele-engine") }

    static var isReady: Bool { fm.fileExists(atPath: stamp.path) }
    static var needsUpdate: Bool { (try? String(contentsOf: stamp, encoding: .utf8)) != version }
    static var hasSteam: Bool { fm.fileExists(atPath: steamExe.path) }

    // MARK: paths

    /// Windows drive letters and the Mac folders they stand for.
    private static func drives() -> [(letter: String, folder: String)] {
        let dir = prefix.appendingPathComponent("dosdevices")
        return ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.count == 2 && $0.hasSuffix(":") }.map {
            ($0.uppercased(), dir.appendingPathComponent($0).resolvingSymlinksInPath().path)
        }
    }
    static func unixPath(_ windows: String) -> URL? {
        let p = windows.replacingOccurrences(of: "\\", with: "/")
        guard p.count > 2, p.dropFirst().first == ":" else { return nil }
        let rest = String(p.dropFirst(3))
        if p.first!.lowercased() == "c" { return driveC.appendingPathComponent(rest) }
        guard let d = drives().first(where: { $0.letter == p.prefix(2).uppercased() }) else { return nil }
        return URL(fileURLWithPath: d.folder).appendingPathComponent(rest)
    }
    static func windowsPath(_ url: URL) -> String {
        let p = url.standardizedFileURL.path, c = driveC.standardizedFileURL.path
        if p == c || p.hasPrefix(c + "/") {
            return "C:\\" + p.dropFirst(c.count + 1).replacingOccurrences(of: "/", with: "\\")
        }
        // The most specific drive wins, as it does inside Windows.
        let best = drives().filter { $0.letter != "C:" && $0.folder != "/" && (p == $0.folder || p.hasPrefix($0.folder + "/")) }.max { $0.folder.count < $1.folder.count }
        if let best { return best.letter + "\\" + p.dropFirst(best.folder.count + 1).replacingOccurrences(of: "/", with: "\\") }
        return "Z:" + p.replacingOccurrences(of: "/", with: "\\")
    }
    /// ASCII-only lowercase, to match what the engine does when it reads the rules file.
    static func fold(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.map {
            ("A"..."Z").contains($0) ? Unicode.Scalar($0.value + 32)! : $0
        }))
    }

    // MARK: graphics rules

    static func layerSettings(_ way: Way, hud: Bool) -> String {
        let r = root.appendingPathComponent("graphics").path
        func dirs(_ names: String...) -> String { names.map { "\(r)/\($0)/wine" }.joined(separator: ":") }
        let layers: String, backend: String
        var shared = ""
        switch way {
        case .metal:
            layers = dirs("d3dmetal", "dxmt", "d9vk"); backend = "d3dmetal"
            shared = "\(r)/d3dmetal/external/libd3dshared.dylib"
        case .dxmt: layers = dirs("dxmt", "d9vk"); backend = "dxmt"
        case .dxvk: layers = dirs("dxvk", "d9vk"); backend = "dxvk"
        case .classic: layers = ""; backend = "wined3d"
        }
        return ["UNCORK_LAYERS=\(layers)", "CX_ACTIVE_GRAPHICS_BACKEND=\(backend)",
                "CX_APPLEGPTK_LIBD3DSHARED_PATH=\(shared)", "MTL_HUD_ENABLED=\(hud ? "1" : "")",
                "VK_DRIVER_FILES=\(r)/vulkan/kosmickrisp.json"]
            .joined(separator: "\t")
    }

    /// Shorter paths come first, so a game inside a store's folder overrides the store.
    static func writeRules(_ games: [(match: String, way: Way, hud: Bool)]) {
        var lines = ["# Written by Stele. Later lines win.",
                     "*\t" + layerSettings(.metal, hud: false),
                     "\\windows\\\t" + layerSettings(.classic, hud: false)]
        // GOG keeps its games inside its own folder. They shouldn't inherit the store's setting.
        let games = games + [(match: "C:\\Program Files (x86)\\GOG Galaxy\\Games\\", way: Way.metal, hud: false)]
        for g in games.sorted(by: { ($0.match.count, $0.match) < ($1.match.count, $1.match) }) where g.match.count > 4 {
            // Accented names can be spelled two ways in Unicode; the engine compares bytes.
            let m = fold(g.match), forms = [m.precomposedStringWithCanonicalMapping, m.decomposedStringWithCanonicalMapping]
            for f in forms.first!.utf8.elementsEqual(forms.last!.utf8) ? [forms[0]] : forms where !f.contains("\t") && !f.contains("\n") {
                lines.append(f + "\t" + layerSettings(g.way, hud: g.hud))
            }
        }
        let text = lines.joined(separator: "\n") + "\n"
        if (try? String(contentsOf: rules, encoding: .utf8)) != text {
            try? fm.createDirectory(at: support, withIntermediateDirectories: true)
            try? text.write(to: rules, atomically: true, encoding: .utf8)
        }
    }

    // MARK: running things

    static func environment() -> [String: String] {
        var e = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("DYLD_") && !$0.key.hasPrefix("WINE") }
        e["WINEPREFIX"] = prefix.path
        e["WINESERVER"] = wineserver.path
        e["WINEMSYNC"] = "1"
        // With this set, the engine shows each game under its own name in the Dock.
        e["WINEDLLPATH"] = root.appendingPathComponent("lib/wine").path
        e["WINEDEBUG"] = "fixme-all"
        // The engine still knows these by the app's first name.
        e["UNCORK_RULES"] = rules.path
        e["UNCORK_RUNNING"] = runningDir.path
        e["ROSETTA_ADVERTISE_AVX"] = "1"
        e["LANG"] = e["LANG"] ?? "en_US.UTF-8"
        e["GST_PLUGIN_SYSTEM_PATH_1_0"] = root.appendingPathComponent("lib/GStreamer.framework/Versions/1.0/lib/gstreamer-1.0").path
        e["GST_REGISTRY_1_0"] = support.appendingPathComponent("gstreamer-registry.bin").path
        return e
    }

    @discardableResult
    static func start(_ args: [String], in dir: URL? = nil, log: String) throws -> Process {
        try fm.createDirectory(at: logs, withIntermediateDirectories: true)
        try fm.createDirectory(at: runningDir, withIntermediateDirectories: true)
        let logURL = logs.appendingPathComponent(log + ".log")
        fm.createFile(atPath: logURL.path, contents: nil)
        let out = try FileHandle(forWritingTo: logURL)
        let p = Process()
        p.executableURL = wine
        p.arguments = args
        p.environment = environment()
        p.currentDirectoryURL = dir ?? driveC
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = out
        p.standardError = out
        try p.run()
        return p
    }

    @discardableResult
    static func run(_ args: [String], in dir: URL? = nil, log: String) async throws -> Int32 {
        try await withCheckedThrowingContinuation { c in
            do {
                let p = try start(args, in: dir, log: log)
                DispatchQueue.global().async { p.waitUntilExit(); c.resume(returning: p.terminationStatus) }
            } catch { c.resume(throwing: error) }
        }
    }

    /// Talks to the Windows background server. Gives up after `limit` seconds, so nothing can hang the app.
    static func server(_ flag: String, limit: TimeInterval = 60) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let p = Process()
            p.executableURL = wineserver
            p.arguments = [flag]
            p.environment = environment()
            do { try p.run() } catch { c.resume(); return }
            DispatchQueue.global().asyncAfter(deadline: .now() + limit) { if p.isRunning { p.terminate() } }
            DispatchQueue.global().async { p.waitUntilExit(); c.resume() }
        }
    }

    private static func identity(_ path: String) -> (dev_t, ino_t)? {
        var st = stat()
        return stat(path, &st) == 0 ? (st.st_dev, st.st_ino) : nil
    }

    /// Windows programs that are running right now, as the engine itself recorded them.
    /// Other Wine apps on this Mac are never included.
    static func runningPrograms() -> [(pid: Int32, path: String)] {
        guard let mine = identity(wine.path) else { return [] }
        var out: [(Int32, String)] = []
        for name in (try? fm.contentsOfDirectory(atPath: runningDir.path)) ?? [] {
            guard let pid = Int32(name) else { continue }
            let note = runningDir.appendingPathComponent(name)
            var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
            if proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0, let id = identity(String(cString: buffer)), id == mine {
                if let path = try? String(contentsOf: note, encoding: .utf8), !path.isEmpty { out.append((pid, path.precomposedStringWithCanonicalMapping)) }
            } else { try? fm.removeItem(at: note) }
        }
        return out
    }

    /// Also counts programs started by an earlier version of the engine, so an update can wait for them.
    static func anythingOpen(in dir: URL = runningDir) -> Bool {
        ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).compactMap(Int32.init).contains { pid in
            var buffer = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
            guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
            return String(cString: buffer).contains("/lib/wine/") || String(cString: buffer).contains("winetemp-")
        }
    }

    /// Ends every Windows program, including any the server lost track of.
    static func stopEverything() async {
        await server("-k", limit: 5)
        for p in runningPrograms() { kill(p.pid, SIGKILL) }
    }

    // MARK: setup

    /// Stele was called Uncork until December 2026. Moves that setup over once. Everything is renamed in
    /// place and nothing is copied or deleted. The move itself comes last, so it happens fully or not at all.
    static func adoptOldSetup() throws {
        let old = support.deletingLastPathComponent().appendingPathComponent("Uncork")
        guard ProcessInfo.processInfo.environment["STELE_HOME"] == nil, !fm.fileExists(atPath: support.path), fm.fileExists(atPath: old.path) else { return }
        guard !anythingOpen(in: old.appendingPathComponent("Running")) else { throw Oops("Quit Steam and any games that are open, then open Stele again.") }
        // Full paths that Windows and the game list remember.
        func replace(_ file: String, _ pairs: [(String, String)]) throws {
            let u = old.appendingPathComponent(file)
            guard var d = try? Data(contentsOf: u) else { return }
            let before = d
            for (a, b) in pairs { while let r = d.range(of: Data(a.utf8)) { d.replaceSubrange(r, with: Data(b.utf8)) } }
            if d != before { try d.write(to: u, options: .atomic) }
        }
        for file in ["Windows/system.reg", "Windows/user.reg"] {
            try replace(file, [(#"\\Uncork.app\\"#, #"\\Stele.app\\"#), (#"Application Support\\Uncork\\"#, #"Application Support\\Stele\\"#)])
        }
        try replace("library.json", [(#"Application Support\/Uncork\/"#, #"Application Support\/Stele\/"#)])
        let stamp = old.appendingPathComponent("Windows/.uncork-engine")
        // Not a real version, so Windows gets its short update and learns the new places.
        if fm.fileExists(atPath: stamp.path) { try "moved".write(to: old.appendingPathComponent("Windows/.stele-engine"), atomically: true, encoding: .utf8) }
        try fm.moveItem(at: old, to: support)
        try? fm.removeItem(at: prefix.appendingPathComponent(".uncork-engine"))
        try? fm.moveItem(at: logs.deletingLastPathComponent().appendingPathComponent("Uncork"), to: logs)
    }

    static func prepareWindows() async throws {
        if isReady && !needsUpdate { return }
        guard fm.fileExists(atPath: "/Library/Apple/usr/share/rosetta/rosetta") else {
            throw Oops("Your Mac needs Apple's free Rosetta before it can run Windows games. Open Terminal, paste \u{201C}softwareupdate --install-rosetta\u{201D}, press Return and follow the steps. Then try again here.")
        }
        guard !anythingOpen() else { throw Oops("Stele was updated. Quit Steam and any games that are open, then try again.") }
        try fm.createDirectory(at: prefix, withIntermediateDirectories: true)
        writeRules([])
        let status = try await run(["wineboot", isReady ? "-u" : "-i"], in: support, log: "windows-setup")
        await server("-w", limit: 120)
        guard status == 0, fm.fileExists(atPath: driveC.appendingPathComponent("windows/system32/kernel32.dll").path) else {
            throw Oops("Windows couldn't be set up. Choose Help, then Show Log Files in Finder, to see the details.")
        }
        // Keep Windows folders inside Windows, so games don't scatter files over the Mac
        // and macOS doesn't ask for access to Documents, Desktop and so on.
        for name in (try? fm.contentsOfDirectory(atPath: userDir.path)) ?? [] {
            let u = userDir.appendingPathComponent(name)
            if (try? fm.destinationOfSymbolicLink(atPath: u.path)) != nil {
                try? fm.removeItem(at: u)
                try? fm.createDirectory(at: u, withIntermediateDirectories: true)
            } else {
                // such as the link to the real Mac desktop inside the Windows desktop
                for inner in (try? fm.contentsOfDirectory(atPath: u.path)) ?? [] {
                    let i = u.appendingPathComponent(inner)
                    if (try? fm.destinationOfSymbolicLink(atPath: i.path)) != nil { try? fm.removeItem(at: i) }
                }
            }
        }
        // DXMT's helper has to exist inside Windows before games can load it.
        for (arch, folder) in [("x86_64-windows", "system32"), ("i386-windows", "syswow64")] {
            let from = root.appendingPathComponent("graphics/dxmt/wine/\(arch)/winemetal.dll")
            let to = driveC.appendingPathComponent("windows/\(folder)/winemetal.dll")
            try? fm.removeItem(at: to)
            try fm.copyItem(at: from, to: to)
        }
        // No Linux-style menu entries or file associations on the Mac side.
        try await run(["reg", "add", "HKCU\\Software\\Wine\\DllOverrides", "/v", "winemenubuilder.exe", "/d", "", "/f"], in: support, log: "windows-setup-2")
        // No "Program Error" boxes: they mean nothing to most people, and "Try another way" is in the game's menu.
        try await run(["reg", "add", "HKCU\\Software\\Wine\\WineDbg", "/v", "ShowCrashDialog", "/t", "REG_DWORD", "/d", "0", "/f"], in: support, log: "windows-setup-3")
        await server("-w", limit: 120)
        try version.write(to: stamp, atomically: true, encoding: .utf8)
    }
}

struct Oops: LocalizedError {
    let message: String
    init(_ m: String) { message = m }
    var errorDescription: String? { message }
}
