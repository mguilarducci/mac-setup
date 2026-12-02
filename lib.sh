#!/usr/bin/env bash
#
# Logging and install helpers used by install.sh. Meant to be sourced.

# ---------------------------------------------------------------------------
# Palette: every color the script prints, defined once. Hex colors are
# truecolor, numbers are 256-color. gum takes the same values.
# ---------------------------------------------------------------------------
ACCENT="#F780E2" # fuchsia: titles, cursor, spinner
GREEN="#02BF87"  # install, success
BLUE="#82AAFF"   # update
VIOLET="#BB9AF7" # config
GRAY=245         # subtitles, hints, details
DIM=240          # things already done
YELLOW=3         # warnings (the terminal's own yellow)
TEXT="#FFFDF5"   # the highlighted answer in a Yes/No menu

# gum drops colors when its output is captured in $(...) or redirected.
export CLICOLOR_FORCE=1

COLOR=false
if [ -t 1 ]; then
  COLOR=true
fi

# paint <color> <text> [bold]: prints <text> in a palette color (no newline).
# With gum it is gum style, as in the approved screens; before gum exists
# (plain mode) it writes the same colors as raw terminal escapes. Plain text
# when the output isn't a terminal.
paint() {
  local hex bold=""
  if $USE_GUM; then
    gum style ${3:+--bold} --foreground "$1" "$2" | tr -d '\n'
    return
  fi
  if ! $COLOR; then
    printf '%s' "$2"
    return
  fi
  if [ -n "${3:-}" ]; then bold=$'\033[1m'; fi
  if [ "${1:0:1}" = "#" ]; then
    hex="${1:1}"
    printf '%s\033[38;2;%d;%d;%dm%s\033[0m' "$bold" "0x${hex:0:2}" "0x${hex:2:2}" "0x${hex:4:2}" "$2"
  else
    printf '%s\033[38;5;%sm%s\033[0m' "$bold" "$1" "$2"
  fi
}

# ---------------------------------------------------------------------------
# Logging
# ---------------------------------------------------------------------------
UPDATE="${UPDATE:-false}" # install.sh --update
USE_GUM=false

# Switches the log helpers (and later the menus) to gum when it is available
# and we are on a terminal. Commands still print straight to the terminal:
# gum only styles our messages.
enable_gum() {
  if [ -t 1 ] && command -v gum > /dev/null; then
    USE_GUM=true
  fi
}

# banner <mode>: the program banner, a rounded fuchsia box with the mode in gray.
# Before gum exists, the same box is drawn by hand.
banner() {
  local text="mac-setup  $1" line="" i
  if $USE_GUM; then
    gum style --border rounded --border-foreground "$ACCENT" --padding "0 2" --margin "1 1 0 1" \
      "$(paint "$ACCENT" mac-setup bold)  $(paint "$GRAY" "$1")"
    return
  fi
  for ((i = 0; i < ${#text} + 4; i++)); do line+="─"; done
  printf '\n %s\n' "$(paint "$ACCENT" "╭${line}╮")"
  printf ' %s  %s  %s  %s\n' "$(paint "$ACCENT" '│')" "$(paint "$ACCENT" mac-setup bold)" \
    "$(paint "$GRAY" "$1")" "$(paint "$ACCENT" '│')"
  printf ' %s\n' "$(paint "$ACCENT" "╰${line}╯")"
}

# header <title> [subtitle]: bold fuchsia title, gray subtitle on the same line.
header() {
  printf '\n %s  %s\n\n' "$(paint "$ACCENT" "$1" bold)" "$(paint "$GRAY" "${2:-}")"
}

# category <title> [subtitle]: a header without bold, for groups inside a header.
category() {
  printf '   %s  %s\n' "$(paint "$ACCENT" "$1")" "$(paint "$GRAY" "${2:-}")"
}

step() {
  printf '   %s %s\n' "$(paint "$ACCENT" '→')" "$1"
}

# ok <message> [detail]: a result, with an optional gray detail.
ok() {
  if [ -n "${2:-}" ]; then
    printf '   %s %s  %s\n' "$(paint "$GREEN" '✓')" "$1" "$(paint "$GRAY" "$2")"
  else
    printf '   %s %s\n' "$(paint "$GREEN" '✓')" "$1"
  fi
}

skip() {
  printf '   %s\n' "$(paint "$GRAY" "· $1")"
}

# note <message> [message for the end]: a warning, shown now and again in the
# Warnings block at the end (with the second message when given).
WARNINGS=()
note() {
  printf '   %s\n' "$(paint "$YELLOW" "! $1")"
  WARNINGS+=("${2:-$1}")
}

# detail <key> <value>: an indented gray key/value line under the previous message.
detail() {
  printf '     %s\n' "$(paint "$GRAY" "$1: $2")"
}

# spin <title> <command...>: runs a read-only check under a fuchsia spinner.
# Never use it for anything that can ask for a password or a confirmation
# (brew install, sudo, installers): the spinner hides their prompts.
spin() {
  local title="$1"
  shift
  if $USE_GUM; then
    gum spin --spinner minidot --spinner.foreground "$ACCENT" --title " $title" -- "$@"
  else
    "$@"
  fi
}

# confirm <question> [yes]: a Yes/No menu that starts on "No, cancel" (on
# "Yes, apply" when the second argument is "yes") and reads from the terminal
# (also when piped from curl). Says no when there is no terminal.
confirm() {
  local answer start='No\, cancel' hint="[y/N]" # --selected splits on commas
  if [ "${2:-}" = yes ]; then start='Yes\, apply' hint="[Y/n]"; fi
  if ! { : < /dev/tty; } 2> /dev/null; then
    return 1
  fi
  if $USE_GUM; then
    answer="$(gum choose --padding "0 3" --header "$1" --header.foreground "$GRAY" \
      --cursor "❯ " --cursor.foreground "$ACCENT" \
      --selected-prefix "◉ " --unselected-prefix "○ " --cursor-prefix "○ " \
      --selected.foreground "$TEXT" --item.foreground "$GRAY" \
      --selected "$start" "Yes, apply" "No, cancel" < /dev/tty)"
    [ "$answer" = "Yes, apply" ]
  else
    read -r -p "   $1 $hint " answer < /dev/tty
    if [ -z "$answer" ]; then [ "${2:-}" = yes ]; else [[ "$answer" =~ ^[Yy] ]]; fi
  fi
}

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
# Appends a line to a file unless it is already there.
add_line() {
  if grep -qxF "$2" "$1" 2> /dev/null; then
    skip "Already in $1: $2"
  else
    echo "$2" >> "$1"
    ok "Added to $1: $2"
  fi
}

# Removes a line from a file if it is there (exact match).
remove_line() {
  local file="$1" line="$2" tmp
  grep -qxF "$line" "$file" 2> /dev/null || return 0
  tmp="$(mktemp)"
  grep -vxF "$line" "$file" > "$tmp" || true
  cat "$tmp" > "$file"
  rm -f "$tmp"
  ok "Removed from $file: $line"
}

# remove_block <file> <start marker> <end marker>
# Removes the lines from the start marker to the end marker, inclusive.
remove_block() {
  local file="$1" start="$2" end="$3" tmp
  grep -qxF "$start" "$file" 2> /dev/null || return 0
  tmp="$(mktemp)"
  awk -v s="$start" -v e="$end" '$0 == s { skip = 1 } !skip { print } $0 == e { skip = 0 }' "$file" > "$tmp"
  cat "$tmp" > "$file"
  rm -f "$tmp"
  ok "Removed the block \"$start\" from $file"
}

# source_config <rc file> <config dir> <path under config dir>
# Makes <rc file> source <config dir>/<path>. Lines that source the same file
# from another copy of the repo (e.g. an old clone) are removed.
source_config() {
  local file="$1" dir="$2" rel="$3" want old olds
  want="source \"$dir/$rel\""
  olds="$(grep -F "/config/$rel\"" "$file" 2> /dev/null | grep -E '^source "' || true)"
  while IFS= read -r old; do
    if [ -n "$old" ] && [ "$old" != "$want" ]; then
      remove_line "$file" "$old"
    fi
  done <<< "$olds"
  add_line "$file" "$want"
}

# read_config <notes file> <config dir> <path under config dir>
# Makes an agent notes file (like AGENTS.local.md) say "Also read
# <config dir>/<path>.". Lines that point at the same file in another copy of
# the repo (e.g. an old clone) are removed.
read_config() {
  local file="$1" dir="$2" rel="$3" want old olds
  want="Also read $dir/$rel."
  olds="$(grep -F "/config/$rel." "$file" 2> /dev/null | grep -E '^Also read ' || true)"
  while IFS= read -r old; do
    if [ -n "$old" ] && [ "$old" != "$want" ]; then
      remove_line "$file" "$old"
    fi
  done <<< "$olds"
  mkdir -p "$(dirname "$file")"
  add_line "$file" "$want"
}

# has_read_config <notes file> <config dir> <path under config dir>: true when
# read_config has nothing to do.
has_read_config() {
  grep -qxF "Also read $2/$3." "$1" 2> /dev/null
}

# has_source_config <rc file> <config dir> <path under config dir>: true when
# source_config has nothing to do.
has_source_config() {
  local want="source \"$2/$3\""
  grep -qxF "$want" "$1" 2> /dev/null &&
    ! grep -F "/config/$3\"" "$1" | grep -E '^source "' | grep -qvxF "$want"
}

# line_absent <file> <line> / block_absent <file> <start> <end>: true when
# remove_line / remove_block have nothing to do.
line_absent() {
  ! grep -qxF "$2" "$1" 2> /dev/null
}
block_absent() {
  line_absent "$1" "$2"
}

# linked <source> <target>: true when <target> already links to <source>.
linked() {
  [ -L "$2" ] && [ "$(readlink "$2")" = "$1" ]
}

# link <source> <target>
# Points <target> at <source> with a symlink. A symlink already at <target>
# is replaced; a real file or directory is moved to <target>.bak.<timestamp>.
link() {
  local src="$1" dst="$2" backup
  if linked "$src" "$dst"; then
    skip "$dst already links to $src"
    return
  fi
  mkdir -p "$(dirname "$dst")"
  if [ -L "$dst" ]; then
    rm "$dst"
    ln -s "$src" "$dst"
    ok "Relinked $dst -> $src"
    return
  fi
  if [ -e "$dst" ]; then
    backup="$dst.bak.$(date +%Y%m%d%H%M%S)"
    mv "$dst" "$backup"
    note "Moved the old $dst to $backup"
  fi
  ln -s "$src" "$dst"
  ok "Linked $dst -> $src"
}

# repo_details <repo dir>
# Prints where the repo comes from and the commit in use, e.g.
#   url: https://github.com/<owner>/<repo>.git
#   source: github:<owner>/<repo>
#   commit: 1a2b3c4
repo_details() {
  local url path host
  url="$(git -C "$1" remote get-url origin 2> /dev/null || true)"
  if [ -n "$url" ]; then
    path="${url#*://}" # drop https://, ssh://
    path="${path#*@}"  # drop git@
    host="${path%%[:/]*}"
    path="${path#*[:/]}"
    detail url "$url"
    detail source "${host%%.*}:${path%.git}"
  fi
  detail commit "$(git -C "$1" rev-parse --short HEAD)"
}

# ---------------------------------------------------------------------------
# Items: the tools install.sh declares, one array per field (bash 3.2 has no
# associative arrays). Item i is I_KIND[i], I_ID[i], ...
# ---------------------------------------------------------------------------
I_GROUP=() I_KIND=() I_ID=() I_NAME=() I_APP=() I_NOTE=() I_CONF=()
I_STATUS=() # set by check_items: missing, installed, or outdated (--update)
I_FROM=() I_TO=() # set by check_items: the versions of an outdated item
I_CONF_OK=() # set by check_items: true when the item's config is linked
I_ACTION=()  # set by plan_items: install, update, config (only its config is
#              missing), or none when already done; skip when deselected
GROUP=""

# group <name>: the category for the items declared after it.
group() {
  GROUP="$1"
}

# item <kind> <id> <name> [App.app]
item() {
  I_GROUP+=("$GROUP")
  I_KIND+=("$1")
  I_ID+=("$2")
  I_NAME+=("$3")
  I_APP+=("${4:-}")
  I_NOTE+=("")
  I_CONF+=("")
}
formula() { item formula "$@"; }
cask() { item cask "$@"; }
crate() { item crate "$@"; }
# file <function> <name> <what it does>: a shell config change. Its status is
# the function's check (see install.sh), like an item's config.
file() {
  item file "$3" "$2"
  item_config "$1"
}
# clone <dir> <name>: this repo, cloned from REPO_URL (set by install.sh).
clone() { item clone "$@"; }

# item_config <function>: the config of the last declared item, a function
# that links it (see install.sh).
item_config() {
  I_CONF[${#I_CONF[@]} - 1]="$1"
}

# item_note <text>: a note shown after the last declared item.
item_note() {
  I_NOTE[${#I_NOTE[@]} - 1]="$1"
}

# check_items: sets I_STATUS for every item from one look at brew and cargo,
# under the spinner (read-only, nothing here can prompt). With --update it
# first updates Homebrew's package lists and also looks for outdated items.
check_items() {
  local dir i id line missing=0 outdated=0 links packages=0
  dir="$(mktemp -d)"
  if $UPDATE; then
    if spin "Updating Homebrew…" brew update; then
      ok "Homebrew updated" "$(brew --version | awk 'NR == 1 { print $2 }')"
    else
      note "Could not update Homebrew; outdated packages may be missing from the list"
    fi
  fi
  spin "Looking at installed packages…" bash -c '
    brew list --formula -1 > "$1/formulas"
    brew list --cask -1 > "$1/casks"
    if command -v cargo > /dev/null; then cargo install --list > "$1/crates"; else : > "$1/crates"; fi
    # Lines like "neovim (0.11.2) < 0.11.3" or "ghostty (1.1) != 1.2".
    : > "$1/outdated"
    if $2; then
      brew outdated --formula --verbose >> "$1/outdated" 2> /dev/null || true
      brew outdated --cask --verbose >> "$1/outdated" 2> /dev/null || true
    fi
  ' _ "$dir" "$UPDATE"
  for ((i = 0; i < ${#I_ID[@]}; i++)); do
    id="${I_ID[i]}"
    I_STATUS[i]=missing
    case "${I_KIND[i]}" in
      formula) grep -qxF "$id" "$dir/formulas" && I_STATUS[i]=installed ;;
      # A third-party cask (user/tap/cask) is listed by its last part. An app
      # installed outside Homebrew also counts, or brew would fail on it.
      cask)
        if grep -qxF "${id##*/}" "$dir/casks" || { [ -n "${I_APP[i]}" ] && [ -d "/Applications/${I_APP[i]}" ]; }; then
          I_STATUS[i]=installed
        fi
        ;;
      # cargo has no outdated list: with --update an installed crate is always
      # offered, and cargo install rebuilds it only when crates.io has a newer
      # version (a known limitation; see the #51 spec).
      crate)
        if grep -q "^$id v" "$dir/crates"; then
          I_STATUS[i]=installed
          if $UPDATE; then I_STATUS[i]=outdated; fi
        fi
        ;;
      clone) [ -d "$id/config" ] && I_STATUS[i]=installed ;;
      file) I_STATUS[i]=installed ;;
    esac
    I_FROM[i]="" I_TO[i]=""
    if [ "${I_STATUS[i]}" = outdated ]; then outdated=$((outdated + 1)); fi
    if [ "${I_STATUS[i]}" = installed ] && { [ "${I_KIND[i]}" = formula ] || [ "${I_KIND[i]}" = cask ]; }; then
      line="$(awk -v name="${id##*/}" '$1 == name { print; exit }' "$dir/outdated")"
      if [ -n "$line" ]; then
        I_STATUS[i]=outdated
        I_FROM[i]="$(awk '{ gsub(/[()]/, "", $2); print $2 }' <<< "$line")"
        I_TO[i]="$(awk '{ print $NF }' <<< "$line")"
        outdated=$((outdated + 1))
      fi
    fi
    if [ "${I_KIND[i]}" != file ]; then packages=$((packages + 1)); fi
    if [ "${I_STATUS[i]}" = missing ]; then missing=$((missing + 1)); fi
  done
  rm -rf "$dir"
  ok "$(count "$packages" package) checked" "$(join_counts "$missing missing" "$outdated outdated")"

  missing=0 links=0
  for ((i = 0; i < ${#I_ID[@]}; i++)); do
    I_CONF_OK[i]=true
    if [ -z "${I_CONF[i]}" ]; then continue; fi
    links=$((links + 1))
    if ! "${I_CONF[i]}" linked; then
      I_CONF_OK[i]=false
      missing=$((missing + 1))
    fi
  done
  ok "$(count "$links" "config link") checked" "$missing missing"
}

# plan_items: decides each item's action from its status.
plan_items() {
  local i
  for ((i = 0; i < ${#I_ID[@]}; i++)); do
    if [ "${I_STATUS[i]}" = missing ]; then
      I_ACTION[i]=install
    elif [ "${I_STATUS[i]}" = outdated ]; then
      I_ACTION[i]=update
    elif ! ${I_CONF_OK[i]}; then
      I_ACTION[i]=config
    else
      I_ACTION[i]=none
    fi
  done
}

# count <n> <word>: "1 change", "3 changes".
count() {
  if [ "$1" -eq 1 ]; then printf '%s %s' "$1" "$2"; else printf '%s %ss' "$1" "$2"; fi
}

# join_counts <part>...: joins the parts with " · ", leaving out those that
# start with 0 ("0 done").
join_counts() {
  local out="" part
  for part in "$@"; do
    case "$part" in 0\ *) ;; *) out="${out:+$out · }$part" ;; esac
  done
  printf '%s' "$out"
}

# join_and <word>...: "git", "git and gum", "a, b and c".
join_and() {
  local out="$1"
  shift
  while [ $# -gt 1 ]; do out="$out, $1"; shift; done
  if [ $# -eq 1 ]; then out="$out and $1"; fi
  printf '%s' "$out"
}

# join_then <part>...: "a, then b, then c".
join_then() {
  local out="$1"
  shift
  while [ $# -gt 0 ]; do out="$out, then $1"; shift; done
  printf '%s' "$out"
}

# prereq_row <ready: true/false> <name> [reason]: a line of the prerequisites
# list, a green ✓ when ready, a gray ○ and the reason when not.
prereq_row() {
  if $1; then
    printf '   %s %s\n' "$(paint "$GREEN" ✓)" "$2"
  else
    printf '   %s %-13s %s\n' "$(paint "$GRAY" ○)" "$2" "$(paint "$GRAY" "$3")"
  fi
}

# installer <kind>: how an item is installed, as shown to the user.
installer() {
  case "$1" in
    formula) printf 'brew formula' ;;
    cask) printf 'brew cask' ;;
    crate) printf 'cargo' ;;
    clone) printf 'git' ;;
    file) printf 'file' ;;
  esac
}

# verb <kind>: the word for installing an item of that kind.
verb() {
  if [ "$1" = clone ]; then printf 'clone'; else printf 'install'; fi
}

# conf_runs <i>: true when item <i>'s config is linked in this run: with an
# install, when only the config is missing, or with an update when it is too.
conf_runs() {
  [ -n "${I_CONF[$1]}" ] || return 1
  case "${I_ACTION[$1]}" in
    install | config) return 0 ;;
    update) ! ${I_CONF_OK[$1]} ;;
    *) return 1 ;;
  esac
}

# item_label <i>: the item in a menu: "Name", "Name (update)", or
# "Name (config)" when only its config is missing.
item_label() {
  if [ "${I_ACTION[$1]}" = update ]; then
    printf '%s (update)' "${I_NAME[$1]}"
  elif [ "${I_ACTION[$1]}" = config ] && [ "${I_KIND[$1]}" != file ]; then
    printf '%s (config)' "${I_NAME[$1]}"
  else
    printf '%s' "${I_NAME[$1]}"
  fi
}

# tally <from> <to>: counts what items <from>..<to>-1 will do: T_INSTALL,
# T_UPDATE, T_CONFIG (config links), T_SKIP (deselected), T_KEPT (already
# done), and T_CHANGES (installs + updates + configs).
tally() {
  local i
  T_INSTALL=0 T_UPDATE=0 T_CONFIG=0 T_SKIP=0 T_KEPT=0
  for ((i = $1; i < $2; i++)); do
    case "${I_ACTION[i]}" in
      install) T_INSTALL=$((T_INSTALL + 1)) ;;
      update) T_UPDATE=$((T_UPDATE + 1)) ;;
      skip) T_SKIP=$((T_SKIP + 1)) ;;
      none) T_KEPT=$((T_KEPT + 1)) ;;
    esac
    if conf_runs "$i"; then T_CONFIG=$((T_CONFIG + 1)); fi
  done
  T_CHANGES=$((T_INSTALL + T_UPDATE + T_CONFIG))
}

# group_end <i>: the index after the last item of the category of item <i>.
group_end() {
  local j=$1
  while [ "$j" -lt ${#I_ID[@]} ] && [ "${I_GROUP[j]}" = "${I_GROUP[$1]}" ]; do j=$((j + 1)); done
  printf '%s' "$j"
}

# group_start <i>: true when item <i> is the first of its category.
group_start() {
  [ "$1" -eq 0 ] || [ "${I_GROUP[$1 - 1]}" != "${I_GROUP[$1]}" ]
}

# plan_row <i>: one item in the plan, colored by its action, then its config.
plan_row() {
  local name kind what
  name="$(printf "%-${PLAN_WIDTH}s" "${I_NAME[$1]}")"
  kind="$(printf '%-14s' "$(installer "${I_KIND[$1]}")")"
  case "${I_ACTION[$1]}" in
    install) printf '     %s %s %s %s\n' "$(paint "$GREEN" +)" "$name" "$(paint "$GRAY" "$kind")" "$(paint "$GREEN" "$(verb "${I_KIND[$1]}")")" ;;
    update)
      if [ "${I_KIND[$1]}" = crate ]; then what="rebuild if newer"; else what="update ${I_FROM[$1]} → ${I_TO[$1]}"; fi
      printf '     %s %s %s %s\n' "$(paint "$BLUE" ↑)" "$name" "$(paint "$GRAY" "$kind")" "$(paint "$BLUE" "$what")"
      ;;
    skip) printf '     %s %s %s %s\n' "$(paint "$GRAY" −)" "$name" "$(paint "$GRAY" "$kind")" "$(paint "$GRAY" "skipped by you")" ;;
    none)
      if [ "${I_KIND[$1]}" = file ]; then
        printf '%s\n' "$(paint "$DIM" "     · $name $kind up to date")"
      else
        printf '%s\n' "$(paint "$DIM" "     · $name $kind installed")"
      fi
      ;;
  esac
  if conf_runs "$1"; then
    printf '     %s %s %s %s\n' "$(paint "$VIOLET" ◆)" "$name" "$(paint "$GRAY" "$(printf '%-14s' "$(conf_kind "$1")")")" \
      "$(paint "$VIOLET" "$(conf_what "$1")")"
  fi
}

# menu <label>...: the multi-select of one category, everything preselected;
# prints the selected labels. gum's own footer shows the keys (x toggles).
menu() {
  gum choose --no-limit --selected='*' --height $(($# + 1)) --header "" \
    --padding "0 3" \
    --cursor "❯ " --cursor.foreground "$ACCENT" \
    --selected-prefix "◉ " --unselected-prefix "○ " --cursor-prefix "○ " \
    --selected.foreground "$GRAY" --item.foreground "$GRAY" \
    "$@" < /dev/tty
}

# choose_items: one menu per category with the items that have something to
# do. Deselected items become skip. Without gum (no terminal) everything stays
# selected; the plan's confirmation still says no.
choose_items() {
  local i j end labels chosen
  if ! $USE_GUM; then return; fi
  for ((i = 0; i < ${#I_ID[@]}; i = end)); do
    end="$(group_end "$i")"
    tally "$i" "$end"
    # Updates first, then the rest.
    labels=()
    for ((j = i; j < end; j++)); do
      if [ "${I_ACTION[j]}" = update ]; then labels+=("$(item_label "$j")"); fi
    done
    for ((j = i; j < end; j++)); do
      case "${I_ACTION[j]}" in none | update) ;; *) labels+=("$(item_label "$j")") ;; esac
    done
    if [ ${#labels[@]} -eq 0 ]; then
      header "${I_GROUP[i]}" "$(join_counts "nothing to do" "$T_KEPT already done")"
      continue
    fi
    header "${I_GROUP[i]}" "$(join_counts "${#labels[@]} to do" "$T_KEPT already done")"
    chosen="$(menu "${labels[@]}")"
    for ((j = i; j < end; j++)); do
      if [ "${I_ACTION[j]}" != none ] && ! grep -qxF "$(item_label "$j")" <<< "$chosen"; then
        I_ACTION[j]=skip
      fi
    done
  done
}

# show_plan: the report of every item, grouped by category, with counts.
# Sets PLAN_CHANGES to the number of changes.
show_plan() {
  local i totals=""
  PLAN_WIDTH=18 # at least the approved column, wider for long names
  for ((i = 0; i < ${#I_ID[@]}; i++)); do
    if [ ${#I_NAME[i]} -gt "$PLAN_WIDTH" ]; then PLAN_WIDTH=${#I_NAME[i]}; fi
  done
  tally 0 ${#I_ID[@]}
  header "Plan" "$(join_counts "$(count "$T_CHANGES" change)" "$T_SKIP skipped" "$T_KEPT already done")"
  for ((i = 0; i < ${#I_ID[@]}; i++)); do
    if group_start "$i"; then
      tally "$i" "$(group_end "$i")"
      if [ "$i" -gt 0 ]; then echo; fi
      category "${I_GROUP[i]}" "$(join_counts "$(count "$T_CHANGES" change)" "$T_SKIP skipped" "$T_KEPT done")"
    fi
    plan_row "$i"
  done
  tally 0 ${#I_ID[@]}
  PLAN_CHANGES=$T_CHANGES
  echo
  if [ "$T_CHANGES" -eq 0 ]; then
    printf '   %s\n\n' "$(paint "$GRAY" "Nothing to change.")"
    return
  fi
  if [ "$T_INSTALL" -gt 0 ]; then totals+="$(paint "$GREEN" "+ $T_INSTALL install")   "; fi
  if [ "$T_UPDATE" -gt 0 ]; then totals+="$(paint "$BLUE" "↑ $T_UPDATE update")   "; fi
  if [ "$T_CONFIG" -gt 0 ]; then totals+="$(paint "$VIOLET" "◆ $T_CONFIG config")   "; fi
  if [ "$T_SKIP" -gt 0 ]; then totals+="$(paint "$GRAY" "− $T_SKIP skipped")   "; fi
  printf '   %s\n\n' "${totals%   }"
}

# run_step <color> <name> <installer> <action>: announces what runs next. The
# arrow takes the action's color.
run_step() {
  printf '   %s %s %s\n' "$(paint "$1" '→')" "$(paint "$ACCENT" "$2  $3")" "$(paint "$GRAY" "· $4")"
}

# What the run did, for the summary at the end.
INSTALLED=0 UPDATED=0 LINKED=0 CONFIGURED=0 SKIPPED=0

# run_item <i>: installs one item. The installer prints straight to the
# terminal, so its password and confirmation prompts work. A crate is skipped
# when cargo is missing (no dependency resolution: Rust comes from Dev tools).
run_item() {
  local id="${I_ID[$1]}" name="${I_NAME[$1]}"
  run_step "$GREEN" "$name" "$(installer "${I_KIND[$1]}")" "$(verb "${I_KIND[$1]}")"
  if [ "${I_KIND[$1]}" = crate ] && ! command -v cargo > /dev/null; then
    note "Skipped: cargo was not found." "$name was skipped: cargo was not found. Install Rust (Dev tools) and run again."
    SKIPPED=$((SKIPPED + 1))
    return
  fi
  case "${I_KIND[$1]}" in
    formula) brew install "$id" ;;
    cask)
      case "$id" in */*/*) use_tap_cask "$id" ;; esac
      brew install --cask "$id"
      ;;
    crate) cargo install "$id" ;;
    clone) git clone --quiet "$REPO_URL" "$id" ;;
  esac
  if [ "${I_KIND[$1]}" = clone ]; then
    ok "Cloned into $name"
  else
    ok "$name installed"
  fi
  INSTALLED=$((INSTALLED + 1))
  if [ -n "${I_NOTE[$1]}" ]; then
    note "${I_NOTE[$1]}"
  fi
}

# conf_kind <i> / conf_what <i>: how item <i>'s config is shown: "config" /
# "link config", or for a shell config file "file" / what it does.
conf_kind() {
  if [ "${I_KIND[$1]}" = file ]; then printf 'file'; else printf 'config'; fi
}
conf_what() {
  if [ "${I_KIND[$1]}" = file ]; then printf '%s' "${I_ID[$1]}"; else printf 'link config'; fi
}

# run_update <i>: updates one item, output straight to the terminal. A crate
# is rebuilt by cargo install only when crates.io has a newer version.
run_update() {
  local id="${I_ID[$1]}" name="${I_NAME[$1]}"
  run_step "$BLUE" "$name" "$(installer "${I_KIND[$1]}")" update
  case "${I_KIND[$1]}" in
    cask) brew upgrade --cask "$id" ;;
    formula) brew upgrade "$id" ;;
    crate)
      if ! command -v cargo > /dev/null; then
        note "Skipped: cargo was not found." "$name was skipped: cargo was not found. Install Rust (Dev tools) and run again."
        SKIPPED=$((SKIPPED + 1))
        return
      fi
      cargo install "$id"
      ok "$name is up to date"
      UPDATED=$((UPDATED + 1))
      return
      ;;
  esac
  ok "$name updated" "${I_TO[$1]}"
  UPDATED=$((UPDATED + 1))
}

# run_config <i>: links item <i>'s config.
run_config() {
  run_step "$VIOLET" "${I_NAME[$1]}" "$(conf_kind "$1")" "$(conf_what "$1")"
  "${I_CONF[$1]}" link
  if [ "${I_KIND[$1]}" = file ]; then
    CONFIGURED=$((CONFIGURED + 1))
  else
    LINKED=$((LINKED + 1))
  fi
}

# install_items: runs the plan, category by category. Categories with nothing
# to do are left out.
install_items() {
  local i first
  for ((i = 0; i < ${#I_ID[@]}; i++)); do
    if group_start "$i"; then
      tally "$i" "$(group_end "$i")"
      if [ "$T_CHANGES" -gt 0 ]; then
        header "${I_GROUP[i]}" "$T_CHANGES of $(count "$PLAN_CHANGES" change)"
      fi
      first=true
    fi
    if [ "${I_ACTION[i]}" = install ] || [ "${I_ACTION[i]}" = update ] || conf_runs "$i"; then
      if ! $first; then echo; fi
      first=false
    fi
    if [ "${I_ACTION[i]}" = update ]; then
      run_update "$i"
      if conf_runs "$i"; then echo; fi
    elif [ "${I_ACTION[i]}" = install ]; then
      run_item "$i"
      if conf_runs "$i"; then echo; fi
    fi
    if conf_runs "$i"; then
      run_config "$i"
    fi
  done
}

# use_tap_cask <user/tap/cask>
# Taps a third-party tap and trusts only the given cask (not the whole tap);
# Homebrew refuses to load casks from untrusted taps.
use_tap_cask() {
  local cask="$1" tap="${1%/*}"
  if brew tap | grep -qxF "$tap"; then
    skip "Tap $tap is already added"
  else
    step "Tapping $tap..."
    brew tap "$tap"
    ok "Tapped $tap"
  fi
  if brew trust --json v1 | grep -qF "\"$cask\""; then
    skip "Cask $cask is already trusted"
  else
    step "Trusting cask $cask..."
    brew trust --cask "$cask"
    ok "Trusted $cask"
  fi
}

# finish: the warnings collected during the run, then the summary.
finish() {
  local i
  if [ ${#WARNINGS[@]} -gt 0 ]; then
    header "Warnings" "${#WARNINGS[@]}"
    for ((i = 0; i < ${#WARNINGS[@]}; i++)); do
      printf '   %s\n' "$(paint "$YELLOW" "! ${WARNINGS[i]}")"
    done
  fi
  header "All set" "$(join_counts "$INSTALLED installed" "$UPDATED updated" "$LINKED linked" "$CONFIGURED configured" "$SKIPPED skipped")"
  printf '   %s\n\n' "$(paint "$GRAY" "Open a new terminal to load the changes.")"
}
