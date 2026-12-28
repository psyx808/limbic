#!/usr/bin/env bash
set -uo pipefail

if (( BASH_VERSINFO[0] < 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] < 4) )); then
  echo "limbic needs bash 4.4 or newer (this is $BASH_VERSION)" >&2; exit 1
fi
[[ ${LC_ALL:-${LC_CTYPE:-${LANG:-}}} == *[Uu][Tt][Ff]* ]] || export LC_ALL=C.UTF-8

VERSION=2.3.0
LC_TIME=C
SELF=$(readlink -f -- "${BASH_SOURCE[0]}")
ROOT=${SELF%/*}
export LIMBIC_STYLE="$ROOT/lib/style.sh"
export L_STYLE=$LIMBIC_STYLE NOTAS_ESTILO=$LIMBIC_STYLE
if [[ ! -r $LIMBIC_STYLE ]]; then echo "limbic: missing $LIMBIC_STYLE" >&2; exit 1; fi

if [[ ${1:-} == --preview ]]; then CLICOLOR_FORCE=1 STYLE_BIG=0 STYLE_IMG=text; unset NO_COLOR; fi
[[ -t 1 || -n ${CLICOLOR_FORCE:-} ]] || export NO_COLOR=1
source "$LIMBIC_STYLE"

set_colors() {
  _sgr 0; rs=$REPLY; _sgr 1; bl=$REPLY; _tc muted; dm=$REPLY; _tc accent 1; hl=$REPLY
  _tc red; r=$REPLY; _tc green; g=$REPLY; _tc yellow; y=$REPLY; _tc blue; b=$REPLY
  _tc pink; pk=$REPLY; _tc cyan; cy=$REPLY; _tc link 1; lk=$REPLY
}
set_colors
PS3="❯ "

set_paths() {
  local d
  notes_dir=${NOTES_DIR:-${CFG[notes_dir]:-$HOME/note}}
  notes_dir=${notes_dir%/}
  dir_to_search=$notes_dir
  conf=$notes_dir/.categories.conf
  trash_dir=$notes_dir/.trash
  inbox=$notes_dir/${CFG[inbox]:-inbox.md}
  journal_rel=${CFG[journal]}
  if [[ -z $journal_rel ]]; then
    journal_rel=journal
    for d in journal diary diario; do [[ -d $notes_dir/$d ]] && { journal_rel=$d; break; }; done
  fi
}
set_paths
MOODS=("" 😞 😕 😐 🙂 😄)
MOOD_NAMES=("" awful low okay good great)

first_of() {
  local c
  for c in "$@"; do command -v "$c" >/dev/null && { REPLY=$c; return 0; }; done
  REPLY=$1; return 1
}
read -ra EDITOR_CMD <<<"${CFG[editor]:-${EDITOR:-}}"
if (( ${#EDITOR_CMD[@]} == 0 )); then first_of nvim vim nano vi; EDITOR_CMD=("$REPLY"); fi
PDF_VIEWER=${CFG[pdf_viewer]:-${PDF_VIEWER:-}}

declare -A ICON=() JDAYS=() JMOOD=()
STREAK=0 LONGEST=0 JLAYOUT=""
declare -a CAT_MENU=() KEYWORDS=() CONF_NOTES=()
PICK=""

say()  { printf '%s\n' "$*"; }
ok()   { printf '%s%s%s %s\n' "$g" "$1" "$rs" "${*:2}"; }
warn() { printf '%s%s%s\n' "$y" "$*" "$rs"; }
err()  { printf '%s%s%s\n' "$r" "$*" "$rs" >&2; }
die()  { err "$*"; exit 1; }

tui_active() { [[ -n ${TUI_ON:-} ]]; }

taken() { [[ -e $1 || -L $1 ]]; }

move_safe() {
  taken "$2" && { err "Already exists: $2. Nothing was moved."; return 1; }
  mkdir -p -- "$(dirname -- "$2")" && mv -nT -- "$1" "$2" || return 1
  taken "$1" && { err "Could not move $1. It is still in its place."; return 1; }
  return 0
}

create_file() { ( set -C; cat > "$1" ) 2>/dev/null || { err "Could not create $1. Nothing was overwritten."; return 1; }; }

replace_file() {
  local to tmp mask
  to=$(readlink -f -- "$1") || to=$1
  if tmp=$(mktemp -- "$(dirname -- "$to")/.limbic.XXXXXX" 2>/dev/null); then
    if [[ -e $to ]]; then chmod --reference="$to" -- "$tmp"
    else mask=$(umask); chmod "$(printf '%o' $((0666 & ~8#$mask)))" -- "$tmp"; fi
    cat > "$tmp" 2>/dev/null && mv -fT -- "$tmp" "$to" && return 0
    rm -f -- "$tmp"
  fi
  err "Could not save $1. It is still as it was."
  return 1
}

pretty_path() { REPLY=$1; [[ $1 == "$HOME"/* ]] && REPLY="~/${1#"$HOME"/}"; return 0; }

ask() {
  REPLY=""
  if tui_active; then tui_input "$1" "${2:-}"; return; fi
  read -rp "$1" REPLY
}

confirm() {
  if tui_active; then tui_confirm "$1"; return; fi
  read -rp "$1 [y/N]: " REPLY
  [[ ${REPLY,,} =~ ^y(es)?$ ]]
}

live_ready() { [[ -t 0 && -t 1 ]] && command -v fzf >/dev/null; }
live_on()    { ! tui_active && [[ ${CFG[live]} == on ]] && live_ready; }
tui_ready()  { [[ -t 0 && -t 1 ]]; }

refresh_cat_lists() {
  CAT_MENU=()
  (( ${#ICON[@]} )) || return 0
  mapfile -t CAT_MENU < <(printf '%s\n' "${!ICON[@]}" | grep -v '^\*/' | sort)
}

save_categories() {
  local -a keys=(); local k
  mkdir -p -- "$notes_dir"
  (( ${#ICON[@]} )) && mapfile -t keys < <(printf '%s\n' "${!ICON[@]}" | sort)
  { echo "@format|2"
    (( ${#CONF_NOTES[@]} )) && printf '%s\n' "${CONF_NOTES[@]}"
    for k in "${keys[@]}"; do printf '%s|%s\n' "$k" "${ICON[$k]}"; done
  } | replace_file "$conf" || return 1
  refresh_cat_lists
}

default_categories() { ICON=(["*/tasks"]="🔧"); }

has_nerd() {
  case ${CFG[nerd]} in
    on) return 0 ;; off) return 1 ;;
  esac
  [[ -n ${NERD_FOUND:-} ]] || { NERD_FOUND=no; command -v fc-list >/dev/null && fc-list 2>/dev/null | grep -qi 'nerd' && NERD_FOUND=yes; }
  [[ $NERD_FOUND == yes ]]
}

load_categories() {
  local path icon k current=0
  if [[ ! -f $conf ]]; then
    if [[ ${1:-} != quiet && -t 0 && -t 1 ]]; then action_setup first
    else default_categories; refresh_cat_lists; fi
    return
  fi
  while IFS='|' read -r path icon || [[ -n $path ]]; do
    path=${path%/}
    [[ $path == @format || ( $path == \#* && "$path|$icon" == *formato=2* ) ]] && { current=1; continue; }
    [[ -z $path ]] && continue
    if [[ $path == \#* ]]; then CONF_NOTES+=("$path${icon:+|$icon}"); continue; fi
    ICON["$path"]=$icon
  done < "$conf"
  if (( ! current )); then
    for k in "${!ICON[@]}"; do [[ $k == tasks || $k == */tasks ]] && ICON["$k"]="🔧"; done
    ICON["*/tasks"]="🔧"
  fi
  refresh_cat_lists
}

icon_for() {
  local d=${1#"$notes_dir"/} k tail=""
  [[ $1 == "$inbox" ]] && { REPLY="📥"; return; }
  [[ $d == "$journal_rel"/* && -z ${ICON[$journal_rel]:-} ]] && { REPLY="📔"; return; }
  REPLY=""
  while [[ $d == */* ]]; do
    d=${d%/*}
    for k in "$d" "*/${d##*/}"; do
      [[ -n ${ICON[$k]:-} ]] || continue
      if [[ ${ICON[$k]} == +* ]]; then tail=" ${ICON[$k]#+}$tail"; break; fi
      REPLY=${ICON[$k]}
      break 2
    done
  done
  [[ -z $REPLY && -z $tail ]] && { REPLY="🧩"; return; }
  if [[ -z $REPLY ]]; then REPLY=${tail# }; else REPLY+=$tail; fi
  if [[ -n ${NO_COLOR:-} ]]; then _strip "$REPLY"
  elif [[ $REPLY == *$'\e'* ]]; then REPLY+=$rs; fi
}

suggest_icon() {
  local name=${1##*/} word line
  name=${name,,}; name=${name//[_-]/ }
  for word in $name; do
    if has_nerd; then
      for line in "${NERD_ICONS[@]}"; do
        [[ " ${line#*|} " == *" $word "* || " ${line#*|} " == *" ${word%s} "* ]] && { printf -v REPLY '%b' "${line%%|*}"; return 0; }
      done
    fi
    while IFS= read -r line; do
      [[ " ${line#* } " == *" $word "* || " ${line#* } " == *" ${word%s} "* ]] && { REPLY=${line%% *}; return 0; }
    done <<<"$EMOJIS"
  done
  return 1
}

pretty() {
  local name=${1##*/} k low out at blink=""
  for k in "${KEYWORDS[@]}"; do
    [[ -n $k ]] || continue
    out="" k=${k,,}
    while low=${name,,}; [[ $low == *"$k"* ]]; do
      at=${low%%"$k"*}; at=${#at}
      out+=${name:0:at}$'\x01'${name:at:${#k}}$'\x02'; name=${name:at+${#k}}
    done
    name=$out$name
  done
  [[ -z ${NO_COLOR:-} ]] && blink=$'\e[5m'
  name=${name//,/ • }
  name=${name//'['/$'\x03'}; name=${name//']'/"${g}]$rs"}; name=${name//$'\x03'/"${g}[$rs"}
  name=${name//--/ $blink$cy-->$rs }
  name=${name//_/ }
  name=${name//$'\x01'/$hl}; name=${name//$'\x02'/$rs}
  REPLY=$name
}

label() {
  local rel=${1#"$notes_dir"/} icon
  icon_for "$1"; icon=$REPLY
  if [[ $1 == "$notes_dir/$journal_rel"/* && ${1##*/} != *-* ]] && page_date "$1"; then :; else pretty "$1"; fi
  REPLY="$icon $REPLY"
  [[ ${2:-} == full && $rel == */* ]] && REPLY+="  $dm${rel%/*}$rs"
}

find_notes() {
  find -H "$dir_to_search" \( -name .git -o -name .trash -o -name .obsidian \) -prune -o -type f ! -name '.categories.conf*' ! -name '*.png.ans' "$@" -print 2>/dev/null | sort
}

build_find_args() {
  case ${type_filter,,} in
    "") FIND_ARGS=() ;;
    exe|exec|executable) FIND_ARGS=(-executable) ;;
    *) FIND_ARGS=(-iname "*.${type_filter#.}") ;;
  esac
}

search() {
  local -a all; local f k hit rel
  if $exact_match && (( ${#KEYWORDS[@]} )); then
    find_notes "${FIND_ARGS[@]}" -iname "${KEYWORDS[0]}"; return
  fi
  mapfile -t all < <(find_notes "${FIND_ARGS[@]}")
  for f in "${all[@]}"; do
    hit=1 rel=${f#"$notes_dir"/}
    for k in "${KEYWORDS[@]}"; do
      [[ ${rel,,} == *"${k,,}"* ]] || { hit=0; break; }
    done
    ((hit)) && printf '%s\n' "$f"
  done
}

fzf_run() {
  local cs="" k v
  local -A map=([hl]=accent ["hl+"]=accent [pointer]=prompt [marker]=green [prompt]=prompt [info]=muted [border]=rule [header]=muted [spinner]=accent)
  if [[ -z ${NO_COLOR:-} ]]; then
    for k in "${!map[@]}"; do
      IFS=';' read -ra v <<<"${T[${map[$k]}]}"
      printf -v cs '%s,%s:#%02x%02x%02x' "$cs" "$k" "${v[@]}"
    done
  fi
  SHELL=$BASH FZF_DEFAULT_OPTS="" fzf --ansi --layout=reverse --border=rounded --info=inline \
    --prompt="❯ " --pointer="▶" --delimiter=$'\t' --with-nth=2.. --color="bg+:-1,gutter:-1$cs" "$@"
}

choose() {
  local title=$1 n i q="" plain; shift
  local -a items=("$@") shown
  if tui_active; then tui_menu "$title" "${items[@]}"; return; fi
  if live_on; then
    n=$(for i in "${!items[@]}"; do printf '%s\t%s\n' "$i" "${items[i]}"; done | fzf_run --header="$title") || return 1
    PICK=${n%%$'\t'*}; return 0
  fi
  while true; do
    shown=()
    for i in "${!items[@]}"; do
      plain=${items[i]}
      _strip "$plain"; plain=$REPLY
      [[ ${plain,,} == *"${q,,}"* ]] && shown+=("$i")
    done
    if (( ${#shown[@]} == 0 )); then
      [[ -n $q ]] || return 1
      warn "Nothing matches '$q'."; q=""; continue
    fi
    (( ${#shown[@]} == 1 )) && [[ -n $q ]] && { PICK=${shown[0]}; return 0; }
    printf '\n%s%s%s\n' "$cy" "$title" "$rs"
    for i in "${!shown[@]}"; do printf '%3d) %s%s\n' $((i+1)) "${items[shown[i]]}" "$rs"; done
    read -rp "Number or text to filter [Enter = cancel]: " n || return 1
    [[ -z $n ]] && return 1
    if [[ $n =~ ^[0-9]{1,6}$ ]] && (( 10#$n >= 1 && 10#$n <= ${#shown[@]} )); then
      PICK=${shown[10#$n-1]}; return 0
    fi
    q=$n
  done
}

pick_file() {
  local -a files=("$@") labels=(); local f
  (( ${#files[@]} == 1 )) && { PICK=${files[0]}; return 0; }
  for f in "${files[@]}"; do label "$f" full; labels+=("$REPLY"); done
  choose "Several matches" "${labels[@]}" || { say "Cancelled."; return 1; }
  PICK=${files[PICK]}
}

is_pdf() { [[ ${1,,} == *.pdf ]]; }
is_md()  { [[ ${1,,} == *.md || ${1,,} == *.markdown ]] || is_page "$1"; }

is_page() {
  [[ $1 == "$notes_dir/$journal_rel"/* && ${1##*/} != *[!0-9-]* && ! -x $1 ]] && page_date "$1" && ! is_script "$1"
}

is_script() {
  local head=""
  IFS= read -r -n 2 head < "$1" 2>/dev/null
  [[ $head == '#!' ]]
}

page_date() {
  local rel=${1#"$notes_dir/$journal_rel"/}
  if [[ $rel =~ (^|/)([0-9]{4})-([0-9]{2})-([0-9]{2})(\.(md|markdown|txt|sh))?$ || $rel =~ (^|/)([0-9]{4})/([0-9]{1,2})/([0-9]{1,2})(\.(md|markdown|txt|sh))?$ ]]; then
    printf -v REPLY '%s-%02d-%02d' "${BASH_REMATCH[2]}" "$((10#${BASH_REMATCH[3]}))" "$((10#${BASH_REMATCH[4]}))"
    valid_date "$REPLY" && return 0
  fi
  return 1
}

edit_file() {
  local file=$1 n="" name=${EDITOR_CMD[0]##*/}
  local -a wait=() open=("$1")
  if [[ $file == "$notes_dir/$journal_rel"/* && -s $file ]] && page_date "$file"; then n=$(awk 'END { print NR }' "$file"); fi
  case $name in
    code|code-insiders|codium|vscodium|cursor|windsurf) wait=(--wait); [[ -n $n ]] && open=(-g "$file:$n") ;;
    subl|sublime_text|zed|zeditor) wait=(--wait); [[ -n $n ]] && open=("$file:$n") ;;
    hx|helix) [[ -n $n ]] && open=("$file:$n") ;;
    kate) wait=(--block); [[ -n $n ]] && open=(--line "$n" "$file") ;;
    gedit|xed|pluma) wait=(--wait); [[ -n $n ]] && open=("+$n" "$file") ;;
    nvim|vim|gvim|lvim|vimx) [[ $name == gvim ]] && wait=(-f); [[ -n $n ]] && open=('+normal! G$' "$file") ;;
    vi|nvi|vim.tiny) [[ -n $n ]] && open=(+ "$file") ;;
    nano|pico|micro|emacs|emacsclient|mg|jed|joe|ne|kak|mcedit|geany|mousepad) [[ -n $n ]] && open=("+$n" "$file") ;;
  esac
  [[ " ${EDITOR_CMD[*]} " =~ \ (-w|-f|-b|--wait|--block|--nofork)\  ]] && wait=()
  if tui_active; then tui_suspend; command "${EDITOR_CMD[@]}" "${wait[@]}" "${open[@]}" </dev/tty >/dev/tty 2>&1; tui_resume; return; fi
  command "${EDITOR_CMD[@]}" "${wait[@]}" "${open[@]}"
}

find_viewer() {
  [[ -n $PDF_VIEWER ]] && return 0
  if command -v xdg-open >/dev/null && [[ -n $(xdg-mime query default application/pdf 2>/dev/null) ]]; then PDF_VIEWER=xdg-open; return 0; fi
  first_of okular zathura evince papers atril xreader qpdfview mupdf firefox chromium xdg-open; PDF_VIEWER=$REPLY
}

open_pdf() {
  find_viewer
  local with=$PDF_VIEWER
  [[ $with == xdg-open ]] && with="your PDF viewer"
  confirm "'${1##*/}' is a PDF. Open it with $with?" || return 0
  command -v "${PDF_VIEWER%% *}" >/dev/null || { err "$PDF_VIEWER is not installed"; return 1; }
  setsid nohup $PDF_VIEWER "$1" >/dev/null 2>&1 </dev/null &
  disown
}

show_note() {
  local rel=${1#"$notes_dir"/}
  if is_md "$1" && [[ ! -t 1 && -z ${CLICOLOR_FORCE:-} ]]; then cat -- "$1"; return; fi
  icon_for "$1"
  printf '%s %s%s%s\n\n' "$REPLY" "$dm" "${rel//\// › }" "$rs"
  if is_pdf "$1"; then open_pdf "$1"
  elif is_md "$1"; then md "$1"
  elif [[ ${1,,} =~ \.(png|jpe?g|gif|webp|bmp|avif)$ ]]; then show -- "$1"
  elif [[ -x $1 ]]; then "$1"
  else cat -- "$1"
  fi
}

preview_note() {
  local rel=${1#"$notes_dir"/}
  icon_for "$1"
  printf '%s %s%s%s\n\n' "$REPLY" "$dm" "${rel//\// › }" "$rs"
  if [[ ${1,,} =~ \.(png|jpe?g|gif|webp|bmp|avif)$ ]]; then show -- "$1"
  elif is_pdf "$1"; then
    if command -v pdftotext >/dev/null; then pdftotext -l 2 -layout "$1" - 2>/dev/null | head -n 150
    else say "PDF"; fi
  elif is_md "$1"; then md <(head -n "${PREVIEW_LINES:-200}" -- "$1") "$(dirname -- "$1")"
  elif is_styled "$1"; then preview_styled "$1"
  elif LC_ALL=C grep -qI . "$1" 2>/dev/null; then head -n "${PREVIEW_LINES:-200}" -- "$1" | tr -d '\000-\010\013-\037'
  else say "(empty or binary file)"
  fi
}

EMOJIS='💀 skull cyber hacking hacker
💣 bomb exploit exploits payload
🚩 flag ctf goal
🔐 crypto encryption defense secure
👾 alien pixel retro invader
🛸 ufo space recon scan
🔮 crystal magic future
🌃 night city neon cyberpunk
📐 math geometry triangle architecture
📄 paper papers document page
📖 writing story novel open
🧾 receipt invoice tax bill
🎯 target goal focus
🎧 headphones podcast
🍕 pizza food
🍷 wine drink
🧵 thread sewing craft
🪴 garden houseplant
👶 baby kids family
💍 wedding ring
🐟 fish aquarium
🚲 bike cycling
⚽ football soccer
⛺ camping hiking mountain
🌴 beach holiday vacation tropical
🔧 tasks tool wrench settings fix
🔨 hammer build tool
🧰 toolbox tools utilities
📌 pin pinned important
📋 list tasks clipboard
✅ done ready completed check
📅 calendar date schedule
⏰ clock alarm reminder time
🚧 wip construction pending progress
🚨 alert urgent issue
❌ error failure issues problem
🐛 bug error debug
💡 idea concept bulb
📝 note write memo
📒 notebook notes
📙 book concepts orange
📘 book blue manual
📚 books library reading study
🎓 study university skill learn
📁 folder directory files
📦 package box install
📎 clip attachment
🔍 search find research
🔗 link url chain
🐧 linux penguin system
🪟 windows
🍎 apple mac fruit
🐍 python snake code
🐳 docker whale container
🦀 rust crab
💻 laptop computer local code
📱 mobile phone android
🤖 robot hardware ai automation
💾 disk save backup
💿 cd disc iso
🔌 plug hardware power electricity
🔋 battery energy
📡 antenna network wifi router
🌐 web internet network world
🔥 fire firewall hot
🔒 lock security private
🔑 key password secret
🚀 rocket deploy project launch
🧱 brick wall firewall
📊 chart statistics data
📈 growth stocks finance
💰 money finance savings
💳 card bank payment
🛒 shopping cart store
💼 work business briefcase
🏠 home house
🏦 bank finance
📜 bash scroll script law contract history
🧪 chemistry lab science test
🔬 microscope science biology
🧬 code programming dna genetics
🔭 telescope astronomy
🧲 magnet physics
💉 syringe medicine vaccine
💊 pill medicine pharmacy
🩺 doctor health stethoscope
🏥 hospital health
💗 heart health love
🧠 brain psychology mind
🧘 meditation yoga relax
💪 exercise muscle gym strength
🏃 running sport exercise
💤 sleep rest
🥑 avocado keto diet
🥗 salad food diet
🍳 cooking recipe egg
☕ coffee break drink
🌿 herb botany plant
🌱 seedling plant garden
🌳 tree forest nature
🌸 flower botany
🐶 dog pet animal
🐱 cat pet animal
🌍 earth world geography travel
🚗 car transport
🎨 art paint design
🎮 game controller
🎵 music audio song
🎬 movie video film
📷 photo camera
🌙 moon night
⭐ star favorite
💬 chat conversation message
👥 people team contacts
🎁 gift birthday
🧩 snippet puzzle other misc'

NERD_ICONS=(
  '\e[34m\ue70f \e[0m|windows microsoft'
  '\e[33m\uf17c \e[0m|linux tux'
  '\ue795 |bash terminal shell commands'
  '\e[33m\ue73c \e[0m|python'
  '\e[34m\uf308 \e[0m|docker container'
  '\e[38;5;202m\ue702 \e[0m|git'
  '\uf09b |github'
  '\e[38;5;208m\ue736 \e[0m|html'
  '\e[93m\ue74e \e[0m|javascript js'
  '\e[38;5;208m\ue7a8 \e[0m|rust'
  '\e[96m\ue627 \e[0m|go golang'
  '\e[91m\ue738 \e[0m|java'
  '\e[91m\uf306 \e[0m|debian'
  '\e[96m\uf303 \e[0m|arch'
  '\e[34m\uf30a \e[0m|fedora'
  '\e[38;5;208m\uf31b \e[0m|ubuntu'
  '\e[32m\ue62b \e[0m|vim neovim nvim'
  '\e[96m\uf1c0 \e[0m|database sql'
  '\e[34m\uf233 \e[0m|server services'
  '\uf179 |apple macos mac'
  '\e[32m\uf17b \e[0m|android'
  '\e[91m\uf315 \e[0m|raspberry pi'
)

pick_emoji() {
  local def=$1 q=${2:-} n i line
  local -a all shown
  mapfile -t all <<<"$EMOJIS"
  while true; do
    if [[ -n $q && ( $q == *$'\e'* || ! $q =~ [a-zA-Z0-9] || $q == *$'\u20e3'* ) ]]; then
      PICK=$q; return 0
    fi
    shown=()
    for line in "${all[@]}"; do [[ $line == *"${q,,}"* ]] && shown+=("${line%% *}"); done
    if has_nerd; then
      for line in "${NERD_ICONS[@]}"; do [[ ${line#*|} == *"${q,,}"* ]] && { printf -v n '%b' "${line%%|*}"; shown+=("$n"); }; done
    fi
    if tui_active; then tui_emoji "Pick an emoji" "$def" "$q" "${3:-}"; return; fi
    if [[ -t 0 && -t 1 ]]; then source "$ROOT/lib/tui.sh"; emoji_screen "Pick an emoji" "$def" "$q" "${3:-}"; return; fi
    if (( ${#shown[@]} == 0 )); then warn "No emoji for '$q'."; q=""; continue; fi
    (( ${#shown[@]} == 1 )) && { PICK=${shown[0]}; return 0; }
    echo
    for i in "${!shown[@]}"; do
      printf '%3d %s  ' $((i+1)) "${shown[i]}"
      (( (i+1) % 10 == 0 )) && echo
    done
    echo
    read -rp "Number, a word (e.g. health) or paste an emoji [Enter = $def$rs]: " n || return 1
    [[ -z $n ]] && { PICK=$def; return 0; }
    if [[ $n =~ ^[0-9]{1,4}$ ]]; then
      if (( 10#$n >= 1 && 10#$n <= ${#shown[@]} )); then PICK=${shown[10#$n-1]}; return 0; fi
      err "Number out of range"
    else q=$n; fi
  done
}

pick_dir() {
  local q=$1 extras=$2 n i d note icon; shift 2
  local -a shown rows
  while true; do
    shown=() rows=()
    for d in "$@"; do [[ ${d,,} == *"${q,,}"* ]] && shown+=("$d"); done
    if (( ${#shown[@]} == 0 )) && [[ -n $q ]]; then warn "Nothing matches '$q'."; q=""; continue; fi
    (( ${#shown[@]} == 1 )) && [[ -n $q ]] && { PICK=${shown[0]}; return 0; }
    (( ${#shown[@]} )) || [[ -n $extras ]] || { say "No folders."; return 1; }
    for d in "${shown[@]}"; do
      note=""
      if [[ $d == \*/* ]]; then note="  $dm(any folder named ${d#\*/})$rs"
      elif [[ ! -d $notes_dir/$d ]]; then note="  $dm(no folder yet)$rs"; fi
      icon_for "$notes_dir/$d/x"; rows+=("$REPLY  $d$note")
    done
    if tui_active; then
      local -a opts=("${shown[@]}")
      [[ $extras == *.* ]] && { opts=("." "${opts[@]}"); rows=("🏠 top level" "${rows[@]}"); }
      [[ $extras == *+* ]] && { opts=("+" "${opts[@]}"); rows=("➕ new category" "${rows[@]}"); }
      tui_menu "Pick a folder" "${rows[@]}" || return 1
      PICK=${opts[PICK]}; return 0
    fi
    if live_on; then
      n=$( { [[ $extras == *+* ]] && printf '+\t➕ new category (folder + emoji)\n'
             [[ $extras == *.* ]] && printf '.\t🏠 (top level)\n'
             for i in "${!shown[@]}"; do printf '%s\t%s\n' "${shown[i]}" "${rows[i]}"; done
           } | fzf_run --header="Pick a folder") || return 1
      PICK=${n%%$'\t'*}; return 0
    fi
    echo
    for i in "${!shown[@]}"; do printf '%3d) %s\n' $((i+1)) "${rows[i]}"; done
    [[ $extras == *.* ]] && printf '  .) (top level of %s)\n' "$notes_dir"
    [[ $extras == *+* ]] && printf '  +) new category (folder + emoji)\n'
    read -rp "Number or part of the name [Enter = cancel]: " n || return 1
    [[ -z $n ]] && return 1
    [[ ${#n} -eq 1 && $extras == *"$n"* ]] && { PICK=$n; return 0; }
    if [[ $n =~ ^[0-9]{1,6}$ ]] && (( 10#$n >= 1 && 10#$n <= ${#shown[@]} )); then
      PICK=${shown[10#$n-1]}; return 0
    fi
    q=$n
  done
}

list_dirs() {
  { (( ${#ICON[@]} )) && printf '%s\n' "${!ICON[@]}"
    find -H "$notes_dir" -mindepth 1 -name '.*' -prune -o -mindepth 1 -type d -printf '%P\n' 2>/dev/null
  } | JR=$journal_rel/ awk 'index($0, ENVIRON["JR"]) != 1 || substr($0, length(ENVIRON["JR"]) + 1) !~ /^[0-9][0-9][0-9][0-9](\/[0-9][0-9])?$/' | sort -u
}

find_dir() {
  local q=${1:-} d
  local -a all same=()
  mapfile -t all < <(list_dirs)
  q=${q#"$notes_dir"/}; q=${q%/}
  if [[ -n $q ]]; then
    for d in "${all[@]}"; do [[ $d == "$q" ]] && { PICK=$d; return 0; }; done
    for d in "${all[@]}"; do [[ ${d##*/} == "$q" && -d $notes_dir/$d ]] && same+=("$d"); done
    (( ${#same[@]} == 1 )) && { PICK=${same[0]}; return 0; }
    (( ${#same[@]} > 1 )) && { pick_dir "" "" "${same[@]}"; return; }
  fi
  pick_dir "$q" "" "${all[@]}"
}

clean_path() {
  local t=$1
  t=${t#"$notes_dir"/}
  while [[ $t == *//* ]]; do t=${t//\/\//\/}; done
  t=${t#./}; t=${t#/}; t=${t%/}
  if [[ -z $t || $t == [\#@]* || $t == *'|'* || $t == . || /$t/ == */../* || ${t#\*/} == *'*'* ]]; then
    err "Invalid path: '$1'"; return 1
  fi
  PICK=$t
}

choose_category() {
  local -a folders
  mapfile -t folders < <(list_dirs | grep -v '^\*/')
  pick_dir "" ".+" "${folders[@]}" || return 1
  case $PICK in
    .) PICK="" ;;
    +) cat_create ;;
  esac
}

in_repo() { git -C "$notes_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; }

git_commit() {
  local out
  in_repo || return 0
  local -a skip=(':!.trash')
  [[ ${CFG[journal_sync]} == on ]] || skip+=(":!$journal_rel")
  out=$(cd -- "$notes_dir" && git add -A -- . "${skip[@]}" 2>&1) || { warn "git: $out"; return 1; }
  git -C "$notes_dir" diff --cached --quiet -- . && return 0
  out=$(git -C "$notes_dir" commit -q -m "$1" -- . "${skip[@]}" 2>&1) || { warn "git: $out"; return 1; }
}

saved() { [[ ${CFG[git]} == on ]] && git_commit "$1"; return 0; }

action_sync() {
  local top remote
  command -v git >/dev/null || die "git is not installed"
  if ! in_repo; then
    confirm "$notes_dir is not a git repository yet. Create one?" || { say "Cancelled."; return 1; }
    git -C "$notes_dir" init -q || return 1
  fi
  git_commit "notes: sync $(printf '%(%F %H:%M)T' -1)" || return 1
  [[ -d $notes_dir/$journal_rel && ${CFG[journal_sync]} != on ]] && say "📔 Your journal stays on this computer. To include it: l --set journal_sync on"
  remote=$(git -C "$notes_dir" remote | head -n 1)
  if [[ -z $remote ]]; then
    ok "Saved locally." "To sync with another machine, add a private remote:"
    p "git -C $notes_dir remote add origin <url>"
    return 0
  fi
  top=$(git -C "$notes_dir" rev-parse --show-toplevel)
  if [[ $top != "$(readlink -f -- "$notes_dir")" ]]; then
    confirm "Your notes live inside a bigger repository ($top). Pull and push all of it?" || return 1
  fi
  if git -C "$notes_dir" rev-parse '@{upstream}' >/dev/null 2>&1; then
    git -C "$notes_dir" pull -q --rebase --autostash && git -C "$notes_dir" push -q || return 1
  else
    git -C "$notes_dir" push -q -u "$remote" HEAD || return 1
  fi
  ok "Synced" "with $remote."
}

action_history() {
  pick_file "$@" || return 1
  in_repo || die "No history yet: turn it on with 'l --set git on'"
  git -C "$notes_dir" log -p --follow --date=short --format='%C(yellow)%h%Creset %ad  %s' -- "$PICK"
}

action_view() {
  local -a files=("$@"); local f
  if (( ${#files[@]} == 1 )); then show_note "${files[0]}"; return; fi
  if [[ ${CFG[tui]} == on ]] && tui_ready; then action_tui; return; fi
  if live_on; then live_browse "${files[@]}"; return; fi
  printf '%s%s matches%s\n\n' "$hl" "${#files[@]}" "$rs"
  for f in "${files[@]}"; do label "$f"; say "$REPLY"; done
}

live_browse() {
  local out key f self where="right,60%"
  (( cols < 100 )) && where="down,60%"
  printf -v self '%q' "$SELF"
  out=$(for f in "$@"; do label "$f" full; printf '%s\t%s\n' "$f" "$REPLY"; done \
    | fzf_run --expect=ctrl-e,ctrl-y --preview="$self --preview {1}" --preview-window="$where,border-left,wrap" \
        --header="Ctrl-E edit · Ctrl-Y copy command") || return 0
  key=${out%%$'\n'*} f=${out#*$'\n'} f=${f%%$'\t'*}
  case $key in
    ctrl-e) action_edit "$f" ;;
    ctrl-y) action_yank "$f" ;;
    *)      show_note "$f" ;;
  esac
}

action_live() {
  local -a files
  command -v fzf >/dev/null || die "Live search needs fzf (https://github.com/junegunn/fzf)"
  [[ -t 0 && -t 1 ]] || die "Live search needs a terminal"
  mapfile -t files < <(search)
  (( ${#files[@]} )) || die "No notes found"
  live_browse "${files[@]}"
}

action_edit() {
  local f
  pick_file "$@" || return 1
  f=$PICK
  if is_pdf "$f"; then open_pdf "$f"; return; fi
  edit_file "$f"
  saved "edit ${f#"$notes_dir"/}"
}

to_trash() {
  local rel=${1#"$notes_dir"/} base
  printf -v base '%s/%(%Y%m%d-%H%M%S)T' "$trash_dir" -1
  while taken "$base"; do base+=x; done
  move_safe "$1" "$base/$rel"
}

action_remove() {
  local f
  pick_file "$@" || return 1
  f=$PICK
  label "$f" full
  tui_active || printf '\n%s\n' "$REPLY"
  if confirm "Move ${f##*/} to the trash?"; then
    to_trash "$f" && ok "Moved to the trash." "Bring it back with: l -u"
    saved "remove ${f#"$notes_dir"/}"
  else say "Cancelled."; fi
}

trash_batches() {
  BATCHES=()
  [[ -d $trash_dir ]] && mapfile -t BATCHES < <(find "$trash_dir" -mindepth 1 -maxdepth 1 -type d -regextype posix-extended -regex '.*/[0-9]{8}-[0-9]{6}x*')
}

action_restore() {
  local -a files=() labels=() BATCHES; local f rel stamp dest
  trash_batches
  (( ${#BATCHES[@]} )) && mapfile -t files < <(find "${BATCHES[@]}" -type f -print | sed "s|^.\{$((${#trash_dir} + 1))\}||" | sort -r)
  (( ${#files[@]} )) || { say "The trash is empty."; return 0; }
  for f in "${files[@]}"; do
    stamp=${f%%/*} rel=${f#*/}
    labels+=("$rel  $dm${stamp:0:4}-${stamp:4:2}-${stamp:6:2} ${stamp:9:2}:${stamp:11:2}$rs")
  done
  choose "Restore from the trash" "${labels[@]}" || { say "Cancelled."; return 0; }
  f=${files[PICK]} dest=$notes_dir/${files[PICK]#*/}
  move_safe "$trash_dir/$f" "$dest" || return 1
  find "${BATCHES[@]}" -type d -empty -delete
  ok "Restored:" "$dest"
  saved "restore ${dest#"$notes_dir"/}"
}

action_empty_trash() {
  local n=0
  local -a BATCHES
  trash_batches
  (( ${#BATCHES[@]} )) && n=$(find "${BATCHES[@]}" -type f | wc -l)
  (( n )) || { say "The trash is empty."; return 0; }
  confirm "Permanently delete $n note(s) from the trash?" || { say "Cancelled."; return 0; }
  rm -rf -- "${BATCHES[@]}" && ok "Trash emptied."
  rmdir -- "$trash_dir" 2>/dev/null || say "What other programs keep in $trash_dir was left alone."
}

ask_target() {
  local name
  ask "Note name: " || { say "Cancelled."; return 1; }
  name=$REPLY
  [[ -z $name ]] && { say "Cancelled."; return 1; }
  [[ /$name/ == */../* ]] && { err "Invalid name"; return 1; }
  live_on || tui_active || printf '%sPick a category:%s\n' "$cy" "$rs"
  choose_category || { say "Cancelled."; return 1; }
  PICK="$notes_dir${PICK:+/$PICK}/$name"
}

action_create() {
  local target word="Created:"
  ask_target || return 1
  target=$PICK
  taken "$target" && { word="Saved:"; warn "That note already exists, so it opens as it is."; }
  mkdir -p -- "$(dirname -- "$target")"
  edit_file "$target"
  [[ -f $target ]] || { say "Nothing saved."; return 0; }
  icon_for "$target"; ok "$word" "$REPLY $target"
  saved "add ${target#"$notes_dir"/}"
}

action_create_styled() {
  local target title tpl
  ask_target || return 1
  target=$PICK
  taken "$target" && { err "Already exists: $target (edit it with -e)"; return 1; }
  title=${target##*/}; title=${title%.sh}; title=${title//_/ }
  tpl="#!/usr/bin/env bash
source \"\${LIMBIC_STYLE:-$LIMBIC_STYLE}\"

h1 ${title@Q}

h2 'Section'
p 'command --option <file>'
li 'A detail'
"
  mkdir -p -- "$(dirname -- "$target")"
  printf '%s' "$tpl" | create_file "$target" || return 1
  edit_file "$target"
  if [[ ! -f $target ]] || cmp -s -- "$target" <(printf '%s' "$tpl"); then
    rm -f -- "$target"; say "Template left unchanged: no note created."; return 0
  fi
  chmod +x -- "$target"
  icon_for "$target"; ok "Created:" "$REPLY $target"
  saved "add ${target#"$notes_dir"/}"
}

action_capture() {
  local text=$* now
  if [[ -z $text ]]; then
    if tui_active; then ask "📥 " && text=$REPLY
    elif [[ -t 0 ]]; then read -rp "📥 " text; else text=$(cat); fi
  fi
  [[ -n ${text//[[:space:]]/} ]] || { say "Nothing to save."; return 1; }
  printf -v now '%(%F %H:%M)T' -1
  mkdir -p -- "$(dirname -- "$inbox")"
  [[ -s $inbox && -n $(tail -c 1 -- "$inbox") ]] && echo >> "$inbox"
  printf -- '- `%s` %s\n' "$now" "${text//$'\n'/$'\n'  }" >> "$inbox" || return 1
  printf '📥 %sSaved to %s%s\n' "$g" "${inbox##*/}" "$rs"
  saved "capture"
}

rename_note() {
  local f=$1 dest
  ask "New name [${f##*/}]: " "${f##*/}" || { say "Cancelled."; return 1; }
  [[ -z $REPLY || $REPLY == "${f##*/}" ]] && { say "Cancelled."; return 1; }
  [[ /$REPLY/ == */../* ]] && { err "Invalid name"; return 1; }
  dest=$(dirname -- "$f")/$REPLY
  move_safe "$f" "$dest" && ok "Renamed to" "${dest##*/}"
  saved "rename ${f#"$notes_dir"/}"
}

move_note() {
  local f=$1 dest
  choose_category || { say "Cancelled."; return 1; }
  dest="$notes_dir${PICK:+/$PICK}"
  move_safe "$f" "$dest/${f##*/}" && ok "Moved to" "$dest/"
  saved "move ${f#"$notes_dir"/}"
}

date_num() {
  local y=$((10#${1:0:4})) m=$((10#${1:5:2})) d=$((10#${1:8:2})) era yoe doy
  (( m <= 2 )) && ((y -= 1))
  era=$((y / 400)); yoe=$((y - era * 400)); doy=$(( (153 * (m > 2 ? m - 3 : m + 9) + 2) / 5 + d - 1 ))
  REPLY=$(( era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468 ))
}

num_date() { TZ=UTC0 printf -v REPLY '%(%F)T' $(( $1 * 86400 + 43200 )); }
date_add() { date_num "$1"; num_date $((REPLY + $2)); }
month_days() { local m=$((10#$2)); case $m in 2) REPLY=$(( ($1 % 4 == 0 && $1 % 100 != 0) || $1 % 400 == 0 ? 29 : 28 )) ;; 4|6|9|11) REPLY=30 ;; *) REPLY=31 ;; esac; }

date_month() {
  local y=$((10#${1:0:4})) m=$((10#${1:5:2})) d=$((10#${1:8:2})) t
  t=$(( y * 12 + m - 1 + $2 )); y=$((t / 12)) m=$((t % 12 + 1))
  month_days "$y" "$m"; (( d > REPLY )) && d=$REPLY
  printf -v REPLY '%04d-%02d-%02d' "$y" "$m" "$d"
}

valid_date() {
  local want=$1
  [[ $want =~ ^[0-9]{4}-(0[1-9]|1[0-2])-(0[1-9]|[12][0-9]|3[01])$ ]] || return 1
  month_days "$((10#${want:0:4}))" "${want:5:2}"
  (( 10#${want:8:2} <= REPLY )) || return 1
  REPLY=$want
}

journal_title() {
  date_num "$1"
  TZ=UTC0 printf -v REPLY '%(%A, %-d %B %Y)T' $((REPLY * 86400 + 43200))
}

journal_file() {
  local day=$1 path
  if [[ -n ${JDAYS[$day]:-} ]]; then REPLY=${JDAYS[$day]}; return; fi
  path=${CFG[journal_format]:-${JLAYOUT:-%Y-%m-%d.md}}
  path=${path//%Y/${day:0:4}}; path=${path//%m/${day:5:2}}; path=${path//%d/${day:8:2}}
  REPLY=$notes_dir/$journal_rel/$path
}

journal_index() {
  local f d line k last="" rel
  JDAYS=() JMOOD=() JLAYOUT=""
  while IFS= read -r f; do
    page_date "$f" || continue
    d=$REPLY
    [[ -n ${JDAYS[$d]:-} ]] && continue
    JDAYS[$d]=$f
    [[ $d > $last ]] && last=$d
  done < <(find -H "$notes_dir/$journal_rel" -name '.*' -prune -o -type f -name '*[0-9]*' -print 2>/dev/null | sort)
  [[ -n $last ]] || return 0
  rel=${JDAYS[$last]#"$notes_dir/$journal_rel"/}
  if [[ ${rel##*/} == *-* ]]; then k=${rel##*/}; k=%Y-%m-%d${k:10}
  else k=${rel##*/}; [[ $k == *.* ]] && k=%d.${k##*.} || k=%d; fi
  case $rel in
    */[0-9][0-9][0-9][0-9]/*/*|[0-9][0-9][0-9][0-9]/*/*) JLAYOUT=%Y/%m/$k ;;
    [0-9][0-9][0-9][0-9]/*) JLAYOUT=%Y/$k ;;
    *) JLAYOUT=$k ;;
  esac
  while IFS= read -r line; do
    page_date "${line%%:mood:*}" || continue
    d=$REPLY
    for k in 1 2 3 4 5; do [[ $line == *"${MOODS[k]}"* && -z ${JMOOD[$d]:-} ]] && JMOOD[$d]=$k; done
  done < <(printf '%s\0' "${JDAYS[@]}" | xargs -0 grep -Hm1 '^mood:' /dev/null 2>/dev/null)
}

journal_create() {
  local day=$1 file title text
  journal_file "$day"; file=$REPLY
  taken "$file" && return 0
  journal_title "$day"; title=$REPLY
  if [[ -f $LIMBIC_DIR/journal.md ]]; then text=$(<"$LIMBIC_DIR/journal.md"); text=${text//'{{date}}'/$day}; text=${text//'{{title}}'/$title}
  elif [[ $file == *.md ]]; then text="---
date: $day
---

# $title
"
  else text="# $title
"; fi
  ( umask 077; mkdir -p -- "$(dirname -- "$file")" && printf '%s\n' "$text" | create_file "$file" )
}

page_editable() {
  journal_file "$1"
  [[ -f $REPLY ]] && is_script "$REPLY" && { err "The page of $1 is a script: open it with l -j $1"; return 1; }
  return 0
}

journal_add() {
  local day=$1 text=$2 now file
  page_editable "$day" || return 1
  journal_create "$day" || return 1
  journal_file "$day"; file=$REPLY
  printf -v now '%(%H:%M)T' -1
  [[ -s $file && -n $(tail -c 1 -- "$file") ]] && echo >> "$file"
  printf -- '- `%s` %s\n' "$now" "${text//$'\n'/$'\n'  }" >> "$file" || return 1
  journal_index; journal_streak
  printf '📔 %sSaved to %s%s%s\n' "$g" "$day" "$rs" "$( ((STREAK > 1)) && printf ' · 🔥 %s days in a row' "$STREAK")"
  saved "journal"
}

journal_mood() {
  local day=$1 n=$2 file tmp
  page_editable "$day" || return 1
  journal_create "$day" || return 1
  journal_file "$day"; file=$REPLY
  tmp=$(awk -v mood="mood: ${MOODS[n]}" '
    NR == 1 && $0 == "---" { front = 1; print; next }
    NR == 1 { print "---"; print mood; print "---"; print "" ; done = 1 }
    front && /^mood:/ { if (!done) print mood; done = 1; next }
    front && $0 == "---" { if (!done) print mood; done = 1; front = 0 }
    { print }' "$file" && echo x) || return 1
  tmp=${tmp%x}
  [[ -n $tmp ]] || return 1
  printf '%s' "$tmp" | replace_file "$file" || return 1
  ok "${MOODS[n]}" "$day was ${MOOD_NAMES[n]}"
  saved "journal"
}

journal_write() {
  local day=$1 file before="" fresh=0 n
  journal_file "$day"; file=$REPLY
  [[ -e $file ]] || { journal_create "$day" || return 1; fresh=1; before=$(cksum < "$file"); }
  edit_file "$file"
  if (( fresh )) && [[ -f $file && $(cksum < "$file") == "$before" ]]; then
    rm -f -- "$file"
    say "Nothing written."; return 0
  fi
  journal_index
  if ! tui_active && [[ -t 0 && -t 1 && -z ${JMOOD[$day]:-} && -f $file ]] && ! is_script "$file"; then
    printf '\n  How was the day?   '
    for n in 1 2 3 4 5; do printf '%s%s%s %s   ' "$hl" "$n" "$rs" "${MOODS[n]}"; done
    read -rsn1 -p "$dm(any other key to skip)$rs " n; echo
    [[ $n == [1-5] ]] && journal_mood "$day" "$n"
  fi
  journal_streak
  ok "📔" "$day saved$( ((STREAK > 1)) && printf ' · 🔥 %s days in a row' "$STREAK")"
  saved "journal"
}

journal_streak() {
  local d today n prev=-9 run=0
  STREAK=0 LONGEST=0
  printf -v today '%(%F)T' -1; date_num "$today"; today=$REPLY
  while IFS= read -r d; do
    [[ -n $d ]] || continue
    date_num "$d"; n=$REPLY
    if (( n == prev + 1 )); then ((run += 1)); else run=1; fi
    prev=$n
    (( run > LONGEST )) && LONGEST=$run
    (( n == today || n == today - 1 )) && STREAK=$run
  done < <(printf '%s\n' "${!JDAYS[@]}" | sort)
}

mood_color() {
  case $1 in 1) REPLY=${T[red]} ;; 2) REPLY=${T[orange]} ;; 3) REPLY=${T[yellow]} ;; 4) REPLY=${T[cyan]} ;; 5) REPLY=${T[green]} ;; *) REPLY=${T[accent]} ;; esac
}

journal_month() {
  local y=$((10#$1)) m=$((10#$2)) sel=$3 airy=$4 w=$5 first days lead row col n day line today cell k count=0 key c faint
  local -a bars=("" ▂ ▃ ▅ ▆ █)
  CAL=()
  printf -v today '%(%F)T' -1
  printf -v key '%04d-%02d' "$y" "$m"
  date_num "$key-01"; first=$REPLY; month_days "$y" "$m"; days=$REPLY
  lead=$(( (first + 3) % 7 ))
  CAL_LEAD=$lead CAL_DAYS=$days CAL_STEP=$((airy ? 2 : 1))
  TZ=UTC0 printf -v line '%(%B %Y)T' $((first * 86400 + 43200))
  _width "$line"; printf -v k '%*s' "$(( (34 - REPLY) / 2 ))" ""
  _paint "$line" "" 1
  CAL+=("$k$REPLY" "")
  _tc accent 1
  CAL+=("$REPLY Mo   Tu   We   Th   Fr   Sa   Su$rs")
  (( airy )) && CAL+=("")
  CAL_FIRST=${#CAL[@]}
  _tc rule; faint=$REPLY
  for ((row = 0; row < 6; row++)); do
    (( row * 7 - lead + 1 > days )) && break
    line=""
    for ((col = 0; col < 7; col++)); do
      n=$(( row * 7 + col - lead + 1 ))
      if (( n < 1 || n > days )); then line+="     "; continue; fi
      printf -v day '%s-%02d' "$key" "$n"; printf -v cell '%2d' "$n"
      if [[ -n ${JDAYS[$day]:-} ]]; then
        ((count += 1)); mood_color "${JMOOD[$day]:-0}"; c=$REPLY
        if [[ -n ${NO_COLOR:-} ]]; then [[ $day == "$sel" ]] && cell="[$cell]*" || cell=" $cell* "
        elif [[ $day == "$sel" ]]; then cell=$'\e[1;38;2;'"${c}m▐"$'\e[7m'"$cell"$'\e[27m▌\e[0m '
        else cell=$'\e[1;38;2;'"${c}m $cell"$'\e[0m\e[38;2;'"${c}m•$rs "; fi
      elif [[ $day == "$sel" ]]; then cell="${hl}[$cell]$rs "
      elif [[ $day == "$today" ]]; then cell=" $bl$cell$rs  "
      elif [[ $day > $today ]]; then cell=" $faint$cell$rs  "
      else cell=" $dm$cell$rs  "; fi
      line+=$cell
    done
    CAL+=("$line"); (( airy )) && CAL+=("")
  done
  CAL_WIDE=${#CAL[@]}
  (( airy )) || CAL+=("")
  journal_streak
  CAL+=("🔥 $bl$STREAK$rs$dm in a row  $rs🏆 $bl$LONGEST$rs$dm best  $rs📔 $bl$count$rs$dm this month$rs")
  line=""
  for ((n = 1; n <= days && n + 8 < w; n++)); do
    printf -v day '%s-%02d' "$key" "$n"; k=${JMOOD[$day]:-0}
    if (( k )); then mood_color "$k"; line+=$'\e[38;2;'"${REPLY}m${bars[k]}"; else line+="$faint·"; fi
  done
  [[ -n ${NO_COLOR:-} ]] && { _strip "$line"; line=$REPLY; }
  CAL+=("" "🎭 ${dm}mood$rs $line$rs")
  line=${sel:4}; k=0
  for day in $(printf '%s\n' "${!JDAYS[@]}" | sort -r); do
    [[ ${day:4} == "$line" && $day != "$sel" ]] || continue
    (( k )) || CAL+=("" "⏳ ${dm}on this day$rs")
    k=1; journal_file "$day"
    cell=$(grep -m1 '^- ' -- "$REPLY" 2>/dev/null | sed -E 's/^- (`[0-9:]+` )?//' | tr -d '\000-\037')
    CAL+=("   $hl${day:0:4}$rs ${cell:0:w > 20 ? w - 9 : 11}")
  done
}

journal_day() {
  case $1 in
    today) printf -v REPLY '%(%F)T' -1 ;;
    yesterday) printf -v REPLY '%(%F)T' -1; date_add "$REPLY" -1 ;;
    *) valid_date "$1" && REPLY=$1 ;;
  esac
}

action_journal() {
  local text=$* today
  printf -v today '%(%F)T' -1
  journal_index
  if (( $# == 0 )) && [[ ! -t 0 ]]; then text=$(cat); [[ -n ${text//[[:space:]]/} ]] || die "Nothing to write"; fi
  if [[ -z $text ]]; then journal_write "$today"
  elif (( $# == 1 )) && journal_day "$1"; then
    if [[ -t 0 && -t 1 ]]; then journal_write "$REPLY"
    else journal_file "$REPLY"; [[ -f $REPLY ]] || die "No page for that day"; show_note "$REPLY"; fi
  else journal_add "$today" "$text"; fi
}

journal_rows() {
  local d k line file
  local -A first=()
  PAGE_DAYS=() PAGE_ROWS=()
  (( ${#JDAYS[@]} )) || return 0
  while IFS=$'\t' read -r file line; do
    [[ -n ${first[$file]:-} ]] || first[$file]=$line
  done < <(printf '%s\0' "${JDAYS[@]}" | xargs -0 awk '
    FNR == 1 { front = ($0 == "---"); found = 0; if (front) next }
    front { if ($0 == "---") front = 0; next }
    found || /^[[:space:]]*$/ || /^#/ || /^(source|\.) / || /^h[1-6] / { next }
    { gsub(/[[:cntrl:]]/, " "); sub(/^[[:space:]]*[-*+][[:space:]]+/, ""); sub(/^`[0-9:]+`[[:space:]]*/, ""); found = 1; print FILENAME "\t" substr($0, 1, 200) }' 2>/dev/null)
  while IFS= read -r d; do
    [[ -n $d ]] || continue
    k=${JMOOD[$d]:-0}; date_num "$d"
    TZ=UTC0 printf -v line '%(%a)T' $((REPLY * 86400 + 43200))
    PAGE_DAYS+=("$d")
    PAGE_ROWS+=("$hl$d$rs  $dm$line$rs  ${MOODS[k]:-  }  ${first[${JDAYS[$d]}]:-}")
  done < <(printf '%s\n' "${!JDAYS[@]}" | sort -r)
}

action_pages() {
  local want=${*,,} i plain day shown=0
  journal_index; journal_rows
  (( ${#PAGE_ROWS[@]} )) || { say "📔 No pages yet. Start today with: l -j"; return 0; }
  if [[ -t 0 && -t 1 ]]; then
    source "$ROOT/lib/tui.sh"
    MENU_W=110 MENU_H=60 MENU_Q=$want screen_run tui_menu "📔 ${#PAGE_ROWS[@]} pages · ↵ read · Ctrl-E edit · Esc quit" "${PAGE_ROWS[@]}" || return 0
    day=${PAGE_DAYS[PICK]}
    if [[ $MENU_KEY == edit ]]; then journal_write "$day"; else action_page "$day"; fi
    return
  fi
  for i in "${!PAGE_ROWS[@]}"; do
    _strip "${PAGE_ROWS[i]}"; plain=$REPLY
    [[ -z $want || ${plain,,} == *"$want"* ]] && { say "${PAGE_ROWS[i]}"; shown=1; }
  done
  (( shown )) || die "No pages match '$*'"
}

action_page() {
  local day
  journal_day "${1:-today}" || die "Use today, yesterday or a date like 2026-12-24"
  day=$REPLY
  journal_index
  if [[ -z ${JDAYS[$day]:-} ]]; then say "📔 Nothing written on $day. To start: l -j${1:+ $day}"; return 1; fi
  show_note "${JDAYS[$day]}"
}

action_calendar() {
  local month=${1:-} today line
  printf -v today '%(%F)T' -1
  [[ -z $month ]] && month=${today:0:7}
  [[ $month =~ ^[0-9]{4}-(0[1-9]|1[0-2])$ ]] || die "Use a month like ${today:0:7}"
  journal_index
  [[ $month == "${today:0:7}" ]] || today=$month-01
  journal_month "${month:0:4}" "${month:5:2}" "$today" 1 $((cols > 60 ? 60 : cols))
  echo
  for line in "${CAL[@]}"; do printf '   %s\n' "$line"; done
  printf '\n   %sl -j%s %swrite today%s   %sl -j some text%s %sadd a line%s\n\n' "$lk" "$rs" "$dm" "$rs" "$lk" "$rs" "$dm" "$rs"
}

action_emoji() {
  local line
  if [[ -t 0 && -t 1 ]]; then
    source "$ROOT/lib/tui.sh"
    EMOJI_SEP="" emoji_screen "Pick an emoji" "" "$*" || return 1
    _strip "$PICK"; PICK=${REPLY% }
    printf '\n  %s  ' "$PICK"
    to_clipboard "$PICK"; clip_message ""; printf '%s\n\n' "$REPLY"
  else
    while IFS= read -r line; do
      [[ $line != @* && ${line,,} == *"${*,,}"* ]] && { REPLY=${line#* }; printf '%s  %s\n' "${line%% *}" "${REPLY%%  *}"; }
    done < "$ROOT/lib/emoji.txt"
    return 0
  fi
}

action_modify() {
  local f op
  pick_file "$@" || return 1
  f=$PICK
  label "$f" full; printf '\n%s\n' "$REPLY"
  select op in "Rename" "Move to another category" "Edit" "Cancel"; do
    case $op in
      Rename) rename_note "$f" ;;
      "Move to another category") move_note "$f" ;;
      Edit) action_edit "$f" ;;
      *) say "Cancelled." ;;
    esac
    break
  done
}

action_grep() {
  local -a files; local k f
  mapfile -t files < <(find_notes "${FIND_ARGS[@]}" ! -iname '*.pdf')
  for k in "${KEYWORDS[@]}"; do
    (( ${#files[@]} )) || break
    mapfile -t files < <(printf '%s\0' "${files[@]}" | xargs -0 -r grep -ilI -- "$k" 2>/dev/null)
  done
  (( ${#files[@]} )) || die "No matches found"
  if live_on; then live_browse "${files[@]}"; return; fi
  printf '%s%s notes%s\n\n' "$hl" "${#files[@]}" "$rs"
  for f in "${files[@]}"; do
    label "$f" full; say "$REPLY"
    GREP_COLORS="ms=1;38;2;${T[accent]}:ln=38;2;${T[muted]}:se=38;2;${T[muted]}" \
      grep -inI --color="$([[ -n ${NO_COLOR:-} ]] && echo never || echo always)" -m 3 -- "${KEYWORDS[0]}" "$f" 2>/dev/null | sed 's/^/     /'
    echo
  done
}

commands_of() {
  local line acc="" fence="" block=""
  CMDS=()
  if is_md "$1"; then
    while IFS= read -r line || [[ -n $line ]]; do
      if [[ -n $fence ]]; then
        if [[ $line =~ ^[[:space:]]*(\`\`\`|~~~)[[:space:]]*$ ]]; then fence="" block=""
        elif [[ $fence == shell && -n ${line//[[:space:]]/} ]]; then
          block+=${line#'$ '}
          if [[ $line == *\\ ]]; then block+=$'\n'; else CMDS+=("$block"); block=""; fi
        fi
      elif [[ $line =~ ^[[:space:]]*(\`\`\`|~~~)[[:space:]]*([[:alnum:]_+-]*) ]]; then
        [[ ${BASH_REMATCH[2],,} =~ ^(bash|sh|zsh|fish|shell|console)$ ]] && fence=shell || fence=other
      fi
    done < "$1"
  elif is_styled "$1"; then
    while IFS= read -r line || [[ -n $line ]]; do
      [[ -z $acc && ! $line =~ ^[[:space:]]*p[[:space:]] ]] && continue
      acc+=${acc:+$'\n'}$line
      _args "${acc#*p}" || continue
      CMDS+=("${ARGV[*]}"); acc=""
    done < "$1"
  else
    mapfile -t CMDS < <(sed -nE 's/^[[:space:]]*[$❯][[:space:]]+(.+)$/\1/p' "$1")
    (( ${#CMDS[@]} )) || mapfile -t CMDS < <(grep -vE '^[[:space:]]*(#|$)' "$1")
  fi
}

to_clipboard() {
  local text=$1 got out=/dev/stdout desktop=${XDG_CURRENT_DESKTOP:-}
  desktop=${desktop,,}
  CLIP=none
  if [[ -n ${WAYLAND_DISPLAY:-} ]] && command -v wl-copy >/dev/null; then
    if printf '%s' "$text" | timeout 3 wl-copy >/dev/null 2>&1; then
      case "$desktop" in *gnome*|*cinnamon*|*budgie*|*pantheon*|*unity*) CLIP=copied; return 0 ;; esac
      got=$(timeout 2 wl-paste -n 2>/dev/null)
      [[ $got == "$(printf '%s' "$text")" ]] && { CLIP=copied; return 0; }
    fi
  fi
  if [[ -n ${DISPLAY:-} ]] && command -v xclip >/dev/null; then
    printf '%s' "$text" | setsid xclip -selection clipboard >/dev/null 2>&1
    got=$(timeout 2 xclip -selection clipboard -o 2>/dev/null)
    [[ $got == "$(printf '%s' "$text")" ]] && { CLIP=copied; return 0; }
  fi
  if [[ -n ${DISPLAY:-} ]] && command -v xsel >/dev/null; then
    printf '%s' "$text" | setsid xsel --clipboard --input >/dev/null 2>&1
    got=$(timeout 2 xsel --clipboard --output 2>/dev/null)
    [[ $got == "$(printf '%s' "$text")" ]] && { CLIP=copied; return 0; }
  fi
  tui_active && out=/dev/fd/3
  if tui_active || [[ -t 1 ]]; then
    printf '\e]52;c;%s\e\\' "$(printf '%s' "$text" | base64 -w0)" > "$out"
    CLIP=sent; return 0
  fi
  return 1
}

clip_message() {
  local tool=xclip hint=""
  if [[ -n ${WAYLAND_DISPLAY:-} ]]; then tool=wl-clipboard; command -v wl-copy >/dev/null || hint=1
  elif ! command -v xclip >/dev/null && ! command -v xsel >/dev/null; then hint=1; fi
  case $CLIP in
    copied) REPLY="$g📋 copied$rs $dm$1$rs" ;;
    sent)   REPLY="$y📋 sent to your terminal, but I cannot check it$rs${hint:+$dm · if nothing pastes, install $rs$bl$tool$rs}" ;;
    *)      REPLY="$y📋 no clipboard found$rs$dm · install $rs$bl$tool$rs" ;;
  esac
}

action_yank() {
  local -a labels=(); local c cmd hole value rest
  pick_file "$@" || return 1
  is_pdf "$PICK" && die "PDF notes have no commands to copy"
  commands_of "$PICK"
  (( ${#CMDS[@]} )) || die "No commands in this note"
  PICK=0
  if (( ${#CMDS[@]} > 1 )); then
    for c in "${CMDS[@]}"; do _highlight "${c//\\$'\n'/ }"; labels+=("${REPLY//$'\n'/ ; }"); done
    choose "Copy a command" "${labels[@]}" || { say "Cancelled."; return 0; }
  fi
  cmd=${CMDS[PICK]} rest=$cmd
  while [[ $rest =~ \<[[:alpha:]][^\<\>[:space:]\|\&\;]*\> ]]; do
    hole=${BASH_REMATCH[0]}
    ask "$hole: " || break
    value=$REPLY
    [[ -n $value ]] && cmd=${cmd//"$hole"/"$value"}
    rest=${rest//"$hole"/}
  done
  p "$cmd"
  to_clipboard "$cmd"; clip_message ""; say "$REPLY"
}

note_tags() {
  local f t
  local -a files
  mapfile -t files < <(find_notes "${FIND_ARGS[@]}" ! -iname '*.pdf')
  (( ${#files[@]} )) || return 0
  printf '%s\0' "${files[@]}" \
    | xargs -0 grep -HoZIE '(^|[[:space:](])#[[:alpha:]][[:alnum:]_/-]*' 2>/dev/null \
    | while IFS= read -r -d '' f && IFS= read -r t; do
        t=${t#*\#}; t=${t,,}
        [[ $t =~ ^([0-9a-f]{3}|[0-9a-f]{6}|include|define|undef|pragma|if|ifdef|ifndef|elif|else|endif)$ ]] && continue
        printf '%s\t%s\n' "$t" "$f"
      done | sort -u
}

action_tags() {
  local -a files; local t f k n
  if (( ${#KEYWORDS[@]} == 0 )); then
    n=0; echo
    while read -r k t; do printf '  %s#%s%s  %s%s%s\n' "$hl" "$t" "$rs" "$dm" "$k" "$rs"; ((n += 1)); done \
      < <(note_tags | cut -f1 | sort | uniq -c | sort -k1,1nr -k2)
    (( n )) || say "  No tags yet. Write #something in any note."
    echo; return 0
  fi
  mapfile -t files < <(note_tags | awk -F'\t' -v want="$(printf '%s\n' "${KEYWORDS[@]#\#}" | tr '[:upper:]' '[:lower:]')" '
    BEGIN { n = split(want, w, "\n"); for (i = 1; i <= n; i++) if (w[i] != "") { need[w[i]] = 1; total++ } 
            for (k in need) m++ }
    $1 in need { seen[$2]++ }
    END { for (f in seen) if (seen[f] == m) print f }' | sort)
  KEYWORDS=()
  (( ${#files[@]} )) || die "No notes with that tag"
  action_view "${files[@]}"
}

resolve_link() {
  local want=${1,,} f name
  local -a all same=() near=()
  want=${want%%|*}; want=${want%%#*}; want=${want//_/ }
  mapfile -t all < <(dir_to_search=$notes_dir find_notes)
  for f in "${all[@]}"; do
    name=${f#"$notes_dir"/}; name=${name,,}; name=${name//_/ }
    if [[ $name == "$want" || ${name%.*} == "$want" || ${name##*/} == "$want" ]]; then same+=("$f")
    else name=${name##*/}; if [[ ${name%.*} == "$want" ]]; then same+=("$f")
    elif [[ $name == *"$want"* ]]; then near+=("$f"); fi; fi
  done
  (( ${#same[@]} )) || same=("${near[@]}")
  (( ${#same[@]} )) || return 1
  pick_file "${same[@]}"
}

action_links() {
  local -a links; local name
  pick_file "$@" || return 1
  mapfile -t links < <(grep -oIE '\[\[[^][:space:]:[][^][]*\]\]' -- "$PICK" | sed -E 's/^\[\[|\]\]$//g' | awk '!seen[$0]++')
  (( ${#links[@]} )) || die "No [[links]] in this note"
  PICK=0
  if (( ${#links[@]} > 1 )); then choose "Follow a link" "${links[@]}" || { say "Cancelled."; return 0; }; fi
  name=${links[PICK]}
  resolve_link "$name" || die "No note called '$name'"
  show_note "$PICK"
}

cat_list() {
  local c d i j last pre par n total=0
  local -a nodes=()
  local -A count=() is_last=() seen=()
  while IFS=$'\t' read -r n c; do
    if [[ -z $c ]]; then total=$n; else count["$c"]=$n; fi
  done < <(find -H "$notes_dir" -mindepth 1 \( -name .git -o -name .trash -o -name .obsidian \) -prune -o -type f ! -name '.categories.conf*' ! -name '*.png.ans' -printf '%P\n' \
           | awk -F/ '{ t++; k=""; for (i=1; i<NF; i++) { k = k (i>1 ? "/" : "") $i; n[k]++ } }
                      END { for (k in n) print n[k] "\t" k; print t+0 "\t" }')
  while IFS= read -r c; do
    d=$c
    while [[ -z ${seen["$d"]:-} ]]; do
      seen["$d"]=1; nodes+=("$d")
      [[ $d == */* ]] || break
      d=${d%/*}
    done
  done < <(list_dirs | grep -v '^\*/')
  (( ${#nodes[@]} )) && mapfile -t nodes < <(printf '%s\n' "${nodes[@]}" | tr / '\001' | LC_ALL=C sort | tr '\001' /)
  echo
  for i in "${!nodes[@]}"; do
    c=${nodes[i]} pre="" last=1
    if [[ $c == */* ]]; then
      par=${c%/*}
      for ((j = i + 1; j < ${#nodes[@]}; j++)); do
        [[ ${nodes[j]} == "$par"/* ]] || break
        d=${nodes[j]#"$par"/}
        [[ $d != */* ]] && { last=0; break; }
      done
      is_last["$c"]=$last
      if (( last )); then pre='└─ '; else pre='├─ '; fi
      while [[ $par == */* ]]; do
        if (( is_last["$par"] )); then pre="   $pre"; else pre="│  $pre"; fi
        par=${par%/*}
      done
    fi
    n=${count["$c"]:-0}
    [[ -d $notes_dir/$c ]] || n="no folder"
    icon_for "$notes_dir/$c/x"
    printf '  %s%s%s%s  %s%s%s  %s%s%s\n' "$dm" "$pre" "$rs" "$REPLY" "${ICON[$c]:+$bl}" "${c##*/}" "$rs" "$dm" "$n" "$rs"
  done
  echo
  for c in "${!ICON[@]}"; do
    [[ $c == \*/* ]] || continue
    icon_for "$notes_dir/${c#\*/}/x"
    printf '  %s  %sany folder named %s%s\n' "$REPLY" "$dm" "${c#\*/}" "$rs"
  done
  printf '  %s%s categories · %s notes%s\n\n' "$hl" "${#nodes[@]}" "$total" "$rs"
}

cat_create() {
  local path=${1:-} icon=${2:-}
  if [[ -z $path ]]; then
    if tui_active; then ask "New folder, like music/piano: " && path=$REPLY
    else path=$(cd -- "$notes_dir" && read -rep "New folder (e.g. music/piano; Tab completes): " path && printf '%s' "$path"); fi
    [[ -z $path ]] && { say "Cancelled."; return 1; }
  fi
  clean_path "$path" || return 1
  path=$PICK
  if [[ -n ${ICON[$path]:-} ]]; then
    [[ $path == \*/* ]] || mkdir -p -- "$notes_dir/$path"
    warn "Already exists: ${ICON[$path]}$y  $path  (change its emoji with: l -i $path)"
    PICK=$path; return 0
  fi
  suggest_icon "$path" || { [[ $path != */* ]] && wide_icon "$path"; } || icon_for "$notes_dir/$path/x"
  pick_emoji "$REPLY" "$icon" "$path" || return 1
  icon=$PICK
  if [[ $path != \*/* ]]; then mkdir -p -- "$notes_dir/$path" || return 1; fi
  ICON["$path"]=$icon
  save_categories
  icon_for "$notes_dir/${path#\*/}/x"
  ok "Created:" "$REPLY  $path"
  saved "category $path"
  PICK=$path
}

cat_rename() {
  local old=${1:-} new k
  local -a folders
  if [[ -z $old ]]; then
    mapfile -t folders < <(list_dirs | grep -v '^\*/')
    pick_dir "" "" "${folders[@]}" || return
    old=$PICK
  fi
  ask "New path for $old: " "$old" || { say "No changes."; return; }
  new=$REPLY
  [[ -z $new ]] && { say "No changes."; return; }
  clean_path "$new" || return
  new=$PICK
  [[ $new == "$old" ]] && { say "No changes."; return; }
  [[ $new == \*/* ]] && { err "Invalid path: '$new'"; return; }
  [[ -n ${ICON[$new]:-} ]] || taken "$notes_dir/$new" && { err "Already exists: '$new'"; return; }
  if [[ -d "$notes_dir/$old" ]]; then
    move_safe "$notes_dir/$old" "$notes_dir/$new" || return
  fi
  for k in "${CAT_MENU[@]}"; do
    if [[ $k == "$old" || $k == "$old"/* ]]; then
      ICON["$new${k#"$old"}"]=${ICON[$k]}
      unset 'ICON[$k]'
    fi
  done
  save_categories
  ok "Moved:" "$old → $new"
  saved "move $old"
}

cat_icon() {
  local cat
  find_dir "${1:-}" || { say "No changes."; return 1; }
  cat=$PICK
  icon_for "$notes_dir/$cat/x"
  [[ -z ${2:-} && ! ( -t 0 && -t 1 ) ]] && printf '\n%s%s%s  %s\n' "$bl" "$cat" "$rs" "$REPLY"
  pick_emoji "$REPLY" "${2:-}" "$cat" || { say "No changes."; return 1; }
  ICON["$cat"]=$PICK
  save_categories
  icon_for "$notes_dir/${cat#\*/}/x"
  ok "Updated:" "$REPLY  $cat"
  saved "emoji $cat"
}

folder_remove() {
  local d=$1 k n
  n=$(find "$notes_dir/$d" -type f 2>/dev/null | wc -l)
  confirm "Move the folder $d and its $n note(s) to the trash?" || { say "Cancelled."; return; }
  [[ -d $notes_dir/$d ]] && { to_trash "$notes_dir/$d" || return; }
  for k in "${!ICON[@]}"; do [[ $k == "$d" || $k == "$d"/* ]] && unset 'ICON[$k]'; done
  save_categories
  ok "Moved to the trash:" "$d"
  saved "remove folder $d"
}

cat_delete() {
  local cat dir n k
  local -a keys=()
  (( ${#ICON[@]} )) && mapfile -t keys < <(printf '%s\n' "${!ICON[@]}" | sort)
  pick_dir "" "" "${keys[@]}" || return
  cat=$PICK dir="$notes_dir/$PICK"
  confirm "Remove the category '$cat'? (its notes are kept for now)" || { say "Cancelled."; return; }
  unset 'ICON[$cat]'
  save_categories
  ok "Category removed."
  if [[ $cat != \*/* && -d $dir ]]; then
    n=$(find "$dir" -type f | wc -l)
    if confirm "$dir holds $n note(s). Move the whole folder to the trash too?"; then
      to_trash "$dir" || return
      for k in "${!ICON[@]}"; do [[ $k == "$cat"/* ]] && unset 'ICON[$k]'; done
      save_categories
      ok "Folder moved to the trash."
    else say "The folder and its notes stay where they are."; fi
  fi
  saved "remove category $cat"
}

action_catmgr() {
  local op
  while true; do
    printf '\n%sCategory manager%s\n' "$hl" "$rs"
    select op in "List" "Create" "Rename or move" "Change emoji" "Delete" "Quit"; do
      case $op in
        List)             cat_list ;;
        Create)           cat_create ;;
        "Rename or move") cat_rename ;;
        "Change emoji")   cat_icon ;;
        Delete)           cat_delete ;;
        Quit|"")          return 0 ;;
      esac
      break
    done || return 0
  done
}

list_themes() {
  local f
  echo neon
  for f in "$LIMBIC_DIR/themes"/*.theme "$ROOT/lib/themes"/*.theme; do
    [[ -f $f ]] && { f=${f##*/}; printf '%s\n' "${f%.theme}"; }
  done | sort -u | grep -vx neon
}

action_set() {
  local key=${1:-} value=${2:-} k tmp
  if [[ -z $key ]]; then
    printf '\n  %s%s/config%s\n\n' "$dm" "$LIMBIC_DIR" "$rs"
    for k in theme tui live git journal_sync motion nerd inbox journal journal_format notes_dir images editor pdf_viewer; do
      printf '  %s%-15s%s %s\n' "$lk" "$k" "$rs" "${CFG[$k]:-$dm(default)$rs}"
    done
    echo; return 0
  fi
  [[ $# -ge 2 ]] || { err "Usage: l --set <key> <value>"; return 1; }
  [[ $value != *$'\n'* ]] || { err "Invalid value"; return 1; }
  case $key in
    nerd) [[ $value == on || $value == off || $value == auto ]] || { err "'$key' takes on, off or auto"; return 1; } ;;
    live|git|tui|motion|journal_sync) [[ $value == on || $value == off ]] || { err "'$key' takes on or off"; return 1; } ;;
    theme)    _theme_path "$value" || { err "Unknown theme '$value'. Available: $(list_themes | paste -sd ' ')"; return 1; } ;;
    journal_format) [[ -z $value || ( $value == *%Y* && $value == *%m* && $value == *%d* && /$value/ != */../* && $value != /* ) ]] || { err "Use %Y, %m and %d, like %Y/%m/%d.md"; return 1; } ;;
    inbox|journal) clean_path "$value" || return 1; value=$PICK ;;
    notes_dir) check_notes_dir "$value" || return 1; value=$PICK ;;
    images|editor|pdf_viewer) ;;
    *) err "Unknown setting '$key'"; return 1 ;;
  esac
  mkdir -p -- "$LIMBIC_DIR"
  tmp=$(grep -vE "^[[:space:]]*$key[[:space:]]*=" "$LIMBIC_DIR/config" 2>/dev/null)
  { [[ -n $tmp ]] && printf '%s\n' "$tmp"; printf '%s=%s\n' "$key" "$value"; } | replace_file "$LIMBIC_DIR/config" || return 1
  CFG[$key]=$value
  ok "$key" "→ $value"
  case $key in
    live) [[ $value == on ]] && ! command -v fzf >/dev/null && warn "fzf is not installed, so live search will not start until it is." ;;
    git)  if [[ $value == on ]]; then
            command -v git >/dev/null || { warn "git is not installed."; return 0; }
            in_repo || { git -C "$notes_dir" init -q && ok "Repository created" "in $notes_dir"; }
            git_commit "notes: first snapshot"
          fi ;;
  esac
  return 0
}

action_theme() {
  local -a names labels=(); local n k row
  if [[ -z ${1:-} ]]; then
    mapfile -t names < <(list_themes)
    for n in "${names[@]}"; do
      row=""
      _theme_load "$n"
      for k in h1_from h1_to h2 h3 h4 flag string placeholder; do _tc "$k"; row+="$REPLY██"; done
      printf -v n '%-12s' "$n"
      labels+=("$n$row$rs")
    done
    _theme_load "${CFG[theme]}"
    choose "Pick a theme" "${labels[@]}" || { say "No changes."; return 0; }
    set -- "${names[PICK]}"
  fi
  action_set theme "$1"
}

check_notes_dir() {
  local d=$1 real
  [[ -z $d ]] && { PICK=""; return 0; }
  [[ $d == '~' ]] && d=$HOME
  [[ $d == '~/'* ]] && d=$HOME/${d#'~/'}
  [[ $d == /* ]] || d=$PWD/$d
  real=$(readlink -m -- "$d")
  if [[ $real == / || $real == "$(readlink -m -- "$HOME")" ]]; then err "Pick a folder of its own, like ~/note"; return 1; fi
  if [[ $real/ == "$(readlink -m -- "$LIMBIC_DIR")"/* || $real/ == "$ROOT"/* || -f $real/lib/style.sh ]]; then err "That folder holds the limbic program. Pick another one for your notes, like ~/note"; return 1; fi
  if taken "$real" && [[ ! -d $real ]]; then err "$d is a file, not a folder"; return 1; fi
  PICK=$real
}

choose_notes_dir() {
  local shown answer n
  [[ -n ${NOTES_DIR:-} || -n ${CFG[notes_dir]} ]] && return 0
  pretty_path "$notes_dir"; shown=$REPLY
  printf '  %s📁 Where do you want to keep your notes?%s\n' "$hl" "$rs"
  while :; do
    read -rep "  Folder [$shown]: " answer || { echo; return 0; }
    check_notes_dir "${answer:-$notes_dir}" || continue
    n=0; [[ -d $PICK ]] && n=$(find -H "$PICK" -type f 2>/dev/null | head -n 1000 | wc -l)
    (( n )) || break
    pretty_path "$PICK"
    case $n in 1) n="1 file" ;; 1000) n="more than 999 files" ;; *) n="$n files" ;; esac
    printf '  %s already has %s. What you have there will not be changed.\n' "$REPLY" "$n"
    confirm "  Use it for your notes?" && break
    printf '  %sWrite another folder, or press Ctrl-C to leave.%s\n' "$dm" "$rs"
  done
  if [[ $PICK != "$notes_dir" ]]; then action_set notes_dir "$PICK" >/dev/null || return 1; set_paths; fi
  echo
}

wide_icon() {
  local name=${1##*/} word line
  name=${name,,}
  for word in ${name//[_-]/ }; do
    (( ${#word} > 2 )) || continue
    line=$(grep -im1 -wE -- "${word//[^[:alnum:]]/}|${word%s}" "$ROOT/lib/emoji.txt" | grep -v '^@') && [[ -n $line ]] && { REPLY=${line%% *}; return 0; }
  done
  return 1
}

add_own() {
  local answer item
  local -a items
  printf '  %s✏️  Anything else? Write your own, separated by commas%s\n  %slike astronomy, chess, my band · enter to skip%s\n\n' "$hl" "$rs" "$dm" "$rs"
  read -rep "  ❯ " answer || { echo; return 0; }
  [[ -n $answer ]] && echo
  IFS=',' read -ra items <<<"$answer"
  for item in "${items[@]}"; do
    item=${item#"${item%%[![:space:]]*}"}; item=${item%"${item##*[![:space:]]}"}; item=${item// /_}
    [[ -n $item ]] && clean_path "$item" || continue
    item=$PICK
    [[ -n ${ICON[$item]:-} ]] && continue
    suggest_icon "$item" || wide_icon "$item" || REPLY=📁
    ICON["$item"]=$REPLY
    [[ $item == \*/* ]] || mkdir -p -- "$notes_dir/$item"
    printf '  %s  %s\n' "$REPLY" "$item"
    ((ADDED += 1))
  done
  echo
}

read_packs() {
  local f line
  PACKS=() PACK_ROWS=()
  for f in "$LIMBIC_DIR/packs"/*.pack "$ROOT/lib/packs"/*.pack; do
    [[ -f $f ]] || continue
    IFS= read -r line < "$f"
    [[ $line == '@pack|'* ]] || continue
    IFS='|' read -r _ icon title about <<<"$line"
    PACKS+=("$f"); PACK_ROWS+=("$icon  $bl$title$rs  $dm$about$rs")
  done
}

add_pack() {
  local path emoji nerd
  while IFS='|' read -r path emoji nerd || [[ -n $path ]]; do
    [[ -z $path || $path == @* || -n ${ICON[$path]:-} ]] && continue
    clean_path "$path" >/dev/null 2>&1 || continue
    [[ -n $nerd ]] && has_nerd && printf -v emoji '%b' "$nerd"
    ICON["$path"]=$emoji
    [[ $path == \*/* ]] || mkdir -p -- "$notes_dir/$path"
    ((ADDED += 1))
  done < "$1"
}

adopt_folders() {
  local d
  while IFS= read -r d; do
    [[ -n ${ICON[$d]:-} || -n ${ICON["*/${d##*/}"]:-} ]] && continue
    suggest_icon "$d" && { ICON["$d"]=$REPLY; ((ADOPTED += 1)); }
  done < <(find -H "$notes_dir" -mindepth 1 -maxdepth 4 -name '.*' -prune -o -mindepth 1 -type d -printf '%P\n' 2>/dev/null)
}

copy_examples() {
  local f dest=$notes_dir/limbic
  mkdir -p -- "$dest"
  for f in style_showcase markdown_showcase.md neon_city.png neon_city.png.ans; do
    taken "$dest/$f" || cp -n -- "$ROOT/examples/$f" "$dest/$f"
  done
  [[ -n ${ICON[limbic]:-} ]] || ICON[limbic]=🔮
}

action_setup() {
  local first=${1:-} i ADDED=0 ADOPTED=0 icon title about light=0
  local -a PACKS PACK_ROWS PICKS=()
  [[ -t 0 && -t 1 ]] || die "Setup needs a terminal"
  [[ $first == first ]] && default_categories
  if [[ $first == first ]] && _theme_auto; then action_set theme light >/dev/null; set_colors; light=1; fi
  h1 "limbic"
  h -c gray "Your notes, your categories. Nothing you already have is changed."
  echo
  (( light )) && printf '  %s🎨 Your terminal is light, so I picked the light theme. Change it with: l --theme%s\n\n' "$dm" "$rs"
  if [[ $first == first ]]; then
    choose_notes_dir || return 1
    if [[ -f $conf ]]; then load_categories quiet; ok "  ✔" "Welcome back: your categories were already there."; echo; return 0; fi
  fi
  if ! has_nerd && [[ ${CFG[nerd]} == auto ]]; then
    printf '  Some icons need a Nerd Font. This should be a blue Windows logo:  \e[34m\ue70f\e[0m\n'
    if confirm "  Do you see it?"; then action_set nerd on >/dev/null; else action_set nerd off >/dev/null; fi
    echo
  fi
  read_packs
  source "$ROOT/lib/tui.sh"
  pick_many "🔮 What will you take notes about?" "${PACK_ROWS[@]}" || PICKS=()
  mkdir -p -- "$notes_dir"
  for i in "${PICKS[@]}"; do add_pack "${PACKS[i]}"; done
  add_own
  adopt_folders
  if [[ ! -e $notes_dir/limbic/style_showcase ]] && confirm "  ✨ Add two example notes that show every effect?"; then copy_examples; fi
  save_categories
  echo
  ok "  ✔" "$ADDED new categories$( ((ADOPTED)) && printf ', and an icon for %s of your folders' "$ADOPTED")"
  printf '\n  %s➕ add your own%s   l -n music/piano 🎹\n  %s🎨 change an icon%s l -i music 🎧\n  %s🔮 come back here%s l --setup\n\n' "$dm" "$rs" "$dm" "$rs" "$dm" "$rs"
  saved "setup"
}

action_demo() {
  local f=$ROOT/examples/style_showcase
  [[ ${1:-} == md || ${1:-} == markdown ]] && f=$ROOT/examples/markdown_showcase.md
  [[ -r $f ]] || die "Example not found"
  if is_md "$f"; then md "$f"; else bash "$f"; fi
}

action_tui() {
  tui_ready || die "The full-screen mode needs a terminal"
  source "$ROOT/lib/tui.sh"
  tui_main "${KEYWORDS[*]}"
}

action_uninstall() {
  local f
  for f in "${SELF%/*}/uninstall.sh" "$HOME/.local/share/limbic/uninstall.sh"; do
    [[ -r $f ]] && exec bash "$f" "$@"
  done
  die "uninstall.sh not found"
}

action_complete() {
  case ${1:-} in
    words)   find_notes | sed 's|.*/||' | tr -cs '[:alnum:]\n' '\n' | awk 'length > 1' | sort -u ;;
    dirs)    list_dirs | grep -v '^\*/' ;;
    tags)    note_tags | cut -f1 | sort -u ;;
    themes)  list_themes ;;
    options) printf '%s\n' --help --version --live --tui --journal --calendar --emoji --setup --demo --theme --set --sync --empty-trash --uninstall ;;
  esac
}

usage() {
  sec() { printf '\n  '; _paint "$1" "" 1; printf '%s\n' "$REPLY"; }
  opt() {
    local pad=$(( 23 - ${#2} - ${#3} ))
    (( pad > 0 )) || pad=1
    printf '   %s %s%s%s %s%s%s%*s%s\n' "$1" "$lk" "$2" "$rs" "$y" "$3" "$rs" "$pad" "" "$4"
  }
  h1 "limbic"
  h -c gray "🧠 your terminal's memory · just type l 🧠"
  printf '\n  %s🚀 Usage%s  %sl%s %s[options] [keywords…]%s\n' "$bl" "$rs" "$lk" "$rs" "$y" "$rs"

  sec "🔍 Find"
  opt ⚡ "keywords…" ""       "Find notes by name; one match opens"
  opt 🔬 -g "text…"           "Look inside your notes"
  opt 🎯 -f "name"            "Exact name"
  opt 🔭 -F "[keywords…]"     "Live search with preview (fzf)"
  opt 🌃 --tui ""             "Full-screen mode"

  sec "📝 Write"
  opt 📥 + "text…"            "Quick capture to the inbox"
  opt 🌱 -c ""                "New note"
  opt ✨ -s ""                "New styled note: headings, tables, images…"
  opt 📝 -e "keywords…"       "Edit with ${EDITOR_CMD[0]##*/}"
  opt 🚚 -m "keywords…"       "Rename or move"
  opt 📋 -y "keywords…"       "Copy a command, filling in its <blanks>"
  opt 💣 -r "keywords…"       "Move to the trash"
  opt 🧲 -u ""                "Bring back from the trash"

  sec "📔 Journal"
  opt 📔 -j "[text…]"         "Write today's page, or add a line to it"
  opt 📖 -p "[day]"           "Print today's page, or another day"
  opt 🔎 -a "[words…]"        "All the pages: pick one to read or edit"
  opt 📅 -J "[month]"         "Calendar, moods and streak"

  sec "📁 Organize"
  opt 🌳 -l ""                "Category tree"
  opt ➕ -n "[path] [emoji]"  "New category: folder and emoji"
  opt 👾 -i "[folder] [emoji…]" "Change an icon: one emoji or several"
  opt 🧰 -C ""                "Category manager"
  opt 😀 --emoji "[word]"     "Emoji picker: copies the one you choose"
  opt 🔮 --setup ""           "Pick categories for your interests"

  sec "🔗 Connect"
  opt 📌 -t "[tag…]"          "Tags, or the notes that have them"
  opt 🔗 -o "keywords…"       "Follow a [[link]]"

  sec "🧪 Filter"
  opt 📂 -d "category"        "Only that category"
  opt 🧬 -T "type"            "Only that type: exe, pdf, sh, md, py…"

  sec "🌈 Make it yours"
  opt 🎨 --theme "[name]"     "Change the colors"
  opt 🔧 --set "[key value]"  "Settings"
  opt 💾 -S ""                "Save to git and sync"
  opt ⏳ -H "keywords…"       "History of a note"
  opt 🎬 --demo "[md]"        "See every effect"
  opt 🔥 --empty-trash ""     "Empty the trash for good"
  opt 👋 --uninstall ""       "Remove limbic, keep your notes"
  pretty_path "$notes_dir"
  printf '\n  %sNotes in %s%s\n\n' "$dm" "$REPLY" "$rs"
}

mode=view
exact_match=false
type_filter=""
FIND_ARGS=()

case ${1:-} in
  --version|-V)  echo "limbic $VERSION"; exit 0 ;;
  +)             load_categories; action_capture "${@:2}"; exit ;;
  +?*)           load_categories; action_capture "${1#+}" "${@:2}"; exit ;;
  --uninstall)   action_uninstall "${@:2}"; exit ;;
  --set)         action_set "${@:2}"; exit ;;
  --demo)        action_demo "${2:-}"; exit ;;
  --emoji)       action_emoji "${@:2}"; exit ;;
  --setup)       load_categories quiet; action_setup; exit ;;
  --theme)       action_theme "${2:-}"; exit ;;
  --empty-trash) action_empty_trash; exit ;;
  --preview)     load_categories quiet; preview_note "${2:-}"; exit ;;
  --complete)    load_categories quiet; action_complete "${2:-}"; exit ;;
esac

args=()
want_tui=false
for a in "$@"; do
  case $a in
    --help) args+=(-h) ;;
    --live) args+=(-F) ;;
    --tui)  want_tui=true ;;
    --journal) args+=(-j) ;;
    --calendar) args+=(-J) ;;
    --sync) args+=(-S) ;;
    *)      args+=("$a") ;;
  esac
done
set -- "${args[@]}"

case " $* " in *" -h "*) load_categories quiet ;; *) load_categories ;; esac

while getopts ":ercsmglinuytojJpaCFSHfd:T:h" opt; do
  case $opt in
    e) mode=edit    ;;
    r) mode=remove  ;;
    c) mode=create  ;;
    s) mode=styled  ;;
    m) mode=modify  ;;
    g) mode=grep    ;;
    l) mode=list    ;;
    i) mode=icon    ;;
    n) mode=newcat  ;;
    u) mode=restore ;;
    y) mode=yank    ;;
    t) mode=tags    ;;
    o) mode=links   ;;
    j) mode=journal ;;
    J) mode=calendar ;;
    p) mode=page ;;
    a) mode=pages ;;
    C) mode=catmgr  ;;
    F) mode=live    ;;
    S) mode=sync    ;;
    H) mode=history ;;
    f) exact_match=true ;;
    T) type_filter=$OPTARG ;;
    d) dir_to_search=$notes_dir/${OPTARG%/}
       [[ -d $dir_to_search ]] || die "No such category: $OPTARG" ;;
    h) usage; exit 0 ;;
    :) die "-$OPTARG needs a value (see l -h)" ;;
    *) die "Unknown option: -$OPTARG (see l -h)" ;;
  esac
done
shift $((OPTIND - 1))

KEYWORDS=("$@")
build_find_args
$want_tui && mode=tui

case $mode in
  tui)     action_tui; exit ;;
  create)  action_create; exit ;;
  styled)  action_create_styled; exit ;;
  list)    cat_list; exit ;;
  catmgr)  action_catmgr; exit ;;
  icon)    cat_icon "${1:-}" "${*:2}"; exit ;;
  newcat)  cat_create "${1:-}" "${*:2}"; exit ;;
  restore) action_restore; exit ;;
  sync)    action_sync; exit ;;
  tags)    action_tags; exit ;;
  journal) action_journal "$@"; exit ;;
  page)    action_page "${1:-}"; exit ;;
  pages)   action_pages "$@"; exit ;;
  calendar) action_calendar "${1:-}"; exit ;;
  live)    action_live; exit ;;
  grep)    (( ${#KEYWORDS[@]} )) || die "-g needs something to search for"
           action_grep; exit ;;
esac

if (( ${#KEYWORDS[@]} == 0 )) && [[ -z $type_filter && $dir_to_search == "$notes_dir" ]]; then
  if [[ $mode == view && ${CFG[tui]} == on ]] && tui_ready; then action_tui; exit; fi
  if [[ $mode == view ]] && live_on; then action_live; exit; fi
  usage; exit 1
fi

mapfile -t matches < <(search)
(( ${#matches[@]} )) || die "No matches found"

case $mode in
  view)    action_view    "${matches[@]}" ;;
  edit)    action_edit    "${matches[@]}" ;;
  remove)  action_remove  "${matches[@]}" ;;
  modify)  action_modify  "${matches[@]}" ;;
  yank)    action_yank    "${matches[@]}" ;;
  links)   action_links   "${matches[@]}" ;;
  history) action_history "${matches[@]}" ;;
esac
