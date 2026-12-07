extends GutTest

## Every host's per-node [HealthBar] is an instance of `health_bar.tscn`, so the
## bar, its numbers child and its status overlay are authored once, in that
## scene. Instantiated off-tree: only the composition is asserted.

const _BAR_SCENE := "res://skill_node/health_bar.tscn"
const _NUMBERS_SCRIPT := "res://skill_node/hp_numbers.gd"
const _HOSTS: Array[String] = [
	"res://skill_node/skill_node.tscn",
	"res://skill_node/keystone/instances/natural_xp_node.tscn",
	"res://skill_node/visuals/panel/skill_node_lab.tscn",
	"res://scenes/dev_bloom_sandbox.tscn",
]


func test_every_host_instances_the_health_bar_scene() -> void:
	for path in _HOSTS:
		var host: Node = (load(path) as PackedScene).instantiate()
		var bars := host.find_children("HealthBar", "", true, false)
		assert_gt(bars.size(), 0, "%s has a HealthBar" % path)
		for bar in bars:
			var where := "%s:%s" % [path, host.get_path_to(bar)]
			assert_eq(bar.scene_file_path, _BAR_SCENE, "%s is an instance of the scene" % where)
			var numbers := bar.get_node_or_null(^"%HpNumbers")
			assert_not_null(numbers, "%s reaches %%HpNumbers" % where)
			if numbers != null:
				var script: Script = numbers.get_script()
				assert_eq(script.resource_path if script != null else "", _NUMBERS_SCRIPT,
					"%s's numbers are an HpNumbers" % where)
			assert_true(bar.get_node_or_null(^"StatusOverlay") is StatusOverlay,
				"%s carries a StatusOverlay child" % where)
		host.queue_free()
