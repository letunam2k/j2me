import SwiftUI
import CoreGraphics

final class PlaySession: ObservableObject, Identifiable {
    let id = UUID()
    let game: Game
    @Published private(set) var image: CGImage?
    @Published private(set) var screen = LCDUIState.empty
    @Published private(set) var error: String?
    private let queue = DispatchQueue(label: "AnPi.Interpreter", qos: .userInitiated)
    // Only queue touches the interpreter, timer and lastScreen.
    private var engine: Interpreter?
    private var timer: DispatchSourceTimer?
    private var lastScreen = LCDUIState.empty

    init(_ game: Game, jar: URL, home: URL, ready: @escaping () -> Void) {
        self.game = game
        queue.async {
            do {
                self.engine = try Interpreter(jar: jar, home: home, main: game.entries[game.selected].main,
                                              height: game.tall ? 400 : 320, networkEnabled: game.networkEnabled == true)
                let timer = DispatchSource.makeTimerSource(queue: self.queue)
                timer.schedule(deadline: .now(), repeating: .nanoseconds(1_000_000_000 / 60), leeway: .milliseconds(1))
                timer.setEventHandler { [weak self] in self?.drawFrame() }
                self.timer = timer
                timer.resume()
                DispatchQueue.main.async(execute: ready)
            } catch { self.failed(error) }
        }
    }
    private func failed(_ failure: Error) {
        timer?.cancel(); timer = nil; engine = nil
        let message = failure.localizedDescription
        DispatchQueue.main.async { self.error = message }
    }
    private func drawFrame() {
        guard let engine, !engine.paused else { return }
        do {
            if let frame = try engine.tick(), let provider = CGDataProvider(data: frame.data as CFData),
               let cg = CGImage(width: frame.width, height: frame.height, bitsPerComponent: 8, bitsPerPixel: 32,
                                bytesPerRow: frame.width*4, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue),
                                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) {
                DispatchQueue.main.async { self.image = cg }
            }
            if lastScreen != engine.display {
                let state = engine.display
                lastScreen = state
                DispatchQueue.main.async { self.screen = state }
            }
        } catch { failed(error) }
    }
    func key(_ code: Int32, _ down: Bool) { queue.async { self.engine?.key(code, down: down) } }
    func pause(_ value: Bool) { queue.async { self.engine?.pause(value) } }
    func command(_ id: Int32) { queue.async { self.engine?.command(id) } }
    func choose(_ item: Int32, _ index: Int) { queue.async { self.engine?.choose(item, Int32(index)) } }
    func edit(_ item: Int32, _ text: String) { queue.async { self.engine?.edit(item,text) } }
    func close(_ done: @escaping () -> Void) {
        queue.async {
            self.timer?.cancel(); self.timer = nil
            self.engine = nil
            DispatchQueue.main.async(execute: done)
        }
    }
}

private struct NativeScreen: View {
    @ObservedObject var session: PlaySession
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let screen = session.screen.screen {
                    Text(screen.title).font(.headline)
                    if !screen.detail.isEmpty { Text(screen.detail) }
                }
                ForEach(session.screen.visibleItems) { item in
                    if !item.label.isEmpty { Text(item.label).bold() }
                    if item.type == .textField {
                        TextField(item.label, text: Binding(get: { item.text }, set: { session.edit(item.id,$0) }))
                            .textFieldStyle(.roundedBorder)
                    } else if !item.text.isEmpty { Text(item.text) }
                    ForEach(item.orderedChoices) { choice in
                        Button { session.choose(item.id,choice.index) } label: {
                            Label(choice.text, systemImage: choice.isSelected ? "checkmark.circle.fill" : "circle")
                        }
                    }
                }
                ForEach(session.screen.orderedCommands) { cmd in Button(cmd.label) { session.command(cmd.id) } }
            }.frame(maxWidth: .infinity, alignment: .leading).padding()
        }.background(Color(uiColor: .systemBackground))
    }
}

struct GamePlayer: View {
    @ObservedObject var session: PlaySession
    let skin: Int
    let leave: () -> Void
    @Environment(\.scenePhase) var phase
    @State private var closing = false
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button { closing = true; session.close(leave) } label: { Label("Thư viện", systemImage: "chevron.left") }
                Spacer()
                Text(session.game.name).lineLimit(1).font(.headline)
            }.padding(.horizontal).frame(minHeight: 44)
            ZStack {
                Color.black
                if let error = session.error {
                    Text(error).foregroundStyle(.white).padding()
                } else if session.screen.hasNativeScreen {
                    NativeScreen(session: session)
                } else if let img = session.image {
                    Image(decorative: img, scale: 1).interpolation(.none).resizable().scaledToFit()
                } else {
                    ProgressView("Đang mở MIDlet…").tint(.white).foregroundStyle(.white)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
            Keypad(skin: skin, numeric: session.game.numericPad == true, enabled: !closing && phase == .active && session.error == nil,
                   send: session.key).aspectRatio(945.0/502.0, contentMode: .fit)
        }.background(Color(uiColor: .secondarySystemBackground))
        .disabled(closing)
        .interactiveDismissDisabled()
        .onAppear { session.pause(phase != .active) }
        .onChange(of: phase) { session.pause($0 != .active) }
    }
}
