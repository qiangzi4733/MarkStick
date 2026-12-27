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
  <img src="docs/images/screenshot-0.2-en.jpg" alt="MarkStick notes on the desktop with live preview: a grocery list with checked tasks, a release checklist with a code block, ideas with a quote, bullets and a link, a collapsed reading list, a budget table, and a standup note being edited, where only the current line shows its Markdown symbols">
</p>

---

macOS comes with Stickies: fast, lightweight, always on your desktop — but it doesn't speak Markdown, and your notes are locked in a private RTF format. MarkStick keeps the "sticky note on the desktop" feel and adds live Markdown and open storage.

## Features

- **Every note is its own little window** on your desktop; the first line is the title
- **Liquid Glass** look on macOS 26 (a frosted blur on earlier systems), with soft paper colors
- **Live Markdown**: headings, bold, italic, strikethrough, inline code, code blocks, quotes, lists, links, rules and tables are styled as you type. Markdown symbols hide on every line except the one you're editing, so a note reads like formatted text while the file keeps exactly what you typed (turn this off in Settings to always see the syntax)
- **List editing**: Return continues a list, numbered list, task list or quote; Return on an empty item ends it. Tab / Shift-Tab indent and outdent
- **Clickable task lists**: click `[ ]` to check it off (undo with ⌘Z)
- **Six colors**; like Stickies, notes stay paper-colored with dark text in dark mode too, so they're always easy to read
- **Collapse** a note to a single bar, **float it on top**, or make it **translucent**
- **All Notes** window (⇧⌘L): every note, open or closed, with search; **Arrange Notes** lays out the open notes so none are hidden. New notes are placed in a free spot instead of on top of other notes or desktop widgets
- **Export** a note as Markdown or plain text, export all notes to a folder, **import** `.md` / `.txt` files, and **print**
- **Settings** (⌘,): font and size, color and size of new notes, which screen corner new notes start from and whether they fill columns (like Stickies) or rows, live preview, whether closing asks first, whether MarkStick opens at login, and what AI agents may do
- **Autosave**: notes come back exactly where you left them
- **Nothing gets lost by accident**: closing a note (✕ or ⌘W) asks whether to just close it — reopen it anytime from File ▸ Reopen Closed Note or All Notes — or delete it, which moves it to the Trash. Empty notes close without asking, and you can turn the question off in Settings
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
| Indent / outdent a list item | Tab / ⇧Tab |
| All Notes | ⇧⌘L |
| Export | ⇧⌘E |
| Print | ⌘P |
| Settings | ⌘, |

Color, float on top and collapse are also in the note's title bar (hover to show the buttons; the title bar names each button as you point at it) and in the right-click menu. Drag the grip in the bottom-right corner to resize.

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

## AI agents (experimental)

MarkStick includes `markstick`, a small tool that lets AI agents on your Mac work with your notes through [MCP](https://modelcontextprotocol.io): list, search, read, create, append and edit. It can't delete notes. If MarkStick isn't running, the tool opens it in the background.

It is **off by default**. To turn it on, choose **Read Only** or **Read and Write** in **Settings ▸ AI agents**. Any program running under your account can then use it, and notes an agent reads may be sent to its AI provider.

An edit replaces one exact passage, and is refused if the note has changed since the agent read it. While the note is open, you can undo an agent's changes with ⌘Z.

Then add the server to your agent's MCP settings. Many clients use this format:

```json
{
  "mcpServers": {
    "markstick": {
      "command": "/Applications/MarkStick.app/Contents/Helpers/markstick",
      "args": ["mcp"]
    }
  }
}
```

The same tool works in a terminal: run it with `help` to see the commands.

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
├── Automation/             local socket for the markstick tool
├── AppIcon.icon            Liquid Glass app icon (Icon Composer format)
└── Localizable.xcstrings   English and Chinese strings
MarkStickCLI/               markstick command-line tool and MCP server
Shared/                     code used by both the app and the tool
scripts/                    icon rendering and release packaging
docs/                       release guide and images
```

## Roadmap

- Global hotkey for a new note, menu bar icon
- Import from Stickies
- Choose your own notes folder (for iCloud or Git sync)
- Signed and notarized builds

## Contributing

Issues and pull requests are welcome. Please keep changes small and focused, and run the app to check UI changes before submitting.

## License

[MIT](LICENSE)
