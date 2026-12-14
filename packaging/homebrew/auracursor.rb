# Homebrew Cask template for AuraCursor
# Before publishing to a Homebrew Tap:
# 1. Replace JingYao152 with your GitHub username or organization.
# 2. Run `./scripts/release.sh` and replace `version` and `sha256` below with the printed values.
# 3. Publish the GitHub Release with tag `v<VERSION>-b<BUILD>` (e.g. `v0.2-b1`) and verify with `brew audit --cask`.

cask "auracursor" do
  version "0.2,1"
  sha256 "14760dd96d43188c2e12df89376ecad40078b347a90c43a8b64c83d2047b763b"

  url "https://github.com/JingYao152/AuraCursor/releases/download/v#{version.csv.first}-b#{version.csv.second}/AuraCursor-#{version.csv.first}-b#{version.csv.second}-macos.zip"
  name "AuraCursor"
  desc "Offline native cursor studio for Windows, Cape, Xcursor, and SVG packs"
  homepage "https://github.com/JingYao152/AuraCursor"

  depends_on macos: ">= :sequoia"

  app "AuraCursor.app"

  uninstall quit: "com.auracursor.app"

  zap trash: [
    "~/Library/Application Support/AuraCursor",
    "~/Library/Caches/com.auracursor.app",
    "~/Library/Preferences/com.auracursor.app.plist",
    "~/Library/Saved Application State/com.auracursor.app.savedState",
  ]
end
