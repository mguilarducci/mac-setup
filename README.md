# mac-setup

## Getting started

### Install

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/mguilarducci/mac-setup/HEAD/install.sh)"
```

It checks what is already installed, shows one menu per category with what is missing (everything preselected), then a plan, and changes nothing until you confirm it.
Without gum yet, the prerequisites (Homebrew, git, gum, the repo clone) are listed first with a single yes/no question.

### Update

By default the script only installs what is missing. To also be offered updates for what is outdated (marked `(update)` in the menus):

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/mguilarducci/mac-setup/HEAD/install.sh)" mac-setup --update
```

After the first run, `mac-setup` and `mac-setup --update` do the same. Only the items you select are updated; nothing else on the Mac is upgraded.

### Config files

Config lives in [`config/`](config/) and is linked into place by `install.sh`. An app's config is linked right after the app is installed:

| File | Linked to |
|---|---|
| `config/zsh/zprofile.zsh` | sourced from `~/.zprofile` |
| `config/zsh/zshrc.zsh` | sourced from `~/.zshrc` |
| `config/starship/starship.toml` | `~/.config/starship.toml` |
| `config/atuin/config.toml` | `~/.atuin/config.toml` |
| `config/ghostty/config.ghostty` | `~/.config/ghostty/config.ghostty` |
| `config/nvim/` (LazyVim): `init.lua`, `lua/`, `.neoconf.json`, `stylua.toml` | `~/.config/nvim/` (same names) |
| `config/herdr-app/sync.md` | read from `~/.config/herdr-app/AGENTS.local.md` |

`config/herdr-app/personal-mods.json` lists the community Herdr mods and layouts installed, each at a pinned commit.
Agents in Herdr keep it up to date through `sync.md`; on a new Mac, ask one to restore the mods.

When run through `curl`, the script clones this repo into `~/.mac-setup` and links to that clone.
Only config files are linked, so what the apps write next to them (like `lazy-lock.json`) stays out of the repo.
Anything already at a link target is moved to `<target>.bak.<timestamp>` first.
