#!/usr/bin/env bash

declare -ga EMO=() EMN=() EMG=() EMG_AT=()

tui_open() {
  exec 3>/dev/tty 4</dev/tty
  TUI_STTY=$(stty -g <&4)
  stty -echo -icanon -ixon -isig intr undef quit undef susp undef min 1 time 0 <&4
}

tui_close() { stty "$TUI_STTY" <&4 2>/dev/null; }

tui_enter() {
  local r=""
  printf '\e[?1049h\e[?25l\e[?7l\e[?1002h\e[?1006h\e[0m\e[2J' >&3
  LAST_MOUSE=1
  [[ -n ${VS_WIDTH:-} ]] && return 0
  printf '\e[1;1H\u2697\ufe0f\e[6n' >&3
  IFS= read -rsd R -t 0.4 -u4 r
  [[ $r == *';2' ]] && VS_WIDTH=1 || VS_WIDTH=2
  printf '\e[2J' >&3
}

tui_mouse() {
  local want=$MOUSE
  (( READER )) && want=$RMOUSE
  [[ $want == "$LAST_MOUSE" ]] && return 0
  LAST_MOUSE=$want
  if (( want )); then F+=$'\e[?1002h\e[?1006h'; else F+=$'\e[?1006l\e[?1002l'; fi
}
tui_leave() { printf '\e[?1006l\e[?1002l\e[?7h\e[0m\e[?25h\e[?1049l' >&3; }

tui_suspend() { tui_leave; tui_close; printf '\e[2J\e[H' >&3; }
tui_resume()  { stty -echo -icanon -ixon -isig intr undef quit undef susp undef min 1 time 0 <&4; tui_enter; }

tui_size() {
  read -r T_R T_C < <(stty size <&4)
  (( ${T_R:-0} > 0 )) || T_R=24
  (( ${T_C:-0} > 0 )) || T_C=80
}

tui_key() {
  local c seq="" b x y
  KEY="" MX=0 MY=0
  IFS= read -rsN1 -t "${1:-60}" -u4 c || return 1
  case $c in
    $'\e')
      IFS= read -rsN1 -t 0.05 -u4 c || { KEY=esc; return 0; }
      if [[ $c != '[' && $c != O ]]; then KEY=alt-$c; return 0; fi
      while IFS= read -rsN1 -t 0.5 -u4 c; do seq+=$c; [[ $c == [A-Za-z~] ]] && break; done
      case $seq in
        A) KEY=up ;; B) KEY=down ;; C) KEY=right ;; D) KEY=left ;;
        H|1~|7~) KEY=home ;; F|4~|8~) KEY=end ;; 5~) KEY=pgup ;; 6~) KEY=pgdn ;; 3~) KEY=del ;; Z) KEY=backtab ;;
        \<*)
          IFS=';' read -r b x y <<<"${seq#<}"
          MX=$x MY=${y%[Mm]}
          case $b in 64) KEY=wheelup ;; 65) KEY=wheeldown ;; 0) [[ $seq == *M ]] && KEY=click || KEY=release ;; 32) KEY=drag ;; *) KEY=none ;; esac ;;
        *) KEY=none ;;
      esac ;;
    $'\n'|$'\r') KEY=enter ;;
    $'\t') KEY=tab ;;
    $'\x7f'|$'\b') KEY=backspace ;;
    $'\x05') KEY=ctrl-e ;; $'\x04') KEY=ctrl-d ;; $'\x15') KEY=ctrl-u ;; $'\x17') KEY=ctrl-w ;; $'\x06') KEY=pgdn ;; $'\x02') KEY=pgup ;; $'\x03') KEY=ctrl-c ;;
    ' ') KEY=space ;;
    [[:cntrl:]]) KEY=none ;;
    *) KEY=$c ;;
  esac
}

tui_clip() {
  local s=$1 w=$2 i n=0 out=""
  (( w > 0 )) || { REPLY=""; return; }
  _width "$s"
  if (( REPLY == w )); then REPLY=$s; return; fi
  if (( REPLY < w )); then printf -v i '%*s' "$((w - REPLY))" ""; REPLY=$s$i; return; fi
  _split "$s"
  for i in "${!E_CH[@]}"; do
    (( n + E_CW[i] > w - 1 )) && break
    out+=${E_CH[i]}; ((n += E_CW[i]))
  done
  printf -v i '%*s' "$((w - n - 1))" ""
  REPLY="$out$rs$dm…$rs$i"
}

tui_at() { F+=$'\e['"$1;$2H"; }

tui_flush() { printf '\e[?2026h%s\e[?2026l' "$F" >&3; F=""; }

tui_frame() {
  local y=$1 x=$2 h=$3 w=$4 title=$5 on=$6 line pad i left right tw
  _width "$title"; tw=$REPLY
  if (( tw > w - 6 )); then tui_clip "$title" $((w - 6)); title=$REPLY tw=$((w - 6)); fi
  printf -v pad '%*s' "$((w - 2))" ""; pad=${pad// /─}
  if (( on )); then
    _tc h1_from; left=$REPLY; _tc h1_to; right=$REPLY
    _fade "╭$pad╮"; tui_at "$y" "$x"; F+=$REPLY
    _fade "╰$pad╯"; tui_at $((y + h - 1)) "$x"; F+=$REPLY
  else
    _tc rule; left=$REPLY right=$REPLY
    tui_at "$y" "$x"; F+="$left╭$pad╮"
    tui_at $((y + h - 1)) "$x"; F+="╰$pad╯$rs"
  fi
  if [[ -n $title ]]; then tui_at "$y" $((x + 2)); F+=" $title$rs "; fi
  for ((i = 1; i < h - 1; i++)); do
    tui_at $((y + i)) "$x"; F+="$left│"
    tui_at $((y + i)) $((x + w - 1)); F+="$right│"
  done
  F+=$rs
}

tui_ramp() {
  local i
  RAMP=()
  for ((i = 0; i < 40; i++)); do _gradient "$i" 40; RAMP+=("$REPLY"); done
}

tui_shine() {
  local s=$1 i k out="" last=-1
  for ((i = 0; i < ${#s}; i++)); do
    k=$(( (i + ${2:-0}) % 78 )); (( k > 39 )) && k=$((78 - k)); (( k > 39 )) && k=39
    if [[ ${s:i:1} != " " && $k != "$last" ]]; then out+=${RAMP[k]}; last=$k; fi
    out+=${s:i:1}
  done
  REPLY=$out$rs
}

tui_logo() {
  local i
  if (( HEAD == 4 )); then
    for i in 0 1 2; do tui_shine "${LOGO[i]}" "$PHASE"; tui_at $((i + 1)) 3; F+=$REPLY; done
  else tui_shine "▌ limbic ▐" "$PHASE"; tui_at 1 2; F+=$REPLY; fi
}

tui_header() {
  local info row
  tui_at 1 1; F+=$'\e[2K'
  (( HEAD == 4 )) && { tui_at 2 1; F+=$'\e[2K'; tui_at 3 1; F+=$'\e[2K'; tui_at 4 1; F+=$'\e[2K'; }
  tui_logo
  if (( HEAD == 4 )); then
    info="$bl${#NOTES[@]}$rs$dm notes  $rs$bl$DIR_COUNT$rs$dm folders  $rs$bl$TAG_COUNT$rs$dm tags$rs"
    _width "$info"; tui_at 1 $((T_C - REPLY - 1)); F+=$info
    info="$dm🎨 ${CFG[theme]}$rs"; [[ ${CFG[git]} == on ]] && info="${g}●$rs$dm git  $rs$info"
    _width "$info"; tui_at 2 $((T_C - REPLY - 1)); F+=$info
    printf -v info "$dm%(%a %d %b · %H:%M)T$rs" -1
    _width "$info"; tui_at 3 $((T_C - REPLY - 1)); F+=$info
  elif (( T_C > 50 )); then
    info="$dm${#NOTES[@]} notes · 🎨 ${CFG[theme]}$rs"
    _width "$info"; tui_at 1 $((T_C - REPLY - 1)); F+=$info
  fi
}

tui_hints() {
  local -a keys
  local i out="" n=0 chip w kind=${S_KIND[SIDE]:-}
  tui_at "$T_R" 1; F+=$'\e[0m\e[2K'
  if [[ -n $TOAST ]]; then
    _width "$TOAST"; w=$REPLY; (( w > T_C - 4 )) && { tui_clip "$TOAST" $((T_C - 4)); TOAST=$REPLY; w=$((T_C - 4)); }
    tui_at "$T_R" $(( (T_C - w) / 2 + 1 )); F+=$TOAST$rs; return
  fi
  if (( SEL_ON && ! VIS )); then keys=(y copy "Ctrl-C" copy esc clear)
  elif (( VIS )); then keys=("↑↓" "$( ((VIS == 1)) && echo "choose a line" || echo "extend")" space "start here" y copy esc cancel)
  elif (( TYPING )); then keys=(type "to filter" "↵" done esc clear)
  elif (( READER )); then keys=("↑↓" scroll v "select lines" y "copy command" Y "copy all" e edit o links b back "?" help)
  elif (( JOURNAL )); then keys=("←↑↓→" day "PgUp PgDn" month "↵" "$( [[ -n $CURRENT ]] && echo read || echo write)" e edit + "add a line" m mood a "all pages" . today esc back)
  elif (( FOCUS == 0 )); then
    case $kind in
      dir) keys=("↵" open i emoji c "new folder" R rename d delete J journal "?" help q quit) ;;
      journal) keys=("↵" "open the calendar" + capture c "new folder" "?" help q quit) ;;
      *) keys=("↵" open c "new folder" J journal t theme "?" help q quit) ;;
    esac
  elif (( FOCUS == 2 )); then keys=("↑↓" scroll "↵" "full screen" drag "or v to select" y "copy command" e edit "?" help q quit)
  else keys=("↵" read / find + capture n new e edit y copy m move d trash J journal t theme "?" help q quit); fi
  _tc accent 1; chip=$REPLY
  for ((i = 0; i < ${#keys[@]}; i += 2)); do
    w=$(( ${#keys[i]} + ${#keys[i+1]} + 1 ))
    (( n + w + (n ? 3 : 0) > T_C - 2 )) && break
    (( n )) && { out+="   "; ((n += 3)); }
    out+="$chip${keys[i]}$rs $dm${keys[i+1]}$rs"; ((n += w))
  done
  tui_at "$T_R" $(( (T_C - n) / 2 + 1 )); F+=$out
}

tui_layout() {
  tui_size
  HEAD=1; (( T_R >= 30 && T_C >= 80 )) && HEAD=4
  Y=$((HEAD + 1)); H=$((T_R - HEAD - 1))
  WIDE=0; (( T_C >= 100 )) && WIDE=1
  if (( WIDE )); then
    W1=$(( T_C / 5 )); (( W1 > 30 )) && W1=30
    W2=$(( T_C * 27 / 100 )); (( W2 > 46 )) && W2=46
    X1=1 X2=$((W1 + 1)) X3=$((W1 + W2 + 1)) W3=$((T_C - W1 - W2))
  elif (( T_C >= 64 )); then
    W1=$(( T_C * 2 / 5 )) W2=$(( T_C * 2 / 5 )) X1=1 X2=1 X3=$((W2 + 1)) W3=$((T_C - W2))
  else W1=$T_C W2=$T_C X1=1 X2=1 X3=0 W3=0; fi
  RX=1 RW=$((T_C + 1))
}

tui_side_dir() {
  local rel=${1//[!\/]/} k
  icon_for "$notes_dir/$1/x"
  printf -v k '%*s' "$((${#rel} * 2))" ""
  S_KIND+=(dir) S_VAL+=("$1") S_TEXT+=("$k$REPLY ${1##*/}") S_N+=("${count[$1]:-0}")
}

tui_side_load() {
  local f d k n
  local -A count=() tagged=()
  local -a dirs
  S_KIND=(all) S_VAL=("") S_TEXT=("✨ ${bl}Everything$rs") S_N=("${#NOTES[@]}")
  mapfile -t dirs < <(list_dirs | grep -v '^\*/' | tr / '\001' | sort | tr '\001' /)
  DIR_COUNT=${#dirs[@]}
  for f in "${NOTES[@]}"; do
    d=${f#"$notes_dir"/}
    while [[ $d == */* ]]; do d=${d%/*}; count[$d]=$(( ${count[$d]:-0} + 1 )); done
  done
  S_KIND+=(journal) S_VAL+=("$journal_rel") S_TEXT+=("📔 Journal") S_N+=("${#JDAYS[@]}")
  for d in "${dirs[@]}"; do [[ $d == "$journal_rel"/* ]] && tui_side_dir "$d"; done
  if [[ -f $inbox ]]; then
    S_KIND+=(inbox) S_VAL+=("$inbox") S_TEXT+=("📥 Inbox")
    S_N+=("$(grep -c '^- ' -- "$inbox" 2>/dev/null)")
  fi
  for d in "${dirs[@]}"; do
    [[ $d == "$journal_rel" || $d == "$journal_rel"/* ]] || tui_side_dir "$d"
  done
  TAG_COUNT=0
  while read -r n k; do
    [[ -n $k ]] || continue
    (( TAG_COUNT == 0 )) && { S_KIND+=(none) S_VAL+=("") S_TEXT+=("") S_N+=(""); }
    S_KIND+=(tag) S_VAL+=("$k") S_TEXT+=("$hl#$rs$k") S_N+=("$n"); ((TAG_COUNT += 1))
  done < <(printf '%s\n' "$TAGS" | cut -f1 | sort | uniq -c | sort -k1,1nr -k2)
}

tui_load() {
  local -a rows
  local keep=${CURRENT:-}
  dir_to_search=$notes_dir FIND_ARGS=()
  if (( RECENT )); then
    mapfile -t NOTES < <(find -H "$notes_dir" \( -name .git -o -name .trash -o -name .obsidian \) -prune -o -type f ! -name '.categories.conf*' ! -name '*.png.ans' -printf '%T@\t%p\n' 2>/dev/null | sort -rn | cut -f2-)
  else mapfile -t NOTES < <(find_notes); fi
  TAGS=$(note_tags)
  ICON=(); CONF_NOTES=(); load_categories quiet
  journal_index
  tui_side_load
  (( SIDE >= ${#S_KIND[@]} )) && SIDE=0
  LABELS=()
  CURRENT=$keep
  tui_filter keep
}

tui_filter() {
  local f rel k hit kind=${S_KIND[SIDE]} val=${S_VAL[SIDE]} i
  local -a words
  local -A tagged=()
  VIEW=()
  read -ra words <<<"${QUERY,,}"
  if [[ $kind == tag ]]; then while IFS=$'\t' read -r k f; do [[ $k == "$val" ]] && tagged[$f]=1; done <<<"$TAGS"; fi
  for f in "${NOTES[@]}"; do
    rel=${f#"$notes_dir"/}
    case $kind in
      dir)   [[ $rel == "$val"/* ]] || continue ;;
      tag)   [[ -n ${tagged[$f]:-} ]] || continue ;;
      inbox) [[ $f == "$val" ]] || continue ;;
      journal) [[ $rel == "$val"/* ]] || continue ;;
    esac
    [[ -n $INSIDE && -z ${FOUND[$f]:-} ]] && continue
    hit=1; rel=${rel,,}
    for k in "${words[@]}"; do [[ $rel == *"$k"* || ${rel//_/ } == *"$k"* ]] || { hit=0; break; }; done
    (( hit )) && VIEW+=("$f")
  done
  if [[ ${1:-} == keep && -n ${CURRENT:-} ]]; then
    for i in "${!VIEW[@]}"; do [[ ${VIEW[i]} == "$CURRENT" ]] && { SEL=$i; break; }; done
  else SEL=0 TOP=0; fi
  (( SEL >= ${#VIEW[@]} )) && SEL=$(( ${#VIEW[@]} ? ${#VIEW[@]} - 1 : 0 ))
  tui_current
}

tui_current() {
  local f=${VIEW[SEL]:-}
  (( JOURNAL )) && { journal_file "$J_DAY"; f=$REPLY; [[ -f $f ]] || f=""; }
  if [[ $f != "${CURRENT:-}" || -z $f ]]; then CURRENT=$f PV_TOP=0; tui_unselect; fi
  STALE=1
}

tui_row_side() {
  local i=$1 num text bg=$rs row
  row=$((Y + 1 + i - S_TOP))
  (( i == SIDE && i < ${#S_KIND[@]} )) && { _sgr "48;2;${T[select]};38;2;${T[text]}"; bg=$rs$REPLY; }
  printf -v text '%*s' "$((W1 - 2))" ""
  tui_at "$row" $((X1 + 1)); F+=$bg$text
  if (( i < ${#S_KIND[@]} )); then
    num=${S_N[i]}
    tui_clip "${S_TEXT[i]}" $((W1 - 5 - ${#num})); text=$REPLY
    tui_at "$row" $((X1 + 2)); F+=${text//"$rs"/"$bg"}
    tui_at "$row" $((X1 + W1 - 3 - ${#num})); F+=" $dm$num"
  fi
  F+=$rs
}

tui_draw_side() {
  local row
  (( SIDE < S_TOP )) && S_TOP=$SIDE
  (( SIDE >= S_TOP + H - 2 )) && S_TOP=$((SIDE - H + 3))
  tui_frame "$Y" "$X1" "$H" "$W1" "📁 ${bl}Folders" $((FOCUS == 0))
  for ((row = 0; row < H - 2; row++)); do tui_row_side $((S_TOP + row)); done
}

tui_row_list() {
  local i=$1 row=$(( $1 - TOP )) text f key bg
  tui_at $((Y + 1 + row)) $((X2 + 1))
  if (( i >= ${#VIEW[@]} )); then
    text=""
    (( ${#VIEW[@]} == 0 && row == 1 )) && text="  ${dm}nothing here yet$rs"
    (( ${#VIEW[@]} == 0 && row == 2 )) && text="  ${dm}press ${hl}n$rs$dm to write a note$rs"
    tui_clip "$text" $((W2 - 2)); F+=$rs$REPLY; return
  fi
  f=${VIEW[i]} key="$W2|$QUERY|$f"
  if [[ -z ${LABELS[$key]:-} ]]; then
    read -ra KEYWORDS <<<"$QUERY"
    label "$f"; tui_clip "$REPLY" $((W2 - 4)); LABELS[$key]=$REPLY$rs; KEYWORDS=()
  fi
  text=${LABELS[$key]}
  printf -v key '%*s' "$((W2 - 2))" ""
  if (( i == SEL )); then
    _sgr "48;2;${T[select]};38;2;${T[text]}"; F+="$rs $REPLY${key:2}$rs "; tui_at $((Y + 1 + row)) $((X2 + 1))
  else F+=$rs$key; tui_at $((Y + 1 + row)) $((X2 + 1)); fi
  if (( i == SEL )); then
    _sgr "48;2;${T[select]};38;2;${T[text]}"; bg=$REPLY; _tc h1_to
    F+="$rs$REPLY▌$rs$bg${text//"$rs"/"$rs$bg"} $rs"
  else F+="$rs $text "; fi
}

tui_list_rows() { local row; for ((row = 0; row < H - 2; row++)); do tui_row_list $((TOP + row)); done; }

tui_list_scroll() {
  local n=$((H - 2))
  (( SEL < TOP )) && TOP=$SEL
  (( SEL >= TOP + n )) && TOP=$((SEL - n + 1))
  (( TOP > 0 && TOP + n > ${#VIEW[@]} )) && TOP=$(( ${#VIEW[@]} > n ? ${#VIEW[@]} - n : 0 ))
  return 0
}

tui_draw_list() {
  local title
  tui_list_scroll
  if [[ -n $INSIDE ]]; then title="🔬 $bl$INSIDE"
  elif (( TYPING )) || [[ -n $QUERY ]]; then title="🔍 $bl$QUERY"; (( TYPING )) && title+=$'\e[7m \e[27m'
  else title="📝 ${bl}Notes$rs $dm${#VIEW[@]}"; fi
  tui_frame "$Y" "$X2" "$H" "$W2" "$title" $((FOCUS == 1))
  tui_list_rows
}

tui_render() {
  local f=$1 w=$2 to=$3 out line i piece n img=text
  local -a raw
  [[ ${TERM:-} == xterm-kitty && -z ${TMUX:-} ]] && img=kitty
  : > "$to.img"
  out=$(KEYWORDS=(); cols=$w STYLE_BIG=0 STYLE_TIGHT="" STYLE_IMG=$img STYLE_TTY=$to.img PREVIEW_LINES=3000 preview_note "$f" 2>/dev/null </dev/null)
  mapfile -t raw <<<"$out"
  out=""
  for line in "${raw[@]:2}"; do
    line=${line//$'\t'/    }
    _width "$line"
    if (( REPLY <= w )); then out+=$line$'\n'; continue; fi
    _split "$line"; piece="" n=0
    E_LINES=()
    for i in "${!E_CH[@]}"; do
      if (( n + E_CW[i] > w )); then E_LINES+=("$piece"); piece="" n=0; fi
      piece+=${E_CH[i]}; ((n += E_CW[i]))
    done
    E_LINES+=("$piece"); _seal
    for piece in "${E_LINES[@]}"; do out+=$piece$'\n'; done
  done
  printf '%s' "$out" > "$to.txt"
  : > "$to.done"
}

tui_job_stop() {
  [[ -n ${JOB:-} ]] || return 0
  kill "$JOB" 2>/dev/null
  JOB=""
}

tui_show_pv() {
  if [[ $PV_FOR != "$CURRENT" ]]; then tui_unselect; fi
  mapfile -t PV <<<"${CACHE[$1]%$'\n'}"
  PV_FOR=$CURRENT D_NOTE=1
}

tui_refresh_note() {
  local w=$W3 key stamp
  (( READER )) && w=$RW
  STALE=0 URGENT=0
  tui_job_stop
  (( w > 8 )) || return 0
  if [[ -z $CURRENT ]]; then PV=() PV_FOR="" D_NOTE=1; return 0; fi
  stamp=$(stat -c %Y -- "$CURRENT" 2>/dev/null)
  key="$CURRENT|$w|${CFG[theme]}|$stamp"
  if [[ -n ${CACHE[$key]+x} ]]; then tui_show_pv "$key"; return 0; fi
  ((SEQ += 1)); JOB_KEY=$key
  tui_render "$CURRENT" $((w - 4)) "$TUI_TMP/$SEQ" </dev/null >/dev/null 2>&1 &
  JOB=$!
}

tui_job_poll() {
  local to=$TUI_TMP/$SEQ
  if [[ -e $to.done ]]; then
    (( ${#CACHE[@]} > 80 )) && CACHE=()
    CACHE[$JOB_KEY]=$(<"$to.txt")
    [[ -s $to.img ]] && cat -- "$to.img" >&3
    rm -f -- "$to".*
    JOB=""; tui_show_pv "$JOB_KEY"
  elif ! kill -0 "$JOB" 2>/dev/null; then
    [[ -e $to.done ]] || { JOB=""; PV=("" "${dm}could not draw this note$rs") PV_FOR=$CURRENT D_NOTE=1; }
  fi
}

tui_unselect() {
  (( SEL_ON || VIS )) && D_NOTE=1
  SEL_ON=0 VIS=0 DRAG=0
}

tui_cells() {
  local from=$2 to=$3 at=0 i out="" plain
  _strip "$1"; plain=$REPLY
  if [[ $plain != *$_WIDE* ]]; then REPLY=${plain:from:to - from + 1}; CELL_AT=$from; return; fi
  _split "$plain"; CELL_AT=-1
  for i in "${!E_CH[@]}"; do
    if (( at + E_CW[i] > from && at <= to )); then (( CELL_AT < 0 )) && CELL_AT=$at; out+=${E_CH[i]}; fi
    ((at += E_CW[i]))
  done
  (( CELL_AT < 0 )) && CELL_AT=$from
  REPLY=$out
}

tui_range() {
  if (( A_L < B_L || (A_L == B_L && A_C <= B_C) )); then R1=$A_L C1=$A_C R2=$B_L C2=$B_C; else R1=$B_L C1=$B_C R2=$A_L C2=$A_C; fi
}

tui_copy_selection() {
  local i from to text="" R1 C1 R2 C2 CELL_AT n
  tui_range
  for ((i = R1; i <= R2 && i < ${#PV[@]}; i++)); do
    from=0 to=9999
    (( i == R1 )) && from=$C1
    (( i == R2 )) && to=$C2
    tui_cells "${PV[i]}" "$from" "$to"
    REPLY=${REPLY%"${REPLY##*[![:space:]]}"}
    (( from == 0 )) && REPLY=${REPLY#"❯ "}
    text+=$REPLY$'\n'
  done
  text=${text%$'\n'}
  [[ -n ${text//[[:space:]]/} ]] || { tui_unselect; return; }
  n=$((R2 - R1 + 1))
  to_clipboard "$text"; clip_message "$( ((n > 1)) && echo "$n lines" || echo "${#text} characters")"; TOAST=$REPLY
}

tui_draw_reader() {
  local row n=$((H - 2)) i title rel pos line w=$T_C mark from to R1=-1 C1 R2=-1 C2 CELL_AT
  rel=${PV_FOR#"$notes_dir"/}; icon_for "$PV_FOR"; title=" $REPLY $bl${rel//\// › }$rs "
  (( PV_TOP > ${#PV[@]} - n )) && PV_TOP=$(( ${#PV[@]} - n ))
  (( PV_TOP < 0 )) && PV_TOP=0
  if (( ${#PV[@]} > n )); then pos=" $(( PV_TOP * 100 / (${#PV[@]} - n) ))% "; else pos=" all "; fi
  printf -v line '%*s' "$w" ""; _fade "${line// /─}"; line=$REPLY
  tui_at "$Y" 1; F+=$line; tui_at $((Y + H - 1)) 1; F+=$line
  _width "$title"; (( REPLY > w - 6 )) && { tui_clip "$title" $((w - 6)); title=$REPLY; }
  tui_at "$Y" 3; F+=$title$rs
  tui_at $((Y + H - 1)) $((w - ${#pos} - 2)); F+=$dm$pos$rs
  (( SEL_ON )) && { tui_range; mark=$'\e[48;2;'"${T[accent]}"$'m\e[38;2;13;11;22m'; }
  for ((row = 0; row < n; row++)); do
    i=$((PV_TOP + row)); tui_at $((Y + 1 + row)) 1; F+=$rs$'\e[2K\e[2C'${PV[i]:-}$rs
    if (( SEL_ON && i >= R1 && i <= R2 && i < ${#PV[@]} )); then
      from=0 to=$((w - 4)); (( i == R1 )) && from=$C1; (( i == R2 && C2 < to )) && to=$C2
      tui_cells "${PV[i]}" "$from" "$to"
      [[ -z $REPLY && $VIS -gt 0 ]] && REPLY=" "
      [[ -n $REPLY ]] && { tui_at $((Y + 1 + row)) $((3 + CELL_AT)); F+="$mark$REPLY$rs"; }
    fi
  done
}

tui_draw_note() {
  local x=$1 w=$2 on=$3 row n=$((H - 2)) i title rel size at thumb mark from to R1=-1 C1 R2=-1 C2 CELL_AT
  if [[ -z $PV_FOR ]]; then
    title=""
    (( JOURNAL )) && { journal_title "$J_DAY"; title="📔 $bl$REPLY"; }
  else rel=${PV_FOR#"$notes_dir"/}; icon_for "$PV_FOR"; title="$REPLY $bl${rel//\// › }"; fi
  (( PV_TOP > ${#PV[@]} - n )) && PV_TOP=$(( ${#PV[@]} - n ))
  (( PV_TOP < 0 )) && PV_TOP=0
  tui_frame "$Y" "$x" "$H" "$w" "$title" "$on"
  (( SEL_ON )) && { tui_range; mark=$'\e[48;2;'"${T[accent]}"$'m\e[38;2;13;11;22m'; }
  for ((row = 0; row < n; row++)); do
    i=$((PV_TOP + row)); tui_at $((Y + 1 + row)) $((x + 1))
    tui_clip " ${PV[i]:-}" $((w - 2)); F+="$rs$REPLY$rs"
    if (( SEL_ON && i >= R1 && i <= R2 && i < ${#PV[@]} )); then
      from=0 to=$((w - 5))
      (( i == R1 )) && from=$C1
      (( i == R2 && C2 < to )) && to=$C2
      tui_cells "${PV[i]}" "$from" "$to"
      [[ -z $REPLY && $VIS -gt 0 ]] && REPLY=" "
      [[ -n $REPLY ]] && { tui_at $((Y + 1 + row)) $((x + 2 + CELL_AT)); F+="$mark$REPLY$rs"; }
    fi
  done
  if [[ -z $PV_FOR && $JOURNAL == 1 ]]; then
    for i in "✨ nothing written on this day" "press ${hl}↵$rs$dm to write, or ${hl}+$rs$dm to add a line"; do
      _width "$i"; tui_at $((Y + H / 2 - 1)) $((x + (w - REPLY) / 2)); [[ $i == ✨* ]] || tui_at $((Y + H / 2 + 1)) $((x + (w - REPLY) / 2)); F+="$dm$i$rs"
    done
  fi
  if (( ${#PV[@]} > n )); then
    size=$(( n * n / ${#PV[@]} )); (( size > 0 )) || size=1
    at=$(( PV_TOP * (n - size) / (${#PV[@]} - n) ))
    _tc h1_to; thumb=$REPLY
    for ((row = 0; row < size; row++)); do tui_at $((Y + 1 + at + row)) $((x + w - 1)); F+="$thumb┃"; done
    F+=$rs
  fi
}

tui_note_panel() {
  if (( READER )); then tui_draw_reader
  elif (( W3 > 0 )); then tui_draw_note "$X3" "$W3" $((FOCUS == 2 && ! JOURNAL)); fi
}

tui_draw() {
  F=$'\e[0m\e[2J'
  tui_mouse
  tui_header
  if (( ! READER )); then
    if (( JOURNAL )); then tui_draw_month
    elif (( WIDE )); then tui_draw_side; tui_draw_list
    elif (( FOCUS == 0 )); then tui_draw_side
    else tui_draw_list; fi
  fi
  tui_note_panel
  tui_hints
  tui_flush
  D_ALL=0 D_SIDE=0 D_LIST=0 D_NOTE=0 D_HINT=0
}

tui_paint() {
  if (( D_ALL )); then tui_draw; return; fi
  (( D_SIDE || D_LIST || D_NOTE || D_HINT )) || [[ -n $F ]] || return 0
  if (( ! READER )); then
    if (( JOURNAL )); then (( D_LIST || D_SIDE )) && tui_draw_month
    else
      (( D_SIDE && (WIDE || FOCUS == 0) )) && tui_draw_side
      (( D_LIST && (WIDE || FOCUS != 0) )) && tui_draw_list
    fi
  fi
  (( D_NOTE )) && tui_note_panel
  (( D_HINT )) && tui_hints
  tui_flush
  D_SIDE=0 D_LIST=0 D_NOTE=0 D_HINT=0
}

tui_backdrop() { if (( ${TUI_MAIN:-0} )); then tui_draw; else printf '\e[0m\e[2J' >&3; fi; }

tui_menu() {
  local title=$1 q="" i row sel=0 top=0 w h bx by n text bg plain; shift
  local -a items=("$@") shown
  local on=${TUI_HOOK:-}
  tui_size
  w=${MENU_W:-66}; (( w > T_C - 6 )) && w=$((T_C - 6)); h=$(( ${#items[@]} + 4 )); (( h > T_R - 4 )) && h=$((T_R - 4)); (( h > ${MENU_H:-20} )) && h=${MENU_H:-20}
  q=${MENU_Q:-} MENU_KEY=""
  bx=$(( (T_C - w) / 2 + 1 )) by=$(( (T_R - h) / 2 + 1 )) n=$((h - 4))
  while :; do
    shown=()
    for i in "${!items[@]}"; do
      _strip "${items[i]}"; plain=$REPLY
      [[ -z $q || ${plain,,} == *"${q,,}"* ]] && shown+=("$i")
    done
    (( sel >= ${#shown[@]} )) && sel=$(( ${#shown[@]} ? ${#shown[@]} - 1 : 0 ))
    (( sel < top )) && top=$sel
    (( sel >= top + n )) && top=$((sel - n + 1))
    if [[ -n $on && ${#shown[@]} -gt 0 ]]; then "$on" "${shown[sel]}"; fi
    F=""
    tui_frame "$by" "$bx" "$h" "$w" "$hl$title" 1
    tui_at $((by + 1)) $((bx + 1)); tui_clip " 🔍 $q"$'\e[7m \e[27m'"$([[ -z $q ]] && printf '%s type to filter%s' "$dm" "$rs")" $((w - 2)); F+=$REPLY
    printf -v text '%*s' "$((w - 2))" ""; _tc rule
    tui_at $((by + 2)) $((bx + 1)); F+="$REPLY${text// /─}$rs"
    _sgr "48;2;${T[select]};38;2;${T[text]}"; bg=$REPLY; _tc h1_to
    for ((row = 0; row < n; row++)); do
      tui_at $((by + 3 + row)) $((bx + 1)); i=$((top + row))
      if (( i >= ${#shown[@]} )); then printf -v text '%*s' "$((w - 2))" ""; F+=$text; continue; fi
      plain=$REPLY; tui_clip "${items[shown[i]]}" $((w - 5)); text=$REPLY; REPLY=$plain
      if (( i == sel )); then F+="$REPLY▌$rs$bg ${text//"$rs"/"$rs$bg"} $rs"; else F+="  $text "; fi
    done
    tui_flush
    tui_key || continue
    case $KEY in
      esc|ctrl-c) return 1 ;;
      enter) (( ${#shown[@]} )) || continue; PICK=${shown[sel]}; return 0 ;;
      ctrl-e) [[ -n ${MENU_W:-} && ${#shown[@]} -gt 0 ]] || continue; PICK=${shown[sel]} MENU_KEY=edit; return 0 ;;
      up|wheelup|backtab) (( sel > 0 )) && ((sel -= 1)) ;;
      down|wheeldown|tab) (( sel < ${#shown[@]} - 1 )) && ((sel += 1)) ;;
      pgup) sel=$(( sel > n ? sel - n : 0 )) ;;
      pgdn) ((sel += n)) ;;
      home) sel=0 ;; end) sel=$(( ${#shown[@]} - 1 )) ;;
      backspace) q=${q%?}; sel=0 top=0 ;;
      ctrl-u) q=""; sel=0 top=0 ;;
      click)
        if (( MX > bx && MX < bx + w && MY > by + 2 && MY < by + 3 + n && top + MY - by - 3 < ${#shown[@]} )); then PICK=${shown[top + MY - by - 3]}; return 0
        elif (( MX < bx || MX >= bx + w || MY < by || MY >= by + h )); then return 1; fi ;;
      space) q+=" " ;;
      ?) q+=$KEY; sel=0 top=0 ;;
    esac
  done
}

tui_input() {
  local title=$1 text=${2:-} w x y shown
  title=${title%: }; title=${title%% \[*}
  tui_size
  w=$(( T_C - 6 > 66 ? 66 : T_C - 6 )) x=$(( (T_C - w) / 2 + 1 )) y=$(( T_R / 2 - 1 ))
  while :; do
    F=""
    tui_frame "$y" "$x" 3 "$w" "$hl$title" 1
    shown=$text; while _width "$shown"; (( REPLY > w - 6 )); do shown=${shown:1}; done
    tui_at $((y + 1)) $((x + 1)); tui_clip " $shown"$'\e[7m \e[27m' $((w - 2)); F+=$REPLY
    tui_flush
    tui_key || continue
    case $KEY in
      esc|ctrl-c) REPLY=""; return 1 ;;
      enter) REPLY=$text; return 0 ;;
      backspace) text=${text%?} ;;
      ctrl-u) text="" ;;
      ctrl-w) text=${text%"${text##* }"}; text=${text% } ;;
      space) text+=" " ;;
      ctrl-e) if EMOJI_SEP="" tui_emoji "Insert an emoji" ""; then text+=$PICK; fi; tui_backdrop ;;
      ?) text+=$KEY ;;
    esac
  done
}

tui_confirm() {
  local w x y yes=0 a b line row h i
  local -a lines
  tui_size
  w=$(( T_C - 6 > 60 ? 60 : T_C - 6 ))
  _wrap $((w - 4)) _width "$1"; lines=("${E_LINES[@]}")
  h=$(( ${#lines[@]} + 4 )) x=$(( (T_C - w) / 2 + 1 )) y=$(( (T_R - h) / 2 + 1 ))
  while :; do
    F=""
    tui_frame "$y" "$x" "$h" "$w" "" 1
    for i in "${!lines[@]}" "${#lines[@]}"; do tui_at $((y + 1 + i)) $((x + 1)); tui_clip " ${lines[i]:-}" $((w - 2)); F+=$REPLY; done
    a="  Yes  " b="  No  "
    if (( yes )); then a=$'\e[7m'"$g$a$rs" b="$dm$b$rs"; else a="$dm$a$rs" b=$'\e[7m'"$pk$b$rs"; fi
    tui_at $((y + h - 2)) $((x + 1)); tui_clip "$(printf '%*s' $((w / 2 - 9)) "")$a  $b" $((w - 2)); F+=$REPLY
    tui_flush
    tui_key || continue
    case $KEY in
      y|Y) return 0 ;;
      n|N|esc|q|ctrl-c) return 1 ;;
      left|right|tab|h|l) yes=$((1 - yes)) ;;
      enter) (( yes )); return ;;
    esac
  done
}

tui_do() {
  local out line tmp=$TUI_TMP/action
  ( "$@" ) >"$tmp" 2>&1
  while IFS= read -r line; do [[ -n ${line//[[:space:]]/} ]] && out=$line; done < "$tmp"
  TOAST=${out:-} LAST_MOUSE=""
  _config_load; _theme_load "${LIMBIC_THEME:-${CFG[theme]}}"
  tui_load
  D_ALL=1
}

tui_theme_try() {
  [[ ${THEME_NOW:-} == "$1" ]] && return
  THEME_NOW=$1
  _theme_load "${THEMES[$1]}"; CFG[theme]=${THEMES[$1]}
  set_colors; tui_ramp
  LABELS=(); tui_side_load
  tui_draw
}

tui_theme() {
  local before=${CFG[theme]} i n THEME_NOW=""
  local -a rows=()
  mapfile -t THEMES < <(list_themes)
  for n in "${THEMES[@]}"; do rows+=("🎨 $n"); done
  if TUI_HOOK=tui_theme_try tui_menu "Theme" "${rows[@]}"; then
    n=${THEMES[PICK]}; action_set theme "$n" >/dev/null && TOAST="$g✔$rs theme: $n"
  else n=$before; fi
  _theme_load "$n"; CFG[theme]=$n; set_colors; tui_ramp; LABELS=(); tui_side_load; STALE=1 D_ALL=1
}

tui_settings() {
  local k
  local -a keys=(tui live motion git nerd) about=("open this screen with plain l" "live search in the classic mode" "animations" "keep a history of every change" "Nerd Font icons") rows=()
  local i
  for i in "${!keys[@]}"; do
    k=${CFG[${keys[i]}]}
    [[ $k == on ]] && k="$g● on $rs" || k="$dm○ ${k}$rs"
    printf -v k '%s  %-7s %s%s%s' "$k" "${keys[i]}" "$dm" "${about[i]}" "$rs"; rows+=("$k")
  done
  tui_menu "Settings" "${rows[@]}" || { D_ALL=1; return; }
  k=${keys[PICK]}
  if [[ ${CFG[$k]} == on ]]; then i=off; else i=on; fi
  NERD_FOUND=""
  tui_do action_set "$k" "$i"
}

tui_inside() {
  local f
  tui_input "🔬 Look inside your notes" "$INSIDE" || { D_ALL=1; return; }
  INSIDE=$REPLY FOUND=()
  if [[ -n $INSIDE ]]; then
    while IFS= read -r f; do FOUND[$f]=1; done < <(printf '%s\0' "${NOTES[@]}" | xargs -0 -r grep -ilIF -- "$INSIDE" 2>/dev/null)
  fi
  SIDE=0 D_ALL=1; tui_filter
}

tui_links() {
  local -a links
  [[ -n $CURRENT ]] || return
  mapfile -t links < <(grep -oIE '\[\[[^][:space:]:[][^][]*\]\]' -- "$CURRENT" 2>/dev/null | sed -E 's/^\[\[|\]\]$//g' | awk '!seen[$0]++')
  D_ALL=1
  (( ${#links[@]} )) || { TOAST="🔗 no links in this note"; return; }
  PICK=0
  (( ${#links[@]} == 1 )) || tui_menu "Follow a link" "${links[@]}" || return
  if resolve_link "${links[PICK]}"; then
    SIDE=0 QUERY="" INSIDE="" CURRENT=$PICK; tui_filter keep; PV_TOP=0 READER=1 STALE=1 URGENT=1
  else TOAST="🔗 no note called '${links[PICK]}'"; fi
}

tui_run() {
  [[ -n $CURRENT ]] || return
  if [[ -x $CURRENT ]] && ! is_md "$CURRENT"; then tui_confirm "Run this note as a script? ${CURRENT##*/}" || { D_ALL=1; return; }; fi
  tui_suspend
  ( unset STYLE_BIG; TUI_ON=""; show_note "$CURRENT" ) </dev/tty >/dev/tty 2>&1
  printf '\n%s  press any key to go back%s' "$dm" "$rs" >&3
  stty -echo -icanon <&4; tui_key 100000
  tui_resume; LAST_MOUSE="" D_ALL=1
}

tui_help() {
  local -a rows=(
    "⚡ $bl↑ ↓ j k$rs      move" "🚪 $bl← → tab$rs      change panel" "📖 $bl↵$rs            read, full width"
    "🔍 $bl/$rs            filter by name" "🔬 $bl f$rs           look inside the notes" "📥 $bl+$rs            quick capture"
    "🌱 $bl n$rs           new note" "✨ $bl N$rs           new styled note" "📝 $bl e$rs           edit"
    "📋 $bl y$rs           copy a command" "💜 $bl v$rs           select lines, then y (or drag, then y)" "📄 $bl Y$rs           copy the whole note" "🔗 $bl o$rs           follow a link" "🎬 $bl x$rs           open it outside, or run it"
    "🚚 $bl m$rs           move to another folder" "💬 $bl R$rs           rename" "💣 $bl d$rs           move to the trash"
    "🧲 $bl u$rs           bring back from the trash" "📁 $bl c$rs           new category" "👾 $bl i$rs           change the emoji of the folder" "📔 $bl J$rs           journal: calendar, and a for all pages" "🐭 $bl M$rs           give the mouse to your terminal, or take it back"
    "⏰ $bl s$rs           sort by name or by date" "🎨 $bl t$rs           theme, with live preview" "🔧 $bl,$rs            settings" "😀 ${bl}Ctrl-E$rs       insert an emoji while you type"
    "💾 $bl S$rs           save to git and sync" "👋 $bl q$rs           quit"
  )
  rows=("${rows[@]//"$bl "/"$bl"}")
  tui_menu "Keys" "${rows[@]}"
  D_ALL=1
}

tui_splash() {
  local frame i j row x y out c
  local noise='▓▒░█▄▀'
  _blocks "limbic"; local -a art=("${E_ROWS[@]}")
  x=$(( (T_C - ${#art[0]}) / 2 + 1 )) y=$(( T_R / 2 - 1 ))
  for frame in 0 1 2 3 4 5 6; do
    F=""
    for i in 0 1 2; do
      row="" out=${art[i]}
      for ((j = 0; j < ${#out}; j++)); do
        c=${out:j:1}
        if (( RANDOM % 7 >= frame )); then
          if [[ $c != " " ]] || (( RANDOM % 9 == 0 )); then c=${noise:RANDOM % 6:1}; fi
        fi
        row+=$c
      done
      tui_shine "$row" $((frame * 6)); tui_at $((y + i)) $((x + (frame < 5 ? RANDOM % 3 - 1 : 0))); F+=$'\e[2K'$REPLY
    done
    tui_flush
    tui_key 0.05 && return
  done
  F=""; out="your terminal's memory"; tui_at $((y + 4)) $(( (T_C - ${#out}) / 2 + 1 )); F+="$dm$out$rs"; tui_flush
  tui_key 0.35
}

pick_many() {
  local title=$1 i sel=0 top=0 rows mark drawn=0 text; shift
  local -a items=("$@") on=()
  tui_open; tui_size
  trap 'printf "\e[?25h\e[?7h" >&3; tui_close' EXIT
  printf '  %s%s%s\n  %sspace to choose, enter to go on%s\n\n\e[?25l\e[?7l' "$hl" "$title" "$rs" "$dm" "$rs" >&3
  while :; do
    tui_size
    rows=$((T_R - 5)); (( rows < 3 )) && rows=3; (( rows > ${#items[@]} )) && rows=${#items[@]}
    (( sel < top )) && top=$sel
    (( sel >= top + rows )) && top=$((sel - rows + 1))
    (( top > ${#items[@]} - rows )) && top=$(( ${#items[@]} - rows ))
    text=""
    (( drawn )) && text=$'\e['"${drawn}A"$'\r\e[J'
    for ((i = top; i < top + rows; i++)); do
      if (( ${on[i]:-0} )); then mark="$g◆$rs"; else mark="$dm◇$rs"; fi
      if (( i == sel )); then text+="  $pk▶$rs $mark ${items[i]}"; else text+="    $mark ${items[i]}"; fi
      text+=$'\e[K\n'
    done
    drawn=$rows
    if (( rows < ${#items[@]} )); then text+="    $dm$((sel + 1)) of ${#items[@]}$rs"$'\e[K\n'; ((drawn += 1)); fi
    printf '%s' "$text" >&3
    tui_key || continue
    case $KEY in
      up|k) (( sel > 0 )) && ((sel -= 1)) ;;
      down|j) (( sel < ${#items[@]} - 1 )) && ((sel += 1)) ;;
      space|x) on[sel]=$(( 1 - ${on[sel]:-0} )) ;;
      a) for i in "${!items[@]}"; do on[i]=1; done ;;
      enter) break ;;
      esc|q|ctrl-c) on=(); break ;;
    esac
  done
  printf '\e[?25h\e[?7h\n' >&3
  tui_close; trap - EXIT
  PICKS=()
  for i in "${!items[@]}"; do (( ${on[i]:-0} )) && PICKS+=("$i"); done
  return 0
}

tui_move() {
  local d=$1 n=$((H - 2)) old top=$TOP
  if (( VIS )); then
    ((B_L += d)); (( B_L >= ${#PV[@]} )) && B_L=$(( ${#PV[@]} - 1 )); (( B_L < 0 )) && B_L=0
    (( VIS == 1 )) && A_L=$B_L
    A_C=0 B_C=9999; (( B_L < A_L )) && A_C=9999 B_C=0
    (( B_L < PV_TOP )) && PV_TOP=$B_L
    (( B_L >= PV_TOP + n )) && PV_TOP=$((B_L - n + 1))
    D_NOTE=1
  elif (( READER || FOCUS == 2 )); then
    old=$PV_TOP
    ((PV_TOP += d)); (( PV_TOP > ${#PV[@]} - n )) && PV_TOP=$(( ${#PV[@]} - n )); (( PV_TOP < 0 )) && PV_TOP=0
    (( old != PV_TOP )) && D_NOTE=1
  elif (( FOCUS == 0 )); then
    old=$SIDE
    ((SIDE += d)); (( SIDE < 0 )) && SIDE=0; (( SIDE >= ${#S_KIND[@]} )) && SIDE=$(( ${#S_KIND[@]} - 1 ))
    [[ ${S_KIND[SIDE]} == none ]] && ((SIDE += d > 0 ? 1 : -1))
    (( old == SIDE )) && return 0
    if (( SIDE < S_TOP || SIDE >= S_TOP + n )); then D_SIDE=1; else tui_row_side "$old"; tui_row_side "$SIDE"; fi
    CURRENT=""; tui_filter; D_LIST=1 D_HINT=1
  else
    old=$SEL
    ((SEL += d)); (( SEL >= ${#VIEW[@]} )) && SEL=$(( ${#VIEW[@]} - 1 )); (( SEL < 0 )) && SEL=0
    (( old == SEL )) && return 0
    tui_list_scroll
    if (( TOP != top )); then tui_list_rows; else tui_row_list "$old"; tui_row_list "$SEL"; fi
    tui_current
  fi
}

tui_in_note() {
  local x=$X3 w=$W3
  (( READER )) && x=$RX w=$RW
  (( w > 0 && MX > x && MX < x + w - 1 && MY > Y && MY < Y + H - 1 )) || return 1
  CL=$((PV_TOP + MY - Y - 1)) CC=$((MX - x - 2)); (( CC < 0 )) && CC=0
  return 0
}

tui_word() {
  local plain i at=0 from=-1 last=0 found=0
  _split "$(_strip "${PV[CL]:-}"; printf '%s' "$REPLY")"
  for i in "${!E_CH[@]}"; do
    if [[ ${E_CH[i]} == [[:space:]] ]]; then (( found )) && break; from=-1
    else (( from < 0 )) && from=$at; (( CC >= at && CC < at + E_CW[i] )) && found=1; last=$((at + E_CW[i] - 1)); fi
    ((at += E_CW[i]))
  done
  (( found )) || return 1
  A_L=$CL A_C=$from B_L=$CL B_C=$last SEL_ON=1 D_NOTE=1
}

tui_click() {
  local row=$((MY - Y - 1)) now=${EPOCHREALTIME/[.,]/} CL CC
  tui_unselect
  if tui_in_note; then
    (( READER || FOCUS == 2 )) || { FOCUS=2 D_SIDE=1 D_LIST=1 D_NOTE=1; }
    if (( now - CLICK_AT < 400000 && CLICK_L == CL && CLICK_C == CC )) && tui_word; then :
    else A_L=$CL A_C=$CC B_L=$CL B_C=$CC DRAG=1; fi
    CLICK_AT=$now CLICK_L=$CL CLICK_C=$CC
    return
  fi
  (( row >= 0 && row < H - 2 && ! READER )) || return 0
  if (( JOURNAL )); then tui_month_click; return; fi
  if (( (WIDE || FOCUS == 0) && MX >= X1 && MX < X1 + W1 )); then
    FOCUS=0
    if (( S_TOP + row < ${#S_KIND[@]} )) && [[ ${S_KIND[S_TOP + row]} != none ]]; then SIDE=$((S_TOP + row)); CURRENT=""; tui_filter; fi
  elif (( MX >= X2 && MX < X2 + W2 )); then
    if (( FOCUS == 1 && TOP + row == SEL )); then READER=1 STALE=1 URGENT=1 D_ALL=1
    elif (( TOP + row < ${#VIEW[@]} )); then SEL=$((TOP + row)); tui_current; fi
    FOCUS=1
  fi
  D_SIDE=1 D_LIST=1 D_NOTE=1
}

tui_drag() {
  local CL CC n=$((H - 2))
  (( DRAG )) || return 0
  if (( MY <= Y )); then PV_TOP=$(( PV_TOP > 0 ? PV_TOP - 1 : 0 )); MY=$((Y + 1))
  elif (( MY >= Y + H - 1 )); then (( PV_TOP + n < ${#PV[@]} )) && ((PV_TOP += 1)); MY=$((Y + H - 2)); fi
  local x=$X3 w=$W3; (( READER )) && x=$RX w=$RW
  (( MX <= x )) && MX=$((x + 1)); (( MX >= x + w - 1 )) && MX=$((x + w - 2))
  tui_in_note || return 0
  B_L=$CL B_C=$CC SEL_ON=1 D_NOTE=1
}

tui_visual() {
  (( ${#PV[@]} )) || return 0
  (( READER || FOCUS == 2 )) || { FOCUS=2 D_SIDE=1 D_LIST=1; }
  VIS=1 SEL_ON=1 A_L=$PV_TOP B_L=$PV_TOP A_C=0 B_C=9999 D_NOTE=1
}

tui_wheel() {
  local d=$1 was=$FOCUS
  if (( READER || JOURNAL )); then
    if (( READER || MX >= X3 )); then FOCUS=2; VIS=0; tui_move $((d * 3)); FOCUS=$was; else journal_step month "$d"; fi
    return
  fi
  if (( WIDE && MX < X2 )); then FOCUS=0; elif (( MX < X3 || X3 == 0 )); then FOCUS=1; (( WIDE )) || FOCUS=$((was == 0 ? 0 : 1)); else FOCUS=2; fi
  (( was != FOCUS )) && D_SIDE=1 D_LIST=1 D_NOTE=1
  if (( FOCUS == 2 )); then tui_move $((d * 3)); else tui_move "$d"; fi
}


emoji_load() {
  (( ${#EMO[@]} )) && return 0
  local line
  EMO=() EMN=() EMG=() EMG_AT=()
  while IFS= read -r line; do
    if [[ $line == @* ]]; then EMG+=("${line#@}"); EMG_AT+=("${#EMO[@]}")
    else EMO+=("${line%% *}"); EMN+=("${line#* }"); fi
  done < "$ROOT/lib/emoji.txt"
  EMG_AT+=("${#EMO[@]}")
}

emoji_remember() {
  local file=$LIMBIC_DIR/recent old=""
  mkdir -p -- "$LIMBIC_DIR"
  [[ -f $file ]] && old=$(grep -vxF -- "$1" "$file" | head -n 23)
  printf '%s\n' "$1" ${old:+"$old"} > "$file"
}

emoji_join() {
  local e out=""
  for e in "$@"; do
    [[ -n $out ]] && { [[ $out == *' '$'\e[0m' || $out == *' ' ]] || out+=${EMOJI_SEP- }; }
    out+=$e
  done
  REPLY=$out
}

tui_emoji() {
  local title=$1 q=${3:-} tab=0 cur=0 top=0 per n w h bx by i row col text line acc sel cell name tabs last="" k start clicked=0 at=-1
  local -a tray=()
  local -a list=() names=() first=() firstn=() TABS=()
  local -A seen=()
  emoji_load
  add() { [[ -n $1 && -z ${seen[$1]:-} ]] && { seen[$1]=1; first+=("$1"); firstn+=("$2"); }; }
  add "$2" "the one it has now"
  if [[ -n ${4:-} ]]; then suggest_icon "$4" && add "$REPLY" "suggested for ${4##*/}"; fi
  if [[ -f $LIMBIC_DIR/recent ]]; then while IFS= read -r line; do add "$line" "used recently"; done < "$LIMBIC_DIR/recent"; fi
  while IFS= read -r line; do add "${line%% *}" "${line#* }"; done <<<"$EMOJIS"
  unset -f add
  TABS=("⭐ Suggested" "${EMG[@]}")
  has_nerd && TABS+=("🤓 Nerd Font")
  while :; do
    if [[ "$tab|$q" != "$last" ]]; then
      last="$tab|$q" list=() names=()
      if [[ -n $q ]]; then
        for i in "${!EMO[@]}"; do [[ ${EMN[i],,} == *"${q,,}"* ]] && { list+=("${EMO[i]}"); names+=("${EMN[i]%%  *}"); }; done
        if has_nerd; then for line in "${NERD_ICONS[@]}"; do [[ ${line#*|} == *"${q,,}"* ]] && { printf -v k '%b' "${line%%|*}"; list+=("$k"); names+=("${line#*|}"); }; done; fi
      elif (( tab == 0 )); then list=("${first[@]}") names=("${firstn[@]}")
      elif (( tab <= ${#EMG[@]} )); then
        list=("${EMO[@]:EMG_AT[tab-1]:EMG_AT[tab]-EMG_AT[tab-1]}")
        names=("${EMN[@]:EMG_AT[tab-1]:EMG_AT[tab]-EMG_AT[tab-1]}")
      else for line in "${NERD_ICONS[@]}"; do printf -v k '%b' "${line%%|*}"; list+=("$k"); names+=("${line#*|}"); done; fi
      cur=0 top=0
    fi
    tui_size
    w=$(( T_C - 4 > 74 ? 74 : T_C - 4 )); per=$(( (w - 4) / 4 )); (( per > 0 )) || per=1
    n=$(( T_R - 12 )); (( n > 11 )) && n=11; (( n > 0 )) || n=1
    h=$((n + 9)) bx=$(( (T_C - w) / 2 + 1 )) by=$(( (T_R - h) / 2 + 1 )); (( by > 0 )) || by=1
    (( cur >= ${#list[@]} )) && cur=$(( ${#list[@]} ? ${#list[@]} - 1 : 0 ))
    (( cur / per < top )) && top=$((cur / per))
    (( cur / per >= top + n )) && top=$((cur / per - n + 1))
    _sgr "48;2;${T[select]};38;2;${T[text]}"; sel=$REPLY; _sgr "48;2;${T[accent]}"; acc=$REPLY
    F=""
    tui_frame "$by" "$bx" "$h" "$w" "$hl$title" 1
    text=""; tabs=$(( (w - 4) / ${#TABS[@]} )); (( tabs > 4 )) && tabs=4; (( tabs < 3 )) && tabs=3
    for i in "${!TABS[@]}"; do
      cell=${TABS[i]%% *}
      if (( i == tab )) && [[ -z $q ]]; then text+="$acc $cell$( ((tabs == 4)) && printf ' ')$rs"; else text+=" $cell$( ((tabs == 4)) && printf ' ')"; fi
    done
    tui_at $((by + 1)) $((bx + 1)); tui_clip " $text" $((w - 2)); F+=$REPLY
    if [[ -n $q ]]; then line=" 🔍 $bl$q"$'\e[7m \e[27m'"$rs  $dm${#list[@]} found$rs"; else line="  $bl${TABS[tab]#* }$rs $dm${#list[@]}$rs"; fi
    tui_at $((by + 2)) $((bx + 1)); tui_clip "$line" $((w - 2)); F+=$REPLY
    printf -v line '%*s' "$((w - 2))" ""; _tc rule; line=$REPLY${line// /─}$rs
    tui_at $((by + 3)) $((bx + 1)); F+=$line
    for ((row = 0; row < n; row++)); do
      text="" start=$(( (top + row) * per ))
      for ((col = 0; col < per; col++)); do
        i=$((start + col))
        if (( i >= ${#list[@]} )); then text+="    "; continue; fi
        if (( i == cur )); then text+="$acc ${list[i]//"$rs"/"$rs$acc"} $rs"; else text+=" ${list[i]} "; fi
        text+=$'\e['"$((bx + 2 + (col + 1) * 4))G"
      done
      printf -v k '%*s' "$((w - 4 - per * 4 + 1))" ""
      printf -v name '%*s' "$((w - 2))" ""
      tui_at $((by + 4 + row)) $((bx + 1)); F+=$name; tui_at $((by + 4 + row)) $((bx + 1)); F+=" $text$k"
    done
    tui_at $((by + 4 + n)) $((bx + 1)); F+=$line
    name=${names[cur]:-}; [[ -n ${list[cur]:-} ]] && text="  ${list[cur]}  $bl${name%%  *}$rs" || text="  ${dm}nothing found$rs"
    tui_at $((by + 5 + n)) $((bx + 1)); tui_clip "$text" $((w - 2)); F+=$REPLY
    if (( ${#tray[@]} )); then emoji_join "${tray[@]}"; text="  ✨ $REPLY$rs  ${dm}backspace removes the last$rs"
    else text="  ${dm}want more than one? press ${hl}+$rs$dm on each$rs"; fi
    printf -v k '%*s' "$((w - 2))" ""; tui_at $((by + 6 + n)) $((bx + 1)); F+=$k
    tui_at $((by + 6 + n)) $((bx + 1)); tui_clip "$text" $((w - 2)); F+=$REPLY
    k="pick"; (( ${#tray[@]} )) && { [[ -n $q ]] && k="add and finish" || k="done"; }
    text="${hl}tab$rs$dm category   ${hl}type$rs$dm to search   ${hl}+$rs$dm add   ${hl}↵$rs$dm $k   ${hl}esc$rs$dm cancel$rs"
    _width "$text"; (( REPLY > w - 4 )) && text="${hl}+$rs$dm add  ${hl}↵$rs$dm $k$rs"
    _width "$text"; printf -v k '%*s' "$(( (w - 2 - REPLY) / 2 ))" ""
    tui_at $((by + 7 + n)) $((bx + 1)); tui_clip "$k$text" $((w - 2)); F+=$REPLY
    tui_flush
    tui_key 3600 || continue
    while :; do
      case $KEY in
        esc) if [[ -n $q ]]; then q=""; else return 1; fi ;;
        ctrl-c) return 1 ;;
        enter)
          [[ -n $q || ${#tray[@]} == 0 ]] && (( ${#list[@]} )) && { tray+=("${list[cur]}"); emoji_remember "${list[cur]}"; }
          (( ${#tray[@]} )) && { emoji_join "${tray[@]}"; PICK=$REPLY; return 0; } ;;
        right) (( cur < ${#list[@]} - 1 )) && ((cur += 1)) ;;
        left) (( cur > 0 )) && ((cur -= 1)) ;;
        down) (( cur + per < ${#list[@]} )) && ((cur += per)) || cur=$(( ${#list[@]} - 1 )) ;;
        up) (( cur >= per )) && ((cur -= per)) ;;
        pgdn) ((cur += per * n)) ;; pgup) cur=$(( cur > per * n ? cur - per * n : 0 )) ;;
        wheeldown) (( cur + per < ${#list[@]} )) && ((cur += per)) ;;
        wheelup) (( cur >= per )) && ((cur -= per)) ;;
        home) cur=0 ;; end) cur=$(( ${#list[@]} - 1 )) ;;
        tab) q=""; tab=$(( (tab + 1) % ${#TABS[@]} )) ;;
        backtab) q=""; tab=$(( (tab + ${#TABS[@]} - 1) % ${#TABS[@]} )) ;;
        backspace) if [[ -n $q ]]; then q=${q%?}; elif (( ${#tray[@]} )); then unset 'tray[-1]'; fi ;;
        ctrl-u) if [[ -n $q ]]; then q=""; else tray=(); fi ;;
        +|space)
          if [[ $KEY == space && -n $q ]]; then q+=" "
          elif (( ${#list[@]} )); then tray+=("${list[cur]}"); emoji_remember "${list[cur]}"; q=""; fi ;;
        click)
          if (( MY == by + 1 && MX > bx + 1 && (MX - bx - 2) / tabs < ${#TABS[@]} )); then q=""; tab=$(( (MX - bx - 2) / tabs ))
          elif (( MY > by + 3 && MY < by + 4 + n && MX > bx + 1 && MX < bx + 2 + per * 4 )); then
            i=$(( (top + MY - by - 4) * per + (MX - bx - 2) / 4 ))
            if (( i < ${#list[@]} )); then
              k=${EPOCHREALTIME/[.,]/}
              if (( i == at && k - clicked < 400000 && ${#tray[@]} )); then emoji_join "${tray[@]}"; PICK=$REPLY; return 0; fi
              cur=$i at=$i clicked=$k; tray+=("${list[i]}"); emoji_remember "${list[i]}"
            fi
          elif (( MX < bx || MX >= bx + w || MY < by || MY >= by + h )); then return 1; fi ;;
        [[:ascii:]]) q+=$KEY ;;
        $'\ufe0f'|$'\u200d'|[$'\U1f3fb'-$'\U1f3ff']) (( ${#tray[@]} )) && tray[-1]+=$KEY ;;
        ?) if [[ $KEY == [[:alpha:]] ]]; then q+=$KEY
           elif (( ${#tray[@]} )) && [[ ${tray[-1]} == *$'\u200d' ]]; then tray[-1]+=$KEY
           else tray+=("$KEY"); fi ;;
      esac
      [[ "$tab|$q" == "$last" ]] && read -t 0 -u4 && tui_key 0.01 && continue
      break
    done
  done
}

screen_run() {
  local code
  tui_open
  trap 'tui_leave; tui_close; exit 130' INT TERM HUP
  tui_enter
  "$@"; code=$?
  tui_leave; tui_close
  trap - INT TERM HUP
  return "$code"
}

emoji_screen() { screen_run tui_emoji "$@"; }

tui_draw_month() {
  local x=1 w row i n=$((H - 2)) pad line
  w=$(( WIDE ? W1 + W2 : W2 ))
  journal_title "$J_DAY"
  tui_frame "$Y" "$x" "$H" "$w" "📔 ${bl}Journal$rs $dm$REPLY$rs" 1
  journal_month "${J_DAY:0:4}" "${J_DAY:5:2}" "$J_DAY" $(( n >= 24 )) "$((w - 4))"
  J_X=$(( x + (w - 35) / 2 ))
  for ((row = 0; row < n; row++)); do
    tui_at $((Y + 1 + row)) $((x + 1)); line=${CAL[row - 1]:-}; (( row )) || line=""
    if (( row - 1 < CAL_WIDE )); then i=$(( (w - 37) / 2 )); else i=2; fi
    (( i > 0 )) || i=0; printf -v pad '%*s' "$i" ""
    tui_clip "$pad$line" $((w - 2)); F+=$rs$REPLY$rs
  done
}

tui_month_click() {
  local row=$((MY - Y - 2)) col day
  col=$(( (MX - J_X) / 5 ))
  (( MX >= J_X && col < 7 && row >= CAL_FIRST )) || return 0
  row=$(( (row - CAL_FIRST) / CAL_STEP ))
  day=$(( row * 7 + col - CAL_LEAD + 1 ))
  (( row < 6 && day >= 1 && day <= CAL_DAYS )) || return 0
  printf -v day '%s-%02d' "${J_DAY:0:7}" "$day"
  if [[ $day == "$J_DAY" && -n $CURRENT ]]; then READER=1 STALE=1 URGENT=1 D_ALL=1; return; fi
  J_DAY=$day; tui_current; D_LIST=1 D_HINT=1
}

journal_step() {
  if [[ $1 == month ]]; then date_month "$J_DAY" "$2"; else date_add "$J_DAY" "$2"; fi
  J_DAY=$REPLY; tui_current; D_LIST=1 D_HINT=1
}

tui_mood() {
  local -a rows=(); local i
  for i in 5 4 3 2 1; do rows+=("${MOODS[i]}  ${MOOD_NAMES[i]}"); done
  tui_menu "How was the day?" "${rows[@]}" || { D_ALL=1; return; }
  tui_do journal_mood "$J_DAY" $((5 - PICK))
}

tui_journal_key() {
  case $KEY in
    left|h) journal_step day -1 ;; right|l) journal_step day 1 ;;
    up|k) journal_step day -7 ;; down|j) journal_step day 7 ;;
    pgup|'[') journal_step month -1 ;; pgdn|']') journal_step month 1 ;;
    home|.) printf -v J_DAY '%(%F)T' -1; tui_current; D_LIST=1 D_HINT=1 ;;
    enter) if [[ -n $CURRENT ]]; then READER=1 STALE=1 URGENT=1 D_ALL=1; else tui_do journal_write "$J_DAY"; fi ;;
    e) tui_do journal_write "$J_DAY" ;;
    +) if tui_input "📔 $J_DAY" ""; then [[ -n $REPLY ]] && tui_do journal_add "$J_DAY" "$REPLY"; fi; D_ALL=1 ;;
    m) tui_mood ;;
    a)
      journal_rows
      (( ${#PAGE_ROWS[@]} )) || { TOAST="📔 no pages yet"; D_HINT=1; return 0; }
      if MENU_W=110 MENU_H=40 tui_menu "All pages · ↵ go · Ctrl-E edit" "${PAGE_ROWS[@]}"; then
        J_DAY=${PAGE_DAYS[PICK]}; tui_current
        [[ $MENU_KEY == edit ]] && tui_do journal_write "$J_DAY"
      fi
      D_ALL=1 ;;
    esc|q|J|b|backspace) JOURNAL=0 D_ALL=1; tui_current ;;
    *) return 1 ;;
  esac
  return 0
}

tui_read() { READER=1 STALE=1 URGENT=1 D_ALL=1; }
tui_unread() { READER=0 STALE=1 URGENT=1 D_ALL=1; tui_unselect; }

tui_folder() {
  case ${S_KIND[SIDE]} in
    dir) REPLY=${S_VAL[SIDE]} ;;
    *) REPLY="" ;;
  esac
  [[ -z $REPLY && $FOCUS -gt 0 && -n $CURRENT ]] && { REPLY=${CURRENT#"$notes_dir"/}; [[ $REPLY == */* ]] && REPLY=${REPLY%/*} || REPLY=""; }
  [[ -n $REPLY ]] || { TOAST="📁 pick a folder first"; D_HINT=1; return 1; }
}

tui_keypress() {
  local i
  if (( TYPING )); then
    case $KEY in
      esc) QUERY="" TYPING=0; tui_filter; D_LIST=1 D_HINT=1; return ;;
      enter|tab) TYPING=0 D_LIST=1 D_HINT=1; return ;;
      backspace) QUERY=${QUERY%?}; tui_filter; D_LIST=1; return ;;
      ctrl-u) QUERY=""; tui_filter; D_LIST=1; return ;;
      space) QUERY+=" "; tui_filter; D_LIST=1; return ;;
      up|down|pgup|pgdn|wheelup|wheeldown|click|drag|release|left|right|home|end|none|ctrl-*|alt-*|del|backtab) ;;
      *) QUERY+=$KEY; tui_filter; D_LIST=1; return ;;
    esac
  fi
  case $KEY in
    none) return ;;
    click) tui_click; D_HINT=1; return ;;
    drag) tui_drag; return ;;
    release) DRAG=0 D_HINT=1; return ;;
    wheelup) tui_wheel -1; return ;;
    wheeldown) tui_wheel 1; return ;;
    ctrl-c) if (( SEL_ON )); then tui_copy_selection; D_HINT=1; return; fi; return 9 ;;
  esac
  if (( VIS )); then
    case $KEY in
      up|k) tui_move -1 ;; down|j) tui_move 1 ;;
      pgup) tui_move $((-(H - 4))) ;; pgdn) tui_move $((H - 4)) ;;
      home|g) tui_move -99999 ;; end|G) tui_move 99999 ;;
      space|v) VIS=$(( VIS == 1 ? 2 : 1 )); D_HINT=1; (( VIS == 1 )) && A_L=$B_L ;;
      y|enter|c) tui_copy_selection; VIS=0 D_NOTE=1 D_HINT=1; return ;;
      esc|q|b) tui_unselect; D_HINT=1 ;;
    esac
    return
  fi
  if (( SEL_ON )); then
    case $KEY in
      y|c) tui_copy_selection; D_HINT=1; return ;;
      esc) tui_unselect; D_HINT=1; return ;;
    esac
  fi
  if (( JOURNAL && ! READER )); then
    tui_journal_key && return
    case $KEY in n|N|/|f|m|s|R|d|c|i) [[ $KEY == d ]] || return ;; esac
  fi
  case $KEY in
    q) if (( READER )); then tui_unread; else return 9; fi ;;
    esc|b|backspace)
      if (( READER )); then tui_unread
      elif [[ -n $QUERY$INSIDE ]]; then QUERY="" INSIDE="" FOUND=(); tui_filter keep; D_LIST=1
      elif [[ $KEY != b ]]; then FOCUS=1 D_ALL=1; fi ;;
    up|k) tui_move -1 ;;
    down|j) tui_move 1 ;;
    pgup|ctrl-u) tui_move $((-(H - 4))) ;;
    pgdn|ctrl-d|space) tui_move $((H - 4)) ;;
    home|g) tui_move -99999 ;;
    end|G) tui_move 99999 ;;
    left|h) if (( READER )); then tui_unread; elif (( FOCUS > 0 )); then ((FOCUS -= 1)); tui_panels; fi ;;
    right|l)
      if (( ! READER && FOCUS < 2 )); then
        if (( FOCUS == 1 && W3 == 0 )); then tui_read; else ((FOCUS += 1)); tui_panels; fi
      fi ;;
    tab) (( READER )) || { FOCUS=$(( (FOCUS + 1) % (W3 > 0 ? 3 : 2) )); tui_panels; } ;;
    backtab) (( READER )) || { FOCUS=$(( (FOCUS + 2) % 3 )); (( FOCUS == 2 && W3 == 0 )) && FOCUS=1; tui_panels; } ;;
    enter)
      if (( FOCUS == 0 && ! READER )); then
        if [[ ${S_KIND[SIDE]} == journal ]]; then tui_journal_open; else FOCUS=1; tui_panels; fi
      elif [[ -n $CURRENT ]] && (( ! READER )); then
        if is_pdf "$CURRENT" && ! command -v pdftotext >/dev/null; then tui_do open_pdf "$CURRENT"; else tui_read; fi
      fi ;;
    J) READER=0; tui_journal_open ;;
    /) (( READER )) || { TYPING=1 FOCUS=1 D_ALL=1; } ;;
    f) READER=0; tui_inside ;;
    v) tui_visual; D_HINT=1 ;;
    Y) [[ -n $CURRENT ]] && ! is_pdf "$CURRENT" && { to_clipboard "$(cat -- "$CURRENT")"; clip_message "the whole note"; TOAST=$REPLY D_HINT=1; } ;;
    M)
      if (( READER )); then RMOUSE=$((1 - RMOUSE)); i=$RMOUSE; else MOUSE=$((1 - MOUSE)); i=$MOUSE; fi
      D_ALL=1
      if (( i )); then TOAST="🐭 limbic has the mouse"; else TOAST="🐭 your terminal has the mouse: select and copy with its own keys"; fi ;;
    +) tui_do action_capture ;;
    n) tui_do action_create ;;
    N) tui_do action_create_styled ;;
    c) tui_do cat_create ;;
    u) tui_do action_restore ;;
    S) tui_do action_sync ;;
    e) [[ -n $CURRENT ]] && tui_do action_edit "$CURRENT" ;;
    d|del)
      if (( FOCUS == 0 && ! READER && ! JOURNAL )); then
        if [[ ${S_KIND[SIDE]} == dir ]]; then tui_do folder_remove "${S_VAL[SIDE]}"; else TOAST="📁 pick a folder first" D_HINT=1; fi
      elif [[ -n $CURRENT ]]; then tui_do action_remove "$CURRENT"; READER=0; fi ;;
    m) [[ -n $CURRENT ]] && tui_do move_note "$CURRENT" ;;
    R)
      if (( FOCUS == 0 && ! READER )); then
        if [[ ${S_KIND[SIDE]} == dir ]]; then tui_do cat_rename "${S_VAL[SIDE]}"; else TOAST="📁 pick a folder first" D_HINT=1; fi
      elif [[ -n $CURRENT ]]; then tui_do rename_note "$CURRENT"; fi ;;
    y) [[ -n $CURRENT ]] && tui_do action_yank "$CURRENT" ;;
    i) tui_folder && tui_do cat_icon "$REPLY" ;;
    o) tui_links ;;
    x) tui_run ;;
    s) RECENT=$((1 - RECENT)); TOAST="⏰ sorted by $( ((RECENT)) && echo date || echo name)"; tui_load; D_ALL=1 ;;
    r) CACHE=(); tui_load; D_ALL=1 ;;
    t) tui_theme ;;
    ,) tui_settings ;;
    \?) tui_help ;;
  esac
  return 0
}

tui_panels() { if (( WIDE )); then D_SIDE=1 D_LIST=1 D_NOTE=1 D_HINT=1; else D_ALL=1; fi; }

tui_journal_open() {
  JOURNAL=1 FOCUS=1 D_ALL=1
  [[ -n $J_DAY ]] || printf -v J_DAY '%(%F)T' -1
  tui_current
}

tui_main() {
  local TUI_ON=1 TUI_MAIN=1 FOCUS=1 READER=0 TYPING=0 JOURNAL=0 SIDE=0 S_TOP=0 SEL=0 TOP=0 PV_TOP=0 PHASE=0 IDLE=0 RECENT=0
  local D_ALL=1 D_SIDE=0 D_LIST=0 D_NOTE=0 D_HINT=0 STALE=1 URGENT=1 RESIZED=0 MOUSE=1 RMOUSE=0 LAST_MOUSE=1 now painted=0
  local QUERY=${1:-} INSIDE="" TOAST="" CURRENT="" PV_FOR="" F="" HEAD Y H WIDE W1 W2 W3 X1 X2 X3 RW RX T_R T_C KEY MX MY DIR_COUNT=0 TAG_COUNT=0 TAGS=""
  local JOB="" JOB_KEY="" SEQ=0 J_DAY="" J_X=1 VIS=0 SEL_ON=0 DRAG=0 A_L=0 A_C=0 B_L=0 B_C=0 CLICK_AT=0 CLICK_L=-1 CLICK_C=-1
  local -a NOTES=() VIEW=() PV=() S_KIND=() S_VAL=() S_TEXT=() S_N=() RAMP=() LOGO=() THEMES=() CAL=()
  local -A CACHE=() LABELS=() FOUND=()
  local wait
  TUI_TMP=$(mktemp -d) || return 1
  export -n STYLE_BIG 2>/dev/null
  tui_open
  trap 'tui_job_stop; tui_leave; tui_close; rm -rf -- "${TUI_TMP:?}"' EXIT
  trap 'exit 130' INT TERM HUP
  trap 'RESIZED=1' WINCH
  tui_enter; tui_ramp
  (( ${#_FONT[@]} )) || _font
  _blocks "limbic"; LOGO=("${E_ROWS[@]}")
  tui_layout
  [[ ${CFG[motion]} == on ]] && tui_splash
  tui_load
  while :; do
    if (( RESIZED )); then RESIZED=0 D_ALL=1 STALE=1 LABELS=(); tui_unselect; tui_layout; fi
    now=${EPOCHREALTIME/[.,]/}
    if ! read -t 0 -u4 || (( now - painted > 120000 )); then tui_paint; painted=${EPOCHREALTIME/[.,]/}; fi
    if [[ -n $JOB ]]; then wait=0.02
    elif (( STALE && URGENT )); then wait=0.001
    elif (( STALE )); then wait=0.14
    elif [[ ${CFG[motion]} == on && $IDLE -lt 24 && $READER == 0 ]]; then wait=0.1
    else wait=1; fi
    if tui_key "$wait"; then
      IDLE=0
      [[ -n $TOAST && $KEY != none && $KEY != release && $KEY != drag ]] && TOAST="" D_HINT=1
      tui_keypress; (( $? == 9 )) && return 0
      [[ -n $TOAST ]] && D_HINT=1
    elif [[ -n $JOB ]]; then tui_job_poll
    elif (( STALE )); then tui_refresh_note
    elif [[ $wait == 0.1 ]]; then ((IDLE += 1, PHASE += 2)); tui_logo; tui_flush
    fi
  done
}
