import SwiftUI
import UIKit
import UniformTypeIdentifiers
import AVFoundation

private let ink = Color(red: 0.25, green: 0.15, blue: 0.10)
private let paper = Color(red: 1.0, green: 0.96, blue: 0.85)
private let leaf = Color(red: 0.09, green: 0.36, blue: 0.24)

private struct GameFilePicker: UIViewControllerRepresentable {
    let finish: (URL?) -> Void
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let finish: (URL?) -> Void
        init(_ finish: @escaping (URL?) -> Void) { self.finish = finish }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { finish(urls.first) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { finish(nil) }
    }
    func makeCoordinator() -> Coordinator { Coordinator(finish) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
        picker.delegate = context.coordinator
        picker.directoryURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
        return picker
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}

private struct ArchiveSelection: Identifiable {
    let id = UUID()
    let url: URL
    let names: [String]
}

@MainActor final class HomeModel: ObservableObject {
    let library = Library(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("AnPiLibrary-v1"))
    @Published var games = [Game]()
    @Published var session: PlaySession?
    @Published var working = false
    @Published var message: String?
    @Published fileprivate var selection: ArchiveSelection?
    private var loaded = false
    private var pendingImport: URL?
    func perform(_ action: @escaping () async throws -> Void) {
        guard !working else { return }
        working = true
        Task {
            defer {
                working = false
                if let url = pendingImport { pendingImport = nil; pick(url) }
            }
            do { try await action() }
            catch {
                games = (try? await library.games()) ?? games
                message = error.localizedDescription
            }
        }
    }
    func open() {
        guard !loaded else { return }
        perform { self.games = try await self.library.open(); self.loaded = true }
    }
    func pick(_ source: URL) {
        guard session == nil else { message = "Đóng game trước khi nhập tệp."; return }
        guard ["jar","zip"].contains(source.pathExtension.lowercased()) else { message = "Chọn tệp .jar hoặc .zip."; return }
        if working { pendingImport = source; return }
        perform {
            if !self.loaded { self.games = try await self.library.open(); self.loaded = true }
            let scoped = source.startAccessingSecurityScopedResource()
            defer { if scoped { source.stopAccessingSecurityScopedResource() } }
            let staged = try await self.library.stage(source)
            do {
                let choices = try await self.library.choices(staged)
                if choices.count > 1 {
                    self.selection = ArchiveSelection(url: staged, names: choices)
                    return
                }
                _ = try await self.library.install(staged, member: choices.first)
                self.games = try await self.library.games()
            } catch { await self.library.discard(staged); throw error }
            await self.library.discard(staged)
        }
    }
    fileprivate func select(_ archive: ArchiveSelection, _ member: String?) {
        selection = nil
        perform {
            do {
                if let member { _ = try await self.library.install(archive.url, member: member) }
                self.games = try await self.library.games()
            } catch { await self.library.discard(archive.url); throw error }
            await self.library.discard(archive.url)
        }
    }
    func update(_ game: Game) {
        perform { try await self.library.update(game); self.games = try await self.library.games() }
    }
    func toggle(_ game: Game) { var copy = game; copy.favorite.toggle(); update(copy) }
    func remove(_ game: Game, keep: Bool) {
        guard session == nil else { message = "Đóng phiên chơi trước khi gỡ game."; return }
        perform { try await self.library.remove(game, keep: keep); self.games = try await self.library.games() }
    }
    func play(_ game: Game) {
        guard session == nil else { return }
        perform {
            let (jar, home) = try await self.library.paths(game)
            self.session = PlaySession(game, jar: jar, home: home) { [weak self] in
                guard let self, var copy = self.games.first(where: { $0.id == game.id }) else { return }
                copy.lastPlayed = Date()
                self.update(copy)
            }
        }
    }
}

private final class FilmLayer: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var video: AVPlayerLayer { layer as! AVPlayerLayer }
}

private struct Intro: UIViewRepresentable {
    func makeUIView(context: Context) -> FilmLayer {
        let view = FilmLayer()
        if let url = Bundle.main.url(forResource: "AnPi-2s", withExtension: "mp4") {
            let player = AVPlayer(url: url)
            player.isMuted = true
            view.video.videoGravity = .resizeAspectFill
            view.video.player = player
            player.play()
        }
        return view
    }
    func updateUIView(_ uiView: FilmLayer, context: Context) {}
    static func dismantleUIView(_ view: FilmLayer, coordinator: ()) { view.video.player?.pause(); view.video.player = nil }
}

private struct GameOptions: View {
    @State var game: Game
    let save: (Game) -> Void
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Tên hiển thị") { TextField("Tên game", text: $game.name) }
                Section("MIDlet khởi chạy") {
                    Picker("MIDlet", selection: $game.selected) {
                        ForEach(game.entries.indices, id: \.self) { index in
                            Text(game.entries[index].name.isEmpty ? game.entries[index].main : game.entries[index].name).tag(index)
                        }
                    }
                    Text(game.entries[game.selected].main).font(.caption.monospaced())
                }
                Section("Kết nối") { Toggle("Cho phép game dùng mạng", isOn: Binding(get: { game.networkEnabled == true }, set: { game.networkEnabled = $0 })) }
                Section("Điều khiển") {
                    Toggle("Dùng phím số 1–9", isOn: Binding(get: { game.numericPad == true }, set: { game.numericPad = $0 }))
                }
                Section("Màn hình game") { Picker("Độ phân giải", selection: $game.tall) {
                    Text("240 × 320").tag(false); Text("240 × 400").tag(true)
                } }
                if !game.vendor.isEmpty { LabeledContent("Nhà phát hành", value: game.vendor) }
            }.navigationTitle("Cài đặt game").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Hủy") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Lưu") {
                    game.name = game.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    save(game); dismiss()
                }.disabled(game.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) }
            }
        }
    }
}

@main struct AnPiApp: App {
    var body: some Scene { WindowGroup { Home() } }
}

struct Home: View {
    @StateObject private var model = HomeModel()
    @AppStorage("anpi.intro") private var showIntro = true
    @AppStorage("anpi.skin") private var skin = 0
    @Environment(\.scenePhase) var phase
    @State private var intro = false
    @State private var first = true
    @State private var pickedFile: URL?
    @State private var picker = false
    @State private var recent = false
    @State private var query = ""
    @State private var renameText = ""
    @State private var tab = 0
    @State private var deleting: Game?
    @State private var editing: Game?
    @State private var renaming: Game?
    private var visible: [Game] {
        let matches = model.games.filter {
            (tab != 1 || $0.favorite) && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)) &&
            (!recent || $0.lastPlayed != nil)
        }
        return recent ? matches.sorted { ($0.lastPlayed ?? .distantPast) > ($1.lastPlayed ?? .distantPast) } : matches
    }
    var body: some View {
        ZStack {
            paper.ignoresSafeArea()
            VStack(spacing: 0) {
                if tab <= 1 { library }
                else if tab == 2 { skins }
                else { settings }
                Divider()
                HStack {
                    tabButton(0,"house","Trang chủ")
                    tabButton(1,"heart","Yêu thích")
                    tabButton(2,"gamecontroller","Bàn phím")
                    tabButton(3,"gearshape","Cài đặt")
                }.padding(.vertical,6)
            }.foregroundStyle(ink).tint(leaf).disabled(model.working || intro)
            if model.working { ProgressView().padding().background(.regularMaterial, in: Capsule()) }
            if intro {
                Intro().ignoresSafeArea().onTapGesture { intro = false }.task {
                    try? await Task.sleep(nanoseconds: 2_050_000_000)
                    if !Task.isCancelled { intro = false }
                }
            }
        }.preferredColorScheme(.light)
        .onAppear { if first { first = false; intro = showIntro; model.open() } }
        .onChange(of: phase) { if $0 != .active { intro = false } }
        .onOpenURL { url in if url.isFileURL { intro = false; model.pick(url) } }
        .sheet(isPresented: $picker, onDismiss: {
            if let url = pickedFile { pickedFile = nil; model.pick(url) }
        }) {
            GameFilePicker { url in pickedFile = url; picker = false }
        }
        .sheet(item: $model.selection) { selection in
            NavigationStack {
                List(selection.names, id: \.self) { name in Button(name) { model.select(selection,name) } }
                    .navigationTitle("Chọn JAR")
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Hủy") { model.select(selection,nil) } } }
            }.interactiveDismissDisabled()
        }
        .sheet(item: $editing) { GameOptions(game: $0, save: model.update) }
        .fullScreenCover(item: $model.session) { s in GamePlayer(session: s, skin: skin) { model.session = nil } }
        .alert("Thông báo", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button("Đóng", role: .cancel) {}
        } message: { Text(model.message ?? "") }
        .alert("Đổi tên", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }),
               presenting: renaming) { g in
            TextField("Tên hiển thị", text: $renameText)
            Button("Lưu") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty { var copy = g; copy.name = name; model.update(copy) }
            }
            Button("Hủy", role: .cancel) {}
        }
        .confirmationDialog("Gỡ “" + (deleting?.name ?? "") + "”?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible, presenting: deleting) { game in
            Button("Gỡ game, giữ dữ liệu lưu", role: .destructive) { model.remove(game,keep:true) }
            Button("Xóa cả game và dữ liệu lưu", role: .destructive) { model.remove(game,keep:false) }
            Button("Hủy", role: .cancel) {}
        }
    }
    private func tabButton(_ i: Int, _ symbol: String, _ title: String) -> some View {
        Button { tab = i } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 18, weight: tab == i ? .bold : .regular))
                Text(title).font(.caption2.weight(tab == i ? .bold : .regular))
            }.frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(tab == i ? leaf : ink)
        }.accessibilityAddTraits(tab == i ? .isSelected : [])
    }
    @ViewBuilder private func actions(_ g: Game) -> some View {
        Button("Chơi") { model.play(g) }
        Button(g.favorite ? "Bỏ yêu thích" : "Yêu thích") { model.toggle(g) }
        Button("Đổi tên") { renameText = g.name; renaming = g }
        Button("Cài đặt game") { editing = g }
        Button("Xóa", role: .destructive) { deleting = g }
    }
    private func card(_ g: Game) -> some View {
        HStack(spacing: 10) {
            if let data = g.icon, let image = UIImage(data: data) {
                Image(uiImage: image).interpolation(.none).resizable().scaledToFit().frame(width:42,height:42)
            } else { Image("Fallback").resizable().interpolation(.none).frame(width:42,height:42) }
            VStack(alignment: .leading, spacing: 3) {
                Text(g.name).font(.headline)
                HStack {
                    if g.favorite { Image(systemName: "heart.fill").foregroundStyle(.red) }
                    Text(g.version.isEmpty ? g.vendor : "v" + g.version)
                }.font(.caption)
            }
            Spacer()
            Button { model.play(g) } label: { Image(systemName: "play.fill").frame(width:44,height:44) }
                .accessibilityLabel("Chơi " + g.name)
            Menu { actions(g) } label: { Image(systemName:"ellipsis").frame(width:44,height:44) }
                .accessibilityLabel("Quản lý " + g.name)
        }.padding(8).background(.white.opacity(0.65), in: RoundedRectangle(cornerRadius: 9))
        .overlay(RoundedRectangle(cornerRadius: 9).stroke(ink.opacity(0.28)))
        .contextMenu { actions(g) }
    }
    private var library: some View {
        ScrollView {
            VStack(spacing: 0) {
                Image("hero").resizable().interpolation(.none).scaledToFill().frame(maxWidth: .infinity)
                    .frame(height: 185).clipped().allowsHitTesting(false).accessibilityLabel("AnPi J2ME")
                Button { picker = true } label: { Label("Thêm game",systemImage:"plus").font(.headline)
                    .padding(.horizontal,18).frame(height:46).background(leaf,in:RoundedRectangle(cornerRadius:8))
                    .foregroundStyle(.white) }.padding(.top,8)
                VStack(alignment:.leading,spacing:12) {
                    HStack(alignment:.firstTextBaseline) {
                        Text(tab == 1 ? "Yêu thích" : "Thư viện").font(.title.bold())
                        Spacer(); Text("\(visible.count) game").font(.caption.monospacedDigit())
                    }
                    TextField("Tìm game",text:$query).textFieldStyle(.roundedBorder)
                    Picker("Danh sách",selection:$recent) { Text("Tất cả").tag(false); Text("Gần đây").tag(true) }
                        .pickerStyle(.segmented)
                    if visible.isEmpty {
                        Text(model.games.isEmpty ? "Chọn Thêm game để nhập tệp .jar hoặc .zip." : "Không tìm thấy game.")
                            .font(.callout).padding(.vertical)
                    }
                    LazyVStack(spacing:10) { ForEach(visible) { card($0) } }
                }.padding(16)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private var skins: some View {
        ScrollView {
            VStack(alignment: .leading, spacing:16) {
                Text("Bàn phím").font(.largeTitle.bold())
                LazyVGrid(columns:[GridItem(.adaptive(minimum:145))],spacing:16) {
                    ForEach(skinNames.indices,id: \.self) { i in
                        Button { skin = i } label: {
                            VStack(alignment:.leading,spacing:6) {
                                if let art = SkinArtwork.image(i) {
                                    Image(uiImage: art).resizable().interpolation(.none)
                                        .aspectRatio(945.0/502.0, contentMode: .fit)
                                } else { Text("Thiếu ảnh " + skinNames[i]) }
                                HStack { Text(skinNames[i]); Spacer(); if skin == i { Image(systemName:"checkmark.circle.fill") } }
                            }.padding(5).background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius:6))
                        }.accessibilityAddTraits(skin == i ? .isSelected : [])
                    }
                }
            }.padding()
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    private var settings: some View {
        VStack(alignment: .leading, spacing:20) {
            Text("Cài đặt").font(.largeTitle.bold())
            Toggle("Hiện intro khi mở app",isOn:$showIntro)
            Button("Xem lại intro") { intro = true }
            Spacer()
        }.padding().frame(maxWidth:.infinity, maxHeight:.infinity, alignment:.topLeading)
    }
}
