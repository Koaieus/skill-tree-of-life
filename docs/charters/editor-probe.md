# Editor probe — charter

The design behind `.claude/skills/editor-probe/SKILL.md` and the
`mise run editor:probe` task it teaches. The skill is derived from this; change
the wish here, then re-derive the file. See [README](README.md) for the protocol.

## Why

Some acceptance lines read "in the editor…": the code under check runs only
under `Engine.is_editor_hint()`, inside the Sandbox main-screen plugin, and
the headless suite never reaches it. A throwaway harness (2026-12-07, #1883)
showed that the real editor can be driven from the CLI under Xvfb, and the
#1874 acc 6 and #1870 acc 5 checks were proven with it. The owner's split, from
the same day: *"if it's CLI commands and they're always the same or have
programmatic placeholders for args -> mise task. if the commands need to be
made bespoke -> small skill explaining howto"*. The fixed half (worktree, import,
Xvfb, verdict, diff, cleanup) is the task. The bespoke half (what a probe
script does) is the skill.

## Laws

1. **Scratch worktree only.** The editor is opened only on a detached scratch
   worktree that the task cuts from `HEAD` of the checkout it runs in, and the
   task removes that worktree in every outcome. When the harness opened the
   editor on the main checkout, about 40 `.tres` files were rewritten. So the
   main checkout's `git status` must be identical before and after a run. A
   drone commits before it probes its own change, because uncommitted edits are
   not in the scratch worktree. The probe script itself is the exception: it is
   copied in.
2. **One probe contract.** A probe is a `@tool` `RefCounted` with
   `func run(p: EditorPlugin) -> void`. It reports through `print("PROBE …")`
   lines, saves its screenshots under `PROBE_OUT`, and reads its arguments from
   `PROBE_ARGS`, one per line. The `addons/zprobe/` plugin has exactly one
   branch: it stays inert unless `PROBE_JOB` is set, and when it is set it
   waits, prints `PROBE hint=…`, awaits `run`, prints `PROBE done` and quits.
   Re-saving scenes is a probe, not a plugin mode.
3. **On demand only.** The probe is never part of `check`, the suite or CI.
   `addons/zprobe/` is never enabled in the main `project.godot`; the task
   enables it in the scratch copy only.
4. **The verdict cannot be green by accident.** A run passes only if the editor
   exits 0, `PROBE done` appears, and there is no `PROBE fail`. It also fails on
   a `SCRIPT ERROR` that has a frame in the probe or the plugin, because an
   errored `run` still returns to the plugin's `await` and prints `PROBE done`.
   Engine noise with no such frame (the `ui_more_info` InputMap spam) never
   fails a run.
5. **Unique and self-cleaning per invocation.** Sibling worktrees probe
   concurrently. The scratch path and the default out dir carry a timestamp and
   the pid, the scratch worktree is detached (there is no branch to collide on
   or clean up), and cleanup removes only the run's own worktree.
6. **Always the scene diff.** Every run writes `git diff -- '*.tscn'` of the
   scratch worktree to `<out>/scenes.diff`, so any probe doubles as a bake check.
7. **Seeded, not cold.** The scratch worktree is seeded with the
   `.worktreeinclude` files (native binary, import cache) before the headless
   `--import`. This deviates from the spec's "fresh worktree, no cache": the
   native binary is mandatory, and a cold import of the whole project is
   unmeasured and risks an agent's 600 s foreground cap. A measured seeded run
   takes about 30 s (2026-12-07).
8. **State and layout, never final colour.** opengl3 under Xvfb proves state,
   visibility and layout. It never proves final colour or glow.
9. **A re-save saves the only open scene, by path; a probe closes what it
   opened.** The editor opens the main scene on start. With it also open,
   `save_scene()` wrote nothing to the target and `save_scene_as` wrote
   MetaRoot's tree into `skill_node.tscn` (observed 2026-12-07, not isolated
   further). Quitting with a probe-opened scene still open crashed the
   editor's teardown (signal 11, exit 134). So a saving probe closes every
   scene, opens its target alone, calls `save_scene_as(path)`; and any probe
   closes the scenes it opened before `run` returns.
10. **Drive the editor as a user would, through the Sandbox host.** The host is
   `EditorInterface.get_editor_main_screen().get_node("Sandbox")` after
   `set_main_screen_editor("Sandbox")`, a tab is raised by `reveal_tab(id)`, a
   control is driven by emitting its own signal (`item_selected`, `pressed`),
   never synthetic input, and a screenshot is taken after
   `await RenderingServer.frame_post_draw`. This is the API the harness proved.
11. **The worked example runs.** `ranged_probe.gd` in the skill's folder drives
   the Arrow Gallery tab through its own pickers: a volley of base arrows with
   Fire stacks, enough to set the target off, a shot as it goes off, one after
   it, then the terrain-bars readout OFF. It looks its choices up by id and ends in
   `PROBE fail` when one is missing or there was no go-off, so a renamed or
   deleted type cannot leave it firing nothing and passing. The skill's *In
   this folder* line says what it fires and which shots it takes.

## Knobs

- `--timeout` = 300 s per phase (import, editor): tentative, easy to change.

## What the skill must not contain

- Anything this charter does not ground: no issue numbers, dates or incidents.
- The task's internals (seeding, the process group, the error scan). The skill
  names the command, the contract and the driving idioms.
