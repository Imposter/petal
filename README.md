<div align="center">

<img src="docs/icon.png" width="128" height="128" alt="Petal icon">

# Petal

**See what's filling your disk, and clear it out. Free, native, and in Liquid Glass.**

A disk space analyzer for macOS, inspired by DaisyDisk and built from scratch with SwiftUI.<br>
Scan a disk in seconds, explore it as an interactive sunburst map, and collect the big stuff for deletion.

[![CI](https://github.com/Imposter/petal/actions/workflows/ci.yml/badge.svg)](https://github.com/Imposter/petal/actions/workflows/ci.yml)
[![Latest release](https://img.shields.io/github/v/release/Imposter/petal?include_prereleases&sort=semver&label=release)](https://github.com/Imposter/petal/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-000?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-5.9%2B-F05138?logo=swift&logoColor=white)
![Universal](https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-6E56CF)

[Features](#-features) · [Install](#-install) · [How it works](#-how-it-works) · [Shortcuts](#%EF%B8%8F-shortcuts) · [Build](#-build-from-source) · [Roadmap](#%EF%B8%8F-roadmap)

<br>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-map-dark.png">
  <img src="docs/screenshot-map-light.png" alt="Petal showing the startup disk as a sunburst map, with the largest folders listed beside it" width="880">
</picture>

<sub>Every ring is a level of folders, and every arc is as wide as the space it takes. Hover to see what it is, click to go in.</sub>

</div>

---

## ✨ Features

<table>
<tr>
<td width="50%" valign="top">

### ⚡️ Fast scans
- **A whole startup disk in seconds**: about a million files per 5 seconds on Apple silicon
- Reads folders in bulk with `getattrlistbulk(2)`, on every core at once, with no `stat` per file
- Counts **space on disk**, not file length, and counts **hard links once**, so totals match `du`
- **Never downloads** iCloud or other cloud files just to measure them
- Stays on the disk you picked: other volumes mounted inside it are left out

</td>
<td width="50%" valign="top">

### 🌸 The map
- **Interactive sunburst**: hue follows the angle, so a folder's contents share its color
- **Click an arc to open it**, or the center to go up, with a zoom animation either way
- Back and forward history, and a path bar to jump to any folder above you
- Tiny items are grouped into "smaller items", so the map stays readable
- **Hidden space** shows what the disk uses that no file you can read accounts for: system data, snapshots, other users' files

</td>
</tr>
<tr>
<td width="50%" valign="top">

### 🗑️ The collector
- **Drag arcs or rows onto the tray** at the bottom of the map, or press <kbd>⌘</kbd><kbd>K</kbd>
- See the total before you commit, take items back out, then **Delete** them all at once
- Move them to the **Trash**, or delete them immediately to free the space right away
- Collected items fade on the map, so you can see what's left

</td>
<td width="50%" valign="top">

### 🍎 Native
- **Liquid Glass** on macOS 26 and later: the toolbar, sidebar, path bar, collector and center of the map are system glass. Older systems get the classic materials automatically
- Every disk in the sidebar with its used, purgeable and free space, updated as drives come and go
- Finder icons, **Quick Look** (<kbd>Space</kbd>), Reveal in Finder and Copy Path
- Light and dark mode, and one small universal binary
- **Nothing leaves your Mac**: no accounts, no network access, no analytics

</td>
</tr>
</table>

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshot-folder-dark.png">
  <img src="docs/screenshot-folder-light.png" alt="Petal inside a home folder, with an installer, simulator runtimes and virtual machines collected for deletion" width="880">
</picture>

<sub>Drop what you don't need on the collector, check the total, and delete it all at once.</sub>

</div>

## 📥 Install

```bash
brew install --cask imposter/tap/petal
```

Or download the `.dmg` from [Releases](https://github.com/Imposter/petal/releases) and drag Petal to Applications.

If a release isn't notarized, macOS says it "could not verify Petal" the first time: click **Done**, then open
**System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Petal (once).

### Full Disk Access (recommended)

macOS keeps Mail, Messages, Safari and other apps' data away from apps unless you allow it. Without Full Disk Access,
Petal still scans everything else, and the space in protected folders shows up as **Hidden space**. To see it all,
turn Petal on under **System Settings → Privacy & Security → Full Disk Access** (Petal's sidebar has a button that opens
it), then scan again.

## 🔍 How it works

1. **Pick a disk** in the sidebar, or **Scan Folder…** (<kbd>⌘</kbd><kbd>O</kbd>), or drop a folder on the window.
2. **Scan.** Petal reads the whole tree in parallel and shows how far it's got.
3. **Explore.** Hover an arc to see its name and size in the center, click to go in, click the center to go up.
   The list beside the map shows the folder's contents, largest first; double-click a folder to open it.
4. **Collect.** Drag what you don't need onto the collector, or select it and press <kbd>⌘</kbd><kbd>K</kbd>.
5. **Delete.** Click **Delete** and choose **Move to Trash** or **Delete Immediately**. The map updates in place.

<details>
<summary><b>About hidden space</b></summary>

The startup disk's total comes from macOS: everything the APFS container uses, across the system, data, VM, Preboot
and Update volumes. Petal adds up every file it can read, through the firmlinks that join the system and data volumes
(so nothing is counted twice), and shows the difference as **Hidden space**. It's typically local Time Machine
snapshots, system files only root can read, other users' home folders, and protected app data when Petal doesn't have
Full Disk Access.

**Purgeable** space (in the disk's overview) is what macOS will clear on its own when it needs room: caches,
iCloud files it can download again, and snapshots it can drop.
</details>

## ⌨️ Shortcuts

| Action | Shortcut |
|---|---|
| Scan a folder | <kbd>⌘</kbd><kbd>O</kbd> |
| Scan again | <kbd>⌘</kbd><kbd>R</kbd> |
| Stop scanning | <kbd>⌘</kbd><kbd>.</kbd> |
| Back / forward | <kbd>⌘</kbd><kbd>[</kbd> / <kbd>⌘</kbd><kbd>]</kbd> |
| Enclosing folder | <kbd>⌘</kbd><kbd>↑</kbd> |
| Open selected folder | <kbd>⌘</kbd><kbd>↓</kbd> or <kbd>↩</kbd> |
| Quick Look | <kbd>Space</kbd> |
| Add to collector | <kbd>⌘</kbd><kbd>K</kbd> |
| Delete collected items | <kbd>⌘</kbd><kbd>⌫</kbd> |

## 🛠 Build from source

Requires macOS 14+ and Swift 5.9+ (Xcode or just the Command Line Tools).

```bash
./build.sh --install --run
```

The first build creates a self-signed **Petal Development** code-signing certificate and signs every local build with
it. macOS ties Full Disk Access to that certificate, so you grant it **once** and it survives every rebuild.

<details>
<summary>About the development certificate</summary>

- Lives in its own keychain, `~/Library/Keychains/petal-dev.keychain-db`, so your login keychain is untouched and builds never prompt.
- It's only for local builds. Set `PETAL_SIGN_IDENTITY` to sign with a Developer ID instead (`-` forces ad-hoc).
- `scripts/setup-dev-cert.sh --force` recreates it (you'll need to grant Full Disk Access again).

</details>

<details>
<summary>Project layout</summary>

```
Sources/Petal/
├── PetalApp.swift            app, menus, and the PETAL_SCAN command-line mode
├── Model/
│   ├── Scanner.swift         parallel getattrlistbulk tree walk
│   ├── Node.swift            the compact file tree
│   ├── ScanSession.swift     one location: scan, navigation, collector, deletion
│   ├── AppModel.swift        disks, folders and their sessions
│   └── Volumes.swift         mounted volumes, capacity, Full Disk Access
├── Views/
│   ├── Sunburst.swift        layout, colors, drawing, hit testing and zoom of the map
│   ├── ItemList.swift        the folder's contents, icons, context menus
│   ├── CollectorBar.swift    the collector tray and the path bar
│   ├── DetailViews.swift     overview, scanning and map screens, toolbar
│   ├── ContentView.swift     window and sidebar
│   ├── Glass.swift           Liquid Glass with classic fallbacks
│   └── Local.swift           view state without SwiftUI's @State macro
├── Demo.swift                a made-up disk for screenshots
└── Format.swift              sizes, counts, percentages
```

`@State` is a compiler macro in the macOS 26 SDK, and its plugin ships only with Xcode; views use a small `@Local`
wrapper around `@StateObject` instead, so Petal builds with the Command Line Tools alone.

Check the scanner against `du`, and time it, without the UI:

```bash
swift build -c release && PETAL_SCAN=$HOME .build/release/Petal
```

The README screenshots come from a made-up demo disk, so they never contain anything from your Mac. To regenerate
them (your terminal needs Screen Recording permission):

```bash
./build.sh && scripts/screenshots.sh
```

</details>

## 🗺️ Roadmap

- [x] Parallel bulk scanner, hard-link and firmlink aware, no iCloud downloads
- [x] Sunburst map with zoom animations, history and a path bar
- [x] Collector with Trash or immediate deletion
- [x] Liquid Glass on macOS 26, classic look on macOS 14 and 15
- [ ] Rescan a single folder in place
- [ ] Scanning with administrator rights, to look inside system and other users' folders
- [ ] Filter the map by file type (video, archives, apps…) and search by name
- [ ] Remember scans between launches

## 🚀 Releasing

CI runs on every push and pull request (`.github/workflows/ci.yml`): a universal build on the newest and previous
macOS SDKs, bundle and signature checks, a launch smoke test, and a downloadable `.dmg` artifact.

To publish a release, push a version tag:

```bash
git tag v1.0.0
git push origin v1.0.0
```

`.github/workflows/release.yml` builds a universal app, packages a `.dmg` and `.zip`, attests their build provenance
and creates a GitHub Release. Tags with a suffix such as `v1.1.0-beta.1` become pre-releases. With the optional
`MACOS_CERTIFICATE`, `MACOS_CERTIFICATE_PASSWORD`, `MACOS_SIGNING_IDENTITY` and `NOTARY_*` secrets, releases are
Developer ID signed and notarized; without them they're ad-hoc signed. Stable releases then update the cask in
[`Imposter/homebrew-tap`](https://github.com/Imposter/homebrew-tap) when the `HOMEBREW_TAP_TOKEN` secret is set
(see `.github/workflows/homebrew.yml`).

## 📄 License

Petal is released under the [MIT License](LICENSE). It isn't affiliated with DaisyDisk or its makers.

---

<div align="center">
<sub>Built with SwiftUI · Liquid Glass · getattrlistbulk</sub>
</div>
