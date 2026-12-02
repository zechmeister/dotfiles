#!/bin/sh
# Prints the worktrees of the repo in the current directory, for init.lua's open_worktree:
#   W <git dir> <branch> <path>      one line per worktree
#   T <mtime> <git dir>/logs/HEAD    last commit, checkout, pull or rebase of each worktree
#   S <branch> <subject>             last commit message of each branch
# Uses only shell builtins per worktree plus one stat and one git call, so it stays fast with hundreds of worktrees.

common=$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null) || exit 0

worktree() {
  read -r head < "$1/HEAD"
  case "$head" in
    "ref: refs/heads/"*) branch=${head#ref: refs/heads/} ;;
    *) branch=detached ;;
  esac
  printf 'W\t%s\t%s\t%s\n' "$1" "$branch" "$2"
}

worktree "$common" "${common%/.git}"
for git_dir in "$common"/worktrees/*; do
  [ -f "$git_dir/gitdir" ] || continue
  read -r dot_git < "$git_dir/gitdir"
  [ -d "${dot_git%/.git}" ] && worktree "$git_dir" "${dot_git%/.git}"
done

stat -f 'T%t%m%t%N' "$common/logs/HEAD" "$common"/worktrees/*/logs/HEAD 2>/dev/null

git for-each-ref --format='S%09%(refname:short)%09%(contents:subject)' refs/heads
