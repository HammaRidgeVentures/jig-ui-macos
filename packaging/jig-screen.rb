# The Homebrew formula for Jig Screen. This is the copy of record: the one that installs lives in
# the tap, HammaRidgeVentures/homebrew-tap, as Formula/jig-screen.rb.
#
# It builds from source, so the app needs no Apple notarizing.
# For a new version, set VERSION and commit, then run `make release`. It writes `url` and `sha256` here and in the tap.
# The source comes from a file on the release, not from GitHub's archive link: GitHub counts a release file's downloads.
class JigScreen < Formula
  desc "Status screen for your Claude Code sessions when your Mac is idle"
  homepage "https://github.com/HammaRidgeVentures/jig-ui-macos"
  url "https://github.com/HammaRidgeVentures/jig-ui-macos/releases/download/v0.17.0/jig-screen-0.17.0.tar.gz"
  sha256 "55711aede907d59f6445fefba3dd7bd9e619649dfe56ca57665accc78c0caa0b"
  license "MIT"

  depends_on macos: :ventura

  def install
    # SwiftPM has a sandbox of its own, which can't start inside Homebrew's.
    ENV["SWIFT_BUILD_FLAGS"] = "--disable-sandbox"
    system "bash", "scripts/bundle.sh"
    prefix.install "build/Jig Screen.app"
    (bin/"jig-screen").write <<~SH
      #!/bin/bash
      # Opens Jig Screen. With an argument (--version, --snapshot out.png), runs the program itself.
      app="#{opt_prefix}/Jig Screen.app"
      if [ $# -gt 0 ]; then exec "$app/Contents/MacOS/JigScreen" "$@"; fi
      exec open "$app"
    SH
  end

  service do
    run [opt_prefix/"Jig Screen.app/Contents/MacOS/JigScreen"]
    process_type :interactive
  end

  def caveats
    <<~EOS
      Start Jig Screen now, and at every login:
        brew services start jig-screen
      Or open it once:
        jig-screen
      Then set the macOS screen saver to Never. Keep display sleep and the password.
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/jig-screen --version")
  end
end
