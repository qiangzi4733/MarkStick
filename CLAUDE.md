# MarkStick

macOS 上的 Markdown 便签：原生 AppKit 应用，Swift 6，macOS 14+。每张便签是一个浮动窗口，背后对应一个普通的 `.md` 文件。

## 构建与运行

- Xcode 工程由 XcodeGen 根据 `project.yml` **生成**，且已被 git 忽略。不要手动编辑 `MarkStick.xcodeproj`；改 `project.yml` 后运行 `xcodegen generate`。新增或删除源文件后也要重新运行。
- 构建：`xcodebuild -project MarkStick.xcodeproj -scheme MarkStick -configuration Debug -derivedDataPath build build`
- 运行：`open build/Build/Products/Debug/MarkStick.app`（先退出正在运行的 MarkStick，否则 `open` 只会重新激活它）。
- 发布打包：`scripts/package-release.sh` → `dist/`（见 `docs/RELEASING.md`）。
- 目前还没有单元测试。验证改动的方式是：构建零警告，并运行应用。Debug 构建支持 `-MarkStickDataFolder <path>`，可改用测试用的便签文件夹，而不是真实的文件夹。

## 架构

- `App/` — `main.swift` 用代码启动应用（不用 storyboard）。`AppDelegate` 持有 `NoteStore`、每张打开的便签对应的一个 `NoteWindowController`、"所有便签"窗口和设置窗口。`AppDelegate.nextNoteFrame` 按设置中选定的角落和方向（像 Stickies 那样按列，或按行）放置新便签，并跳过已打开的便签和桌面小组件（低于普通层级的屏幕上窗口，通过 `CGWindowListCopyWindowInfo` 查找）。`MainMenu` 用代码构建整个菜单栏。`Preferences` 封装 `UserDefaults` 并发送 `didChangeNotification`。
- `Notes/` — `Note`（文本 + `NoteState`）、`NoteColor`、`NoteStore`（加载/保存、防抖写入、发送 `didChangeNotification`）、`NoteExporter`（导出/导入，Markdown → 纯文本）。
- `Editor/` — `MarkdownHighlighter` 在每次编辑以及光标移到另一行时，重新设置整个 text storage 的样式（只改属性，从不改写文本）。实时预览：选区所在行之外的标记会被加上 `.markStickHidden`，再由 `MarkdownGlyphs`（layout manager 的 delegate）把它们变成空字形，所以编辑器必须保持使用 **TextKit 1**。`NoteTextView` 负责任务框点击、⌘-点击链接、右键菜单、Return/Tab 列表编辑，并绘制代码块背景、引用竖线和分隔线。
- `Windows/` — `NoteWindow`（无边框、可调整大小）；`NoteSurfaceView`（macOS 26 上用 `NSGlassEffectView`，否则回退到 `NSVisualEffectView` —— 两条路径都要保持可用；便签颜色是画在材质之上的一层"纸张"，而不是玻璃的 `tintColor`，因为系统会在非活跃窗口上丢弃玻璃着色；纸张层和内容是玻璃之上的兄弟视图，绝不能放进玻璃的 `contentView` 里，否则玻璃会给文字重新着色 —— 例如在深色桌面上折叠/展开后文字变白）；`NoteHeaderView`（悬停时显示的控件；`HeaderButton` 自己以统一的尺寸和字重绘制 SF Symbol，并做像素对齐）；`ResizeGripView`（位于 `NoteWindow.swift`；透明的圆角接不住系统的调整大小操作）；`NotesOverviewController`（所有便签）；`PreferencesWindowController`；`NoteWindowController`（所有针对单张便签的命令；它是窗口的 delegate，所以 target 为 nil 的菜单动作会经由响应链到达它；折叠后的便签高度恰好是 `NoteHeaderView.height`，因此折叠期间会停用编辑器的底部约束）。
- `Automation/`、`Shared/`、`MarkStickCLI/` — AI Agent 接口。`markstick`（CLI，`markstick mcp` 为 stdio MCP 服务）经数据文件夹中的 `automation.sock` 向应用发请求，每个连接一行 JSON 请求、一行 JSON 响应；`AppDelegate.handle` 通过 `NoteStore` 和已打开的窗口执行。工具绝不能直接读写便签文件：应用只在启动时读取，之后以内存为准。工具放在 `Contents/Helpers`，因为在不区分大小写的磁盘上 `markstick` 与 `Contents/MacOS/MarkStick` 同名。权限由 `Preferences.automationAccess`（关闭 / 只读 / 可读写，默认关闭，立即生效）控制，每个请求都会检查。`edit` 必须带上读取时的 `revision`（文本哈希），且原文只能出现一次。应用没运行时由工具在后台打开（`-openedByAutomation YES`：不抢焦点、不新建空便签）。发给 Agent 的错误信息只用英文，不做本地化。测试时给应用传 `-automationAccess readWrite -MarkStickDataFolder <path>`，给 Debug 版工具设环境变量 `MARKSTICK_DATA_FOLDER=<path>`。

## 数据格式 —— 保持兼容

- 便签：`~/Library/Application Support/MarkStick/Notes/<id>.md`；窗口状态：同目录下的 `state.json`，以 `<id>` 为键。
- `NoteState` 宽松解码（`decodeIfPresent` 加默认值）。新字段必须有默认值，保证旧的 `state.json` 仍能加载。日期的编码和解码都使用 ISO 8601。
- `.md` 文件必须只包含用户输入的内容：绝不能往里写样式或元数据。
- 该文件夹存放的是用户的真实便签。测试时请自己创建测试便签，并且只删除这些测试便签。

## 约定

- 所有面向用户的字符串都使用 `String(localized:)`，每个 key 都要在 `MarkStick/Localizable.xcstrings` 中同时有 `en` 和 `zh-Hans` 条目。插值在 key 中写作 `%@`。
- 快捷键沿用 macOS Stickies（⌘M 折叠、⌘1–⌘6 颜色、⌥⌘F 浮于最前、⌥⌘T 半透明）；不要重新分配。
- 编辑器中保持关闭智能引号、智能破折号、自动更正和文本替换；它们会破坏 Markdown。
- 关闭便签（✕ / ⌘W）时询问"关闭 / 删除便签 / 取消"；"关闭"只是隐藏（`isOpen = false`），"删除"会把文件移到废纸篓。空便签直接静默关闭。
- 便签窗口强制使用浅色（`.aqua`）外观：在深色模式下便签仍是纸张颜色配深色文字，与 Stickies 一致。
- 输入法（拼音等）：`hasMarkedText()` 为真时不要重新设置样式或保存；输入属性跟随光标前的文本。
- 应用图标是 `MarkStick/AppIcon.icon`（Icon Composer 格式）。其图层图片由 `swift scripts/render-icon.swift` 生成；要改就改脚本，不要改 PNG。
- 文档：`README.md`（英文）和 `README.zh-CN.md`（中文）必须保持同步。
