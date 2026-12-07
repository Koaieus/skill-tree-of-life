extends GutTest
## Lints the auto-discovered sandbox host tab scenes (#77): every tab .tscn must
## load, root as a SandboxTab, with its exported config resolved non-null.
## Hand/generator-authored .tscn can silently null an @export (uid mismatch /
## field strip — see .claude/rules/godot-workflow.md); this is the guard the
## rule prescribes ("load the preset and assert every field is non-null").

const _TABS_DIR := "res://addons/sandbox_host/tabs/"

var _params := _tab_files()


static func _tab_files() -> Array:
	var out: Array = []
	var dir := DirAccess.open(_TABS_DIR)
	if dir != null:
		for f in dir.get_files():
			if f.ends_with(".tscn"):
				out.append(f)
	out.sort()
	return out


func test_tabs_dir_is_non_empty() -> void:
	assert_gt(_tab_files().size(), 0, "expected tab scenes under %s" % _TABS_DIR)


func test_first_three_tabs_are_melee_ranged_spell() -> void:
	var files := _tab_files()
	assert_eq(files.slice(0, 3), ["10_melee_tab.tscn", "11_ranged_tab.tscn", "12_spell_tab.tscn"])


func test_tab_scene_exports_resolve(p = use_parameters(_params)) -> void:
	var scene: PackedScene = load(_TABS_DIR + p)
	assert_not_null(scene, "%s failed to load" % p)
	var tab = scene.instantiate()
	assert_true(tab is SandboxTab, "%s root must extend SandboxTab" % p)
	assert_ne(tab.get_tab_title(), "", "%s has empty tab_title" % p)
	# The host titles and routes an unbuilt tab off a textual read of the file,
	# so that read must agree with what the instantiated tab says.
	var meta := SandboxHost.read_tab_meta(_TABS_DIR + p)
	assert_eq(meta.get(&"title"), tab.get_tab_title(), "%s: read_tab_meta title drifted" % p)
	if tab.get_mode() == SandboxTab.Mode.LIVE_EDIT:
		assert_eq(meta.get(&"id"), tab.tab_id, "%s: read_tab_meta id drifted" % p)

	if tab.get_mode() == SandboxTab.Mode.LIVE_EDIT:
		assert_ne(tab.tab_id, &"", "%s (live) has empty tab_id" % p)
		# Every live tab bakes its panel inside %PanelHost (.claude/rules/
		# sandbox-host.md); the legacy panel_scene injection path is gone (#881),
		# so an empty host is a tab that previews empty.
		var panel_host: Node = tab.get_node_or_null(^"%PanelHost")
		var is_baked := panel_host != null and panel_host.get_child_count() > 0
		assert_true(is_baked, "%s (live) has no baked %%PanelHost child" % p)
		assert_ne(tab.loader_method, &"", "%s (live) has empty loader_method" % p)
	else:
		assert_ne(tab.scene_path, "", "%s (played) has empty scene_path" % p)
		assert_true(ResourceLoader.exists(tab.scene_path),
			"%s (played) scene_path missing on disk: %s" % [p, tab.scene_path])

	tab.free()


func test_host_scene_loads() -> void:
	var host_scene: PackedScene = load("res://addons/sandbox_host/sandbox_host.tscn")
	assert_not_null(host_scene, "sandbox_host.tscn failed to load")
	var host = host_scene.instantiate()
	assert_true(host is SandboxHost, "host root must be a SandboxHost")
	assert_not_null(host.get_node_or_null("Tabs"), "host must carry its Tabs TabContainer")
	host.free()


# ── Editor-hint lint ─────────────────────────────────────────────────────────

## A live tab builds its world with `sandbox_world.gd`, which instantiates
## RUNTIME, non-`@tool` scripts from tool code. Godot runs those normally — they
## are not part of an edited scene — but with `Engine.is_editor_hint()` TRUE. So
## a script that opens `_ready` with a bare
##
##     if Engine.is_editor_hint():
##         return
##
## is half-built in every live tab: it answers method calls while every signal
## subscription below the guard is silently absent. That is how #466's reform
## slot shipped dead in the melee tab — the capture hangs off `attack_launched`,
## subscribed under that guard, so `can_reform()` could never be true there.
##
## [b]This is a LINT because no runtime assertion can see it.[/b] GUT is
## headless, `is_editor_hint()` is false, the guard never fires, and any test —
## including one asserting the subscription itself — passes for the wrong
## reason. Reading the source is the only check that goes red on a revert.
##
## The fix a failure asks for is never "delete the guard": it is to move it onto
## the individual lines that reach for the OS or the edited scene (an
## `_unhandled_input`, an `Input.set_default_cursor_shape`, a subscription to a
## node's own physics pick), each with its reason. See
## `docs/domain/sandbox-framework.md`.
const _SANDBOX_WORLD_PATH := "res://scenes/dev/sandbox_world.gd"

const _TAB_CHROME_SCRIPTS := [
	"res://addons/sandbox_host/sandbox_live_tab.gd",
	"res://addons/sandbox_host/components/readout_menu.gd",
]

var _world_scripts := _scripts_a_live_tab_instantiates()


## Every `res://…gd` a live tab's scaffold preloads, read off its source so a
## system added to `sandbox_world.gd` is linted without touching this file.
static func _scripts_a_live_tab_instantiates() -> Array:
	var out: Array = []
	var re := RegEx.create_from_string('preload\\("(res://[^"]+\\.gd)"\\)')
	for m in re.search_all(FileAccess.get_file_as_string(_SANDBOX_WORLD_PATH)):
		out.append(m.get_string(1))
	# The base tab's own chrome runs in every live tab too.
	out.append_array(_TAB_CHROME_SCRIPTS)
	out.sort()
	return out


func test_the_scaffold_still_names_its_scripts() -> void:
	assert_gt(_world_scripts.size(), 0,
			"the lint below is vacuous if no script path was parsed out of %s"
			% _SANDBOX_WORLD_PATH)


func test_no_live_tab_system_blanket_guards_ready_on_the_editor_hint(
		p = use_parameters(_world_scripts)) -> void:
	var src := FileAccess.get_file_as_string(p)
	var at := src.find("func _ready(")
	if at < 0:
		return
	var body := src.substr(at)
	var ends_at := body.find("\nfunc ")
	if ends_at > 0:
		body = body.substr(0, ends_at)
	assert_false(body.contains("if Engine.is_editor_hint():\n\t\treturn"),
			("%s guards its whole _ready on the editor hint, so a live sandbox tab "
			+ "gets an object that answers calls with none of its subscriptions — "
			+ "guard the OS-facing lines instead (docs/domain/sandbox-framework.md)")
			% p)


# ── Board readouts: the tab's policy and the toolbar menu ────────────────────

const _BASE_TAB_PATH := "res://addons/sandbox_host/sandbox_live_tab.tscn"
const _GRAPH_SCENE := preload("res://graph/graph.tscn")
const _SKILL_NODE_SCENE := preload("res://skill_node/skill_node.tscn")
const _OFF := ReadoutPolicy.Mode.OFF
const _AUTO := ReadoutPolicy.Mode.AUTO
const _ON := ReadoutPolicy.Mode.ON
const _FAN_ROWS := {
	&"tooltip.Roots": _ON, &"tooltip.NodeStats": _ON, &"tooltip.EffectReadout": _ON,
	&"tooltip.Owner": _OFF, &"tooltip.Core": _OFF, &"tooltip.ProcgenDebug": _OFF,
	&"tooltip.IdChip": _OFF, &"tooltip.Addons": _OFF,
}
## The modes each tab scene authors; an id absent here must read AUTO.
static var _authored := {
	"10_melee_tab.tscn": _FAN_ROWS,
	"11_ranged_tab.tscn": _FAN_ROWS.merged({&"health_bar": _ON, &"terrain_bars": _ON}),
	"12_spell_tab.tscn": _FAN_ROWS,
	"55_status_tab.tscn": {&"health_bar": _ON},
	"77_terrain_tab.tscn": {&"health_bar": _ON, &"terrain_bars": _ON},
}


## The bare base tab with an empty panel under `%PanelHost` (and, optionally, a
## graph already in it), not yet in the tree.
func _bare_tab(policy: ReadoutPolicy, with_graph := false) -> SandboxLiveTab:
	var tab := (load(_BASE_TAB_PATH) as PackedScene).instantiate() as SandboxLiveTab
	tab.readout_policy = policy
	var panel := Control.new()
	panel.name = "Panel"
	tab.get_node("Layout/Split/PanelHost").add_child(panel)
	if with_graph:
		panel.add_child(_graph_with_node()[0])
	return tab


## [graph, its one node] — the node already in the graph, the graph detached.
func _graph_with_node() -> Array:
	var graph := _GRAPH_SCENE.instantiate() as Graph
	var node := _SKILL_NODE_SCENE.instantiate() as SkillNode
	graph.get_node("Nodes").add_child(node)
	return [graph, node]


func test_the_tab_hands_its_policy_to_every_graph_its_panel_adds() -> void:
	var authored := ReadoutPolicy.new()
	authored.set_mode(ReadoutPolicy.HEALTH_BAR, _ON)
	var tab := _bare_tab(authored)
	add_child_autofree(tab)
	var live := tab.get_live_readout_policy()
	assert_not_null(live, "the tab holds a live policy")
	if live == null:
		return
	assert_ne(live, authored, "the live policy is a copy: the authored one is never written")
	assert_eq(live.mode_of(ReadoutPolicy.HEALTH_BAR), _ON, "the copy starts at the authored modes")
	var panel := tab.get_node("Layout/Split/PanelHost/Panel")
	var first := _graph_with_node()
	panel.add_child(first[0])
	var node: SkillNode = first[1]
	node.revealed = true
	assert_same((first[0] as Graph).get_readout_policy(), live, "a graph added after mount reads the tab's policy")
	assert_false(node.terrain_bars.is_shown(), "AUTO, unhovered, nothing to say: down")
	live.set_mode(ReadoutPolicy.TERRAIN_BARS, _ON)
	assert_true(node.terrain_bars.is_shown(), "set_mode on the tab's policy reaches a bar on that board")
	var second := _graph_with_node()
	panel.add_child(second[0])
	assert_same((second[0] as Graph).get_readout_policy(), live, "and so does a second, later graph")


func test_a_graph_the_panel_holds_at_mount_reads_the_tabs_policy() -> void:
	var tab := _bare_tab(null, true)
	add_child_autofree(tab)
	var graph: Graph = tab.find_children("*", "Graph", true, false).front()
	assert_not_null(tab.get_live_readout_policy(), "a null export still gives a live (all-AUTO) policy")
	assert_same(graph.get_readout_policy(), tab.get_live_readout_policy())


func test_each_tab_authors_its_default_readouts(p = use_parameters(_authored.keys())) -> void:
	var tab := (load(_TABS_DIR + p) as PackedScene).instantiate() as SandboxLiveTab
	var policy := tab.readout_policy
	tab.free()
	assert_not_null(policy, "%s authors a readout_policy" % p)
	if policy == null:
		return
	var want: Dictionary = _authored[p]
	for id in SandboxReadoutMenu.readout_ids():
		assert_eq(policy.mode_of(id), want.get(id, _AUTO), "%s: %s" % [p, id])


func test_reload_brings_the_authored_readouts_back() -> void:
	var scene := load(_TABS_DIR + "11_ranged_tab.tscn") as PackedScene
	var tab := scene.instantiate() as SandboxLiveTab
	add_child(tab)
	var live := tab.get_live_readout_policy()
	assert_not_null(live)
	if live != null:
		live.set_mode(ReadoutPolicy.HEALTH_BAR, _OFF)
	tab.free()
	var fresh := scene.instantiate() as SandboxLiveTab
	add_child_autofree(fresh)
	assert_eq(fresh.readout_policy.mode_of(ReadoutPolicy.HEALTH_BAR), _ON, "the authored default is untouched")
	if fresh.get_live_readout_policy() != null:
		assert_eq(fresh.get_live_readout_policy().mode_of(ReadoutPolicy.HEALTH_BAR), _ON,
				"a rebuilt tab starts from the authored default")


func test_the_readout_menu_edits_the_tabs_policy() -> void:
	var tab := _bare_tab(null, true)
	add_child_autofree(tab)
	var menu: SandboxReadoutMenu = tab.get_node("%ReadoutMenu")
	var live := tab.get_live_readout_policy()
	assert_true(menu.visible, "a tab with a graph shows the menu")
	assert_eq(menu.row_ids(), SandboxReadoutMenu.readout_ids())
	var expected: Array[StringName] = []
	expected.append_array(ReadoutPolicy.ON_NODE_IDS)
	expected.append_array(TooltipFan.READOUT_IDS)
	assert_eq(SandboxReadoutMenu.readout_ids(), expected, "rows = on-node ids + the tooltip's ids")
	if live == null:
		assert_not_null(live, "the tab holds a live policy")
		return
	var option := menu.option_for(ReadoutPolicy.TERRAIN_BARS)
	option.select(option.get_item_index(_OFF))
	option.item_selected.emit(option.selected)
	assert_eq(live.mode_of(ReadoutPolicy.TERRAIN_BARS), _OFF, "a row's choice is set_mode on the tab's policy")
	live.set_mode(&"tooltip.Owner", _ON)
	var owner_row := menu.option_for(&"tooltip.Owner")
	assert_eq(owner_row.get_selected_id(), _ON, "a row follows the policy")
	menu.pressed.emit()
	assert_true((menu.get_node("%Popup") as PopupPanel).visible, "the button opens the rows")
	(menu.get_node("%AllOn") as Button).pressed.emit()
	for id in expected:
		assert_eq(live.mode_of(id), _ON, "All on: %s" % id)
	(menu.get_node("%Game") as Button).pressed.emit()
	for id in expected:
		assert_eq(live.mode_of(id), _AUTO, "Game: %s" % id)


## The tabs whose panels used to pin their own bars: the authored policy is
## what now reaches the board those panels build.
func test_the_bar_pinning_tabs_hand_their_policy_to_their_board(
		p = use_parameters(["55_status_tab.tscn", "77_terrain_tab.tscn"])) -> void:
	var tab := (load(_TABS_DIR + p) as PackedScene).instantiate() as SandboxLiveTab
	add_child_autofree(tab)
	await wait_physics_frames(2)
	var live := tab.get_live_readout_policy()
	var graphs := tab.get_node("Layout/Split/PanelHost").find_children("*", "", true, false) \
			.filter(func(n: Node) -> bool: return n is Graph)
	assert_gt(graphs.size(), 0, "%s builds a board under %%PanelHost" % p)
	for graph: Graph in graphs:
		assert_same(graph.get_readout_policy(), live, "%s: the board reads the tab's policy" % p)
	assert_eq(live.mode_of(ReadoutPolicy.HEALTH_BAR), _ON, "%s: health bar pinned" % p)


## The terrain tab's board is owned, so its health bars stand beside the
## terrain bars — and still do after Reset rebuilds the board.
func test_the_terrain_tab_board_is_owned_and_shows_health_bars() -> void:
	var tab := (load(_TABS_DIR + "77_terrain_tab.tscn") as PackedScene).instantiate() as SandboxLiveTab
	add_child_autofree(tab)
	await wait_physics_frames(2)
	_assert_owned_with_health_bars(tab, "at mount")
	var reset: Button = tab.find_child("Reset", true, false)
	reset.pressed.emit()
	await wait_physics_frames(2)
	_assert_owned_with_health_bars(tab, "after Reset")


func _assert_owned_with_health_bars(tab: Node, when: String) -> void:
	var nodes := tab.get_node("Layout/Split/PanelHost").find_children("*", "SkillNode", true, false) \
			.filter(func(n: Node) -> bool: return not n.is_queued_for_deletion())
	assert_eq(nodes.size(), 4, "%s: hub + three leaves" % when)
	if nodes.is_empty():
		return
	var tenant: Entity = (nodes[0] as SkillNode).owned_by
	assert_not_null(tenant, "%s: the board's nodes are allocated" % when)
	for node: SkillNode in nodes:
		assert_same(node.owned_by, tenant, "%s: %s owned by the one entity" % [when, node.name])
		var bar := node.get_node("Visuals/HealthBar") as HealthBar
		assert_true(bar.is_shown(), "%s: %s shows its health bar" % [when, node.name])
		assert_gt(bar.max_value, 0.0, "%s: %s's bar has a pool" % [when, node.name])


func test_the_readout_menu_hides_on_a_tab_with_no_graph() -> void:
	var tab := _bare_tab(null)
	add_child_autofree(tab)
	assert_false((tab.get_node("%ReadoutMenu") as Control).visible)
