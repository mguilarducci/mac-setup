# Personal aliases. Sourced from zshrc.zsh.

# mac-setup: run the latest install.sh from GitHub, same as the README's
# install command (safe to re-run, it is idempotent). Arguments are passed on,
# e.g. mac-setup --update. A function, since bash -c takes the first argument
# after the script as $0.
mac-setup() {
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/mguilarducci/mac-setup/HEAD/install.sh)" mac-setup "$@"
}

# fcs: start the Firecrawl Local server (installed as a crate by install.sh).
alias fcs='"$HOME/.cargo/bin/firecrawl-local" serve'
