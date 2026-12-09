# Homebrew Cask template for AuraCursor
# Before publishing to a Homebrew Tap:
# 1. Replace JingYao152 with your GitHub username or organization.
# 2. Run `./scripts/release.sh` and replace `version` and `sha256` below with the printed values.
# 3. Publish the GitHub Release with tag `v<VERSION>-b<BUILD>` (e.g. `v0.1-b1`) and verify with `brew audit --cask`.

cask "auracursor" do
  version "0.1,1"
  sha256 "1942b880f3476370b9a812c83f7494db1cec4146339dafbfa3ac15f5ba2c587c"

  url "https://github.com/JingYao152/AuraCursor/releases/download/v#{version.csv.first}-b#{version.csv.second}/AuraCursor-#{version.csv.first}-b#{version.csv.second}-macos.zip"
  name "AuraCursor"
  desc "Offline native macOS cursor studio for Windows, Cape, Xcursor, and SVG packs"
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
