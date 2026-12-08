# Install MCQ Corner 6 with Claude Code

Use these instructions when the user asks you to install or set up this app on their Mac.

## 1. Ask about the keyboard shortcut before building

Ask the user which shortcut they want. Offer **Control + Shift** (the default), **Control + Option + M**, and the option to specify their own. Wait for their choice unless they already gave one. For Control + Shift, explain that it fires when both modifiers are released and needs no third key.

Convert their answer to the documented `MCQ_SHORTCUT` format, such as `control+option+m`. See [supported shortcuts](README.md#choose-a-shortcut). If the app cannot express their preference, explain the supported keys and ask for a compatible binding.

## 2. Check this Mac before installing

- Run `sw_vers -productVersion`, `uname -m`, and `xcrun swiftc --version`. The app requires macOS 14 or later. Build on the target Mac.
- Run `command -v codex`, `codex --version`, and `codex login status` when the CLI is present. If it is missing, use the [official Codex CLI installation guide](https://learn.chatgpt.com/docs/cli). If it is signed out, have the user complete `codex login`. The app uses the account’s existing local sign-in. Never ask for an API key, token, or password in chat.
- The app looks for Codex in common installation locations, including `/opt/homebrew/bin/codex`, `/usr/local/bin/codex`, and `~/.local/bin/codex`. If the user's CLI is installed only in a custom Terminal PATH, explain the discrepancy and help them use a supported location or adapt `installedCLI()` to the known executable path.

## 3. Build with the user’s choice

From the repository root, run the test script and the build command. Substitute the user’s chosen binding and keep it as one shell argument.

```sh
./scripts/test.sh
MCQ_SHORTCUT='control+shift' ./scripts/build.sh
codesign --verify --strict 'dist/MCQ Corner 6.app'
```

The script prints the resolved shortcut and app path. If `dist` already contains an app, build in a fresh directory by passing an output directory as the first argument. Quit any running copy before installing a replacement. Keep the app in the location that the user plans to launch from, such as Applications or their personal Applications folder. For a replacement or install outside your writable area, use the host’s approval mechanism or have the user move the app in Finder. Verify the installed copy and launch it by its exact path.

## 4. Walk through macOS permissions

Open the installed app’s setup window. Ask the user to enable the installed copy under **System Settings → Privacy & Security → Input Monitoring** and **Screen & System Audio Recording**. Use the setup window’s two settings buttons. If an entry is missing, the user can add the installed app with **+**. Quit and reopen the app when prompted.

If macOS blocks opening or capturing, report the precise alert in your handoff. Use normal macOS permission and launch controls. Keep the user in control of their privacy grants.

## 5. Verify in separate steps

1. Click **Test Shortcut**. Have the user press the chosen shortcut with another app in front. Confirm the setup window reports that the shortcut was detected. This test sends nothing to Codex.
2. Click **Test Codex**. The built-in sample should return **C**. It isolates Codex sign-in, model access, and connectivity from screen recording.
3. With the user’s permission, use a practice question with all four choices visible and no unrelated sensitive content on the display. Confirm **Read Screen** works, then confirm the chosen shortcut captures and answers the question. If two captures are in flight, verify an older answer stays off the overlay after a newer question is captured.
4. Report the app path, chosen shortcut, completed checks, and any permission or live test still pending. If you only ran the automated checks, say so. Use **Open Screenshot…** if the user chooses to provide a screenshot while troubleshooting screen capture.
