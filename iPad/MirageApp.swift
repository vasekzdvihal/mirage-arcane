import GoogleSignIn
import PhotosUI
import SwiftUI

@main
struct MirageIPadApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            StageView()
                .background(ExternalDisplayRegistrar().frame(width: 0, height: 0))
                .environment(model)
                .preferredColorScheme(.dark)
                .tint(Color(red: 0.86, green: 0.68, blue: 0.36))
                .statusBarHidden(true)
                .onOpenURL { GIDSignIn.sharedInstance.handle($0) }
                .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        }
    }
}

private enum ActiveSheet: Identifiable {
    case setup, log, edit(Preset)
    var id: String {
        switch self {
        case .setup: "setup"
        case .log: "log"
        case .edit(let preset): preset.id
        }
    }
}

struct StageView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var sheet: ActiveSheet?

    private let columns = [GridItem(.adaptive(minimum: 300), spacing: 20)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    ForEach(Array(model.sections.enumerated()), id: \.offset) { _, section in
                        VStack(alignment: .leading, spacing: 12) {
                            if let title = section.title {
                                Text(title)
                                    .font(.system(.title3, design: .serif).weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            LazyVGrid(columns: columns, spacing: 20) {
                                ForEach(section.presets) { preset in
                                    Button { model.fire(preset) } label: { PresetTile(preset: preset) }
                                        .buttonStyle(.plain)
                                        .contextMenu {
                                            Button("Edit", systemImage: "pencil") { sheet = .edit(preset) }
                                            Button("Delete", systemImage: "trash", role: .destructive) { model.delete(preset) }
                                        }
                                }
                            }
                        }
                    }
                }
                .padding(24)
            }
            .background(Color(red: 0.06, green: 0.05, blue: 0.08))
            .navigationTitle("Mirage Arcane")
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    ConnectionPill(symbol: "lightbulb.fill", isOn: model.huePaired)
                    ConnectionPill(symbol: "music.note", isOn: model.spotifyLoggedIn && !model.outputName.isEmpty)
                    ConnectionPill(symbol: "desktopcomputer", isOn: model.macPlayer.isFound && model.macPlayer.key != nil)
                    ConnectionPill(symbol: "tv.fill", isOn: model.tv.isConnected || ExternalStage.shared.isConnected)
                }
                ToolbarItem(placement: .principal) {
                    if model.cloud.campaigns.count > 1 {
                        Picker("Campaign", selection: Binding(
                            get: { model.selectedCampaign?.id },
                            set: { model.selectedCampaignID = $0 })) {
                            ForEach(model.cloud.campaigns) { Text($0.name).tag(String?.some($0.id)) }
                        }
                        .pickerStyle(.menu)
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Stop sound", systemImage: "stop.fill") { model.stopSound() }
                    Button("Log", systemImage: "list.bullet.rectangle") { sheet = .log }
                    Button("Setup", systemImage: "gearshape") { sheet = .setup }
                    Button("Add", systemImage: "plus") { sheet = .edit(Preset(name: "New scene")) }
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.realizeLightDesigns() }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .setup: SetupView()
            case .log: LogView()
            case .edit(let preset): PresetEditor(preset: preset)
            }
        }
    }
}

private struct ConnectionPill: View {
    let symbol: String
    let isOn: Bool
    var body: some View {
        Image(systemName: symbol)
            .font(.footnote)
            .foregroundStyle(isOn ? Color.green : Color.red.opacity(0.85))
    }
}

struct PresetTile: View {
    @Environment(AppModel.self) private var model
    let preset: Preset

    var body: some View {
        let isActive = model.activePresetID == preset.id
        ZStack(alignment: .bottomLeading) {
            Color.black
                .overlay {
                    if let hash = preset.imageHash, let image = Store.image(hash) {
                        Image(uiImage: image).resizable().scaledToFill()
                    }
                }
                .clipped()
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            HStack(alignment: .lastTextBaseline) {
                Text(preset.name)
                    .font(.system(.title3, design: .serif).weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                Spacer(minLength: 12)
                HStack(spacing: 10) {
                    ForEach(Channel.allCases) { channel in
                        StatusIcon(channel: channel, status: model.statuses[preset.id]?[channel] ?? .idle)
                    }
                }
            }
            .padding(16)
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(isActive ? Color.accentColor : Color.white.opacity(0.08), lineWidth: isActive ? 3 : 1)
        }
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .accessibilityLabel(preset.name)
    }
}

private struct StatusIcon: View {
    let channel: Channel
    let status: ChannelStatus

    private var color: Color {
        switch status {
        case .idle, .skipped: .white.opacity(0.35)
        case .working: .yellow
        case .ok: .green
        case .failed: .red
        }
    }

    var body: some View {
        Image(systemName: channel.symbol)
            .font(.footnote)
            .foregroundStyle(color)
            .symbolEffect(.pulse, isActive: status == .working)
    }
}

struct LogView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                Text(model.logText.isEmpty ? "Nothing yet. Tap a scene." : model.logText)
                    .font(.system(.footnote, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding()
            }
            .navigationTitle("Log")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { ShareLink(item: model.logText) }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
    }
}

struct SetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Account") {
                    switch model.cloud.authState {
                    case .unconfigured:
                        Text("Firebase is not configured in this build.").foregroundStyle(.secondary)
                    case .signedOut:
                        Button("Sign in with Google") { Task { await model.cloud.signIn() } }
                    case .signedIn(let email):
                        Text(email)
                        Button("Sign out", role: .destructive) { model.cloud.signOut() }
                    }
                    if !model.cloud.message.isEmpty { Text(model.cloud.message).foregroundStyle(.secondary) }
                }

                Section("Hue Bridge") {
                    TextField("Bridge address", text: Binding(get: { model.bridgeIP }, set: { model.setBridgeIP($0) }))
                        .keyboardType(.numbersAndPunctuation)
                        .autocorrectionDisabled()
                    Button("Find bridge on the network") { Task { await model.findBridge() } }
                    Button(model.huePaired ? "Pair again (press the bridge button first)" : "Pair (press the bridge button first)") {
                        Task { await model.pairBridge() }
                    }
                    if !model.hueMessage.isEmpty { Text(model.hueMessage).foregroundStyle(.secondary) }
                }

                Section {
                    TextField("Client ID", text: Binding(get: { model.spotifyClientID }, set: { model.setClientID($0.trimmingCharacters(in: .whitespaces)) }))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if model.spotifyLoggedIn {
                        Button("Log out", role: .destructive) { model.logoutSpotify() }
                    } else {
                        Button("Log in to Spotify") { Task { await model.loginSpotify() } }
                    }
                    Button("Refresh players and playlists") { Task { await model.refreshSpotify() } }
                    if !model.spotifyMessage.isEmpty { Text(model.spotifyMessage).foregroundStyle(.secondary) }
                } header: {
                    Text("Spotify")
                } footer: {
                    Text("Redirect URI to register in the Spotify dashboard: \(SpotifyClient.redirectURI)")
                }

                Section("Music output") {
                    if model.spotifyDevices.isEmpty {
                        Text("No players visible. Open Spotify on your computer and press play once, then refresh.")
                            .foregroundStyle(.secondary)
                    }
                    ForEach(model.spotifyDevices) { device in
                        Button { model.chooseOutput(device) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(device.name).foregroundStyle(.primary)
                                    Text(device.type + (device.is_active ? ", active" : "")).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                if device.name == model.outputName { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }

                Section {
                    if let address = model.macPlayer.address {
                        Label("Found at \(address)", systemImage: "checkmark.circle.fill")
                    } else {
                        Label("Not found. Start it on the Mac with: pnpm --dir mac-player start", systemImage: "desktopcomputer")
                    }
                    SecureField("Mac player key", text: Binding(
                        get: { model.macPlayer.key ?? "" },
                        set: { model.setMacPlayerKey($0.trimmingCharacters(in: .whitespacesAndNewlines)) }))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Check") { Task { await model.checkMacPlayer() } }
                    if !model.macPlayerMessage.isEmpty { Text(model.macPlayerMessage).foregroundStyle(.secondary) }
                } header: {
                    Text("Mac player (YouTube)")
                } footer: {
                    Text("The Mac player prints its key when it starts. Copy it on the Mac and paste it here.")
                }

                Section("Projector") {
                    if ExternalStage.shared.isConnected {
                        Label("Second screen connected", systemImage: "checkmark.circle.fill")
                    } else if model.tv.isConnected {
                        Label("Apple TV app connected", systemImage: "checkmark.circle.fill")
                    } else {
                        Label("Not connected. Open Control Center, tap Screen Mirroring, and choose your Apple TV.",
                              systemImage: "airplayvideo")
                    }
                }
            }
            .navigationTitle("Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

private enum MusicSource: String, CaseIterable, Identifiable {
    case none = "None", spotify = "Spotify", youtube = "YouTube"
    var id: String { rawValue }
}

struct PresetEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var preset: Preset
    @State private var photo: PhotosPickerItem?
    @State private var musicSource: MusicSource
    @State private var spotify: SpotifyMusic
    @State private var musicLink: String
    @State private var musicVolume: Int
    @State private var effectLink: String
    @State private var effectVolume: Int
    @State private var isSaving = false

    init(preset: Preset) {
        _preset = State(initialValue: preset)
        var spotify = SpotifyMusic(uri: "")
        var musicClip: YouTubeClip?
        switch preset.music {
        case .spotify(let music): spotify = music
        case .youtube(let clip): musicClip = clip
        case nil: break
        }
        _musicSource = State(initialValue: preset.music == nil ? .none : musicClip == nil ? .spotify : .youtube)
        _spotify = State(initialValue: spotify)
        _musicLink = State(initialValue: musicClip.map { "https://youtu.be/\($0.videoId)" } ?? "")
        _musicVolume = State(initialValue: musicClip?.volume ?? 100)
        _effectLink = State(initialValue: preset.effect.map { "https://youtu.be/\($0.videoId)" } ?? "")
        _effectVolume = State(initialValue: preset.effect?.volume ?? 100)
    }

    private var canSave: Bool {
        switch musicSource {
        case .none: break
        case .spotify: if spotify.uri.isEmpty { return false }
        case .youtube: if YouTubeClip.videoID(from: musicLink) == nil { return false }
        }
        return effectLink.isEmpty || YouTubeClip.videoID(from: effectLink) != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Scene") {
                    TextField("Name", text: $preset.name)
                    VStack(alignment: .leading) {
                        Text("Transition: \(preset.fadeSeconds, specifier: "%.1f") s")
                        Slider(value: $preset.fadeSeconds, in: 0...10, step: 0.5)
                    }
                }

                if !model.cloud.locations.isEmpty {
                    Section("Location") {
                        Picker("Location", selection: $preset.locationId) {
                            Text("Unsorted").tag(String?.none)
                            ForEach(model.cloud.locations) { Text($0.name).tag(String?.some($0.id)) }
                        }
                    }
                }

                Section("Lights") {
                    Picker("Hue scene", selection: $preset.hueSceneID) {
                        Text("None").tag(String?.none)
                        ForEach(model.hueScenes) { scene in
                            Text("\(scene.room) · \(scene.name)").tag(String?.some(scene.id))
                        }
                    }
                    Toggle("Animated (dynamic scene)", isOn: $preset.hueDynamic)
                }

                Section {
                    Picker("Source", selection: $musicSource) {
                        ForEach(MusicSource.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    switch musicSource {
                    case .none:
                        EmptyView()
                    case .spotify:
                        Picker("Playlist", selection: $spotify.uri) {
                            Text("Choose…").tag("")
                            if !spotify.uri.isEmpty, !model.playlists.contains(where: { $0.uri == spotify.uri }) {
                                Text(spotify.name ?? spotify.uri).tag(spotify.uri)
                            }
                            ForEach(model.playlists) { Text($0.name).tag($0.uri) }
                        }
                        Toggle("Shuffle", isOn: $spotify.shuffle)
                        Toggle("Set volume", isOn: Binding(
                            get: { spotify.volume != nil },
                            set: { spotify.volume = $0 ? 50 : nil }))
                        if let volume = spotify.volume {
                            VolumeSlider(volume: Binding(get: { volume }, set: { spotify.volume = $0 }))
                        }
                    case .youtube:
                        YouTubeFields(link: $musicLink, volume: $musicVolume)
                    }
                } header: {
                    Text("Music")
                } footer: {
                    Text("None keeps the music that is already playing. YouTube plays on the Mac player and pauses Spotify.")
                }

                Section {
                    YouTubeFields(link: $effectLink, volume: $effectVolume)
                } header: {
                    Text("Effect")
                } footer: {
                    Text("A YouTube sound over the music, such as a thunderstorm. It loops until the next scene. Leave empty to stop the previous effect.")
                }

                Section("Projector image") {
                    if let hash = preset.imageHash, let image = Store.image(hash) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220)
                    }
                    PhotosPicker("Choose image", selection: $photo, matching: .images)
                }
            }
            .navigationTitle(preset.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") { Task { await save() } }
                        .disabled(!canSave || isSaving)
                }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        preset.imageHash = Store.importImage(image)
                    }
                }
            }
        }
    }

    private func save() async {
        isSaving = true
        var result = preset
        switch musicSource {
        case .none:
            result.music = nil
        case .spotify:
            var music = spotify
            music.name = model.playlists.first { $0.uri == music.uri }?.name ?? music.name
            result.music = .spotify(music)
        case .youtube:
            result.music = await clip(link: musicLink, volume: musicVolume, previous: preset.music.flatMap {
                if case .youtube(let clip) = $0 { clip } else { nil }
            }).map(MusicSlot.youtube)
        }
        result.effect = effectLink.isEmpty ? nil : await clip(link: effectLink, volume: effectVolume, previous: preset.effect)
        model.save(result)
        dismiss()
    }

    /// Keeps the known title when the video is unchanged, and asks YouTube for it otherwise.
    private func clip(link: String, volume: Int, previous: YouTubeClip?) async -> YouTubeClip? {
        guard let id = YouTubeClip.videoID(from: link) else { return nil }
        let title = previous?.videoId == id ? previous?.title : await YouTubeClip.title(of: id)
        return YouTubeClip(videoId: id, title: title, volume: volume)
    }
}

private struct YouTubeFields: View {
    @Binding var link: String
    @Binding var volume: Int

    var body: some View {
        TextField("YouTube link", text: $link)
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        if !link.isEmpty, YouTubeClip.videoID(from: link) == nil {
            Text("This is not a YouTube video link.").foregroundStyle(.red)
        }
        if !link.isEmpty { VolumeSlider(volume: $volume) }
    }
}

private struct VolumeSlider: View {
    @Binding var volume: Int

    var body: some View {
        HStack {
            Text("Volume")
            Slider(value: Binding(get: { Double(volume) }, set: { volume = Int($0) }), in: 0...100, step: 5)
            Text("\(volume)").monospacedDigit().foregroundStyle(.secondary).frame(width: 36, alignment: .trailing)
        }
    }
}
