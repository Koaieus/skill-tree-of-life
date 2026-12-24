---
name: editor-probe
description: Prove an "in the editor…" acceptance line from the CLI — write a small probe script and run it inside the real Godot editor (Xvfb, scratch worktree) with `mise run editor:probe`; it returns a verdict, PROBE log lines, screenshots and a .tscn diff. Use when the code under check runs only under Engine.is_editor_hint() (the Sandbox main-screen plugin, a tool script's editor path), or to see what an editor re-save bakes into a scene.
---

# Editor probe

(Design behind this file: `docs/charters/editor-probe.md`.)

```
mise run editor:probe -- <probe.gd> [--out <dir>] [--timeout <s>] [-- <args for the probe>]
```

- The editor opens on a **scratch worktree cut from your `HEAD`**, never on your
  checkout. **Commit before you probe your own change.** The probe script is
  copied in, so it may be uncommitted (keep it outside the repo, or in this
  skill's folder if it is meant to be reused).
- Exit 0 only if `PROBE done` appears, with no `PROBE fail` and no
  `SCRIPT ERROR` raised in your probe. Otherwise it is non-zero, and also on
  timeout (default 300 s).
- `<out>` (default: a fresh temp dir, printed) receives `editor.log`,
  `import.log`, your PNGs and `scenes.diff` (the `.tscn` diff the run left).
- A seeded run takes about 30 s (import about 8 s, editor 15 to 25 s). Run it in
  the foreground. It is safe next to sibling runs, and it is never part of
  `check` or the suite.

## The probe contract

```gdscript
@tool
extends RefCounted

func run(p: EditorPlugin) -> void:
	# drive the editor; await freely
	print("PROBE <what you saw>")
```

- Report with `print("PROBE …")`. Those lines are echoed in the task's output.
  `print("PROBE fail: …")` fails the run on purpose.
- `PROBE_OUT` is the out dir (`OS.get_environment("PROBE_OUT")`).
  `PROBE_ARGS` holds the args after the second `--`, one per line.
- Wait with `await p.get_tree().create_timer(s).timeout`.
- **Close every scene you opened before `run` returns**
  (`EditorInterface.close_scene()`); one left open can crash the editor on quit
  and fail the run.

## Driving the Sandbox host

- `EditorInterface.set_main_screen_editor("Sandbox")`, then
  `host = EditorInterface.get_editor_main_screen().get_node("Sandbox")` and
  `host.reveal_tab(&"<tab_id>")`. Wait about 2 s.
- Live tab: `host.get_node("Tabs").get_current_tab_control()`. Its panel is
  under `Layout/Split/PanelHost/`.
- Drive a control by **emitting its own signal**, the one a user action emits
  (`opt.select(i); opt.item_selected.emit(i)`, `button.pressed.emit()`). Never
  use synthetic input.
- Screenshot: `await RenderingServer.frame_post_draw`, then
  `viewport.get_texture().get_image().save_png(...)`. The world is the panel's
  `%World` SubViewport, and the whole editor is `p.get_tree().root`.
- opengl3 under Xvfb shows state and layout, never final colour or glow.

## In this folder

- `ranged_probe.gd` is the worked example. On the Arrow Gallery tab it fires
  base arrows with Fire stacks, enough to set the target off, then turns the
  terrain-bars readout OFF. It prints state lines, takes before / landing /
  fired / terrain-off shots (world + editor), and ends in `PROBE fail` if a
  choice is missing or there was no go-off.
- `resave_probe.gd` opens each scene in `PROBE_ARGS` as the only open scene and
  saves it. Read `scenes.diff` to see what an editor save bakes:
  `mise run editor:probe -- .claude/skills/editor-probe/resave_probe.gd -- res://skill_node/skill_node.tscn`.
  Save with `save_scene_as(path)` and one scene open: with the main scene also
  open, a save wrote the wrong tree.

`ui_more_info` InputMap errors in `editor.log` are known noise.
