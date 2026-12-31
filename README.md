# Dotfiles

Cross-platform zsh environment for macOS, Linux, and WSL.

## Quick Start

```bash
git clone https://github.com/RyanL1997/dotfiles.git ~/.dotfiles
cd ~/.dotfiles
./install.sh
exec zsh
```

## What's Included

- **zsh** with [zinit](https://github.com/zdharma-continuum/zinit) — syntax highlighting, autosuggestions, completions, omz git aliases
- **Prompt** — hand-rolled single-line (`➜ dir git:(branch) ✗`), no external theme; adds commits ahead/behind the remote (`⇡2⇣1`), the hostname over SSH and the duration of commands that take 5s or more
- **Version managers** — [nvm](https://github.com/nvm-sh/nvm) (lazy-loaded), [pyenv](https://github.com/pyenv/pyenv), [mise](https://github.com/jdx/mise)
- **CLI tools** — fzf, ripgrep, jq, neovim, btop, htop, yazi, zellij, gh, zoxide, delta, fd, bat
- **Terminal** — [Ghostty](https://ghostty.org/) config (custom `ljl-dark` theme based on Abernathy, solid block cursor)
- **zellij** — config (`zellij/config.kdl`, symlinked on both platforms); on Linux it's installed from GitHub releases, so cloud dev boxes get it too
- **tmux** — starter config for Linux cloud dev sessions (`.tmux.conf`, symlinked on Linux only)
- **IntelliJ IDEA** — portable IDE settings backup/restore (`intellij/`, secrets excluded)

## Repo Structure

```text
.
├── install.sh                  # Entry point — detects OS, delegates
├── .zshrc                      # Cross-platform zsh config
├── .tmux.conf                  # tmux config (Linux only)
├── ghostty/config              # Ghostty terminal settings
├── ghostty/themes/ljl-dark     # Ghostty color theme
├── zellij/config.kdl           # zellij keybindings & settings
├── test.sh                     # Tests (details in tests/)
├── platform/
│   ├── common/setup.sh         # Zinit, nvm, pyenv, symlinks
│   ├── mac/
│   │   ├── install.sh          # Homebrew + Brewfile
│   │   └── Brewfile
│   └── linux/
│       ├── install.sh          # apt/yum + GitHub release fallbacks
│       └── packages.txt
├── intellij/                   # IntelliJ IDEA settings + backup/restore.sh
└── iterm2/                     # Legacy iTerm2 profiles
```

## Platform Support

- macOS (Apple Silicon / Intel) — Homebrew
- Ubuntu / Debian — apt
- Amazon Linux 2 — yum
- WSL2 — same as Linux

## Customization

**Prompt** — edit the `PROMPT=` line in `.zshrc`. Colors use bright ANSI codes (9-14). Reference: [zsh prompt expansion](https://zsh.sourceforge.io/Doc/Release/Prompt-Expansion.html).

**Terminal theme** — edit the colors in `ghostty/themes/ljl-dark`, or pick another theme in `ghostty/config`. Run `ghostty +list-themes` to browse. Reload with Cmd+Shift+,.

**Adding tools** — macOS: add to `platform/mac/Brewfile`. Linux: add to `platform/linux/packages.txt`.

## Testing

```bash
./test.sh
```

Checks the scripts, the git prompt and a real interactive shell, in a throwaway home directory. GitHub Actions runs it on every push to `main`, on macOS and on Ubuntu after a full `./install.sh`.

## Post-Install

The installer sets up nvm and pyenv but does **not** install any Node or Python versions. Install what you need:

```bash
nvm install <version>           # e.g. nvm install 22
pyenv install <version>         # e.g. pyenv install 3.12
```

## Notes

- SSH sessions force `TERM=xterm-256color` to prevent garbled input on remote hosts without Ghostty's terminfo. See [Ghostty terminfo docs](https://ghostty.org/docs/help/terminfo).
- `autossh` takes the same arguments as `ssh` and reconnects when the connection drops, e.g. `autossh -N -L 5476:127.0.0.1:5476 clouddesk2`. `tunnel clouddesk2 5476` is a shortcut for the same thing. If it keeps failing to authenticate, refresh your credentials.
- Everyday shortcuts: `z foo` jumps to a frequently used directory, `y` opens yazi and `cd`s to where you quit, `Ctrl-R` searches history, `Ctrl-T` finds files with a preview.
- Over SSH the prompt shows the hostname. To show a name of your own, put `PROMPT_HOST=clouddesk2` in `~/.zshrc.local` on that machine. That file is for per-machine settings and isn't tracked.
- `git log` and `git diff` open on a separate screen that disappears when you quit. Put `keep` in front (`keep git diff`) to leave the output in the terminal.
- History is shared across open shells. Start a command with a space to keep it out of history.
- nvm is lazy-loaded for faster shell startup — it initializes on first `node`/`npm` call, not at shell open.
