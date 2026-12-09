import Foundation

// This JAR maps the number 3 to move-right. Gravity only changes the Y coordinate.
@main struct TetrisCheck {
    static func main() async throws {
        let base = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let lib = Library(base.appendingPathComponent("library"))
        _ = try await lib.open()
        let file = try await lib.stage(URL(fileURLWithPath: CommandLine.arguments[2]))
        var game = try await lib.install(file, member:nil)
        guard game.icon != nil, game.entries.first?.main == "Main" else { throw AppIssue("Unexpected game") }
        game.numericPad = true
        try await lib.update(game)
        let (jar, home) = try await lib.paths(game)
        let engine = try Interpreter(jar:jar,home:home,main:game.entries[0].main,height:320)
        func activeBlock(after: Int?, name: String) throws -> Int {
            let timeout = Date().addingTimeInterval(10)
            while Date() < timeout {
                if let p = try engine.tick() {
                    var minX = p.width
                    p.data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                        for y in 0..<p.height {
                            for x in 0..<minX {
                                let i = (y*p.width+x)*4
                                if bytes[i] > 245 && bytes[i+1] < 10 && bytes[i+2] < 10 { minX = x; break }
                            }
                        }
                    }
                    if minX < p.width, after == nil || minX > after! {
                        var ppm = Data("P6\n\(p.width) \(p.height)\n255\n".utf8)
                        for i in stride(from:0,to:p.data.count,by:4) { ppm.append(p.data[i..<i+3]) }
                        try ppm.write(to:base.appendingPathComponent(name + ".ppm"))
                        return minX
                    }
                }
                usleep(10000)
            }
            throw AppIssue("Không thấy khối Tetris tại vị trí mong đợi.")
        }
        let before = try activeBlock(after:nil,name:"tetris-start")
        var held = HeldKeys<Int>()
        held.numeric = game.numericPad == true
        let surface = CGRect(origin:.zero,size:PadLayout.size)
        let index = PadLayout.key(at:CGPoint(x:697,y:153),in:surface)
        held.move(1,to:index,send:engine.key)
        let after = try activeBlock(after:before,name:"tetris-right")
        held.move(1,to:nil,send:engine.key)
        print("PASS \(game.name) \(game.version), \(game.entries[0].main), \(game.icon?.count ?? 0) icon bytes, red block x \(before) -> \(after)")
    }
}
