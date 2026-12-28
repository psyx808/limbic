case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) PATH="$HOME/.local/bin:$PATH" ;; esac
unalias l 2>/dev/null || true

_limbic_complete() {
  local kind=words
  local -a found
  case ${words[CURRENT-1]} in
    -d|-i|-n) kind=dirs ;;
    -t)       kind=tags ;;
    --theme)  kind=themes ;;
  esac
  [[ ${words[CURRENT]} == --* ]] && kind=options
  found=("${(@f)$(l --complete $kind 2>/dev/null)}")
  compadd -M 'm:{a-z}={A-Z}' -a found
}
(( $+functions[compdef] )) || { autoload -Uz compinit && compinit -i; }
compdef _limbic_complete l
