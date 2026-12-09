cask "typeitdown" do
  version "1.0.1"
  sha256 "072b31c5552f1c6c58fa34330db09d2069c65cd50fc73a1d5179efe028c6c671"

  url "https://github.com/Artlands/Typeitdown/releases/download/v#{version}/Typeitdown-#{version}-macOS-arm64.zip"
  name "Typeitdown"
  desc "Native Markdown editor with a mechanical typewriter mode"
  homepage "https://github.com/Artlands/Typeitdown"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :sonoma"
  depends_on arch: :arm64

  app "Typeitdown.app"

  zap trash: [
    "~/Library/Caches/com.typeitdown.app",
    "~/Library/HTTPStorages/com.typeitdown.app",
    "~/Library/Preferences/com.typeitdown.app.plist",
    "~/Library/Saved Application State/com.typeitdown.app.savedState",
    "~/Library/WebKit/com.typeitdown.app",
  ]

  caveats <<~EOS
    Typeitdown is ad-hoc signed. If macOS Gatekeeper blocks first launch,
    right-click Typeitdown.app → Open, or run:
      xattr -cr /Applications/Typeitdown.app
  EOS
end
