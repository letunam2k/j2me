import Foundation

func require(_ ok: Bool, _ message: String) throws {
    if !ok { throw AppIssue("CHECK FAILED: " + message) }
}

@main struct Checks {
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let fixture = URL(fileURLWithPath: CommandLine.arguments[2])
        let results = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
        let lib = Library(root)
        try require(try await lib.open().isEmpty, "empty first launch")
        let stage = try await lib.stage(fixture)
        var game = try await lib.install(stage, member: nil)
        do { _ = try await lib.install(stage, member: nil); throw AppIssue("accepted duplicate") }
        catch let issue as AppIssue { try require(issue.message.contains("đã có"), "reject duplicate") }
        try require(game.name == "AnPi Key Probe" && game.entries.first?.main == "anpi.KeyProbe", "metadata")
        game.name = "Đã đổi tên"; game.favorite = true; game.lastPlayed = Date(); game.tall = true
        try await lib.update(game)
        let reopened = Library(root)
        try require(try await reopened.open() == [game], "persistent metadata")
        let parts: [UInt8] = Array("MIDlet-Name: Ti".utf8) + [0xe1, 0xba, 13, 10, 32, 0xbf] + Array("ng\r\n\r\nName: ignored".utf8)
        try require(try manifestFields(Data(parts))["midlet-name"] == "Tiếng", "UTF-8 continuation")
        let bounds = CGRect(x: 4, y: 8, width: 375, height: 230), rect = PadLayout.imageRect(in: bounds)
        let scale = rect.width/945
        func hit(_ x: CGFloat, _ y: CGFloat) -> Int? {
            PadLayout.key(at: CGPoint(x: rect.minX+x*scale, y: rect.minY+y*scale), in: bounds)
        }
        for (i,k) in PadLayout.keys.enumerated() {
            try require(hit(k.rect.midX,k.rect.midY) == i && hit(k.rect.minX+0.1,k.rect.minY+0.1) == i &&
                        hit(k.rect.maxX+1,k.rect.midY) == nil, "pad geometry")
        }
        try require(hit(472,45) == nil && hit(0,0) == nil && PadLayout.keys.count == 13, "inert decoration")
        var held = HeldKeys<Int>(), events = [String]()
        func send(_ c: Int32, _ d: Bool) { events.append("\(c):\(d)") }
        held.move(1,to: 2,send: send); held.move(2,to: 3,send: send)
        held.move(1,to: nil,send: send); held.releaseAll(send: send)
        try require(events == ["-3:true","-1:true","-3:false","-1:false"], "shared direction and cancellation")
        let (jar,home) = try await lib.paths(game)
        func probe(_ jar: URL, _ home: URL, expected: UInt8, interact: Bool) throws {
            let engine = try Interpreter(jar: jar, home: home, main: game.entries[0].main, height: 320)
            func capture(_ color: [UInt8], _ counter: UInt8, _ name: String) throws {
                let until = Date().addingTimeInterval(8)
                var seen = [UInt8]()
                while Date() < until {
                    if let pixels = try engine.tick() {
                        seen = Array(pixels.data[40..<43])
                        let stored = (0..<8).reduce(UInt8(0)) { $0 | ((pixels.data[$1*4] > 127 ? 1 : 0) << $1) }
                        if zip(seen,color).allSatisfy({ abs(Int($0)-Int($1)) <= 7 }) && stored == counter {
                            var ppm = Data("P6\n\(pixels.width) \(pixels.height)\n255\n".utf8)
                            for i in stride(from: 0, to: pixels.data.count, by: 4) { ppm.append(pixels.data[i..<i+3]) }
                            try ppm.write(to: results.appendingPathComponent(name + ".ppm"))
                            print("\(name): \(pixels.width)x\(pixels.height) RGB \(seen) RMS \(counter)")
                            return
                        }
                    }
                    Thread.sleep(forTimeInterval: 0.010)
                }
                throw AppIssue("Frame timeout: " + name + " last color " + String(describing: seen))
            }
            try capture([22,73,69],expected,"ready-\(expected)")
            if interact {
                engine.key(-5,down:true); try capture([37,77,161],1,"press")
                engine.key(-5,down:false); try capture([151,60,53],1,"release")
                engine.pause(true); engine.pause(false)
            }
        }
        try probe(jar,home,expected:0,interact:true)
        try await lib.remove(game,keep:true)
        try require(try await reopened.open().isEmpty,"removed after reopening")
        let stagedAgain = try await reopened.stage(fixture)
        let restored = try await reopened.install(stagedAgain,member:nil)
        try require(restored.id == game.id,"same installation identity")
        let restoredPaths = try await reopened.paths(restored)
        try probe(restoredPaths.0,restoredPaths.1,expected:1,interact:false)
        try await reopened.remove(restored,keep:false)
        try require(try await reopened.open().isEmpty,"complete removal")
        let finalStage = try await reopened.stage(fixture)
        let clean = try await reopened.install(finalStage,member:nil)
        let cleanPaths = try await reopened.paths(clean)
        try probe(cleanPaths.0,cleanPaths.1,expected:0,interact:false)
        let collection = try await reopened.stage(results.appendingPathComponent("collection.zip"))
        let members = try await reopened.choices(collection)
        try require(members == ["Thư viện/first.jar","Thư viện/second.jar"], "ZIP member selection")
        let variant = try await reopened.install(collection,member:members[1])
        try require(variant.id != clean.id && variant.version == "1.0.1" && variant.entries.count == 2, "version isolation and multi-MIDlet")
        await reopened.discard(collection)
        for name in ["bad.zip","no-jar.zip","bad.jar"] {
            let invalid = try await reopened.stage(results.appendingPathComponent(name))
            var rejected = false
            do {
                if name.hasSuffix(".zip") { _ = try await reopened.choices(invalid) }
                else { _ = try await reopened.install(invalid,member:nil) }
            } catch { rejected = true }
            await reopened.discard(invalid)
            try require(rejected, "malformed input " + name)
        }
        // Cancel after choosing a ZIP; reopening discards staging and preserves the library.
        _ = try await reopened.stage(results.appendingPathComponent("collection.zip"))
        try require(try await reopened.open().count == 2,"cancel/failed import preserves library")
        print("PASS ZIP selection, path rejection, invalid input, cancellation, version separation, multi-MIDlet")
        print("PASS import, duplicate, persistence, pad, JAR execution, input, RMS and both removal modes")
    }
}
