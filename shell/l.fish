function __limbic_kind
    set -l prev (commandline -opc)[-1]
    switch $prev
        case -d -i -n
            l --complete dirs
        case -t
            l --complete tags
        case --theme
            l --complete themes
        case '*'
            l --complete words
    end
end

complete -c l -f -a '(__limbic_kind)'
complete -c l -l help
complete -c l -l live
complete -c l -l theme
complete -c l -l set
complete -c l -l sync
complete -c l -l empty-trash
complete -c l -l uninstall
complete -c l -l tui
complete -c l -l setup
complete -c l -l demo
complete -c l -l journal
complete -c l -l calendar
complete -c l -l emoji
