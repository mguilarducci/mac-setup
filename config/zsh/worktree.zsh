# cwt <branch>: make a git worktree in <repo>/.worktrees/<branch> and open it
# as a Herdr space with Claude Code running in it (an existing one is just
# opened). New branches start from origin's default branch. Sourced from
# zshrc.zsh. Needs herdr-app and claude, both installed as casks by install.sh.
cwt() {
  if [[ -z "$1" ]]; then
    echo "usage: cwt <branch>" >&2
    return 1
  fi

  local branch=$1 common root dir
  # The main checkout, even when run from inside another worktree.
  common=$(git rev-parse --path-format=absolute --git-common-dir) || return
  root=${common:h}
  dir="$root/.worktrees/${branch//\//-}"

  # Keep .worktrees/ out of git status without touching the repo's .gitignore.
  grep -qxF '.worktrees/' "$common/info/exclude" 2> /dev/null ||
    { mkdir -p "$common/info" && echo '.worktrees/' >> "$common/info/exclude"; }

  # Already made: just open it again.
  if [[ -d "$dir" ]]; then
    :
  elif git show-ref --verify --quiet "refs/heads/$branch"; then
    git worktree add "$dir" "$branch" || return
  else
    # A new branch starts from the latest default branch (origin/main), not
    # from wherever cwt runs. Without an origin, from the local main or master.
    local base
    if git remote get-url origin > /dev/null 2>&1; then
      git fetch --quiet origin || return
      base=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD) ||
        { git remote set-head origin --auto > /dev/null &&
          base=$(git symbolic-ref --quiet --short refs/remotes/origin/HEAD); } || return
    else
      base=main
      git show-ref --verify --quiet refs/heads/main || base=master
    fi
    # --no-track: the branch must not push to or pull from origin/main.
    git worktree add --no-track -b "$branch" "$dir" "$base" || return
  fi

  herdr-app do space.new --folder "$dir" --argv '["claude"]'
}
