#!/bin/sh
set -e

name="$1"
git_dir=$(git rev-parse --path-format=absolute --git-common-dir)
repo_root=${git_dir%/.git}
worktrees="$repo_root/../$(basename "$repo_root")-worktrees"

case "$name" in
  *[!0-9]*)
    worktree_path="$worktrees/$name"
    git show-ref --quiet "refs/heads/$name" || git branch "$name"
    git worktree add "$worktree_path" "$name"
    ;;
  *)
    worktree_path="$worktrees/pr-$name"
    origin_slug=$(git remote get-url origin | sed -E 's#(git@[^:]+:|https?://[^/]+/)##; s#\.git$##')
    git fetch origin
    if [ -d "$worktree_path" ]; then
      git worktree remove --force "$worktree_path" 2>/dev/null || rm -rf "$worktree_path"
      git worktree prune
    fi
    git worktree add --detach "$worktree_path"
    if ! ( cd "$worktree_path" && gh pr checkout "$name" --repo "$origin_slug" ); then
      git worktree remove --force "$worktree_path" 2>/dev/null || rm -rf "$worktree_path"
      git worktree prune
      exit 1
    fi
    ;;
esac

git pack-refs --all

if [ -f "$repo_root/.worktreeinclude" ]; then
  while IFS= read -r path || [ -n "$path" ]; do
    case "$path" in ''|\#*) continue ;; esac
    path=${path%/}; path=${path%/\*\*}; path=${path%/\*}
    src="$repo_root/$path"
    if [ -d "$src" ]; then
      mkdir -p "$worktree_path/$path"
      cp -R "$src/." "$worktree_path/$path/"
    elif [ -e "$src" ]; then
      mkdir -p "$worktree_path/$(dirname "$path")"
      cp -R "$src" "$worktree_path/$path"
    fi
  done < "$repo_root/.worktreeinclude"
fi

cd "$worktree_path"
exec "${SHELL:-/bin/sh}"
