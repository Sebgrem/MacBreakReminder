# Mac Break Reminder

A lightweight macOS break reminder that forces to walk and tracks a local work session from keyboard and mouse activity.

## Features

- Menu bar timer with session target and global activity views.
- Walk reminder after a configurable active-session target.
- Full-screen walking timer that pauses when new keyboard or mouse activity is detected.
- Desk-absence detection that resets the local session and excludes time away from global activity.
- All timing values, visible texts and alert colors are configurable in `timing.conf`.

## Configuration

Edit `timing.conf` directly, or use the menu bar item:

1. Right-click the timer.
2. Choose **Edit timings…**.
3. Hover a row to read its description.
4. Save the values in seconds.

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
- The initial **Take a walk** reminder automatically closes and returns after its configured retry delay if unanswered.

## Privacy

The reminder only reads aggregate keyboard/mouse idle time from macOS. It does not record keystrokes, mouse events or personal data.
