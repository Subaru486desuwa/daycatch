# Daycatch

**English** · [简体中文](README.zh-CN.md)

**A macOS menu bar app that turns what you say, and the messages you get, into calendar events and reminders.**

> An independently maintained refactor built on the original author’s project. It reorganizes the agenda, alert planning, and interface flows; adds voice input and optional QQ alerts; sends two alerts per item; uses `deepseek-flash` by default; builds without Xcode; and has no built-in auto-updater. See [Credits and provenance](#credits-and-provenance) for the original author and license.

Say what’s coming up, select a message, capture a screenshot, or paste a chat log. Daycatch pulls out the dates, times, places, and tasks with the AI model you choose, shows you what it found, and writes only what you confirm into **Calendar** and **Reminders**.

No more copying “Thursday 3pm, Q4 review, Room 302” out of Slack or iMessage and into two different apps. Nothing is written until you confirm it, and anything written can be undone with one click.

## Why another one

- **Four ways in, one review screen.** Your voice (`⌃⌥V`), selected text (`⌥Space`), a screenshot (`⌥⇧S`), or a pasted message (`⌥⇧Space`).
- **You can just ask.** “What do I still need to do this week?” lists your own events and todos; any other question gets a short answer from the AI.
- **You stay in control.** Every item can be unchecked or edited inline before it is written. Fields the model guessed (rather than read from the text) are clearly marked.
- **One shortcut to write, one click to undo.** `↩` adds the checked items; the toast that follows has an **Undo** button that deletes exactly what was just created.
- **Two alerts per item.** One ahead of time — 15 minutes for a meeting, 1 hour for an outing, 3 hours for a flight, 1 day for a deadline — and one when it’s due. Say “remind me half an hour before” and that wins.
- **Audio and screenshots never leave your Mac.** Speech recognition and OCR run locally — only the recognized text is sent to your AI provider.
- **Bring your own model.** Claude, OpenAI, DeepSeek, Qwen, or any endpoint compatible with OpenAI or Anthropic Messages, with your own API key.

## Features

| | |
|---|---|
| **Agenda panel** | Click the menu bar icon to see upcoming events and open reminders side by side, sorted by time. Click the circle next to a todo to mark it complete; click again within 3 seconds to take it back. |
| **Voice input** | `⌃⌥V` to start talking, `⌃⌥V` again to stop and extract. Speech is transcribed on this Mac and audio is never saved. |
| **Alerts** | The model only decides what kind of item it is; the minutes come from a table you can edit in **Settings → Default destinations**. The early alert moves closer when there isn’t enough time left. Items without a time alert at 9:00 that day, or at 18:00 if 9:00 has passed; events and deadlines also alert at 9:00 the day before. Todos you just do at a set time, like taking medicine, alert once. The system delivers the alerts, so they fire even when Daycatch isn’t running. |
| **QQ alerts** | Optional. The same alerts also go to your QQ, even while the Mac sleeps. Needs a server of your own; see “QQ alerts” below. |
| **Selection capture** | `⌥Space` reads the current selection via the Accessibility API, falling back to a simulated `⌘C` when that fails. With nothing selected, it opens the input box. |
| **Screenshot capture** | `⌥⇧S` lets you drag a region, runs local Vision OCR, and extracts from the recognized text. |
| **Manual input** | `⌥⇧Space` or the panel's input button. Paste anything, then `⌘↩` to extract. |
| **Questions** | Type or say a question in the input panel. When it’s about your own schedule, the AI only works out which dates and words to look for, and Daycatch looks them up on this Mac; it can find only todos that aren’t done yet. The AI answers anything else directly, without internet access and without remembering the previous question. Selected text and screenshots are only searched for plans, never treated as questions. |
| **Inline editing** | `⌘E` edits a result in place — type, title, time, location, notes, and alert. |
| **Inference markers** | Missing end times, vague "afternoon", guessed locations — all flagged, so a guess never looks like a fact. |
| **Undo** | The post-write toast deletes the calendar events and reminders it just created. |
| **Two interface languages** | 简体中文 or English, switchable in **Settings → General → Language**. Follows the system language by default, and the AI prompt follows the interface language too. |

<p align="center">
  <img src="docs/screenshots/en/selection.png" width="300" alt="Results panel after extracting selected text">
  <img src="docs/screenshots/en/screenshot.png" width="300" alt="Results panel after extracting a screenshot">
  <img src="docs/screenshots/en/manual.png" width="300" alt="Manual input panel extracting a pasted message">
</p>

## Requirements

- macOS 26 or later (on-device speech recognition needs it)
- Command Line Tools — `xcode-select --install`. Xcode isn’t needed.
- An API key for one of the supported AI providers

## Install

There are no prebuilt installers in this repository. Build it from source (see below), then copy `build/Daycatch.app` into `/Applications`. This independently maintained version has its own Bundle ID and configuration directory.

## Build and run

Run these in the project folder:

```sh
make build      # compile build/Daycatch.app
make test       # run unit tests (offline, no app launch)
make run        # build, then launch — a calendar icon appears in the menu bar
```

On first launch, open **Settings → AI service**, paste your API key (DeepSeek is the default provider), and use the **Test** button to verify the connection.

> **Launch it with `make run` or `open build/Daycatch.app`.** Running `Contents/MacOS/Daycatch` from a terminal makes macOS attribute permissions to your terminal instead of the app.

## Usage

| Entry point | Default shortcut | What it does |
|---|---|---|
| Agenda panel | Click the menu bar icon | Events on the left, todos on the right, filling the panel from nearest to farthest. A column is hidden when it is empty. Extract and Settings live in the top-right. |
| Voice input | `⌃⌥V` | Press and talk, press again to extract. The panel stays open while you click around in other windows; `esc` stops without extracting and keeps the text. It also stops by itself after 5 minutes, without extracting. |
| Selection capture | `⌥Space` | Reads the selected text; results appear in a floating panel next to the cursor. With nothing selected, it opens the input box; press again to close it. |
| Screenshot capture | `⌥⇧S` | Drag a region, OCR locally with Vision, then extract. The image is never uploaded. |
| Manual input | `⌥⇧Space` / panel button | Paste text or type a question, then press `⌘↩`. |

In the results panel: `↩` adds the checked items, `⌘E` edits a row inline, `esc` closes. Right-click the menu bar icon for Settings or Quit. Shortcuts and accent color are configurable in Settings.

**Launch at login**: the first time you open Daycatch from Applications, it sets itself to start when you log in. If you don’t want that, turn it off at the top of **Settings → General**; it won’t turn itself back on.

## Supported AI providers

| Provider | Default endpoint | Default model |
|---|---|---|
| Claude (Anthropic) | `https://api.anthropic.com` | `claude-opus-5-5` |
| OpenAI | `https://api.openai.com/v1` | `gpt-5-mini` |
| DeepSeek (default) | `https://api.deepseek.com` | `deepseek-flash` |
| Qwen (Alibaba Cloud) | `https://dashscope.aliyuncs.com/compatible-mode/v1` | `qwen-plus` |
| Custom | any base URL compatible with OpenAI or Anthropic Messages | your choice |

Anthropic uses the native Messages API; every other provider goes through the OpenAI-compatible chat completions API by default. DeepSeek and Custom can switch to Anthropic Messages under **API format**; with a relay, pick whichever it supports. Base URL and model are both editable, so relays, local proxies, and self-hosted models work too. OpenAI-compatible base URLs usually need `/v1`; for Anthropic Messages it’s optional. Requests to DeepSeek switch off its thinking mode, which is on by default. Input is capped at 20,000 characters.

<p align="center">
  <img src="docs/screenshots/en/settings.png" width="640" alt="Daycatch settings: shortcuts, accent color, AI service, default destinations">
</p>

## QQ alerts

You need a server that runs [AstrBot](https://github.com/AstrBotDevs/AstrBot) and accepts SSH logins with a key.

1. In the AstrBot dashboard, add an official QQ bot.
2. With the account you use for SSH, create `data/daycatch` in AstrBot’s data folder, copy `server/astrbot_plugin_daycatch` into `data/plugins`, and restart AstrBot.
3. Send “绑定提醒” to the bot in QQ. Alerts then go to that chat only, and nobody else can take it over. To switch to another chat, delete `data/daycatch/state.json` and restart AstrBot.
4. In **Settings → QQ alerts**, enter `host:folder`, for example `myserver:astrbot/data/daycatch`, press Return, and click **Test**.

Everything with an alert in Calendar and Reminders over the next 30 days is sent, except subscribed calendars and birthdays. Daycatch syncs with the system’s `ssh` usually a few seconds after your calendar changes, five minutes at the latest. When nothing changes, it checks the server every half hour, and a card in the corner tells you if something has been wrong for 10 minutes.

- Changes you make on your phone can’t sync while the Mac sleeps or Daycatch isn’t running, so QQ sends the alerts as they were.
- Alerts missed by more than 15 minutes because the server was down aren’t sent later.
- To stop, clear the server field and press Return. The alerts on the server are removed too.

## Permissions

| Permission | Used for | Requested when |
|---|---|---|
| Accessibility | Reading the selected text, simulating `⌘C` as a fallback, and reliably capturing `⌥Space` on macOS 15 | First `⌥Space` |
| Screen Recording | Screenshot capture | First `⌥⇧S` |
| Microphone | Voice input | First `⌃⌥V` |
| Calendars / Reminders (full access) | Agenda panel, writing items, and deleting them on undo | First menu bar click, or the first **Add** |

There is no Developer ID certificate. `make build` signs ad-hoc and pins the signing identity to the bundle ID, so **already-granted permissions survive rebuilds**. The trade-off: macOS would also accept another local app that signs itself with the same bundle ID.

## Privacy

- Your text, transcript, or OCR output is sent only to the AI provider you configure, using your key. There is no Daycatch server and no telemetry.
- Only if you set up QQ alerts, the titles and times of alerts for the next 30 days go to your own server and reach you through QQ. Locations and notes are never sent.
- When you ask about your own schedule, only the question is sent. What’s in your calendars and reminders is never sent to the AI.
- Screenshots and audio are processed on-device and never uploaded. Audio is never written to disk.
- The API key is **not** stored in the Keychain (Keychain prompts would reappear whenever the signature changes). It lives in `~/Library/Application Support/com.subaru486desuwa.daycatch/credentials.json` with mode `0600`, readable only by your user account.
- Daycatch changes Calendar and Reminders in four cases only: you confirm an add, you click undo, you check off a todo in Daycatch and it is marked complete, or a todo is completed and Daycatch removes the early alert it wrote for it.

## Project structure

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
docs/           Screenshots
scripts/        Test runner that works without Xcode
server/         AstrBot plugin that sends alerts to QQ on time, and its tests
```

## Development

```sh
make test       # unit tests, no network, no app launch
```

`scripts/test.sh` compiles the pure-logic sources (`Model`, `AI`, `Localization`, `AgendaQuery`, `QQAlert`, `Shortcut`, `CredentialStore`, `SpeechAudioConverter`) together with the tests and a small stand-in for XCTest, which Command Line Tools don’t include. Tests never launch the menu bar agent. AI calls are faked at the HTTP layer, so the suite runs offline.

## Known limitations

- macOS only; no iOS companion.
- One API key per provider, stored locally in a plain file (see Privacy).
- Voice input understands Mandarin only. English terms mixed into a sentence can come out wrong, so check the title before adding.
- macOS won’t show a reminder’s second alert while its first one is still in Notification Center. A todo’s early alert therefore comes from an event with the same name in Calendar. If you check the todo off early, Daycatch removes that event 10 seconds later, or the next time it opens if it wasn’t running. Unchecking the todo after that doesn’t bring the event back. Moving the todo’s date or deleting it in Reminders doesn’t change the event.
- macOS only takes back the memory a window used once the app quits. So after a minute of not being used, Daycatch replaces itself with a freshly started copy. The menu bar icon flickers once, and text you have already added is cleared from the input box. Unfinished text is kept, and Daycatch waits until you’re done with it.
- No recurring items.
- Not notarized and signed ad-hoc, so build it on the Mac you’ll use it on.

## Contributing

Issues and pull requests are welcome. For anything larger than a bug fix, please open an issue first so we can agree on the direction. Before sending a PR, run `make test` and `make build`.

## License

Daycatch is released under the [MIT License](LICENSE). The original work is copyright luckyabner; the refactor and additions are copyright Subaru486desuwa. Keep the copyright and permission notice in the license when redistributing.

## Credits and provenance

Daycatch was originally created by [luckyabner](https://github.com/luckyabner/daycatch). This project retains the original copyright notice, license, and design materials kept with the repository, and maintains the refactored code in its own history. The original project and its [50-second demo video](https://github.com/user-attachments/assets/c9202b5c-1678-42ad-8aa1-f1fb4d82ce3e) show the first version of the product. Thanks to the original author.
