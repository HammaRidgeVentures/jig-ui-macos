import AppKit

// `--version` answers before the app starts, so it works with no display (a package manager's test).
if CommandLine.arguments.contains("--version") {
    print(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")
    exit(0)
}

// So does `--help`. A flag this app doesn't know gets the same words, and never a second copy of the app.
let help = """
Jig Screen: what your Claude Code agents are doing, on a screen you can read from across the room.

  jig-screen                      open the app. When it runs already, show the screen now
  jig-screen --status             print what the app reads: how many sessions are blocked, working and done
  jig-screen --snapshot out.png   draw the screen into a picture
  jig-screen --version            print the version

The settings are in the menu bar, under the small agent's head.
https://github.com/HammaRidgeVentures/jig-ui-macos
"""
if CommandLine.arguments.contains(where: ["--help", "-h"].contains) {
    print(help)
    exit(0)
}
let flags = ["--status", "--snapshot", "--film", "--icon-frames", "--check-menu", "--preview", "--inbox", "--size", "--source",
             "--no-queue", "--photos", "--new", "--flying", "--at", "--clear", "--agents", "--cpu", "--logo", "--unfold", "--all-picks", "--hide-names", "--battery"]
if let unknown = CommandLine.arguments.dropFirst().first(where: { $0.hasPrefix("--") && !flags.contains($0) }) {
    FileHandle.standardError.write(Data("jig-screen: \(unknown) is no option.\n\n\(help)\n".utf8))
    exit(64)
}

// A menu bar app: no Dock icon, no main window.
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
