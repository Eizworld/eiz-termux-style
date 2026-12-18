#!/data/data/com.termux/files/usr/bin/bash
# Eiz Termux Style v1.0 — clean theme & shell customizer for Termux
# Menu-driven, backup-first, removable. No root needed.
# Usage: bash eiz-style.sh [--help] [--theme NAME] [--banner NAME]
#        [--shell zsh|bash|fish] [--extra-keys] [--restore] [--remove]
set -u

VERSION="1.2"
APP="Eiz Termux Style"
PREFIX_DIR="${PREFIX:-/data/data/com.termux/files/usr}"
TERMUX_DIR="$HOME/.termux"
BACKUP_ROOT="$HOME/.eiz-style-backups"
STATE_DIR="$HOME/.eiz-style"
LOCK_FILE="$TERMUX_DIR/.eiz-lock"
BEGIN_MARK="# >>> EIZ-STYLE >>>"
END_MARK="# <<< EIZ-STYLE <<<"

# ---------- colours ----------
if [ -t 1 ]; then
  C_RESET=$'\033[0m'; C_RED=$'\033[31m'; C_GREEN=$'\033[32m'
  C_YELLOW=$'\033[33m'; C_CYAN=$'\033[36m'; C_BOLD=$'\033[1m'; C_DIM=$'\033[2m'
else
  C_RESET=""; C_RED=""; C_GREEN=""; C_YELLOW=""; C_CYAN=""; C_BOLD=""; C_DIM=""
fi

say()  { printf '%s\n' "$*"; }
ok()   { printf '%s✓%s %s\n' "$C_GREEN" "$C_RESET" "$*"; }
warn() { printf '%s!%s %s\n' "$C_YELLOW" "$C_RESET" "$*"; }
err()  { printf '%s✗%s %s\n' "$C_RED" "$C_RESET" "$*" >&2; }

ask() { # ask "Question" -> returns 0 if yes
  local ans
  printf '%s [y/N] ' "$1"
  read -r ans || return 1
  case "$ans" in y|Y|yes|YES) return 0 ;; *) return 1 ;; esac
}

pause() { printf '\nPress Enter to continue...'; read -r _ || true; }

# ---------- backup / restore ----------
backup_configs() {
  local stamp dir f
  stamp="$(date +%Y%m%d-%H%M%S)-$$"
  dir="$BACKUP_ROOT/$stamp"
  mkdir -p "$dir" "$STATE_DIR"
  for f in ".zshrc" ".bashrc" ".config/fish/config.fish" \
           ".termux/colors.properties" ".termux/termux.properties" ".termux/.eiz-lock"; do
    if [ -f "$HOME/$f" ]; then
      mkdir -p "$dir/$(dirname "$f")"
      cp -p "$HOME/$f" "$dir/$f"
    fi
  done
  printf '%s\n' "$dir" > "$STATE_DIR/last-backup"
  ok "Backup saved: $dir"
}

latest_backup() {
  if [ -f "$STATE_DIR/last-backup" ]; then cat "$STATE_DIR/last-backup"; fi
}

restore_backup() {
  local dir f
  dir="$(latest_backup)"
  if [ -z "${dir:-}" ] || [ ! -d "$dir" ]; then
    err "No backup found."; return 1
  fi
  say "Latest backup: $dir"
  ask "Restore configs from this backup?" || return 0
  (cd "$dir" && find . -type f | while read -r f; do
     mkdir -p "$HOME/$(dirname "$f")"
     cp -p "$dir/$f" "$HOME/$f"
   done)
  reload_termux
  ok "Restored. Restart Termux to see the change."
}

reload_termux() {
  if command -v termux-reload-settings >/dev/null 2>&1; then
    termux-reload-settings >/dev/null 2>&1 || true
  fi
}

# ---------- managed rc block ----------
# Replaces (or adds) our marked block in a shell rc file. Idempotent.
set_rc_block() { # set_rc_block <file> <block-file>
  local file="$1" block="$2" tmp
  mkdir -p "$(dirname "$file")"
  touch "$file"
  tmp="$(mktemp)"
  awk -v b="$BEGIN_MARK" -v e="$END_MARK" '
    $0 == b { skip=1; next }
    $0 == e { skip=0; next }
    !skip { print }
  ' "$file" > "$tmp"
  {
    cat "$tmp"
    printf '%s\n' "$BEGIN_MARK"
    cat "$block"
    printf '%s\n' "$END_MARK"
  } > "$file"
  rm -f "$tmp"
}

remove_rc_block() { # remove_rc_block <file>
  local file="$1" tmp
  [ -f "$file" ] || return 0
  tmp="$(mktemp)"
  awk -v b="$BEGIN_MARK" -v e="$END_MARK" '
    $0 == b { skip=1; next }
    $0 == e { skip=0; next }
    !skip { print }
  ' "$file" > "$tmp" && cat "$tmp" > "$file"
  rm -f "$tmp"
}

install_pkg() { # install_pkg <pkg>...  (skipped with EIZ_NO_INSTALL=1)
  if [ "${EIZ_NO_INSTALL:-0}" = "1" ]; then
    warn "Skipping package install (EIZ_NO_INSTALL=1): $*"
    return 0
  fi
  if command -v pkg >/dev/null 2>&1; then
    pkg install -y "$@"
  elif command -v apt >/dev/null 2>&1; then
    apt install -y "$@"
  else
    err "No pkg/apt found. Install manually: $*"
    return 1
  fi
}

# ---------- shell themes ----------
banner_snippet() {
  cat <<'EOF'
# Username banner (Eiz Termux Style)
if [ -f "$HOME/.eiz-style/banner.txt" ]; then
  printf '\033[36m'; cat "$HOME/.eiz-style/banner.txt"; printf '\033[0m'
fi
EOF
}

lock_snippet() {
  cat <<'EOF'
# Cyber Lock (Eiz Termux Style) — remove ~/.termux/.eiz-lock from another
# session (e.g. Termux failsafe) if you ever forget the password.
if [ -f "$HOME/.termux/.eiz-lock" ] && [ -z "${EIZ_UNLOCKED:-}" ]; then
  _eiz_try=0
  while [ "$_eiz_try" -lt 3 ]; do
    printf '🔒 Password: '
    stty -echo 2>/dev/null; read -r _eiz_pw; stty echo 2>/dev/null; printf '\n'
    _eiz_hash="$(printf '%s' "$_eiz_pw" | sha256sum | cut -d' ' -f1)"
    if [ "$_eiz_hash" = "$(cat "$HOME/.termux/.eiz-lock")" ]; then
      export EIZ_UNLOCKED=1; break
    fi
    _eiz_try=$((_eiz_try+1)); echo "Wrong password ($_eiz_try/3)"
  done
  unset _eiz_pw _eiz_hash _eiz_try
  if [ -z "${EIZ_UNLOCKED:-}" ]; then echo "Locked. Closing session."; exit 1; fi
fi
EOF
}

ensure_zsh_plugins() {
  # History autosuggestions + syntax highlighting, from the official
  # zsh-users repos. Cloned into ~/.eiz-style/plugins (no Oh My Zsh needed).
  if [ "${EIZ_NO_INSTALL:-0}" = "1" ]; then
    warn "Skipping plugin download (EIZ_NO_INSTALL=1)"
    return 0
  fi
  install_pkg git || { warn "git install failed; autosuggestions skipped."; return 0; }
  local name dir
  mkdir -p "$STATE_DIR/plugins"
  for name in zsh-autosuggestions zsh-syntax-highlighting; do
    dir="$STATE_DIR/plugins/$name"
    if [ -d "$dir/.git" ]; then
      git -C "$dir" pull --ff-only >/dev/null 2>&1 || true
      ok "Plugin updated: $name"
    elif git clone --depth 1 "https://github.com/zsh-users/$name" "$dir" >/dev/null 2>&1; then
      ok "Plugin installed: $name"
    else
      warn "Could not download $name (check internet). Theme still works without it."
    fi
  done
}

apply_zsh() {
  backup_configs
  install_pkg zsh || return 1
  ensure_zsh_plugins
  local block; block="$(mktemp)"
  {
    banner_snippet
    lock_snippet
    cat <<'EOF'
# Eiz Zsh theme
export HISTFILE="$HOME/.zsh_history"
export HISTSIZE=5000 SAVEHIST=5000
setopt HIST_IGNORE_DUPS SHARE_HISTORY AUTO_CD
autoload -Uz compinit && compinit -i
zstyle ':completion:*' menu select
PROMPT='%F{cyan}%n@termux%f %F{blue}%~%f %(?.%F{green}.%F{red})❯%f '
RPROMPT='%F{240}%*%f'
alias ll='ls -la' la='ls -A' l='ls -CF'
alias ..='cd ..' ...='cd ../..'
alias cls='clear' update='pkg update && pkg upgrade'
# Autosuggestion: type a command you used before, the rest appears in grey.
# Press Right arrow (or End) to accept it.
ZSH_AUTOSUGGEST_STRATEGY=(history completion)
ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=240'
[ -f "$HOME/.eiz-style/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh" ] && \
  source "$HOME/.eiz-style/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh"
[ -f "$HOME/.eiz-style/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ] && \
  source "$HOME/.eiz-style/plugins/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"
EOF
  } > "$block"
  set_rc_block "$HOME/.zshrc" "$block"
  rm -f "$block"
  ok "Zsh theme written to ~/.zshrc"
  maybe_chsh zsh
}

ensure_blesh() {
  # ble.sh: grey history autosuggestions + syntax highlighting for Bash.
  # Official nightly tarball, installed to ~/.local/share/blesh.
  if [ -f "$HOME/.local/share/blesh/ble.sh" ]; then
    ok "ble.sh already installed"
    return 0
  fi
  if [ "${EIZ_NO_INSTALL:-0}" = "1" ]; then
    warn "Skipping ble.sh download (EIZ_NO_INSTALL=1)"
    return 0
  fi
  install_pkg curl tar xz-utils >/dev/null 2>&1 || true
  local tmp; tmp="$(mktemp -d)"
  if curl -fsL "https://github.com/akinomyoga/ble.sh/releases/download/nightly/ble-nightly.tar.xz" -o "$tmp/ble.tar.xz" \
     && tar -xJf "$tmp/ble.tar.xz" -C "$tmp" \
     && bash "$tmp/ble-nightly/ble.sh" --install "$HOME/.local/share" >/dev/null 2>&1 \
     && [ -f "$HOME/.local/share/blesh/ble.sh" ]; then
    ok "ble.sh installed (Bash autosuggestions)"
  else
    warn "Could not download ble.sh (check internet). Bash theme still works without it."
  fi
  rm -rf "$tmp"
}

apply_bash() {
  backup_configs
  ensure_blesh
  local block; block="$(mktemp)"
  {
    cat <<'EOF'
# ble.sh autosuggestions: load early, attach at the end of this block.
[[ $- == *i* && -f "$HOME/.local/share/blesh/ble.sh" ]] && \
  source "$HOME/.local/share/blesh/ble.sh" --attach=none
EOF
    banner_snippet
    lock_snippet
    cat <<'EOF'
# Eiz Bash theme
export HISTCONTROL=ignoredups:erasedups
export HISTSIZE=5000 HISTFILESIZE=10000
shopt -s histappend autocd cdspell 2>/dev/null
PS1='\[\e[36m\]\u@termux\[\e[0m\] \[\e[34m\]\w\[\e[0m\] \[\e[32m\]❯\[\e[0m\] '
alias ll='ls -la' la='ls -A' l='ls -CF'
alias ..='cd ..' ...='cd ../..'
alias cls='clear' update='pkg update && pkg upgrade'
# Without ble.sh: type the start of an old command, press Up to search.
if [[ $- == *i* && -z "${BLE_VERSION-}" ]]; then
  bind '"\e[A": history-search-backward'
  bind '"\e[B": history-search-forward'
fi
# Grey suggestion from history appears as you type; Right arrow accepts.
[[ ! ${BLE_VERSION-} ]] || ble-attach
EOF
  } > "$block"
  set_rc_block "$HOME/.bashrc" "$block"
  rm -f "$block"
  ok "Bash theme written to ~/.bashrc"
  maybe_chsh bash
}

apply_fish() {
  backup_configs
  install_pkg fish || return 1
  local block; block="$(mktemp)"
  cat > "$block" <<'EOF'
# Eiz Fish theme
# Fish autosuggestion is built in: old commands appear in grey as you
# type, press Right arrow to accept.
set -g fish_autosuggestion_enabled 1
if test -f $HOME/.eiz-style/banner.txt
    set_color cyan; cat $HOME/.eiz-style/banner.txt; set_color normal
end
function fish_prompt
    set_color cyan; echo -n (whoami)"@termux "
    set_color blue; echo -n (prompt_pwd)
    set_color green; echo -n " ❯ "
    set_color normal
end
alias ll 'ls -la'
alias .. 'cd ..'
alias cls 'clear'
EOF
  set_rc_block "$HOME/.config/fish/config.fish" "$block"
  rm -f "$block"
  ok "Fish theme written to ~/.config/fish/config.fish"
  maybe_chsh fish
}

maybe_chsh() {
  local shell_name="$1" shell_path
  shell_path="$PREFIX_DIR/bin/$shell_name"
  if [ "${EIZ_NO_INSTALL:-0}" = "1" ]; then return 0; fi
  if ask "Make $shell_name your default shell?"; then
    if command -v chsh >/dev/null 2>&1; then
      chsh -s "$shell_name" && ok "Default shell: $shell_name (restart Termux)"
    else
      warn "chsh not found. Run manually: chsh -s $shell_name"
    fi
  fi
}

# ---------- colour themes ----------
write_colors() { # write_colors <name>
  mkdir -p "$TERMUX_DIR"
  case "$1" in
    dracula)
      cat > "$TERMUX_DIR/colors.properties" <<'EOF'
background=#282a36
foreground=#f8f8f2
cursor=#f8f8f2
color0=#21222c
color1=#ff5555
color2=#50fa7b
color3=#f1fa8c
color4=#bd93f9
color5=#ff79c6
color6=#8be9fd
color7=#f8f8f2
color8=#6272a4
color9=#ff6e6e
color10=#69ff94
color11=#ffffa5
color12=#d6acff
color13=#ff92df
color14=#a4ffff
color15=#ffffff
EOF
      ;;
    nord)
      cat > "$TERMUX_DIR/colors.properties" <<'EOF'
background=#2e3440
foreground=#d8dee9
cursor=#d8dee9
color0=#3b4252
color1=#bf616a
color2=#a3be8c
color3=#ebcb8b
color4=#81a1c1
color5=#b48ead
color6=#88c0d0
color7=#e5e9f0
color8=#4c566a
color9=#bf616a
color10=#a3be8c
color11=#ebcb8b
color12=#81a1c1
color13=#b48ead
color14=#8fbcbb
color15=#eceff4
EOF
      ;;
    monokai)
      cat > "$TERMUX_DIR/colors.properties" <<'EOF'
background=#272822
foreground=#f8f8f2
cursor=#f8f8f2
color0=#272822
color1=#f92672
color2=#a6e22e
color3=#f4bf75
color4=#66d9ef
color5=#ae81ff
color6=#a1efe4
color7=#f8f8f2
color8=#75715e
color9=#f92672
color10=#a6e22e
color11=#f4bf75
color12=#66d9ef
color13=#ae81ff
color14=#a1efe4
color15=#f9f8f5
EOF
      ;;
    solarized)
      cat > "$TERMUX_DIR/colors.properties" <<'EOF'
background=#002b36
foreground=#839496
cursor=#93a1a1
color0=#073642
color1=#dc322f
color2=#859900
color3=#b58900
color4=#268bd2
color5=#d33682
color6=#2aa198
color7=#eee8d5
color8=#002b36
color9=#cb4b16
color10=#586e75
color11=#657b83
color12=#839496
color13=#6c71c4
color14=#93a1a1
color15=#fdf6e3
EOF
      ;;
    default|gunmetal)
      cat > "$TERMUX_DIR/colors.properties" <<'EOF'
background=#0d1117
foreground=#e6edf3
cursor=#ff3b30
color0=#161b22
color1=#ff3b30
color2=#3fb950
color3=#d29922
color4=#58a6ff
color5=#bc8cff
color6=#39c5cf
color7=#e6edf3
color8=#6e7681
color9=#ff7b72
color10=#56d364
color11=#e3b341
color12=#79c0ff
color13=#d2a8ff
color14=#56d4dd
color15=#ffffff
EOF
      ;;
    *) err "Unknown theme: $1 (dracula|nord|monokai|solarized|default)"; return 1 ;;
  esac
  reload_termux
  ok "Colour theme applied: $1"
}

menu_colors() {
  say ""
  say "${C_BOLD}Colour themes${C_RESET}"
  say "  1) Default (Gunmetal Neon)"
  say "  2) Dracula"
  say "  3) Nord"
  say "  4) Monokai"
  say "  5) Solarized Dark"
  printf 'Choose [1-5]: '; read -r choice || return
  backup_configs
  case "$choice" in
    1) write_colors default ;;
    2) write_colors dracula ;;
    3) write_colors nord ;;
    4) write_colors monokai ;;
    5) write_colors solarized ;;
    *) warn "Cancelled." ;;
  esac
}

# ---------- banner / extra keys / lock ----------
make_banner() { # make_banner [name]
  local name="${1:-}"
  if [ -z "$name" ]; then
    printf 'Banner name: '; read -r name || return
  fi
  [ -n "$name" ] || { warn "Empty name, cancelled."; return; }
  mkdir -p "$STATE_DIR"
  if command -v figlet >/dev/null 2>&1; then
    figlet -f slant "$name" > "$STATE_DIR/banner.txt" 2>/dev/null \
      || figlet "$name" > "$STATE_DIR/banner.txt"
  else
    if ask "Install figlet for a big ASCII banner?"; then
      install_pkg figlet && figlet -f slant "$name" > "$STATE_DIR/banner.txt" 2>/dev/null
    fi
    [ -s "$STATE_DIR/banner.txt" ] || printf '=== %s ===\n' "$name" > "$STATE_DIR/banner.txt"
  fi
  ok "Banner saved. It shows in new sessions (apply a shell theme first)."
  printf '%s' "$C_CYAN"; cat "$STATE_DIR/banner.txt"; printf '%s' "$C_RESET"
}

extra_keys() {
  backup_configs
  mkdir -p "$TERMUX_DIR"
  local file="$TERMUX_DIR/termux.properties" tmp
  touch "$file"; tmp="$(mktemp)"
  grep -v '^extra-keys' "$file" > "$tmp" || true
  {
    cat "$tmp"
    printf "extra-keys = [['ESC','/','-','HOME','UP','END','PGUP'],['TAB','CTRL','ALT','LEFT','DOWN','RIGHT','PGDN']]\n"
  } > "$file"
  rm -f "$tmp"
  reload_termux
  ok "Extra keys row added (ESC, TAB, CTRL, arrows...)."
}

setup_lock() {
  if [ -f "$LOCK_FILE" ]; then
    say "Cyber Lock is ON."
    if ask "Remove Cyber Lock?"; then
      backup_configs
      rm -f "$LOCK_FILE"
      ok "Cyber Lock removed."
    fi
    return
  fi
  warn "Cyber Lock asks a password every new Termux session."
  warn "Forgot it? Open Termux failsafe session and delete ~/.termux/.eiz-lock"
  ask "Set up Cyber Lock?" || return
  local pw1 pw2
  printf 'New password: '; stty -echo 2>/dev/null; read -r pw1; stty echo 2>/dev/null; printf '\n'
  printf 'Repeat password: '; stty -echo 2>/dev/null; read -r pw2; stty echo 2>/dev/null; printf '\n'
  if [ -z "$pw1" ] || [ "$pw1" != "$pw2" ]; then
    err "Passwords do not match. Cancelled."; return 1
  fi
  backup_configs
  mkdir -p "$TERMUX_DIR"
  printf '%s' "$pw1" | sha256sum | cut -d' ' -f1 > "$LOCK_FILE"
  chmod 600 "$LOCK_FILE"
  ok "Cyber Lock ON (SHA-256 hash stored, not the password)."
  warn "It activates in shells where you applied an Eiz theme."
}

remove_all() {
  ask "Remove Eiz Style blocks, banner and lock? (backups stay)" || return
  backup_configs
  remove_rc_block "$HOME/.zshrc"
  remove_rc_block "$HOME/.bashrc"
  remove_rc_block "$HOME/.config/fish/config.fish"
  rm -f "$STATE_DIR/banner.txt" "$LOCK_FILE"
  reload_termux
  ok "Removed. Colour theme file kept — use Restore to go back fully."
}

# ---------- menu / main ----------
show_menu() {
  clear 2>/dev/null || true
  printf '%s' "$C_CYAN"
  cat <<'EOF'
  ███████╗██╗███████╗
  ██╔════╝██║╚══███╔╝
  █████╗  ██║  ███╔╝
  ██╔══╝  ██║ ███╔╝
  ███████╗██║███████╗
  ╚══════╝╚═╝╚══════╝  TERMUX STYLE
EOF
  printf '%s' "$C_RESET"
  say "${C_DIM}Clean theme & shell customizer · v$VERSION · backup-first${C_RESET}"
  say ""
  say "  ${C_BOLD}1${C_RESET}) Install Zsh theme      ${C_DIM}(prompt, autosuggestions, highlighting)${C_RESET}"
  say "  ${C_BOLD}2${C_RESET}) Install Fish theme"
  say "  ${C_BOLD}3${C_RESET}) Install Bash theme"
  say "  ${C_BOLD}4${C_RESET}) Colour theme           ${C_DIM}(Dracula / Nord / Monokai / Solarized)${C_RESET}"
  say "  ${C_BOLD}5${C_RESET}) Cyber Lock             ${C_DIM}(password gate, SHA-256)${C_RESET}"
  say "  ${C_BOLD}6${C_RESET}) Username banner"
  say "  ${C_BOLD}7${C_RESET}) Extra keys row         ${C_DIM}(ESC TAB CTRL arrows)${C_RESET}"
  say "  ${C_BOLD}8${C_RESET}) Backup configs now"
  say "  ${C_BOLD}9${C_RESET}) Restore latest backup"
  say "  ${C_BOLD}R${C_RESET}) Remove Eiz Style"
  say "  ${C_BOLD}0${C_RESET}) Exit"
  say ""
}

usage() {
  cat <<EOF
$APP v$VERSION
Usage:
  bash eiz-style.sh                 Open the menu
  bash eiz-style.sh --theme NAME    dracula|nord|monokai|solarized|default
  bash eiz-style.sh --banner NAME   Set username banner
  bash eiz-style.sh --shell NAME    zsh|bash|fish
  bash eiz-style.sh --extra-keys    Add extra keys row
  bash eiz-style.sh --restore       Restore latest backup
  bash eiz-style.sh --remove        Remove Eiz Style blocks
Every change backs up your configs first to ~/.eiz-style-backups/
EOF
}

main() {
  case "${1:-}" in
    --help|-h) usage; return ;;
    --theme) backup_configs; write_colors "${2:-}"; return ;;
    --banner) make_banner "${2:-}"; return ;;
    --shell)
      case "${2:-}" in
        zsh) apply_zsh ;; bash) apply_bash ;; fish) apply_fish ;;
        *) err "Unknown shell: ${2:-}"; return 1 ;;
      esac
      return ;;
    --extra-keys) extra_keys; return ;;
    --restore) restore_backup; return ;;
    --remove) remove_all; return ;;
    "") ;;
    *) err "Unknown option: $1"; usage; return 1 ;;
  esac

  while true; do
    show_menu
    printf 'Choose: '
    read -r choice || break
    case "$choice" in
      1) apply_zsh; pause ;;
      2) apply_fish; pause ;;
      3) apply_bash; pause ;;
      4) menu_colors; pause ;;
      5) setup_lock; pause ;;
      6) make_banner; pause ;;
      7) extra_keys; pause ;;
      8) backup_configs; pause ;;
      9) restore_backup; pause ;;
      R|r) remove_all; pause ;;
      0) say "Bye."; break ;;
      *) warn "Invalid choice."; pause ;;
    esac
  done
}

main "$@"
