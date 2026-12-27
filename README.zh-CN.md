<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="MarkStick 图标">
</p>

<h1 align="center">MarkStick</h1>

<p align="center">
  支持 Markdown 的 macOS 桌面便签：保留系统便笺的简单，加上 Markdown 和普通 <code>.md</code> 文件存储。
</p>

<p align="center">
  <a href="README.md">English</a> · <b>简体中文</b>
</p>

<p align="center">
  <img src="docs/images/screenshot-0.2-zh.jpg" alt="桌面上的 MarkStick 便签（实时预览）：带勾选任务的购物清单、含代码块的发布清单、带引用、列表和链接的灵感、折叠起来的阅读清单、预算表格，以及正在编辑的站会便签（只有当前行显示 Markdown 符号）">
</p>

---

macOS 自带的"便笺"（Stickies）轻巧、随手可用，一直待在桌面上，但它不支持 Markdown，便签也被锁在私有的 RTF 格式里。MarkStick 保留了"桌面小便签"的体验，补上了实时 Markdown 和开放的文件存储。

## 特性

- **每张便签都是桌面上的一个小窗口**，第一行即标题
- macOS 26 上采用 **Liquid Glass 玻璃质感**（旧系统使用毛玻璃效果），配以柔和的纸张色
- **实时 Markdown**：标题、粗体、斜体、删除线、行内代码、代码块、引用、列表、链接、分隔线和表格边写边渲染。除了正在编辑的那一行，其余行的 Markdown 符号都会隐藏，读起来就像排好版的文字，而文件里保存的仍是你输入的原文（可在设置中关闭，始终显示符号）
- **列表编辑**：回车自动续写列表、编号列表、待办和引用，在空项上回车结束列表；Tab / Shift-Tab 缩进和取消缩进
- **可点击的任务列表**：点击 `[ ]` 即可勾选（⌘Z 撤销）
- **六种颜色**；和系统便笺一样，深色模式下便签仍保持纸张色和深色文字，始终清晰易读
- 可**折叠**成一条、**浮在最前**、设为**半透明**
- **所有便签**窗口（⇧⌘L）：列出全部便签（包括已关闭的），支持搜索；**排列便签**把打开的便签依次排开，互不遮挡。新便签会放在空位上，不再叠在其他便签或桌面小组件上面
- **导出**单张便签为 Markdown 或纯文本，把所有便签导出到文件夹，**导入** `.md` / `.txt` 文件，以及**打印**
- **设置**（⌘,）：字体和字号、新便签的颜色和大小、新便签从屏幕哪个角开始、纵向还是横向排列、实时预览、关闭前是否询问、是否开机自启动、AI Agent 访问权限
- **自动保存**：重新打开后便签回到原来的位置
- **不会误删**：关闭便签（✕ 或 ⌘W）时会询问是仅关闭（可随时从"文件 ▸ 重新打开便签"或"所有便签"找回），还是删除（移到废纸篓）。空便签直接关闭，也可以在设置中关闭询问
- **每张便签都是普通的 `.md` 文件**，可以用任何编辑器打开、备份和同步
- **简体中文和英文界面**，跟随系统语言

## 快捷键

快捷键沿用系统"便笺"，老用户无需重新适应。

| 操作 | 快捷键 |
|---|---|
| 新建便签 | ⌘N |
| 关闭或删除便签（会先询问） | ⌘W |
| 折叠 / 展开 | ⌘M，或双击标题栏 |
| 浮在最前 | ⌥⌘F |
| 半透明 | ⌥⌘T |
| 黄 / 蓝 / 绿 / 粉 / 紫 / 灰 | ⌘1 – ⌘6 |
| 打开链接 | ⌘ + 点击 |
| 缩进 / 取消缩进列表项 | Tab / ⇧Tab |
| 所有便签 | ⇧⌘L |
| 导出 | ⇧⌘E |
| 打印 | ⌘P |
| 设置 | ⌘, |

颜色、浮在最前、折叠也可以通过便签标题栏（鼠标悬停时显示按钮，指向按钮时标题栏会显示它的名称）和右键菜单操作。拖动右下角的把手可以调整大小。

## 安装

1. 从 [Releases](https://github.com/qiangzi4733/MarkStick/releases) 下载 `MarkStick-x.y.z.dmg`。
2. 打开后把 **MarkStick** 拖到"应用程序"文件夹。
3. 首次打开时，macOS 会提示无法验证开发者，因为 MarkStick 目前还没有经过 Apple 公证。仍要打开的话，可以：
   - 打开"**系统设置 ▸ 隐私与安全性**"，向下滚动，在 MarkStick 旁点击"**仍要打开**"；或者
   - 在"终端"中运行：

     ```bash
     xattr -dr com.apple.quarantine /Applications/MarkStick.app
     ```

需要 macOS 14 Sonoma 或更高版本；Liquid Glass 效果需要 macOS 26 Tahoe。

## 便签存放位置

```
~/Library/Application Support/MarkStick/
├── Notes/        每张便签一个 .md 文件
└── state.json    窗口位置、颜色、折叠和置顶状态
```

## AI Agent（实验性）

MarkStick 自带一个小工具 `markstick`，让你 Mac 上的 AI Agent 通过 [MCP](https://modelcontextprotocol.io) 使用你的便签：列出、搜索、读取、新建、追加和修改。它不能删除便签。如果 MarkStick 没有运行，工具会在后台打开它。

该功能**默认关闭**。要开启，请在“**设置 ▸ AI Agent**”中选择“**只读**”或“**可读写**”。开启后，你账户下运行的任何程序都可以使用它，Agent 读取的便签也可能会发送给其 AI 服务商。

修改时只替换一段完全匹配的原文；如果便签在 Agent 读取之后又有变化，修改会被拒绝。便签打开时，可以用 ⌘Z 撤销 Agent 的改动。

再把服务添加到 Agent 的 MCP 配置中。许多客户端使用这种格式：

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

这个工具也可以在终端中使用：加上 `help` 运行即可查看命令。

## 从源码构建

需要 macOS 14+、Xcode 26+ 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。Xcode 工程由 `project.yml` 生成，不提交到仓库。

```bash
brew install xcodegen
```

```bash
xcodegen generate && open MarkStick.xcodeproj
```

然后在 Xcode 中按 ⌘R 运行。命令行构建：

```bash
xcodebuild -project MarkStick.xcodeproj -scheme MarkStick -configuration Debug -derivedDataPath build build
```

打包发布版本（在 `dist/` 中生成 `.dmg` 和 `.zip`）请参阅 [docs/RELEASING.md](docs/RELEASING.md)。

## 项目结构

```
MarkStick/
├── App/                    应用入口、AppDelegate、菜单栏
├── Notes/                  便签模型、颜色、文件存储
├── Editor/                 Markdown 编辑器与实时渲染
├── Windows/                便签窗口、玻璃背景、标题栏
├── Automation/             供 markstick 工具连接的本地 socket
├── AppIcon.icon            Liquid Glass 应用图标（Icon Composer 格式）
└── Localizable.xcstrings   中英文文案
MarkStickCLI/               markstick 命令行工具与 MCP 服务
Shared/                     应用与工具共用的代码
scripts/                    图标生成与发布打包脚本
docs/                       发布指南与图片
```

## 路线图

- 全局快捷键新建便签、菜单栏图标
- 从系统"便笺"导入
- 自选便签存储目录（方便 iCloud 或 Git 同步）
- 签名并经过 Apple 公证的版本

## 参与贡献

欢迎提交 Issue 和 Pull Request。请让每次改动保持小而聚焦；涉及界面的改动，提交前请实际运行检查。

## 许可证

[MIT](LICENSE)
