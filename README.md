# Dotfiles

My personal dotfiles, managed with [GNU Stow](https://www.gnu.org/software/stow/) and a `Makefile`.

This README is the cheat sheet for **what to do when I sit down at a new (or another) computer**.

> Heavily inspired by [alexciarlillo/dotfiles](https://github.com/alexciarlillo/dotfiles) — huge kudos to Alex, whose setup was the starting point for this one.

---

## TL;DR — common scenarios

### I'm on a brand new computer

On a minimal Linux install, `git` and `make` aren't there yet — and `make bootstrap`
obviously can't install the `make` it is run with:

```bash
sudo apt-get update && sudo apt-get install -y git make   # Linux only
```

```bash
git clone https://github.com/petrogad/dotfiles.git ~/github/dotfiles
cd ~/github/dotfiles
make backup          # safe — does nothing if there's nothing to back up
make init            # installs brew/apt packages from extra/homebrew or extra/apt
make osx             # macOS: symlinks configs into ~ and copies karabiner
# OR
make linux           # Linux: symlinks configs into ~
```

Open a new terminal and you should be in business.

No GitHub login is needed: the clone is anonymous, and every step that wants the private repo
(below) or the `~/agents` workspace says it is skipping and carries on. On a Mac you share, or
want only the shell on, skip `make init` and `make osx`: install `stow zsh tmux jq` with Homebrew,
then run `make universal-dots zshrc agents claude`. That is zsh, tmux, git, starship and the agent
skills, without AeroSpace, Karabiner, Hammerspoon or the cask list.

For WezTerm's Cmd+Shift+H tab and Hyper+P (`clip-push`), give the Mac you work on the ssh alias
`sol` in this machine's `~/.ssh/config`, e.g. add `sol` to the `Host` line that already reaches it.

### I'm on a computer that already has dotfiles, and I want the latest changes

```bash
cd ~/github/dotfiles
make update          # pulls this repo and the private one, re-runs make osx / make linux,
                     # then shows both repos' git status
```

> `make osx` / `make linux` re-run `stow --restow`, which is safe to run repeatedly. It just refreshes the symlinks.

If I added new packages to the Brewfile or `apt/packages.txt`, also run:

```bash
make init            # installs anything new
```

### I changed a config on this computer and want it on the others

1. Edit the file **inside** `~/github/dotfiles/` (NOT the symlink target in `~`).
   - Most `~/.foo` files are already symlinks pointing into this repo, so editing `~/.config/zsh/zshrc` actually edits `universal/.config/zsh/zshrc`. That's fine.
   - `~/.zshrc` itself is **not** in the repo: it is this machine's own file, which sources the shared one. Installers append there.
   - The Karabiner config is the exception (it's copied, not symlinked). See "Karabiner" below.
2. Commit and push:
   ```bash
   cd ~/github/dotfiles
   git add -A
   git commit -m "describe the change"
   git push
   ```
   The pre-commit and pre-push hooks run `extra/guard/public-guard`, which refuses home paths,
   session links, real `op://` references and (with the private repo present) my host names and
   addresses. CI runs the same check.
3. On the other computer: `make update`.

---

## What lives where

```
dotfiles/
  universal/   # Cross-platform configs — symlinked to ~ via stow
  osx/         # macOS-only configs — symlinked to ~ via stow
  extra/       # NOT symlinked — used by Makefile targets
    homebrew/  # Brewfile (macOS packages)
    apt/       # packages.txt (Linux packages)
    karabiner/ # Copied to ~/.config/karabiner because the app overwrites symlinks
    dev.sh.sample  # Template for per-project .dev.sh files (used by the `dev` shell command)
```

The directory layout inside `universal/` and `osx/` mirrors `$HOME`. So `universal/.config/zsh/aliases` ends up at `~/.config/zsh/aliases`.

---

## Adding a new dotfile

1. Drop the file into `universal/` (or `osx/`) at the path it should have under `$HOME`.
   - Example: a new `~/.config/foo/bar.toml` goes in `universal/.config/foo/bar.toml`.
2. Add it to `BACKUP_TARGETS` in the `Makefile` so it gets backed up on fresh installs.
3. Run `make osx` (or `make linux`) — stow creates the symlink.
4. Commit and push.

If the app rewrites its config file on launch (and would clobber a symlink), put it in `extra/` and add a copy step to the Makefile — that's why Karabiner lives there.

---

## Adding a new package

- **macOS**: edit `extra/homebrew/Brewfile`, then `make init` (or `brew bundle --file=extra/homebrew/Brewfile`).
- **Linux**: edit `extra/apt/packages.txt`, then `make init`. One package per line.
  `#` comments and blank lines are fine — `apt-packages` strips them before handing the
  list to `apt-get`. Worth a comment whenever a package's purpose isn't obvious from its
  name (`postgresql-client` is there for `db-clone`, not for running a database).
  A package that isn't in Debian's repos needs its apt source added in `bootstrap`
  first — see how `gh` does it.

---

## Machine-specific stuff that shouldn't be in the repo

### Private companion repo

Anything that identifies my own machines, accounts or projects lives in a private repo,
`petrogad/dotfiles-private`, cloned beside this one at `~/github/dotfiles-private`. `make osx` /
`make linux` pick it up when it is present, clone it when this machine can reach it without a
prompt, and skip it otherwise:

- `make private` stows its `home/` package into `$HOME` (e.g. `~/.config/zsh/env.d/private.zsh`).
- `make agents` appends its `agents/AGENTS.md` to the public one to build `~/.agents/AGENTS.md`
  (delivered to Claude Code, Codex, Gemini CLI and Antigravity/Neon), and stows its `agents/skills/`
  beside the public skills.
- `guard/denylist.txt` is the private half of the publish guard.
- `agent-sync` commits and pushes it every 15 minutes, with `~/agents`, while it is on `main`.

The rule for what goes where: a line goes in the private repo if it names something only I have
(a host, address, domain, account, email, org, private repo, vault path or credential). Everything
else is behaviour, stays here, and reads the private value from one place.

If a config is specific to one machine (work laptop vs. personal, different paths, secrets, etc.):

- For zsh: put it in `~/.zshrc` (this machine's own file) or `~/.zshrc.local`, which the shared config sources if it exists.
- For ssh hosts: `~/.ssh/config`. Public files only use aliases such as `sol`.
- For anything else: keep it out of the repo, or add the path to `.gitignore`.

---

## Karabiner

Karabiner-Elements overwrites its config file on launch, which breaks symlinks. So instead of stow:

- The source of truth is `extra/karabiner/karabiner.json`.
- `make osx` copies it to `~/.config/karabiner/karabiner.json`.
- **If I change Karabiner settings via the GUI**, the GUI writes to `~/.config/karabiner/karabiner.json`. To save those changes:
  ```bash
  cp ~/.config/karabiner/karabiner.json ~/github/dotfiles/extra/karabiner/karabiner.json
  cd ~/github/dotfiles && git add -A && git commit -m "karabiner: ..." && git push
  ```

---

## `make backup`

`make backup` copies every file listed in `BACKUP_TARGETS` to `~/dotfiles-backup/<timestamp>/` **only if** the file exists and is **not already a symlink**. Run it once on a new machine before `make osx` to preserve any pre-existing configs. It's safe to skip on machines that already use these dotfiles (everything is already a symlink).

---

## Tools expected on the system

- **macOS**: `brew`, `stow`, `tmux`, `starship`, `wezterm`, `aerospace`, `hammerspoon`, `karabiner-elements`, `borders`, `lazygit`, `lsd`, `ripgrep`, `nano`, `nvm`, `pyenv`
- **Linux**: `stow`, `tmux`, `starship`, `lazygit`, `lsd`, `ripgrep`, `nano`, `bat`, `fd`,
  `fzf`, `zoxide`, `gh`, `mosh`, `postgresql-client` — all installed by `make init`.
  Debian ships `bat` and `fd-find` under the names `batcat` and `fdfind`;
  `make apt-packages` symlinks them back.
- **Android SDK** is not installed by `make init` — it is ~500 MB and only some
  machines need it. Install it to `~/Android/Sdk` (cmdline-tools, then
  `sdkmanager`), and `env.d/android.zsh` wires up `ANDROID_HOME` and PATH if it
  finds it. It deliberately puts the SDK's `platform-tools` ahead of any distro
  `adb`: Debian ships 34.x against an SDK of 37.x, and a mismatched adb fails
  with "server version doesn't match this client".
- **Rust** comes from `rustup` (installed by `make bootstrap`), never the distro
  package. Debian 13 ships rustc 1.85 and `tmux-agent-mgr` needs 1.88 — on the
  distro toolchain the plugin's first-load build fails, no binary appears, and
  the sidebar silently never opens.

`nano` is `$EDITOR` (see `universal/.config/zsh/env.d/editor.zsh`), so it is not
optional. On macOS it must come from Homebrew: `/usr/bin/nano` is UW PICO wearing
the name, with no syntax highlighting and no nanorc support.

`make init` installs most of these via Brewfile / `apt`.

---

## Quick reference

| I want to...                                   | Run                                  |
| ---------------------------------------------- | ------------------------------------ |
| Set up a brand new machine                     | `make backup && make init && make osx` |
| Pull latest changes from another machine       | `git pull && make osx`               |
| Re-link configs after editing files in the repo | `make osx`                           |
| Install new brew/apt packages I just added     | `make init`                          |
| Save a Karabiner GUI change back to the repo   | See "Karabiner" above                |
