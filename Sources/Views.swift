import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @EnvironmentObject var library: Library
    @ObservedObject private var requests = WindowRequests.shared
    @State private var dropping = false
    /// Runs once a sheet is fully gone, so an alert or question that follows has room to appear.
    @State private var afterSheet: (() -> Void)?

    private var hasGames: Bool { library.games.contains { $0.id != "steam" } }
    private var busy: Bool { library.activity != nil }

    var body: some View {
        ZStack {
            if hasGames { LibraryView { requests.adding = true } } else { SetupView { requests.adding = true } }
            if dropping { DropOverlay(waitingFor: library.activity?.title) }
        }
        .background(Theme.page, ignoresSafeAreaEdges: .all)
        .animation(.easeOut(duration: 0.15), value: dropping)
        .dropDestination(for: URL.self) { urls, _ in
            guard !busy, let u = urls.first else { return false }
            library.open(u)
            return true
        } isTargeted: { dropping = $0 }
        .sheet(isPresented: $requests.adding, onDismiss: runAfterSheet) {
            AddView { action in afterSheet = action; requests.adding = false }
        }
        .alert("Something went wrong", isPresented: Binding(get: { library.problem != nil }, set: { if !$0 { library.problem = nil } }), presenting: library.problem) { _ in
            Button("OK") {}
        } message: { Text($0) }
        .confirmationDialog("Is “\(library.dropped?.url.lastPathComponent ?? "this")” an installer or a game?", isPresented: Binding(get: { library.dropped != nil }, set: { if !$0 { library.dropped = nil } }), presenting: library.dropped) { d in
            Button("It's an installer, run it") { library.installDropped(d.url) }
            Button("It's a game, add it") { library.addProgram(d.url) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Files you download are usually installers.") }
    }

    private func runAfterSheet() {
        let action = afterSheet
        afterSheet = nil
        action?()
    }
}

// MARK: before there are any games

/// First launch, setting up, and "Steam is here but no games yet" share one layout, so nothing jumps around.
struct SetupView: View {
    @EnvironmentObject var library: Library
    let add: () -> Void

    private var steam: Game? { library.games.first { $0.id == "steam" } }
    private var steamState: Library.PlayState { library.states["steam"] ?? .idle }

    var body: some View {
        VStack(spacing: 20) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 116, height: 116).accessibilityHidden(true)
            Group {
                if let a = library.activity { SetupProgress(activity: a) }
                else if steam != nil { getAGame }
                else { welcome }
            }
            .frame(height: 262, alignment: .top)
        }
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            Headline("Play Windows games on your Mac")
            Text("Start with Steam. Stele sets it up for you, then you sign in and download your games.")
                .font(.title3).foregroundStyle(Theme.quietText).multilineTextAlignment(.center)
                .frame(maxWidth: 430).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
            BigButton("Install Steam") { library.installSteam() }.padding(.top, 28)
            otherGame
        }
    }

    private var getAGame: some View {
        VStack(spacing: 0) {
            Headline("Now get a game from Steam")
            VStack(alignment: .leading, spacing: 10) {
                step(1, "Open Steam and sign in.")
                step(2, "Pick a game you own and click Install.")
                step(3, "Come back here to play it. It shows up by itself.")
            }
            .padding(.top, 16)
            if case .starting = steamState {
                BigButton("Opening Steam…") {}.disabled(true).padding(.top, 24)
            } else {
                BigButton("Open Steam") { openSteam(library) }.padding(.top, 24)
            }
            otherGame
        }
    }

    private var otherGame: some View {
        Button("Add a game without Steam…", action: add)
            .buttonStyle(.plain).foregroundStyle(Theme.emeraldText).padding(.top, 16)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(spacing: 10) {
            Text("\(n)").font(.callout.weight(.bold).monospacedDigit()).foregroundStyle(Theme.goldText)
                .frame(width: 24, height: 24).background(Theme.gold.opacity(0.22), in: .circle)
            Text(text).font(.title3)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SetupProgress: View {
    let activity: Activity
    var body: some View {
        VStack(spacing: 0) {
            Headline(activity.title)
            ProgressLine(activity: activity).frame(width: 340).padding(.top, 22)
            if !activity.detail.isEmpty {
                Text(activity.detail)
                    .font(.title3).foregroundStyle(Theme.quietText).multilineTextAlignment(.center)
                    .frame(maxWidth: 430).fixedSize(horizontal: false, vertical: true).padding(.top, 14)
            }
            if activity.canFinish { DoneInstalling().padding(.top, 18) }
            else { Text("You can use other apps while this runs.").font(.callout).foregroundStyle(Theme.quietText).padding(.top, 14) }
        }
        .announces(activity)
    }
}

struct Headline: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size: 30, weight: .semibold, design: .serif)).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}

struct BigButton: View {
    let title: String, action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Button(action: action) { Text(title).font(.title3.weight(.semibold)).padding(.horizontal, 30).padding(.vertical, 5) }
            .buttonStyle(.borderedProminent).controlSize(.extraLarge).keyboardShortcut(.defaultAction)
    }
}

// MARK: progress

struct ProgressLine: View {
    let activity: Activity
    var body: some View {
        HStack(spacing: 10) {
            if let f = activity.fraction {
                ProgressView(value: f).accessibilityLabel(activity.title)
                Text(f.formatted(.percent.precision(.fractionLength(0)))).font(.callout.monospacedDigit()).foregroundStyle(Theme.quietText)
                    .frame(minWidth: 36, alignment: .trailing).accessibilityHidden(true)
            } else {
                ProgressView().progressViewStyle(.linear).accessibilityLabel(activity.title)
            }
        }
    }
}

/// Floats over the library while something is being installed.
struct ActivityBar: View {
    let activity: Activity
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(activity.title).font(.headline)
            ProgressLine(activity: activity)
            if !activity.detail.isEmpty {
                Text(activity.detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if activity.canFinish { DoneInstalling().padding(.top, 4).frame(maxWidth: .infinity, alignment: .trailing) }
        }
        .padding(.horizontal, 20).padding(.vertical, 14).frame(width: 440)
        .glassEffect(in: .rect(cornerRadius: 20))
        .padding(.bottom, 18)
        .announces(activity)
    }
}

/// Some installers never close by themselves, so the user can say it's done.
struct DoneInstalling: View {
    @EnvironmentObject var library: Library
    var body: some View { Button("I'm done installing") { library.finishInstalling() }.controlSize(.large).quiet() }
}

private extension View {
    /// For every button that isn't the main one on its screen.
    func quiet() -> some View { buttonStyle(.bordered).tint(.primary) }
    /// Reads each new step aloud with VoiceOver.
    func announces(_ activity: Activity) -> some View {
        onChange(of: activity.title, initial: true) { _, title in AccessibilityNotification.Announcement(title).post() }
    }
}

// MARK: dropping a file

struct DropOverlay: View {
    /// What has to finish first, if anything.
    let waitingFor: String?
    var body: some View {
        let ok = waitingFor == nil
        RoundedRectangle(cornerRadius: 20)
            .strokeBorder(ok ? AnyShapeStyle(Theme.emerald) : AnyShapeStyle(.secondary), style: StrokeStyle(lineWidth: 3, dash: [10, 7]))
            .overlay {
                VStack(spacing: 8) {
                    Image(systemName: ok ? "arrow.down.circle.fill" : "hourglass").font(.system(size: 46))
                        .foregroundStyle(ok ? AnyShapeStyle(Theme.emeraldText) : AnyShapeStyle(.secondary)).padding(.bottom, 6)
                    Headline(ok ? "Drop to add it" : "Not just yet")
                    Text(ok ? "A Windows game, its installer or its folder" : "You can add this when the current install is done.")
                        .font(.title3).foregroundStyle(Theme.quietText)
                }
                .padding(30)
            }
            .padding(14).background(.background.opacity(0.97)).allowsHitTesting(false)
    }
}

// MARK: library

struct LibraryView: View {
    @EnvironmentObject var library: Library
    let add: () -> Void
    @ObservedObject private var requests = WindowRequests.shared
    @State private var search = ""
    @State private var columns = 1
    @FocusState private var searching: Bool
    @FocusState private var focused: String?
    /// The focus ring only appears for people moving around with the keyboard.
    @State private var ring = false

    private static let tile = 152.0, gap = 24.0, margin = 28.0

    private var steam: Game? { library.games.first { $0.id == "steam" } }
    private var shown: [Game] {
        library.games.filter { $0.id != "steam" && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }
    }
    /// The one game that shows its button all the time: the one being played, else the last one played or the first search result.
    private var featured: Game? {
        let open = shown.filter { library.states[$0.id] ?? .idle != .idle }
        if !open.isEmpty { return open.first { if case .running = library.states[$0.id] { true } else { false } } }
        return library.canPlay ? shown.first { $0.downloading == nil } : nil
    }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    if let steam, search.isEmpty { SteamRow(steam: steam) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.tile, maximum: 212), spacing: Self.gap, alignment: .top)], alignment: .leading, spacing: 28) {
                        ForEach(shown) { game in
                            GameTile(game: game, featured: game.id == featured?.id, focus: $focused, ring: ring)
                                .onMoveCommand { move($0, from: game, scroll) }
                        }
                    }
                }
                .padding(Self.margin)
            }
            .onGeometryChange(for: Int.self) { max(1, Int(($0.size.width - 2 * Self.margin + Self.gap) / (Self.tile + Self.gap))) } action: { columns = $0 }
            .onChange(of: focused) { ring = NSApp.currentEvent?.type == .keyDown }
        }
        .overlay {
            if shown.isEmpty {
                ContentUnavailableView {
                    Label("No game called “\(search)”", systemImage: "magnifyingglass")
                } description: {
                    Text("Only games you've installed show up here.")
                } actions: {
                    Button("Show all games") { search = "" }.controlSize(.large).quiet()
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let a = library.activity { ActivityBar(activity: a) }
        }
        .toolbar {
            ToolbarItem {
                Button(action: add) { Label("Add a game", systemImage: "plus").labelStyle(.titleAndIcon) }
                    .disabled(library.activity != nil)
                    .help(library.activity == nil ? "Add a game from a file or another store" : "You can add a game when the current install is done")
            }
        }
        .searchable(text: $search, prompt: "Find a game")
        .searchFocused($searching)
        .onSubmit(of: .search) { if !search.isEmpty, let g = featured, library.states[g.id] ?? .idle == .idle { library.play(g) } }
        .onChange(of: requests.finding) { if requests.finding { searching = true; requests.finding = false } }
    }

    private func move(_ direction: MoveCommandDirection, from game: Game, _ scroll: ScrollViewProxy) {
        guard let i = shown.firstIndex(where: { $0.id == game.id }) else { return }
        let step = switch direction { case .left: -1; case .right: 1; case .up: -columns; case .down: columns; @unknown default: 0 }
        guard shown.indices.contains(i + step) else { return }
        let next = shown[i + step].id
        scroll.scrollTo(next)
        DispatchQueue.main.async { focused = next }
    }
}

/// Steam is where games come from, so it sits above the games instead of among them.
struct SteamRow: View {
    @EnvironmentObject var library: Library
    let steam: Game

    private var state: Library.PlayState { library.states["steam"] ?? .idle }
    private var isRunning: Bool { if case .running = state { true } else { false } }
    private var isStarting: Bool { if case .starting = state { true } else { false } }

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let i = library.icon(steam) { Image(nsImage: i).resizable().interpolation(.high).scaledToFit() }
                else { Image(systemName: "bag.fill").font(.title2).foregroundStyle(Theme.goldText) }
            }
            .frame(width: 36, height: 36).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Steam").font(.headline)
                Text("Get more games and see your downloads").font(.callout).foregroundStyle(Theme.quietText)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            if isRunning { Button("Quit Steam") { library.stop(steam) } }
            Button(isStarting ? "Opening Steam…" : "Open Steam") { openSteam(library) }
                .disabled(isStarting || (!library.canPlay && !isRunning))
        }
        .controlSize(.large).quiet()
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 14))
    }
}

// MARK: one game

struct GameTile: View {
    @EnvironmentObject var library: Library
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    let game: Game
    let featured: Bool
    let focus: FocusState<String?>.Binding
    let ring: Bool
    @State private var hover = false
    @State private var advanced = false
    @State private var confirmStop = false
    @State private var noWindow = false

    private enum Mode: Equatable { case ready, busy, starting, running, downloading(Double), paused }
    private var mode: Mode {
        if let d = game.downloading { return (library.states["steam"] ?? .idle) == .idle ? .paused : .downloading(d) }
        switch library.states[game.id] ?? .idle {
        case .starting: return .starting
        case .running: return .running
        case .idle: return library.canPlay ? .ready : .busy
        }
    }

    private var isStore: Bool {
        guard case .program = game.kind else { return false }
        return Store.all.contains { game.name.localizedCaseInsensitiveContains($0.name) }
    }

    /// What a click does, in words. nil when a click does nothing right now.
    private var actionLabel: String? {
        switch mode {
        case .ready: isStore ? "Open" : "Play"
        case .running: isStore ? "Show" : "Go to game"
        case .downloading: "Open Steam"
        case .paused: library.canPlay ? "Open Steam" : nil
        case .busy, .starting: nil
        }
    }
    private func act() {
        switch mode {
        case .ready: library.play(game)
        case .running: Task { if await !bringForward(game) { noWindow = true } }
        case .downloading, .paused: if actionLabel != nil { openSteam(library) }
        case .busy, .starting: break
        }
    }

    private var status: String {
        switch mode {
        case .starting: "Starting…"
        case .running: isStore ? "Open" : "Playing"
        case .downloading(let d): d > 0 ? "Downloading, \(Int(d * 100))%" : "Waiting to download"
        case .paused: "Open Steam to finish downloading"
        case .ready, .busy: isStore ? "Get more games" : library.settings[game.id]?.lastPlayed.map(Self.played) ?? "Ready to play"
        }
    }
    private static func played(_ date: Date) -> String {
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: .now)).day ?? 0
        switch days {
        case ...0: return "Played today"
        case 1: return "Played yesterday"
        case 2...6: return "Played \(days) days ago"
        default:
            let sameYear = cal.isDate(date, equalTo: .now, toGranularity: .year)
            return "Played " + date.formatted(sameYear ? .dateTime.day().month(.wide) : .dateTime.month(.wide).year())
        }
    }

    private var isFocused: Bool { ring && focus.wrappedValue == game.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // The button handles clicks. The focus sits outside it, so Tab and the arrow keys reach every game
            // even when "Keyboard navigation" is off in System Settings.
            Button(action: act) { art }.buttonStyle(.plain).focusable(false)
                .focusable()
                .focused(focus, equals: game.id)
                .focusEffectDisabled()
                .onKeyPress(keys: [.return, .space]) { _ in act(); return .handled }
                .contextMenu { options }
                .help(mode == .busy ? "You can play when the current install is done" : game.name)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(mode == .ready ? "\(actionLabel ?? "") \(game.name)" : game.name)
                .accessibilityHint(mode == .ready ? "" : actionLabel ?? "")
                .accessibilityValue(status)
                .accessibilityAddTraits(actionLabel == nil ? [] : .isButton)
                .accessibilityAction(.default, act)
            HStack(alignment: .top, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(game.name).font(.callout.weight(.semibold)).lineLimit(2).accessibilityHidden(true)
                    HStack(spacing: 5) {
                        if mode == .running { Circle().fill(.green).frame(width: 7, height: 7) }
                        Text(status).font(.subheadline).foregroundStyle(Theme.quietText).lineLimit(2).accessibilityHidden(true)
                        if mode == .running || mode == .starting {
                            Button("Stop…") { confirmStop = true }
                                .buttonStyle(.plain).font(.subheadline.weight(.medium)).foregroundStyle(Theme.emeraldText)
                                .padding(.leading, 4).contentShape(.rect.inset(by: -6)).accessibilityLabel("Stop \(game.name)")
                        }
                    }
                }
                Spacer(minLength: 0)
                Menu { options } label: { Image(systemName: "ellipsis").foregroundStyle(.secondary).frame(width: 26, height: 20).contentShape(.rect) }
                    .menuStyle(.button).buttonStyle(.borderless).menuIndicator(.hidden).tint(.secondary).fixedSize()
                    .accessibilityLabel("Options for \(game.name)")
                    .popover(isPresented: $advanced, arrowEdge: .bottom) { AdvancedView(game: game) }
            }
        }
        .confirmationDialog("Stop \(game.name)?", isPresented: $confirmStop) {
            Button("Stop \(isStore ? "it" : "game")", role: .destructive, action: stop)
            Button("Keep it open", role: .cancel) {}
        } message: { Text("Anything you haven't saved will be lost.") }
        .confirmationDialog("\(game.name) isn't showing a window", isPresented: $noWindow) {
            Button("Keep waiting", role: .cancel) {}
            Button("Stop \(isStore ? "it" : "game")", role: .destructive, action: stop)
        } message: { Text("It may still be starting. If nothing appears after a minute or two, stop it and try again.") }
    }

    private func stop() { library.stop(game) }

    // MARK: picture

    private var art: some View {
        Color.clear.aspectRatio(2 / 3, contentMode: .fit)
            .overlay { Cover(game: game) }
            .overlay { condition }
            .overlay(alignment: .bottom) {
                if let actionLabel, featured || hover || isFocused {
                    Label(actionLabel, systemImage: mode == .ready && !isStore ? "play.fill" : "arrow.up.forward.app.fill")
                        .font(.body.weight(.semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(Theme.gold, in: .capsule)
                        .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
                        .padding(.bottom, 14)
                        .transition(.opacity)
                }
            }
            .clipShape(.rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(contrast == .increased ? 0.6 : 0.12)))
            .shadow(color: .black.opacity(hover ? 0.3 : 0.18), radius: hover ? 12 : 6, y: hover ? 6 : 3)
            .overlay {
                if isFocused { RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.emeraldText, lineWidth: 3).padding(-5) }
            }
            .contentShape(.rect(cornerRadius: 12))
            .scaleEffect(hover && actionLabel != nil && !reduceMotion ? 1.02 : 1)
            .onHover { hover = $0 }
            .animation(.easeOut(duration: 0.15), value: hover)
    }

    @ViewBuilder private var condition: some View {
        switch mode {
        case .starting:
            Color.black.opacity(0.55)
            VStack(spacing: 14) {
                ProgressView().controlSize(.large).environment(\.colorScheme, .dark)
                Deciphered(text: "This can take a minute").font(.callout.weight(.medium)).foregroundStyle(.white).multilineTextAlignment(.center)
            }
            .padding(12)
        case .downloading, .paused:
            Color.black.opacity(0.55)
            if let d = game.downloading, d > 0 {
                ProgressView(value: d).tint(.white).environment(\.colorScheme, .dark)
                    .padding(14).frame(maxHeight: .infinity, alignment: .top)
            } else {
                Image(systemName: "clock").font(.system(size: 30, weight: .medium)).foregroundStyle(.white)
            }
        case .ready, .busy, .running: EmptyView()
        }
    }

    // MARK: options

    @ViewBuilder private var options: some View {
        if let actionLabel { Button(actionLabel, systemImage: mode == .ready && !isStore ? "play" : "arrow.up.forward.app", action: act) }
        if mode == .running || mode == .starting { Button("Stop…", systemImage: "stop") { confirmStop = true } }
        if mode == .ready {
            Button("Doesn't work? Try another way", systemImage: "wand.and.stars") { library.tryAnotherWay(game); library.play(game) }
        }
        Divider()
        if game.downloading == nil {
            Button("Make a Mac app for it", systemImage: "plus.app") { library.makeMacApp(game) }
        }
        Button("Show its files in Finder", systemImage: "folder") { NSWorkspace.shared.activateFileViewerSelecting([game.folder]) }
        if game.downloading == nil { Button("Advanced…", systemImage: "slider.horizontal.3") { advanced = true } }
        Divider()
        if case .steam = game.kind { Button("Uninstall in Steam…", systemImage: "trash") { library.remove(game) }.disabled(mode == .running || mode == .starting) }
        else { Button("Remove from Stele, keep its files", systemImage: "minus.circle") { library.remove(game) }.disabled(mode == .running || mode == .starting) }
    }
}

struct Cover: View {
    @EnvironmentObject var library: Library
    let game: Game
    var body: some View {
        if let c = library.cover(game) {
            Image(nsImage: c).resizable().scaledToFill()
        } else if case .steam(let id) = game.kind {
            AsyncImage(url: URL(string: "https://cdn.cloudflare.steamstatic.com/steam/apps/\(id)/library_600x900.jpg")) { $0.resizable().scaledToFill() } placeholder: { LabelCover(name: game.name, icon: nil) }
        } else { LabelCover(name: game.name, icon: library.icon(game)) }
    }
}

/// Stands in for missing artwork: a stone with the game's name on it.
struct LabelCover: View {
    let name: String
    let icon: NSImage?

    private static let stones: [Color] = [
        Color(red: 0.04, green: 0.30, blue: 0.20), Color(red: 0.10, green: 0.20, blue: 0.38), Color(red: 0.36, green: 0.13, blue: 0.10),
        Color(red: 0.24, green: 0.15, blue: 0.34), Color(red: 0.18, green: 0.20, blue: 0.21),
    ]
    // Always the same color for the same name.
    private var color: Color { Self.stones[name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % Self.stones.count] }

    var body: some View {
        ZStack {
            color
            VStack(spacing: 12) {
                if let icon { Image(nsImage: icon).resizable().interpolation(.high).scaledToFit().frame(width: 48, height: 48) }
                Text(name).font(.system(size: 17, weight: .semibold, design: .serif)).foregroundStyle(.white)
                    .multilineTextAlignment(.center).lineLimit(5).minimumScaleFactor(0.7)
                Capsule().fill(Theme.gold).frame(width: 26, height: 2)
            }
            .padding(.horizontal, 12)
        }
    }
}

/// Words that first show as strange signs and become readable from the start, the way Rosetta works
/// its way through a Windows game.
struct Deciphered: View {
    let text: String
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var read = 0
    private static let signs = Array("ΔΘΛΞΠΣΦΨΩ◇△▽")

    private var shown: String {
        String(text.enumerated().map { i, c in i < read || c == " " ? c : Self.signs[(i * 7 + read * 5) % Self.signs.count] })
    }
    var body: some View {
        // The finished words set the size, so nothing moves while they appear.
        Text(text).hidden().overlay { Text(reduceMotion ? text : shown).minimumScaleFactor(0.7) }
            .accessibilityElement(children: .ignore).accessibilityLabel(text)
            .task {
                while read < text.count {
                    do { try await Task.sleep(for: .milliseconds(70)) } catch { return }
                    read += 1
                }
            }
    }
}

struct AdvancedView: View {
    @EnvironmentObject var library: Library
    let game: Game

    /// Graphics choices are written to the engine's rules when the library refreshes.
    private var settings: Binding<GameSettings> {
        Binding(get: { library.settings[game.id] ?? GameSettings() }, set: { library.settings[game.id] = $0; library.refresh() })
    }
    private var arguments: Binding<String> {
        Binding(get: { library.settings[game.id]?.arguments ?? "" }, set: { library.settings[game.id, default: GameSettings()].arguments = $0 })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Advanced").font(.headline)
                Text("Most games don't need this. Changes apply the next time the game starts.")
                    .font(.callout).foregroundStyle(Theme.quietText).fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Graphics")
                Picker("Graphics", selection: settings.way) {
                    Text("Automatic").tag(Way?.none)
                    Divider()
                    ForEach(Way.allCases) { Text("\($0.label) (\($0.technical))").tag(Way?.some($0)) }
                }
                .labelsHidden().buttonSizing(.flexible)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text("Launch options")
                TextField("Launch options", text: arguments, prompt: Text("For example -windowed")).textFieldStyle(.roundedBorder).labelsHidden()
            }
            Toggle("Show frames per second", isOn: settings.showFPS)
        }
        .padding(18).frame(width: 300)
    }
}

// MARK: adding

struct AddView: View {
    /// Closes the sheet, then runs the action.
    let finish: ((() -> Void)?) -> Void
    @EnvironmentObject var library: Library
    @State private var dropping = false

    init(finish: @escaping ((() -> Void)?) -> Void) { self.finish = finish }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Add a game").font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
            VStack(spacing: 12) {
                Text("Drop a game or installer here").font(.headline)
                Button("Choose a file…") { if let u = chooseFile() { finish { library.open(u) } } }
                    .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut(.defaultAction)
                Text("Windows files end in .exe or .msi. A game's folder works too.").font(.callout).foregroundStyle(Theme.quietText)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 24)
            .background(Theme.gold.opacity(dropping ? 0.28 : 0.1), in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(dropping ? Theme.emeraldText : Theme.gold, style: StrokeStyle(lineWidth: dropping ? 2.5 : 1.5, dash: [7, 5])))
            .dropDestination(for: URL.self) { urls, _ in
                guard let u = urls.first else { return false }
                finish { library.open(u) }
                return true
            } isTargeted: { dropping = $0 }
            .padding(.top, 16)

            Text("Or install a game store").font(.headline).padding(.top, 24)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                if !Engine.hasSteam { StoreButton(name: "Steam") { finish { library.installSteam() } } }
                ForEach(Store.all) { s in StoreButton(name: s.name) { finish { library.install(s) } } }
            }
            .padding(.top, 10)

            HStack { Spacer(); Button("Cancel") { finish(nil) }.keyboardShortcut(.cancelAction).controlSize(.large).quiet() }.padding(.top, 22)
        }
        .padding(24).frame(width: 480)
    }
}

struct StoreButton: View {
    let name: String, action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack {
                Text(name).fontWeight(.medium)
                Spacer(minLength: 8)
                Text("Install").foregroundStyle(Theme.emeraldText)
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(.quaternary.opacity(hover ? 1 : 0.5), in: .rect(cornerRadius: 10)).contentShape(.rect)
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .accessibilityLabel("Install \(name)")
    }
}
