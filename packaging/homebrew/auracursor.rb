cask "auracursor" do
  version "0.2,1"
  sha256 "14760dd96d43188c2e12df89376ecad40078b347a90c43a8b64c83d2047b763b"

  url "https://github.com/JingYao152/AuraCursor/releases/download/v#{version.csv.first}-b#{version.csv.second}/AuraCursor-#{version.csv.first}-b#{version.csv.second}-macos.zip"
  name "AuraCursor"
  desc "Offline native cursor studio for Windows, Cape, Xcursor, and SVG packs"
  homepage "https://github.com/JingYao152/AuraCursor"

  livecheck do
    url :url
    regex(/^v?(\d+(?:\.\d+)+)-b(\d+)$/i)
    strategy :github_releases do |json, regex|
      json.map do |release|
        next if release["draft"]

        match = release["tag_name"]&.match(regex)
        next if match.blank?

        "#{match[1]},#{match[2]}"
      end
    end
  end

  depends_on macos: :sequoia

  app "AuraCursor.app"

  uninstall quit: "com.auracursor.app"

  zap trash: [
    "~/Library/Application Support/AuraCursor",
    "~/Library/Caches/com.auracursor.app",
    "~/Library/Preferences/com.auracursor.app.plist",
    "~/Library/Saved Application State/com.auracursor.app.savedState",
  ]

  caveats <<~EOS
    AuraCursor #{version.csv.first}-b#{version.csv.second} is currently distributed without Apple notarization.
    If macOS Gatekeeper blocks first launch, clear the quarantine attribute once:
      xattr -cr "#{appdir}/AuraCursor.app"
  EOS
end
