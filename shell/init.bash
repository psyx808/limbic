case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) PATH="$HOME/.local/bin:$PATH" ;; esac
unalias l 2>/dev/null || true

_limbic_complete() {
  local cur=${COMP_WORDS[COMP_CWORD]} prev=${COMP_WORDS[COMP_CWORD-1]} kind=words
  case $prev in
    -d|-i|-n) kind=dirs ;;
    -t)       kind=tags ;;
    --theme)  kind=themes ;;
  esac
  [[ $cur == --* ]] && kind=options
  mapfile -t COMPREPLY < <(l --complete "$kind" 2>/dev/null | awk -v p="${cur,,}" 'index(tolower($0), p) == 1')
}
complete -F _limbic_complete l
