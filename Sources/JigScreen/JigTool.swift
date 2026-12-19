import Foundation
import JigScreenCore

/// Jig's own tool on this Mac, run in a login shell, so `gh` and `jq` are on the PATH.
enum JigTool {
    static var path: String { ("~/.claude/jig/bin/jig" as NSString).expandingTildeInPath }
    static var isHere: Bool { FileManager.default.isExecutableFile(atPath: path) }

    /// Runs `jig <arguments>` and waits for it. Each argument stays one argument: none reaches the shell as words.
    static func run(_ arguments: [String]) throws -> (code: Int32, out: Data) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = ["-lc", "exec \"$0\" \"$@\"", path] + arguments
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        let out = Pipe()
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let data = out.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, data)
    }

    /// Runs a command that answers with one JSON line, off the main thread.
    static func ask(_ arguments: [String], then: @escaping (Said) -> Void) {
        guard isHere else {
            then(Said(ok: false, did: nil, say: nil, why: "Jig is not set up on this Mac."))
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let said = (try? run(arguments)).map { Said.read($0.out) } ?? Said.read(Data())
            DispatchQueue.main.async { then(said) }
        }
    }
}
