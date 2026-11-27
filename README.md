# Lars's Neovim Config

Personal Neovim configuration using [Lazy.nvim](https://github.com/folke/lazy.nvim).

**Leader key**: `Space`

**All keymaps are searchable**: press `<Space>fk` to open the keymap finder (snacks picker). Every keymap -- including fold commands, LSP actions, debug controls, and plugin shortcuts -- is discoverable there.

## Table of Contents

- [Installation](#installation)
- [Editor](#editor)
- [Navigation](#navigation)
- [LSP](#lsp)
- [Completion](#completion)
- [Debugger](#debugger)
- [Git](#git)
- [Text Editing](#text-editing)
- [Wiki](#wiki)
- [Build / Dispatch](#build--dispatch)
- [AI / Claude Code](#ai--claude-code)
- [Testing / Coverage](#testing--coverage)
- [Automated Tests](#automated-tests)
- [Neovide](#neovide)
- [Plugin List](#plugin-list)

---

## Installation

**Dependencies** (all must be on `PATH` unless noted):

| Dependency | Notes |
|------------|-------|
| [Neovim](https://neovim.io/) >= 0.12 | |
| [mingw64](https://winlibs.com/) | Provides `gcc` for compiling treesitter parsers and native plugin builds |
| [tree-sitter-cli](https://tree-sitter.github.io/) *(auto-installed)* | Required to compile treesitter parsers. Auto-installed via `winget` on first startup if not found -- restart Neovim after install |
| [CMake](https://cmake.org/) | |
| [ripgrep](https://github.com/BurntSushi/ripgrep) | **Do not use the winget version** -- it is broken. Use an alternative installation method. |
| [Nerd Font: CaskaydiaCove NFM](https://www.nerdfonts.com/) | Required for icons in lualine and nvim-tree |
| Visual Studio Build Tools 2022 or Visual Studio 2022 | Add these to `PATH`: |
| | `msbuild.exe`: `C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin` |
| | `vstest.console.exe`: `C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\Common7\IDE\CommonExtensions\Microsoft\TestWindow` |
| axsg-lsp *(optional)* | XAML LSP. Install via `dotnet tool install -g axsg-lsp` |
| [Neovide](https://neovide.dev/) *(optional)* | Launch with `--multigrid` for smooth scrolling |

**Setup:**

```sh
git clone <repo-url> ~/AppData/Local/nvim
```

Open Neovim -- Lazy.nvim will bootstrap itself and install all plugins automatically.

**Per-PC overrides (`lua/lars/local.lua`, gitignored):** a few settings describe one machine rather than the config, so they live in a gitignored `lua/lars/local.lua` returning a table. Modules read it via `pcall(require, 'lars.local')`; absent keys fall back to the defaults baked into the code.

| Key | Used by | Purpose |
|-----|---------|---------|
| `vs_env` | `lua/lars/vsenv.lua` | VS/MSVC/Windows SDK paths handed to roslyn and axsg_lsp — must match the local Visual Studio installation |
| `xaml2png` | `lua/lars/xaml-preview.lua` | Location of the `xaml2png.exe` used for the XAML image preview |
| `smartargs` | `lua/lars/smartargs.lua` | Its presence *enables* SmartArgs on this PC (see [SmartArgs](#smartargs--debug-command-line-args)) |

Example:

```lua
return {
	vs_env = {
		VSINSTALLDIR = 'C:/Program Files/Microsoft Visual Studio/18/Professional/',
		VCToolsVersion = '14.51.36231',
	},
	xaml2png = 'C:/git/xaml2png/bin/publish/xaml2png.exe',
	smartargs = {
		args_file = 'C:/git/DentalCADWithDentalBase.args.json',
		sln_name = 'DentalCADWithDentalBase.sln',
		apply_project = 'DentalCADApp.csproj',
		apply_profile = 'DentalCADApp',
	},
}
```

---

## Editor

> `lua/lars/keymap.lua` -- global keymaps
> `lua/lars/options.lua` -- editor settings

**Editor settings:**
- Relative + absolute line numbers
- 4-space indentation (tabstop, softtabstop, shiftwidth)
- Smart indent, smart case search
- Persistent undo (survives closing and reopening files)
- `scrolloff = 8` (cursor stays 8 lines from top/bottom)
- Spell checking enabled
- Word-boundary line wrapping (`linebreak`) -- no mid-word breaks
- Nerd Fonts required for icons

---

## Navigation

### Fuzzy Finder -- fff.nvim + snacks.picker

> `lua/plugins/navigation/fff.lua` -- file finding + live grep (Rust-backed)
> `lua/plugins/ui/snacks.lua` -- git, help, keymap, diagnostics and buffer pickers

File finding and grep are powered by [fff.nvim](https://github.com/dmtrKovalenko/fff.nvim) (downloads a prebuilt Rust binary, falls back to `cargo build`). Everything else -- git history, help, keymaps, diagnostics -- runs through the [snacks](https://github.com/folke/snacks.nvim) picker.

| Key | Action |
|-----|--------|
| `<C-p>` | Find files |
| `fg` | Live grep |
| `fz` | Live grep (fuzzy + plain modes) |
| `fs` | Grep the word under the cursor |
| `<leader>fh` | Help tags |
| `<leader>fk` | Search keymaps |
| `<leader>fr` | Resume the last picker |
| `<leader>fq` | Quickfix list |
| `<leader>fp` | Projects |
| `<leader>fd` | Diagnostics |
| `<leader>fu` | Buffers |

Inside any picker, `<C-w><` narrows the result list stepwise — normal → half → collapsed — and `<C-w>>` widens it back (normal → collapsed → half, wrapping). In the half state file pickers show only file names (no paths); collapsed hides the list, leaving the input row on top and a full-width preview below (`lua/lars/snacks-width.lua`).

`<C-w>` in the picker's insert-mode input no longer has snacks' WORD-level delete-word override — it waits `timeoutlen` and then falls through to nvim's builtin `i_CTRL-W` (deletes a word, not a WORD), keeping `<C-w>` usable as a keymap prefix.

Git pickers (`<leader>fl`, `<leader>fb`, `<leader>fB`, `<leader>fS`, `<leader>fc`) are covered under [Git](#git).

### Harpoon -- File Bookmarks

> `lua/plugins/navigation/harpoon.lua`
> Pin frequently-used files and jump to them instantly.

### nvim-tree -- File Tree

> `lua/plugins/navigation/nvim-tree.lua`

### Oil -- File Browser

> `lua/plugins/navigation/oil.lua`
> Editable file browser that replaces netrw. Edit files and directories like a buffer.

### Flash -- Fast Motions

> `lua/plugins/navigation/flash.lua`
> Jump anywhere on screen with a short label: `s` to jump, `S` for treesitter selection.

### Tab Page Navigation

> `lua/lars/keymap.lua`
> Browser-style navigation of Neovim's tab pages (e.g. the tab `:DiffViewOpen` opens with its diff windows).

| Key | Action |
|-----|--------|
| `<C-S-1>` … `<C-S-9>` | Goto tab page 1 … 9 |
| `<C-S-h>` / `<C-S-l>` | Previous / next tab page |
| `<C-S-q>` | Close current tab page |

> **WezTerm**: these require `enable_kitty_keyboard = true` in `~/.wezterm.lua`.
> In legacy terminal mode `Ctrl+Shift+key` sends the same bytes as `Ctrl+key`,
> so the combo can't reach Neovim at all (same reason `<C-S-o>`/`<C-S-i>` need it).
> `~/.wezterm.lua` disables WezTerm's default `Ctrl+Shift+1..9` (terminal tabs),
> `Ctrl+Shift+L` (debug overlay) and `Ctrl+Shift+Q` (terminal-tab close) so
> those keys pass through to Neovim. Terminal tabs live on the `Ctrl+Alt`
> family: `Ctrl+Alt+H/L` (prev/next), `Ctrl+Alt+1..9`, `Ctrl+Alt+T` (new named
> tab), `Ctrl+Alt+R` (rename), `Ctrl+Alt+W` (close).
> The protocol also encodes a bare `Esc` as `CSI 27 u`, which apps inside
> `:terminal` (e.g. the sidekick's Claude Code session) don't parse — the
> terminal-mode `<Esc>` keymap therefore sends the job a raw single-byte Esc.

---

## LSP

> `lua/plugins/lspandcompletion/nvim-lsp-config.lua`
> Active for: `rust`, `c`, `cpp`, `toml`, `lua`, `python`, `php`
> PHP uses `intelephense` via `vim.lsp.config` (`lua/plugins/lspandcompletion/intelephense.lua`); install via Mason (`:MasonInstall intelephense`), auto-attaches to `.php` files (roots on `composer.json`/`.git`).
> C# uses Roslyn LSP via `roslyn.nvim` (separate plugin, auto-detects `.sln`/`.csproj`).
> XAML uses `axsg-lsp` (XamlToCSharpGenerator) via `vim.lsp.config` — auto-attaches to `.xaml` files in projects with `.sln`/`.csproj`.
> A `FileType=cs` autocmd (`lua/lars/cppcli_user_files.lua`) auto-generates `<csproj>.user` files so types from C++/CLI vcxproj `ProjectReference`s resolve. Requires MSBuild on PATH or a VS install. Each call mtime + HintPath checks every csproj and short-circuits once a full pass is clean; use `:CppCliUserFilesRefresh` after adding/removing csprojs or vcxprojs mid-session.

> **Windows Terminal**: `<C-.>` (code actions) requires a custom keybinding to send the correct
> escape sequence. Add the following to Windows Terminal's `settings.json`
> (`Ctrl+Shift+,` to open):
>
> In `"actions"`:
> ```json
> { "command": { "action": "sendInput", "input": "\u001b[46;5u" }, "id": "User.sendInput.ctrlDot" }
> ```
> In `"keybindings"`:
> ```json
> { "id": "User.sendInput.ctrlDot", "keys": "ctrl+." }
> ```

---

## Completion

> `lua/plugins/lspandcompletion/completion.lua`
> Powered by nvim-cmp with LuaSnip snippets.
> Sources: LSP, Lua API, LuaSnip, ctags, buffer, path, cmdline.

Cmdline completion is also active: `/` and `?` complete from buffer, `:` completes commands and paths.

---

## Debugger

> `lua/plugins/debug/nvim-dap.lua` + `nvim-dap-ui.lua`
> Adapters installed via Mason. Supports C# (netcoredbg), C/C++/Rust (codelldb).

---

## Git

> `lua/plugins/sourcecontrol/fugitive.lua` -- Fugitive integration, commit/amend floats
> `lua/plugins/ui/snacks.lua` + `lua/lars/snacks-rebase.lua` -- commit-log picker and the interactive-rebase workflow
> `lua/lars/snacks-submodule.lua` -- submodule-aware picker wrapper

Powered by vim-fugitive, with commit history and a full interactive-rebase workflow driven from the [snacks](https://github.com/folke/snacks.nvim) commit-log picker.

### Fugitive

| Key | Action |
|-----|--------|
| `<leader>gs` | Git **status** (custom float; `<c-g>` switches submodule, `d` opens diff / 4-way merge on conflicts) |
| `<leader>gb` | Git **blame** (commit messages inline via fugitive-blame-ext) |
| `<leader>gc` | Git **commit** (3-panel float: message / recent commits / staged diff) |
| `<leader>ga` | **Amend** the last commit -- add *and* remove changes (see below) |
| `<leader>gd` | Git **diff** (fullscreen) |
| `<leader>gm` | Git **diffsplit** |

**Amend last commit (`<leader>ga`)** -- `git commit --amend` can only *add* staged changes; it can't drop something already in the commit. So `<leader>ga` soft-resets the last commit, bringing its contents back **staged**, and opens the status float. Unstage what to drop / stage what to add, then press `cc` to recommit -- the original message is re-filled **automatically** (no `-c ORIG_HEAD` to type).

### Commit-log picker (`<leader>fl`)

> Submodule-aware: opens instantly, `<c-g>` re-scopes the log to a submodule (discovered lazily).

| Key | Action |
|-----|--------|
| `<M-l>` | Toggle the preview between the full diff and a bare changed-files list (`git show --name-status`) |
| `<c-d>` | Open the commit in Diffview (commit vs parent) |
| `<c-r>r` | Rebase the current branch **onto** the commit under the cursor |
| `<c-g>` | Switch which submodule's log is shown |

Other git pickers: `<leader>fi` (rebase status -- see below), `<leader>fb` (branches, incl. remotes), `<leader>fB` (branches, local only), `<leader>fS` (status), `<leader>fc` (current file's log), `<leader>gh` (open repo/commit in browser).

### Interactive rebase -- prepare in the picker, run on `<c-r>i`

Mark commits in the log, optionally reorder them, then `<c-r>i` runs the rebase with your plan already applied -- **no todo buffer to hand-edit**. Marks render as a coloured badge on the row; act on the cursor commit or all multi-selected commits.

| Key | Mark / action |
|-----|---------------|
| `<c-r>e` | **edit** -- pause on the commit |
| `<c-r>w` | **reword** -- edit its message |
| `<c-r>s` | **squash** -- meld into the previous commit |
| `<c-r>f` | **fixup** -- like squash, discard message |
| `<c-r>d` | **drop** -- remove the commit |
| `<c-r>m` | **split** -- pause with the commit's changes unstaged, to re-commit in pieces |
| `<c-r>p` | **pick** -- clear one mark |
| `<c-r>x` | Clear **all** marks |
| `<c-k>` / `<c-j>` | Move the commit **up** / **down** (reorder; empty filter only) |
| `<c-r>i` | **Run** -- apply the marks + order and start the rebase |

- Reordering permutes the picker rows in place (newest-first, like the log); the final order is captured when you run.
- With no marks and no reorder, `<c-r>i` opens the normal todo buffer for manual editing instead.
- The rebase is scoped to the picker's repo (incl. submodules) via Fugitive's git-dir argument -- **no tab, no `tcd`**, and your current buffer is untouched. Falls back to `--root` when the base is the first commit.
- **Split** (`<c-r>m`): the rebase pauses with the commit's changes back in the working tree (unstaged). Stage + commit the pieces (`<leader>hs` on hunks, then `:G commit`, repeat), then `:G rebase --continue`. git prints its standard "unstaged changes ... rebase --continue" notice -- that's the intended pause, not an error.

### Rebase in progress

| Key | Action |
|-----|--------|
| `<leader>fi` | Show the in-progress rebase's steps -- done (✓), the current stop (▶), and remaining (·), each with a `git show` preview. `<leader>fl` still shows the full log. |

While a rebase is running the status line shows **`⟳ rebase 2/4`** (from git's own `msgnum`/`end` counters), advancing as you `--continue` and vanishing when it finishes.

### Diffview -- Diff and File History

> `lua/plugins/sourcecontrol/diffview.lua`
> Side-by-side diff viewer and file history browser powered by diffview.nvim.

| Key | Action |
|-----|--------|
| `<Space>dv` | Open diff view (working tree vs index) |
| `<Space>dh` | Open file history for current file |
| `<Space>dc` | Close diff view |
| `<Space>dm` | Diff against main branch |

### Submodule & Cherry-pick Operations -- Multi-Select Pickers

> `lua/plugins/sourcecontrol/git-submodules.lua` + `git-cherry-pick.lua`
> Custom snacks pickers for batch operations across git submodules. Multi-select with `<C-t>`.

| Key | Action |
|-----|--------|
| `<Space>gS` | Commit in selected dirty submodules, then update parent refs |
| `<Space>gC` | Checkout (or create) a branch in selected submodules |
| `<Space>gp` | Cherry-pick a commit from any branch (preview: branch log / commit diff; `<c-s>`/`<c-a>`/`<c-g>` switch submodule) |

---

## Text Editing

### Surround -- vim-surround

> `lua/plugins/textedit/surround.lua`

### Comment -- Comment.nvim

> `lua/plugins/textedit/comment.lua`

### Sideways -- Move Arguments

> `lua/plugins/textedit/sideways.lua`
> Move function arguments / list items left or right.

### CamelCaseMotion

> `lua/plugins/textedit/camelcasemotion.lua`
> Navigate inside `camelCase` and `PascalCase` words using leader-prefixed motions.

---

## Wiki

> `lua/plugins/vimwiki.lua`
> Powered by kiwi.nvim. Wiki stored at `{data}/vimwiki` (symlink to change location).

---

## Build / Dispatch

> `lua/plugins/vimdispatch.lua`
> Async build system via vim-dispatch. Runs Make/shell commands without blocking.

### Compiler Auto-Detection

> `lua/lars/compiler.lua`
> On `:Make`/`:make` (via `QuickFixCmdPre`), reads the Makefile in `cwd` and detects all build tools used (cargo, dotnet, msbuild, gcc/g++, cmake). Combines their `errorformat` patterns so the quickfix list correctly parses output from any tool. Follows `$(MAKE) -C` delegations to subfolder Makefiles. Supports `GNUmakefile`, `Makefile`, and `makefile`. Includes extra patterns for `dotnet test` failure output.

### SmartArgs -- Debug Command Line Args

> `lua/lars/smartargs.lua` -- config-local module (not a plugin)
> A Neovim frontend for the Visual Studio "Smart Command Line Args" extension store: a floating tree of every project, argument group and entry with checkboxes, editable in place, with the active set applied to VS builds from one key.
>
> **Opt-in per PC**: the args-file path and solution/project names are checkout-specific, so SmartArgs only activates on machines that declare a `smartargs` table in the gitignored `lua/lars/local.lua` (see [Installation](#installation)). Without it the module stays inert -- no command, no keymap.

| Key | Action |
|-----|--------|
| `<leader>aa` | Open the SmartArgs tree (also `:SmartArgs`) |

Inside the tree buffer:

| Key | Action |
|-----|--------|
| `<CR>` | Toggle an entry / a whole group (groups derive `[x]` / `[-]` / `[ ]` from their children) |
| `a` / `A` | Add an argument entry / an argument group under the cursor |
| `d` | Delete the entry or group under the cursor (groups ask for confirmation) |
| `s` or `:w` | Save args.json in the extension's exact byte format |
| `p` | Write the joined active args into launchSettings.json (`:SmartArgsApply`) |
| `y` | Yank the joined active args to the clipboard (`:SmartArgsYank`) |
| `R` | Reload from disk |
| `q` / `<Esc>` | Close |

**How the pieces fit together:**

- **Files**: the tree lives in `args.json` (VS extension format, FileVersion 2). The nvim active set is kept in a sidecar `DentalCADWithDentalBase.args.nvim.json` next to it, so the extension's file only changes when `DefaultChecked` sync adds flags on save.
- **VS bridge**: on save, the nvim active set is mirrored into each entry's `DefaultChecked` flag. In Visual Studio, right-click in the args tool window -> "Reset to default checked" adopts exactly that set. The extension stays installed and remains the injector at F5.
- **Apply** writes the joined active args into `profiles.DentalCADApp.commandLineArgs` in `<workspace>/DentalCAD/DentalCADApp/Properties/launchSettings.json`, preserving siblings (`commandName`, `debugEngines`). Note VS F5 applies the extension's checked items *on top of* launchSettings args -- use one source at a time.
- **External-change guard**: the extension rewrites args.json spontaneously (it once collapsed the file). The module captures the mtime at load and refuses to save over external changes; `R` reloads after a prompt.
- **Editing**: command text after the `[x]` checkbox is freely editable and synced into the model on save. Manually typed lines are ignored with a notice -- structural changes go through `a` / `A` / `d` only.

---

## AI / Claude Code

> `lua/plugins/ai/sidekick.lua`
> Powered by [folke/sidekick.nvim](https://github.com/folke/sidekick.nvim). Embedded terminal sessions for Claude Code and GitHub Copilot CLI side-by-side.

### Interactive CLI sessions

| Keymap | Action |
|---|---|
| `<C-,>` | Toggle the most recently used CLI (visible→hide, hidden→show, none→open Claude) |
| `<M-n>` | New chat — close + reopen the currently focused CLI (preserves history; previous session is reachable via `<leader>ar`) |
| `<leader>ac` | Toggle Claude CLI |
| `<leader>ag` | Toggle GitHub Copilot CLI |
| `<leader>ar` | Resume a Claude session — opens `claude` and sends `/resume` so the resumed chat lives in the regular claude tool (no separate `claude_resume` identity, so `<M-n>` from a resumed chat spawns plain claude rather than re-opening the resume picker) |
| `<leader>as` | (visual) Send selection to Claude |
| `<leader>ak` | Kill all sidekick sessions |
| `<leader>ap` | Pick a prompt, then pick the CLI + model destination |

The `<leader>ap` picker always asks where to send, even when only one CLI is open. The destination list includes:

- `github (use existing session)` / `claude (use existing session)` — only shown when a session of that family is already running; reuses whichever model variant is most recent.
- `new github 5.5mini` (gpt-5-mini), `new github haiku`, `new github sonnet`, `new github opus`
- `new claude haiku`, `new claude sonnet`, `new claude opus`

### Headless one-shot document shortcuts

These send the visual selection (or the enclosing function via treesitter, falling back to the current line) to a hard-coded CLI/model in non-interactive mode and insert the documentation directly above the target range. No sidekick window is opened — same UX as `<leader>cm`.

Naming: `<leader>ad<cli><model>` where `<cli>` is `g`=github / `c`=claude, `<model>` is `f`=free (`gpt-5-mini`, github only) / `h`=haiku / `s`=sonnet / `o`=opus.

| Keymap | CLI / model |
|---|---|
| `<leader>adgf` | copilot, `gpt-5-mini` |
| `<leader>adgh` | copilot, `claude-haiku-4.5` |
| `<leader>adgs` | copilot, `claude-sonnet-4.5` |
| `<leader>adgo` | copilot, `claude-opus-4.1` |
| `<leader>adch` | claude, `haiku` |
| `<leader>adcs` | claude, `sonnet` |
| `<leader>adco` | claude, `opus` |

For other prompts or interactive sessions, use `<leader>ap`.

### Commit messages

> Buffer-local `<leader>cm` in `gitcommit` buffers
> Asks Claude (in non-interactive `claude -p --model sonnet` mode) to draft a Conventional Commits message from the staged diff, then inserts it above the `#` comment lines. Handles amend commits by diffing against `HEAD~`. Avoids the sidekick CLI window because fugitive's commit floats interact badly with vsplits, and `nvim_put`'s bracketed paste makes auto-submit unreliable.
>
> Text typed above the `#` comment lines before invoking `<leader>cm` is passed to Claude as extra instructions/draft context (e.g. *"mention the breaking API change"*, *"keep the existing subject line"*); the generated message replaces that text. On amends the prefilled old message is included as the draft to revise. Avoid starting such lines with `#` — that begins git's comment block.

---

## UI

### Dashboard -- alpha-nvim

> `lua/plugins/ui/dashboard.lua`
> Replaces the default welcome screen. Shows interactive shortcuts and a keymap cheat sheet.
> Only appears when Neovim is opened without a file argument (`nvim`).

---

## Testing / Coverage

### Neotest -- Test Explorer

> `lua/plugins/testing/neotest.lua`
> Test runner and explorer with tree-view panel. Uses neotest-dotnet adapter for C#/xUnit.

### nvim-coverage -- Code Coverage

> `lua/plugins/testing/nvim-coverage.lua`
> Displays code coverage as gutter signs. Reads Cobertura XML from `dotnet test --collect:"XPlat Code Coverage"`.

---

## Automated Tests

> `tests/` -- Automated test suite using [plenary.nvim](https://github.com/nvim-lua/plenary.nvim) busted runner.
> Catches keymap regressions, plugin API breakage, and config drift.

**Run all tests:**

```sh
cd ~/AppData/Local/nvim
bash tests/run_all.sh
```

**Run a single spec file:**

```sh
nvim --headless -u tests/minimal_init.lua +"lua require('plenary.busted').run('tests/keymap_spec.lua')"
```

| Spec file | Tests | What it verifies |
|-----------|-------|-----------------|
| `keymap_spec.lua` | 63 | Global keymaps (keymap.lua + LSP diagnostics + fold commands + tab page navigation) |
| `plugin_keymap_spec.lua` | 187 | Plugin keymaps (snacks/fff pickers, Harpoon, DAP, etc.) |
| `options_spec.lua` | 19 | Editor options (tabstop, scrolloff, etc.) |
| `alternate_spec.lua` | 18 | Alternate file navigation (test/source, view/viewmodel, header/source, interface, xaml/codebehind, base class) |
| `behavior_spec.lua` | 6 | Feedkeys behavioral tests (yank, quickfix incl. item delete, scroll) |
| `plugin_smoke_spec.lua` | 65 | Plugin load + API smoke tests |
| `dispatch_notify_spec.lua` | -- | Dispatch/notify-based test coverage |
| `snacks_rebase_spec.lua` | 27 | Interactive-rebase workflow: repo scoping, todo seed/reorder/split, moved-commit detection, mark badges, in-progress detection + step parsing, lualine progress |
| `snacks_submodule_spec.lua` | 18 | Submodule-aware picker wrapper |
| `git_amend_spec.lua` | 11 | Commit-float amend diff + soft-reset message pre-fill |
| `smartargs_spec.lua` | 27 | Smart Command Line Args: byte-exact parse/serialize, toggle model, launchSettings apply, store/sidecar + mtime guard, buffer UI |
| `snacks-width_spec.lua` | 18 | Picker result-list width cycling (normal/half/collapsed states) |
| `jump_spec.lua` | 3 | Cross-file jumplist navigation (<C-S-o>/<C-S-i>) |
| `vsenv_spec.lua` | 5 | Shared VS/MSVC env (lua/lars/vsenv.lua) + per-PC local.lua overrides |

**LSP integration tests** (separate runner -- needs event loop, ~60s per server):

```sh
cd ~/AppData/Local/nvim
bash tests/run_lsp.sh
```

Tests that each configured LSP server starts, attaches to a fixture file, and initialises.
Run after changes to `lspandcompletion/` files, Mason packages, or SDK updates.

| Server | Fixture | Timeout |
|--------|---------|---------|
| roslyn | `tests/fixtures/cs/Test.cs` | 60s |

---

## Neovide

> Settings in `lua/lars/options.lua`. Only active when running inside Neovide.
> Default scale factor: `0.8`.

---

## Plugin List

| Plugin | Purpose |
|--------|---------|
| [lazy.nvim](https://github.com/folke/lazy.nvim) | Plugin manager |
| [fff.nvim](https://github.com/dmtrKovalenko/fff.nvim) | Fuzzy file finder + live grep (Rust) |
| [harpoon](https://github.com/ThePrimeagen/harpoon) | File bookmarks |
| [nvim-tree](https://github.com/nvim-tree/nvim-tree.lua) | File tree explorer |
| [oil.nvim](https://github.com/stevearc/oil.nvim) | Editable file browser |
| [flash.nvim](https://github.com/folke/flash.nvim) | Jump motions + treesitter selection |
| [nvim-lspconfig](https://github.com/neovim/nvim-lspconfig) | LSP client configuration |
| [mason.nvim](https://github.com/williamboman/mason.nvim) | LSP/DAP/formatter installer |
| [nvim-cmp](https://github.com/hrsh7th/nvim-cmp) | Completion engine |
| [LuaSnip](https://github.com/L3MON4D3/LuaSnip) | Snippet engine |
| [lazydev.nvim](https://github.com/folke/lazydev.nvim) | Neovim Lua API completion for lua_ls (replaces neodev.nvim) |
| [crates.nvim](https://github.com/saecki/crates.nvim) | Cargo.toml dependency completion |
| [roslyn.nvim](https://github.com/seblyng/roslyn.nvim) | C# Roslyn LSP (replaces OmniSharp) |
| [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter) | Syntax parsing and highlighting |
| [nvim-treesitter-context](https://github.com/nvim-treesitter/nvim-treesitter-context) | Show current scope at top of window |
| [nvim-dap](https://github.com/mfussenegger/nvim-dap) | Debug adapter protocol |
| [nvim-dap-ui](https://github.com/rcarriga/nvim-dap-ui) | Debug UI |
| [mason-nvim-dap](https://github.com/jay-babu/mason-nvim-dap.nvim) | DAP adapter installer |
| [vim-fugitive](https://github.com/tpope/vim-fugitive) | Git integration |
| [vim-rhubarb](https://github.com/tpope/vim-rhubarb) | GitHub integration for fugitive |
| [vim-fugitive-blame-ext](https://github.com/tommcdo/vim-fugitive-blame-ext) | Commit messages in blame view |
| [diffview.nvim](https://github.com/sindrets/diffview.nvim) | Side-by-side diff viewer and file history |
| [vim-surround](https://github.com/tpope/vim-surround) | Surround text objects |
| [Comment.nvim](https://github.com/numToStr/Comment.nvim) | Comment/uncomment operators |
| [sideways.vim](https://github.com/AndrewRadev/sideways.vim) | Move function arguments |
| [CamelCaseMotion](https://github.com/bkad/CamelCaseMotion) | Navigate camelCase words |
| [autopairs](https://github.com/windwp/nvim-autopairs) | Auto-close brackets/quotes |
| [neoformat](https://github.com/sbdchd/neoformat) | Code formatter |
| [themery.nvim](https://github.com/zaldih/themery.nvim) | Theme switcher with persistence (`<Space>ut`) |
| [nightfox.nvim](https://github.com/EdenEast/nightfox.nvim) | Color scheme (default: carbonfox) |
| [tokyonight.nvim](https://github.com/folke/tokyonight.nvim) | Color scheme |
| [catppuccin](https://github.com/catppuccin/nvim) | Color scheme |
| [rose-pine](https://github.com/rose-pine/neovim) | Color scheme |
| [kanagawa.nvim](https://github.com/rebelot/kanagawa.nvim) | Color scheme |
| [everforest](https://github.com/sainnhe/everforest) | Color scheme |
| [lualine.nvim](https://github.com/nvim-lualine/lualine.nvim) | Status line |
| [kiwi.nvim](https://github.com/serenevoid/kiwi.nvim) | Wiki / diary |
| [vim-dispatch](https://github.com/tpope/vim-dispatch) | Async build/run commands |
| [VimBeGood](https://github.com/ThePrimeagen/vim-be-good) | Vim motion practice (`:VimBeGood`) |
| [sidekick.nvim](https://github.com/folke/sidekick.nvim) | Embedded Claude Code + GitHub Copilot CLI sessions |
| [neotest](https://github.com/nvim-neotest/neotest) | Test runner and explorer |
| [neotest-dotnet](https://github.com/Issafalcon/neotest-dotnet) | .NET/xUnit adapter for neotest |
| [nvim-coverage](https://github.com/andythigpen/nvim-coverage) | Code coverage gutter signs |
| [alpha-nvim](https://github.com/goolord/alpha-nvim) | Dashboard / start screen |
| [render-markdown.nvim](https://github.com/MeanderingProgrammer/render-markdown.nvim) | Visual markdown rendering (headings, lists, tables, etc.) |
| [snacks.nvim](https://github.com/folke/snacks.nvim) | Utility collection by folke. Enabled modules: `picker` (git log/status/branch pickers + the interactive-rebase workflow, see [Git](#git)), `notifier`, `input`, `scroll`, and `image` (inline image rendering via Kitty graphics protocol). **Image on Windows** requires **WezTerm nightly** (`winget install wez.wezterm.nightly`) -- the 20240203 stable release has incomplete protocol support and renders nothing. Also requires ImageMagick (`ImageMagick.ImageMagick` winget package -- NOT `ImageMagick.Q16-HDRI`, which is MSIX-sandboxed and not detectable by `vim.fn.executable`). |
| [smear-cursor.nvim](https://github.com/sphamba/smear-cursor.nvim) | Animated smear/trail effect on cursor movement. |
