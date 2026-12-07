@tool
extends RefCounted
## Opens each scene named in PROBE_ARGS (one res:// path per line) as the ONLY
## open scene, lets the editor settle, saves it. The task's scenes.diff then
## shows what an editor save bakes.
##
## Only-open is load-bearing: the editor opens the main scene on start, and a
## save with two scenes open wrote the other scene's tree into this path.
## Quitting with a scene still open can crash the editor's teardown.

var plugin: EditorPlugin


func _wait(s: float) -> void:
	await plugin.get_tree().create_timer(s).timeout


func _close_all() -> void:
	for i in 20:
		if EditorInterface.get_open_scenes().is_empty():
			return
		EditorInterface.close_scene()
		await _wait(0.2)


func run(p: EditorPlugin) -> void:
	plugin = p
	for path in OS.get_environment("PROBE_ARGS").split("\n", false):
		if not ResourceLoader.exists(path):
			print("PROBE fail: no scene at ", path)
			return
		await _close_all()
		EditorInterface.open_scene_from_path(path)
		var root: Node = null
		for i in 50:
			await _wait(0.1)
			root = EditorInterface.get_edited_scene_root()
			if root and root.scene_file_path == path and EditorInterface.get_open_scenes() == PackedStringArray([path]):
				break
		if root == null or root.scene_file_path != path or EditorInterface.get_open_scenes() != PackedStringArray([path]):
			print("PROBE fail: %s never became the only open scene (open: %s)" % [path, EditorInterface.get_open_scenes()])
			return
		await _wait(1.0)
		var before := FileAccess.get_md5(path)
		# save_scene() wrote nothing here (seen with the main scene also open).
		EditorInterface.save_scene_as(path)
		print("PROBE saved %s root=%s bytes_changed=%s" % [path, root.name, FileAccess.get_md5(path) != before])
	await _close_all()
