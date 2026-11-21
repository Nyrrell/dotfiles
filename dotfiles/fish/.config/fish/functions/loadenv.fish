# Charge un fichier .env dans le shell courant (variables globales exportées), sans
# jamais afficher les valeurs : seuls les noms chargés sont listés.
#   loadenv            ./.env
#   loadenv a.env b.env
#   loadenv -q f.env   sans la liste des noms
# Format : CLE=valeur, une par ligne ; commentaires (#), lignes vides et préfixe
# « export » ignorés ; guillemets simples ou doubles autour de la valeur retirés.
# Pas d'interpolation ($AUTRE reste tel quel) : le fichier n'est jamais exécuté.
function loadenv --description 'Charger un .env sans afficher les valeurs'
    argparse q/quiet h/help -- $argv; or return 2
    if set -q _flag_help
        sed -n '1,8p' (status filename) | string replace -r '^# ?' ''
        return 0
    end
    set -q argv[1]; or set argv .env

    set -l rc 0
    for f in $argv
        if not test -r $f
            echo "loadenv : $f illisible" >&2
            set rc 1
            continue
        end
        set -l names
        set -l n 0
        while read -l line
            set n (math $n + 1)
            # Lignes vides et commentaires.
            string match -qr '^\s*(#|$)' -- $line; and continue
            set -l m (string match -r '^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)\s*=(.*)$' -- $line)
            if test (count $m) -ne 3
                # Le numéro seulement : la ligne peut contenir un secret.
                echo "loadenv : $f:$n ignorée (pas de la forme CLE=valeur)" >&2
                set rc 1
                continue
            end
            set -l value (string trim -- $m[3])
            # Guillemets appariés autour de la valeur.
            if string match -qr '^(["\']).*\1$' -- $value
                set value (string sub -s 2 -e -1 -- $value)
            end
            set -gx $m[2] $value
            set -a names $m[2]
        end <$f
        set -q _flag_quiet; or echo "$f : "(count $names)" variable(s) — "(string join ' ' $names)
    end
    return $rc
end
