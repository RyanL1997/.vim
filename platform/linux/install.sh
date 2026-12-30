#!/usr/bin/env bash
# Linux setup — works on Debian/Ubuntu (apt), Amazon Linux 2 (yum), and similar.
# Designed to degrade gracefully: missing packages don't abort the install,
# and modern tools (fzf, ripgrep, neovim) fall back to GitHub releases when
# the distro repos don't carry them.

set -uo pipefail   # note: no `-e` — we handle failures per-package below

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Linux setup"

# --- detect package manager --------------------------------------------------
if command -v apt &>/dev/null; then
  PKG_MGR="apt"
elif command -v yum &>/dev/null; then
  PKG_MGR="yum"
else
  echo "Error: no supported package manager found (apt or yum)"
  exit 1
fi
echo "    Package manager: $PKG_MGR"

# --- detect architecture (for GitHub release fallbacks) ----------------------
ARCH_RAW="$(uname -m)"
case "$ARCH_RAW" in
  x86_64|amd64)   RG_ARCH="x86_64-unknown-linux-musl"; NVIM_ARCH="x86_64"; BTOP_ARCH="x86_64-unknown-linux-musl"  ;;
  aarch64|arm64)  RG_ARCH="aarch64-unknown-linux-gnu"; NVIM_ARCH="arm64";  BTOP_ARCH="aarch64-unknown-linux-musl" ;;
  *)              echo "Warning: unknown arch $ARCH_RAW — fallbacks may fail"
                  RG_ARCH="x86_64-unknown-linux-musl"; NVIM_ARCH="x86_64"; BTOP_ARCH="x86_64-unknown-linux-musl"  ;;
esac
# zellij and btop both ship static musl builds under the same target triple
ZELLIJ_ARCH="$BTOP_ARCH"

# --- install packages from packages.txt, one at a time (don't abort on miss) -
echo "==> Installing packages (missing ones are skipped; fallbacks run after)..."
mapfile -t PACKAGES < <(grep -v '^#' "$SCRIPT_DIR/packages.txt" | grep -v '^$')

[[ "$PKG_MGR" == "apt" ]] && sudo apt update -y
for pkg in "${PACKAGES[@]}"; do
  if [[ "$PKG_MGR" == "apt" ]]; then
    sudo apt install -y "$pkg" 2>/dev/null && echo "    [ok]  $pkg" || echo "    [skip] $pkg (not in repo)"
  else
    sudo yum install -y "$pkg" 2>/dev/null && echo "    [ok]  $pkg" || echo "    [skip] $pkg (not in repo)"
  fi
done

# --- pyenv build dependencies (needed later for `pyenv install <version>`) ---
echo "==> Installing pyenv build dependencies..."
if [[ "$PKG_MGR" == "apt" ]]; then
  sudo apt install -y \
    build-essential libssl-dev zlib1g-dev libbz2-dev libreadline-dev \
    libsqlite3-dev libncursesw5-dev xz-utils tk-dev libxml2-dev libxmlsec1-dev \
    libffi-dev liblzma-dev 2>/dev/null || true
elif [[ "$PKG_MGR" == "yum" ]]; then
  sudo yum groupinstall -y "Development Tools" 2>/dev/null || true
  sudo yum install -y \
    gcc make zlib-devel bzip2 bzip2-devel readline-devel sqlite sqlite-devel \
    openssl-devel xz xz-devel libffi-devel ncurses-devel 2>/dev/null || true
fi

# --- fzf fallback ------------------------------------------------------------
if ! command -v fzf &>/dev/null; then
  echo "==> Installing fzf from git..."
  git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
  ~/.fzf/install --key-bindings --completion --no-update-rc --no-bash --no-fish
fi

# --- ripgrep fallback --------------------------------------------------------
if ! command -v rg &>/dev/null; then
  echo "==> Installing ripgrep ($ARCH_RAW) from GitHub release..."
  RG_VERSION=$(curl -s https://api.github.com/repos/BurntSushi/ripgrep/releases/latest | grep tag_name | cut -d '"' -f 4)
  if [[ -z "$RG_VERSION" ]]; then
    echo "    [warn] could not fetch ripgrep version — skipping"
  else
    TARBALL="ripgrep-${RG_VERSION}-${RG_ARCH}.tar.gz"
    TMPDIR_RG="$(mktemp -d)"
    pushd "$TMPDIR_RG" >/dev/null
    if curl -fLO "https://github.com/BurntSushi/ripgrep/releases/download/${RG_VERSION}/${TARBALL}"; then
      tar xzf "$TARBALL"
      sudo cp "ripgrep-${RG_VERSION}-${RG_ARCH}/rg" /usr/local/bin/ && echo "    [ok] rg installed"
    else
      echo "    [warn] ripgrep release download failed — skipping"
    fi
    popd >/dev/null
    rm -rf "$TMPDIR_RG"
  fi
fi

# --- neovim fallback ---------------------------------------------------------
if ! command -v nvim &>/dev/null; then
  echo "==> Installing neovim ($ARCH_RAW) from GitHub release..."
  TARBALL="nvim-linux-${NVIM_ARCH}.tar.gz"
  TMPDIR_NV="$(mktemp -d)"
  pushd "$TMPDIR_NV" >/dev/null
  if curl -fLO "https://github.com/neovim/neovim/releases/latest/download/${TARBALL}"; then
    sudo tar xzf "$TARBALL" -C /usr/local --strip-components=1 && echo "    [ok] nvim installed"
  else
    echo "    [warn] neovim release download failed — skipping"
  fi
  popd >/dev/null
  rm -rf "$TMPDIR_NV"
fi

# --- btop fallback -----------------------------------------------------------
# Static musl binary from GitHub releases (aristocratos/btop). Covers AL2 and
# any distro whose repos lack btop; WSL2 uses this same path.
if ! command -v btop &>/dev/null; then
  echo "==> Installing btop ($ARCH_RAW) from GitHub release..."
  TARBALL="btop-${BTOP_ARCH}.tar.gz"
  TMPDIR_BT="$(mktemp -d)"
  pushd "$TMPDIR_BT" >/dev/null
  if curl -fLO "https://github.com/aristocratos/btop/releases/latest/download/${TARBALL}"; then
    tar xzf "$TARBALL"
    sudo cp btop/bin/btop /usr/local/bin/ && echo "    [ok] btop installed"
  else
    echo "    [warn] btop release download failed — skipping"
  fi
  popd >/dev/null
  rm -rf "$TMPDIR_BT"
fi

# --- zellij ------------------------------------------------------------------
# Not in the default apt/yum repos, so always use the static musl release.
# On cloud dev boxes this is what keeps long-running agent sessions alive:
# detach (or just drop the SSH connection), come back, `zellij attach`.
if ! command -v zellij &>/dev/null; then
  echo "==> Installing zellij ($ARCH_RAW) from GitHub release..."
  TARBALL="zellij-${ZELLIJ_ARCH}.tar.gz"
  TMPDIR_ZJ="$(mktemp -d)"
  pushd "$TMPDIR_ZJ" >/dev/null
  if curl -fLO "https://github.com/zellij-org/zellij/releases/latest/download/${TARBALL}"; then
    tar xzf "$TARBALL"
    sudo cp zellij /usr/local/bin/ && echo "    [ok] zellij installed"
  else
    echo "    [warn] zellij release download failed — skipping"
  fi
  popd >/dev/null
  rm -rf "$TMPDIR_ZJ"
fi

# --- zoxide, delta, fd, bat, yazi --------------------------------------------
# Debian/Ubuntu rename two binaries to avoid clashes; .zshrc expects fd and bat.
for pair in fdfind:fd batcat:bat; do
  if ! command -v "${pair#*:}" &>/dev/null && command -v "${pair%%:*}" &>/dev/null; then
    sudo ln -s "$(command -v "${pair%%:*}")" "/usr/local/bin/${pair#*:}" \
      && echo "    [ok] linked ${pair#*:} -> ${pair%%:*}"
  fi
done

# install_release <binary> <github repo> <asset name; VERSION is filled in>
# Finds the latest version from the releases/latest redirect, not the GitHub
# API, whose anonymous rate limit is often used up on shared cloud networks.
# Skips if already installed. Test-runs the binary first, so one that doesn't
# work here (e.g. needs a newer glibc) is never put on PATH.
install_release() {
  local bin="$1" repo="$2" asset="$3" tag url tmp exe
  command -v "$bin" &>/dev/null && return 0
  echo "==> Installing $bin ($ARCH_RAW) from GitHub release..."
  tag=$(curl -fsSL -o /dev/null -w '%{url_effective}' "https://github.com/$repo/releases/latest")
  tag="${tag##*/}"
  if [[ ! "$tag" =~ ^v?[0-9] ]]; then
    echo "    [warn] could not find the latest $bin version — skipping"
    return 0
  fi
  url="https://github.com/$repo/releases/download/$tag/${asset//VERSION/${tag#v}}"
  tmp="$(mktemp -d)"
  if curl -fsSL -o "$tmp/archive" "$url"; then
    mkdir "$tmp/out"
    case "$url" in
      *.zip) unzip -q "$tmp/archive" -d "$tmp/out" ;;
      *)     tar xzf "$tmp/archive" -C "$tmp/out" ;;
    esac
    exe="$(find "$tmp/out" -type f -name "$bin" | head -n 1)"
    if [[ -n "$exe" ]] && chmod +x "$exe" && "$exe" --version &>/dev/null; then
      sudo cp "$exe" /usr/local/bin/ && echo "    [ok] $bin installed"
    else
      echo "    [warn] $bin doesn't run on this system — skipping"
    fi
  else
    echo "    [warn] $bin release download failed — skipping"
  fi
  rm -rf "$tmp"
}

# BTOP_ARCH is the static musl triple; delta only ships glibc on arm64.
DELTA_ARCH="$BTOP_ARCH"
[[ "$DELTA_ARCH" == aarch64-* ]] && DELTA_ARCH="aarch64-unknown-linux-gnu"
install_release zoxide ajeetdsouza/zoxide "zoxide-VERSION-${BTOP_ARCH}.tar.gz"
install_release delta  dandavison/delta   "delta-VERSION-${DELTA_ARCH}.tar.gz"
install_release fd     sharkdp/fd         "fd-vVERSION-${BTOP_ARCH}.tar.gz"
install_release bat    sharkdp/bat        "bat-vVERSION-${BTOP_ARCH}.tar.gz"
install_release yazi   sxyazi/yazi        "yazi-${BTOP_ARCH}.zip"

echo "==> Linux setup complete"
