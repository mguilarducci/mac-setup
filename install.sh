#!/usr/bin/env bash
#
# Sets up a new Mac. Safe to run more than once.
#
#   install.sh            install what is missing
#   install.sh --update   also offer updates for what is outdated

set -euo pipefail

UPDATE=false
for arg in "$@"; do
  case "$arg" in
    --update) UPDATE=true ;;
    *)
      echo "Unknown option: $arg (the only option is --update)" >&2
      exit 1
      ;;
  esac
done

ZPROFILE="$HOME/.zprofile"
ZSHRC="$HOME/.zshrc"
BREW_BIN="/opt/homebrew/bin/brew"
REPO_URL="https://github.com/mguilarducci/mac-setup.git"
# Where the repo is cloned when this script runs through curl.
REPO_CLONE="$HOME/.mac-setup"

# ---------------------------------------------------------------------------
# Load helpers from lib.sh: next to this file when run from a clone, or
# downloaded from GitHub when run through curl.
# ---------------------------------------------------------------------------
LIB_URL="https://raw.githubusercontent.com/mguilarducci/mac-setup/HEAD/lib.sh"
SCRIPT_DIR=""
if [ -n "${BASH_SOURCE[0]:-}" ]; then
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
fi
if [ -n "$SCRIPT_DIR" ] && [ -f "$SCRIPT_DIR/lib.sh" ]; then
  # shellcheck source=lib.sh
  source "$SCRIPT_DIR/lib.sh"
else
  LIB="$(curl -fsSL "$LIB_URL")"
  eval "$LIB"
fi

# Some tools install into ~/.local/bin, and cargo into ~/.cargo/bin.
# config/zsh/zprofile.zsh adds them to the PATH for new shells; this does it
# for the rest of this run.
export PATH="$HOME/.local/bin:$HOME/.cargo/bin:$PATH"

# When gum is already installed, the banner and messages use it from the start.
enable_gum
if $UPDATE; then banner "install + update"; else banner "install only"; fi

# ---------------------------------------------------------------------------
# Prerequisites: Homebrew, git, gum, and this repo (for the files in config/).
# Without gum they are listed first and installed after one yes/no question.
# When gum (and so Homebrew) is already here, they go through the menus and
# the plan like every other item (the "Prerequisites" group below).
# ---------------------------------------------------------------------------
if [ -n "$SCRIPT_DIR" ] && [ -d "$SCRIPT_DIR/config" ]; then
  REPO_DIR="$SCRIPT_DIR"
else
  REPO_DIR="$REPO_CLONE"
fi
REPO_SHOWN="${REPO_DIR/#$HOME/~}"
if [ -x "$BREW_BIN" ]; then eval "$("$BREW_BIN" shellenv bash)"; fi

NEED_BREW=false NEED_FORMULAS=() NEED_CLONE=false
command -v brew > /dev/null || NEED_BREW=true
if $USE_GUM && ! $NEED_BREW; then
  PREREQS_AS_ITEMS=true
else
  PREREQS_AS_ITEMS=false
fi

if ! $PREREQS_AS_ITEMS; then
  # git and gum come from Homebrew (macOS's own git is only a stub until the
  # developer tools are installed).
  for formula in git gum; do
    if $NEED_BREW || ! brew list --formula "$formula" &> /dev/null; then NEED_FORMULAS+=("$formula"); fi
  done
  [ -d "$REPO_DIR/.git" ] || [ "$REPO_DIR" = "$SCRIPT_DIR" ] || NEED_CLONE=true

  todo=${#NEED_FORMULAS[@]}
  if $NEED_BREW; then todo=$((todo + 1)); fi
  if $NEED_CLONE; then todo=$((todo + 1)); fi
  header "Prerequisites" "$(join_counts "$((4 - todo)) ready" "$todo to do")"
  if $NEED_BREW; then prereq_row false Homebrew missing; else prereq_row true Homebrew; fi
  for formula in git gum; do
    case " ${NEED_FORMULAS[*]:-} " in
      *" $formula "*) prereq_row false "$formula" missing ;;
      *) prereq_row true "$formula" ;;
    esac
  done
  if $NEED_CLONE; then prereq_row false "$REPO_SHOWN" "not cloned"; else prereq_row true "$REPO_SHOWN"; fi

  if [ "$todo" -gt 0 ]; then
    plan=()
    if $NEED_BREW; then plan+=("installs Homebrew"); fi
    if [ ${#NEED_FORMULAS[@]} -gt 0 ]; then plan+=("installs $(join_and "${NEED_FORMULAS[@]}") with brew"); fi
    if $NEED_CLONE; then plan+=("clones $REPO_SHOWN"); fi
    sentence="$(join_then "${plan[@]}")"
    printf '\n   %s.\n\n' "$(tr '[:lower:]' '[:upper:]' <<< "${sentence:0:1}")${sentence:1}"
    # With --update the answer defaults to yes.
    default=no
    if $UPDATE; then default=yes; fi
    if ! confirm "Continue?" "$default"; then
      printf '\n   %s\n\n' "$(paint "$GRAY" "Nothing was changed.")"
      exit 0
    fi
    echo
  fi

  # Installers run attached to the terminal: the Homebrew installer asks for
  # the password.
  if $NEED_BREW; then
    run_step "$GREEN" Homebrew installer install
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    eval "$("$BREW_BIN" shellenv bash)"
    ok "Homebrew installed"
  fi
  for formula in "${NEED_FORMULAS[@]+"${NEED_FORMULAS[@]}"}"; do
    run_step "$GREEN" "$formula" "brew formula" install
    brew install "$formula"
    ok "$formula installed"
  done
  if $NEED_CLONE; then
    run_step "$GREEN" "$REPO_SHOWN" git clone
    git clone --quiet "$REPO_URL" "$REPO_DIR"
    ok "Cloned into $REPO_SHOWN"
  fi
  # gum draws the menus and questions from here on: https://github.com/charmbracelet/gum
  enable_gum
fi
CONFIG_DIR="$REPO_DIR/config"

# ---------------------------------------------------------------------------
# App config: only the config files are symlinks into config/. Whatever the
# apps write next to them (lock files, state) stays out of the repo. Each
# function belongs to an item (item_config) and is called with "linked" to
# check the links, or "link" to make them.
# ---------------------------------------------------------------------------
conf_starship() {
  "$1" "$CONFIG_DIR/starship/starship.toml" "$HOME/.config/starship.toml"
}
conf_atuin() {
  "$1" "$CONFIG_DIR/atuin/config.toml" "$HOME/.atuin/config.toml"
}
conf_ghostty() {
  "$1" "$CONFIG_DIR/ghostty/config.ghostty" "$HOME/.config/ghostty/config.ghostty"
}
conf_nvim() {
  local file
  for file in init.lua lua .neoconf.json stylua.toml; do
    "$1" "$CONFIG_DIR/nvim/$file" "$HOME/.config/nvim/$file" || return 1
  done
  if [ "$1" = link ]; then
    note "Run nvim once to install the plugins, then :LazyHealth to check the setup."
  fi
}
# Herdr's agents read AGENTS.local.md; this points them at the rules that keep
# config/herdr-app/personal-mods.json (the installed community mods) in sync.
conf_herdr() {
  local notes="$HOME/.config/herdr-app/AGENTS.local.md"
  if [ "$1" = linked ]; then
    has_read_config "$notes" "$CONFIG_DIR" herdr-app/sync.md
    return
  fi
  read_config "$notes" "$CONFIG_DIR" herdr-app/sync.md
  note "To get the Herdr mods back, ask an agent in Herdr to restore them."
}

# ---------------------------------------------------------------------------
# Shell config: ~/.zprofile and ~/.zshrc only load the files in config/zsh,
# so other installers can still add their own lines to them. Like the app
# config functions, these are called with "linked" (check) or "link" (apply).
# ---------------------------------------------------------------------------
rc_zprofile() {
  if [ "$1" = linked ]; then
    has_source_config "$ZPROFILE" "$CONFIG_DIR" zsh/zprofile.zsh
  else
    source_config "$ZPROFILE" "$CONFIG_DIR" zsh/zprofile.zsh
  fi
}
rc_zshrc() {
  if [ "$1" = linked ]; then
    has_source_config "$ZSHRC" "$CONFIG_DIR" zsh/zshrc.zsh
  else
    source_config "$ZSHRC" "$CONFIG_DIR" zsh/zshrc.zsh
  fi
}
# Older versions of this script wrote these straight into the files.
rc_old_lines() {
  local line=remove_line block=remove_block
  if [ "$1" = linked ]; then line=line_absent block=block_absent; fi
  "$line" "$ZPROFILE" 'export PATH="$HOME/.local/bin:$PATH"' &&
    "$line" "$ZPROFILE" "eval \"\$($BREW_BIN shellenv zsh)\"" &&
    "$line" "$ZSHRC" 'eval "$(starship init zsh)"' &&
    "$block" "$ZSHRC" "# >>> op service account >>>" "# <<< op service account <<<"
}

# ---------------------------------------------------------------------------
# Tools, by category. Each line declares an item; install_items installs the
# missing ones in this order:
#   formula <formula> <name>
#   cask <cask or user/tap/cask> <name> [App.app]
#   crate <crate> <name>
#   item_note <text>      (shown after the item above)
#   item_config <function> (its config, linked right after the item above)
#   file <function> <name> <what it does>   (a shell config change)
# ---------------------------------------------------------------------------

# Only offered when gum was already installed (see Prerequisites above);
# otherwise they are done by now and show as already installed.
group "Prerequisites"
formula git "git"
formula gum "gum"
clone "$REPO_DIR" "$REPO_SHOWN"

# ---------------------------------------------------------------------------
# Terminal, prompts & shell tools. Ghostty and Starship use the Nerd Font.
# ---------------------------------------------------------------------------
group "Terminal, prompts & shell tools"
cask ghostty "Ghostty" "Ghostty.app"
item_config conf_ghostty
# cwt (config/zsh/worktree.zsh) opens worktrees in Herdr, with Claude Code.
cask herdr-app "Herdr" "Herdr.app"
item_config conf_herdr
cask font-jetbrains-mono-nerd-font "JetBrains Mono Nerd Font"
item_note "Ghostty uses it through config/ghostty. In other terminals, select \"JetBrainsMono Nerd Font\" in the font settings."
formula starship "Starship"
item_config conf_starship
formula zoxide "zoxide"
formula atuin "Atuin"
item_config conf_atuin
formula ripgrep "ripgrep"
formula fd "fd"

# ---------------------------------------------------------------------------
# Dev tools. Neovim + LazyVim (https://www.lazyvim.org) also uses ripgrep and
# fd from above (fd is needed to search in the file explorer) and the Nerd
# Font. The LazyVim config lives in config/nvim.
# ---------------------------------------------------------------------------
group "Dev tools"
formula neovim "Neovim"
item_config conf_nvim
formula tree-sitter-cli "tree-sitter CLI"
formula gh "GitHub CLI"
# mise manages per-project runtimes (Node, Python, ...): https://mise.jdx.dev
formula mise "mise"
# Global Node.js (and npm); mise overrides it in projects that pin a version.
formula node "Node.js"
# Rust's cargo builds the crates (crate items).
formula rust "Rust"
formula shellcheck "ShellCheck"
formula go "go"
# uv manages Python projects and versions; pipx installs Python CLIs into
# ~/.local/bin (already on the PATH, see above).
formula uv "uv"
formula pipx "pipx"
# Trunk's launcher (trunk check, trunk fmt); a CLI, no app.
cask trunk-io "trunk-io"
cask docker-desktop "Docker Desktop" "Docker.app"
item_note "Open Docker Desktop once to accept the license: open -a Docker"
formula mosquitto "Mosquitto (mosquitto_sub, mosquitto_pub)"

# ---------------------------------------------------------------------------
# AI
# ---------------------------------------------------------------------------
group "AI"
cask claude-code "Claude Code" # also used by cwt (config/zsh/worktree.zsh)
cask codex "Codex"
formula skillshare "Skillshare CLI"
cask runkids/tap/skillshare-app "Skillshare" "skillshare.app"
# Scrapes, crawls and maps from this Mac: https://github.com/firecrawl/firecrawl#firecrawl-local
# Not on Homebrew; built with cargo.
crate firecrawl-local "Firecrawl Local"

# ---------------------------------------------------------------------------
# Productivity
# ---------------------------------------------------------------------------
group "Productivity"
cask obsidian "Obsidian" "Obsidian.app"
cask superwhisper "Superwhisper" "superwhisper.app"
cask zen "Zen Browser" "Zen.app"

# ---------------------------------------------------------------------------
# Social networking
# ---------------------------------------------------------------------------
group "Social networking"
cask slack "Slack" "Slack.app"
cask discord "Discord" "Discord.app"

# ---------------------------------------------------------------------------
# Secrets managers (op-sa() for the 1Password CLI lives in config/zsh/op-sa.zsh)
# ---------------------------------------------------------------------------
group "Secrets managers"
cask 1password-cli "1Password CLI"
formula openbao "OpenBao"

# ---------------------------------------------------------------------------
# Shell config, offered after every category in its own menu. Only the
# entries that would change something are listed.
# ---------------------------------------------------------------------------
group "Shell config"
# shellcheck disable=SC2088 # the name is only shown, never expanded
file rc_zprofile "~/.zprofile" "add source line"
# shellcheck disable=SC2088
file rc_zshrc "~/.zshrc" "add source line"
file rc_old_lines "Old shell lines" "remove what older versions wrote"

# ---------------------------------------------------------------------------
# Check what is already installed (and, with --update, what is outdated), then
# install or update what is selected. Nothing is upgraded unless selected.
# ---------------------------------------------------------------------------
header "Checking" "packages and config links"
# The config files come from this repo: a local clone is used as it is, an
# existing ~/.mac-setup is fast-forwarded (a missing one is cloned with the
# Prerequisites items).
if [ "$REPO_DIR" != "$REPO_CLONE" ]; then
  ok "Using the local clone $REPO_SHOWN"
  repo_details "$REPO_DIR"
elif [ -d "$REPO_DIR/.git" ]; then
  if git -C "$REPO_DIR" pull --ff-only --quiet; then
    ok "$REPO_SHOWN is up to date"
  else
    note "Could not update $REPO_SHOWN; using it as it is"
  fi
  repo_details "$REPO_DIR"
fi
check_items
plan_items
choose_items
show_plan
if [ "$PLAN_CHANGES" -gt 0 ] && ! confirm "Apply this plan?"; then
  printf '   %s\n\n' "$(paint "$GRAY" "Nothing was changed.")"
  exit 0
fi
install_items

finish
