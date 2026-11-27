<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="MarkStick icon">
</p>

<h1 align="center">MarkStick</h1>

<p align="center">
  Markdown sticky notes for macOS — the simplicity of Stickies, with Markdown and plain <code>.md</code> files.
</p>

<p align="center">
  <b>English</b> · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/images/screenshot-en.jpg" alt="MarkStick notes on the desktop: a grocery list with checked tasks, a release checklist with code, ideas with a quote and a link, a collapsed reading list, and a standup note">
</p>

---

macOS comes with Stickies: fast, lightweight, always on your desktop — but it doesn't speak Markdown, and your notes are locked in a private RTF format. MarkStick keeps the "sticky note on the desktop" feel and adds live Markdown and open storage.

## Features

- **Every note is its own little window** on your desktop; the first line is the title
- **Liquid Glass** look on macOS 26 (a frosted blur on earlier systems), with soft paper colors
- **Live Markdown**: headings, bold, italic, strikethrough, inline code, code blocks, quotes, lists and links are styled as you type — the syntax stays visible, so what you type is exactly what's saved
- **Clickable task lists**: click `[ ]` to check it off (undo with ⌘Z)
- **Six colors**; like Stickies, notes stay paper-colored with dark text in dark mode too, so they're always easy to read
- **Collapse** a note to a single bar, **float it on top**, or make it **translucent**
- **Autosave**: notes come back exactly where you left them
- **Nothing gets lost by accident**: closing a note (✕ or ⌘W) asks whether to just close it — reopen it anytime from File ▸ Reopen Closed Note — or delete it, which moves it to the Trash
- **Your notes are plain `.md` files** — open them in any editor, back them up, sync them
- **English and Simplified Chinese**, following your system language

## Keyboard shortcuts

Shortcuts follow macOS Stickies, so your muscle memory carries over.

| Action | Shortcut |
|---|---|
| New note | ⌘N |
| Close or delete note (asks first) | ⌘W |
| Collapse / expand | ⌘M or double-click the title bar |
| Float on top | ⌥⌘F |
| Translucent | ⌥⌘T |
| Yellow / Blue / Green / Pink / Purple / Gray | ⌘1 – ⌘6 |
| Open a link | ⌘-click |

Color, float on top and collapse are also in the note's title bar (hover to show the buttons) and in the right-click menu.

## Install

1. Download `MarkStick-x.y.z.dmg` from [Releases](https://github.com/qiangzi4733/MarkStick/releases).
2. Open it and drag **MarkStick** into **Applications**.
3. The first time you open it, macOS will say it can't verify the developer, because MarkStick isn't notarized by Apple yet. To open it anyway:
   - Open **System Settings ▸ Privacy & Security**, scroll down, and click **Open Anyway** next to MarkStick; or
   - run this in Terminal:

     ```bash
     xattr -dr com.apple.quarantine /Applications/MarkStick.app
     ```

Requires macOS 14 Sonoma or later. Liquid Glass needs macOS 26 Tahoe.

## Where your notes live

```
~/Library/Application Support/MarkStick/
├── Notes/        one .md file per note
└── state.json    window position, color, collapsed / floating state
```

## Build from source

You need macOS 14+, Xcode 26+ and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The Xcode project is generated from `project.yml` and is not checked in.

```bash
brew install xcodegen
```

```bash
xcodegen generate && open MarkStick.xcodeproj
```

Then press ⌘R in Xcode. To build from the command line:

```bash
xcodebuild -project MarkStick.xcodeproj -scheme MarkStick -configuration Debug -derivedDataPath build build
```

To package a release (`.dmg` and `.zip` in `dist/`), see [docs/RELEASING.md](docs/RELEASING.md).

## Project layout

```
MarkStick/
├── App/                    entry point, app delegate, menu bar
├── Notes/                  note model, colors, file storage
├── Editor/                 Markdown editor and live styling
├── Windows/                note window, glass surface, title bar
├── AppIcon.icon            Liquid Glass app icon (Icon Composer format)
└── Localizable.xcstrings   English and Chinese strings
scripts/                    icon rendering and release packaging
docs/                       research notes and release guide
```

## Roadmap

- Global hotkey for a new note, menu bar icon
- Search across all notes
- Import from Stickies
- Choose your own notes folder (for iCloud or Git sync)
- Signed and notarized builds

## Contributing

Issues and pull requests are welcome. Please keep changes small and focused, and run the app to check UI changes before submitting.

## License

[MIT](LICENSE)
