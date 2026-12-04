# im-switch.vim

[中文说明](./README.zh-CN.md)

![version](https://img.shields.io/badge/version-0.2.0-blue)

> Automatically and non-blockingly switch the Windows / macOS input method as you enter and leave
> Insert mode in Vim/Neovim. Both platforms **switch the input method / input source directly** rather
> than simulating keys or toggling the IME's internal mode (the latter is slow and unreliable).
> VSCodeVim can reuse the same Python script; IdeaVim needs a dedicated extension (see below).
> `Esc` switches to the English input method; entering Insert mode switches back to the CJK one; the
> CJK input method is restored when Vim exits.

## Why this exists

Typing with Microsoft Pinyin in Vim, the input method stays on CJK after leaving Insert mode, so
pressing `h/j/k/l` triggers the candidate window — very annoying.

An existing solution, [AIMSwitcher](https://github.com/A-23187/AIMSwitcher), switches via
`autocmd InsertLeave * silent !AIMSwitcher.exe --imm 0`, but in testing:

| Approach | Measured time |
| --- | --- |
| AIMSwitcher `--imm 0` (toggles Microsoft Pinyin's "Chinese/English mode", `SendMessage`) | 0.7 – 10 s, and it freezes Vim and corrupts the display |
| This tool (switches the **input method**, `PostMessage` + Python) | script startup ~60ms, `PostMessage` itself ~0ms, Vim never waits |

Root causes:

1. `silent !` is a synchronous shell command — it blocks Vim, steals the foreground window, and
   breaks redraws.
2. AIMSwitcher uses `SendMessage(IMC_SETCONVERSIONMODE)` to toggle Microsoft Pinyin's **mode**, which
   responds unreliably — up to 10 seconds.

This tool takes two faster paths:

- **Call asynchronously with Vim's `job_start` / `jobstart`** — Vim never waits.
- **Switch the input method directly with `PostMessage(WM_INPUTLANGCHANGEREQUEST)`**, not Microsoft
  Pinyin's internal mode — non-blocking and instantaneous.

## Design baseline (two non-negotiables)

1. **After `Esc` the input method must be English** — normal-mode keys like `h/j/k/l`, `w`, `f` must
   not be swallowed by CJK candidate windows.
2. **Vim never stalls** — the input method switch may only be triggered through a background async
   job (`job_start` / `jobstart`), never a synchronous shell call like `silent !` that blocks Vim.

Every feature (including CJK search below) must satisfy both.

## Behavior

- Press `Esc` (leave Insert mode) → switch to the English input method (e.g. US Keyboard)
- Enter Insert mode → switch back to the CJK input method (e.g. Microsoft Pinyin)
- Press `/` or `?` to search → switch to CJK, **type CJK search terms directly**; `Enter`/`Esc` → back to English
- Quit Vim (`:q`) → restore the CJK input method, never left on English
- Vim never stalls or flickers; the switch takes effect in the background after ~60ms

## Installation

### Prerequisites

- Vim 8+ or Neovim (needs `job_start` / `jobstart`)
- **Windows**: the defaults target "US Keyboard + Microsoft Pinyin" (`1033` / `2052`). Also needs
  **Python 3** (standard library `ctypes` only, no `pip install`); when `python` isn't on `PATH`, set
  `g:vim_im_switch_python` to the absolute path of `python.exe`.
- **macOS**: targets the "ABC keyboard layout + Simplified Pinyin" input sources, switched directly
  via `im-select` — **no Python and no Accessibility permission needed** (see below).

### Option 1: a Vim plugin manager (recommended)

With [vim-plug](https://github.com/junegunn/vim-plug) or similar:

```vim
Plug 'pyman666/im-switch.vim'
```

For other managers just point them at `https://github.com/pyman666/im-switch.vim`.

### Option 2: manual placement

Clone the repo into Vim's `pack` directory:

```powershell
git clone https://github.com/pyman666/im-switch.vim `
  "$env:LOCALAPPDATA\nvim-data\site\pack\plugins\start\im-switch.vim"
```

(Neovim path as above; Vim usually uses `vimfiles` instead of `nvim-data`.)

### macOS

Same idea as Windows: **switch the input source directly** (`TISSelectInputSource`), no toggle keys
and no IME internal mode.

Install `im-select` (provides `im-select` / `im-select <input-source-id>`):

```sh
# Option A: Homebrew
brew tap daipeihust/tap && brew install im-select

# Option B: download a prebuilt binary (Intel Mac)
curl -Ls https://raw.githubusercontent.com/daipeihust/im-select/master/macOS/out/intel/im-select \
  -o "$HOME/.local/bin/im-select" && chmod +x "$HOME/.local/bin/im-select"

# On Apple Silicon replace intel above with apple
```

Then `Plug 'pyman666/im-switch.vim'` as usual. No Python, no Accessibility permission.

> Both platforms share one codebase (the same `main` branch): the plugin picks the backend at runtime
> with `has('win32')` / `has('macunix')`, so the config doesn't need per-platform sources.

Query the current input source: `im-select` (no args); switch: `im-select com.apple.keylayout.ABC`.
On macOS the defaults for `en` / `zh` are `com.apple.keylayout.ABC` /
`com.apple.inputmethod.SCIM.ITABC`; override `g:vim_im_switch_zh` if you use a different CJK input
method (see below).

> Why not simulate a Caps Lock toggle: in testing the synthetic key events sent via
> `osascript`/`CGEvent` never reach Simplified Pinyin's internal Chinese/English mode — and that is
> exactly the "switch mode" route that's slow and unreliable. Both ABC and Simplified Pinyin are
> already enabled system-wide, so selecting them directly gives you English/CJK — fast and reliable.

## Configuration

The defaults usually need no changes; per-OS defaults are applied automatically:

| Platform | Switch method | `en` / `zh` |
| --- | --- | --- |
| Windows | switch input method: `1033` US Keyboard ↔ `2052` Microsoft Pinyin | two different locale ids |
| macOS | switch input source: `ABC` ↔ `Simplified Pinyin` | two different input source ids |

To adjust, set these in `_vimrc` / `init.vim` (**before** the `Plug` / plugin load):

```vim
" Python interpreter for Windows (default 'python'; unused on macOS)
let g:vim_im_switch_python = 'python'

" English / CJK input methods; use the en/zh aliases or platform ids directly.
" Windows:
let g:vim_im_switch_en = 'en'    " or 1033 (US Keyboard)
let g:vim_im_switch_zh = 'zh'    " or 2052 (Microsoft Pinyin)
" macOS (comment these two to use the defaults):
" let g:vim_im_switch_en = 'com.apple.keylayout.ABC'
" let g:vim_im_switch_zh = 'com.apple.inputmethod.SCIM.ITABC'

" Path to im-select on macOS (default 'im-select', resolved from PATH)
let g:vim_im_switch_im_select = $HOME . '/.local/bin/im-select'

" Whether to auto-switch (all on by default)
let g:vim_im_switch_on_leave  = 1  " leaving Insert mode -> English
let g:vim_im_switch_on_enter  = 1  " entering Insert mode -> CJK
let g:vim_im_switch_on_search = 1  " / and ? search -> CJK, leave -> English
let g:vim_im_switch_on_exit   = 1  " quitting Vim -> CJK (restore, avoid staying on English)
```

If you don't want Insert mode to auto-switch to CJK (e.g. you mostly write English code):

```vim
let g:vim_im_switch_on_enter = 0
```

Custom Windows script path (rarely needed):

```vim
let g:vim_im_switch_script = 'D:\path\to\im_switch.py'
```

## Manual commands

```vim
:IMSwitch en    " switch to English
:IMSwitch zh    " switch to CJK
:IMSwitch 1033  " Windows: use a locale id
:IMSwitch com.apple.keylayout.ABC  " macOS: use an input source id
:IMSwitch get   " synchronously query the current input method/source and show it
```

Check the version on the command line:

```powershell
python bin/im_switch.py --version   # prints 0.2.0
```

## VSCodeVim (VS Code)

VSCodeVim is a VS Code emulation layer, not real Vim, so it can't load this plugin. But it has a
**built-in** `vim.autoSwitchInputMethod` that can reuse this repo's Python script — **no
im-select.exe needed**:

In VS Code's `settings.json` add (**you must use the absolute path to python.exe**, reason below):

```json
{
  "vim.autoSwitchInputMethod.enable": true,
  "vim.autoSwitchInputMethod.defaultIM": "1033",
  "vim.autoSwitchInputMethod.obtainIMCmd": "C:\\Users\\<you>\\AppData\\Local\\anaconda3\\python.exe C:\\Users\\<you>\\Documents\\Scripts\\im-switch.vim\\bin\\im_switch.py get",
  "vim.autoSwitchInputMethod.switchIMCmd": "C:\\Users\\<you>\\AppData\\Local\\anaconda3\\python.exe C:\\Users\\<you>\\Documents\\Scripts\\im-switch.vim\\bin\\im_switch.py {im}"
}
```

- **Key point**: VSCodeVim checks whether the **first word** of the command is an existing file
  (`cmd.split(' ')[0]`). Writing `python ...` won't find a file named `python`; when that check
  fails it **silently disables** the feature. Use `where python` to get the absolute path.
- `{im}` is VSCodeVim's placeholder, replaced with the target locale id (1033 / 2052).
- Behavior: on leaving Insert mode it records the current input method (CJK) and switches to English
  (1033); re-entering Insert restores CJK.
- VSCodeVim has no "restore on editor close" hook, but the next Insert entry restores CJK
  automatically.

**macOS version** (uses `im-select` directly, also without this plugin):

```json
{
  "vim.autoSwitchInputMethod.enable": true,
  "vim.autoSwitchInputMethod.defaultIM": "com.apple.keylayout.ABC",
  "vim.autoSwitchInputMethod.obtainIMCmd": "/Users/<you>/.local/bin/im-select",
  "vim.autoSwitchInputMethod.switchIMCmd": "/Users/<you>/.local/bin/im-select {im}"
}
```

Again the first word must be an existing file, so use the absolute path to `im-select`.

## IdeaVim (JetBrains IDEs)

**IdeaVim doesn't support `:!` to run external commands** (it raises `E492: Not an editor command`),
so this repo's Python script can't be used in IdeaVim. IdeaVim uses a dedicated extension instead:

1. Install the plugin **IdeaVimExtension** ([JetBrains Marketplace](https://plugins.jetbrains.com/plugin/9615-ideavimextension))
2. Copy the contents of `ideavimrc.example` from this repo into `~/.ideavimrc`, then restart the IDE.

The core is two lines:

```vim
set keep-english-in-normal-and-restore-in-insert
let keep_input_source_in_normal = "0x0409"  " English US Keyboard
let keep_input_source_in_insert = "0x0804"  " Microsoft Pinyin (2052)
```

Behavior: enter Insert → Microsoft Pinyin; `Esc` to leave Insert → English; re-enter Insert → CJK
again. The extension still switches the input method via Windows messages, so it responds quickly
with no extra Python.

`ideavimrc.example` also includes an optional `context_aware` config (deciding whether to restore CJK
based on the context at the Insert position).

Known limitation: IdeaVim has no `VimLeavePre`, and IdeaVimExtension has no "restore on IDE exit /
leaving Vim mode" hook, so on exit you may still be left on English. The next Insert entry restores
CJK automatically.

## Finding your input method's locale id

Open the input method you want to identify, then in PowerShell:

```powershell
Add-Type -AssemblyName System.Windows.Forms
# After switching to the input method, read the current locale id with the Python snippet below
```

Or use this repo's query approach directly (relies on the Windows API):

```python
import ctypes
u = ctypes.windll.user32
u.GetForegroundWindow.restype = ctypes.c_void_p
u.GetWindowThreadProcessId.argtypes = [ctypes.c_void_p, ctypes.c_void_p]
u.GetWindowThreadProcessId.restype = ctypes.c_uint
u.GetKeyboardLayout.argtypes = [ctypes.c_uint]
u.GetKeyboardLayout.restype = ctypes.c_void_p
h = u.GetForegroundWindow()
t = u.GetWindowThreadProcessId(h, None)
print(int(u.GetKeyboardLayout(t)) & 0xFFFF)
```

Common values: `1033` = US Keyboard (English), `2052` = Microsoft Pinyin (Simplified Chinese).

## How it works

Both paths share the same autocmds and async job dispatch; only the actual "switch" step branches
by OS:

```
InsertLeave / InsertEnter (Vim autocmd)
        │
        ▼  job_start() / jobstart() async launch (Vim doesn't wait)
   ┌────────────────────────┬──────────────────────────┐
   │ Windows                │ macOS                    │
   │ python bin/im_switch.py│ im-select <input-source> │
   │   ↓ ctypes             │   ↓ TIS API              │
   │ PostMessageW           │ TISSelectInputSource     │
   │ WM_INPUTLANGCHANGEREQUEST│ switch the current App's input source │
   └────────────────────────┴──────────────────────────┘
        │
        ▼
   Input method switched (Vim never blocks)
```

Both platforms share the key point: they switch the **input method / input source itself**, not the
IME's internal mode. Windows uses `WM_INPUTLANGCHANGEREQUEST`, macOS uses `TISSelectInputSource`.
The "switch mode" route (`IMC_SETCONVERSIONMODE` / simulated toggle keys) is slow and unreliable, so
neither uses it.

## Known limitations

- **Normal-mode single-char commands like `f{char}` / `t{char}` / `r{char}` can't type CJK
  directly**: after `Esc` the input method must be English (design baseline #1), but `f中` needs CJK
  already active in normal mode — the two conflict. To search a CJK character use `/` (auto-switches
  to CJK); to jump to one, `yl` to copy it then `/<C-r>"` to search, or move by count with `0` / `w` /
  `|`.
- Only Windows / macOS are supported; on Linux you can wire up `ibus` / `fcitx` / `xkb-switch`
  yourself (same async-job approach).
- Switching applies to the "current foreground App"; when focus leaves Vim the autocmds don't fire
  (no focus means no InsertLeave).
- On Windows `python` starts in ~60ms, so the switch lands after that (Vim itself never stalls);
  macOS's `im-select` is a native binary and is nearly instantaneous.
- Both platforms need both input methods / sources enabled (Windows: US Keyboard + Microsoft Pinyin;
  macOS: ABC + Simplified Pinyin).
- macOS remembers the input source per App: if a switch doesn't take effect, check that `im-select`
  can list / set the target id.

## Changelog

- **0.2.0**: added `/` `?` search auto-switch to CJK and back to English on leave; added a version
  number (`g:vim_im_switch_version` / `--version`).
- **0.1.0**: Windows Python + PostMessage, macOS im-select, Insert-mode enter/leave and exit
  switching.

## License

MIT
