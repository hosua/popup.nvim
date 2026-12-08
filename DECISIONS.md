# Decisions

## 2026-12-08 popup.ui.confirm (walking skeleton of the Lua base port)

- **Port the chrome, not a new one.** `opentui.term.open` was already Lua (float, title, legend, borders); `popup.ui.window` is
  that code without the job. Theme, colour maths, levels, legend style and key notation are copies with the `opentui.` names
  replaced (`popup.ui.theme/color/levels/legend_style/keys`), groups renamed `OpenTUI*` -> `PopupUI*`. Why: the golden frames
  match only if the numbers (guard margin, blend) are the same ones.
- **Body groups are token-named, not hex-named.** `PopupUI_<fg>_<bg>_<attrs>` are redefined from the resolved tokens on each
  `theme.resolve`, so a colourscheme change reaches open windows and nothing hard-codes a colour.
- **One state machine, two input paths.** `confirm.reduce` takes TUI key names; buffer maps feed it for the async window, a
  `getcharstr` loop for `confirm.sync`.
- **Every unbound key is `<Nop>`** in the window buffer (ASCII, specials, mouse, `<C-a..z>`): the terminal window swallowed them
  all and a normal-mode buffer would not.
- **The cursor is hidden** with `guicursor = "a:PopupUIHiddenCursor"` (blend 100) while a window is open and restored after the
  last one closes; the selection band is the cursor.
- **Callback order as before:** answer = `on_choice(key)`, close, `on_close("select")`; cancel = close, focus back,
  `on_choice(nil)`, `on_close("quit")`; replaced by id = same as cancel with reason `replaced`.
- **Unimplemented kinds raise** with the package name instead of falling back silently.
- **Kinds register themselves.** `popup.ui.<kind>` loads `popup.ui.kinds.<kind>` on first call and uses its `open(spec)`; the shared
  handle and the one-window-per-id registry are `popup.ui.handle`. A work package adds a file and never edits `init.lua`, so
  packages run in parallel without a merge conflict.
