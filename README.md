# Eiz Termux Style

A clean, menu-driven theme & shell customizer for Termux.
Updated take on the classic Termux-OS idea — backup-first and fully removable.

## Features

- **Zsh theme** — clean prompt, history, completion, and
  **history autosuggestions**: start typing a command you used before and
  the rest appears in grey — press Right arrow to accept it. Plugins
  (zsh-autosuggestions + zsh-syntax-highlighting) are cloned from the
  official zsh-users repos into `~/.eiz-style/plugins/`.
  Bash gets the same grey autosuggestions via
  [ble.sh](https://github.com/akinomyoga/ble.sh) (official nightly build,
  installed to `~/.local/share/blesh`), Fish autosuggestion is built in.
- **Fish theme** and **Bash theme**
- **Colour themes** — Default (Gunmetal Neon), Dracula, Nord, Monokai,
  Solarized Dark
- **Cyber Lock** — password gate on new sessions, SHA-256 hash stored
  (never the password), 3 tries then the session closes
- **Username banner** — big ASCII name on every new session (figlet)
- **Extra keys row** — ESC, TAB, CTRL, ALT, arrows, HOME/END/PGUP/PGDN
- **Backup & restore** — every change first backs up your configs to
  `~/.eiz-style-backups/`; restore the latest backup from the menu
- **Remove** — deletes only the Eiz Style blocks; your own config stays

Your existing `.zshrc` / `.bashrc` content is never overwritten — the theme
lives inside a marked block (`# >>> EIZ-STYLE >>>`) that can be removed cleanly.

## Install

```bash
pkg install git -y
git clone https://github.com/Eizworld/eiz-termux-style
cd eiz-termux-style
bash eiz-style.sh
```

Or just copy `eiz-style.sh` to your phone and run:

```bash
bash eiz-style.sh
```

Then pick from the menu and restart Termux.

## Command line

```bash
bash eiz-style.sh --theme dracula
bash eiz-style.sh --banner YOURNAME
bash eiz-style.sh --shell zsh
bash eiz-style.sh --extra-keys
bash eiz-style.sh --restore
bash eiz-style.sh --remove
```

## Notes

- Termux from F-Droid or GitHub releases (not the old Play Store build).
- No root needed.
- Cyber Lock works in Zsh/Bash sessions with an Eiz theme applied.
  Forgot the password? Open a Termux **failsafe** session and delete
  `~/.termux/.eiz-lock`.
- Set `EIZ_NO_INSTALL=1` to skip all package installs (config-only mode).
