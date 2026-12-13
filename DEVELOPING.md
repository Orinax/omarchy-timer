# Developing

## Two copies of the plugin

| Copy | Where | What it's for |
|---|---|---|
| Working copy | `~/Projects/omarchy_timer` | Where changes are made, committed, and pushed from |
| Installed copy | `~/.config/omarchy/plugins/orinax.timer` | A clone from GitHub made by `omarchy plugin add`. **This is what the bar runs.** |

Pushing to GitHub does **not** update the installed copy. Nothing updates automatically.

## Making a change (normal routine)

1. Edit and commit in `~/Projects/omarchy_timer`.
2. Push: `git push`
3. Pull the change into the installed copy and restart the shell:

   ```bash
   omarchy plugin update orinax.timer
   omarchy-restart-shell
   ```

The restart matters: the shell notices changed files but can keep running the code it compiled first.

This is the same way anyone else who installed the plugin gets updates, so it also checks that updates work.

## Optional: live editing without pushing

For a bigger change where pushing after every edit gets tedious, make the bar run the working copy directly:

```bash
omarchy plugin remove orinax.timer
ln -s ~/Projects/omarchy_timer ~/.config/omarchy/plugins/orinax.timer
omarchy plugin enable orinax.timer --section centerBegin --before omarchy.indicators
omarchy-restart-shell     # after each edit
```

To go back to the GitHub-installed copy:

```bash
rm ~/.config/omarchy/plugins/orinax.timer
omarchy plugin add https://github.com/Orinax/omarchy-timer.git --enable
omarchy bar move orinax.timer --section centerBegin --before omarchy.indicators
```

## Checks

```bash
node --test tests/                                   # time math and formatting
omarchy plugin validate ~/Projects/omarchy_timer      # manifest check (use the real folder, not a link)
omarchy agent look plugin ~/Projects/omarchy_timer --set ownHoverHeld=true   # screenshot of the bar icon
```

## Things to know

- Plugins can only look up their own widgets through the bar API. The timer finds Omarchy's indicators by walking its bar's item tree, so an Omarchy update that changes the bar layout could break the shared hover reveal. If that happens, the icon falls back to always showing (dimmed).
- Plugin `console.log` output doesn't show up in `qs log`.
- Running state is saved in `~/.local/state/omarchy/orinax.timer.json`.
