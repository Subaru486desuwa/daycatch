<div align="center">

<img src="Daycatch/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" alt="Daycatch 图标：取景框里一页打了勾的日历">

# Daycatch

**把你说的安排、收到的消息，变成日历日程和提醒事项。**<br>
macOS 菜单栏应用：语音、选中、截图、粘贴四种入口，先确认再写入，每件事提醒两次，还能发到 QQ。

[![上游许可: MIT](https://img.shields.io/badge/%E4%B8%8A%E6%B8%B8-MIT-E8462E.svg)](LICENSE) [![原创贡献: MITNC-1.0](https://img.shields.io/badge/%E5%8E%9F%E5%88%9B%E8%B4%A1%E7%8C%AE-MITNC--1.0-E8462E.svg)](LICENSE-MITNC)
[![macOS](https://img.shields.io/badge/macOS-26%2B-111111.svg?logo=apple&logoColor=white)](#安装)
[![Swift](https://img.shields.io/badge/Swift-6-F05138.svg?logo=swift&logoColor=white)](#开发)
[![Build](https://img.shields.io/badge/build-make%20%C2%B7%20%E4%B8%8D%E9%9C%80%E8%A6%81%20Xcode-2F6BFF.svg)](#安装)
[![GitHub stars](https://img.shields.io/github/stars/Subaru486desuwa/daycatch?style=flat&color=E8462E)](https://github.com/Subaru486desuwa/daycatch/stargazers)

[English](README.md) · **简体中文**

[效果预览](#效果预览) | [功能](#功能) | [安装](#安装) | [使用](#使用) | [AI 服务](#支持的-ai-服务) | [QQ 提醒](#qq-提醒) | [隐私](#隐私) | [常见问题](#常见问题)

<img src="docs/screenshots/hero.png" width="100%" alt="左边是输入面板：一句话被识别成一条日程和一条待办，各带两次提醒；右边是菜单栏下的日程面板，左栏日程、右栏待办；右下角是「已添加 2 项」的通知卡片，带撤销按钮">

</div>

> 独立维护的重构版：在 [luckyabner/daycatch](https://github.com/luckyabner/daycatch) 的基础上重新整理日程、提醒和界面流程，增加语音输入与可选的 QQ 提醒，每件事提醒两次，默认用 `deepseek-flash`，不需要 Xcode 就能编译，不内置自动更新。原作者与许可证见[许可与致谢](#许可与致谢)。

---

## 效果预览

说一句话、选中一段消息、框选一块截图，或者粘贴一段聊天记录。Daycatch 用你选择的 AI 服务提取其中的时间、地点和任务，先把结果摆给你确认；按 `↩` 才写进「日历」和「提醒事项」，写错了点一下「撤销」。

上图里的三句话：

| 你说的话 | Daycatch 的处理 |
|---|---|
| 「明天下午三点在三楼会议室开项目周会，提前半小时提醒我。」 | **日程**，写进「日历」：15:00 – 16:00 · 3 楼会议室。按你说的提前 30 分钟提醒一次，开始时再一次。原文没写几点结束，标出「暂按 1 小时」等你核对 |
| 「周五前把合同修改版发给法务。」 | **待办**，写进「提醒事项」：周五当天截止。前一天 9:00 提醒一次，当天 9:00 再一次 |
| 「周三前还有什么要做的？」 | 什么都不写入。在本机查出这段时间的日程和待办列给你，待办可以直接勾掉 |

不用再把「周四下午 3 点 Q4 复盘会 3 楼会议室」从微信里复制到两个不同的 App。

---

## 为什么是 Daycatch

- **四种入口，同一个确认界面。** 语音（`⌃⌥V`）、选中文字（`⌥Space`）、截图（`⌥⇧S`）、手动粘贴（`⌥⇧Space`）。
- **决定权在你。** 没确认就不会写入。写入前可以取消勾选、行内编辑；原文没写、由模型推断出来的字段会明确标出，猜测不会被当成事实。
- **每件事提醒两次。** 先提前一次：会议 15 分钟、外出 1 小时、飞机 3 小时、截止任务 1 天；到点再一次。你说了「提前半小时提醒我」，就以你说的为准。
- **声音和截图不出本机。** 语音识别和 OCR 都在本机完成，只有识别出的文字会发给你配置的 AI 服务。
- **自带模型。** Claude、OpenAI、DeepSeek、通义千问，或任何兼容 OpenAI、Anthropic Messages 的接口，用自己的 API Key。
- **不依赖 Xcode。** 只要 Command Line Tools 就能编译和跑测试。

---

## 功能

<table>
<tr>
<td width="50%" valign="top">
<img src="docs/screenshots/voice.png" alt="输入面板正在听写：文字随说话实时出现，左下角显示「正在听…」">

### 说出来就行

- 按 `⌃⌥V` 开始说，再按一次结束并识别；文字边说边出现在输入框里。
- 语音在本机转成文字，不保存声音，也不上传。
- 说话时点别的窗口不会关掉面板，可以对照着别处的内容念。
- `esc` 停下不识别，文字留着；连续说满 5 分钟会自动停下，也不识别。
</td>
<td width="50%" valign="top">
<img src="docs/screenshots/qq.png" alt="设置里的 QQ 提醒：填好服务器后显示「接下来 30 天有 9 条提醒会发到 QQ」">

### 每件事提醒两次，QQ 也到

- 模型只判断事项类型，提前多久查表：会议 15 分钟、外出 1 小时、飞机 3 小时、截止任务 1 天，都可以在设置里改。
- 来不及时自动缩短；没写几点的事项在当天 9:00 提醒，日程和截止任务前一天 9:00 也先提醒一次。
- 提醒由系统发出，Daycatch 没开也会响。
- 可选：同一份提醒同步到你自己的服务器，由 AstrBot 机器人发到 QQ，Mac 睡着时也会发。见 [QQ 提醒](#qq-提醒)。
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img src="docs/screenshots/selection.png" alt="选中一条群消息后的结果面板：一句摘要，下面是 Q4 复盘会的日程和准备数据的待办">

### 选中文字，按一下

- `⌥Space` 通过辅助功能读取当前选中的文字，读取失败时回退到模拟 `⌘C`。
- 结果出现在鼠标旁的浮动面板里：先给一句摘要，再逐项列出，原文随时可以展开核对。
- 没有选中文字就打开输入框；粘贴或打字后按 `⌘↩` 识别。
</td>
<td width="50%" valign="top">
<img src="docs/screenshots/screenshot.png" alt="截图识别的结果面板：一张通知里识别出三项，第一项标着「原文未写结束时间，暂按 1 小时」">

### 截图也能识别

- `⌥⇧S` 框选屏幕区域，本机 Vision OCR 认出文字后再提取；图片识别完立即删除，不上传。
- 缺失的结束时间、模糊的「下午」、推断出的地点都会标注，避免把猜测当成原文。
- 框错了可以重新框选，也能查看识别出的文字。
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img src="docs/screenshots/ask.png" alt="在输入面板里提问「周三前还有什么要做的？」，下面列出 1 个日程和 2 个待办">

### 也能直接问

- 在输入框里打字或者用语音问。问自己的安排，就列出你的日程和还没完成的待办，待办可以当场勾掉。
- AI 只判断要查哪段时间、哪些词，清单由 Daycatch 在本机查；日历和待办里的内容不发给 AI。
- 问别的由 AI 简短回答：它不能联网，也不记得上一个问题。
- 选中和截图的文字只提取安排，不会被当成提问。
</td>
<td width="50%" valign="top">
<img src="docs/screenshots/editing.png" alt="结果面板里的行内编辑：类型、标题、全天、开始、结束、地点、备注、提醒">

### 写入前，你说了算

- 每一项都可以取消勾选；`⌘E` 就地修改类型、标题、时间、地点、备注和提醒。
- `↩` 添加勾选项；随后出现的通知卡片上有「撤销」，只删除刚刚写入的那几条。
- 日程写进「日历」，待办写进「提醒事项」，写到哪个日历和列表可以在设置里选。
</td>
</tr>
</table>

### 还包括

| 功能 | 说明 |
|---|---|
| **日程面板** | 点击菜单栏图标，左栏日程、右栏待办，按时间由近到远排列；某一栏为空时只显示另一栏。做完的待办点一下右边的圆圈就标为已完成，3 秒内再点一下可以取消。 |
| **手动输入** | `⌥⇧Space` 或日程面板右上角的输入按钮。粘贴或打字后 `⌘↩` 识别；面板里也有「语音」「粘贴」「截图」三个按钮。 |
| **中英双语界面** | 在「设置 → 通用 → 语言」里切换简体中文 / English，默认跟随系统语言；发给 AI 的提示词也会跟着界面语言走。 |
| **快捷键和点缀色** | 四个全局快捷键都可以改；点缀色有四种。 |
| **登录时启动** | 放进「应用程序」后第一次打开，就会设成登录时自动启动。不需要的话，在「设置 → 通用」最上面关掉，以后不会再自动打开。 |
| **原文去留** | 「设置 → 隐私」里可以选：在日程备注里附上原文；添加后不保留原文。 |

---

## 安装

> **环境要求：** macOS 26 或更高（本机语音识别需要）；Command Line Tools（`xcode-select --install`，不需要 Xcode）；任一受支持 AI 服务的 API Key。

> [!NOTE]
> 仓库不提供预编译安装包。没有开发者证书，应用用 ad-hoc 签名、没有公证，请在要用的那台 Mac 上编译。

### 方式一：发给 Agent 安装

把下面这段话发给 Claude Code、Codex 或其他能在你的 Mac 上执行命令的 Agent，首次安装和更新都适用：

```text
帮我安装或更新 Daycatch（macOS 菜单栏应用）：
https://github.com/Subaru486desuwa/daycatch

1. 检查环境：sw_vers -productVersion 是 26 或更高，xcode-select -p 能输出路径。
   不满足就停下告诉我，不要自己安装或升级任何东西。
2. 把仓库克隆到 ~/daycatch；已经有了就在里面 git pull。
3. 在仓库里运行 make test，再运行 make build。
4. 如果 /Applications 里已经有 Daycatch.app：先让我确认，再退出正在运行的 Daycatch，
   用新的换掉它。把 build/Daycatch.app 拷进 /Applications，用 open 打开。

不要用 sudo，不要替我点系统的授权弹窗，不要向我要 API Key，也不要把 Key 写进任何文件或命令。
任何一步失败就停下，把命令和完整输出给我。
结束时告诉我装的是哪个提交，并提醒我到「设置 → AI 服务」粘贴 API Key 后点「测试」。
```

### 方式二：手动编译

```sh
git clone https://github.com/Subaru486desuwa/daycatch.git
cd daycatch
make build                                # 编译出 build/Daycatch.app
cp -R build/Daycatch.app /Applications/   # 首次安装
open /Applications/Daycatch.app           # 菜单栏出现日历图标
```

只想先试一下，用 `make run`：编译并直接从 `build/` 启动。

首次启动请打开「设置 → AI 服务」，粘贴 API Key（默认服务商是 DeepSeek），点「测试」确认能连通。

> [!IMPORTANT]
> 请用 `open`、`make run` 或在访达里双击来启动。直接在终端运行 `Contents/MacOS/Daycatch` 时，系统会按终端来判断权限。

### 更新

```sh
git pull
make build
```

右键菜单栏图标退出 Daycatch，用新的 `build/Daycatch.app` 换掉「应用程序」里的那个，再打开。设置和已授予的权限都会保留。

### 卸载

1. 用了 QQ 提醒的话，先在「设置 → QQ 提醒」里清空服务器并按回车，服务器上的提醒会一起清掉。
2. 在「设置 → 通用」关掉「登录时启动」，右键菜单栏图标退出。
3. 删除「应用程序」里的 `Daycatch.app`，再清掉本机的设置和 API Key：

```sh
rm -rf ~/Library/Application\ Support/com.subaru486desuwa.daycatch
defaults delete com.subaru486desuwa.daycatch
```

已经写进「日历」和「提醒事项」的内容不会被删除。

---

## 使用

| 入口 | 默认快捷键 | 说明 |
|---|---|---|
| 日程面板 | 点击菜单栏图标 | 左栏日程、右栏待办，按时间由近到远填满面板；某一栏为空时只显示另一栏。右上角是输入识别和设置按钮 |
| 语音输入 | `⌃⌥V` | 按一次开始说，再按一次识别。说话时点别的窗口不会关掉面板；`esc` 停下不识别，文字留着。连续说满 5 分钟会自动停下，也不识别 |
| 选中识别 | `⌥Space` | 读取当前选中的文字，结果显示在鼠标旁的浮动面板；没有选中文字就打开输入框，再按一次收起 |
| 截图识别 | `⌥⇧S` | 框选屏幕区域，本机 OCR 后识别，图片不上传 |
| 手动输入 | `⌥⇧Space` / 日程面板右上角 | 粘贴文字，或者输入一个问题，再按 `⌘↩` |

结果面板：`↩` 添加勾选项，`⌘E` 行内编辑，`esc` 关闭。右键菜单栏图标可打开设置或退出。

---

## 支持的 AI 服务

| 服务商 | 默认地址 | 默认模型 |
|---|---|---|
| Claude（Anthropic） | `https://api.anthropic.com` | `claude-opus-5-5` |
| OpenAI | `https://api.openai.com/v1` | `gpt-5-mini` |
| DeepSeek（默认） | `https://api.deepseek.com` | `deepseek-flash` |
| 通义千问 | `https://dashscope.aliyuncs.com/compatible-mode/v1` | `qwen-plus` |
| 自定义 | 任意兼容 OpenAI 或 Anthropic Messages 的地址 | 自行填写 |

- Claude 走 Anthropic Messages API，其余服务商默认走 OpenAI 兼容的 chat completions 接口。
- DeepSeek 和自定义可以在「接口协议」里换成 Anthropic Messages，用中转时按对方支持的选。
- 地址和模型都可修改，所以中转、本地代理、自建模型也能用。OpenAI 兼容的地址通常要带 `/v1`，Anthropic Messages 的带不带都行。
- DeepSeek 默认开着思考模式，请求里会关掉。单次输入上限 20,000 字。

<p align="center">
  <img src="docs/screenshots/settings.png" width="640" alt="Daycatch 设置的通用页：登录时启动、语言、点缀色，以及四个全局快捷键">
</p>

---

## QQ 提醒

可选功能。需要一台装了 [AstrBot](https://github.com/AstrBotDevs/AstrBot) 的服务器，并且能用密钥 SSH 登录。

1. 在 AstrBot 后台的「机器人」里新建一个 QQ 官方机器人。
2. 用你 SSH 登录的账号，在 AstrBot 的数据文件夹里建好 `data/daycatch`，再把 [`server/astrbot_plugin_daycatch`](server/astrbot_plugin_daycatch) 拷进 `data/plugins`，重启 AstrBot。
3. 在 QQ 里给机器人发「绑定提醒」。之后只发到这个对话，别人绑不走。想换一个，就删掉 `data/daycatch/state.json` 再重启 AstrBot。
4. 在「设置 → QQ 提醒」里填 `主机:文件夹`，例如 `myserver:astrbot/data/daycatch`，按回车，再点「测试」。

到点时，机器人发来的是标题和时间：

```text
Q4 复盘会
12月24日 周四 · 15:00 – 16:30
```

「日历」和「提醒事项」里设了提醒的，接下来 30 天内要响的都会发；订阅的日历和生日除外。日历一有变化，Daycatch 一般几秒后就用系统的 `ssh` 同步一次，最晚 5 分钟；没有变化时，每半小时看一次那边是否正常，连续 10 分钟不正常会在右下角提示。

- Mac 睡着或 Daycatch 没开时，你在手机上的改动同步不过去，QQ 会照原来的发。
- 服务器停机超过 15 分钟的，错过的提醒不补发。
- 不用了就清空服务器再按回车，那边的提醒也会一起清掉。

---

## 权限

| 权限 | 用途 | 何时请求 |
|---|---|---|
| 辅助功能 | 读取选中文字、在读取失败时模拟 `⌘C`，以及在 macOS 15 上可靠捕获 `⌥Space` 等快捷键 | 第一次按 `⌥Space` |
| 屏幕录制 | 截图识别 | 第一次按 `⌥⇧S` |
| 麦克风 | 语音输入 | 第一次按 `⌃⌥V` |
| 日历 / 提醒事项（完全访问） | 显示菜单栏日程面板、写入事项，撤销时删除 | 第一次点菜单栏图标或第一次点「添加」 |

没有开发者证书。`make build` 用 ad-hoc 签名，并把签名身份固定为 Bundle ID，**重新编译后已授予的权限不会失效**。代价是：本机上另一个用同样 Bundle ID 签名的 App，也会被系统当成它。

---

## 隐私

| 问题 | 回答 |
|---|---|
| 什么会离开这台 Mac？ | 送去识别的文字：你输入的、语音转写的、截图里认出的。只发给你配置的 AI 服务，用的是你自己的 Key。没有 Daycatch 服务器，也没有埋点。 |
| 截图和声音呢？ | 在本机处理，不上传。截图识别后立即删除，声音不会写进磁盘。 |
| 问自己的安排时，日历会发给 AI 吗？ | 不会。发出去的只有你的问题，日历和待办里的内容留在本机。 |
| QQ 提醒同步了什么？ | 只有设置了 QQ 提醒才同步：接下来 30 天提醒的标题和时间发到你自己的服务器，再经 QQ 发给你。地点和备注不会发出去。 |
| API Key 存在哪？ | 不放钥匙串（钥匙串会因签名变化反复弹窗），而是存在 `~/Library/Application Support/com.subaru486desuwa.daycatch/credentials.json`，文件权限 `0600`，只有当前用户可读写。 |
| Daycatch 什么时候会改我的日历？ | 只有四种情况：你确认添加；你点撤销；你在 Daycatch 里勾选待办，它会标为已完成；一条待办完成后，Daycatch 删掉自己替它写的提前提醒。 |

---

## 工作原理

```mermaid
flowchart LR
  subgraph Mac["你的 Mac"]
    In["语音 · 选中 · 截图 · 粘贴"]
    Local["本机识别<br/>语音转文字 · Vision OCR"]
    Review["确认面板<br/>勾选 · 编辑 · 推断标记"]
    Store[("日历 / 提醒事项<br/>EventKit")]
  end
  AI["你配置的 AI 服务"]
  Server["你自己的服务器<br/>AstrBot 插件（可选）"]
  QQ["QQ"]
  In --> Local
  Local -->|"只有文字"| AI
  AI -->|"事项，或要查的范围"| Review
  Review -->|"↩ 写入，可撤销"| Store
  Store -.->|"ssh：提醒的标题和时间"| Server
  Server -.->|"到点发送"| QQ
```

模型只负责把文字变成结构化的事项，或者判断你在问哪段时间；提醒时间由本机按事项类型算出来，问自己的安排时清单也在本机查。QQ 提醒走的是另一条路：Daycatch 把「日历」和「提醒事项」里接下来要响的提醒同步过去，所以 Mac 睡着以后照样会发。

---

## 常见问题

<details>
<summary><b>为什么没有安装包，要自己编译？</b></summary>

没有开发者证书，应用是 ad-hoc 签名、没有公证，所以请在要用的那台 Mac 上编译。只需要 Command Line Tools，不需要 Xcode。
</details>

<details>
<summary><b>重新编译后要重新授权吗？</b></summary>

不用。`make build` 把签名身份固定为 Bundle ID，已授予的权限在重新编译后仍然有效。
</details>

<details>
<summary><b>辅助功能的开关已经打开，为什么还提示没有权限？</b></summary>

在「系统设置 → 隐私与安全性 → 辅助功能」的列表里用「−」移除 Daycatch，再重新添加。
</details>

<details>
<summary><b>菜单栏图标为什么偶尔闪一下？</b></summary>

开过界面以后占的内存，系统要等 App 退出才收回。所以闲置 1 分钟后，Daycatch 会自动换成一个刚启动的自己，图标会闪一下，输入框里已经添加过的文字也会清空；没办完的不会清，也不会换。
</details>

<details>
<summary><b>待办的提前提醒，为什么是日历里的一条同名日程？</b></summary>

一条提醒事项的第一次通知还留在通知中心时，系统不会再弹第二次，所以提前的那次由日历里一条同名日程负责。待办提前勾掉后，Daycatch 过 10 秒会删掉那条日程；当时没开着，就等下次打开再删。之后再取消勾选，那条日程不会加回来；在「提醒事项」里改日期或删除待办，也不会改动它。
</details>

<details>
<summary><b>QQ 没有收到提醒？</b></summary>

打开「设置 → QQ 提醒」看状态那一行，它会写明原因：服务器上的插件没有在运行、还没给机器人发「绑定提醒」，或者没有同步成功。服务器停机超过 15 分钟的提醒不会补发。
</details>

---

## 已知限制

- 仅支持 macOS，没有 iOS 版本。
- 语音输入只支持普通话。句子里夹的英文术语可能听错，添加前看一眼标题。
- 不支持重复日程。
- 每个服务商一个 API Key，以明文文件存在本机（见[隐私](#隐私)）。
- 没有公证，用的是 ad-hoc 签名，也不内置自动更新。

---

## 开发

```sh
make build      # 编译出 build/Daycatch.app
make test       # 单元测试，不联网、不启动 App
make run        # 编译并启动
```

`scripts/test.sh` 把纯逻辑源码（`Model`、`AI`、`Localization`、`AgendaQuery`、`QQAlert`、`Shortcut`、`CredentialStore`、`SpeechAudioConverter`）、测试和一个 XCTest 的小替身一起编译（Command Line Tools 不带 XCTest），测试时不会启动菜单栏应用；AI 调用在 HTTP 层被替换成假响应，整套测试离线可跑。最后顺带跑 `server/` 里插件的测试。

<details>
<summary><b>代码结构</b></summary>

```
Daycatch/
  App/          入口、AppController（串起各流程）、浮动面板、菜单栏图标
  Agenda/       日程面板读取、两栏数据状态、勾选待办、提问时在本机查安排
  UI/           识别面板 ①②③、日程面板、通知卡片、设置页、共用的按钮和颜色
  AI/           两种接口协议的请求、提示词、ExtractionService
  Model/        事项模型、AI 返回 JSON 的解析、日期解析、提醒时间计算、展示文字格式化
  Recognition/  选中文字读取（AX + ⌘C 回退）、截图 + Vision OCR、麦克风 + 本机语音识别、权限
  Calendar/     EventKit 写入与撤销
  QQ/           把接下来的提醒同步到自己的服务器
  Settings/     UserDefaults 设置、API Key 文件存储
  Hotkeys/      全局快捷键（Carbon + CGEventTap）
DaycatchTests/  单元测试（假 AI 响应、假 HTTP）
Spikes/         系统 API 的最小验证脚本
docs/           README 配图
scripts/        不依赖 Xcode 的测试脚本
server/         到点发 QQ 的 AstrBot 插件和它的测试
```
</details>

欢迎提 Issue 和 PR。比修 bug 更大的改动，请先开 Issue 对齐方向。提交 PR 前请跑一遍 `make test` 和 `make build`。

---

## 许可与致谢

- **许可证：** 上游作品 © luckyabner 继续适用原始 [MIT 许可证](LICENSE)。Subaru486desuwa 的原创贡献另外以 [MITNC-1.0](LICENSE-MITNC) 提供；MIT 已授予的许可继续有效。再分发时请保留上游版权与 MIT 声明，并遵守原创贡献所适用的条件；详见[许可范围](LICENSE-SCOPE.md)。
- **来源：** Daycatch 最初由 [luckyabner](https://github.com/luckyabner/daycatch) 创建。本项目保留其版权声明、许可证与随仓库保留的[设计素材](daycatch-design-handoff/DESIGN_SPEC.md)，并在独立的历史中维护重构后的代码。原项目及其 50 秒[演示视频](https://github.com/user-attachments/assets/55a921ca-1781-4528-9757-8f4d91cbde88)展示了最初的产品形态。感谢原作者的工作。
- **问题反馈：** [GitHub Issues](https://github.com/Subaru486desuwa/daycatch/issues)。请附上 macOS 版本和用的 AI 服务商；不要贴 API Key，也不要贴真实的日程内容。
- **配图：** README 里的界面图是用仓库里的界面代码加演示数据渲染出来的，日期是渲染当天往后推的，不含任何真实日程。
