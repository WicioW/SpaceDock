<p align="center"><a href="README.md">English</a> · <a href="README.pl.md">Polski</a> · <a href="README.es.md">Español</a> · <b>简体中文</b></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/icon/AppIcon-dark-1024.png">
    <img src="assets/icon/AppIcon-1024.png" width="128" alt="SpaceDock 图标">
  </picture>
</p>

<h1 align="center">SpaceDock</h1>

<p align="center">
  <b>显示器插拔之后，空间依然井然有序。</b><br>
  一款 macOS 菜单栏应用：为每个显示器组合记住空间的顺序，
  在你连接或断开显示器后把它们放回原位。
</p>

<p align="center">
  <a href="../../releases/latest"><img src="https://img.shields.io/github/v/release/WicioW/SpaceDock" alt="最新版本"></a>
  <a href="../../releases"><img src="https://img.shields.io/github/downloads/WicioW/SpaceDock/total" alt="下载量"></a>
  <img src="https://img.shields.io/badge/macOS-15%2B-blue" alt="macOS 15 或更高版本">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-PolyForm%20Noncommercial-lightgrey" alt="许可证：PolyForm Noncommercial"></a>
</p>

<p align="center"><a href="https://wiciow.github.io/SpaceDock/"><b>网站</b></a> · <a href="../../releases/latest/download/SpaceDock.dmg"><b>下载</b></a></p>

<!-- 动画：tools/readme/shots.sh -->
<p align="center">
  <img src="docs/readme/hero.gif" width="800" alt="拔下外接显示器后，所有空间都堆到 MacBook 上；SpaceDock 按保存的顺序把每个桌面和全屏应用放回它的显示器">
</p>

拔下外接显示器，macOS 会把它的桌面和全屏应用全部堆到笔记本电脑上。重新接上后，它们要么留在原地，
要么以别的顺序回来，全屏应用还排在空间栏的末尾。SpaceDock 为每个显示器组合（“仅笔记本电脑”、
“笔记本电脑 + DELL”……）保存空间（桌面）和全屏应用的顺序，在显示器稳定下来后，或在你点击**恢复**时，
把每一个放回它的显示器。无需 Hammerspoon 或 yabai 脚本，也无需改动系统完整性保护（SIP）。

- **自动恢复**：连接或断开显示器后自动进行，也可以从窗口、菜单栏或快捷键手动恢复
- **每个显示器组合可有多个布局**（“工作”“晚上”“演示”）：用 <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd>–<kbd>9</kbd>
  等快捷键切换，横幅会提示当前是哪一个
- **按需重新打开缺失的应用**：**恢复（含缺失的应用）** 会先启动已关闭的应用
- **隐藏不在布局中的应用**（可选）：它们会退出全屏并最小化，绝不会被退出
- **在窗口中调整空间**（macOS 26 或更高版本）：把缩略图拖到别的位置或显示器，**+** 添加桌面，**✕** 关闭空桌面
- 能通过窗口和标题区分同一应用的两个窗口（例如两个浏览器窗口）
- 支持英语、波兰语、西班牙语和简体中文

## 安装

需要 macOS 15 或更高版本。最快的恢复方式需要 macOS 26，较早的系统使用较慢的方式。

1. 下载 [SpaceDock.dmg](../../releases/latest/download/SpaceDock.dmg)（最新版本；所有版本见
   [Releases](../../releases)），把 `SpaceDock.app` 拖到 `/Applications`。
2. 打开它，在 SpaceDock 窗口中点击**授予权限…**，然后在**系统设置 → 隐私与安全性 → 辅助功能**
   （macOS 27 上为**设备控制和数据访问**）中打开 SpaceDock。

0.4.4 之前的版本未经公证：首次启动会被 macOS 拦截，需要在**系统设置 → 隐私与安全性**中点击
**仍要打开**。

也可以用 [Homebrew](https://brew.sh) 安装：
```bash
brew tap wiciow/spacedock
brew trust wiciow/spacedock
brew install --cask spacedock
```

更新在应用内完成：每次启动时以及每天一次，SpaceDock 会检查最新版本，并提示安装更新的版本
（也可以在菜单中点击**检查更新…**）。更新后辅助功能权限依然保留。

## 快速上手

1. 在你现在的显示器上，把空间排列成你喜欢的样子。
2. 点击**保存当前布局**，给布局起个名字。
3. 对你使用的每个显示器组合都这样做（单独用笔记本、在办公桌前接显示器……）。
4. 照常插拔。显示器稳定下来后，SpaceDock 会把空间放回原位。

为同一组显示器添加更多布局：在窗口或菜单栏中点击**另存为新布局…**。

## 界面一览

**每个显示器组合及其布局。** 当前在屏幕上的那个带有绿色边框和“当前”标签；
“默认”标出连接这些显示器时会恢复的布局。窗口按显示器逐一显示它的空间。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/window-dark.png">
  <img src="docs/readme/window-light.png" width="800" alt="SpaceDock，一款 Mac 菜单栏应用：侧边栏中是显示器组合及其布局，右侧是当前布局在 MacBook 和 DELL 外接显示器上的空间">
</picture>

**切换前先预览布局。** 点击另一个布局即可查看，屏幕上不会有任何变动。颜色表示会发生的变化：
蓝色表示现在已打开但不在布局中，红色表示在布局中但未打开。

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/preview-dark.png">
  <img src="docs/readme/preview-light.png" width="800" alt="Work 在屏幕上时预览 Evening 空间布局；将会打开或关闭的应用用颜色标出">
</picture>

## 快捷键

默认未设置任何快捷键；在**设置 → 快捷键**中选择。它们在任何应用中都有效。方向键只在 SpaceDock 窗口中有效。

| 快捷键 | 作用 |
|---|---|
| 自选 | 保存屏幕上的布局 |
| 自选 | 恢复 |
| 自选 | 恢复（含缺失的应用） |
| 修饰键 + <kbd>1</kbd>–<kbd>9</kbd>，例如 <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd> | 切换到已连接显示器组合的第 1–9 个布局 |
| 在 SpaceDock 窗口中按 <kbd>↑</kbd> <kbd>↓</kbd> | 预览上一个 / 下一个布局（不会移动任何东西） |
| <kbd>←</kbd> <kbd>→</kbd>，然后 <kbd>Return</kbd> | 选择显示器并进入它的空间；再按 <kbd>Return</kbd> 显示该空间，<kbd>Esc</kbd> 返回 |

<details>
<summary><b>恢复方式</b></summary>

设置 → **方式**：

| 方式 | 原理 | 速度 |
|---|---|---|
| **直接**（默认） | 通过 macOS 26+ 的私有窗口管理操作，把每个空间直接移到它的位置和显示器。不用鼠标，不打开调度中心（从 macOS 27.3 起，添加缺少的桌面时会短暂打开）。 | 每个空间约 0.1 秒 |
| 拖动 | 用虚拟鼠标在调度中心里拖动缩略图。需要 [Karabiner-Elements](https://karabiner-elements.pqrs.org) 和一个 root 辅助程序（见 `docs/app.md`）。 | 每个空间约 1.2 秒 |
| 全屏 | 让窗口退出全屏，再按保存的顺序重新进入（新的全屏空间总是排到空间栏末尾）。 | 每个空间约 1.5–5 秒 |

如果“直接”失败，SpaceDock 会依次尝试“拖动”和“全屏”。从 macOS 27.3 起，它会改为停止，其余保持不变，
并给出提示。按 <kbd>Esc</kbd> 可停止恢复。
</details>

## 常见问题

### 拔下外接显示器再接上后，怎样让空间留在外接显示器上？
macOS 会把断开的显示器上的空间移到笔记本电脑上，显示器回来时也不会再分开。在 SpaceDock 中为每个
显示器组合保存一个布局：显示器稳定下来后，它会按保存的顺序把桌面和全屏应用放回各自的显示器。

### 为什么重新连接显示器后，全屏应用会跑到笔记本电脑上，或排到空间栏末尾？
显示器消失时，macOS 会把它的全屏应用移到剩下的显示器上，而 macOS 重新创建的全屏空间总是排在空间栏
末尾。SpaceDock 会把每一个移回保存的位置。

### 怎样防止 Mac 在拔下显示器时合并空间？
macOS 没有这样的设置。SpaceDock 无法阻止合并，但会在你重新接上显示器后撤销它。

### 能在 Mac 上保存空间布局，之后再恢复吗？
可以。**保存当前布局**会保存空间的顺序；**恢复**会把它放回去。每个显示器组合可以保存多个布局
（“工作”“晚上”），用 <kbd>⌃</kbd><kbd>⌥</kbd><kbd>1</kbd> 等快捷键切换。

### 家里和办公室的显示器能用不同的桌面吗？
可以。每种已连接显示器的组合都是一个独立的显示器组合，拥有自己的布局，SpaceDock 会根据它看到的
显示器选出正确的那个。

### SpaceDock 为什么需要辅助功能权限？
为了读取哪个窗口在哪个空间上，以及让窗口进入和退出全屏。任何数据都不会离开你的 Mac。

### 它使用私有 API 吗？需要像 yabai 那样关闭 SIP 吗？
使用：SkyLight，也就是 macOS 自己管理空间所用的框架，用来读取和移动空间。它不需要改动系统完整性
保护。macOS 更新可能会让这些调用失效。更新后如果有新版 SpaceDock，会有窗口提示安装。

### 为什么我的 Mac 桌面总是改变顺序？
通常是因为“根据最近的使用情况自动重新排列空间”：在**系统设置 → 桌面与程序坞 → 调度中心**中关闭它。
开启时，macOS 每次切换都会重新排列空间，所以即使不换显示器，保存的顺序也会被打乱。另一个原因是连接
或断开显示器，这正是 SpaceDock 要解决的问题。

### 它会退出或关闭我的应用吗？
绝不会。隐藏不在布局中的应用只是让它们退出全屏并最小化。“恢复（含缺失的应用）”会打开已关闭的应用，
但它们是重新启动的：SpaceDock 不会恢复它们里面打开的内容（例如浏览器标签页）。

### 有东西没有恢复，怎么报告？
提交一个 [issue](../../issues/new)，并附上 `~/Library/Logs/SpaceDock.log`（菜单栏 → **显示日志**）。
日志中包含应用名称和窗口编号，不包含窗口标题。

### 怎样卸载？
退出 SpaceDock，删除应用，然后可以选择删除 `~/Library/Application Support/SpaceDock`、
`~/Library/Logs/SpaceDock.log` 以及权限：
```bash
tccutil reset Accessibility io.github.wiciow.spacedock
```

### 能在工作中使用吗？
非商业用途可以。商业用途需要作者许可：请提交 issue。

## 隐私

所有数据都留在你的 Mac 上。布局保存在 `~/Library/Application Support/SpaceDock/layout-sets.json`
（0.3 之前的版本为 `layouts.json`），日志在 `~/Library/Logs/SpaceDock.log`。保存的布局包含应用名称和
窗口标题（浏览器窗口的标题就是它当前打开的标签页）。唯一的网络请求是检查更新（启动时和每天一次）：
从本仓库的最新版本下载 `appcast.xml`（可在设置中关闭）。

<details>
<summary><b>从源代码构建</b></summary>

```bash
tools/make-app.sh && open ~/Applications/SpaceDock.app
```

用你自己的代码签名证书签名，重新构建后辅助功能权限依然保留：在“钥匙串访问”中创建一个证书
（证书助理 → 创建证书，类型选“代码签名”），然后传入它的名称：

```bash
SPACEDOCK_SIGN_IDENTITY="My Code Signing" tools/make-app.sh
```

用于调试的命令行工具（`list`、`save`、`restore-bridge`、`spmove`……）通过
`tools/run-in-app.sh <命令>` 以应用的权限运行。设计笔记和实验（波兰语）：`docs/app.md`、
`docs/experiments.md`。README 图片：`tools/readme/shots.sh`。
</details>

## 参与贡献

发现了 bug 或有想法？请先提交 issue，再提交 pull request。欢迎帮助翻译。

《新世纪福音战士》和《阿基拉》的粉丝们，这里藏着一个彩蛋。

## 支持

SpaceDock 免费，并将一直免费。如果它为你节省了时间，可以请我喝杯咖啡。这只是小费：
不会解锁功能，也不会让你的 issue 获得优先处理。

<a href="https://ko-fi.com/wiciow"><img src="https://img.shields.io/badge/Ko--fi-%E6%94%AF%E6%8C%81%20SpaceDock-FF5E5B?logo=kofi&logoColor=white" alt="在 Ko-fi 上支持 SpaceDock"></a>

## 许可证

[PolyForm Noncommercial 1.0.0](LICENSE)：SpaceDock 是源代码可用（source-available）软件，而不是
OSI 意义上的开源软件。你可以出于任何非商业目的阅读、修改和使用它（个人使用、学习、业余项目、
慈善机构、学校）。出售或商业使用需要作者许可：请提交 issue。

随附的第三方组件保留各自的许可证：[Sparkle](https://sparkle-project.org)（MIT），
`assets/fonts` 中的字体（SIL Open Font License，许可文本在字体旁边）。
