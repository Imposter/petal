#!/bin/bash
# Prints the Homebrew cask for a Petal release.
#   scripts/render-cask.sh <version> <dmg-sha256> [owner/repo]
set -euo pipefail

VERSION="${1:?usage: render-cask.sh <version> <sha256> [owner/repo]}"
VERSION="${VERSION#v}"
SHA256="${2:?missing sha256}"
REPO="${3:-Imposter/petal}"

[[ "$SHA256" =~ ^[0-9a-f]{64}$ ]] || { echo "invalid sha256: $SHA256" >&2; exit 1; }

cat <<CASK
cask "petal" do
  version "${VERSION}"
  sha256 "${SHA256}"

  url "https://github.com/${REPO}/releases/download/v#{version}/Petal-#{version}.dmg"
  name "Petal"
  desc "Disk space analyzer with a sunburst map of your files"
  homepage "https://github.com/${REPO}"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: :sonoma

  app "Petal.app"

  uninstall quit: "app.petal.Petal"

  zap trash: [
    "~/Library/Application Support/Petal",
    "~/Library/Preferences/app.petal.Petal.plist",
  ]

  caveats <<~EOS
    To see every file, allow Petal under
    System Settings → Privacy & Security → Full Disk Access.

    If the release isn't notarized, macOS says it "could not verify Petal"
    the first time: click Done, then Open Anyway in Privacy & Security.
  EOS
end
CASK
