# Omarchy Timer

A stopwatch and countdown timer for the [Omarchy](https://omarchy.org) shell bar.

- **On the bar:** while something is counting, the bar shows the time next to the icon: counting up for the stopwatch, counting down for the timer. When idle, the icon stays hidden and appears together with Omarchy's indicators (screen recording, do not disturb, and so on) when you hover over them. If the indicators aren't on the bar, the icon stays visible (dimmed) instead.
- **Click the icon** to open a small card where you set things up:
  - **Stopwatch:** start, pause and resume, lap (with split and total times), and reset.
  - **Timer:** set hours, minutes and seconds with the arrows or the scroll wheel, or pick a preset (1, 5, 10, 15, 25, 30, 45 minutes, or 1 hour). Then start, pause and resume, add a minute (+1 min), and reset. A progress bar shows how much time is left.
  - **When time is up:** a desktop notification, an optional chime, and a red icon on the bar until you dismiss it or restart.
- **Mouse shortcuts on the bar icon:** left click opens the card, right click pauses or resumes, middle click resets.
- Running timers survive shell reloads and stay in sync across monitors.

## Install

```bash
omarchy plugin add https://github.com/Orinax/omarchy-timer.git --enable
omarchy bar move orinax.timer --section centerBegin --before omarchy.indicators
```

The second command puts the icon just left of Omarchy's indicators (screen recording, do not disturb, and so on) in the center of the bar.

To pick up new versions later, run `omarchy plugin update orinax.timer`.

To set "Always Show" (show the icon even when idle), use `omarchy bar set orinax.timer alwaysShow true --json`.

## Keybindings

The widget answers shell commands, so you can bind keys to them in `~/.config/hypr/bindings.conf`:

```
bindd = SUPER ALT, T, Toggle timer, exec, omarchy-shell -q orinax.timer toggle
bindd = SUPER ALT SHIFT, T, Reset timer, exec, omarchy-shell -q orinax.timer reset
```

| Command | What it does |
|---|---|
| `omarchy-shell -q orinax.timer toggle` | Start, pause or resume (dismisses a finished countdown) |
| `omarchy-shell -q orinax.timer reset` | Reset |
| `omarchy-shell -q orinax.timer lap` | Record a stopwatch lap |
| `omarchy-shell -q orinax.timer stopwatch` | Start a new stopwatch |
| `omarchy-shell -q orinax.timer timer 25` | Start a new 25-minute countdown |

## Files

| File | Purpose |
|---|---|
| `manifest.json` | Plugin manifest |
| `BarWidget.qml` | Bar icon, hover reveal, and the pop-out card |
| `TimerModel.js` | Time math and formatting, with no QML dependencies |
| `i18n/en.json` | Strings. Add `<lang>.json` files to translate. |
| `tests/` | `node --test tests/` |

State is saved to `~/.local/state/omarchy/orinax.timer.json`. The chime is `alarm-clock-elapsed.oga` from the freedesktop sound theme, played with `pw-play` (falling back to `paplay`).

## Developing

Clone the repo anywhere, then link it into the plugins folder:

```bash
ln -s "$PWD" ~/.config/omarchy/plugins/orinax.timer
omarchy plugin enable orinax.timer --section centerBegin --before omarchy.indicators
omarchy plugin validate "$PWD"          # validate the real folder, not the link
omarchy agent look plugin "$PWD" --set ownHoverHeld=true
```

The shell notices saved changes, but it can keep running the code it compiled first. Run `omarchy-restart-shell` to be sure the bar is using your latest edits.

## License

MIT
