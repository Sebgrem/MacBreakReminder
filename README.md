# Mac Break Reminder

A lightweight macOS break reminder that forces to walk and tracks a local work session from keyboard and mouse activity.

## Features

- Menu bar timer with session target and global activity views.
- Walk reminder after a configurable active-session target.
- Full-screen walking timer that pauses when new keyboard or mouse activity is detected.
- Desk-absence detection that resets the local session and excludes time away from global activity.
- All timing values are configurable in `timing.conf`.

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

## Controls

- Left-click the menu bar timer to switch between `session / target` and `active / global` duration.
- Right-click it for timing, Start, Restart, Stop and Reset all controls.
- The initial **Take a walk** reminder automatically closes and returns after its configured retry delay if unanswered.

## Privacy

The reminder only reads aggregate keyboard/mouse idle time from macOS. It does not record keystrokes, mouse events or personal data.
