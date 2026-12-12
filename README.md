<p align="center">
  <img src="assets/icon.svg" width="128" height="128" alt="Mindy icon">
</p>

<h1 align="center">Mindy</h1>

<p align="center">
  A free-form mind mapping app for the Mac.
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT License"></a>
  <img src="https://img.shields.io/badge/macOS-27%2B-black" alt="macOS 27 or later">
  <img src="https://img.shields.io/badge/Swift-6.4-orange" alt="Swift 6.4">
</p>

Mindy treats a mind map as a graph, not a tree. Any node can link to any other node, and
each link decides whether it shapes the map or only connects two ideas. Mindy opens XMind
files, keeps its own simple file format, and is written in native Swift with AppKit and
Core Animation.

Mindy is young. It was built for one person's daily work first, so expect rough edges, and
please report them. What changed in each version is in [CHANGELOG.md](CHANGELOG.md).

## Features

### Mapping

- **Tab** adds a node that the selected node links to. **Return** adds a sibling.
- Two kinds of links. A *structural link* shapes the map: layout, folding, color flow and
  levels follow it. A *relationship link* connects two nodes and changes nothing else.
  Map > Structural Link switches a link between the two. Structural links never form a loop.
- One infinite canvas with as many central nodes as you like, and free nodes anywhere:
  double-click an empty spot.
- Layouts: Map (balanced or unbalanced), Logic Right, Logic Left and Org Chart. Layout is
  live. Drag a node between its siblings to reorder it, or anywhere else to pin it there.
  While you drag, the map shows where everything will be when you drop it.
- Drag on an empty spot to select every node the rectangle touches; hold Shift to add to
  the selection. Dragging one of the selected nodes moves them all.
- A relationship link can carry a short text, written in the inspector.
- Fold a branch to hide it. Deleting a node deletes only the nodes that can be reached
  through it alone.
- Undo goes back up to 100 steps.

### Content

- Images, notes, web addresses and markers on any node.
- Rich text inside a title: bold, italic, underline, strikethrough, size, color and font.

### Style

- Pick the color of a node's fill, text and border, of links, and of the canvas, from the
  color wheel or as a hex code.
- Color flow: main branches take their colors from a palette and pass them down. "Color
  Main Nodes from Palette" in the inspector turns this on or off for a map.
- In Dark Mode a light canvas turns dark: grays turn, vivid colors stay. The file and its
  exports keep their own colors.
- Themes and palettes live in a style library that every map can use. A map keeps its own
  copy of each theme it uses, and offers to update when the library's copy changes.

### Finding your way

- Search titles and notes. Case and accents don't matter, and nodes hidden by folding are
  found too.
- The sidebar lists the central nodes and shows a minimap of the whole canvas.
- A customizable toolbar, and zoom from the View menu, the toolbar or the trackpad.
- Settings (⌘,) lists every menu command and the canvas keys for adding and deleting
  nodes. Click one and press a new key to change its shortcut.

### XMind import

- Open an `.xmind` file with File > Open…. Both the current format and XMind 8 are read.
- Mindy imports titles, per-node styles and colors, themes, floating topics, relationships,
  the positions XMind keeps, images, folded branches, rich text, web addresses, notes and
  markers. Each sheet's central topic becomes a central node, titled with the sheet's name,
  and all sheets are laid out on one canvas.
- Everything else is skipped, and Mindy tells you what it skipped. The original file is
  never changed: saving writes a new `.mindy` file.

### Export

- PNG or PDF, of the whole map or only the selection. Text in a PDF stays selectable and
  searchable.

### Claude

- View > Show Terminal opens a terminal panel beside the map, below it, or in a window of
  its own. Its shell starts in the map's folder. Until a map is saved as a Mindy file,
  including a map opened from an XMind file, its shell starts in
  `~/Library/Application Support/Mindy/Untitled Maps`. Mindy puts nothing else there.
  That is the folder Claude Code asks you to trust.
- If [Claude Code](https://code.claude.com/docs/en/setup) is installed, the panel starts it
  with tools to read and change this map. Ask it to build, extend or tidy the map in your
  own words. Everything Claude changes in one request is one step in Edit > Undo, and the
  nodes it changed light up for a moment.
- Claude follows Mindy's guide to building a map: it asks the map's focus question,
  reader and type before it builds one, and keeps to the request when it improves one.
  Write your own rules in `~/Library/Application Support/Mindy/MapRules.md`; they win
  where they disagree with the guide. A map continues its conversation the next time it
  is opened, and a conversation keeps the rules it started with until Claude compacts it.
- Claude Code is optional. Without it the panel is an ordinary terminal. Settings (⌘,)
  sets the command that starts it.

## Install

### Homebrew

```sh
brew install --cask lemiorhan/mindy/mindy
```

Mindy is not notarized by Apple. macOS marks every downloaded app with a quarantine flag,
and refuses to open an app that is marked and not notarized. The cask removes that flag
after installing Mindy, so that it opens.

### Download

Download `Mindy-<version>.zip` from the
[latest release](https://github.com/lemiorhan/mindy/releases/latest), unzip it, and move
`Mindy.app` to `/Applications`. A copy downloaded in a browser keeps the quarantine flag,
so remove it yourself before the first launch:

```sh
xattr -dr com.apple.quarantine /Applications/Mindy.app
```

### Build from source

You need macOS 27, Xcode 27.1 (Swift 6.4) and [XcodeGen](https://github.com/yonaskolb/XcodeGen).
Older versions of Xcode have not been tried.

```sh
brew install xcodegen
git clone https://github.com/lemiorhan/mindy.git
cd mindy
xcodegen generate
xcodebuild -project Mindy.xcodeproj -scheme Mindy -configuration Release \
  -destination 'platform=macOS' -derivedDataPath .build/xcode build
open .build/xcode/Build/Products/Release/Mindy.app
```

## Using Mindy

| Keys | What they do |
|---|---|
| Tab | Add a node that the selected node links to |
| Return | Add a sibling. On a central or free node, the same as Tab |
| Typing | Replaces the selected node's title |
| Shift-Return | Line break while editing a title |
| Esc | Finish editing, or cancel a drag or a link being drawn |
| Double-click on empty canvas | Add a free node |
| ⌘F | Find |
| ⌃⌘S | Show or hide the sidebar |
| ⌥⌘I | Show or hide the inspector |
| ⌘+ ⌘− ⌘0 | Zoom in, zoom out, actual size |

To draw a link, select one node, choose Map > Draw Link (or the toolbar button), then click
the node the link goes to.

The style library is stored in `~/Library/Application Support/Mindy/Library.json`.

## File format

A `.mindy` file is a zip archive. It holds the map as JSON in `map.json`, and the map's
images under `images/`, each named by the SHA-256 of its content.

## Development

The Xcode project is generated from `project.yml` with XcodeGen. Run `xcodegen generate`
after cloning and whenever `project.yml` changes.

| Folder | What is in it |
|---|---|
| `MindyCore/` | The model, its rules, the file format, the XMind readers, layout, the canvas's Core Animation layers, and the server Claude Code reaches the map through. No AppKit. |
| `Mindy/` | The app. |
| `MindyUITests/` | End-to-end tests with XCUITest. |
| `tools/` | Python scripts that anonymize XMind files for test fixtures, and the release script. |
| `docs/` | Product decisions, architecture decision records and the plan of the first version, in Turkish. |

```sh
swift test --package-path MindyCore     # model tests, no UI
xcodebuild -project Mindy.xcodeproj -scheme Mindy -destination 'platform=macOS' \
  -derivedDataPath .build/xcode test    # UI tests
```

UI tests take over the screen. Run them while you are not using the Mac.

See [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request.

## License

Mindy is released under the [MIT License](LICENSE).

XMind is a trademark of its owner. Mindy is not affiliated with or endorsed by XMind.
