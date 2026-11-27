# MarkStick

> Markdown sticky notes for macOS — the simplicity of Stickies, with Markdown and plain `.md` files.

MarkStick 是一个支持 Markdown 的 macOS 桌面便签应用。它保留了系统自带"便笺"（Stickies）随手即用的体验，并补上了 Markdown 和开放的文件存储。

## 特性（开发中）

- 每张便签是一个独立的桌面小窗口，第一行即标题
- macOS 26 Liquid Glass 玻璃质感（旧系统自动退回毛玻璃效果），按便签颜色着色
- 边写边渲染 Markdown：标题、粗体、斜体、删除线、行内代码、代码块、引用、列表、链接
- 可点击勾选的任务列表 `- [ ]`
- 六种便签颜色（⌘1–⌘6），支持深色模式
- 双击标题栏或 ⌘M 折叠为一条；⌥⌘F 浮在最前；⌥⌘T 半透明
- 标题栏悬停按钮和右键菜单都能改颜色、置顶、折叠
- 简体中文和英文界面，跟随系统语言
- 自动保存；重启后便签回到原来的位置
- **关闭不等于删除**：⌘W 只是收起，可从"文件 → 重新打开便签"找回；删除会移到废纸篓
- 每张便签就是一个普通的 `.md` 文件，可以用任何编辑器打开，也方便同步

## 数据存放位置

```
~/Library/Application Support/MarkStick/
├── Notes/          每张便签一个 .md 文件
└── state.json      窗口位置、颜色、置顶等状态
```

## 从源码构建

需要 macOS 14+、Xcode 16+ 和 [XcodeGen](https://github.com/yonaskolb/XcodeGen)。

```bash
brew install xcodegen
```

```bash
xcodegen generate && open MarkStick.xcodeproj
```

Xcode 工程由 `project.yml` 生成，不提交到仓库。新增源文件后重新运行 `xcodegen generate` 即可。

命令行构建：

```bash
xcodebuild -project MarkStick.xcodeproj -scheme MarkStick -configuration Debug -derivedDataPath build build
```

## 项目结构

```
MarkStick/
├── App/        应用入口、AppDelegate、主菜单
├── Notes/      便签模型、颜色、文件存储
├── Editor/     Markdown 编辑器与语法渲染
├── Windows/    便签窗口、玻璃背景与标题栏
├── AppIcon.icon        Liquid Glass 应用图标（Icon Composer 格式）
└── Localizable.xcstrings  中英文文案
scripts/        工具脚本（render-icon.swift 生成图标图层）
docs/research/  前期调研
```

## 许可证

[MIT](LICENSE)
