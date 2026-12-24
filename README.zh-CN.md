# TransToAny

[![macOS build](https://github.com/Serenbuild/TransToAny/actions/workflows/macos.yml/badge.svg?branch=main)](https://github.com/Serenbuild/TransToAny/actions/workflows/macos.yml)
[![Preview v0.2.2](https://img.shields.io/badge/preview-v0.2.2-d1244f)](https://github.com/Serenbuild/TransToAny/releases/download/v0.2.2/TransToAny-0.2.2-arm64.dmg)
[![macOS 15+ · Apple Silicon](https://img.shields.io/badge/macOS%2015%2B-Apple%20Silicon-555555?logo=apple)](https://github.com/Serenbuild/TransToAny/blob/main/README.zh-CN.md#默认版第一次传输)
[![Swift + Rust](https://img.shields.io/badge/Swift%20%2B%20Rust-native-F05138)](https://github.com/Serenbuild/TransToAny/blob/main/README.zh-CN.md#构建与测试)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

**用一根 USB 数据线，在 Mac 和 Android 手机之间互传文件。** 从访达拖入整个文件夹，或把手机里的照片批量存到 Mac。传输时可以看到当前文件、整体进度、速度、预计剩余时间和完成时刻。

[English](README.md) · [下载 0.2.2 · Apple Silicon](https://github.com/Serenbuild/TransToAny/releases/download/v0.2.2/TransToAny-0.2.2-arm64.dmg) · [全部版本](https://github.com/Serenbuild/TransToAny/releases) · [构建记录](https://github.com/Serenbuild/TransToAny/actions/workflows/macos.yml) · [反馈问题](https://github.com/Serenbuild/TransToAny/issues)

![模拟手机传输界面](docs/transtoany-rose.png)

## 默认版第一次传输

1. 适用于 **Apple Silicon 和 macOS 15 及以上版本**。通过上方链接或 [Releases](https://github.com/Serenbuild/TransToAny/releases) 页面下载 DMG。需要校验时，把 `SHA256SUMS.txt` 下载到同一目录，运行 `shasum -a 256 -c SHA256SUMS.txt --ignore-missing`。打开 DMG，把应用拖进「应用程序」。预览版采用临时签名，未经 Apple 公证。也可以从源码构建。

   **首次打开。** 应用未经公证，macOS 会拦下它。按下面步骤放行一次即可：

   - 从「应用程序」打开 TransToAny，出现警告时点「完成」（不要点「移到废纸篓」）。
   - 打开「系统设置 → 隐私与安全性」，滚动到「安全性」，点 TransToAny 旁边的「仍要打开」。这个按钮在尝试打开后约一小时内显示。
   - 再次确认「仍要打开」，并输入密码或使用触控 ID。以后即可正常打开。

2. 退出其他占用手机的传输工具，用数据线连接 Mac，解锁手机，在 USB 通知中选择「文件传输」并允许访问。必要时点击「重新连接」。传输无需账号、手机端应用或 USB 调试。
3. 在左侧选择存储设备，双击文件夹进入。点击列表上方的文件夹名，可跳转到任意上级目录。根目录只显示存储名称。
4. 从访达拖入文件或文件夹即可发送。下载前先看左下角的保存位置，选中手机文件后点击「存到 Mac」，也可以双击单个文件下载。传输结束后点左下角的推出按钮断开。

| 操作 | 快捷键 |
| --- | --- |
| 发送到手机 / 存到 Mac | ⌘U / ⌘D |
| 搜索当前文件夹 | ⌘K |
| 返回上级 / 刷新 | ⌘↑ / ⌘R |
| 新建文件夹 | ⇧⌘N |

右键可以重命名或永久删除单个文件。删除不会进入废纸篓。目录菜单、文件操作和确认弹窗随应用主题变化。选择本地文件或保存位置时会打开 macOS 系统窗口。

<details>
<summary>查看三套主题下的目录菜单、右键菜单、重命名与删除确认</summary>

<img src="docs/transtoany-trail-parasol.png" width="49%" alt="目录">
<img src="docs/transtoany-actions.png" width="49%" alt="文件操作">
<img src="docs/transtoany-rename-monochrome.png" width="49%" alt="重命名">
<img src="docs/transtoany-delete-rose.png" width="49%" alt="删除确认">

</details>

## 极客版 · 双栏传输

在顶部选择 **极客版**，左侧浏览 Mac，右侧浏览 Android。首次打开应用时使用默认版。应用会记住上次使用的模式和两侧各自的视图。

![极客版双栏，左侧 Mac 列表，右侧 Android 图标，使用模拟设备](docs/transtoany-dual-rose.png)

1. 点击左侧路径选择 Mac 文件夹。双击任一侧的文件夹进入，点向上箭头返回上级。左侧路径不会更改默认版的下载位置。
2. 用两侧右上角的按钮独立切换列表和图标。按住 ⌘ 多选，按住 Shift 连选。切换视图会保留选择，更改搜索词会清空该侧选择。
3. 选中左侧文件，点 **发送 →** 或按 ⌘U 复制到手机当前目录。选中右侧文件，点 **← 接收** 或按 ⌘D 复制到 Mac 当前目录。源文件会保留。传输时可以查看进度或取消，完成后再切换模式。

双击 Mac 文件可在访达中定位，双击手机文件可下载。两侧都支持新建文件夹和重命名。Mac 端不显示隐藏项目、符号链接或特殊文件。复制整个文件夹时，其中的隐藏文件仍可能被包含，遇到符号链接或特殊文件会中止。

## 传重要文件前

建议先用副本试传。预览版一次处理一个批次，遇到重名会停止。下载先写临时文件，检查长度后再以不覆盖已有文件的方式改名。上传会核对手机返回的文件信息。两种检查都没有比对文件内容哈希。取消可能在手机上留下不完整文件，暂不支持断点续传。不同机型的兼容性和超过 4 GB 的传输仍需真机验证。传输记录只保留在内存中，最多 100 条，退出即清空。

## 构建与测试

安装 Xcode 命令行工具和 Homebrew，在仓库根目录运行 `bash Build.command`。脚本会提示安装缺少的 Rust 和 libmtp，随后生成并验证 `dist/TransToAny.dmg`。运行 `bash Scripts/test.sh` 可执行 Rust 测试和模拟设备测试，加上 `--probe` 可尝试连接真机。自动构建还会挂载磁盘镜像，运行包内程序，并用模拟数据渲染 SwiftUI 界面。

## 致谢

特别感谢 **[OpenMTP](https://github.com/ganeshrvel/openmtp)** 的作者 **[Ganesh Rathinavel](https://github.com/ganeshrvel)** 和所有贡献者。你们让 Mac 和 Android 之间的文件传输变得更方便。OpenMTP 在设备连接、存储枚举和传输进度管理上的实现为本项目提供了参考。TransToAny 独立实现了 SwiftUI 界面、Rust 传输引擎和 C 适配层，未打包 OpenMTP 的源码或二进制文件。

三套主题和交互设计参考了 [LaunchAnything](https://github.com/Serenbuild/launchanything)。

## 开源许可

TransToAny 采用 [MIT 许可证](LICENSE)，版权所有 © 2026 Seren。随包分发的 libmtp 和 libusb 动态库保留 LGPL-2.1-or-later 许可。详见 [Notices](Notices/)、应用内的 `Contents/Resources/Notices` 和同一版本 Release 附带的 `Library-sources.zip` 源码包。
