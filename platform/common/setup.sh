#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

echo "==> Common setup"

# Install zinit
if [[ ! -d ~/.local/share/zinit/zinit.git ]]; then
  echo "==> Installing zinit..."
  mkdir -p ~/.local/share/zinit
  git clone https://github.com/zdharma-continuum/zinit.git ~/.local/share/zinit/zinit.git
fi

# Install nvm
if [[ ! -d "$HOME/.nvm" ]]; then
  echo "==> Installing nvm..."
  curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.1/install.sh | bash
fi

# Install pyenv
if ! command -v pyenv &>/dev/null; then
  echo "==> Installing pyenv..."
  curl https://pyenv.run | bash
fi

# Symlink .zshrc
echo "==> Symlinking .zshrc..."
if [[ -f ~/.zshrc && ! -L ~/.zshrc ]]; then
  mv ~/.zshrc ~/.zshrc.backup
  echo "    Backed up existing .zshrc to ~/.zshrc.backup"
fi
ln -sf "$REPO_DIR/.zshrc" ~/.zshrc

# Symlink ghostty config
if [[ -f "$REPO_DIR/ghostty/config" ]]; then
  echo "==> Symlinking ghostty config..."
  mkdir -p ~/.config/ghostty
  ln -sf "$REPO_DIR/ghostty/config" ~/.config/ghostty/config
  mkdir -p ~/.config/ghostty/themes
  for theme in "$REPO_DIR"/ghostty/themes/*; do
    ln -sf "$theme" ~/.config/ghostty/themes/
  done
fi

# Symlink zellij config (both platforms; back up a hand-edited one first)
if [[ -f "$REPO_DIR/zellij/config.kdl" ]]; then
  echo "==> Symlinking zellij config..."
  mkdir -p ~/.config/zellij
  if [[ -f ~/.config/zellij/config.kdl && ! -L ~/.config/zellij/config.kdl ]]; then
    mv ~/.config/zellij/config.kdl ~/.config/zellij/config.kdl.backup
    echo "    Backed up existing config.kdl to ~/.config/zellij/config.kdl.backup"
  fi
  ln -sf "$REPO_DIR/zellij/config.kdl" ~/.config/zellij/config.kdl
fi

# Symlink tmux config (Linux/WSL only — for SSH cloud dev sessions)
if [[ "$OSTYPE" == linux* && -f "$REPO_DIR/.tmux.conf" ]]; then
  echo "==> Symlinking .tmux.conf..."
  ln -sf "$REPO_DIR/.tmux.conf" ~/.tmux.conf
fi

# Default shell — print instructions instead of running chsh interactively.
# `chsh` typically prompts for a password and hangs in non-interactive shells.
if [[ "$SHELL" != */zsh ]]; then
  ZSH_PATH="$(command -v zsh || true)"
  if [[ -n "$ZSH_PATH" ]]; then
    echo "==> To make zsh your default shell, run:"
    if ! grep -q "$ZSH_PATH" /etc/shells 2>/dev/null; then
      echo "       echo \"$ZSH_PATH\" | sudo tee -a /etc/shells"
    fi
    echo "       chsh -s \"$ZSH_PATH\""
  fi
fi

echo "==> Common setup complete"
echo "    Run 'exec zsh' or open a new terminal to start using the new config."
