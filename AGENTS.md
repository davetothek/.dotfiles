# Agents

Personal dotfiles, deployed with [`stow.sh`](https://github.com/davetothek/stow.sh)
(a single-file symlink manager) and bootstrapped with [`mise`](https://mise.jdx.dev)
for tool installation. One repo drives laptops, workstations, and devcontainers;
what gets deployed on each is decided by **conditional filenames**, not branches.

**This repo is public.** It must hold no employer identifiers: no employer name,
internal host, internal URL, project key, or user ID. This rule covers file content,
file names, and commit messages. The `hooks/deny-list.sh` pre-commit hook checks them
against a local pattern file outside the repo.

## Layout & deployment

Files live un-hidden in the repo under `dot-`-prefixed packages and are symlinked
into `$HOME` by `stow.sh --dotfiles`, which translates a leading `dot-` to `.` **per
path component**:

```
dot-config/nvim/init.lua   →   ~/.config/nvim/init.lua
dot-zshenv##shell.zsh       →   ~/.zshenv   (## suffix stripped, see below)
```

Top-level packages: `dot-config/`, `dot-claude/`, `dot-local/`, `dot-gnupg/`,
plus a few root files. Running
`stow.sh --dotfiles -t ~ -S .` from the repo root stows them all into `~`. Keep the
`.`, which names the repo as the package: without a name, `stow.sh` stows only `hooks/`.
Do not use `-d ..`: `stow.sh` refuses a source directory that is also the target.

- `.stowignore` — glob patterns for files that live here but must **not** be
  symlinked (project scaffolding: `bootstrap`, `AGENTS.md`, `.github/`, `.gitignore`,
  `.pre-commit-config.yaml`, `.secrets.baseline`, `hooks/`, and this repo's own `.claude/`).

## Conditional files (`##` annotations)

A `##<condition>` suffix on any path component makes that file/dir deploy only when
the condition holds. **The suffix is stripped from the symlink name**, so
`20-host.toml##!container` deploys as `20-host.toml`. Multiple conditions can be
comma-joined (`file##os.linux,exe.nvim` = both must hold); a leading `!` negates.

Conditions used in this repo (all `stow.sh` built-ins — no custom scripts installed):

| Annotation      | Deploys the file only when…                                  |
|-----------------|--------------------------------------------------------------|
| `##exe.<cmd>`   | `<cmd>` is on `PATH` (`command -v`). Most configs are gated this way so an app's config only lands if the app exists. |
| `##wm.sway`     | `sway` is on `PATH` (same `command -v` check) — Sway/Wayland-only configs. |
| `##shell.zsh`   | `$SHELL`'s basename is `zsh`.                                 |
| `##laptop`      | A battery exists (`/sys/class/power_supply/BAT*`).           |
| `##docker`      | Inside a Docker container (`/.dockerenv` exists).            |
| `##!docker`     | **Not** inside a Docker container.                           |
| `##!container`  | **Not** inside any container (Docker, Podman, systemd-nspawn, LXC). |

`##laptop` is also true in a container that runs on a laptop, because the container
sees the battery of the host. Add `!container` to keep a file off containers.

Other built-ins available if needed: `os.<name>`, `desktop` (no battery), `wsl`.

**Consequence for `exe.*`:** a config is skipped if its binary isn't installed *at
stow time*. This is why `bootstrap` stows twice (below) — install the apps, then
re-stow so their now-present configs link.

## Bootstrap

`./bootstrap` is idempotent (safe to re-run; it `git pull`s first). It resolves a
chicken-and-egg problem between stow and mise with a **two-pass stow**:

1. **Pass 1 — mise config only.** `mise install` reads `~/.config/mise/conf.d/*.toml`,
   which only exist once stowed, so we stow *just* that subtree first:
   ```sh
   stow.sh --dotfiles -f -d dot-config -t "$XDG_CONFIG_HOME/mise" mise
   ```
   (stow strips the `mise` package level, so `conf.d/*` lands at `~/.config/mise/conf.d/`.)
2. **Install** mise + all tools from the conf.d tiers. A tool that does not install
   gives a warning, and bootstrap continues with pass 2.
3. **Pass 2 — full stow**, with the repo as the package. Now the tools exist, so every
   `##exe.X` config whose binary mise just installed resolves and gets linked.

Note: most `##exe.*` gates are system/GUI apps installed via apt, *not* mise —
`bootstrap` has no apt step, so those configs link only once the app is present.
Re-run `./bootstrap` after installing system packages to pick them up.

### systemd user units (`dot-config/systemd##!docker/user/`)

`bootstrap` links the units but does not enable them. On a new host with sway, enable
the units that start with the sway session. Run this command once, after `./bootstrap`:

```sh
cd ~/.config/systemd/user &&
  systemctl --user enable $(grep -l '^WantedBy=sway-session.target' *.service)
```

The command selects only the units that are linked on this host. Without it, sway starts
without swayidle, so there is no idle lock and no lock before suspend. Run it again after
a new unit is linked. The units take effect at the next login to sway.

### mise tiers (`dot-config/mise/conf.d/`)

Split by host type via the same `##` conditions, loaded in numeric order:

- `00-core.toml` — CLI essentials and the toolchains that containers need (rust, cmake),
  everywhere (incl. containers).
- `10-dev.toml` — lightweight dev tooling, everywhere.
- `20-host.toml##!container` — host-side utilities (mutagen, devcontainer CLI, …) and the
  Go toolchain, real hosts only.
- `30-gui.toml##laptop,!container` — GUI/hardware-bound tools, laptop only.

`dot-config/mise/config.toml` is the default global config, where `mise use -g` writes.
Move a tool that must stay from there into the right tier.

## Tooling

- The git pager is [`hunk`](https://github.com/modem-dev/hunk) (`core.pager = hunk pager`),
  an interactive TUI for humans. When reading diffs programmatically, use
  `git --no-pager diff` (or pipe to `cat`) so output is captured as plain text
  instead of launching the viewer.

## Subsystem instructions

- **Neovim:** see `dot-config/nvim/AGENTS.md` for architecture, plugin management,
  keymaps, and LSP configuration.

## Guidelines

- Minimize scope; touch only what the request needs.
- Ask for clarification before large structural refactors.
- Do NOT maintain a manual changelog; git history provides traceability.
- Do NOT create a new branch unless explicitly asked.
