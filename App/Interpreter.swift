import Foundation

struct ScreenEvent {
    let kind, componentID, parentID, componentType, index: Int32
    let arguments: (Int32, Int32, Int32, Int32)
    let value64: Int64
    let generation: UInt64
    let text, detail: String
}

struct Pixels {
    let data: Data
    let width, height: Int
}

// All calls for one instance run on a single serial queue; rendered frames own their bytes.
final class Interpreter {
    private let handle: UnsafeMutableRawPointer
    private var generation: UInt64 = 0
    private(set) var display = LCDUIState.empty
    private var held = Set<Int32>()
    private(set) var paused = false
    init(jar: URL, home: URL, main: String, height: Int32, networkEnabled: Bool = false) throws {
        guard let h = phoneme_create() else { throw AppIssue("Không tạo được máy ảo.") }
        handle = h
        try check(phoneme_configure(h, home.path, nil), "Cấu hình runtime")
        try check(phoneme_configure_jit(h, 0), "Chọn trình thông dịch")
        try check(phoneme_configure_keymap(h, -1, -2, -3, -4, -5, -6, -7), "Gán phím")
        if networkEnabled {
            try check(phoneme_configure_permission_prompt(h, { _, request in
                let allowed = request?.pointee.domain == Int32(PHONEME_PERMISSION_DOMAIN_NETWORK.rawValue)
                return PhoneMEPermissionResponse(decision: Int32((allowed ? PHONEME_PERMISSION_ALLOWED : PHONEME_PERMISSION_DENIED).rawValue),
                                                 scope: Int32(PHONEME_PERMISSION_SESSION.rawValue))
            }, nil), "Quyền kết nối mạng")
        }
        try check(phoneme_configure_app_frame_pacing(h, 1, 60, Int32(PHONEME_FRAME_PACING_NATIVE.rawValue)), "Nhịp vẽ")
        var suite: Int32 = 0
        try check(phoneme_install_jar(h, jar.path, &suite), "Cài JAR")
        try check(phoneme_start_system(h), "Khởi động runtime")
        try check(phoneme_start_midlet(h, suite, main, 1, 240, height), "Khởi động MIDlet")
    }
    deinit {
        phoneme_flush_rms(handle)
        phoneme_stop(handle)
        phoneme_destroy(handle)
    }
    private func check(_ code: Int32, _ stage: String) throws {
        guard code != 0 else { return }
        var error = [CChar](repeating: 0, count: 2048)
        _ = phoneme_copy_last_error_message(handle, &error, Int32(error.count))
        throw AppIssue("\(stage) (\(code)): " + String(cString: error))
    }
    func key(_ code: Int32, down: Bool) {
        if paused { return }
        if down { guard held.insert(code).inserted else { return } }
        else { guard held.remove(code) != nil else { return } }
        phoneme_send_key(handle, code, down ? 1 : 0)
    }
    func pause(_ value: Bool) {
        guard value != paused else { return }
        if value {
            for code in held { phoneme_send_key(handle, code, 0) }
            held.removeAll()
            phoneme_pump_events(handle)
            phoneme_flush_rms(handle)
            phoneme_suspend(handle)
        } else { phoneme_resume(handle) }
        paused = value
    }
    func command(_ id: Int32) { phoneme_lcdui_select_command(handle, id) }
    func choose(_ item: Int32, _ index: Int32) { phoneme_lcdui_set_choice(handle, item, index, 1) }
    func edit(_ item: Int32, _ text: String) { phoneme_lcdui_set_text(handle, item, text, Int32(text.utf16.count)) }
    private func drain() {
        var raw = PhoneMELCDUIEvent()
        for _ in 0..<256 {
            guard phoneme_poll_lcdui_event(handle, &raw) != 0 else { break }
            let text = withUnsafeBytes(of: &raw.text) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
            let detail = withUnsafeBytes(of: &raw.detail) { String(decoding: $0.prefix(while: { $0 != 0 }), as: UTF8.self) }
            display.apply(ScreenEvent(kind: raw.kind, componentID: raw.component_id, parentID: raw.parent_id,
                componentType: raw.component_type, index: raw.index, arguments: (raw.arg0, raw.arg1, raw.arg2, raw.arg3),
                value64: raw.value64, generation: raw.generation, text: text, detail: detail))
        }
    }
    func tick() throws -> Pixels? {
        guard !paused else { return nil }
        var w: Int32 = 0, h: Int32 = 0, next: UInt64 = 0
        let ptr = phoneme_acquire_frame_rgba_since(handle, generation, &w, &h, &next)
        var frame: Pixels?
        if let ptr {
            defer { phoneme_release_frame_rgba(handle) }
            if w > 0, h > 0, w <= 2048, h <= 2048 {
                frame = Pixels(data: Data(bytes: ptr, count: Int(w)*Int(h)*4), width: Int(w), height: Int(h))
                generation = next
            }
        }
        drain()
        switch phoneme_midlet_state(handle, 1) {
        case 4:
            var error = [CChar](repeating: 0, count: 2048)
            _ = phoneme_copy_midlet_error_message(handle, 1, &error, Int32(error.count))
            throw AppIssue("MIDlet đã dừng. " + String(cString: error))
        case 3: throw AppIssue("MIDlet đã kết thúc.")
        default: return frame
        }
    }
}
