@tool
extends RefCounted
## Opens each scene named in PROBE_ARGS (one res:// path per line), lets the
## editor settle, saves it. The task's scenes.diff then shows what a save bakes.


func run(p: EditorPlugin) -> void:
	for path in OS.get_environment("PROBE_ARGS").split("\n", false):
		if not ResourceLoader.exists(path):
			print("PROBE fail: no scene at ", path)
			continue
		EditorInterface.open_scene_from_path(path)
		await p.get_tree().create_timer(1.0).timeout
		var root := EditorInterface.get_edited_scene_root()
		var root_name := String(root.name) if root else "<none>"
		var err := EditorInterface.save_scene()
		print("PROBE saved %s root=%s err=%s" % [path, root_name, error_string(err)])
