import Foundation
#if canImport(ImageIO)
import ImageIO
import UniformTypeIdentifiers
#endif

private func thumbnail(_ data: Data) -> Data? {
    #if canImport(ImageIO)
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
          let w = properties[kCGImagePropertyPixelWidth] as? Int, let h = properties[kCGImagePropertyPixelHeight] as? Int,
          w > 0, h > 0, w <= 4096, h <= 4096 else { return nil }
    let options: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true, kCGImageSourceThumbnailMaxPixelSize:128]
    guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
    let encoded = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(encoded, UTType.png.identifier as CFString, 1, nil) else { return nil }
    CGImageDestinationAddImage(dest, image, nil)
    return CGImageDestinationFinalize(dest) ? encoded as Data : nil
    #else
    return data
    #endif
}

struct AppIssue: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

final class Archive {
    let handle: UnsafeMutableRawPointer
    init(_ url: URL) throws {
        var error = [CChar](repeating: 0, count: 512)
        guard let opened = anpi_zip_open(url.path, &error, error.count) else {
            throw AppIssue("Không đọc được tệp nén. " + String(cString: error))
        }
        handle = opened
    }
    deinit { anpi_zip_close(handle) }
    var names: [String] {
        (0..<anpi_zip_count(handle)).compactMap { index in
            anpi_zip_name(handle, index).flatMap { String(validatingUTF8: $0) }
        }
    }
    var digest: String {
        var chars = [CChar](repeating: 0, count: 65)
        anpi_zip_digest(handle, &chars)
        return String(cString: chars)
    }
    func read(_ name: String, limit: Int) throws -> Data {
        var bytes: UnsafeMutablePointer<UInt8>?
        let size = anpi_zip_read(handle, name, limit, &bytes)
        guard size >= 0, let bytes else { throw AppIssue("Mục trong gói lỗi hoặc vượt giới hạn: " + name) }
        return Data(bytesNoCopy: bytes, count: Int(size), deallocator: .custom { p, _ in anpi_free(p) })
    }
}

struct EntryPoint: Codable, Hashable { var name, icon, main: String }
struct Game: Codable, Identifiable, Hashable {
    let id: String
    var name, version, vendor: String
    var entries: [EntryPoint]
    var selected = 0
    var favorite = false
    var lastPlayed: Date?
    var icon: Data?
    var tall = false
    var numericPad: Bool?
    var networkEnabled: Bool?
}

func manifestFields(_ bytes: Data) throws -> [String: String] {
    // Unfold bytes first; a 72-byte continuation can split a UTF-8 scalar.
    let raw = [UInt8](bytes)
    var lines = [[UInt8]](), position = 0
    while position < raw.count {
        let start = position
        while position < raw.count && raw[position] != 10 && raw[position] != 13 { position += 1 }
        let line = raw[start..<position]
        if position < raw.count && raw[position] == 13 { position += 1 }
        if position < raw.count && raw[position] == 10 { position += 1 }
        if line.isEmpty { break }
        if line.first == 32 && !lines.isEmpty { lines[lines.count - 1].append(contentsOf: line.dropFirst()) }
        else { lines.append(Array(line)) }
    }
    var result = [String: String]()
    for line in lines {
        guard let split = line.firstIndex(of: 58) else { continue }
        let name = String(decoding: line[..<split], as: UTF8.self).lowercased()
        let value = String(decoding: line.dropFirst(split + 1), as: UTF8.self)
        result[name] = value.trimmingCharacters(in: .whitespaces)
    }
    return result
}

actor Library {
    let base: URL
    private let fm = FileManager.default
    init(_ base: URL) { self.base = base }
    private func folder(_ name: String) -> URL { base.appendingPathComponent(name, isDirectory: true) }
    private func active(_ id: String) -> URL { folder("Games").appendingPathComponent(id) }
    private func retained(_ id: String) -> URL { folder("Kept").appendingPathComponent(id) }
    private func prepare() throws {
        for parent in ["Games", "Kept", "Staging", "Trash"] {
            try fm.createDirectory(at: folder(parent), withIntermediateDirectories: true)
        }
    }
    private func cleanContents(_ url: URL) throws {
        for child in try fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) { try fm.removeItem(at: child) }
    }
    // Before publishing an import and after unpublishing a removal, the directory is invisible to Home.
    func open() throws -> [Game] {
        try prepare()
        try cleanContents(folder("Staging"))
        try cleanContents(folder("Trash"))
        for dir in try fm.contentsOfDirectory(at: folder("Kept"), includingPropertiesForKeys: nil) {
            try pruneInstall(dir)
        }
        return try games()
    }
    func games() throws -> [Game] {
        try fm.contentsOfDirectory(at: folder("Games"), includingPropertiesForKeys: nil)
            .map { try JSONDecoder().decode(Game.self, from: Data(contentsOf: $0.appendingPathComponent("game.json"))) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
    private func pruneInstall(_ dir: URL) throws {
        for name in ["game.jar", "game.json", "runtime/suites", "runtime/suites.db", "runtime/suites.db.bak", "runtime/tmp", "runtime/jit"] {
            let path = dir.appendingPathComponent(name)
            if fm.fileExists(atPath: path.path) { try fm.removeItem(at: path) }
        }
    }
    private func write(_ game: Game, to dir: URL) throws {
        try JSONEncoder().encode(game).write(to: dir.appendingPathComponent("game.json"), options: .atomic)
    }
    func update(_ game: Game) throws {
        guard fm.fileExists(atPath: active(game.id).appendingPathComponent("game.jar").path) else {
            throw AppIssue("Game đã được gỡ.")
        }
        try write(game, to: active(game.id))
    }
    func remove(_ game: Game, keep: Bool) throws {
        let destination = keep ? retained(game.id) : folder("Trash").appendingPathComponent(UUID().uuidString)
        try fm.moveItem(at: active(game.id), to: destination)
        if keep { try pruneInstall(destination) } else { try fm.removeItem(at: destination) }
    }
    func paths(_ game: Game) throws -> (URL, URL) {
        let dir = active(game.id), home = dir.appendingPathComponent("runtime")
        let jar = dir.appendingPathComponent("game.jar")
        guard fm.fileExists(atPath: jar.path) else { throw AppIssue("Thiếu tệp JAR.") }
        try fm.createDirectory(at: home, withIntermediateDirectories: true)
        return (jar, home)
    }
    private func checkSpace(_ bytes: UInt64) throws {
        let attributes = try fm.attributesOfFileSystem(forPath: base.path)
        if let available = attributes[.systemFreeSize] as? NSNumber, available.uint64Value < bytes {
            throw AppIssue("Dung lượng trống không đủ để sao chép game.")
        }
    }
    func stage(_ url: URL) throws -> URL {
        try prepare()
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size > 0, size <= 96 << 20 else { throw AppIssue("Tệp phải nhỏ hơn hoặc bằng 96 MiB.") }
        try checkSpace(UInt64(size) + (4 << 20))
        let dest = folder("Staging").appendingPathComponent(UUID().uuidString).appendingPathExtension(url.pathExtension)
        do { try fm.copyItem(at: url, to: dest) } catch { try? fm.removeItem(at: dest); throw error }
        return dest
    }
    func discard(_ url: URL) { try? fm.removeItem(at: url) }
    func choices(_ url: URL) throws -> [String] {
        guard url.pathExtension.lowercased() == "zip" else { return [] }
        let names = try Archive(url).names.filter { $0.lowercased().hasSuffix(".jar") }.sorted()
        guard !names.isEmpty else { throw AppIssue("ZIP không chứa JAR.") }
        return names
    }
    func install(_ url: URL, member: String?) throws -> Game {
        let tmp = folder("Staging").appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: tmp) }
        let jar = tmp.appendingPathComponent("game.jar")
        if let member {
            let data = try Archive(url).read(member, limit: 64 << 20)
            try checkSpace(UInt64(data.count) + (4 << 20))
            try data.write(to: jar)
        } else {
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            try checkSpace(UInt64(size) + (4 << 20))
            try fm.copyItem(at: url, to: jar)
        }
        let archive = try Archive(jar), id = archive.digest
        guard !fm.fileExists(atPath: active(id).path) else { throw AppIssue("JAR này đã có trong thư viện.") }
        let names = Set(archive.names)
        guard let mf = names.first(where: { $0.uppercased() == "META-INF/MANIFEST.MF" }) else {
            throw AppIssue("Thiếu META-INF/MANIFEST.MF.")
        }
        let fields = try manifestFields(archive.read(mf, limit: 256 << 10))
        let entries = try fields.compactMap { (key, value) -> (Int, EntryPoint)? in
            guard key.hasPrefix("midlet-"), let number = Int(key.dropFirst(7)), number > 0 else { return nil }
            let parts = value.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 3, !parts[2].isEmpty,
                  names.contains(parts[2].replacingOccurrences(of: ".", with: "/") + ".class") else {
                throw AppIssue("Khai báo MIDlet không hợp lệ: " + key)
            }
            return (number, EntryPoint(name: parts[0], icon: parts[1], main: parts[2]))
        }.sorted { $0.0 < $1.0 }.map { $0.1 }
        guard let first = entries.first else { throw AppIssue("JAR không khai báo MIDlet.") }
        var game = Game(id: id, name: fields["midlet-name"] ?? first.name, version: fields["midlet-version"] ?? "",
                        vendor: fields["midlet-vendor"] ?? "", entries: entries)
        for icon in [fields["midlet-icon"] ?? "", first.icon] where !icon.isEmpty {
            if let data = try? archive.read(String(icon.drop(while: { $0 == "/" })), limit: 2 << 20),
               let image = thumbnail(data) { game.icon = image; break }
        }
        try write(game, to: tmp)
        if fm.fileExists(atPath: retained(id).path) {
            let kept = retained(id)
            try pruneInstall(kept)
            // Publish the original save directory with a single rename. A retry cleans staged install files.
            for name in ["game.jar", "game.json"] {
                try fm.moveItem(at: tmp.appendingPathComponent(name), to: kept.appendingPathComponent(name))
            }
            try fm.moveItem(at: kept, to: active(id))
        } else { try fm.moveItem(at: tmp, to: active(id)) }
        return game
    }
}
