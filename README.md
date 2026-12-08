# MCQ Corner 6

A macOS menu-bar app for multiple-choice practice. It takes one screenshot of the display under your pointer and asks the installed OpenAI Codex CLI for an answer. The app displays a black 6-point letter in the bottom-right corner and shows errors and the last result in the **MCQ** menu.

## Install with Claude Code

Open Claude Code on the Mac where you want to install the app and paste this message.

> Install MCQ Corner 6 from https://github.com/armaanarya/mcq-corner-6. Read CLAUDE.md before building. Ask me which keyboard shortcut I want, then build and help me install and test that configuration.

[Claude installation guide](CLAUDE.md)

## Requirements

- macOS 14 or later. The build targets the architecture of the Mac running the build script.
- Xcode Command Line Tools or full Xcode with a usable Swift toolchain. Check with `xcrun swiftc --version`. Install the tools with `xcode-select --install` if needed.
- An installed [OpenAI Codex CLI](https://learn.chatgpt.com/docs/cli) and a signed-in Codex account with access to GPT-6.2 Sol. Check with `codex --version` and `codex login status`. Use `codex login` if needed.

## Build and run

```sh
git clone https://github.com/armaanarya/mcq-corner-6.git
cd mcq-corner-6
MCQ_SHORTCUT='control+shift' ./scripts/build.sh
open 'dist/MCQ Corner 6.app'
```

You can drag the built app to Applications before first opening it if you want to keep it there. The build script signs the app locally, and the app is not notarized. The script requires a fresh output directory if an app with the same name is already present. Pass that directory as its first argument.

### Choose a shortcut

| Setting | Example |
| --- | --- |
| Modifier-only shortcut | `control+shift` or `control+option` |
| Modifiers followed by a key | `control+option+m` or `control+shift+f8` |

Use `control`, `shift`, `option`, and `command` for modifiers. The optional final key can be a letter A–Z, a digit 0–9, Space, or F1–F12. Letter and digit keys use their physical US keyboard positions. Modifier-only combinations trigger after all selected modifiers are released. A shortcut with a final key triggers once on that keypress. Pick a combination your other apps can share because MCQ Corner observes the shortcut passively.

For example, to build a separate copy for testing a new shortcut:

```sh
MCQ_SHORTCUT='control+option+m' ./scripts/build.sh "$(mktemp -d)"
```

## First run

1. Open the copy you plan to keep. Use **Input Monitoring** in the setup window, and allow **MCQ Corner 6** in System Settings when prompted.
2. Use **Screen Recording** and grant access in **Privacy & Security → Screen & System Audio Recording**. Use the **+** button to add the installed app if it is missing.
3. Quit and reopen the app if macOS requests a restart of the app. Use **Test Shortcut**, then press the shortcut. The test confirms detection without capturing the screen.
4. Use **Test Codex**. It sends a built-in sample image whose answer is **C**.
5. Open a practice question, position the pointer on its display, and use your shortcut. Try **MCQ → Read Screen** to test capture separately, or **MCQ → Open Screenshot…** to use an image you select.

## Data and behavior

The shortcut reads modifier state and the events needed to recognize the selected binding. It does not retain keystroke history or record typed text. A read sends the captured display image to Codex using your local sign-in. Test Shortcut sends nothing, and Test Codex sends only its built-in image. Captures awaiting an earlier result are held in memory. The Codex subprocess uses a temporary image file that the app removes when the request finishes.

Every Codex request selects `gpt-6.2-sol` with medium reasoning. The newest capture owns the overlay. A previous answer can finish while a newer question is pending without reappearing on screen.

## Source and checks

- `Sources/CornerApp.swift` contains the menu, setup window, and overlay.
- `Sources/Shortcut.swift` and `Sources/ShortcutBinding.swift` implement shortcut recognition and configuration.
- `Sources/ScreenImage.swift`, `Sources/ScanQueue.swift`, and `Sources/CodexSolver.swift` handle screenshots, request order, and the Codex subprocess.
- `scripts/build.sh` builds and locally signs the bundle. `scripts/test.sh` checks that the supported bindings parse and that modifier gestures recognize and reject the expected events.

macOS permission references

- [Input Monitoring](https://support.apple.com/en-asia/guide/mac-help/mchl4cedafb6/27/mac/27)
- [Screen & System Audio Recording](https://support.apple.com/guide/mac-help/control-access-screen-system-audio-recording-mchld6aa7d23/mac)
