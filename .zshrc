# Kiro CLI pre block — uncomment if using Kiro on this machine.
# if [[ "$OSTYPE" == darwin* ]]; then
#   [[ -f "${HOME}/Library/Application Support/kiro-cli/shell/zshrc.pre.zsh" ]] && builtin source "${HOME}/Library/Application Support/kiro-cli/shell/zshrc.pre.zsh"
# else
#   [[ -f "${HOME}/.config/kiro-cli/shell/zshrc.pre.zsh" ]] && builtin source "${HOME}/.config/kiro-cli/shell/zshrc.pre.zsh"
# fi

# -----------------------------------------------------------------------------
# Homebrew
# -----------------------------------------------------------------------------
if [[ "$OSTYPE" == darwin* ]]; then
  [[ -f /opt/homebrew/bin/brew ]] && eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -f /home/linuxbrew/.linuxbrew/bin/brew ]]; then
  eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
fi

# -----------------------------------------------------------------------------
# History — large, deduplicated, shared across open shells
# -----------------------------------------------------------------------------
HISTFILE=$HOME/.zsh_history
HISTSIZE=120000              # above SAVEHIST so there's room to expire dups
SAVEHIST=100000
setopt share_history         # read/write the file live across shells
setopt hist_ignore_all_dups  # keep only the newest copy of a command
setopt hist_expire_dups_first
setopt hist_reduce_blanks
setopt hist_ignore_space     # a leading space keeps a command out of history

# Emacs keys, explicitly: zsh switches to vi mode when it starts with an
# inherited $EDITOR containing "vi" (nvim, below), e.g. in zellij panes.
bindkey -e

# -----------------------------------------------------------------------------
# Zsh completion system (omz-style: Tab menu, arrow keys, cached daily)
# -----------------------------------------------------------------------------
autoload -Uz compinit
# Rebuild the dump only when it's >24h old; otherwise load it with -C (skips
# the slow security audit). The (#q...) glob qualifier needs extended_glob —
# without it the test is a literal, always-non-empty string and every shell
# paid for a full rebuild. Scoped to this block so `git reset HEAD^` etc.
# don't start failing with "no matches found".
# compinit leaves an unchanged dump untouched, so bump its mtime ourselves —
# otherwise it stays "stale" forever and we're back to rebuilding every shell.
() {
  setopt local_options extended_glob
  local dump=${ZDOTDIR:-$HOME}/.zcompdump   # compinit's own default path
  if [[ -n $dump(#qN.mh+24) ]]; then
    compinit -d $dump && touch $dump
  else
    compinit -C -d $dump
  fi
}
zstyle ':completion:*' menu select
zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'
zstyle ':completion:*' group-name ''
zstyle ':completion:*:descriptions' format '%F{yellow}%d%f'
zstyle ':completion:*:messages'     format '%F{purple}%d%f'
zstyle ':completion:*:warnings'     format '%F{red}no matches for: %d%f'

# -----------------------------------------------------------------------------
# Zinit
# -----------------------------------------------------------------------------
source ~/.local/share/zinit/zinit.git/zinit.zsh

# -----------------------------------------------------------------------------
# Prompt: hand-rolled (robbyrussell-inspired, pure zsh, no external deps)
# Docs: https://zsh.sourceforge.io/Doc/Release/Prompt-Expansion.html
# -----------------------------------------------------------------------------
autoload -Uz vcs_info
zstyle ':vcs_info:git:*' check-for-changes true
zstyle ':vcs_info:git:*' unstagedstr '✗'
zstyle ':vcs_info:git:*' stagedstr  '+'

zstyle ':vcs_info:git*+set-message:*' hooks git-untracked
+vi-git-untracked() {
  if [[ $(git rev-parse --is-inside-work-tree 2>/dev/null) == 'true' ]] && \
     git status --porcelain 2>/dev/null | grep -q '^??'; then
    hook_com[unstaged]+='?'
  fi
}

zstyle ':vcs_info:git:*' formats       ' %F{12}git:(%F{9}%b%F{12})%F{11}%u%c%f'
zstyle ':vcs_info:git:*' actionformats ' %F{12}git:(%F{9}%b|%a%F{12})%f'

# Show how long a command took, if 5s or more
_cmd_start= _cmd_took=
preexec() { _cmd_start=$SECONDS }
precmd() {
  _cmd_took=
  if [[ -n $_cmd_start ]]; then
    local -i s=$(( SECONDS - _cmd_start ))
    if   (( s >= 3600 )); then _cmd_took=" $(( s / 3600 ))h$(( s % 3600 / 60 ))m"
    elif (( s >= 60 ));   then _cmd_took=" $(( s / 60 ))m$(( s % 60 ))s"
    elif (( s >= 5 ));    then _cmd_took=" ${s}s"
    fi
  fi
  _cmd_start=
  vcs_info
}
setopt prompt_subst

# Show the hostname only over SSH, so remote prompts don't look like local ones.
# For a shorter name, set PROMPT_HOST=clouddesk2 in that machine's ~/.zshrc.local
_prompt_host=
[[ -n $SSH_CONNECTION ]] && _prompt_host='%F{13}${PROMPT_HOST:-%m}%f '

PROMPT='%B%(?.%F{10}➜%f.%F{9}➜%f) '$_prompt_host'%F{14}%c%f${vcs_info_msg_0_}%F{11}${_cmd_took}%f%b '

# Plugins
zinit light zdharma-continuum/fast-syntax-highlighting
zinit light zsh-users/zsh-autosuggestions
zinit light zsh-users/zsh-completions

# omz git aliases (lightweight cherry-pick)
zinit snippet OMZP::git

# -----------------------------------------------------------------------------
# PATH & env
# -----------------------------------------------------------------------------
export PATH="$HOME/bin:$PATH"
export PATH="$HOME/.local/bin:$PATH"
export PATH="$PATH:$HOME/.toolbox/bin"

# Default editor (git commit, crontab -e, ...)
if command -v nvim >/dev/null; then
  export EDITOR=nvim
elif command -v vim >/dev/null; then
  export EDITOR=vim
fi
[[ -n $EDITOR ]] && export VISUAL=$EDITOR

# VS Code CLI (`code`) — the macOS app bundle ships it but doesn't add it to PATH
if [[ "$OSTYPE" == darwin* ]]; then
  vscode_bin="/Applications/Visual Studio Code.app/Contents/Resources/app/bin"
  [[ -d "$vscode_bin" ]] && export PATH="$PATH:$vscode_bin"
  unset vscode_bin
fi

if [[ "$OSTYPE" == darwin* ]]; then
  # Default to Corretto 25 (newest LTS; opensearch/sql builds on it), fall back
  # to Corretto 21, then brew openjdk@21 as a last resort. Switch per-shell with
  # the `jdk` helper below (e.g. `jdk 21`) for the other CI matrix leg.
  for candidate in \
      "/Library/Java/JavaVirtualMachines/amazon-corretto-25.jdk/Contents/Home" \
      "/Library/Java/JavaVirtualMachines/amazon-corretto-21.jdk/Contents/Home" \
      "/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home"; do
    if [[ -d "$candidate" ]]; then
      export JAVA_HOME="$candidate"
      break
    fi
  done
else
  # Linux: try common Corretto paths, then fall back to /etc/alternatives
  for candidate in \
      /usr/lib/jvm/amazon-corretto-21 \
      /usr/lib/jvm/java-21-amazon-corretto \
      /usr/lib/jvm/java-21-amazon-corretto.$(uname -m) \
      /usr/lib/jvm/default-java; do
    if [[ -d "$candidate" ]]; then
      export JAVA_HOME="$candidate"
      break
    fi
  done
fi
[[ -n "$JAVA_HOME" && -x "$JAVA_HOME/bin/java" ]] && export PATH="$JAVA_HOME/bin:$PATH"

# Switch the JDK for the current shell: `jdk 21` / `jdk 25` (opensearch/sql tests both)
jdk() {
  local v="${1:?usage: jdk <major-version, e.g. 21 or 25>}" home
  if [[ "$OSTYPE" == darwin* ]]; then
    home="/Library/Java/JavaVirtualMachines/amazon-corretto-$v.jdk/Contents/Home"
  else
    home="/usr/lib/jvm/amazon-corretto-$v"
  fi
  [[ -d "$home" ]] || { echo "Corretto $v not found at $home" >&2; return 1; }
  export JAVA_HOME="$home"
  export PATH="$home/bin:$PATH"
  java -version
}

# NVM (lazy-loaded: only initializes when you first call nvm/node/npm/npx)
export NVM_DIR="$HOME/.nvm"
lazy_load_nvm() {
  unset -f nvm node npm npx
  [ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"
}
nvm()  { lazy_load_nvm; nvm "$@" }
node() { lazy_load_nvm; node "$@" }
npm()  { lazy_load_nvm; npm "$@" }
npx()  { lazy_load_nvm; npx "$@" }

# pyenv
export PYENV_ROOT="$HOME/.pyenv"
[[ -d $PYENV_ROOT/bin ]] && export PATH="$PYENV_ROOT/bin:$PATH"
# --no-rehash: skip regenerating shims at every shell start (~120ms). pyenv
# already rehashes after `pyenv install` and `pip install`; run `pyenv rehash`
# by hand if a new console script ever goes missing.
command -v pyenv >/dev/null && eval "$(pyenv init - --no-rehash zsh)"

# mise (for other tools beyond node/python)
command -v mise >/dev/null && eval "$(mise activate zsh)"

# AWS / Bedrock — only activate if the `bedrock` profile is configured locally.
# Matches [bedrock] in credentials or [profile bedrock] in config; 2>/dev/null
# suppresses "no such file" when ~/.aws/ doesn't exist yet (e.g. fresh machine).
if grep -qE '^\[(profile )?bedrock\]' ~/.aws/credentials ~/.aws/config 2>/dev/null; then
  export CLAUDE_MODEL_PROVIDER="bedrock"
  export AWS_PROFILE="bedrock"
  export AWS_REGION="us-west-2"
fi

# Rust
export RUST_BACKTRACE=full

# Docker (Finch on macOS, standard socket on Linux)
if [[ "$OSTYPE" == darwin* ]]; then
  export DOCKER_HOST=unix:///Applications/Finch/lima/data/finch/sock/finch.sock
  export DOCKER_CONFIG=$HOME/.finch
fi

# -----------------------------------------------------------------------------
# Aliases
# -----------------------------------------------------------------------------
if [[ "$OSTYPE" == darwin* ]]; then
  alias ls='ls -G'
  alias ll='ls -lG'
  alias la='ls -laG'
  export LSCOLORS=ExFxBxDxCxegedabagacad
  # The same colors in GNU format, for the completion menu, fd, etc.
  export LS_COLORS='di=1;34:ln=1;35:so=1;31:pi=1;33:ex=1;32:bd=34;46:cd=34;43:su=30;41:sg=30;46:tw=30;42:ow=30;43'
else
  alias ls='ls --color=auto'
  alias ll='ls -l --color=auto'
  alias la='ls -la --color=auto'
  command -v dircolors >/dev/null && eval "$(dircolors -b)"
fi
# Color the Tab completion menu like ls. Must come after LS_COLORS is set.
zstyle ':completion:*' list-colors ${(s.:.)LS_COLORS}
alias grep='grep --color=auto'

# Force a universally-supported TERM for SSH sessions (avoids garbled input
# when the remote host doesn't have ghostty/iterm2 terminfo installed)
ssh() { TERM=xterm-256color command ssh "$@" }

# autossh: same syntax as ssh, but reconnects when the connection drops.
#   autossh -N -L 5476:127.0.0.1:5476 clouddesk2
# PORT=0 disables autossh's own monitor port; ssh keepalives detect dead links
# (~45s). GATETIME=0 keeps retrying even if the first connection fails.
autossh() {
  TERM=xterm-256color AUTOSSH_PORT=0 AUTOSSH_GATETIME=0 command autossh \
    -o ServerAliveInterval=15 -o ServerAliveCountMax=3 \
    -o ExitOnForwardFailure=yes "$@"
}

# Shortcut for a loopback-only forward: tunnel <host> <port> [remote_port]
tunnel() {
  if (( $# < 2 || $# > 3 )); then
    echo "usage: tunnel <host> <port> [remote_port]" >&2
    return 1
  fi
  autossh -N -o BatchMode=yes -L "127.0.0.1:$2:127.0.0.1:${3:-$2}" "$1"
}

# -----------------------------------------------------------------------------
# fzf
# -----------------------------------------------------------------------------
if [[ -f ~/.fzf.zsh ]]; then
  source ~/.fzf.zsh
elif command -v fzf >/dev/null; then
  # Package-manager installs don't create ~/.fzf.zsh. `fzf --zsh` needs 0.48+;
  # older Debian/Ubuntu packages ship the scripts as docs instead.
  if fzf --zsh &>/dev/null; then
    source <(fzf --zsh)
  else
    for f in /usr/share/doc/fzf/examples/{key-bindings,completion}.zsh; do
      [[ -f $f ]] && source $f
    done
    unset f
  fi
fi

# fd: include dotfiles, respect .gitignore. bat: preview for Ctrl-T.
if command -v fd >/dev/null; then
  export FZF_DEFAULT_COMMAND='fd --type f --hidden --exclude .git'
  export FZF_CTRL_T_COMMAND=$FZF_DEFAULT_COMMAND
  export FZF_ALT_C_COMMAND='fd --type d --hidden --exclude .git'
fi
command -v bat >/dev/null && \
  export FZF_CTRL_T_OPTS="--preview 'bat --color=always --style=numbers --line-range=:300 {}'"

# less: use a separate screen that vanishes on quit, like omz did. (With LESS
# unset, git uses FRX, and X leaves the output in the terminal.) F prints
# output that fits on one screen directly, but before less 530 it could make
# short output vanish, so leave it out there (e.g. AL2).
if command -v less >/dev/null; then
  export LESS=-R
  [[ "$(less --version 2>/dev/null)" =~ '^less ([0-9]+)' ]] && (( match[1] >= 530 )) && LESS=-FR
fi
# `keep git diff` leaves the output in the terminal, just this once. The
# trailing space lets aliases follow it, e.g. `keep gd`.
alias keep='LESS=-FRX '

# delta as git's pager. Set here rather than in git config, so machines
# without delta keep the default pager. n/N jump between files.
command -v delta >/dev/null && export GIT_PAGER='delta --dark --navigate'

# yazi: `y` opens it and cds to wherever you quit (Q quits without cd)
if command -v yazi >/dev/null; then
  y() {
    local tmp cwd
    tmp=$(mktemp -t yazi-cwd.XXXXXX) || return
    command yazi "$@" --cwd-file="$tmp"
    cwd=$(<"$tmp")
    [[ -n $cwd && $cwd != "$PWD" ]] && builtin cd -- "$cwd"
    command rm -f -- "$tmp"
  }
fi

# -----------------------------------------------------------------------------
# Kiro integration — uncomment if using Kiro on this machine.
# -----------------------------------------------------------------------------
# [[ "$TERM_PROGRAM" == "kiro" ]] && command -v kiro >/dev/null && . "$(kiro --locate-shell-integration-path zsh)"
#
# Kiro CLI post block.
# if [[ "$OSTYPE" == darwin* ]]; then
#   [[ -f "${HOME}/Library/Application Support/kiro-cli/shell/zshrc.post.zsh" ]] && builtin source "${HOME}/Library/Application Support/kiro-cli/shell/zshrc.post.zsh"
# else
#   [[ -f "${HOME}/.config/kiro-cli/shell/zshrc.post.zsh" ]] && builtin source "${HOME}/.config/kiro-cli/shell/zshrc.post.zsh"
# fi

export PATH=$HOME/.toolbox/bin:$PATH

# Added by AIM CLI
export PATH="$HOME/.aim/mcp-servers:$PATH"

# Per-machine settings, not tracked in this repo
[[ -f ~/.zshrc.local ]] && source ~/.zshrc.local

# zoxide: `z foo` jumps to a frequently used dir. Keep last — it hooks chpwd
# and must see the final PATH.
command -v zoxide >/dev/null && eval "$(zoxide init zsh)"
