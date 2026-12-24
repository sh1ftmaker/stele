import SwiftUI
import UniformTypeIdentifiers

@main
struct SteleApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @StateObject private var library = Library()

    init() {
        do { try Engine.adoptOldSetup() } catch {
            // Going on without it would look as if every game was gone.
            let alert = NSAlert()
            alert.messageText = "Your games haven't moved to Stele yet"
            alert.informativeText = error.localizedDescription
            alert.addButton(withTitle: "Quit")
            NSApplication.shared.activate()
            alert.runModal()
            exit(0)
        }
    }

    var body: some Scene {
        Window("Stele", id: "main") {
            RootView()
                .environmentObject(library)
                .frame(minWidth: 720, minHeight: 520)
                .tint(Theme.emerald)
                .onAppear { delegate.library = library }
                .onOpenURL { url in
                    if url.isFileURL { library.open(url) }
                    else if url.scheme == "stele", url.host() == "play" { library.play(id: url.lastPathComponent) }
                }
        }
        .defaultSize(width: 980, height: 680)
        .commands { SteleCommands(library: library) }
    }
}

/// Keeps an install alive when the window is closed, and asks before quitting in the middle of one.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var library: Library?

    /// macOS refuses to quit while a sheet is open, which would leave Quit doing nothing under "Add a game".
    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationCenter.default.addObserver(forName: NSWindow.willBeginSheetNotification, object: nil, queue: .main) { _ in
            DispatchQueue.main.async { for w in NSApp.windows { w.preventsApplicationTerminationWhenModal = false } }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { library?.activity == nil }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard library?.activity != nil else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "Stele is still installing something"
        alert.informativeText = "If you quit now, you'll have to start that install again."
        alert.addButton(withTitle: "Keep installing")
        alert.addButton(withTitle: "Quit anyway").hasDestructiveAction = true
        return alert.runModal() == .alertFirstButtonReturn ? .terminateCancel : .terminateNow
    }
}

// MARK: menu bar

/// How the menu bar asks the window for something. Stele only ever has one window.
@MainActor
final class WindowRequests: ObservableObject {
    static let shared = WindowRequests()
    @Published var adding = false
    @Published var finding = false
}

struct SteleCommands: Commands {
    @ObservedObject var library: Library
    private var busy: Bool { library.activity != nil }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Add a Game…") { WindowRequests.shared.adding = true }.keyboardShortcut("n").disabled(busy)
            Button("Open a Windows File…") { if let u = chooseFile() { library.open(u) } }.keyboardShortcut("o").disabled(busy)
            Divider()
            Button("Uninstall a Windows Program…") { library.windowsUninstaller() }.disabled(!library.ready || busy)
            Button("Stop Everything…") { confirmStopEverything(library) }.disabled(!library.ready)
        }
        CommandGroup(after: .textEditing) {
            Button("Find a Game") { WindowRequests.shared.finding = true }.keyboardShortcut("f").disabled(!library.games.contains { $0.id != "steam" })
        }
        CommandGroup(replacing: .help) {
            Button("Show Windows Files in Finder") { NSWorkspace.shared.open(Engine.driveC) }.disabled(!library.ready)
            Button("Show Log Files in Finder") {
                try? FileManager.default.createDirectory(at: Engine.logs, withIntermediateDirectories: true)
                NSWorkspace.shared.open(Engine.logs)
            }
        }
    }
}

// MARK: things several screens do

@MainActor func chooseFile() -> URL? {
    let p = NSOpenPanel()
    p.message = "Choose a game, its installer or its folder"
    p.prompt = "Add"
    p.canChooseDirectories = true
    p.allowedContentTypes = ["exe", "msi"].compactMap { UTType(filenameExtension: $0) }
    p.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    return p.runModal() == .OK ? p.url : nil
}

@MainActor func confirmStopEverything(_ library: Library) {
    let alert = NSAlert()
    alert.messageText = "Stop Steam and every game?"
    alert.informativeText = "They close right away. Anything you haven't saved will be lost."
    alert.addButton(withTitle: "Stop everything").hasDestructiveAction = true
    alert.addButton(withTitle: "Cancel")
    if alert.runModal() == .alertFirstButtonReturn { library.stopEverything() }
}

/// Brings a running game to the front. False when it has no window to show.
@MainActor func bringForward(_ game: Game) async -> Bool {
    let places = game.id == "steam" ? ["\\steam\\bin\\", "\\steam\\steam.exe"] : [Engine.fold(game.match)]
    let running = await Task.detached { Engine.runningPrograms() }.value
    let apps = running
        .filter { p in places.contains { p.path.contains($0) } }
        .compactMap { NSRunningApplication(processIdentifier: $0.pid) }
        .filter { $0.activationPolicy == .regular }
    guard let app = apps.first else { return false }
    NSApp.yieldActivation(to: app)
    return app.activate(from: .current, options: .activateAllWindows)
}

/// Opens Steam, or brings its window back when it is already open.
@MainActor func openSteam(_ library: Library) {
    guard let steam = library.games.first(where: { $0.id == "steam" }) else { return }
    guard case .running = library.states["steam"] else { library.play(steam); return }
    // Starting Steam a second time makes the open copy show its window, even if it was closed to the tray.
    do { try Engine.start([Engine.windowsPath(Engine.steamExe)], in: Engine.steamDir, log: "steam-window") }
    catch { library.problem = error.localizedDescription }
    Task { _ = await bringForward(steam) }
}

// MARK: colors

enum Theme {
    /// Fills and controls. White text stays readable on it in both appearances.
    static let emerald = adaptive((0.04, 0.45, 0.30), (0.05, 0.50, 0.34))
    /// Green text and symbols on the window background.
    static let emeraldText = adaptive((0.03, 0.40, 0.26), (0.43, 0.84, 0.64))
    /// Small explanatory text. A little darker than the system's secondary color, which is faint at this size.
    static let quietText = adaptive((0.32, 0.38, 0.35), (0.66, 0.73, 0.69))
    /// The gilding in the carved signs. Text on it is `ink`.
    static let gold = Color(red: 0.92, green: 0.73, blue: 0.38)
    /// Gold text on the window background.
    static let goldText = adaptive((0.46, 0.32, 0.07), (0.93, 0.78, 0.48))
    static let ink = Color(red: 0.12, green: 0.10, blue: 0.03)
    static let page = adaptive((0.955, 0.972, 0.960), (0.040, 0.098, 0.076))

    private static func adaptive(_ light: (Double, Double, Double), _ dark: (Double, Double, Double)) -> Color {
        Color(nsColor: NSColor(name: nil) { look in
            let c = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        })
    }
}
