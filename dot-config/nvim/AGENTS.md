# Agents

This document describes the CURRENT state of the Neovim configuration (no historical changelog). It must be kept up to date; delete or rewrite instead of appending history. Prefer clarity over chronology.

## Commit Rules (for agents & contributors)

Use semantic conventional commit prefixes focused on Neovim scope:
- chore(nvim): for maintenance / refactors / non-feature tweaks
- feat(nvim): for new user-visible functionality (new plugin, mapping, feature toggle)
- fix(nvim): for bug fixes or correcting broken behavior
- docs(nvim): for documentation-only edits (including updating this file)
- perf(nvim): for performance improvements
- style(nvim): for purely stylistic changes (whitespace, formatting) with no logic impact
- refactor(nvim): for structural changes that neither fix a bug nor add a feature
- test(nvim): for test related changes (if tests are added later)

Only one logical change per commit. Keep scope minimal. Do NOT maintain a manual changelog; the git history provides traceability.

## Architecture Overview

This config uses the **`plugin/` directory auto-sourcing pattern** based on `vim.pack`. Each `plugin/*.lua` file is self-contained: it declares its own dependencies via `vim.pack.add()`, then configures the plugin immediately. Files are auto-sourced alphabetically by Neovim during startup — no central orchestrator or `require()` chain needed.

Load order is controlled via numeric-prefix naming (e.g. `00-gruvbox.lua` loads before `bigfile.lua`). Duplicate `vim.pack.add()` calls across files are harmless (idempotent).

Startup sequence:
1. `init.lua` — `vim.loader.enable()`, leader key, core modules (options, winbar, autocmds, LSP), built-in ui2.
2. `plugin/*.lua` — auto-sourced alphabetically (each file registers its lazy-load trigger; most code runs deferred).
3. `after/plugin/*.lua` — runs after all plugin/ files (global keymaps).

### Lazy Loading Strategy

All plugins load through one declarative helper, **`lua/utils/lazy.lua`**. A plugin file is a single `require('utils.lazy').add({ ... })` call; the helper owns the load guard, the `vim.pack.add()`, the trigger wiring, the stub→real keymap swap, and error handling (`config` runs under `pcall`). This is the single way to add a plugin — never hand-roll a `loaded` flag, stub table, or `nvim_feedkeys` replay.

**Spec fields:**
- `src` / `deps` — plugin source(s); `deps` load before `src` (string URLs or `{ src=, version= }` tables; `version` takes a branch, tag, commit or `vim.version.range()`, and belongs only in a plugin's own spec, never in `deps`).
- **Load tier** (pick one; omit all triggers *and* `lazy` ⇒ `vim.schedule`, "later"):
  - `lazy = false` — eager, during `plugin/` sourcing.
  - `lazy = true` — no automatic trigger; loads only through the `load()` handle that `add()` returns (e.g. lsp-file-operations, loaded from neo-tree's `config`).
  - `event` — autocmd event(s), e.g. `'InsertEnter'`.
  - `ft` — FileType; table form `{ pattern=, cond=fn(ev) }` adds a per-buffer predicate. On load the helper re-fires FileType so the plugin attaches to the already-open buffer.
  - `cmd` — stub user-command(s) that load then re-run with the original args.
  - `keys` — list of `{ lhs, rhs, desc=, mode=, silent= }`. A stub (with `desc`, for which-key) is registered now; the real keymap is installed from the same entry on load. `rhs` may be a function or a `<cmd>…<cr>` string.
- `cond` — environment gate; if it returns false the plugin never loads (and `init` never runs).
- `init` — runs eagerly at `add()` time (globals/options needed before the plugin loads).
- `opts` / `main` — sugar for the common case: after load the helper calls `require(main).setup(opts)`. `main` is inferred from the src repo name (strips `.nvim`/`.lua`/`-nvim`); set it explicitly only when inference fails. `opts` may be a table or a function returning one. Prefer `opts` over `config` when the setup is a plain `setup(opts)` call (see `plugin/render-markdown.lua`, `plugin/blink-pairs.lua`).
- `config` — runs after `vim.pack.add()` and after `opts` setup (extra keymaps, signs, autocmds, user commands).
- `on_pack_changed` — PackChanged handler, registered before `vim.pack.add()` (e.g. treesitter `TSUpdate`).

Combine triggers in one spec to share a single load guard (e.g. obsidian loads on `ft` markdown-in-vault **or** `<leader>n*` keys). `add()` returns `{ load }` so external triggers (e.g. a buffer-local map) can drive the same guard.

| Tier | Trigger | Plugins |
|------|---------|---------|
| **Eager** (`lazy=false`) | during sourcing | 00-gruvbox, 01-mini, 02-treesitter, snacks, vim-fetch, which-key |
| **Later** (`vim.schedule`) | next tick | 03-fzf-lua, blink-cmp, dial, gitsigns (git.lua), nvim-mcp, tabby, herdr-splits |
| **event** | autocmd | blink-pairs (`InsertEnter`), tabout (`InsertEnter`), mason (`BufReadPre`/`FileType`), guess-indent (`BufReadPre`/`BufNewFile`), hlslens (`CmdlineEnter`) |
| **ft** | FileType | typst (`typst`), vimtex (`tex`), render-markdown (`markdown`), obsidian (`markdown` in vault), orgmode (`org`) |
| **cmd** | user command | sshfs (`:SSHConnect`/`:SSHConfig`) |
| **keys** | first keypress | dap (`<F5>`/`<leader>d*`), neotest (`<leader>t*`), overseer (`<leader>r*`), claudecode (`<leader>a*`), orgmode (`<leader>oa`/`<leader>oc`), hex (`<leader>Tx`), neo-tree UI (`<leader>e*`), obsidian (`<leader>n*`), git heavy (`<leader>g*`), hlslens (`n`/`N`/`*`/`#`/`g*`/`g#`, `<leader>l`) |
| **cond** | env gate | tmux (`$TMUX`), herdr-splits (`$HERDR_ENV`) |

**Split-loaded plugins:**
- `git.lua` — gitsigns + fugitive on the *later* tier; neogit/diffview/lazygit on `<leader>g*` keys (two `add()` calls).
- `neo-tree.lua` — the neo-tree UI on `<leader>e*` keys; lsp-file-operations as a separate `lazy = true` spec that neo-tree's `config` loads after neo-tree (the plugin hooks neo-tree events, so it must not be a neo-tree dep). The LSP capabilities are advertised statically by `lua/core/lsp/init.lua`.
- `obsidian.lua` — one spec, dual trigger: `ft` markdown-in-vault **or** `<leader>n*` keys.
- `orgmode.lua` — one spec, dual trigger: `ft` org **or** the `<leader>oa`/`<leader>oc` keys.
- `hlslens.lua` — one spec, dual trigger: `event` first `CmdlineEnter` **or** the search-motion keys.

**Exceptions (not routed through the helper):**
- `undotree.lua` — a bundled plugin loaded via `packadd` on `<leader>u` (no `vim.pack` source).
- `worktree.lua` — a self-contained module (no external plugin); `require('utils.worktree').setup()` runs eagerly (cheap: registers `:Worktree` + `<leader>w*`).
- `bitbucket.lua` — a self-contained module (no external plugin); `require('utils.bitbucket').setup()` runs eagerly (cheap: one cached `git config` read per checkout). It installs `:Bitbucket`, `<leader>gc*` and `]r`/`[r` **only inside a Bitbucket checkout**, and removes them again on `DirChanged` to another host.

## Directory Layout

Top-level files:
- init.lua — Entry point: `vim.loader.enable()`, leader keys (mapleader + maplocalleader), core requires, built-in ui2.
- AGENTS.md — This living document.
- nvim-pack-lock.json — vim.pack lockfile.
- .luarc.json — lua_ls workspace config.
- .stylua.toml — Formatting standard (2-space indent, single quotes, 100 columns). Run `stylua .` after edits.

### .claude/ (Claude Code agent config)
- skills/add-plugin/SKILL.md — Skill for installing a new plugin.
- skills/remove-plugin/SKILL.md — Skill for removing a plugin.

### plugin/ (auto-sourced by Neovim, alphabetical order)

Files with numeric prefixes load first:
- 00-gruvbox.lua — Colorscheme (must be first, eager).
- 01-mini.lua — mini.nvim modules: icons, statusline, starter, sessions, surround, align, bufremove (eager).
- 02-treesitter.lua — Treesitter languages, features, textobjects, PackChanged hook (eager).
- 03-fzf-lua.lua — fzf-lua fuzzy finder setup, actions, ui-select (vim.schedule).

Then alphabetically:
- bigfile.lua — Large file handling (custom BufReadPre autocmd, no plugin).
- bitbucket.lua — Bitbucket Data Center pull request review over REST API 1.0; self-contained module, `setup()` runs eagerly (keymaps: `<leader>gc*`, `]r`/`[r`; command: `:Bitbucket`). Command and keymaps exist only while the cwd is a Bitbucket checkout (`DirChanged`-driven). Comment threads mark themselves in the sign column and as virtual lines when a file of the pull request opens (`BufWinEnter`, one request per pull request; `auto_threads = false` turns it off). The endpoint is derived from git — an http remote's `/scm/` path, `git config bitbucket.url`, or an `insteadOf` rewrite — never hard-coded; credentials come from `$BITBUCKET_TOKEN`, `token_file`, `git credential fill` (every configured credential helper, sent as basic auth like git itself), or a prompt. A token from `$BITBUCKET_TOKEN` or `token_file` goes only to the endpoint that `$BITBUCKET_URL`, `opts.url` or `git config bitbucket.url` names.
- claudecode.lua — claudecode.nvim Claude Code IDE integration via WebSocket MCP protocol, keymaps use `<leader>a*` prefix (keymap-triggered: `<leader>ac`/`<leader>af` etc.; neo-tree add via `<leader>as`).
- blink-cmp.lua — Completion engine + LuaSnip (vim.schedule). The `<Tab>`/`<S-Tab>` chain ends in tabout (see tabout.lua).
- blink-pairs.lua — Auto pairs (InsertEnter).
- dap.lua — Debug adapter protocol (keymap: `<F5>`, `<leader>d*`).
- dial.lua — Increment/decrement augends & keymaps (vim.schedule).
- git.lua — Git integration (split: gitsigns+fugitive vim.schedule, neogit/diffview/lazygit keymap `<leader>g*`).
- guess-indent.lua — Auto-detect file indentation, sets buffer-local shiftwidth/expandtab (event: `BufReadPre`/`BufNewFile`).
- herdr-splits.lua — herdr-splits.nvim seamless split/pane navigation and resizing (vim.schedule, guarded by `$HERDR_ENV`). Owns `<C-h/j/k/l>` and `<M-h/j/k/l>` inside herdr; `bootstrap` installs the herdr half (`herdr plugin install lmilojevicc/herdr-splits.nvim`) and bound in `~/.config/herdr/config.toml`.
- hex.lua — Hex editing via xxd (keymap: `<leader>Tx`).
- hlslens.lua — nvim-hlslens search-match lens; dual trigger (event: first `CmdlineEnter`, so `/` incsearch is covered, **or** the `n`/`N`/`*`/`#`/`g*`/`g#` keys). Owns those motions (a Lua wrapper that keeps `v:count1`, then `hlslens.start()`) and `<leader>l` for `:nohlsearch`.
- mason.lua — Mason tool installer (event: first `BufReadPre`/`FileType`).
- neo-tree.lua — File explorer (keymap: `<leader>e*`) + lsp-file-operations capabilities (later tier; split-loaded, see Lazy Loading Strategy).
- neotest.lua — Test runner: Python, GTest, MacPyver YAML (keymap: `<leader>t*`).
- nvim-mcp.lua — MCP server for AI assistant integration with Neovim (vim.schedule).
- obsidian.lua — Obsidian note-taking (keymap: `<leader>n*` + FileType markdown in vault).
- orgmode.lua — Org-mode with org-bullets and org-modern menus (FileType org + keymap: `<leader>oa` agenda, `<leader>oc` capture).
- overseer.lua — Task runner and job management (keymap: `<leader>r*`; frecency picker and rerun-last via `lua/utils/overseer.lua`).
- render-markdown.lua — Markdown rendering (FileType: markdown).
- snacks.lua — snacks.nvim, image module only (eager: snacks starts the module on the first `BufReadPre`, so a `ft` trigger misses the first buffer). Renders images and ```` ```mermaid ```` fences inline through the kitty graphics protocol; needs `mmdc` and `magick` from `mise/conf.d/10-dev.toml`. In a container (`/.dockerenv`) it sets `SNACKS_SSH=1`, so snacks sends the image data and not a file path that Ghostty on the host cannot open.
- sshfs.lua — Remote file editing (cmd: `:SSHConnect`/`:SSHConfig`; loads the full `SSH*` command set on first use).
- tabby.lua — tabby.nvim tabline (vim.schedule): tabs only, each labelled with its tab-local cwd (`:tcd`) unless renamed with `:Tabby rename_tab`; scope.nvim (dep) scopes the buffer list per tab.
- tabout.lua — tabout.nvim; jump out of a treesitter pair (event: `InsertEnter`). It sets an empty `tabkey`/`backwards_tabkey`: blink.cmp owns insert-mode `<Tab>`/`<S-Tab>`, and the last step of that chain in `plugin/blink-cmp.lua` calls `tabout()`/`taboutBack()`. `act_as_tab`/`act_as_shift_tab` insert a `<Tab>` or dedent when there is no pair to jump over.
- tmux.lua — Tmux navigation integration (vim.schedule, guarded by `$TMUX`). Owns the `<C-h/j/k/l>` pane-navigation maps; outside tmux it maps them to plain `<C-w>` window navigation instead. Bails out entirely under `$HERDR_ENV`, where herdr-splits.lua owns those chords (the two multiplexers are mutually exclusive, never nested).
- typst.lua — Typst language support (FileType: typst).
- undotree.lua — Visual undo history, built-in Neovim 0.12+ (keymap: `<leader>u`).
- vim-fetch.lua — Open `file:line:col` paths from the command line and `:edit` (eager).
- vimtex.lua — LaTeX support (FileType: tex).
- which-key.lua — Which-key group definitions (eager).
- worktree.lua — Git worktree management; self-contained module, `setup()` runs eagerly (keymap: `<leader>w*`).

### after/plugin/
- keymaps.lua — Loads `core.keymaps` after all plugins are configured.

### lua/core/
- autocmds.lua — Global autocommands. Includes the Godot external-editor socket: in a cwd with `project.godot`, the first instance listens on `<project>/.godot/nvim.sock` (`VimEnter`/`DirChanged`). Also includes `follow_editable_links`: a buffer under `*/build/__editable__*` (the symlink tree of a strict editable install) is renamed to its real source file when it enters a window, and keeps the cursor. It renames instead of running `:edit`, because Neovim treats a link and its target as one buffer. The dynamic colorcolumn uses `b:colorcolumn_limit`, else the `line-length` of the nearest ruff config in a Python buffer, else 88.
- keymaps.lua — Global keymaps (non-LSP). Includes the session picker (`<leader>s`), system-clipboard paste (`<leader>P`), and the start screen (`<leader>h`). The ish keys (`<leader>i*`, `<leader>fi`, `<leader>fa`) exist only when the ish pack is installed (`ish install`, `site/pack/ish`); the statusline and markdown `gf` also work without it. Loaded via `after/plugin/keymaps.lua`.
- options.lua — Vim options.
- winbar.lua — Winbar configuration.
- lsp/init.lua — Enables every server in `lsp/*.lua`, sets the global toggle defaults, the attach autocmd, `:LspFixAll`, and the `.j2`/`.jinja2` file types.
- lsp/keymaps.lua — Buffer-local LSP mappings: declarative keymap table (navigation, code actions, fix_all, formatting, diagnostics). Single source of truth for all LSP keymaps.
- lsp/on_attach.lua — LspAttach handler (keymaps; inlay hints and on-type formatting when their global toggle is on).
- lsp/fix_all.lua — Deterministic FixAll + QuickFix-all pipeline (Ruff source.fixAll + typos-lsp quickfix). Manual only (`<leader>cA` / `:LspFixAll`), because FixAll can be destructive (removes "unused" imports/vars; risky for C). No keymaps here (those live in lsp/keymaps.lua).
- lsp/format.lua — Format a line, the changed hunks (gitsigns), a selection or the buffer, plus format-on-save (`BufWritePre`). **Format-on-save is ON by default and formats only the git-changed hunks**; a file without a git baseline is formatted whole. `<leader>Tf` toggles it for the buffer, `<leader>TF` globally.

### lsp/ (top-level, Neovim 0.11+ native LSP config)
Server-specific overrides (one file per server):
- bashls.lua, clangd.lua, groovyls.lua, jinja_lsp.lua, jsonls.lua, lua_ls.lua, marksman.lua, ruff.lua, rust_analyzer.lua, tinymist.lua, ty.lua, typos_lsp.lua, yamlls.lua
- macpyver.lua — MacPyver YAML specifications. The server comes from the project venv, not from mason (listed in `M.non_mason`).
- gdscript.lua — GDScript, served by the running Godot editor over TCP port 6005. Not a mason package (listed in `M.non_mason`).
- basedpyright.lua — Python refactoring only (typeCheckingMode=off, diagnostics disabled; ruff+ty handle linting/types).
- basedpyright.lua and ty.lua — `before_init` passes the project venv from `utils.venv` (`python.pythonPath` and `ty.configuration.environment.python`). Neither server reads `$VIRTUAL_ENV`, and mise puts its own Python first on PATH.

### lua/utils/
- lazy.lua — Declarative lazy-loading helper over `vim.pack`. Single entry point `require('utils.lazy').add(spec)`; see Lazy Loading Strategy. Every `plugin/*.lua` routes through it (except the `undotree`/`worktree` exceptions noted there).
- venv.lua — `find(start)`: the nearest venv at or above a directory (`.venv.devcontainer` before `.venv` in a container, the same order as `zshrc.d/40-venv.zsh`), else `$VIRTUAL_ENV`. Pure module, used by `lsp/basedpyright.lua` and `lsp/ty.lua`.
- picker.lua — Library of fzf-lua picker functions (files, grep, LSP, zoxide, sessions). Session pickers show `display_name  /decoded/path` format. Pure module, no setup side-effects.
- todo.lua — Checkbox cycling and section moves for todo.md files (used by `plugin/obsidian.lua`).
- worktree.lua — Git worktree utilities (setup called from `plugin/worktree.lua`).
- overseer.lua — Overseer helpers for `plugin/overseer.lua`: `run()` is the `<leader>rr` template picker, sorted by frecency per working directory; `rerun_last()` (`<leader>rl`) restarts the newest task of the session, or runs the last-used template when the session has no task. Run counts and times are kept in `stdpath('state')/overseer-frecency.json`; entries unused for 90 days are pruned.
- bitbucket/ — Bitbucket Data Center review client (setup called from `plugin/bitbucket.lua`): `config.lua` (endpoint, project, repo and token resolution out of `git config`, plus `is_bitbucket()` detection), `api.lua` (async curl over REST API 1.0, paging, error text), `pr.lua` (pull request resolution, diff line classification, comment transport), `anchor.lua` (buffer position to comment anchor; diffview windows are exact, plain buffers are refused on drift unless forced), `ui.lua` (composer and thread reader in a float, split or vsplit — both markdown buffers, so render-markdown attaches; inline threads as extmarks), `init.lua` (commands and keymaps).

### lua/plugins/ (legacy, mostly removed)
Only config-returning modules remain (loaded by plugin/ files):
- mini/minis/*.lua — Option tables for individual mini modules (loaded by `plugin/01-mini.lua`).
  - **starter.lua** — Items are lazily evaluated at render time (not module load). Recent files are named `filename (dir)` so typing the filename selects them; the cwd and global sections are disjoint. Opening a recent file `:cd`s to its nearest project root per `vim.g.root_markers` (set in core/options.lua; nearest ancestor with *any* marker wins) — but never moves cwd *up* out of a deliberate subdir launch; outside-cwd files with no marker fall back to their own directory.
  - **sessions.lua** — mini.sessions config with path-encoded session naming (`/` → `%`), display name metadata via `~/.local/share/nvim/session_meta.json`, VimEnter auto-restore (`nested = true`), `post_read` hook for plugin re-attachment, and `_G._session_helpers` global for cross-module access.
- neotest/auto.lua — Auto-watch test file logic (loaded by `plugin/neotest.lua`).
- neotest/live.lua — neotest consumer: streams the output of a running MacPyver spec (`output_stream()` of the integrated strategy) into a terminal buffer in a bottom split; `<leader>to` toggles it and falls back to the output panel (loaded by `plugin/neotest.lua`).
- neotest/macpyver.lua — neotest adapter for MacPyver YAML specifications: treesitter finds the cases, pytest runs the file with the MacPyver plugin, the JUnit XML gives the results (loaded by `plugin/neotest.lua`). `stdpath('data')/macpyver-spec-dirs` (machine-local, one path fragment per line) limits the folders that it searches.

## LSP Configuration Model

- Native Neovim 0.11+ LSP config via `lsp/<server>.lua` at the config root.
- `lua/core/lsp/init.lua` handles server enable logic and attach autocmd.
- on_attach.lua sets:
  - Buffer keymaps via `lua/core/lsp/keymaps.lua`
  - Inlay hints and on-type formatting, if the server supports them and `vim.g.inlay_hints_enabled` / `vim.g.on_type_formatting_enabled` is true (both are false by default)
- `lua/core/lsp/format.lua` formats the changed hunks on save (`vim.g.format_on_save`, true by default).

## Keymap Strategy

- Global mappings: `lua/core/keymaps.lua` (loaded after plugins via `after/plugin/keymaps.lua`)
- LSP buffer-local: `lua/core/lsp/keymaps.lua` invoked from on_attach
- Plugin-specific: defined inline in each `plugin/*.lua` file (e.g. `<C-h/j/k/l>` pane navigation lives in `plugin/tmux.lua` under `$TMUX` and `plugin/herdr-splits.lua` under `$HERDR_ENV`, with a `<C-w>`-fallback when in neither)
- Keymap-triggered plugins: stub keymaps defined eagerly, real keymaps set on load
- All keymaps MUST include `desc` for discoverability (which-key).

### Which-key groups (defined in `plugin/which-key.lua`)

| Prefix       | Group    |
|-------------|----------|
| `<leader>c` | code     |
| `<leader>d` | debug    |
| `<leader>e` | explorer |
| `<leader>f` | find     |
| `<leader>g` | git      |
| `<leader>gc` | review (bitbucket) — registered by `utils.bitbucket` on activation, not here, so it stays hidden outside a Bitbucket checkout |
| `<leader>i` | ish (this machine) |
| `<leader>ir` | ish (server) |
| `<leader>n` | notes    |
| `<leader>o` | org      |
| `<leader>a` | ai       |
| `<leader>r` | run      |
| `<leader>t` | tests    |
| `<leader>T` | toggles  |
| `<leader>w` | worktree |
| `]`         | next ->  |
| `[`         | prev <-  |
| `g`         | goto     |
| `z`         | folds/scroll |

When adding a plugin that introduces a new `<leader>` prefix, register the group in `plugin/which-key.lua`.

## Guidelines For Agents

1. Minimize scope; touch only what the request needs.
2. Keep this file authoritative — rewrite outdated content instead of appending.
3. **Add a plugin:** use the `add-plugin` skill (`.claude/skills/add-plugin/SKILL.md`).
4. **Remove a plugin:** use the `remove-plugin` skill (`.claude/skills/remove-plugin/SKILL.md`).
5. Use `pcall(require, ...)` for new plugin setup to avoid bootstrap failures.
6. Provide `desc` for ALL user-facing keymaps.
7. **LSP changes:** create/modify `lsp/<server>.lua` at the config root (Neovim 0.11+ native path).
8. Ask for clarification before large structural refactors.
9. Plugin file naming: use numeric prefix only when load order matters (e.g. `00-`, `01-`). Otherwise use plain `<name>.lua`.
10. Each `plugin/*.lua` file is a single `require('utils.lazy').add({ ... })` call that declares its own deps, trigger, setup (`opts` or `config`), and keymaps (`keys`). The helper owns `vim.pack.add`, the load guard, PackChanged hooks (`on_pack_changed`), and the stub→real keymap swap.
11. Use semantic commits (see Commit Rules); never append a manual changelog.
12. **Lazy loading:** new plugins MUST pick an appropriate `utils.lazy` tier (see Lazy Loading Strategy). Choose the most aggressive trigger that still works correctly. Never hand-roll a `loaded` guard, stub table, or `nvim_feedkeys` replay — the helper provides all of it.
13. **After any change**, verify AGENTS.md still reflects reality. Update the lazy loading table, plugin list, and which-key groups if needed.
14. **Formatting:** run `stylua .` (config in `.stylua.toml`) after any Lua change; the formatter is the style authority.

## Quick Reference

Add a new plugin: `plugin/<name>.lua` (see `add-plugin` skill)
Remove a plugin: delete `plugin/<name>.lua` + cleanup (see `remove-plugin` skill)
Add server override: `lsp/<server>.lua`
Toggle on-type formatting: `<leader>To` (buffer)
Toggle format on save: `<leader>Tf` (buffer), `<leader>TF` (global)

## What This Document Is Not

- Not a historical log (git history is enough)
- Not a backlog or roadmap
- Not a place for speculative ideas (open an issue instead)

## LLM Agent Behavior

Operate surgically, keep state consistent, and ensure AGENTS.md always reflects reality post-change. Explain uncertainties before acting on ambiguous requests.
