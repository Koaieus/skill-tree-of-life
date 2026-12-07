@tool
extends EditorPlugin
## Driven by `mise run editor:probe` (see .claude/skills/editor-probe/SKILL.md).
## Inert unless PROBE_JOB names a probe: a `@tool` RefCounted with
## `func run(p: EditorPlugin) -> void` that reports as `print("PROBE …")`.
## The task's verdict keys on `PROBE done` / `PROBE fail`; keep both strings.

const SETTLE_FRAMES := 30


func _enter_tree() -> void:
	var job := OS.get_environment("PROBE_JOB")
	if job.is_empty():
		return
	_drive.call_deferred(job)


func _drive(job: String) -> void:
	for i in SETTLE_FRAMES:
		await get_tree().process_frame
	print("PROBE hint=%s job=%s" % [Engine.is_editor_hint(), job])
	var script := load(job) as Script
	if script == null or not script.can_instantiate():
		print("PROBE fail: cannot load or instantiate ", job)
		get_tree().quit(1)
		return
	var probe: Object = script.new()
	if not probe.has_method(&"run"):
		print("PROBE fail: ", job, " has no run(p: EditorPlugin)")
		get_tree().quit(1)
		return
	await probe.run(self)
	print("PROBE done")
	get_tree().quit(0)
