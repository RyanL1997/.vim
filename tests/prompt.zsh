# Checks _update_prompt_git against real repos in every common git state.
# Usage: zsh -f prompt.zsh <path to .zshrc> <scratch dir>   (run by test.sh)
setopt prompt_subst
zshrc=$1 work=$2 failed=0
mkdir -p $work

eval "$(sed -n '/^_update_prompt_git() {/,/^}/p' $zshrc)"
if ! (( $+functions[_update_prompt_git] )); then
  echo "  FAIL  _update_prompt_git not found in $zshrc"; exit 1
fi

export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_EDITOR=true
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com
export GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

expect() {   # expect <description> <prompt text, without colors>
  local got
  _update_prompt_git
  got=$(print -P -- "$_prompt_git" | sed $'s/\x1b\\[[0-9;]*m//g')
  if [[ $got == "$2" ]]; then
    echo "  ok    $1"
  else
    echo "  FAIL  $1: expected [$2], got [$got]"; failed=1
  fi
}
commit() { git commit -q --allow-empty -m "$1" }

cd $work;                               expect "outside a repo" ""
git init -q --bare up.git; git -C up.git symbolic-ref HEAD refs/heads/main
git clone -q up.git r 2>/dev/null; cd r; git symbolic-ref HEAD refs/heads/main
                                        expect "no commits yet" " git:(main)"
echo a > f; echo a > 'a MM b'; git add .; git commit -qm 1
git push -qu origin main
# With an upstream, git also prints "+0 -0", once mistaken for changed files
                                        expect "clean, with upstream" " git:(main)"
echo b >> f;                            expect "unstaged" " git:(main)✗"
git add f;                              expect "staged" " git:(main)+"
echo c >> f;                            expect "staged and unstaged" " git:(main)✗+"
touch u;                                expect "all marks" " git:(main)✗?+"
git reset -q --hard;                    expect "untracked" " git:(main)?"
rm u; touch 'x MM y';                   expect "untracked, odd name" " git:(main)?"
rm 'x MM y'; echo b >> 'a MM b';        expect "unstaged, odd name" " git:(main)✗"
git reset -q --hard; rm f;              expect "deleted" " git:(main)✗"
git reset -q --hard; git mv f g;        expect "renamed" " git:(main)+"
git reset -q --hard; mkdir -p d/e; cd d/e
                                        expect "subdirectory" " git:(main)"
cd ../..; commit 2; commit 3;           expect "ahead" " git:(main) ⇡2"
echo b >> f;                            expect "ahead and unstaged" " git:(main)✗ ⇡2"
git reset -q --hard; git push -q; git reset -q --hard HEAD~1
                                        expect "behind" " git:(main) ⇣1"
commit 4; commit 5;                     expect "diverged" " git:(main) ⇡2⇣1"
git checkout -q --detach
                                        expect "detached" " git:(${$(git rev-parse HEAD)[1,7]}...)"
git checkout -q main; git checkout -qb 'x%m'
                                        expect "percent in branch name" " git:(x%m)"
git checkout -q main; echo m > f; git commit -qam m
git checkout -qb other HEAD~1; echo o > f; git commit -qam o
git merge main &>/dev/null;             expect "merge conflict" " git:(other|merge)"
git merge --abort; git rebase main &>/dev/null
                                        expect "rebase conflict" " git:(other|rebase-i)"
git rebase --abort; git cherry-pick main &>/dev/null
                                        expect "cherry-pick conflict" " git:(other|cherry)"
git cherry-pick --abort; git worktree add -q ../wt -b wt 2>/dev/null; cd ../wt
                                        expect "worktree" " git:(wt)"
exit $failed
