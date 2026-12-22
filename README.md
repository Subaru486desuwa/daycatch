<div align="center">

<img src="Daycatch/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" alt="Daycatch icon: a checked calendar page inside a viewfinder frame">

# Daycatch

**Turn what you say, and the messages you get, into calendar events and reminders.**<br>
A macOS menu bar app with four ways in: voice, selection, screenshot, paste. You review first, every item alerts twice, and alerts can reach your QQ.

[![Upstream: MIT](https://img.shields.io/badge/upstream-MIT-E8462E.svg)](LICENSE) [![Original contributions: MITNC-1.0](https://img.shields.io/badge/original%20contributions-MITNC--1.0-E8462E.svg)](LICENSE-MITNC)
[![macOS](https://img.shields.io/badge/macOS-26%2B-111111.svg?logo=apple&logoColor=white)](#install)
[![Swift](https://img.shields.io/badge/Swift-6-F05138.svg?logo=swift&logoColor=white)](#development)
[![Build](https://img.shields.io/badge/build-make%20%C2%B7%20no%20Xcode-2F6BFF.svg)](#install)
[![GitHub stars](https://img.shields.io/github/stars/Subaru486desuwa/daycatch?style=flat&color=E8462E)](https://github.com/Subaru486desuwa/daycatch/stargazers)

**English** · [简体中文](README.zh-CN.md)

[Preview](#preview) | [Features](#features) | [Install](#install) | [Usage](#usage) | [AI providers](#supported-ai-providers) | [QQ alerts](#qq-alerts) | [Privacy](#privacy) | [FAQ](#faq)

<img src="docs/screenshots/en/hero.png" width="100%" alt="Left: the input panel, where one sentence became an event and a todo, each with two alerts. Right: the agenda panel under the menu bar, events on the left and todos on the right. Bottom right: the “Added 2 items” toast with an Undo button">

</div>

> An independently maintained refactor of [luckyabner/daycatch](https://github.com/luckyabner/daycatch). It reorganizes the agenda, alert planning, and interface flows; adds voice input and optional QQ alerts; sends two alerts per item; uses `deepseek-flash` by default; builds without Xcode; and has no built-in auto-updater. See [License and credits](#license-and-credits) for the original author and license.

---

## Preview

Say what’s coming up, select a message, capture a screenshot, or paste a chat log. Daycatch pulls out the dates, times, places, and tasks with the AI model you choose and shows you what it found. Nothing reaches **Calendar** or **Reminders** until you press `↩`, and one click on **Undo** takes it back.

The three sentences behind the picture above:

| What you say or type | What Daycatch does |
|---|---|
| “Team sync tomorrow at 3pm in the third floor meeting room, remind me half an hour before.” | An **event** for Calendar: 3:00 PM – 4:00 PM · 3F meeting room. It alerts 30 minutes before, as you asked, and again at the start. The text gave no end time, so the row is marked “using 1 hour” for you to check |
| “Send the revised contract to Legal by Friday.” | A **todo** for Reminders, due end of day Friday. It alerts at 9:00 AM the day before, and again at 9:00 AM that day |
| “What’s left to do before Wednesday?” | Nothing is written. Daycatch looks up your events and todos for that period on this Mac and lists them; todos can be checked off right there |

No more copying “Thursday 3pm, Q4 review, Room 302” out of Slack or iMessage and into two different apps.

---

## Why Daycatch

- **Four ways in, one review screen.** Your voice (`⌃⌥V`), selected text (`⌥Space`), a screenshot (`⌥⇧S`), or a pasted message (`⌥⇧Space`).
- **You stay in control.** Nothing is written until you confirm it. Every item can be unchecked or edited inline first, and fields the model guessed rather than read from the text are clearly marked.
- **Two alerts per item.** One ahead of time (15 minutes for a meeting, 1 hour for an outing, 3 hours for a flight, 1 day for a deadline) and one when it’s due. Say “remind me half an hour before” and that wins.
- **Audio and screenshots never leave your Mac.** Speech recognition and OCR run locally; only the recognized text is sent to your AI provider.
- **Bring your own model.** Claude, OpenAI, DeepSeek, Qwen, or any endpoint compatible with OpenAI or Anthropic Messages, with your own API key.
- **No Xcode required.** Command Line Tools are enough to build it and run the tests.

---

## Features

<table>
<tr>
<td width="50%" valign="top">
<img src="docs/screenshots/en/voice.png" alt="The input panel taking dictation in Mandarin: the text appears as you speak, with “Listening…” at the bottom left">

### Just say it

- Press `⌃⌥V` to start talking and again to stop and extract; the text appears in the input box as you speak.
- Speech is transcribed on this Mac. Audio is never saved or uploaded.
- The panel stays open while you click around in other windows, so you can read from them aloud.
- `esc` stops without extracting and keeps the text. It also stops by itself after 5 minutes, without extracting.
- Voice input understands Mandarin only for now.
</td>
<td width="50%" valign="top">
<img src="docs/screenshots/en/qq.png" alt="QQ alerts in Settings: with a server filled in, it reads “9 alerts will go to QQ in the next 30 days”">

### Two alerts per item, on QQ too

- The model only decides what kind of item it is; the minutes come from a table: 15 minutes for a meeting, 1 hour for an outing, 3 hours for a flight, 1 day for a deadline. You can edit all of them in Settings.
- The early alert moves closer when there isn’t enough time left. Items without a time alert at 9:00 that day; events and deadlines also alert at 9:00 the day before.
- The system delivers the alerts, so they fire even when Daycatch isn’t running.
- Optional: the same alerts sync to a server of your own, where an AstrBot bot sends them to your QQ, even while the Mac sleeps. See [QQ alerts](#qq-alerts).
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img src="docs/screenshots/en/selection.png" alt="Results panel after selecting a group message: a one-line summary, then the Q4 review event and the todo to prepare data">

### Select text, press once

- `⌥Space` reads the current selection via the Accessibility API, falling back to a simulated `⌘C` when that fails.
- Results appear in a floating panel next to the cursor: a one-line summary, then each item, with the original text one click away.
- With nothing selected, it opens the input box. Paste or type, then press `⌘↩` to extract.
</td>
<td width="50%" valign="top">
<img src="docs/screenshots/en/screenshot.png" alt="Results panel after a screenshot: three items from one notice, the first marked “No end time in the text — using 1 hour”">

### Screenshots work too

- `⌥⇧S` lets you drag a region, runs Vision OCR on this Mac, and extracts from the recognized text. The image is deleted right after recognition and never uploaded.
- Missing end times, vague “afternoon”, guessed locations: all flagged, so a guess never looks like a fact.
- Capture again if you missed, or look at the recognized text.
</td>
</tr>
<tr>
<td width="50%" valign="top">
<img src="docs/screenshots/en/ask.png" alt="Asking “What’s left to do before Wednesday?” in the input panel, answered with 1 event and 2 todos">

### You can just ask

- Type or say a question in the input panel. When it’s about your own schedule, Daycatch lists your events and the todos that aren’t done yet, and you can check todos off on the spot.
- The AI only works out which dates and words to look for; Daycatch looks them up on this Mac. What’s in your calendars and reminders is never sent to the AI.
- The AI answers anything else briefly, without internet access and without remembering the previous question.
- Selected text and screenshots are only searched for plans, never treated as questions.
</td>
<td width="50%" valign="top">
<img src="docs/screenshots/en/editing.png" alt="Inline editing in the results panel: type, title, all-day, start, end, location, notes, alert">

### You decide what gets written

- Every item can be unchecked. `⌘E` edits a result in place: type, title, time, location, notes, and alert.
- `↩` adds the checked items; the toast that follows has an **Undo** button that deletes exactly what was just created.
- Events go to Calendar and todos to Reminders; pick which calendar and list in Settings.
</td>
</tr>
</table>

### Also included

| Feature | What it does |
|---|---|
| **Agenda panel** | Click the menu bar icon to see upcoming events and open reminders side by side, sorted by time. A column is hidden when it is empty. Click the circle next to a todo to mark it complete; click again within 3 seconds to take it back. |
| **Manual input** | `⌥⇧Space` or the agenda panel’s input button. Paste or type, then `⌘↩` to extract; the panel also has Voice, Paste, and Screenshot buttons. |
| **Two interface languages** | 简体中文 or English, switchable in **Settings → General → Language**. Follows the system language by default, and the AI prompt follows the interface language too. |
| **Shortcuts and accent color** | All four global shortcuts can be changed; there are four accent colors. |
| **Launch at login** | The first time you open Daycatch from Applications, it sets itself to start when you log in. If you don’t want that, turn it off at the top of **Settings → General**; it won’t turn itself back on. |
| **Source text** | In **Settings → Privacy** you can attach the source text to an item’s notes, or discard it after adding. |

---

## Install

> **Requirements:** macOS 26 or later (on-device speech recognition needs it); Command Line Tools (`xcode-select --install`, Xcode isn’t needed); an API key for one of the supported AI providers.

> [!NOTE]
> There are no prebuilt installers. There is no Developer ID certificate, so the app is signed ad-hoc and not notarized: build it on the Mac you’ll use it on.

### Option 1: Let an agent install it

Send the block below to Claude Code, Codex, or another agent that can run commands on your Mac. It works for a first install and for updates:

```text
Install or update Daycatch, a macOS menu bar app:
https://github.com/Subaru486desuwa/daycatch

1. Check the environment: sw_vers -productVersion is 26 or later, and xcode-select -p
   prints a path. If not, stop and tell me; do not install or upgrade anything yourself.
2. Clone the repository into ~/daycatch, or run git pull there if it exists.
3. In the repository, run make test, then make build.
4. If /Applications already has Daycatch.app, ask me first, then quit the running Daycatch
   and replace it. Copy build/Daycatch.app into /Applications and open it with open.

Do not use sudo, do not click system permission prompts for me, do not ask me for an API key,
and do not write a key into any file or command.
If any step fails, stop and show me the command and its full output.
Finish by telling me which commit was installed, and remind me to paste my API key in
Settings → AI service and click Test.
```

### Option 2: Build by hand

```sh
git clone https://github.com/Subaru486desuwa/daycatch.git
cd daycatch
make build                                # compile build/Daycatch.app
cp -R build/Daycatch.app /Applications/   # first install
open /Applications/Daycatch.app           # a calendar icon appears in the menu bar
```

To just try it, use `make run`: it builds and launches straight from `build/`.

On first launch, open **Settings → AI service**, paste your API key (DeepSeek is the default provider), and use the **Test** button to verify the connection.

> [!IMPORTANT]
> Launch it with `open`, `make run`, or a double-click in Finder. Running `Contents/MacOS/Daycatch` from a terminal makes macOS attribute permissions to your terminal instead of the app.

### Update

```sh
git pull
make build
```

Right-click the menu bar icon to quit Daycatch, replace the copy in Applications with the new `build/Daycatch.app`, and open it again. Your settings and already-granted permissions are kept.

### Uninstall

1. If you use QQ alerts, clear the server field in **Settings → QQ alerts** and press Return first; the alerts on the server are removed too.
2. Turn off **Launch at login** in **Settings → General**, then right-click the menu bar icon and quit.
3. Delete `Daycatch.app` from Applications, then remove the local settings and API key:

```sh
rm -rf ~/Library/Application\ Support/com.subaru486desuwa.daycatch
defaults delete com.subaru486desuwa.daycatch
```

Anything already written to Calendar and Reminders stays.

---

## Usage

| Entry point | Default shortcut | What it does |
|---|---|---|
| Agenda panel | Click the menu bar icon | Events on the left, todos on the right, filling the panel from nearest to farthest. A column is hidden when it is empty. Extract and Settings live in the top-right. |
| Voice input | `⌃⌥V` | Press and talk, press again to extract. The panel stays open while you click around in other windows; `esc` stops without extracting and keeps the text. It also stops by itself after 5 minutes, without extracting. |
| Selection capture | `⌥Space` | Reads the selected text; results appear in a floating panel next to the cursor. With nothing selected, it opens the input box; press again to close it. |
| Screenshot capture | `⌥⇧S` | Drag a region, OCR locally with Vision, then extract. The image is never uploaded. |
| Manual input | `⌥⇧Space` / panel button | Paste text or type a question, then press `⌘↩`. |

In the results panel: `↩` adds the checked items, `⌘E` edits a row inline, `esc` closes. Right-click the menu bar icon for Settings or Quit.

---

## Supported AI providers

| Provider | Default endpoint | Default model |
|---|---|---|
| Claude (Anthropic) | `https://api.anthropic.com` | `claude-opus-5-5` |
| OpenAI | `https://api.openai.com/v1` | `gpt-5-mini` |
| DeepSeek (default) | `https://api.deepseek.com` | `deepseek-flash` |
| Qwen (Alibaba Cloud) | `https://dashscope.aliyuncs.com/compatible-mode/v1` | `qwen-plus` |
| Custom | any base URL compatible with OpenAI or Anthropic Messages | your choice |

- Anthropic uses the native Messages API; every other provider goes through the OpenAI-compatible chat completions API by default.
- DeepSeek and Custom can switch to Anthropic Messages under **API format**; with a relay, pick whichever it supports.
- Base URL and model are both editable, so relays, local proxies, and self-hosted models work too. OpenAI-compatible base URLs usually need `/v1`; for Anthropic Messages it’s optional.
- Requests to DeepSeek switch off its thinking mode, which is on by default. Input is capped at 20,000 characters.

<p align="center">
  <img src="docs/screenshots/en/settings.png" width="640" alt="The General page of Daycatch Settings: launch at login, language, accent color, and the four global shortcuts">
</p>

---

## QQ alerts

Optional. You need a server that runs [AstrBot](https://github.com/AstrBotDevs/AstrBot) and accepts SSH logins with a key.

1. In the AstrBot dashboard, add an official QQ bot.
2. With the account you use for SSH, create `data/daycatch` in AstrBot’s data folder, copy [`server/astrbot_plugin_daycatch`](server/astrbot_plugin_daycatch) into `data/plugins`, and restart AstrBot.
3. Send “绑定提醒” to the bot in QQ. Alerts then go to that chat only, and nobody else can take it over. To switch to another chat, delete `data/daycatch/state.json` and restart AstrBot.
4. In **Settings → QQ alerts**, enter `host:folder`, for example `myserver:astrbot/data/daycatch`, press Return, and click **Test**.

When an alert is due, the bot sends the title and the time:

```text
Q4 review
Thu, Dec 24 · 3:00 PM – 4:30 PM
```

Everything with an alert in Calendar and Reminders over the next 30 days is sent, except subscribed calendars and birthdays. Daycatch syncs with the system’s `ssh` usually a few seconds after your calendar changes, five minutes at the latest. When nothing changes, it checks the server every half hour, and a card in the corner tells you if something has been wrong for 10 minutes.

- Changes you make on your phone can’t sync while the Mac sleeps or Daycatch isn’t running, so QQ sends the alerts as they were.
- Alerts missed by more than 15 minutes because the server was down aren’t sent later.
- To stop, clear the server field and press Return. The alerts on the server are removed too.

---

## Permissions

| Permission | Used for | Requested when |
|---|---|---|
| Accessibility | Reading the selected text, simulating `⌘C` as a fallback, and reliably capturing `⌥Space` on macOS 15 | First `⌥Space` |
| Screen Recording | Screenshot capture | First `⌥⇧S` |
| Microphone | Voice input | First `⌃⌥V` |
| Calendars / Reminders (full access) | Agenda panel, writing items, and deleting them on undo | First menu bar click, or the first **Add** |

There is no Developer ID certificate. `make build` signs ad-hoc and pins the signing identity to the bundle ID, so **already-granted permissions survive rebuilds**. The trade-off: macOS would also accept another local app that signs itself with the same bundle ID.

---

## Privacy

| Question | Answer |
|---|---|
| What leaves this Mac? | The text sent for extraction: what you typed, the transcript of what you said, or the text found in a screenshot. It goes only to the AI provider you configure, using your key. There is no Daycatch server and no telemetry. |
| What about screenshots and audio? | They are processed on-device and never uploaded. Screenshots are deleted right after recognition, and audio is never written to disk. |
| When I ask about my schedule, is my calendar sent to the AI? | No. Only the question is sent; what’s in your calendars and reminders stays on this Mac. |
| What do QQ alerts sync? | Only if you set them up: the titles and times of alerts for the next 30 days go to your own server and reach you through QQ. Locations and notes are never sent. |
| Where is the API key stored? | Not in the Keychain (Keychain prompts would reappear whenever the signature changes). It lives in `~/Library/Application Support/com.subaru486desuwa.daycatch/credentials.json` with mode `0600`, readable only by your user account. |
| When does Daycatch change my calendar? | In four cases only: you confirm an add, you click undo, you check off a todo in Daycatch and it is marked complete, or a todo is completed and Daycatch removes the early alert it wrote for it. |

---

## How it works

```mermaid
flowchart LR
  subgraph Mac["Your Mac"]
    In["Voice · selection · screenshot · paste"]
    Local["On-device recognition<br/>speech to text · Vision OCR"]
    Review["Review panel<br/>check · edit · inference markers"]
    Store[("Calendar / Reminders<br/>EventKit")]
  end
  AI["Your AI provider"]
  Server["Your own server<br/>AstrBot plugin (optional)"]
  QQ["QQ"]
  In --> Local
  Local -->|"text only"| AI
  AI -->|"items, or the range to look up"| Review
  Review -->|"↩ write, with undo"| Store
  Store -.->|"ssh: alert titles and times"| Server
  Server -.->|"sends on time"| QQ
```

The model only turns text into structured items, or works out which period you are asking about. Alert times are computed on this Mac from the kind of item, and questions about your own schedule are answered by a lookup on this Mac. QQ alerts take a separate path: Daycatch syncs the upcoming alerts from Calendar and Reminders to your server, which is why they still arrive while the Mac sleeps.

---

## FAQ

<details>
<summary><b>Why is there no installer? Why build it myself?</b></summary>

There is no Developer ID certificate, so the app is signed ad-hoc and not notarized: build it on the Mac you’ll use it on. Command Line Tools are enough; Xcode isn’t needed.
</details>

<details>
<summary><b>Do I have to grant permissions again after rebuilding?</b></summary>

No. `make build` pins the signing identity to the bundle ID, so permissions you already granted survive rebuilds.
</details>

<details>
<summary><b>The Accessibility switch is on, but Daycatch still says it has no access. Why?</b></summary>

In **System Settings → Privacy & Security → Accessibility**, remove Daycatch with “−” and add it again.
</details>

<details>
<summary><b>Why does the menu bar icon flicker now and then?</b></summary>

macOS only takes back the memory a window used once the app quits. So after a minute of not being used, Daycatch replaces itself with a freshly started copy. The icon flickers once, and text you have already added is cleared from the input box. Unfinished text is kept, and Daycatch waits until you’re done with it.
</details>

<details>
<summary><b>Why is a todo’s early alert an event with the same name in Calendar?</b></summary>

macOS won’t show a reminder’s second alert while its first one is still in Notification Center, so the early alert comes from an event with the same name in Calendar. If you check the todo off early, Daycatch removes that event 10 seconds later, or the next time it opens if it wasn’t running. Unchecking the todo after that doesn’t bring the event back, and moving the todo’s date or deleting it in Reminders doesn’t change the event.
</details>

<details>
<summary><b>QQ isn’t getting my alerts. What now?</b></summary>

Open **Settings → QQ alerts** and read the status line; it names the cause: the plugin isn’t running on the server, nobody has sent “绑定提醒” to the bot yet, or the sync failed. Alerts missed by more than 15 minutes while the server was down aren’t sent later.
</details>

---

## Known limitations

- macOS only; no iOS companion.
- Voice input understands Mandarin only. English terms mixed into a sentence can come out wrong, so check the title before adding.
- No recurring items.
- One API key per provider, stored locally in a plain file (see [Privacy](#privacy)).
- Not notarized, signed ad-hoc, and no built-in auto-updater.

---

## Development

```sh
make build      # compile build/Daycatch.app
make test       # unit tests, no network, no app launch
make run        # build, then launch
```

`scripts/test.sh` compiles the pure-logic sources (`Model`, `AI`, `Localization`, `AgendaQuery`, `QQAlert`, `Shortcut`, `CredentialStore`, `SpeechAudioConverter`) together with the tests and a small stand-in for XCTest, which Command Line Tools don’t include. Tests never launch the menu bar agent. AI calls are faked at the HTTP layer, so the suite runs offline. It finishes by running the tests for the plugin in `server/`.

<details>
<summary><b>Project structure</b></summary>

```
Daycatch/
  App/          Entry point, AppController (wires the flows), floating panels, menu bar item
  Agenda/       Agenda read model, two-column state, checking off todos, on-device lookup for questions
  UI/           Recognition panel ①②③, agenda panel, toast, settings, shared buttons and colors
  AI/           Requests for both API formats, prompts, ExtractionService
  Model/        Item model, AI JSON parsing, date parsing, alert planning, display formatting
  Recognition/  Selection reader (AX + ⌘C fallback), screenshot + Vision OCR, microphone + on-device speech, permissions
  Calendar/     EventKit writes and undo
  QQ/           Syncs upcoming alerts to your own server
  Settings/     UserDefaults settings, API key file store
  Hotkeys/      Global hotkeys (Carbon + CGEventTap)
DaycatchTests/  Unit tests (fake AI responses and HTTP)
Spikes/         Minimal probes for system APIs
docs/           README screenshots
scripts/        Test runner that works without Xcode
server/         AstrBot plugin that sends alerts to QQ on time, and its tests
```
</details>

Issues and pull requests are welcome. For anything larger than a bug fix, please open an issue first so we can agree on the direction. Before sending a PR, run `make test` and `make build`.

---

## License and credits

- **License:** Upstream work © luckyabner remains under the original [MIT license](LICENSE). Original contributions by Subaru486desuwa are additionally offered under [MITNC-1.0](LICENSE-MITNC). Permissions already granted under MIT remain in effect. Retain the upstream copyright and MIT notice and observe the applicable terms for the original contributions; see [license scope](LICENSE-SCOPE.md).
- **Provenance:** Daycatch was originally created by [luckyabner](https://github.com/luckyabner/daycatch). This project retains the original copyright notice, license, and the [design materials](daycatch-design-handoff/DESIGN_SPEC.md) kept with the repository, and maintains the refactored code in its own history. The original project and its [50-second demo video](https://github.com/user-attachments/assets/c9202b5c-1678-42ad-8aa1-f1fb4d82ce3e) show the first version of the product. Thanks to the original author.
- **Bug reports:** [GitHub Issues](https://github.com/Subaru486desuwa/daycatch/issues). Include your macOS version and the AI provider you use; never paste an API key or real calendar entries.
- **Screenshots:** the interface pictures in this README are rendered from the app’s own interface code with demo data. The dates count forward from the day they were rendered, and none of it is a real schedule.
