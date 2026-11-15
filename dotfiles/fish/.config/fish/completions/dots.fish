# Complète les targets du Makefile des dotfiles (lues depuis `## description`)
complete -c dots -f -a '(command make --no-print-directory -C ~/.dotfiles help 2>/dev/null \
    | string replace -ar "\e\[[0-9;]*m" "" | string replace -r "^(\S+)\s+(.*)" "\$1\t\$2")'
