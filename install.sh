#!/usr/bin/env bash
set -euo pipefail

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
  echo "limbic needs bash 4.4 or newer (this is $BASH_VERSION)"; exit 1
fi

src=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
share="$HOME/.local/share/limbic"
bin="$HOME/.local/bin"
fish_file="${XDG_CONFIG_HOME:-$HOME/.config}/fish/completions/l.fish"
files=(l lib shell examples uninstall.sh)
yes=false
kept=()

for arg in "$@"; do
  case $arg in
    -y|--yes) yes=true ;;
    *) echo "Usage: ./install.sh [--yes]"; exit 1 ;;
  esac
done

for tool in awk find grep sed sort readlink mktemp; do
  command -v "$tool" >/dev/null || { echo "limbic needs '$tool'"; exit 1; }
done
if ! find "$src" -maxdepth 0 -printf '' 2>/dev/null; then
  echo "limbic needs GNU findutils and coreutils"; exit 1
fi

set +eu
source "$src/lib/ui.sh"
set -eu

ask() {
  $yes && return 0
  [[ -t 0 ]] || return 1
  ui_ask "$1"
}

stop() { ui_no "$1"; ui_note "Nothing was changed."; echo; exit 1; }

set_aside() {
  local target=$1 backup="$1.old" n=1
  while [[ -e $backup || -L $backup ]]; do backup="$target.old.$n"; n=$((n + 1)); done
  mv -nT -- "$target" "$backup"
  [[ ! -e $target && ! -L $target ]] || stop "Could not move $target"
  printf '%s|%s\n' "$target" "$backup" >> "$share/backups"
  kept+=("$backup")
}

hook() {
  local rc=$1 kind=$2 line name
  line="[ -r \"\$HOME/.local/share/limbic/shell/init.$kind\" ] && . \"\$HOME/.local/share/limbic/shell/init.$kind\""
  ui_path "$rc"; name=$REPLY
  if grep -qxF -- "$line" "$rc" 2>/dev/null; then ui_ok "$name" "already set up"; return; fi
  if ask "Add one line to $name for the 'l' command and Tab completion?"; then
    printf '\n%s\n' "$line" >> "$rc"
    ui_ok "$name" "one line added at the end"
  else
    ui_item "○" "$name" "not changed. To do it yourself, add this at the end:"
    printf '     %s%s%s\n' "$UC" "$line" "$U0"
  fi
}

desktop() {
  local name=${XDG_CURRENT_DESKTOP:-${XDG_SESSION_DESKTOP:-${DESKTOP_SESSION:-}}} kind=""
  name=${name##*:}; name=${name##*/}
  if [[ -n ${WAYLAND_DISPLAY:-} ]]; then kind="Wayland"; elif [[ -n ${DISPLAY:-} ]]; then kind="X11"; fi
  if [[ -n $name && -n $kind ]]; then REPLY="$name on $kind"
  elif [[ -n $kind ]]; then REPLY=$kind
  else REPLY="No desktop, only a terminal"; fi
}

has() { command -v "$1" >/dev/null 2>&1; }

extra() {
  local names
  if $2; then ui_ok "$1" "$3"; return; fi
  ui_item "${UD}○$U0" "$1" "$3"
  IFS='|' read -ra names <<<"$4"
  case $manager in
    apt) missing+=("${names[0]}") ;;
    pacman) missing+=("${names[1]}") ;;
    dnf) missing+=("${names[2]}") ;;
    zypper) missing+=("${names[3]}") ;;
  esac
}

extras() {
  local manager="" m clip=false command="" missing=()
  for m in pacman apt dnf zypper; do has "$m" && { manager=$m; break; }; done
  extra "fzf" "$(has fzf && echo true || echo false)" "live search with preview" "fzf|fzf|fzf|fzf"
  if [[ -n ${WAYLAND_DISPLAY:-} ]]; then
    has wl-copy && clip=true
    extra "wl-clipboard" $clip "copy to the clipboard" "wl-clipboard|wl-clipboard|wl-clipboard|wl-clipboard"
  elif [[ -n ${DISPLAY:-} ]]; then
    if has xclip || has xsel; then clip=true; fi
    extra "xclip" $clip "copy to the clipboard" "xclip|xclip|xclip|xclip"
  fi
  extra "git" "$(has git && echo true || echo false)" "history and sync" "git|git|git|git"
  if [[ ${TERM:-} != xterm-kitty ]]; then
    extra "chafa" "$( { has chafa || has magick || has convert; } && echo true || echo false)" "images inside your notes" "chafa|chafa|chafa|chafa"
  fi
  extra "pdftotext" "$(has pdftotext && echo true || echo false)" "preview of PDF files" "poppler-utils|poppler|poppler-utils|poppler-tools"
  (( ${#missing[@]} )) || return 0
  case $manager in
    apt) command="sudo apt install" ;;
    pacman) command="sudo pacman -S" ;;
    dnf) command="sudo dnf install" ;;
    zypper) command="sudo zypper install" ;;
    *) return 0 ;;
  esac
  echo
  ui_note "Optional. To get the missing ones:"
  printf '   %s❯%s %s%s%s\n' "$UP" "$U0" "$UC" "$command ${missing[*]}" "$U0"
}

ui_title "🧠 your terminal's memory"

if [[ -d $share ]]; then
  while IFS= read -r entry; do
    case $entry in
      l|lib|shell|examples|uninstall.sh|config|themes|packs|recent|journal.md|backups) ;;
      *) stop "$share holds something that is not part of limbic: $entry" ;;
    esac
  done < <(find "$share" -mindepth 1 -maxdepth 1 ! -name '.new.*' -printf '%f\n')
fi

ui_step "🔎" "Your system"
ui_ok "bash ${BASH_VERSION%%[!0-9.]*}"
ui_ok "GNU tools"
desktop; ui_ok "$REPLY"

if [[ -e $share/l ]]; then
  echo
  ask "limbic is already installed. Replace the program? (settings, themes and notes are kept)" \
    || stop "The installed version stays."
fi
link_is_ours=false
[[ -L $bin/l && $(readlink -- "$bin/l") == "$share/l" ]] && link_is_ours=true
if ! $link_is_ours && [[ -e $bin/l || -L $bin/l ]]; then
  echo
  ui_path "$bin/l"
  ask "There is another command at $REPLY. Keep it under a new name and continue?" \
    || stop "~/.local/bin/l already exists."
  mkdir -p -- "$share"
  set_aside "$bin/l"
fi

ui_step "📦" "The program"
mkdir -p -- "$share" "$bin"
find "$share" -mindepth 1 -maxdepth 1 -type d -name '.new.??????' -exec rm -rf -- {} +
stage=$(mktemp -d "$share/.new.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
for f in "${files[@]}"; do cp -R -- "$src/$f" "$stage/"; done
chmod +x -- "$stage/l" "$stage/lib/style.sh" "$stage/uninstall.sh"
for f in "${files[@]}"; do rm -rf -- "${share:?}/$f"; mv -- "$stage/$f" "$share/$f"; done
$link_is_ours || ln -s -- "$share/l" "$bin/l"
ui_path "$share"; ui_ok "$REPLY" "everything lives here"
ui_path "$bin/l"; ui_ok "$REPLY" "the command"

ui_step "🐚" "Your shell"
if [[ -f $HOME/.bashrc ]]; then hook "$HOME/.bashrc" bash; fi
if [[ -f ${ZDOTDIR:-$HOME}/.zshrc ]]; then hook "${ZDOTDIR:-$HOME}/.zshrc" zsh; fi
if has fish; then
  if [[ $(readlink -- "$fish_file" || true) != "$share/shell/l.fish" ]]; then
    if [[ -e $fish_file || -L $fish_file ]]; then
      ui_path "$fish_file"
      if ask "There is already a file at $REPLY. Keep it under a new name and continue?"; then set_aside "$fish_file"; fi
    fi
    if [[ ! -e $fish_file && ! -L $fish_file ]]; then
      mkdir -p -- "$(dirname -- "$fish_file")"
      ln -s -- "$share/shell/l.fish" "$fish_file"
      ui_ok "fish" "Tab completion"
    fi
  else ui_ok "fish" "already set up"; fi
fi

if [[ ! -f $HOME/.bashrc && ! -f ${ZDOTDIR:-$HOME}/.zshrc ]] && ! has fish; then
  ui_item "○" "No .bashrc or .zshrc here" "if 'l' is not found, add ~/.local/bin to your PATH"
fi

ui_step "🧩" "Extras"
extras

ui_step "💚" "Your files"
if (( ${#kept[@]} )); then
  for f in "${kept[@]}"; do ui_path "$f"; ui_ok "$REPLY" "your previous file, under a new name"; done
fi
ui_ok "Nothing of yours was overwritten"
ui_ok "You choose where your notes live the first time you run it"

ui_box green "🚀 Ready" "Open a new terminal and type  ${UG}l$U0"
printf '   %s %-14s%s%s%s\n' "📖" "l -h" "$UD" "every option" "$U0" "🎬" "l --demo" "$UD" "see what a note can do" "$U0" "👋" "l --uninstall" "$UD" "remove it, keep your notes" "$U0"
echo
