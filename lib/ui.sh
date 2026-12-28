#!/usr/bin/env bash

UI_LIB=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
[[ -t 1 ]] || export NO_COLOR=1
if [[ -r $UI_LIB/style.sh ]]; then source "$UI_LIB/style.sh"; fi

if declare -F _tc >/dev/null; then
  _theme_auto || true
  _sgr 0; U0=$REPLY; _sgr 1; UB=$REPLY; _tc muted; UD=$REPLY; _tc accent 1; UV=$REPLY
  _tc green 1; UG=$REPLY; _tc cyan; UC=$REPLY; _tc pink; UP=$REPLY; _tc yellow; UY=$REPLY; _tc red; UR=$REPLY
else
  U0="" UB="" UD="" UV="" UG="" UC="" UP="" UY="" UR=""
fi

ui_path() { REPLY=$1; [[ $1 == "$HOME"/* ]] && REPLY="~/${1#"$HOME"/}"; return 0; }

ui_title() {
  echo
  if [[ -t 1 ]] && declare -F h1 >/dev/null; then
    h1 "limbic" || true
    h -c gray "$1" || true
    hr || true
  else printf '  limbic · %s\n' "$1"; fi
}

ui_step() {
  echo
  if declare -F grad >/dev/null; then printf '  %s ' "$1"; grad -l "$2" || true
  else printf '  %s %s\n' "$1" "$2"; fi
}

ui_ok()   { printf '   %s✔%s %s%s%s\n' "$UG" "$U0" "$1" "${2:+  $UD}" "${2:-}$U0"; }
ui_no()   { printf '   %s✖%s %s%s%s\n' "$UR" "$U0" "$1" "${2:+  $UD}" "${2:-}$U0"; }
ui_item() { printf '   %s %s%s%s\n' "$1" "$2" "${3:+  $UD}" "${3:-}$U0"; }
ui_note() { printf '   %s%s%s\n' "$UD" "$*" "$U0"; }

ui_ask() {
  local answer
  printf '   %s❯%s %s %s' "$UP" "$U0" "$1" "$UD"
  read -rp "[y/N]: $U0" answer || return 1
  [[ ${answer,,} =~ ^y(es)?$ ]]
}

ui_box() {
  local color=$1 title=$2
  shift 2
  echo
  if [[ -t 1 ]] && declare -F box >/dev/null; then box -c "$color" -t "$title" "$(printf '%s\n' "$@")" || true
  else printf '  %s\n' "$title" "$@"; fi
  echo
}
