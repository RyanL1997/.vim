#!/usr/bin/env bash
# Tests for this repo. Runs on macOS, Linux and WSL:  ./test.sh
# Everything happens in a throwaway HOME, so your real shell history and
# config aren't touched. Needs zsh, git and python3.
set -uo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
failed=0

section() { echo; echo "==> $1"; }
check() {   # check <description> <command...>
  local desc="$1" out; shift
  if out="$("$@" 2>&1)"; then
    echo "  ok    $desc"
  else
    echo "  FAIL  $desc"; echo "$out" | sed 's/^/          /'; failed=1
  fi
}

for tool in zsh git python3; do
  command -v "$tool" >/dev/null || { echo "Error: $tool is required"; exit 1; }
done

section "Syntax"
SCRIPTS=()
while IFS= read -r f; do SCRIPTS+=("$REPO_DIR/$f"); done \
  < <(cd "$REPO_DIR" && git ls-files --cached --others --exclude-standard '*.sh')
check ".zshrc" zsh -n "$REPO_DIR/.zshrc"
for f in "${SCRIPTS[@]}"; do check "${f#"$REPO_DIR"/}" bash -n "$f"; done
if command -v shellcheck >/dev/null; then
  check "shellcheck" shellcheck --severity=warning "${SCRIPTS[@]}"
else
  echo "  skip  shellcheck (not installed)"
fi

section "Git prompt"
zsh -f "$REPO_DIR/tests/prompt.zsh" "$REPO_DIR/.zshrc" "$TMP/prompt" || failed=1

section "Interactive shell"
TEST_HOME="$TMP/home"
mkdir -p "$TEST_HOME/.local/share"
ln -s "$REPO_DIR/.zshrc" "$TEST_HOME/.zshrc"
[[ -f ~/.fzf.zsh ]] && cp ~/.fzf.zsh "$TEST_HOME/"
# Copy zinit rather than link it, so the real one stays untouched
if [[ -d ~/.local/share/zinit ]]; then
  cp -R ~/.local/share/zinit "$TEST_HOME/.local/share/"
else
  git clone -q --depth 1 https://github.com/zdharma-continuum/zinit.git \
    "$TEST_HOME/.local/share/zinit/zinit.git"
fi
# Let zinit download the plugins first. CI has no TERM, and without one zinit
# stops after each plugin.
HOME="$TEST_HOME" TERM=xterm-256color zsh -ic exit </dev/null >"$TMP/setup.log" 2>&1
if [[ ! -d "$TEST_HOME/.local/share/zinit/snippets/OMZP::git" ]]; then
  echo "  FAIL  plugin download:"; tail -n 20 "$TMP/setup.log" | sed 's/^/          /'
  failed=1
fi
python3 "$REPO_DIR/tests/interactive.py" "$TEST_HOME" || failed=1

echo
if (( failed )); then echo "Some tests FAILED"; else echo "All tests passed"; fi
exit "$failed"
