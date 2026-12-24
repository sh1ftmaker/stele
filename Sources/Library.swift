import AppKit
import SwiftUI

struct Game: Identifiable, Equatable {
    enum Kind: Equatable { case steamClient, steam(appid: String), program(exe: URL) }
    let id: String
    var name: String
    var kind: Kind
    var folder: URL
    /// nil when ready to play, otherwise how much of the download is done.
    var downloading: Double?
    var match: String { Engine.windowsPath(folder) + "\\" }
}

struct GameSettings: Codable, Equatable {
    var way: Way?
    var showFPS = false
    var arguments = ""
    var lastPlayed: Date?
    /// Registry fixes already applied, so they're only written when something changed.
    var fixes: String?

    init() {}
    // Written out so a missing or unknown field falls back to its default instead of losing everything.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        way = try? c.decodeIfPresent(Way.self, forKey: .way)
        showFPS = (try? c.decodeIfPresent(Bool.self, forKey: .showFPS)) ?? false
        arguments = (try? c.decodeIfPresent(String.self, forKey: .arguments)) ?? ""
        lastPlayed = try? c.decodeIfPresent(Date.self, forKey: .lastPlayed)
        fixes = try? c.decodeIfPresent(String.self, forKey: .fixes)
    }
}

struct SavedProgram: Codable, Equatable { var id: String; var name: String; var exe: String }

struct Store: Identifiable {
    let id: String, name: String, symbol: String, url: String, file: String
    static let all = [
        Store(id: "epic", name: "Epic Games", symbol: "e.square.fill", url: "https://launcher-public-service-prod06.ol.epicgames.com/launcher/api/installer/download/EpicGamesLauncherInstaller.msi", file: "EpicGamesLauncherInstaller.msi"),
        Store(id: "gog", name: "GOG Galaxy", symbol: "circle.hexagongrid.fill", url: "https://webinstallers.gog-statics.com/download/GOG_Galaxy_2.0.exe", file: "GOG_Galaxy_2.0.exe"),
        Store(id: "battlenet", name: "Battle.net", symbol: "atom", url: "https://downloader.battle.net/download/getInstaller?os=win&installer=Battle.net-Setup.exe", file: "Battle.net-Setup.exe"),
        Store(id: "ubisoft", name: "Ubisoft Connect", symbol: "hurricane", url: "https://static3.cdn.ubi.com/orbit/launcher_installer/UbisoftConnectInstaller.exe", file: "UbisoftConnectInstaller.exe"),
        Store(id: "ea", name: "EA app", symbol: "gamecontroller.fill", url: "https://origin-a.akamaihd.net/EA-Desktop-Client-Download/installer-releases/EAappInstaller.exe", file: "EAappInstaller.exe"),
    ]
}

struct Activity: Equatable {
    var title: String; var detail: String; var fraction: Double?
    /// An installer's own window is open. Playing still works, and the user can say it's done.
    var canFinish = false
}

@MainActor
final class Library: ObservableObject {
    enum PlayState: Equatable { case idle, starting(Date), running(Date) }
    struct Dropped: Identifiable { let id = UUID(); let url: URL }

    @Published var games: [Game] = []
    @Published var settings: [String: GameSettings] = [:] { didSet { if settings != oldValue { save() } } }
    @Published var states: [String: PlayState] = [:]
    @Published var activity: Activity?
    @Published var problem: String?
    @Published var dropped: Dropped?        // "Installer or game?"
    @Published var ready = Engine.isReady

    private var programs: [SavedProgram] = []
    private var hidden: Set<String> = []
    private var icons: [String: NSImage] = [:]
    private var detected: [String: [Way]] = [:]
    private var pendingPlay: String?
    private var timer: Timer?
    private var file: URL { Engine.support.appendingPathComponent("library.json") }

    private struct Lossy<T: Codable>: Codable {
        var value: T?
        init(_ v: T) { value = v }
        init(from d: Decoder) throws { value = try? T(from: d) }
        func encode(to e: Encoder) throws { try value?.encode(to: e) }
    }
    private struct Saved: Codable {
        var programs: [Lossy<SavedProgram>]?; var hidden: Set<String>?; var settings: [String: GameSettings]?
    }

    init() {
        if let d = try? Data(contentsOf: file) {
            let s = try? JSONDecoder().decode(Saved.self, from: d)
            programs = s?.programs?.compactMap(\.value) ?? []; hidden = s?.hidden ?? []; settings = s?.settings ?? [:]
            if s == nil || programs.count != s?.programs?.count {
                // Keep what couldn't be read, so nothing is lost for good.
                try? d.write(to: Engine.support.appendingPathComponent("library-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
            }
        }
        refresh()
        // After a new version of Stele, Windows needs a short update of its own.
        if ready && Engine.needsUpdate && !Engine.anythingOpen() { perform {} }
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func save() {
        try? FileManager.default.createDirectory(at: Engine.support, withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(Saved(programs: programs.map { Lossy($0) }, hidden: hidden, settings: settings)) {
            try? d.write(to: file, options: .atomic)
        }
    }

    // MARK: finding games

    func refresh() {
        ready = Engine.isReady
        guard ready else { games = []; return }
        var found: [Game] = []
        if Engine.hasSteam {
            found.append(Game(id: "steam", name: "Steam", kind: .steamClient, folder: Engine.steamDir))
            found += steamGames()
        }
        adoptShortcuts()
        for p in programs where !hidden.contains(p.id) {
            let exe = URL(fileURLWithPath: p.exe)
            guard FileManager.default.fileExists(atPath: p.exe) else { continue }
            found.append(Game(id: p.id, name: p.name, kind: .program(exe: exe), folder: exe.deletingLastPathComponent()))
        }
        let last = { (g: Game) in g.id == "steam" ? Date.distantFuture : self.settings[g.id]?.lastPlayed ?? .distantPast }
        found.sort { (last($0), $1.name.lowercased()) > (last($1), $0.name.lowercased()) }
        if found != games { games = found }
        writeRules()
        if let id = pendingPlay, let g = games.first(where: { $0.id == id }) { pendingPlay = nil; play(g) }
    }

    private func writeRules() {
        Engine.writeRules(games.filter { $0.id != "steam" }.flatMap { g in
            places(g).map { ($0, way(for: g), settings[g.id]?.showFPS ?? false) }
        })
    }

    /// Windows paths that belong to a game: a Steam game's folder, or an added program's own
    /// file plus its folder when that folder clearly holds nothing else.
    private func places(_ g: Game) -> [String] {
        let folder = Engine.fold(g.match)
        guard case .program(let exe) = g.kind else { return [folder] }
        let file = Engine.fold(Engine.windowsPath(exe)), parts = folder.split(separator: "\\").map(String.init)
        let general = ["desktop", "downloads", "documents", "program files", "program files (x86)", "applications", "games"]
        let shared = games.contains { $0.id != g.id && $0.id != "steam" && Engine.fold($0.match) == folder }
        return shared || parts.count < 3 || general.contains(parts.last ?? "") ? [file] : [file, folder]
    }

    /// Sorts running Windows programs by the game they belong to. The closest match wins, so a
    /// game inside a store's folder is never mistaken for the store.
    private func owners(_ running: [(pid: Int32, path: String)]) -> [String: [Int32]] {
        let claims = games.filter { $0.id != "steam" }.flatMap { g in places(g).map { (path: $0, id: g.id) } }
        var out: [String: [Int32]] = [:]
        for p in running {
            let best = claims.filter { p.path == $0.path || ($0.path.hasSuffix("\\") && p.path.hasPrefix($0.path)) }.max { $0.path.count < $1.path.count }
            if let best { out[best.id, default: []].append(p.pid) }
            else if p.path.hasSuffix("\\steamwebhelper.exe") { out["steam", default: []].append(p.pid) }
        }
        return out
    }

    private func steamGames() -> [Game] {
        let fm = FileManager.default
        var libraries = [Engine.steamDir]
        if let t = try? String(contentsOf: Engine.steamDir.appendingPathComponent("steamapps/libraryfolders.vdf"), encoding: .utf8) {
            for m in t.matches(of: #/"path"\s+"([^"]+)"/#) {
                let path = String(m.1).replacingOccurrences(of: "\\\\", with: "\\")
                if let u = Engine.unixPath(path), !libraries.contains(where: { $0.path.lowercased() == u.path.lowercased() }) { libraries.append(u) }
            }
        }
        var out: [Game] = []
        for lib in libraries {
            let apps = lib.appendingPathComponent("steamapps")
            for f in (try? fm.contentsOfDirectory(atPath: apps.path)) ?? [] where f.hasPrefix("appmanifest_") && f.hasSuffix(".acf") {
                guard let t = try? String(contentsOf: apps.appendingPathComponent(f), encoding: .utf8) else { continue }
                func value(_ k: String) -> String? {
                    guard let r = t.range(of: "\"\(k)\"\\s+\"([^\"]*)\"", options: [.regularExpression, .caseInsensitive]) else { return nil }
                    return t[r].split(separator: "\"", omittingEmptySubsequences: false).dropLast().last.map(String.init)
                }
                guard let id = value("appid"), id != "228980", let name = value("name"), let dir = value("installdir"), !dir.isEmpty else { continue }
                let flags = Int(value("StateFlags") ?? "") ?? 0
                var progress: Double?
                if flags & 4 == 0 {
                    let done = Double(value("BytesDownloaded") ?? "") ?? 0, all = Double(value("BytesToDownload") ?? "") ?? 0
                    progress = all > 0 ? min(done / all, 1) : 0
                }
                out.append(Game(id: "steam-\(id)", name: name, kind: .steam(appid: id), folder: apps.appendingPathComponent("common/\(dir)"), downloading: progress))
            }
        }
        return out
    }

    /// Anything an installer adds to the Windows Start menu or desktop appears by itself.
    private func adoptShortcuts() {
        let fm = FileManager.default
        let places = [Engine.driveC.appendingPathComponent("ProgramData/Microsoft/Windows/Start Menu"),
                      Engine.driveC.appendingPathComponent("users/Public/Desktop"),
                      Engine.userDir.appendingPathComponent("Desktop"),
                      Engine.userDir.appendingPathComponent("AppData/Roaming/Microsoft/Windows/Start Menu")]
        var added = false
        for place in places {
            guard let e = fm.enumerator(at: place, includingPropertiesForKeys: nil) else { continue }
            for case let link as URL in e where link.pathExtension.lowercased() == "lnk" {
                guard let target = shortcutTarget(link), let exe = Engine.unixPath(target) else { continue }
                let low = Engine.fold(target), title = link.deletingPathExtension().lastPathComponent
                let words = title.lowercased().split { !$0.isLetter }.map(String.init)
                guard low.hasSuffix(".exe"), !low.contains("\\windows\\"), !low.hasSuffix("\\steam.exe"),
                      !low.contains("\\steamapps\\"),
                      !["uninstall", "remove", "configure", "readme"].contains(words.first ?? ""),
                      !["help", "manual", "website", "support", "configuration", "config", "settings", "setup", "uninstall"].contains(words.last ?? ""),
                      !Self.isHelper(exe.lastPathComponent),
                      fm.fileExists(atPath: exe.path) else { continue }
                if register(exe, name: title) { added = true }
            }
        }
        if added { save() }
    }

    private func register(_ exe: URL, name: String?) -> Bool {
        let id = "app-" + Engine.fold(exe.path)
        guard !programs.contains(where: { $0.id == id }) else { return false }
        let title = name ?? PEFile(exe)?.productName ?? exe.deletingPathExtension().lastPathComponent
        programs.append(SavedProgram(id: id, name: title, exe: exe.path))
        return true
    }

    // MARK: graphics

    /// The ways worth trying for this game, best guess first.
    func ways(for g: Game) -> [Way] {
        if g.id == "steam" { return [.metal] }
        if let w = detected[g.id] { return w }
        guard g.downloading == nil else { return [.metal] }
        let w = Self.detect(g)
        detected[g.id] = w
        return w
    }
    func way(for g: Game) -> Way { settings[g.id]?.way ?? ways(for: g)[0] }

    /// Installers, crash reporters and the like. Whole names only, so HaloReach.exe ("eac") or
    /// CrashBandicoot.exe stay games.
    nonisolated static func isHelper(_ path: String) -> Bool {
        path.lowercased().split { $0 == "/" || $0 == "\\" }.contains { part in
            let stem = part.hasSuffix(".exe") ? String(part.dropLast(4)) : String(part)
            return ["unins", "vcredist", "vc_redist", "dotnet", "directx", "dxweb", "dxsetup", "setup", "install", "easyanticheat", "battleye"].contains { stem.hasPrefix($0) }
                || ["setup", "installer", "redist"].contains { stem.hasSuffix($0) }
                || ["crashhandler", "crashreport", "crashpad", "crashsender", "crashdump", "bugreport", "prereq"].contains { stem.contains($0) }
                || ["crash", "eac"].contains(stem)
        }
    }

    /// The game's own programs. Falls back to helpers when there is nothing else.
    nonisolated static func programs(of g: Game) -> [URL] {
        if case .program(let exe) = g.kind { return [exe] }
        guard let e = FileManager.default.enumerator(at: g.folder, includingPropertiesForKeys: nil) else { return [] }
        var exes: [URL] = [], helpers: [URL] = []
        for case let u as URL in e {
            if e.level > 6 { e.skipDescendants() }
            guard u.pathExtension.lowercased() == "exe" else { continue }
            if isHelper(String(u.path.dropFirst(g.folder.path.count))) { helpers.append(u) } else { exes.append(u) }
            if exes.count >= 24 { break }
        }
        return exes.isEmpty ? Array(helpers.prefix(8)) : exes
    }

    nonisolated static func detect(_ g: Game) -> [Way] {
        let fm = FileManager.default
        let exes = programs(of: g)
        var uses = Set<String>(), any64 = false, unity = false
        for exe in exes {
            guard let pe = PEFile(exe) else { continue }
            any64 = any64 || pe.is64
            uses.formUnion(pe.imports)
            // Many engines keep their graphics code in a DLL beside the game.
            let dir = exe.deletingLastPathComponent()
            let dlls = ((try? fm.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.lowercased().hasSuffix(".dll") }
            if dlls.contains(where: { $0.lowercased() == "unityplayer.dll" }) { unity = true }
            for f in dlls.prefix(80) {
                let l = f.lowercased()
                if ["d3d8.dll", "d3d9.dll", "d3d10.dll", "d3d11.dll", "dxgi.dll", "d3d12.dll", "steam_api.dll", "steam_api64.dll"].contains(l) { continue }
                if let dll = PEFile(dir.appendingPathComponent(f)) { uses.formUnion(dll.imports.filter { $0.hasPrefix("d3d") }) }
            }
            if fm.fileExists(atPath: dir.appendingPathComponent("D3D12/D3D12Core.dll").path) { uses.insert("d3d12.dll") }
        }
        let has = { (s: String) in uses.contains(where: { $0.hasPrefix(s) }) }
        // Unity ships DirectX 12 files but runs on 11 unless told otherwise.
        if unity { return any64 ? [.dxmt, .metal, .dxvk, .classic] : [.dxmt, .dxvk, .classic] }
        if any64 && has("d3d12") { return [.metal, .dxmt, .dxvk, .classic] }
        if has("d3d11") { return any64 ? [.dxmt, .metal, .dxvk, .classic] : [.dxmt, .dxvk, .classic] }
        if has("d3d10") { return [.dxmt, .dxvk, .classic] }
        if has("d3d9") || has("d3d8") { return [.dxvk, .classic] }
        if has("ddraw") || has("opengl32") { return [.classic, .dxvk] }
        return any64 ? [.metal, .dxmt, .dxvk, .classic] : [.dxvk, .dxmt, .classic]
    }

    func tryAnotherWay(_ g: Game) {
        let all = ways(for: g), i = all.firstIndex(of: way(for: g)) ?? 0
        settings[g.id, default: GameSettings()].way = all[(i + 1) % all.count]
        refresh()
        // The change only counts from the next start, so restart a game that is already open.
        if case .running = states[g.id] { restarting.insert(g.id); stop(g) }
    }

    // MARK: playing

    func play(_ g: Game) {
        guard canPlay, g.downloading == nil, states[g.id] ?? .idle == .idle else { return }
        // With Steam or a game still open this has to wait, and the old Windows files keep working.
        if Engine.needsUpdate && activity == nil && !Engine.anythingOpen() { pendingPlay = g.id; perform {}; return }
        writeRules()
        states[g.id] = .starting(Date())
        if g.id != "steam" { settings[g.id, default: GameSettings()].lastPlayed = Date() }
        Task {
            do { try await applyFixes(g); try start(g) }
            catch { states[g.id] = nil; problem = error.localizedDescription }
        }
    }
    private func start(_ g: Game) throws {
        let extra = (settings[g.id]?.arguments ?? "").split(separator: " ").map(String.init)
        switch g.kind {
        case .steamClient:
            launched[g.id] = try Engine.start([Engine.windowsPath(Engine.steamExe)], in: Engine.steamDir, log: "steam")
        case .steam(let appid):
            let known = FileManager.default.fileExists(atPath: Engine.steamDir.appendingPathComponent("config/loginusers.vdf").path)
            try Engine.start([Engine.windowsPath(Engine.steamExe)] + (known ? ["-silent"] : []) + ["-applaunch", appid] + extra,
                             in: Engine.steamDir, log: g.id)
        case .program(let exe):
            // Going through "start" gives the game its own name in the Dock.
            launched[g.id] = try Engine.start(["start", "/exec", Engine.windowsPath(exe)] + extra, in: exe.deletingLastPathComponent(), log: logName(g))
        }
    }

    /// Mods and community fixes often sit beside a game as a replacement system DLL. Windows
    /// loads those by itself; Wine has to be told. A few games also need a known setting.
    private func applyFixes(_ g: Game) async throws {
        guard g.id != "steam" else { return }
        let text = await Task.detached { Self.addNovaFixHelper(g); return Self.registryFixes(g) }.value
        guard text != (settings[g.id]?.fixes ?? "") else { return }
        let file = Engine.support.appendingPathComponent("fixes.reg")
        // What an earlier start set goes first, so nothing of it stays behind when a mod is taken out.
        let old = (settings[g.id]?.fixes ?? "").components(separatedBy: "\r\n").filter { $0.hasPrefix("[HKEY_") }.map { "[-" + $0.dropFirst() + "\r\n\r\n" }.joined()
        try ("Windows Registry Editor Version 5.00\r\n\r\n" + old + text).write(to: file, atomically: true, encoding: .utf8)
        // Tried again next time if it fails; the game may well run without it.
        guard try await Engine.run(["regedit", "/S", Engine.windowsPath(file)], in: Engine.support, log: "fixes") == 0 else { return }
        settings[g.id, default: GameSettings()].fixes = text
    }
    nonisolated static func registryFixes(_ g: Game) -> String {
        let replaceable = ["d3d8", "d3d9", "d3d10", "d3d11", "dxgi", "ddraw", "dinput8", "version", "winmm", "dsound", "opengl32"]
        let known = ["ffxiiiimg.exe": "\"VideoMemorySize\"=\"1024\""]
        let key = "[HKEY_CURRENT_USER\\Software\\Wine\\AppDefaults\\"
        var out = ""
        for exe in programs(of: g).sorted(by: { $0.path < $1.path }) {
            let name = exe.lastPathComponent
            guard !name.contains("]"), !name.contains("\n") else { continue }
            let dir = Set(((try? FileManager.default.contentsOfDirectory(atPath: exe.deletingLastPathComponent().path)) ?? []).map { $0.lowercased() })
            let mods = replaceable.filter { dir.contains($0 + ".dll") }
            if !mods.isEmpty { out += key + name + "\\DllOverrides]\r\n" + mods.map { "\"\($0)\"=\"native,builtin\"\r\n" }.joined() + "\r\n" }
            if let k = known[name.lowercased()] { out += key + name + "\\Direct3D]\r\n" + k + "\r\n\r\n" }
        }
        return out
    }
    /// NovaFix and Steam's overlay hook the same graphics calls and end up calling each other until the
    /// game dies, before its window opens. NovaFix loads whatever is in its "addons" folder, and this
    /// one keeps the two apart. The overlay is also what makes most controllers work.
    nonisolated static func addNovaFixHelper(_ g: Game) {
        guard let helper = Bundle.main.url(forResource: "novafix-overlay", withExtension: "asi"), let new = try? Data(contentsOf: helper) else { return }
        for dir in Set(programs(of: g).map { $0.deletingLastPathComponent() }) {
            guard let dll = try? Data(contentsOf: dir.appendingPathComponent("d3d9.dll"), options: .mappedIfSafe), dll.count < 64 << 20,
                  dll.range(of: Data("; NovaFix settings".utf8)) != nil else { continue }
            let folder = dir.appendingPathComponent("addons/stele"), file = folder.appendingPathComponent("novafix-overlay.asi")
            try? FileManager.default.removeItem(at: dir.appendingPathComponent("addons/uncork")) // from before the app was renamed
            if (try? Data(contentsOf: file)) == new { continue }
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? new.write(to: file, options: .atomic)
        }
    }
    func play(id: String) {
        if !(activity != nil && Engine.needsUpdate), let g = games.first(where: { $0.id == id }) { play(g) } else { pendingPlay = id }
    }
    private func logName(_ g: Game) -> String { String(g.name.map { $0.isLetter || $0.isNumber ? $0 : "-" }) }

    func stop(_ g: Game) {
        if case .starting = states[g.id] { states[g.id] = nil }
        if g.id == "steam" { quitSteam(); return }
        Task {
            let running = await Task.detached { Engine.runningPrograms() }.value
            for pid in owners(running)[g.id] ?? [] { kill(pid, SIGKILL) }
        }
    }
    /// Steam saves and signs off within seconds. Now and then its browser never exits after that, and
    /// Steam waits for it forever: it can't be used and it can't be opened again. Then end what is left.
    private func quitSteam() {
        Task {
            let old = await Task.detached { Engine.runningPrograms() }.value.filter { $0.path.contains("\\steam\\steam.exe") || $0.path.contains("\\steam\\bin\\") }
            _ = try? Engine.start([Engine.windowsPath(Engine.steamExe), "-shutdown"], in: Engine.steamDir, log: "steam-quit")
            for _ in 0..<20 {
                try? await Task.sleep(for: .seconds(1))
                if !old.contains(where: { kill($0.pid, 0) == 0 }) { return }
            }
            guard Self.steamSignedOff() else { return }   // still saving, or asking something
            let now = await Task.detached { Engine.runningPrograms() }.value
            guard !owners(now).keys.contains(where: { $0.hasPrefix("steam-") }) else { return }   // it waits for a game
            for p in old where now.contains(where: { $0.pid == p.pid && $0.path == p.path }) { kill(p.pid, SIGKILL) }
        }
    }
    /// The newest line about signing in or off in Steam's own log.
    nonisolated static func steamSignedOff(_ log: URL = Engine.steamDir.appendingPathComponent("logs/connection_log.txt")) -> Bool {
        guard let d = try? Data(contentsOf: log) else { return false }
        let text = String(decoding: d.suffix(60_000), as: UTF8.self)
        guard let off = text.range(of: "[Logged Off", options: .backwards) else { return false }
        return !text[off.upperBound...].contains("[Logged On") && !text[off.upperBound...].contains("[Logging")
    }

    func stopEverything() { Task { await Engine.stopEverything(); states = [:]; launched = [:]; restarting = [] } }

    /// Programs started from here, to notice one that closes before it ever got going.
    private var launched: [String: Process] = [:]
    private var restarting: Set<String> = []
    private var ticks = 0
    private func tick() {
        ticks += 1
        if ticks % 3 == 0 && activity == nil { refresh() }
        guard !states.isEmpty || ticks % 3 == 0, ready else { return }
        Task {
            let running = await Task.detached { Engine.runningPrograms() }.value
            update(running)
        }
    }

    private func update(_ running: [(pid: Int32, path: String)]) {
        let owned = owners(running)
        for g in games {
            let alive = owned[g.id] != nil
            switch (states[g.id] ?? .idle, alive) {
            case (.idle, true): states[g.id] = .running(Date())
            case (.starting(let t), true): states[g.id] = .running(t)
            case (.starting(let t), false):
                let waited = Date().timeIntervalSince(t)
                if case .program = g.kind, let p = launched[g.id], !p.isRunning, waited > (p.terminationStatus == 0 ? 20 : 3) {
                    states[g.id] = nil
                    problem = didNotOpen(g)
                } else if waited > 150 {
                    states[g.id] = nil
                    if case .steam = g.kind { problem = "\(g.name) hasn't opened yet. Look at the Steam window: it may be waiting for you to sign in, or still updating the game." }
                    else if g.id != "steam" { problem = didNotOpen(g) }
                }
            case (.running, false):
                states[g.id] = nil
                if restarting.remove(g.id) != nil { play(g) }
            default: break
            }
        }
    }

    private func didNotOpen(_ g: Game) -> String {
        "\(g.name) didn't open. To start it in a different way, press the \u{201C}…\u{201D} button under it and choose \u{201C}Doesn't work? Try another way\u{201D}."
    }

    /// Nothing is in the way of starting a game. An installer waiting for the user isn't.
    var canPlay: Bool { activity == nil || activity?.canFinish == true }

    // MARK: installing

    private func work(_ title: String, _ detail: String, _ fraction: Double? = nil, canFinish: Bool = false) {
        activity = Activity(title: title, detail: detail, fraction: fraction, canFinish: canFinish)
    }

    private func perform(_ job: @escaping () async throws -> Void) {
        guard activity == nil else { return }
        work("One moment…", "")
        Task {
            do {
                if !Engine.isReady || Engine.needsUpdate {
                    work("Getting Windows ready", Engine.isReady ? "Updating after a new version of Stele." : "Only needed once. It takes about a minute.")
                    try await Engine.prepareWindows()
                }
                try await job()
            } catch { problem = error.localizedDescription; pendingPlay = nil }
            activity = nil
            refresh()
        }
    }

    private func download(_ address: String, as name: String, title: String) async throws -> URL {
        work("Downloading \(title)", "", 0)
        let task = Task { () -> URL in
            let (tmp, response) = try await URLSession.shared.download(from: URL(string: address)!, delegate: ProgressWatcher { [weak self] f in
                Task { @MainActor in if self?.activity?.title == "Downloading \(title)" { self?.activity?.fraction = f } }
            })
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Oops("\(title) couldn't be downloaded. Check your internet connection and try again.") }
            let fm = FileManager.default, dest = Engine.downloads.appendingPathComponent(name)
            try fm.createDirectory(at: Engine.downloads, withIntermediateDirectories: true)
            try? fm.removeItem(at: dest)
            try fm.moveItem(at: tmp, to: dest)
            return dest
        }
        return try await task.value
    }

    func installSteam() {
        perform { [self] in
            if !Engine.hasSteam {
                let setup = try await download("https://cdn.cloudflare.steamstatic.com/client/installer/SteamSetup.exe", as: "SteamSetup.exe", title: "Steam")
                work("Installing Steam", "")
                try await Engine.run([Engine.windowsPath(setup), "/S"], in: Engine.downloads, log: "steam-install")
                guard Engine.hasSteam else { throw Oops("Steam didn't finish installing. Try again in a moment.") }
            }
            refresh()
            work("Steam is getting its latest version", "This takes a few minutes the first time. When its window opens, sign in there.")
            try Engine.start([Engine.windowsPath(Engine.steamExe)], in: Engine.steamDir, log: "steam")
            for _ in 0..<450 {
                try await Task.sleep(for: .seconds(2))
                if await Task.detached(operation: { Engine.runningPrograms().contains { $0.path.contains("steamwebhelper.exe") } }).value { return }
            }
            throw Oops("Steam is taking unusually long to open. Click Steam in your library to try again.")
        }
    }

    func install(_ store: Store) {
        perform { [self] in
            let f = try await download(store.url, as: store.file, title: store.name)
            try await runInstaller(f, name: store.name)
        }
    }

    func open(_ url: URL) {
        switch url.pathExtension.lowercased() {
        case "msi": perform { [self] in try await runInstaller(url, name: url.deletingPathExtension().lastPathComponent) }
        case "exe":
            if looksLikeInstaller(url) { perform { [self] in try await runInstaller(url, name: PEFile(url)?.productName ?? url.deletingPathExtension().lastPathComponent) } }
            else { dropped = Dropped(url: url) }
        default:
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue, let exe = mainProgram(in: url) { addProgram(exe) }
            else { problem = "\(url.lastPathComponent) isn't a Windows program. Drop a file that ends in .exe or .msi, or a game's folder." }
        }
    }
    private func looksLikeInstaller(_ url: URL) -> Bool {
        let n = url.lastPathComponent.lowercased()
        return ["setup", "install"].contains { n.contains($0) }
    }
    private func mainProgram(in folder: URL) -> URL? {
        let every = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []).filter { $0.pathExtension.lowercased() == "exe" }
        let games = every.filter { !Self.isHelper($0.lastPathComponent) }, all = games.isEmpty ? every : games
        return all.max { ((try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) < ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
    func installDropped(_ url: URL) { perform { [self] in try await runInstaller(url, name: url.deletingPathExtension().lastPathComponent) } }
    func addProgram(_ url: URL) {
        perform { [self] in
            hidden.remove("app-" + Engine.fold(url.path))
            _ = register(url, name: nil)
            save()
        }
    }
    private func runInstaller(_ url: URL, name: String) async throws {
        work("Installing \(name)", "Follow the steps in the installer's own window. The game shows up here when it's done.", canFinish: true)
        let before = Set(programs.map(\.id))
        let args = url.pathExtension.lowercased() == "msi" ? ["msiexec", "/i", Engine.windowsPath(url)] : [Engine.windowsPath(url)]
        installerDone = false
        let installer = try Engine.start(args, in: url.deletingLastPathComponent(), log: "installer")
        var foundFor = 0
        while installer.isRunning && !installerDone {
            try await Task.sleep(for: .seconds(1))
            refresh()
            // The last page often starts the game and waits for it. Don't wait along.
            if programs.contains(where: { !before.contains($0.id) }) { foundFor += 1 }
            if foundFor > 20 { return }
        }
        if installerDone { return }
        // Cancelled (1602) and "restart needed" (3010, 1641) arrive as their last eight bits.
        let fine: Set<Int32> = [0, 1602 & 255, 3010 & 255, 1641 & 255]
        if foundFor == 0 {
            work("Installing \(name)", "Finishing up.")
            for _ in 0..<5 { try await Task.sleep(for: .seconds(2)); refresh(); if programs.contains(where: { !before.contains($0.id) }) { return } }
            if !fine.contains(installer.terminationStatus) { throw Oops("\(name) didn't finish installing. If you cancelled it, that's fine. Otherwise, try the installer once more.") }
        }
    }
    private var installerDone = false
    /// The user says the installer is finished, for the ones that never close by themselves.
    func finishInstalling() { installerDone = true }

    func remove(_ g: Game) {
        if case .steam(let id) = g.kind {
            _ = try? Engine.start([Engine.windowsPath(Engine.steamExe), "steam://uninstall/\(id)"], in: Engine.steamDir, log: "steam-uninstall")
        } else { hidden.insert(g.id); save(); refresh() }
    }
    func windowsUninstaller() { _ = try? Engine.start(["uninstaller"], log: "uninstaller") }

    // MARK: pictures

    func cover(_ g: Game) -> NSImage? {
        guard case .steam(let id) = g.kind else { return nil }
        return cached("cover-" + g.id) {
            let dir = Engine.steamDir.appendingPathComponent("appcache/librarycache/\(id)")
            guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) else { return nil }
            for case let u as URL in e where ["library_600x900.jpg", "library_capsule.jpg"].contains(u.lastPathComponent) { return NSImage(contentsOf: u) }
            return nil
        }
    }
    func icon(_ g: Game) -> NSImage? {
        cached("icon-" + g.id) {
            switch g.kind {
            case .steamClient: return PEFile(Engine.steamExe)?.icon
            case .program(let exe): return PEFile(exe)?.icon
            case .steam: return nil
            }
        }
    }
    private var missing: [String: Date] = [:]
    private func cached(_ key: String, _ make: () -> NSImage?) -> NSImage? {
        if let i = icons[key] { return i }
        // Steam fetches artwork in its own time, so look again now and then, not on every redraw.
        if let m = missing[key], Date().timeIntervalSince(m) < 20 { return nil }
        let i = make()
        if let i { icons[key] = i } else { missing[key] = Date() }
        return i
    }

    // MARK: Mac app shortcut

    /// Makes a small Mac app that starts the game, so it works from Spotlight and the Dock.
    func makeMacApp(_ g: Game) {
        let fm = FileManager.default
        let plain = g.name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: " -")
        let folder = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
        var safe = plain, n = 2
        while fm.fileExists(atPath: folder.appendingPathComponent(safe + ".app").path),
              Bundle(url: folder.appendingPathComponent(safe + ".app"))?.object(forInfoDictionaryKey: "SteleGame") as? String != g.id { safe = "\(plain) \(n)"; n += 1 }
        let app = folder.appendingPathComponent(safe + ".app")
        do {
            if fm.fileExists(atPath: app.path) { try fm.removeItem(at: app) }
            try fm.createDirectory(at: app.appendingPathComponent("Contents/MacOS"), withIntermediateDirectories: true)
            let link = "stele://play/" + g.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
            let info: [String: Any] = ["CFBundleName": safe, "CFBundleIdentifier": "app.stele.game." + String(g.id.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" }),
                                       "CFBundleExecutable": "play", "CFBundlePackageType": "APPL", "CFBundleShortVersionString": "1.0",
                                       "LSApplicationCategoryType": "public.app-category.games", "LSUIElement": true, "SteleGame": g.id]
            try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0).write(to: app.appendingPathComponent("Contents/Info.plist"))
            let script = app.appendingPathComponent("Contents/MacOS/play")
            try "#!/bin/sh\nexec /usr/bin/open '\(link)'\n".write(to: script, atomically: true, encoding: .utf8)
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
            if let art = squareIcon(g) { NSWorkspace.shared.setIcon(art, forFile: app.path) }
            NSWorkspace.shared.activateFileViewerSelecting([app])
        } catch { problem = error.localizedDescription }
    }
    private func squareIcon(_ g: Game) -> NSImage? {
        guard let src = cover(g) ?? icon(g) else { return nil }
        return NSImage(size: NSSize(width: 512, height: 512), flipped: false) { r in
            let inset = r.insetBy(dx: 50, dy: 50)
            NSBezierPath(roundedRect: inset, xRadius: 92, yRadius: 92).addClip()
            let s = src.size, scale = max(inset.width / s.width, inset.height / s.height)
            let w = s.width * scale, h = s.height * scale
            src.draw(in: NSRect(x: inset.midX - w / 2, y: inset.maxY - h + (h - inset.height) * 0.3, width: w, height: h))
            return true
        }
    }
}

final class ProgressWatcher: NSObject, URLSessionTaskDelegate {
    let report: (Double) -> Void
    private var observation: NSKeyValueObservation?
    init(_ r: @escaping (Double) -> Void) { report = r }
    func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
        observation = task.progress.observe(\.fractionCompleted) { [report] p, _ in report(p.fractionCompleted) }
    }
}
