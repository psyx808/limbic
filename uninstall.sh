#!/usr/bin/env bash
set -uo pipefail

here=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
if [[ -r $here/lib/ui.sh ]]; then source "$here/lib/ui.sh"
else
  U0="" UB="" UD="" UV="" UG="" UC="" UP="" UY="" UR=""
  ui_path() { REPLY=$1; }
  ui_title() { printf '\n  limbic · %s\n' "$1"; }
  ui_step() { printf '\n  %s %s\n' "$1" "$2"; }
  ui_ok() { printf '   ✔ %s  %s\n' "$1" "${2:-}"; }
  ui_no() { printf '   ✖ %s  %s\n' "$1" "${2:-}"; }
  ui_item() { printf '   %s %s  %s\n' "$1" "$2" "${3:-}"; }
  ui_note() { printf '   %s\n' "$*"; }
  ui_ask() { local answer; read -rp "   $1 [y/N]: " answer || return 1; [[ ${answer,,} =~ ^y(es)?$ ]]; }
  ui_box() { printf '\n'; printf '  %s\n' "${@:2}"; printf '\n'; }
fi

main() {
  local share="$HOME/.local/share/limbic" bin="$HOME/.local/bin/l"
  local fish_file="${XDG_CONFIG_HOME:-$HOME/.config}/fish/completions/l.fish"
  local yes=false notes="" real f rc kind line tmp from to styled failed=0 shown whole
  local -a inside=() rcs=() icons=() back=()

  case ${1:-} in
    "") ;;
    -y|--yes) yes=true ;;
    *) echo "Usage: uninstall.sh [--yes]"; return 1 ;;
  esac

  [[ -f $share/config ]] && notes=$(sed -n 's/^[[:space:]]*notes_dir[[:space:]]*=[[:space:]]*//p' "$share/config" | tail -n 1)
  notes=${NOTES_DIR:-${notes:-$HOME/note}}
  [[ $notes == '~/'* ]] && notes=$HOME/${notes#'~/'}
  real=$(readlink -m -- "$notes")
  if [[ $real/ == "$(readlink -m -- "$share")"/* ]]; then
    echo "Your notes are inside the program folder: $notes"
    echo "Move them somewhere else first. Nothing was removed."
    return 1
  fi

  for f in l lib shell examples uninstall.sh config themes packs recent journal.md backups; do
    [[ -e $share/$f ]] && inside+=("$share/$f")
  done
  for f in "$share"/.new.??????; do [[ -d $f ]] && inside+=("$f"); done
  [[ -L $bin && $(readlink -- "$bin") == "$share/l" ]] && inside+=("$bin")
  [[ -L $fish_file && $(readlink -- "$fish_file") == "$share/shell/l.fish" ]] && inside+=("$fish_file")
  for kind in bash zsh; do
    rc=$HOME/.bashrc; [[ $kind == zsh ]] && rc=${ZDOTDIR:-$HOME}/.zshrc
    line="[ -r \"\$HOME/.local/share/limbic/shell/init.$kind\" ] && . \"\$HOME/.local/share/limbic/shell/init.$kind\""
    grep -qxF -- "$line" "$rc" 2>/dev/null && rcs+=("$rc")
  done
  if [[ -f $share/backups ]]; then
    while IFS='|' read -r from to; do [[ -e $to || -L $to ]] && back+=("$from|$to"); done < "$share/backups"
  fi

  if (( ${#inside[@]} + ${#rcs[@]} == 0 )); then echo "limbic is not installed."; return 0; fi

  ui_path "$notes"; shown=$REPLY
  ui_title "👋 uninstall"

  ui_step "🧹" "This will be removed"
  whole=true
  for f in "$share"/* "$share"/.[!.]*; do
    [[ -e $f ]] && [[ " ${inside[*]} " != *" $f "* ]] && whole=false
  done
  [[ -d $share ]] || whole=false
  if $whole; then ui_path "$share"; ui_no "$REPLY" "the program, your settings and your themes"; fi
  for f in "${inside[@]}"; do
    $whole && [[ $f == "$share"/* ]] && continue
    ui_path "$f"; ui_no "$REPLY"
  done
  for rc in "${rcs[@]}"; do ui_path "$rc"; ui_no "$REPLY" "only the line that limbic added"; done
  if (( ${#back[@]} )); then
    ui_step "🔄" "This will be put back"
    for f in "${back[@]}"; do ui_path "${f%%|*}"; ui_ok "$REPLY" "the file you had before limbic"; done
  fi
  ui_step "💚" "This stays"
  ui_ok "$shown" "your notes, all of them"
  echo

  if ! $yes; then
    [[ -t 0 ]] || { ui_note "Nothing was removed. Run it in a terminal, or add --yes."; return 1; }
    ui_ask "Remove limbic?" || { ui_note "Nothing was removed."; echo; return 1; }
  fi

  for rc in "${rcs[@]}"; do
    tmp=$(mktemp) || return 1
    if awk '
      /^\[ -r "\$HOME\/\.local\/share\/limbic\/shell\/init\.(bash|zsh)" \] && \. "\$HOME\/\.local\/share\/limbic\/shell\/init\.(bash|zsh)"$/ { held = 0; next }
      { if (held) print ""; held = 0 }
      $0 == "" { held = 1; next }
      { print }
      END { if (held) print "" }' "$rc" > "$tmp" && [[ -s $tmp || ! -s $rc ]]; then
      if ! cat -- "$tmp" > "$rc"; then ui_no "$rc" "could not be saved; its content is in $tmp"; failed=1; continue; fi
    else failed=1; fi
    rm -f -- "$tmp"
  done
  for f in "${inside[@]}"; do rm -rf -- "$f" || failed=1; done
  rmdir -- "$share" 2>/dev/null
  for f in "${back[@]}"; do
    from=${f%%|*} to=${f#*|}
    [[ -e $from || -L $from ]] || mv -nT -- "$to" "$from"
  done

  for f in "$notes/.categories.conf" "$notes/.categories.conf.bak"; do [[ -f $f ]] && icons+=("$f"); done
  if (( ${#icons[@]} )); then
    if ! $yes && ui_ask "Also delete the list of category emojis in your notes folder?"; then rm -f -- "${icons[@]}"
    else ui_path "${icons[0]}"; ui_ok "$REPLY" "kept, in case you come back"; fi
  fi

  (( failed )) && { ui_no "Some files could not be removed; see the messages above."; return 1; }
  [[ -d $share ]] && ui_ok "$share" "was not empty, so what is left in it was kept"
  styled=$(grep -rlIE --exclude-dir=.git --exclude-dir=.trash '^[[:space:]]*(source|\.) .*(LIMBIC_STYLE|L_STYLE|NOTAS_ESTILO)' "$notes" 2>/dev/null | wc -l)
  (( styled )) && ui_item "✨" "$styled styled note(s) kept" "still readable, but they need limbic to be drawn"
  [[ -d $notes/.trash ]] && ui_item "🗑" "Deleted notes are still in $shown/.trash"
  ui_box violet "💜 limbic is gone" "Your notes are safe in  $UG$shown$U0" "" "${UD}Open a new terminal to finish. Thank you for trying it.$U0"
}

main "$@"; exit
