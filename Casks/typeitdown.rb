cask "typeitdown" do
  version "1.0.2"
  sha256 "aa40675652839056f97931884acabab11d26e204f9f8aefe37be7b972babb22f"

  url "https://github.com/Artlands/Typeitdown/releases/download/v#{version}/Typeitdown-#{version}-macOS-arm64.zip"
  name "Typeitdown"
  desc "Native Markdown editor with a mechanical typewriter mode"
  homepage "https://github.com/Artlands/Typeitdown"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :sonoma
  depends_on arch: :arm64

  app "Typeitdown.app"

  zap trash: [
    "~/Library/Caches/com.typeitdown.app",
    "~/Library/HTTPStorages/com.typeitdown.app",
    "~/Library/Preferences/com.typeitdown.app.plist",
    "~/Library/Saved Application State/com.typeitdown.app.savedState",
    "~/Library/WebKit/com.typeitdown.app",
  ]
end
