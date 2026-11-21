#!/usr/bin/env bash
# make secret : commande `secret` (pense-bête sops d'un dépôt de secrets) dans
# ~/.local/bin. Facultatif : rien tant que SECRET_REPO est vide dans local.conf.
# Lien vers le script du dépôt, pas une copie : il y lit son .sops.yaml. Posé
# seulement si une clé age est là (sans elle, sops ne déchiffre rien).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=modules/lib.sh
source "$SCRIPT_DIR/modules/lib.sh"
load_conf

LINK="$HOME/.local/bin/secret"

# Ne retire que notre lien : un vrai fichier à cet endroit n'est pas à nous.
remove_link() {
    if [[ -L "$LINK" ]]; then
        rm "$LINK"
        echo "  $LINK retiré"
    fi
}

if [[ -z "${SECRET_REPO:-}" ]]; then
    echo "==> secret: skip (SECRET_REPO vide)"
    remove_link
    exit 0
fi

echo "==> secret"
repo="${SECRET_REPO%/}"
if [[ ! -x "$repo/secret" || ! -f "$repo/.sops.yaml" ]]; then
    echo "[ERREUR] SECRET_REPO=$repo : ni script secret exécutable ni .sops.yaml" >&2
    remove_link
    exit 1
fi

key="${SOPS_AGE_KEY_FILE:-${XDG_CONFIG_HOME:-$HOME/.config}/sops/age/keys.txt}"
if [[ ! -s "$key" ]]; then
    echo "  skip : pas de clé age ($key), sops ne pourrait rien déchiffrer"
    remove_link
    exit 0
fi

if [[ -e "$LINK" && ! -L "$LINK" ]]; then
    echo "[ERREUR] $LINK existe et n'est pas un lien : à retirer à la main" >&2
    exit 1
fi
mkdir -p "$(dirname "$LINK")"
ln -sfn "$repo/secret" "$LINK"
echo "  $LINK → $repo/secret"
