# Mac Break Reminder

A lightweight macOS break reminder that forces to walk and tracks a local work session from keyboard and mouse activity.

## Features

- Menu bar timer with session target and global activity views.
- Walk reminder after a configurable active-session target.
- Full-screen walking timer that pauses when new keyboard or mouse activity is detected.
- Desk-absence detection that excludes time away from global activity and preserves any reminder already due until you return.
- All timing values, visible texts and alert colors are configurable in `timing.conf`.

## Quick install

Open Terminal, paste this line and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/Sebgrem/MacBreakReminder/main/get.zsh | zsh
```

It downloads the latest release, ready to run on Apple Silicon and Intel Macs with macOS 13 or later, without developer tools. Run the same line again to update; your settings are kept. On the first reminder, macOS asks for microphone and speech recognition access, used only for dictation.

## Install or update from source

Run `./install.zsh` from the repository as your regular macOS user. Install Apple's Command Line Tools first if needed with `xcode-select --install`.

Run the same command after updating the repository. It builds for the current Mac, retains your existing `timing.conf`, and installs or reloads both per-user LaunchAgents. If you have an Apple Development signing identity, the installer remembers the one used for the alert so future builds can retain macOS dictation permissions. Set `WALK_SIGNING_IDENTITY` to choose another identity. Run `./install.zsh --check` to build and validate the installer files without touching the installed application.

A fresh install uses the repository defaults: 15 minutes before a reminder becomes eligible, 10 seconds of inactivity before it appears, and a 30-second break. Existing installations keep their own values.

Local breaks work without ChatGPT. Personalized suggestions require the ChatGPT desktop app in `/Applications` and Codex signed in with ChatGPT.

### Publish a release

Run `./build-release.zsh` to build `dist/MacBreak.tar.gz` with universal binaries, then attach that file to a new GitHub release named after `WalkVersion.current` (for example `gh release create v1.6 dist/MacBreak.tar.gz`). The quick install always takes the latest release.

## Configuration

Edit `timing.conf` directly, or use the menu bar item:

1. Right-click the timer.
2. Choose **Edit timings…**.
3. Hover a row to read its description.
4. Save the values in seconds, or choose **Restore Default Timings** to reset durations and keep your texts and activity counters. **Reset all…** in the menu resets activity counters.

Key settings include:

- `ACTIVE_TARGET_SECONDS`: elapsed session time before a walk reminder is eligible.
- `NATURAL_PAUSE_SECONDS`: inactivity needed before showing an eligible reminder.
- `WALK_DURATION_SECONDS`: required walking countdown.
- `WALK_RESUME_IDLE_SECONDS`: inactivity needed to clear **Please walk** and resume the countdown.
- `DESK_ABSENCE_SECONDS`: inactivity treated as time away from the desk.

Text values support placeholders such as `{seconds}`, `{duration}` and `{percent}`. Colors accept macOS names listed in
the configuration file or quoted `#RRGGBB` and `#RRGGBBAA` values. Inline `#` comments remain supported outside quoted
values, and saving from **Edit timings…** preserves every customized text, color and comment.

Android Studio can run **MacBreakReminder - Build & Relaunch** from the Run configurations. It compiles the Swift alert
and status binaries, then restarts both macOS LaunchAgents.

## Controls

- Left-click the menu bar timer to switch between remaining time and global activity; right-click it for session, activity and global details.
- Right-click it to edit timings, suspend/resume or restart the break timer while keeping activity statistics, or reset everything.
- Choose **Quit Mac Break** from the right-click menu to close Mac Break and stop reminders. Double-click **Mac Break** on the Desktop to start it again.
- Check **Tai Chi video pop-up only** in the right-click menu to replace the exercise, countdown, dictation and desk-absence screens with a small pop-up asking you to watch the Tai Chi video. **OK** starts the next session period; it does not count as a completed exercise. The cross or **Esc** brings the pop-up back one minute later; **Esc** works from any app while the pop-up is visible. Uncheck it to restore the usual breaks. Change its message under **Edit texts…** > **Tai Chi pop-up**. The choice is stored as `TAICHI_POPUP` in `timing.conf`.
- The initial **Take a walk** reminder automatically closes and returns after its configured retry delay if unanswered.
- The installed version appears in the bottom-right corner of the reminder window.
- Use **Skip** or close the reminder to restart the configured session period before the next reminder. This is allowed up to three times after a completed exercise, and only while less than 30 minutes have elapsed since that exercise. A completed exercise resets the allowance. On a fresh installation, the 30-minute period starts when Walk first runs.
- **Reset all…** also resets the skip count; restarting the break timer preserves it. The time since the last completed exercise is preserved in both cases.

## Privacy

The timer uses aggregate keyboard and mouse idle time. Preset options in the break reminder are handled locally. With a typed description, **OK** sends it, along with the requested break duration, through the installed Codex client signed in with ChatGPT. A description dictated using Walk is also sent after roughly three seconds without a new transcription. A standalone “OK” or “go” starts a local break. Unclear or unrelated descriptions leave the timer stopped. Requests use your Codex allowance and the client runs in ephemeral mode.

## Random mini-breaks

Each reminder randomly selects one short activity from `ALERT_ACTIVITY_CHOICES` in `timing.conf` (separated by `|`). English appears above French, separated by a literal \n in each choice. The same activity remains visible during the countdown. The default 24 bilingual combinations pair a few squats, wall push-ups or gentle mobility movements with walking for the remaining countdown time. Each whole combination is intended to fit roughly 30 seconds at your own pace. Text templates can use `{activity}` and `{seconds}`. The countdown still pauses on keyboard or mouse activity.

Click a preset or say its letter to start its break immediately. Walk ranks presets by successful descriptions and repeat selections. The history stays in the local application support folder. You can also enter a new description in the reminder. Use **OK** to submit typed text or start a local break with an empty field. Use **⌘D** to start dictation manually. When a suggestion is ready, the timer starts automatically and shows the exercise in English and French throughout the countdown.

Automatic dictation uses Apple Speech and requests macOS microphone and speech recognition permissions on first use. Audio is processed on the Mac when supported by Apple for the selected language, and may otherwise be processed by Apple. Only the resulting text is sent to ChatGPT when a personalized break is requested.
