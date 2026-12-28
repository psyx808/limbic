#!/usr/bin/env bash

[[ ${LC_ALL:-${LC_CTYPE:-${LANG:-}}} == *[Uu][Tt][Ff]* ]] || export LC_ALL=C.UTF-8
if [[ -n ${LC_ALL:-} ]]; then export LANG=$LC_ALL LC_CTYPE=$LC_ALL; unset LC_ALL; fi
LC_COLLATE=C
STYLE_DIR=$(dirname -- "$(readlink -f -- "${BASH_SOURCE[0]}")")
LIMBIC_DIR="${LIMBIC_DIR:-$HOME/.local/share/limbic}"
declare -gA CFG=() T=() _FONT=()

_config_load() {
  local k v
  CFG=([theme]=neon [live]=off [tui]=off [git]=off [motion]=on [nerd]=auto [journal]="" [journal_format]="" [journal_sync]=off [inbox]=inbox.md [notes_dir]="" [images]="" [editor]="" [pdf_viewer]="")
  [[ -f $LIMBIC_DIR/config ]] || return 0
  while IFS='=' read -r k v || [[ -n $k ]]; do
    k=${k//[[:space:]]/}
    v=${v#"${v%%[![:space:]]*}"}; v=${v%"${v##*[![:space:]]}"}
    [[ $k =~ ^[a-z_]+$ ]] || continue
    [[ $v == '~/'* ]] && v=$HOME/${v#'~/'}
    CFG[$k]=$v
  done < "$LIMBIC_DIR/config"
}

_theme_path() {
  local d
  [[ $1 == default ]] && set -- neon
  [[ $1 == */* || -z $1 ]] && return 1
  for d in "$LIMBIC_DIR/themes" "$STYLE_DIR/themes"; do
    [[ -f $d/$1.theme ]] && { REPLY=$d/$1.theme; return 0; }
  done
  return 1
}

_theme_load() {
  local k v name
  for name in neon "$1"; do
    _theme_path "$name" || continue
    while IFS='=' read -r k v || [[ -n $k ]]; do
      [[ $k =~ ^[a-z0-9_]+$ && $v =~ ^[0-9a-fA-F]{6}$ ]] || continue
      T[$k]="$((16#${v:0:2}));$((16#${v:2:2}));$((16#${v:4:2}))"
    done < "$REPLY"
  done
}

_config_load
_theme_load "${LIMBIC_THEME:-${CFG[theme]}}"

bold='\e[1m'
green='\e[32m'
cols=${FZF_PREVIEW_COLUMNS:-$(tput cols 2>/dev/null)}
[[ $cols =~ ^[1-9][0-9]*$ ]] || cols=${COLUMNS:-80}
[[ $cols =~ ^[1-9][0-9]*$ ]] || cols=80

_sgr() { if [[ -n ${NO_COLOR:-} ]]; then REPLY=""; else REPLY=$'\e['"$1m"; fi; }
_tc() { _sgr "${2:+$2;}38;2;${T[$1]}"; }

_color() {
  case $1 in
    red|green|yellow|blue|pink|cyan|purple|orange) REPLY="38;2;${T[$1]}" ;;
    violet) REPLY="38;2;${T[purple]}" ;;
    gray|grey) REPLY="38;2;${T[muted]}" ;;
    white)     REPLY="38;2;${T[text]}" ;;
    \#[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F])
      REPLY="38;2;$((16#${1:1:2}));$((16#${1:3:2}));$((16#${1:5:2}))" ;;
    *[!0-9\;]*|"") echo "style: unknown color: '$1'" >&2; REPLY=0 ;;
    *) REPLY=$1 ;;
  esac
}

_split() {
  local t=$1 c cp i n=-1 w join=0 pre="" flag=0
  E_CH=() E_CW=() REPLY=0
  for ((i = 0; i < ${#t}; i++)); do
    c=${t:i:1}
    if [[ $c == $'\e' && ${t:i} =~ ^$'\e'\[[0-9\;]*m ]]; then
      if (( n >= 0 )); then E_CH[n]+=${BASH_REMATCH[0]}; else pre+=${BASH_REMATCH[0]}; fi
      ((i += ${#BASH_REMATCH[0]} - 1))
      continue
    fi
    printf -v cp %d "'$c"
    if (( cp >= 0x1F1E6 && cp <= 0x1F1FF && n >= 0 && flag == 1 )); then E_CH[n]+=$c; flag=0; continue; fi
    flag=$(( cp >= 0x1F1E6 && cp <= 0x1F1FF ))
    if (( n >= 0 && (join || cp == 0x200D || cp == 0xFE0F || (cp >= 0x300 && cp <= 0x36F) || (cp >= 0x1F3FB && cp <= 0x1F3FF)) )); then
      E_CH[n]+=$c
      (( cp == 0xFE0F && E_CW[n] == 1 && ${VS_WIDTH:-2} == 2 )) && { E_CW[n]=2; ((REPLY += 1)); }
      join=$(( cp == 0x200D ))
      continue
    fi
    w=1
    if (( cp >= 0x1100 )); then
      (( cp <= 0x115F || (cp >= 0x2E80 && cp <= 0xA4CF) || (cp >= 0xAC00 && cp <= 0xD7A3) ||
         (cp >= 0xFF00 && cp <= 0xFF60) || (cp >= 0x1F300 && cp <= 0x1FAFF) )) && w=2
      [[ $c == [⌚⌛⏩⏪⏫⏬⏰⏳☔☕♿⚓⚡⚪⚫⚽⚾⛄⛅⛔⛪⛲⛳⛵⛺⛽✅✊✋✨❌❎❓❔❕❗➕➖➗⬛⬜⭐⭕] ]] && w=2
    fi
    ((n += 1)); E_CH[n]=$pre$c E_CW[n]=$w pre=""; ((REPLY += w))
  done
  return 0
}

_WIDE=$'[\u0300-\u036f\u0483-\u0487\u0592-\u061a\u1100-\u115f\u200d\u231a-\u231b\u23e9-\u23f3\u2614-\u27bf\u2b1b-\u2b55\u2e80-\ua4cf\uac00-\ud7a3\uf900-\ufaff\ufe00-\ufe0f\uff01-\uff60\U1f000-\U1faff]'

_strip() {
  local - IFS=$'\e' i
  local -a part
  set -f
  part=($1)
  REPLY=${part[0]:-}
  for ((i = 1; i < ${#part[@]}; i++)); do REPLY+=${part[i]#*m}; done
}

_width() {
  local s=$1
  [[ $s == *$'\e'* ]] && { _strip "$s"; s=$REPLY; }
  if [[ $s == *$_WIDE* ]]; then _split "$s"; else REPLY=${#s}; fi
}

_seal() {
  local i j carry="" part
  for i in "${!E_LINES[@]}"; do
    [[ -n $carry || ${E_LINES[i]} == *$'\e['* ]] || continue
    E_LINES[i]=$carry${E_LINES[i]}
    part=${E_LINES[i]##*$'\e[0m'} carry=""
    while [[ $part =~ $'\e'\[[0-9\;:]+m ]]; do carry+=${BASH_REMATCH[0]}; part=${part#*"${BASH_REMATCH[0]}"}; done
    [[ -n $carry ]] && E_LINES[i]+=$'\e[0m'
  done
  return 0
}

_wrap() {
  local max=$1 measure=$2 text=$3 par word line lw sp i piece pw
  local -a words
  (( max > 0 )) || max=1
  E_LINES=()
  "$measure" " "; sp=$REPLY
  while IFS= read -r par; do
    line="" lw=0
    read -ra words <<<"$par"
    for word in "${words[@]}"; do
      "$measure" "$word"
      if (( REPLY > max )) && [[ $measure == _width ]]; then
        [[ -n $line ]] && { E_LINES+=("$line"); line="" lw=0; }
        _split "$word"; piece="" pw=0
        for i in "${!E_CH[@]}"; do
          if (( pw + E_CW[i] > max && pw > 0 )); then E_LINES+=("$piece"); piece="" pw=0; fi
          piece+=${E_CH[i]}; ((pw += E_CW[i]))
        done
        line=$piece lw=$pw
        continue
      fi
      if [[ -z $line ]]; then line=$word lw=$REPLY
      elif (( lw + sp + REPLY <= max )); then line+=" $word"; ((lw += sp + REPLY))
      else E_LINES+=("$line"); line=$word lw=$REPLY
      fi
    done
    E_LINES+=("$line")
  done <<<"$text"
  _seal
}

_pad() {
  local n=0
  case $1 in m) n=$(( (cols - $2) / 2 )) ;; r) n=$(( cols - $2 )) ;; esac
  (( n > 0 )) || n=0
  printf -v REPLY '%*s' "$n" ""
}

_gradient() {
  local -a a b
  local i=$1 n=$(( $2 > 1 ? $2 - 1 : 1 ))
  IFS=';' read -ra a <<<"${T[h1_from]}"; IFS=';' read -ra b <<<"${T[h1_to]}"
  _sgr "1;38;2;$(( a[0] + (b[0]-a[0])*i/n ));$(( a[1] + (b[1]-a[1])*i/n ));$(( a[2] + (b[2]-a[2])*i/n ))"
}

_paint() {
  local out="" color=$2 s=$3 i x=0 total
  _split "$1"; total=$REPLY
  for i in "${!E_CH[@]}"; do
    if [[ -n $color ]]; then _sgr "1;$color"; else _gradient "$x" "$total"; fi
    if (( s > 1 )); then out+="$REPLY"$'\e]66;s='"$s;${E_CH[i]}"$'\a'
    else out+="$REPLY${E_CH[i]}"; fi
    ((x += E_CW[i]))
  done
  _sgr 0; REPLY=$out$REPLY
}

_scaled() {
  local line=$1 s=$2 n=$3 d=$4 max word chunk cw i w out="" cells=0 ideal=0 target part full slack=0
  local -a parts words
  full=$(( 7 * d / n ))
  read -ra words <<<"$line"
  for word in "${words[@]}"; do
    target=$(( (ideal * n * s + d / 2) / d ))
    (( cells > 0 && (target - cells) * d + slack < n * s * 2 / 3 )) && target=$((cells + 1))
    (( target > cells )) && { out+=$'\e['"$((target - cells))C"; cells=$target; }
    _split "$word"; ((ideal += REPLY + 1))
    max=$(( REPLY <= full ? full : full - full % d ))
    parts=() chunk="" cw=0
    for i in "${!E_CH[@]}"; do
      if (( cw + E_CW[i] > max )); then parts+=("$cw:$chunk"); chunk="" cw=0; fi
      chunk+=${E_CH[i]}; ((cw += E_CW[i]))
    done
    parts+=("$cw:$chunk")
    for part in "${parts[@]}"; do
      cw=${part%%:*} chunk=${part#*:}
      w=$(( (cw * n + d - 1) / d ))
      out+=$'\e]66;s='"$s:n=$n:d=$d:w=$w:v=2;$chunk"$'\a'
      ((cells += w * s)); slack=$(( (w * d - cw * n) * s ))
    done
  done
  E_CELLS=$cells REPLY=$out
}

_light_bg() {
  local old r="" k n
  [[ -t 1 ]] && old=$(stty -g 2>/dev/null </dev/tty) || return 1
  stty -echo -icanon min 0 time 3 </dev/tty
  printf '\e]11;?\e\\\e[c' >/dev/tty
  IFS= read -r -d c -t 0.5 r </dev/tty
  [[ $r == *rgb* && $r != *'[?'* ]] && { IFS= read -r -d c -t 0.5 k </dev/tty; r+=c$k; }
  stty "$old" </dev/tty
  [[ $r =~ rgba?:([0-9a-fA-F]{2})[0-9a-fA-F]*/([0-9a-fA-F]{2})[0-9a-fA-F]*/([0-9a-fA-F]{2}) ]] || return 1
  n=$(( 16#${BASH_REMATCH[1]} * 30 + 16#${BASH_REMATCH[2]} * 59 + 16#${BASH_REMATCH[3]} * 11 ))
  (( n > 14000 ))
}

_theme_auto() {
  [[ -n ${LIMBIC_THEME:-} ]] && return 1
  grep -qs '^[[:space:]]*theme[[:space:]]*=' "$LIMBIC_DIR/config" && return 1
  _light_bg && _theme_load light
}

_big() {
  local old r=""
  if [[ -z ${STYLE_BIG:-} ]]; then
    STYLE_BIG=0
    if [[ ${TERM:-} == xterm-kitty && -t 1 && -z ${TMUX:-} ]] && old=$(stty -g 2>/dev/null </dev/tty); then
      stty -echo -icanon min 0 time 3 </dev/tty
      printf '\r\e]66;w=2; \a\e[6n' >/dev/tty
      IFS= read -r -d R -t 0.5 r </dev/tty
      printf '\r\e[K' >/dev/tty
      stty "$old" </dev/tty
      [[ $r == *';3' ]] && STYLE_BIG=1
    fi
  fi
  [[ $STYLE_BIG == 1 ]]
}

_font() {
  local k v
  while read -r k v; do _FONT[$k]=$v; done <<'GLYPHS'
A .#./#.#/###/#.#/#.#
B ##./#.#/##./#.#/##.
C .##/#../#../#../.##
D ##./#.#/#.#/#.#/##.
E ###/#../##./#../###
F ###/#../##./#../#..
G .###/#.../#.##/#..#/.##.
H #.#/#.#/###/#.#/#.#
I #/#/#/#/#
J ..#/..#/..#/#.#/.#.
K #.#/#.#/##./#.#/#.#
L #../#../#../#../###
M #...#/##.##/#.#.#/#...#/#...#
N #..#/##.#/#.##/#..#/#..#
O .##./#..#/#..#/#..#/.##.
P ##./#.#/##./#../#..
Q .##./#..#/#..#/#.##/.###
R ##./#.#/##./#.#/#.#
S .##/#../.#./..#/##.
T ###/.#./.#./.#./.#.
U #.#/#.#/#.#/#.#/###
V #.#/#.#/#.#/#.#/.#.
W #...#/#...#/#.#.#/##.##/#...#
X #.#/#.#/.#./#.#/#.#
Y #.#/#.#/.#./.#./.#.
Z ###/..#/.#./#../###
0 ###/#.#/#.#/#.#/###
1 .#./##./.#./.#./###
2 ##./..#/.#./#../###
3 ##./..#/.#./..#/##.
4 #.#/#.#/###/..#/..#
5 ###/#../##./..#/##.
6 .##/#../###/#.#/###
7 ###/..#/.#./.#./.#.
8 ###/#.#/###/#.#/###
9 ###/#.#/###/..#/##.
. ././././#
, ../../../.#/#.
: ./#/./#/.
; ../.#/../.#/#.
! #/#/#/./#
¡ #/./#/#/#
? ##./..#/.#./.../.#.
¿ .#./.../.#./#../.##
- .../.../###/.../...
_ .../.../.../.../###
+ .../.#./###/.#./...
= .../###/.../###/...
/ ..#/..#/.#./#../#..
( .#/#./#./#./.#
) #./.#/.#/.#/#.
' #/#/././.
" #.#/#.#/.../.../...
# .#.#./#####/.#.#./#####/.#.#.
% #.#/..#/.#./#../#.#
* .../#.#/.#./#.#/...
& .#../#.#./.#../#.##/.##.
@ .##./#..#/#.##/#.../.###
> #../.#./..#/.#./#..
< ..#/.#./#../.#./..#
GLYPHS
}

_glyph() {
  local top="" c=${1^^} f w t
  case $c in
    Á|É|Í|Ó|Ú) top=acute ;; À|È|Ì|Ò|Ù) top=grave ;; Ä|Ë|Ï|Ö|Ü) top=dots ;; Ñ) top=tilde ;;
  esac
  case $c in
    [ÁÀÄ]) c=A ;; [ÉÈË]) c=E ;; [ÍÌÏ]) c=I ;; [ÓÒÖ]) c=O ;; [ÚÙÜ]) c=U ;; Ñ) c=N ;;
  esac
  [[ -n ${_FONT[$c]:-} ]] || return 1
  f=${_FONT[$c]}
  [[ $c == I && -n $top ]] && f=".#./.#./.#./.#./.#."
  IFS=/ read -ra E_GLYPH <<<"$f"
  w=${#E_GLYPH[0]}
  case $top in
    acute) t="..#." ;; grave) t="#..." ;; dots) t="#.#." ;; tilde) t=".##." ;; *) t="....." ;;
  esac
  [[ $top == dots && $w == 4 ]] && t="#..#"
  E_GLYPH=("${t:0:w}" "${E_GLYPH[@]}")
}

_block_width() {
  local i total=0
  (( ${#_FONT[@]} )) || _font
  _split "$1"
  for i in "${!E_CH[@]}"; do
    if [[ ${E_CH[i]} == " " ]]; then ((total += 3))
    elif _glyph "${E_CH[i]}"; then ((total += ${#E_GLYPH[0]} + 1))
    else ((total += E_CW[i] + 1)); fi
  done
  REPLY=$total
}

_blocks() {
  local i r x a b gap
  local -a ch cw
  _split "$1"; ch=("${E_CH[@]}") cw=("${E_CW[@]}")
  E_ROWS=("" "" "")
  for i in "${!ch[@]}"; do
    if [[ ${ch[i]} == " " ]]; then
      for r in 0 1 2; do E_ROWS[r]+="   "; done
    elif _glyph "${ch[i]}"; then
      for r in 0 1 2; do
        for ((x = 0; x < ${#E_GLYPH[0]}; x++)); do
          a=${E_GLYPH[2*r]:x:1} b=${E_GLYPH[2*r+1]:x:1}
          case $a$b in '##') E_ROWS[r]+="█" ;; '#.') E_ROWS[r]+="▀" ;; '.#') E_ROWS[r]+="▄" ;; *) E_ROWS[r]+=" " ;; esac
        done
        E_ROWS[r]+=" "
      done
    else
      printf -v gap '%*s' "$((cw[i] + 1))" ""
      E_ROWS[0]+=$gap E_ROWS[1]+="${ch[i]} " E_ROWS[2]+=$gap
    fi
  done
}

_heading_big() {
  local lvl=$1 align=$2 color=$3 text=$4 line k s=1 n=1 d=1 nl up pad reset
  local -a rows=(1 3 2 2 2 1 1) num=(1 1 1 3 5 1 3) den=(1 1 1 4 8 1 4)
  _sgr 0; reset=$REPLY
  for ((k = lvl; k < 5 || k == lvl; k++)); do
    s=${rows[k]} n=${num[k]} d=${den[k]}
    _wrap "$(( cols * d / (s * n) ))" _split "$text"
    for line in "${E_LINES[@]}"; do _split "$line"; (( REPLY * s * n > cols * d )) && continue 2; done
    break
  done
  (( k == 5 )) && return 1
  printf -v nl '%*s' "$s" ""; nl=${nl// /$'\n'}
  up=""; (( s > 1 )) && up=$'\e['"$((s - 1))A"
  (( lvl > 1 && lvl < 5 )) && [[ -z ${STYLE_TIGHT:-} ]] && echo
  for line in "${E_LINES[@]}"; do
    if (( d == 1 )); then
      _split "$line"; _pad "$align" "$((REPLY * s))"; pad=$REPLY
      _paint "$line" "$color" "$s"
    else
      _scaled "$line" "$s" "$n" "$d"; line=$REPLY
      _pad "$align" "$E_CELLS"; pad=$REPLY
      if (( lvl == 6 )); then _sgr "3;$color"; else _sgr "1;$color"; fi
      REPLY+=$line$reset
    fi
    printf '%s%s\r%s%s%s' "${nl%?}" "$up" "$pad" "$REPLY" "$nl"
  done
  (( lvl == 1 )) && [[ -z ${STYLE_TIGHT:-} ]] && echo
  return 0
}

_heading() {
  local lvl=$1 align=l color="" opt text line row pad n reset mark="" style="" custom=""
  local OPTIND=1 OPTARG
  shift
  (( lvl <= 2 )) && align=m
  while getopts ":c:a:glmr" opt; do
    case $opt in
      c|a)   _color "$OPTARG"; custom=$REPLY ;;
      g)     custom="38;2;${T[green]}" ;;
      l|m|r) align=$opt ;;
      *)     echo "style: invalid option: -$OPTARG (put -- before text starting with a dash)" >&2; return 1 ;;
    esac
  done
  shift $((OPTIND - 1))
  text=$*
  _sgr 0; reset=$REPLY
  color=$custom
  (( lvl > 2 )) && : "${color:=38;2;${T[h$lvl]}}"

  if (( lvl >= 1 && lvl != 5 )) && [[ -n $text ]] && _big; then
    _heading_big "$lvl" "$align" "$color" "$text" && return 0
  fi

  if (( lvl == 1 )); then
    _wrap "$cols" _block_width "$text"
    n=0
    for line in "${E_LINES[@]}"; do _block_width "$line"; (( REPLY > n )) && n=$REPLY; done
    if (( n - 1 <= cols )); then
      for line in "${E_LINES[@]}"; do
        _block_width "$line"; _pad "$align" "$((REPLY - 1))"; pad=$REPLY
        _blocks "$line"
        for row in "${E_ROWS[@]}"; do
          _paint "$row" "$color" 1; printf '%s%s\n' "$pad" "$REPLY"
        done
      done
      [[ -z ${STYLE_TIGHT:-} ]] && echo
      return 0
    fi
  fi

  case $lvl in
    0) style=${custom:-0} ;;
    2) ;;
    3) style="1;$color" mark="▍ " ;;
    4) style="1;$color" ;;
    5) style=$color ;;
    6) style="3;$color" ;;
  esac
  (( lvl == 2 || lvl == 3 )) && [[ -z ${STYLE_TIGHT:-} ]] && echo
  (( lvl == 1 || lvl == 2 )) && text=${text^^}
  _wrap "$((cols - ${#mark}))" _width "$text"
  n=0
  for line in "${E_LINES[@]}"; do
    _width "$line"; (( REPLY > n )) && n=$REPLY
    _pad "$align" "$((REPLY + ${#mark}))"; pad=$REPLY
    if (( lvl == 1 || lvl == 2 )); then _paint "$line" "$color" 1
    else _sgr "$style"; REPLY+="$mark$line$reset"; fi
    printf '%s%s\n' "$pad" "$REPLY"
  done
  if (( lvl == 1 || lvl == 2 )); then
    (( n > cols )) && n=$cols
    _pad "$align" "$n"; pad=$REPLY
    printf -v row '%*s' "$n" ""; row=${row// /━}
    _paint "$row" "$color" 1
    printf '%s%s\n' "$pad" "$REPLY"
  fi
  return 0
}

h()  { _heading 0 -m "$@"; }
h1() { _heading 1 "$@"; }
h2() { _heading 2 "$@"; }
h3() { _heading 3 "$@"; }
h4() { _heading 4 "$@"; }
h5() { _heading 5 "$@"; }
h6() { _heading 6 "$@"; }

center() { _heading 0 -m -- "$@"; }
right()  { _heading 0 -r -- "$@"; }
left()   { _heading 0 -l -- "$@"; }

_highlight() {
  local s=$1 out="" i c rest tok cmd=1 start=1 n base
  local c_prompt c_cmd c_arg c_flag c_str c_op c_var c_hole c_com R
  _tc prompt; c_prompt=$REPLY;        _tc command 1; c_cmd=$REPLY;  _tc argument; c_arg=$REPLY
  _tc flag; c_flag=$REPLY;            _tc string; c_str=$REPLY;     _tc operator 1; c_op=$REPLY
  _tc variable; c_var=$REPLY;         _tc placeholder 3; c_hole=$REPLY
  _tc muted 3; c_com=$REPLY;          _sgr 0; R=$REPLY
  base=$c_arg
  out="$c_prompt❯$R "
  n=${#s}
  for ((i = 0; i < n; )); do
    c=${s:i:1} rest=${s:i}
    case $c in
      $'\n')
        if (( i > 0 )) && [[ ${s:i-1:1} == \\ ]]; then out+=$'\n  '
        else out+=$'\n'"$c_prompt❯$R "; cmd=1; fi
        start=1; ((i += 1)); continue ;;
      ' '|$'\t') out+=$c; start=1; ((i += 1)); continue ;;
      \\) out+="$R$base${s:i:1}"; ((i += 1))
          [[ ${s:i:1} != $'\n' ]] && { out+=${s:i:1}; ((i += 1)); }
          start=0; continue ;;
      \') tok=${rest:1}; tok="'${tok%%\'*}'"; tok=${rest:0:${#tok}}
          out+="$R$c_str$tok"; ((i += ${#tok})); start=0 cmd=0; continue ;;
      \") if [[ $rest =~ ^\"([^\"\\]|\\.)*\"? ]]; then tok=${BASH_REMATCH[0]}; else tok=$c; fi
          out+="$R$c_str$tok"; ((i += ${#tok})); start=0 cmd=0; continue ;;
      \$) if [[ $rest =~ ^\$(\{[^}]*\}|[A-Za-z_][A-Za-z_0-9]*|[0-9?!#@*$]) ]]; then
            tok=${BASH_REMATCH[0]}; out+="$R$c_var$tok"; ((i += ${#tok})); start=0 cmd=0; continue
          elif [[ $rest == '$('* ]]; then
            out+="$R$c_op\$("; ((i += 2)); start=1 cmd=1; continue
          fi ;;
      '|'|'&'|';'|'('|')')
          out+="$R$c_op$c"; ((i += 1)); start=1; [[ $c != ')' ]] && cmd=1; continue ;;
      '<'|'>')
          if [[ $rest =~ ^\<[^\<\>[:space:]\|\&\;]+\> ]]; then
            tok=${BASH_REMATCH[0]}; out+="$R$c_hole$tok"; ((i += ${#tok})); start=0 cmd=0; continue
          fi
          [[ $rest =~ ^(\<\(|\>\(|[\<\>]+\&?) ]]; tok=${BASH_REMATCH[0]}
          out+="$R$c_op$tok"; ((i += ${#tok})); start=1
          [[ $tok == *'(' ]] && cmd=1; continue ;;
      '#') if (( start )); then
             tok=${rest%%$'\n'*}; out+="$R$c_com$tok"; ((i += ${#tok})); continue
           fi ;;
    esac
    if (( start )); then
      base=$c_arg start=0
      if [[ $c == - ]]; then base=$c_flag
      elif (( cmd )); then
        tok=${rest%%[[:space:]\|\&\;\<\>()]*}
        if [[ $tok =~ ^[A-Za-z_][A-Za-z_0-9]*= ]]; then base=$c_var
        else
          base=$c_cmd
          case $tok in sudo|doas|env|time|nohup|exec|xargs) ;; *) cmd=0 ;; esac
        fi
      fi
    fi
    if [[ $c == / ]]; then out+="$R$c_str/"; else out+="$R$base$c"; fi
    ((i += 1))
  done
  REPLY=$out$R
}

p() { _highlight "$*"; printf '%s\n' "$REPLY"; }

_item() {
  local prefix=$1 hang=$2 text=$3 line first=1 room
  room=$((cols - hang)); (( room > 8 )) || room=8
  _wrap "$room" _width "$text"
  for line in "${E_LINES[@]}"; do
    if (( first )); then printf '%s%s\n' "$prefix" "$line"; first=0
    else printf '%*s%s\n' "$hang" "" "$line"; fi
  done
}

li() {
  local dot
  _tc accent; dot=$REPLY; _sgr 0
  _item "  $dot•$REPLY " 4 "$*"
}

hr() {
  local row
  printf -v row '%*s' "$cols" ""
  row=${row// /${1:-─}}
  if [[ -n ${NO_COLOR:-} ]]; then printf '%s\n' "$row"; return; fi
  _fade "$row"; printf '%s\n' "$REPLY"
}

_fade() {
  local -a a b
  local s=$1 i n=${#1} out="" k f steps=24 at=0 next
  IFS=';' read -ra a <<<"${T[h1_from]}"; IFS=';' read -ra b <<<"${T[h1_to]}"
  for ((i = 0; i < steps; i++)); do
    next=$(( n * (i + 1) / steps )); k=$(( next - at )); (( k > 0 )) || continue
    f=$(( i * 100 / (steps - 1) ))
    _sgr "38;2;$(( a[0] + (b[0]-a[0])*f/100 ));$(( a[1] + (b[1]-a[1])*f/100 ));$(( a[2] + (b[2]-a[2])*f/100 ))"
    out+=$REPLY${s:at:k}; at=$next
  done
  _sgr 0; REPLY=$out$REPLY
}

grad() {
  local align=l line OPTIND=1 opt
  while getopts ":lmr" opt; do case $opt in l|m|r) align=$opt ;; esac; done
  shift $((OPTIND - 1))
  _wrap "$cols" _width "$*"
  for line in "${E_LINES[@]}"; do
    _width "$line"; _pad "$align" "$REPLY"; printf '%s' "$REPLY"
    _paint "$line" "" 1; printf '%s\n' "$REPLY"
  done
}

text() {
  local line
  _inline "$*"; _wrap "$cols" _width "$REPLY"
  for line in "${E_LINES[@]}"; do printf '%s\n' "$line"; done
}

_fill() {
  local n=$(( $2 - $1 ))
  (( n > 0 )) || n=0
  printf -v REPLY '%*s' "$n" ""
}

box() {
  local color="38;2;${T[purple]}" title="" align=l opt OPTIND=1 OPTARG inner top line c R pad w=0 width=0 tw left
  while getopts ":c:t:w:lmr" opt; do
    case $opt in c) _color "$OPTARG"; color=$REPLY ;; t) title=$OPTARG ;; w) width=$OPTARG ;; l|m|r) align=$opt ;; esac
  done
  shift $((OPTIND - 1))
  _sgr "$color"; c=$REPLY; _sgr 0; R=$REPLY
  inner=$(( (width > 0 && width < cols ? width : cols) - 4 )); (( inner > 4 )) || inner=4
  _inline "$*"; _wrap "$inner" _width "$REPLY"
  if (( width == 0 )); then
    for line in "${E_LINES[@]}"; do _width "$line"; (( REPLY > w )) && w=$REPLY; done
    _width "$title"; (( REPLY + 2 > w && REPLY + 2 <= inner )) && w=$((REPLY + 2))
    [[ $align == l ]] && inner=$w || inner=$inner
  fi
  _width "$title"; tw=$REPLY
  if [[ -n $title ]]; then
    _sgr 1; top="─ $REPLY$title$R$c "; printf -v pad '%*s' "$(( inner - tw - 1 > 0 ? inner - tw - 1 : 0 ))" ""
  else top=""; printf -v pad '%*s' "$((inner + 2))" ""; fi
  printf '%s╭%s%s╮%s\n' "$c" "$top" "${pad// /─}" "$R"
  for line in "${E_LINES[@]}"; do
    _width "$line"; w=$REPLY left=0
    case $align in m) left=$(( (inner - w) / 2 )) ;; r) left=$(( inner - w )) ;; esac
    _fill "$((w + left))" "$inner"
    printf '%s│%s %*s%s%s%s %s│%s\n' "$c" "$R" "$left" "" "$line" "$R" "$REPLY" "$c" "$R"
  done
  printf -v pad '%*s' "$((inner + 2))" ""
  printf '%s╰%s╯%s\n' "$c" "${pad// /─}" "$R"
}

_callout() {
  local kind=${1,,} title=$2 body=$3 icon color c R b line
  case $kind in
    tip|hint|success|check|done) icon=💡 color=green ;;
    warning|caution|attention)   icon=⚡ color=yellow ;;
    danger|error|bug|failure)    icon=🔥 color=red ;;
    important|abstract|summary)  icon=🔮 color=purple ;;
    question|help|faq)           icon=👾 color=pink ;;
    example|quote)               icon=🧪 color=blue ;;
    *)                           icon=🛸 color=cyan; kind=${kind:-note} ;;
  esac
  [[ $kind == tip || $kind == hint ]] || [[ $color != green ]] || icon=✅
  _tc "$color"; c=$REPLY; _tc "$color" 1; b=$REPLY; _sgr 0; R=$REPLY
  printf '%s▌%s %s %s%s%s\n' "$c" "$R" "$icon" "$b" "${title:-${kind^}}" "$R"
  [[ -n $body ]] || return 0
  _inline "$body"; _wrap "$((cols - 2))" _width "$REPLY"
  for line in "${E_LINES[@]}"; do printf '%s▌%s %s%s\n' "$c" "$R" "$line" "$R"; done
}

note()    { _callout note "" "$*"; }
tip()     { _callout tip "" "$*"; }
warning() { _callout warning "" "$*"; }
danger()  { _callout danger "" "$*"; }

quote() {
  local c i R line
  _tc accent; c=$REPLY; _sgr 3; i=$REPLY; _sgr 0; R=$REPLY
  _inline "$1" "$i"; _wrap "$((cols - 2))" _width "$i$REPLY"
  for line in "${E_LINES[@]}"; do printf '%s▎%s %s%s\n' "$c" "$R" "$line" "$R"; done
  [[ -n ${2:-} ]] && { _tc muted; printf '%s▎%s %s— %s%s\n' "$c" "$R" "$REPLY" "$2" "$R"; }
  return 0
}

task() {
  local done=0 mark R c
  [[ ${1:-} == -x ]] && { done=1; shift; }
  _sgr 0; R=$REPLY
  if (( done )); then _tc green; mark="  $REPLY✔$R "; _tc muted; c=$REPLY
  else _tc accent; mark="  $REPLY☐$R "; c=""; fi
  _inline "$*" "$c"; _item "$mark" 4 "$c$REPLY$R"
}

badge() {
  local -a tones=(purple green cyan pink yellow blue)
  local i=0 out="" t bg
  for t in "$@"; do
    bg=${tones[i % 6]}; ((i += 1))
    if [[ -n ${NO_COLOR:-} ]]; then out+="[$t] "; continue; fi
    out+=$'\e[38;2;'"${T[$bg]}m▐"$'\e[7m'"$t"$'\e[27m▌\e[0m '
  done
  printf '%s\n' "${out% }"
}

bar() {
  local v=$1 name=${2:-} w full row R d
  [[ $v =~ ^[0-9]+$ ]] || v=0
  (( v > 100 )) && v=100
  _width "$name"; (( REPLY > 0 && REPLY < 14 )) && { _fill "$REPLY" 14; name+=$REPLY; }
  _width "$name"; w=$(( cols - REPLY - 8 )); (( w > 40 )) && w=40; (( w > 4 )) || w=4
  full=$(( w * v / 100 ))
  printf -v row '%*s' "$full" ""; _paint "${row// /█}" "" 1; [[ $full == 0 ]] && REPLY=""
  row=$REPLY; _tc rule; d=$REPLY; _sgr 0; R=$REPLY
  printf -v full '%*s' "$((w - full))" ""
  printf '%s%s%s%s%s %3d%%\n' "${name:+$name  }" "$row" "$d" "${full// /░}" "$R" "$v"
}

_KEYWORDS=" and as async await break case catch class const continue def default del do done elif else end enum except export extends false finally fn for from func function if impl import in interface is lambda let local loop match module mut new nil none not null or package pass private pub public raise return select self set static struct switch then this throw true try type undefined until update use using var void where while with yield create insert table values order group join "

_hl_code() {
  local s=$1 out="" tok prev="" R c_key c_str c_num c_com c_fun c_op
  _tc purple 1; c_key=$REPLY; _tc green; c_str=$REPLY; _tc orange; c_num=$REPLY
  _tc muted 3; c_com=$REPLY; _tc cyan; c_fun=$REPLY; _tc pink; c_op=$REPLY; _sgr 0; R=$REPLY
  while [[ -n $s ]]; do
    if [[ $s =~ ^[[:space:]]+ ]]; then tok=${BASH_REMATCH[0]}; out+=$tok
    elif [[ $s =~ ^(\#|//|--[[:space:]]).* && ( -z $prev || $prev == [[:space:]\;\{\}\)] ) ]]; then tok=${BASH_REMATCH[0]}; out+=$c_com$tok$R
    elif [[ $s =~ ^(\"([^\"\\]|\\.)*\"|\'([^\'\\]|\\.)*\'|\`[^\`]*\`) ]]; then tok=${BASH_REMATCH[0]}; out+=$c_str$tok$R
    elif [[ $s =~ ^[0-9][0-9a-fA-FxX_.]* ]]; then tok=${BASH_REMATCH[0]}; out+=$c_num$tok$R
    elif [[ $s =~ ^[[:alpha:]_][[:alnum:]_]* ]]; then
      tok=${BASH_REMATCH[0]}
      if [[ $_KEYWORDS == *" ${tok,,} "* ]]; then out+=$c_key$tok$R
      elif [[ ${s:${#tok}:1} == '(' ]]; then out+=$c_fun$tok$R
      else out+=$tok; fi
    else tok=${s:0:1}; if [[ $tok == [\=+*/%\<\>!\&\|:@-] ]]; then out+=$c_op$tok$R; else out+=$tok; fi
    fi
    prev=${tok: -1}; s=${s:${#tok}}
  done
  REPLY=$out
}

code() {
  local lang=${1:-} body line c R pad inner l t
  if (( $# > 1 )); then body=${*:2}; else body=$(cat); fi
  _tc rule; c=$REPLY; _tc accent 1; l=$REPLY; _sgr 0; R=$REPLY
  inner=$((cols - 4)); (( inner > 8 )) || inner=8
  t=${lang:-code}; t=${t:0:inner-2}
  printf -v pad '%*s' "$((inner - ${#t} - 1))" ""
  printf '%s╭─ %s%s%s%s %s╮%s\n' "$c" "$l" "$t" "$R" "$c" "${pad// /─}" "$R"
  while IFS= read -r line || [[ -n $line ]]; do
    line=${line//$'\t'/    }
    while :; do
      t=${line:0:inner}; line=${line:inner}
      if [[ $lang =~ ^(text|txt|plain|log|)$ ]]; then REPLY=$t; else _hl_code "$t"; fi
      _width "$t"; _fill "$REPLY" "$inner"; pad=$REPLY
      if [[ $lang =~ ^(text|txt|plain|log|)$ ]]; then REPLY=$t; else _hl_code "$t"; fi
      printf '%s│%s %s%s %s│%s\n' "$c" "$R" "$REPLY" "$pad" "$c" "$R"
      [[ -n $line ]] || break
    done
  done <<<"$body"
  printf -v pad '%*s' "$((inner + 2))" ""
  printf '%s╰%s╯%s\n' "$c" "${pad// /─}" "$R"
}

table() {
  local color="38;2;${T[rule]}" aligns="" opt OPTIND=1 OPTARG row cell i j n=0 r total avail big h c R hd line rule
  local -a rows=() cells=() w=() lines=() parts=()
  local -A grid=()
  while getopts ":c:a:" opt; do case $opt in c) _color "$OPTARG"; color=$REPLY ;; a) aligns=$OPTARG ;; esac; done
  shift $((OPTIND - 1))
  if (( $# )); then rows=("$@"); else mapfile -t rows; fi
  (( ${#rows[@]} )) || return 0
  _sgr "$color"; c=$REPLY; _sgr 0; R=$REPLY; _tc h2 1; hd=$REPLY
  for r in "${!rows[@]}"; do
    row=${rows[r]//'\|'/$'\x01'}; row=${row#"${row%%[![:space:]]*}"}; row=${row%"${row##*[![:space:]]}"}
    row=${row#'|'}; row=${row%'|'}
    IFS='|' read -ra cells <<<"$row|"
    for j in "${!cells[@]}"; do
      cell=${cells[j]//$'\x01'/|}; cell=${cell#"${cell%%[![:space:]]*}"}; cell=${cell%"${cell##*[![:space:]]}"}
      if (( r == 0 )); then _inline "$cell" "$hd"; cell=$hd$REPLY$R; else _inline "$cell"; cell=$REPLY; fi
      grid[$r,$j]=$cell; _width "$cell"
      (( REPLY > ${w[j]:-0} )) && w[j]=$REPLY
      (( j + 1 > n )) && n=$((j + 1))
    done
  done
  for ((j = 0; j < n; j++)); do (( ${w[j]:-0} )) || w[j]=1; done
  avail=$(( cols - 3 * n - 1 )); (( avail >= n )) || avail=$n
  while total=0; for i in "${w[@]}"; do ((total += i)); done; (( total > avail )); do
    big=0; for j in "${!w[@]}"; do (( w[j] > w[big] )) && big=$j; done
    ((w[big] -= 1))
  done
  _rule() {
    local out=$1 k seg
    for ((k = 0; k < n; k++)); do
      printf -v seg '%*s' "$((w[k] + 2))" ""; out+=${seg// /─}
      (( k < n - 1 )) && out+=$2
    done
    printf '%s%s%s%s\n' "$c" "$out" "$3" "$R"
  }
  _rule ╭ ┬ ╮
  for r in "${!rows[@]}"; do
    h=1 parts=()
    for ((j = 0; j < n; j++)); do
      _wrap "${w[j]}" _width "${grid[$r,$j]:-}"
      (( ${#E_LINES[@]} > h )) && h=${#E_LINES[@]}
      for i in "${!E_LINES[@]}"; do grid[$r,$j,$i]=${E_LINES[i]}; done
    done
    for ((i = 0; i < h; i++)); do
      line="$c│$R"
      for ((j = 0; j < n; j++)); do
        cell=${grid[$r,$j,$i]:-}; _width "$cell"; total=$REPLY
        _fill "$total" "${w[j]}"
        case ${aligns:j:1} in
          r) line+=" $REPLY$cell$R $c│$R" ;;
          c|m) big=$(( ${#REPLY} / 2 )); line+=" ${REPLY:0:big}$cell$R${REPLY:big} $c│$R" ;;
          *) line+=" $cell$R$REPLY $c│$R" ;;
        esac
      done
      printf '%s\n' "$line"
    done
    (( r == 0 && ${#rows[@]} > 1 )) && _rule ├ ┼ ┤
  done
  _rule ╰ ┴ ╯
  unset -f _rule
}

_ROWMARKS=(0305 030d 030e 0310 0312 033d 033e 033f 0346 034a 034b 034c 0350 0351 0352 0357 035b 0363 0364 0365 0366 0367 0368 0369 036a 036b 036c 036d 036e 036f 0483 0484 0485 0486 0487 0592 0593 0594 0595 0597 0598 0599 059c 059d 059e 059f 05a0 05a1 05a8 05a9)

_magick() {
  if command -v magick >/dev/null; then REPLY=magick
  elif command -v convert >/dev/null && convert -version 2>/dev/null | grep -q ImageMagick; then REPLY=convert
  else return 1; fi
}

_img_size() {
  local -a b
  if [[ $(head -c 8 -- "$1" | od -An -tx1 | tr -d ' \n') == 89504e470d0a1a0a ]]; then
    read -ra b < <(od -An -tu1 -j16 -N8 -- "$1")
    IMG_W=$(( b[0]<<24 | b[1]<<16 | b[2]<<8 | b[3] )) IMG_H=$(( b[4]<<24 | b[5]<<16 | b[6]<<8 | b[7] )) IMG_PNG=1
    return 0
  fi
  IMG_PNG=0 IMG_W=0 IMG_H=0
  if _magick; then
    if [[ $REPLY == magick ]]; then read -r IMG_W IMG_H < <(magick identify -format '%w %h\n' "${1}[0]" 2>/dev/null)
    else read -r IMG_W IMG_H < <(identify -format '%w %h\n' "${1}[0]" 2>/dev/null); fi
  fi
  [[ ${IMG_W:-} =~ ^[1-9][0-9]*$ && ${IMG_H:-} =~ ^[1-9][0-9]*$ ]] || { IMG_W=16 IMG_H=9; return 1; }
}

_img_kitty() {
  local f=$1 w=$2 h=$3 id data i row mark out="${STYLE_TTY:-/dev/stdout}" tmp="" head
  if (( ! IMG_PNG )); then
    _magick || return 1
    tmp=$(mktemp --suffix=.png) || return 1
    "$REPLY" "${f}[0]" -resize '1600x1600>' "$tmp" 2>/dev/null || { rm -f -- "$tmp"; return 1; }
    f=$tmp
  fi
  id=$(cksum < "$f"); id=$(( (${id%% *} ^ (w * 7919 + h * 104729)) & 0xFFFFFF | 0x010101 ))
  data=$(base64 -w0 < "$f"); [[ -n $tmp ]] && rm -f -- "$tmp"
  {
    head="a=T,U=1,q=2,f=100,i=$id,c=$w,r=$h,"
    while [[ -n $data ]]; do
      if (( ${#data} > 4096 )); then printf '\e_G%sm=1;%s\e\\' "$head" "${data:0:4096}"; data=${data:4096}
      else printf '\e_G%sm=0;%s\e\\' "$head" "$data"; data=""; fi
      head=""
    done
  } >> "$out"
  E_ROWS=()
  for ((i = 0; i < h; i++)); do
    printf -v mark "\\u${_ROWMARKS[i]}"
    printf -v row '%*s' "$((w - 1))" ""
    E_ROWS+=($'\e[38;2;'"$((id >> 16));$((id >> 8 & 255));$((id & 255))m"$'\U10eeee'"$mark"$'\u0305'"${row// /$'\U10eeee'}"$'\e[0m')
  done
}

_img_blocks() {
  local f=$1 w=$2 h=$3
  E_ROWS=()
  if [[ -f $f.ans && $w -ge 60 ]]; then mapfile -t E_ROWS < "$f.ans"; IMG_COLS=60; return 0; fi
  if command -v chafa >/dev/null; then
    mapfile -t E_ROWS < <(chafa -f symbols -c full --animate off -s "${w}x${h}" -- "$f" 2>/dev/null | sed $'s/\e\\[?25[hl]//g')
  elif _magick; then
    mapfile -t E_ROWS < <("$REPLY" "${f}[0]" -resize "${w}x$((h * 2))!" -background "${STYLE_BG:-#0d0b16}" -alpha remove -depth 8 rgb:- 2>/dev/null \
      | od -An -v -tu1 -w$((w * 3)) | awk '
        NR % 2 { split($0, up, " "); next }
        { out = ""; for (i = 1; i < NF; i += 3)
            out = out "\033[38;2;" up[i] ";" up[i+1] ";" up[i+2] ";48;2;" $i ";" $(i+1) ";" $(i+2) "m▀"
          print out "\033[0m" }')
  elif [[ -f $f.ans ]]; then mapfile -t E_ROWS < "$f.ans"; IMG_COLS=60; return 0
  else return 1; fi
  (( ${#E_ROWS[@]} ))
}

find_image() {
  local f=$1 d dir=${LIMBIC_IMAGES:-${NOTAS_IMG:-${CFG[images]}}}
  [[ -n $dir ]] || dir=$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/img
  [[ $f == '~/'* ]] && f=$HOME/${f#'~/'}
  for d in "" "${STYLE_NOTE_DIR:-$(dirname -- "$0")}/" "$dir/"; do
    [[ -f $d$f ]] && { REPLY=$d$f; return 0; }
  done
  return 1
}

show() {
  local f file align=m width=0 caption="" opt OPTIND=1 OPTARG w h max row mode=${STYLE_IMG:-auto} c R IMG_W IMG_H IMG_PNG IMG_COLS
  while getopts ":w:t:lmr" opt; do case $opt in w) width=$OPTARG ;; t) caption=$OPTARG ;; l|m|r) align=$opt ;; esac; done
  shift $((OPTIND - 1))
  [[ $width =~ ^[0-9]+$ ]] || width=0
  _tc muted 3; c=$REPLY; _sgr 0; R=$REPLY
  for file in "$@"; do
    if ! find_image "$file"; then _tc red; printf '%s🌆 image not found: %s%s\n' "$REPLY" "$file" "$R"; continue; fi
    f=$REPLY
    _img_size "$f"
    max=$((cols - 2)); (( max > 0 )) || max=1
    w=$width; (( w > 0 )) || w=$(( IMG_W / 9 > 64 ? 64 : (IMG_W / 9 < 12 ? 12 : IMG_W / 9) ))
    (( w > max )) && w=$max
    h=$(( (w * IMG_H + IMG_W) / (IMG_W * 2) )); (( h > 0 )) || h=1
    if (( h > 24 && width == 0 )); then w=$(( w * 24 / h )) h=24; fi
    (( h > 50 )) && { w=$(( w * 50 / h )); h=50; }
    (( w > 0 )) || w=1
    IMG_COLS=$w
    if [[ $mode == none || -n ${NO_COLOR:-} ]]; then E_ROWS=("🌆 $f"); _width "${E_ROWS[0]}"; IMG_COLS=$REPLY
    elif [[ $mode == kitty || ( $mode == auto && ${TERM:-} == xterm-kitty && -z ${TMUX:-} && -t 1 ) ]] && _img_kitty "$f" "$w" "$h"; then :
    elif _img_blocks "$f" "$w" "$h"; then _width "${E_ROWS[0]}"; IMG_COLS=$REPLY
    else E_ROWS=("🌆 ${f##*/}  (use kitty, or install chafa, to see it here)"); _width "${E_ROWS[0]}"; IMG_COLS=$REPLY
    fi
    _pad "$align" "$IMG_COLS"; opt=$REPLY
    for row in "${E_ROWS[@]}"; do printf '%s%s\n' "$opt" "$row"; done
    if [[ -n $caption ]]; then _width "$caption"; _pad "$align" "$REPLY"; printf '%s%s%s%s\n' "$REPLY" "$c" "$caption" "$R"; fi
  done
  return 0
}

_inline() {
  local s=$1 base=${2:-} out="" run prev=" " tok="" url c_code c_link c_tag c_muted R
  _tc string; c_code=$REPLY; _tc link 4; c_link=$REPLY; _tc accent; c_tag=$REPLY
  _tc muted; c_muted=$REPLY; _sgr 0; R=$REPLY
  while [[ -n $s ]]; do
    run=${s%%[\\\`*_~=\[#]*}
    if [[ -n $run ]]; then out+=$run prev=${run: -1}; s=${s:${#run}}; continue; fi
    if [[ $s =~ ^\\([][\\\`*_~#!()\{\}.+-]) ]]; then
      out+=${BASH_REMATCH[1]}; s=${s:2}
    elif [[ $s =~ ^\`([^\`]+)\` ]]; then
      tok=${BASH_REMATCH[0]}; out+="$R$c_code${BASH_REMATCH[1]}$R$base"; s=${s:${#tok}}
    elif [[ $s =~ ^\*\*([^*]+)\*\* || ( $prev == [[:space:]\(] && $s =~ ^__([^_]+)__ ) ]]; then
      tok=${BASH_REMATCH[0]}; s=${s:${#tok}}; _sgr 1; run=$REPLY
      _inline "${BASH_REMATCH[1]}" "$base$run"; out+="$run$REPLY$R$base"
    elif [[ $s =~ ^\*([^*[:space:]][^*]*)\* || ( $prev == [[:space:]\(] && $s =~ ^_([^_[:space:]][^_]*)_ ) ]]; then
      tok=${BASH_REMATCH[0]}; s=${s:${#tok}}; _sgr 3; run=$REPLY
      _inline "${BASH_REMATCH[1]}" "$base$run"; out+="$run$REPLY$R$base"
    elif [[ $s =~ ^==([^=]+)== ]]; then
      tok=${BASH_REMATCH[0]}; _tc accent 7; out+="$REPLY${BASH_REMATCH[1]}$R$base"; s=${s:${#tok}}
    elif [[ $s =~ ^~~([^~]+)~~ ]]; then
      tok=${BASH_REMATCH[0]}; _sgr 9; out+="$c_muted$REPLY${BASH_REMATCH[1]}$R$base"; s=${s:${#tok}}
    elif [[ $s =~ ^\[\[([^][]+)\]\] ]]; then
      tok=${BASH_REMATCH[0]}; out+="$R$c_link${BASH_REMATCH[1]##*|}$R$base"; s=${s:${#tok}}
    elif [[ $s =~ ^\[([^][]+)\]\(([^()[:space:]]+)\) ]]; then
      tok=${BASH_REMATCH[0]} url=${BASH_REMATCH[2]}
      out+="$R$c_link${BASH_REMATCH[1]}$R$c_muted ($url)$R$base"; s=${s:${#tok}}
    elif [[ $prev == [[:space:]] && $s =~ ^#[[:alpha:]][[:alnum:]_/-]* ]]; then
      tok=${BASH_REMATCH[0]}; out+="$R$c_tag$tok$R$base"; s=${s:${#tok}}
    else out+=${s:0:1}; tok=${s:0:1}; s=${s:1}; fi
    prev=${tok: -1}
    [[ -n $prev ]] || prev=x
  done
  REPLY=$out
}

_MD_IMAGE='^[[:space:]]*!\[([^]]*)\]\(([^)]+)\)[[:space:]]*$'
_MD_EMBED='^[[:space:]]*!\[\[()([^]]+)\]\][[:space:]]*$'

md() {
  local line fence="" lang="" block="" n=0 front=0 lead R c_muted c_accent c_ok c_str STYLE_TIGHT=1
  local -a rows=() held=(); local at=0 aligns cell call="" title=""
  local STYLE_NOTE_DIR=${2:-${STYLE_NOTE_DIR:-$(dirname -- "${1:-.}")}}
  _sgr 0; R=$REPLY; _tc muted; c_muted=$REPLY; _tc accent; c_accent=$REPLY
  _tc green; c_ok=$REPLY; _tc string; c_str=$REPLY
  mapfile -t held < "${1:-/dev/stdin}"
  while (( at < ${#held[@]} )); do
    line=${held[at]}; ((at += 1, n += 1))
    line=${line//[$'\x01'-$'\x08'$'\x0b'-$'\x1f'$'\x7f']/}
    if (( n == 1 )) && [[ $line == --- ]]; then front=1; continue; fi
    if (( front )); then
      if [[ $line == --- ]]; then front=0
      elif [[ $line =~ ^([[:alnum:]_-]+):[[:space:]]*(.*)$ ]]; then printf '%s%s%s  %s\n' "$c_muted" "${BASH_REMATCH[1]}" "$R" "${BASH_REMATCH[2]}"
      else printf '%s%s%s\n' "$c_muted" "$line" "$R"; fi
      continue
    fi
    if [[ -n $fence ]]; then
      if [[ $line =~ ^[[:space:]]*"$fence"[[:space:]]*$ ]]; then
        if [[ $lang =~ ^(bash|sh|zsh|fish|shell|console)$ ]]; then [[ -n $block ]] && p "${block%$'\n'}"
        else code "$lang" "${block%$'\n'}"; fi
        fence="" block=""
      elif [[ $lang =~ ^(bash|sh|zsh|fish|shell|console)$ ]]; then
        [[ $lang == console ]] && line=${line#'$ '}
        [[ -n $line ]] && block+=$line$'\n'
      else block+=$line$'\n'; fi
    elif [[ $line =~ ^[[:space:]]*(\`\`\`|~~~)[[:space:]]*([[:alnum:]_+-]*) ]]; then
      fence=${BASH_REMATCH[1]} lang=${BASH_REMATCH[2],,} block=""
    elif [[ $line =~ ^(#{1,6})[[:space:]]+(.*)$ ]]; then
      lead=${#BASH_REMATCH[1]} line=${BASH_REMATCH[2]}
      [[ $line =~ ^(.*[^#[:space:]])[[:space:]]+#+[[:space:]]*$ ]] && line=${BASH_REMATCH[1]}
      line=${line//'**'/}; line=${line//\`/}; line=${line//'[['/}; line=${line//']]'/}
      "h$lead" -- "$line"
    elif [[ $line =~ ^[[:space:]]*(-{3,}|\*{3,}|_{3,})[[:space:]]*$ ]]; then hr
    elif [[ $line =~ ^\>[[:space:]]?\[!([[:alpha:]]+)\][+-]?[[:space:]]*(.*)$ ]]; then
      call=${BASH_REMATCH[1]} title=${BASH_REMATCH[2]} block=""
      while (( at < ${#held[@]} )) && [[ ${held[at]} =~ ^\>[[:space:]]?(.*)$ ]]; do block+=${block:+$'\n'}${BASH_REMATCH[1]//$'\e'/}; ((at += 1)); done
      _callout "$call" "$title" "$block"; block=""
    elif [[ $line =~ ^\>[[:space:]]?(.*)$ ]]; then quote "${BASH_REMATCH[1]}"
    elif [[ $line =~ $_MD_IMAGE || $line =~ $_MD_EMBED ]]; then
      title=${BASH_REMATCH[1]} call=${BASH_REMATCH[2]} lead=0
      [[ $call =~ ^(.*)\|([0-9]+)$ ]] && { call=${BASH_REMATCH[1]}; lead=$(( BASH_REMATCH[2] / 9 )); }
      if [[ $call == *://* ]]; then _inline "[${title:-image}]($call)"; printf '🌆 %s\n' "$REPLY"
      else show -w "$lead" -t "$title" -- "${call//%20/ }"; fi
    elif [[ $line =~ ^([[:space:]]*)[-*+][[:space:]]+\[([ xX])\][[:space:]]+(.*)$ ]]; then
      lead=${BASH_REMATCH[1]//$'\t'/  }
      if [[ ${BASH_REMATCH[2]} == " " ]]; then _inline "${BASH_REMATCH[3]}"; _item "  $lead$c_muted☐$R " "$((${#lead} + 4))" "$REPLY"
      else _inline "${BASH_REMATCH[3]}" "$c_muted"; _item "  $lead$c_ok✔$R $c_muted" "$((${#lead} + 4))" "$REPLY$R"; fi
    elif [[ $line =~ ^([[:space:]]*)[-*+][[:space:]]+(.*)$ ]]; then
      lead=${BASH_REMATCH[1]//$'\t'/  }; _inline "${BASH_REMATCH[2]}"
      _item "  $lead$c_accent•$R " "$((${#lead} + 4))" "$REPLY"
    elif [[ $line =~ ^([[:space:]]*)([0-9]+)[.\)][[:space:]]+(.*)$ ]]; then
      lead=${BASH_REMATCH[1]//$'\t'/  } lang=${BASH_REMATCH[2]}; _inline "${BASH_REMATCH[3]}"
      _item "  $lead$c_accent$lang.$R " "$((${#lead} + ${#lang} + 4))" "$REPLY"
    elif [[ $line == *'|'* && ${held[at]:-} =~ ^[[:space:]]*\|?[[:space:]:|-]*-[[:space:]:|-]*$ && ${held[at]} == *'|'* ]]; then
      rows=("$line") aligns=""
      block=${held[at]}; block=${block//[[:space:]]/}; block=${block#'|'}; block=${block%'|'}
      while IFS= read -r cell; do
        case $cell in :*:) aligns+=c ;; *:) aligns+=r ;; *) aligns+=l ;; esac
      done <<<"${block//'|'/$'\n'}"
      block=""; ((at += 1))
      while (( at < ${#held[@]} )) && [[ ${held[at]} == *'|'* ]]; do rows+=("${held[at]//[$'\x01'-$'\x1f']/}"); ((at += 1)); done
      table -a "$aligns" -- "${rows[@]}"
    elif [[ -z ${line//[[:space:]]/} ]]; then echo
    else _inline "$line"; _item "" 0 "$REPLY$R"; fi
  done
  if [[ -n $block ]]; then
    if [[ $lang =~ ^(bash|sh|zsh|fish|shell|console)$ ]]; then p "${block%$'\n'}"; else code "$lang" "${block%$'\n'}"; fi
  fi
  return 0
}

_args() {
  local s=$1 cur="" has=0 c
  ARGV=()
  while [[ -n $s ]]; do
    c=${s:0:1}
    case $c in
      [[:space:]]) (( has )) && ARGV+=("$cur"); cur="" has=0; s=${s:1} ;;
      \') s=${s:1}; [[ $s == *\'* ]] || return 1
          cur+=${s%%\'*}; s=${s#*\'}; has=1 ;;
      \") s=${s:1}; has=1
          while [[ $s != \"* ]]; do
            [[ -n $s ]] || return 1
            if [[ ${s:0:2} == $'\\\n' ]]; then s=${s:2}
            elif [[ $s == \\[\"\\\$\`]* ]]; then cur+=${s:1:1}; s=${s:2}; else cur+=${s:0:1}; s=${s:1}; fi
          done
          s=${s:1} ;;
      \\) if [[ ${s:1:1} == $'\n' ]]; then s=${s:2}; else cur+=${s:1:1}; s=${s:2}; has=1; fi ;;
      \;) break ;;
      '#') (( has )) || break; cur+=$c; s=${s:1} ;;
      *)  cur+=$c; s=${s:1}; has=1 ;;
    esac
  done
  (( has )) && ARGV+=("$cur")
  return 0
}

is_styled() {
  local head
  IFS= read -r -d '' -n 4096 head < "$1" 2>/dev/null
  [[ $head == '#!'* && $head =~ (source|\.)[[:space:]][^$'\n']*(STYLE|ESTILO|style|estilo) ]]
}

preview_styled() {
  local line acc="" name muted doc="" end="" STYLE_NOTE_DIR=${STYLE_NOTE_DIR:-$(dirname -- "$1")}
  _tc muted; muted=$REPLY
  while IFS= read -r line || [[ -n $line ]]; do
    if [[ -n $end ]]; then
      if [[ $line == "$end" ]]; then "$name" "${ARGV[@]}" <<<"${doc%$'\n'}" 2>/dev/null; end="" doc=""
      else doc+=$line$'\n'; fi
      continue
    fi
    if [[ -z $acc ]]; then
      [[ $line == '#!'* || $line =~ ^[[:space:]]*(source|\.)[[:space:]] ]] && continue
      [[ -z ${line//[[:space:]]/} ]] && { echo; continue; }
    fi
    acc+=${acc:+$'\n'}$line
    [[ $line == *\\ && $line != *\\\\ ]] && continue
    if [[ $acc =~ ^[[:space:]]*(h[1-6]?|p|li|hr|center|left|right|show|echo|grad|text|box|note|tip|warning|danger|quote|task|badge|bar|code|table)([[:space:]]|$) ]]; then
      name=${BASH_REMATCH[1]}
      if [[ $acc =~ ^(.*)\<\<-?[[:space:]]*[\'\"]?([[:alnum:]_]+)[\'\"]?[[:space:]]*$ ]]; then
        end=${BASH_REMATCH[2]}; _args "${BASH_REMATCH[1]#*"$name"}"; acc=""; continue
      fi
      _args "${acc#*"$name"}" || continue
      case $name in
        echo) [[ ${ARGV[0]:-} == -[en]* ]] && ARGV=("${ARGV[@]:1}"); printf '%s\n' "${ARGV[*]}" ;;
        *)    "$name" "${ARGV[@]}" 2>/dev/null ;;
      esac
    else _sgr 0; printf '%s%s%s\n' "$muted" "$acc" "$REPLY"; fi
    acc=""
  done < "$1"
  [[ -n $acc ]] && printf '%s\n' "$acc"
  return 0
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  exec bash "$STYLE_DIR/../examples/style_showcase"
fi
