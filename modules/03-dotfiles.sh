#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DOTFILES_DIR="$SCRIPT_DIR/dotfiles"

if ! command -v stow &>/dev/null; then
    echo "[ERREUR] stow n'est pas installé. Lance d'abord : make packages"
    exit 1
fi

cd "$DOTFILES_DIR"

# ~/.ssh doit exister avec 700 avant que stow y crée des symlinks
mkdir -p "$HOME/.ssh"
chmod 700 "$HOME/.ssh"

# Avant chaque stow, retirer les fichiers réguliers qui bloqueraient les symlinks
clear_stow_conflicts() {
    local pkg="$1"
    while IFS= read -r src; do
        local rel dest
        rel="${src#"$pkg"/}"
        dest="$HOME/$rel"
        if [[ -L "$dest" ]]; then
            [[ "$(readlink "$dest")" != "$DOTFILES_DIR"* ]] && rm "$dest"
        elif [[ -f "$dest" ]]; then
            rm "$dest"
        fi
    done < <(find "$pkg" -type f)
}

# fish_variables = état local de fish (variables universelles), réécrit en permanence :
# il ne doit pas être un symlink stow, sinon chaque restow le fait disparaître sous
# les shells ouverts, qui perdent alors leurs variables universelles (pure, done…).
# Migration : remplacer l'ancien symlink par un vrai fichier et le sortir du paquet.
fish_vars_repo="$DOTFILES_DIR/fish/.config/fish/fish_variables"
fish_vars_home="$HOME/.config/fish/fish_variables"
if [[ -L "$fish_vars_home" && "$(readlink -f "$fish_vars_home")" == "$fish_vars_repo" ]]; then
    rm "$fish_vars_home"
    [[ -s "$fish_vars_repo" ]] && cp -p "$fish_vars_repo" "$fish_vars_home"
fi
rm -f "$fish_vars_repo"

for pkg in fish zsh git environment profile systemd ssh ghostty bin; do
    if [[ -d "$pkg" ]]; then
        echo "Stow: $pkg"
        clear_stow_conflicts "$pkg"
        stow --restow --no-folding --ignore='fish_variables' --target="$HOME" "$pkg"
    fi
done

[[ -f "$HOME/.ssh/config" ]] && chmod 600 "$HOME/.ssh/config"
chmod -R +x "$HOME/.local/share/bin/" 2>/dev/null || true

# Écrit le chemin réel du repo pour les services systemd
mkdir -p "$HOME/.config"
if ! echo "DOTFILES_DIR=$SCRIPT_DIR" > "$HOME/.config/dotfiles.env" 2>/dev/null; then
    echo "[WARN] Impossible d'écrire ~/.config/dotfiles.env"
    echo "       Lance : sudo chown -R $(whoami):$(whoami) ~/.config"
fi
systemctl --user enable --now backup.timer 2>/dev/null || true
systemctl --user enable --now syncthing.service 2>/dev/null || true

echo "Dotfiles déployés."