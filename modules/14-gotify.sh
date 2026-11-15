#!/usr/bin/env bash
# make gotify : config de gotify-desktop générée depuis gotify/config.toml.tpl + local.conf,
# et script des notifications cliquables (gotify/gotify-notify). Facultatif : skip si
# GOTIFY_URL est vide. Le token reste dans local.conf (non versionné).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=modules/lib.sh
source "$SCRIPT_DIR/modules/lib.sh"
load_conf

if [[ -z "${GOTIFY_URL:-}" ]]; then
    echo "==> Gotify: skip (GOTIFY_URL vide)"
    exit 0
fi
if [[ -z "${GOTIFY_TOKEN:-}" ]]; then
    echo "[ERREUR] GOTIFY_TOKEN vide dans local.conf (token client, à créer dans l'UI Gotify)" >&2
    exit 1
fi

echo "==> Gotify"
install -Dm 755 "$SCRIPT_DIR/gotify/gotify-notify" "$HOME/.local/bin/gotify-notify"

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/gotify-desktop/config.toml"
mkdir -p "$(dirname "$CONFIG")"
tpl=$(<"$SCRIPT_DIR/gotify/config.toml.tpl")
# Remplacements entre guillemets : pas d'interprétation de & dans les valeurs
tpl=${tpl//@GOTIFY_URL@/"$GOTIFY_URL"}
tpl=${tpl//@GOTIFY_TOKEN@/"$GOTIFY_TOKEN"}
tpl=${tpl//@HOME@/"$HOME"}
# Le fichier contient le token : lisible par l'utilisateur seul
(umask 077 && printf '%s\n' "$tpl" > "$CONFIG.tmp")
mv "$CONFIG.tmp" "$CONFIG"
echo "  Config écrite : $CONFIG"

# Relance le service s'il tourne déjà, pour qu'il relise la config
systemctl --user try-restart gotify-desktop.service 2>/dev/null || true
