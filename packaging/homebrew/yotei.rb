cask "yotei" do
  version "0.1.0"
  sha256 :no_check # Replace with the SHA256 of Yotei-#{version}-arm64.dmg from SHA256SUMS.txt

  url "https://github.com/AboulEinein/yotei/releases/download/v#{version}/Yotei-#{version}-arm64.dmg"
  name "Yotei"
  desc "Lightweight native macOS menu bar calendar with Calendar Sets and privacy-first ticker"
  homepage "https://github.com/AboulEinein/yotei"

  depends_on macos: ">= :sequoia"

  app "Yotei.app"

  zap trash: [
    "~/Library/Application Support/Yotei",
    "~/Library/Preferences/com.adham.yotei.plist",
  ]

  caveats <<~EOS
    Yotei is ad-hoc signed (not Apple-notarized), so macOS Gatekeeper will warn on first launch.
    To open it once:
      1. Click Done, open System Settings -> Privacy & Security, scroll down, and click "Open Anyway"
      2. Or run: xattr -cr /Applications/Yotei.app
  EOS
end
