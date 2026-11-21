# ssh qui se reconnecte quand la connexion tombe (reboot de la machine, coupure réseau).
# Code 255 = erreur ssh (connexion perdue ou refusée) : on réessaie toutes les 5 s.
# Tout autre code = sortie normale (exit, Ctrl-D) : on s'arrête. Ctrl-C pour abandonner.
function sshr --wraps ssh --description 'ssh avec reconnexion automatique'
    set -l retrying 0
    set -l lost 0
    while true
        set -l start (date +%s)
        if test $retrying -eq 1
            # Muet pendant l'attente : sinon un « Connection refused » toutes les 5 s.
            ssh -o ConnectTimeout=5 -o LogLevel=QUIET $argv
        else
            ssh -o ConnectTimeout=5 $argv
        end
        set -l rc $status
        test $rc -ne 255; and return $rc
        # Plus de 60 s : une session était ouverte, c'est une nouvelle coupure. Seuil
        # large : une tentative ratée (DNS lent pendant la coupure) peut dépasser 10 s.
        if test (math (date +%s) - $start) -gt 60
            set retrying 0
        end
        if test $retrying -eq 0
            set retrying 1
            set lost (date +%s)
            set_color yellow
            echo "connexion perdue, reconnexion automatique (Ctrl-C pour abandonner)…"
            set_color normal
        end
        # Le mode muet cacherait aussi un vrai refus (clé d'hôte changée…) : au bout
        # de 10 min, on arrête et on le dit.
        if test (math (date +%s) - $lost) -gt 600
            echo
            set_color red
            echo "toujours injoignable après 10 min : abandon (relancer « ssh $argv » pour voir l'erreur)"
            set_color normal
            return 255
        end
        printf '.'
        sleep 5
    end
end
