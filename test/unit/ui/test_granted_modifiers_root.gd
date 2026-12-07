extends GutTest

## Tooltip V2 (#226/#227) — the ROOTS acceptance test. Covers: one [ModSlabRow]
## per flattened modifier leaf (composite expanded, addon-granted included
## for free via `node.modifiers`), one "Grants <spell>" line per granted
## [SpellGrant] (from [method SkillNode.get_node_effects], sourced above the
## slabs), no header/legend/frame, and rows driven via `set_progress` with a
## per-index stagger (`play_entry` never called — it doesn't exist on
## [ModSlabRow] any more). Instantiated standalone — no [TooltipFan] present.

const _ROOT_SCENE := preload("res://ui/tooltip_fan/panels/granted_modifiers_root.tscn")
const _BARE_ADDON_SCENE := preload("res://test/support/addons/bare_addon.tscn")

var _graph: Graph
var _node: SkillNode


func before_each() -> void:
	var world := TestWorld.create(self)
	_graph = world.graph
	_node = world.add_node(&"N0")


func _make_modifier(op: StatModifier.Operation, value: float, stat_id: StringName = &"armor") -> StatModifier:
	var m := StatModifier.new()
	m.stat_id = stat_id
	m.operation = op
	m.value = value
	return m


func test_bind_renders_one_mod_slab_row_per_flattened_leaf() -> void:
	var str_mod := _make_modifier(StatModifier.Operation.ADD_BASE, 4.0, &"strength")
	var composite := CompositeStatModifier.new()
	var child_a := _make_modifier(StatModifier.Operation.ADD_BASE, 2.0, &"dexterity")
	var child_b := _make_modifier(StatModifier.Operation.INCREASE, 20.0, &"armor")
	composite.children = [child_a, child_b]
	_node.authored_modifiers = [str_mod, composite]

	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)

	var rows := _mod_slab_rows(root)
	assert_eq(rows.size(), 3, "1 leaf + a 2-child composite flattened = 3 rows")
	var texts := rows.map(func(r): return r._label.text)
	assert_true(texts.has(str_mod.format()))
	assert_true(texts.has(child_a.format()))
	assert_true(texts.has(child_b.format()))


func test_addon_granted_modifiers_are_included_via_node_modifiers() -> void:
	var addon := _BARE_ADDON_SCENE.instantiate() as SkillNodeAddon
	var granted := _make_modifier(StatModifier.Operation.ADD_BONUS, 5.0, &"armor")
	addon.entity_modifiers = [granted]
	_node.add_child(addon)
	await get_tree().process_frame

	assert_true(_node.modifiers.has(granted), "SkillNode._attach_addon routed the addon's entity_modifiers onto node.modifiers")

	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)

	var rows := _mod_slab_rows(root)
	var texts := rows.map(func(r): return r._label.text)
	assert_true(texts.has(granted.format()), "addon-granted modifier renders as its own row")
	addon.queue_free()


func test_spell_grant_renders_above_the_modifier_slabs_in_keystone_gold() -> void:
	var spell_def := SpellDef.new()
	spell_def.name = "Emberlance"
	var grant := SpellGrant.new()
	grant.spell_def = spell_def
	_node.effects = [grant]
	_node.authored_modifiers = [_make_modifier(StatModifier.Operation.ADD_BASE, 4.0, &"strength")]

	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)

	var rows := root._rows.get_children()
	assert_eq(rows.size(), 3, "allocation slab + 1 spell line + 1 mod row")
	assert_true(rows[1] is SlabRow and not rows[1] is ModSlabRow, "spell-grant line is a bare SlabRow, right under the allocation slab")
	var spell_row := rows[1] as SlabRow
	assert_eq(spell_row._label.text, "Grants Emberlance")
	assert_eq(spell_row._slab.tint_color, GrantedModifiersRoot._KEYSTONE_GOLD, "keystone gold, not an operator tint")
	assert_true(rows[2] is ModSlabRow, "modifier slab sits below the spell line")


func test_spell_grant_with_no_spell_def_is_skipped() -> void:
	var grant := SpellGrant.new()
	grant.spell_def = null
	_node.effects = [grant]

	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)

	# A skipped grant + no modifiers leaves nothing real to show — the roots
	# render the muted empty-state row instead of an invisible stack (#227
	# follow-up: GrantedModifiersRoot is deliberately exempt from FanPanel's
	# has_content() suppression contract).
	var rows := root._rows.get_children()
	assert_eq(rows.size(), 2, "allocation slab + empty-state row, the skipped grant adds nothing")
	assert_true(rows[1] is Label)
	assert_eq((rows[1] as Label).text, "no modifiers")


func test_bind_adds_no_header_no_legend_no_frame() -> void:
	_node.authored_modifiers = [_make_modifier(StatModifier.Operation.ADD_BASE, 1.0, &"strength")]
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)

	for child in root.get_children():
		assert_ne(String(child.name), "Header")
	assert_null(root.get_node_or_null("Legend"))
	# No panel/frame Control anywhere in the tree — every child is either the
	# %Rows container or a bare content row (Label / ModSlabRow), never a
	# FusedPanel skin.
	for child in root.get_children():
		assert_false(child is FusedPanel, "no containing panel by design")


func test_rows_rest_at_zero_and_are_driven_via_set_progress_stagger() -> void:
	_node.authored_modifiers = [
		_make_modifier(StatModifier.Operation.ADD_BASE, 1.0, &"strength"),
		_make_modifier(StatModifier.Operation.ADD_BASE, 1.0, &"dexterity"),
	]
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)

	var rows := _mod_slab_rows(root)
	assert_eq(rows.size(), 2)
	for r in rows:
		assert_almost_eq(r.modulate.a, 0.0, 0.001, "nothing sits at full alpha at rest")

	root._set_progress(1.0)
	# Stagger caps at _ROW_STAGGER_CAP < 1.0, so progress == 1.0 fully reveals
	# every row regardless of index.
	for r in rows:
		assert_almost_eq(r.modulate.a, 1.0, 0.001)

	# The allocation slab holds index 0, so the mod rows sit at delays
	# 0.12 / 0.24 — probe between them.
	root._set_progress(0.2)
	assert_true(rows[0].modulate.a > rows[1].modulate.a, "earlier row is ahead of a later one mid-reveal (per-index stagger)")


func test_adding_rows_grows_the_stack_downward_only() -> void:
	_node.authored_modifiers = [_make_modifier(StatModifier.Operation.ADD_BASE, 1.0, &"strength")]
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)
	var top_before: float = root.position.y

	_node.authored_modifiers = [
		_make_modifier(StatModifier.Operation.ADD_BASE, 1.0, &"strength"),
		_make_modifier(StatModifier.Operation.ADD_BASE, 1.0, &"dexterity"),
		_make_modifier(StatModifier.Operation.ADD_BASE, 1.0, &"constitution"),
	]
	root.bind(_node)

	assert_almost_eq(root.position.y, top_before, 0.001, "the root itself never moves when rows are added")
	assert_eq(root._rows.alignment, BoxContainer.ALIGNMENT_BEGIN, "VBoxContainer stacks top-down — growth is downward only")


## The stack hangs UNDER the SkillNode, so its horizontal centre must stay on
## the root's origin whatever it holds. `%Rows` is authored 120 wide from -60;
## before `grow_horizontal = GROW_DIRECTION_BOTH` a row wider than that pushed
## only the right edge out (Control grows END by default), sliding the whole
## column right by half the overflow.
func test_a_row_wider_than_the_authored_box_stays_centred_on_the_origin() -> void:
	_node.authored_modifiers = [_make_modifier(StatModifier.Operation.ADD_BASE, 123.0, &"intelligence")]
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)
	await _shown(root)

	assert_gt(root._rows.size.x, 120.0, "this modifier's row is wider than the authored box (else the case is untested)")
	assert_almost_eq(root._rows.position.x + root._rows.size.x * 0.5, 0.0, 0.5,
		"the widened box is centred on the root, not left-anchored")


## The empty-state Label is hand-rolled (not a SlabRow), so it needs its own
## size flag: under the container default (FILL) it stretched across the box
## and drew its text flush LEFT, ~20px off the node it hangs under.
func test_the_empty_state_row_is_centred_on_the_origin() -> void:
	_node.authored_modifiers = []
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)
	await _shown(root)

	var label := root._rows.get_child(1) as Label
	assert_not_null(label, "the empty state renders a bare Label")
	# Both halves matter: a full-width box centred on the origin still draws
	# its text flush left, which is exactly the bug. The box hugging its text
	# is what makes "the box is centred" mean "the text is centred".
	assert_almost_eq(label.size.x, label.get_combined_minimum_size().x, 0.5,
		"the label box hugs its text rather than stretching across the stack")
	assert_almost_eq(label.position.x + root._rows.position.x + label.size.x * 0.5, 0.0, 0.5,
		"the muted 'no modifiers' row is centred on the origin")


func test_an_unallocated_node_opens_with_a_0_of_1_slab() -> void:
	_node.authored_modifiers = []
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)

	var rows := root._rows.get_children()
	assert_true(rows[0] is SlabRow and not rows[0] is ModSlabRow, "the allocation slab is a bare SlabRow")
	assert_eq((rows[0] as SlabRow)._label.text, "0/1")
	assert_eq(rows.size(), 2, "the empty row counts modifiers, not the slab")


func test_the_allocation_slab_leads_the_modifier_slabs() -> void:
	var a := _make_modifier(StatModifier.Operation.ADD_BASE, 4.0, &"strength")
	var b := _make_modifier(StatModifier.Operation.ADD_BASE, 2.0, &"dexterity")
	_node.authored_modifiers = [a, b]
	_node.stake_level = 3
	_node.allocation_level = 2
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)

	var rows := root._rows.get_children()
	assert_eq((rows[0] as SlabRow)._label.text, "2/3")
	var mods := _mod_slab_rows(root).map(func(r): return r._label.text)
	assert_eq(mods, [a.format(), b.format()], "modifier slabs follow in their old order")
	assert_eq(rows.find(_mod_slab_rows(root)[0]), 1)


func test_a_channelling_node_reads_the_channel_form() -> void:
	_node.stake_level = 3
	_node.allocation_level = 2
	_node.channel_target = 4
	_node.channel_progress = 1
	var alloc := AllocationSystem.new()
	alloc.stake_channel_turns = 2
	autofree(alloc)
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.allocation_system = alloc
	root.bind(_node)
	assert_eq(root._rows.get_child(0)._label.text, "2/3 → 4, 1/2 turns")

	root.allocation_system = null
	root.bind(_node)
	assert_eq(root._rows.get_child(0)._label.text, "2/3 → 4",
			"no AllocationSystem → no turn counter")


func test_the_allocation_tier_reads_fill_cap_and_ceiling() -> void:
	var tier := GrantedModifiersRoot.allocation_tier
	var T := GrantedModifiersRoot.AllocationTier
	assert_eq(tier.call(0, 1, 3, 4), T.PLAIN)
	assert_eq(tier.call(1, 1, 3, 4), T.PLAIN, "a full 1/1 has room left to raise")
	assert_eq(tier.call(1, 1, 1, 4), T.PLAIN, "a node that cannot be staked is never 'maxed'")
	assert_eq(tier.call(2, 3, 3, 4), T.PLAIN, "at the ceiling but not full")
	assert_eq(tier.call(3, 3, 3, 4), T.MAXED)
	assert_eq(tier.call(1, 4, 4, 4), T.LEGENDARY, "a cap past the ordinary ceiling, at any fill")
	assert_eq(tier.call(4, 4, 4, 4), T.LEGENDARY)


func test_the_allocation_chip_wears_its_tier() -> void:
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)
	assert_eq((root._rows.get_child(0) as SlabRow)._slab.tint_color, root.plain_tint)
	_node.stake_level = 3
	_node.allocation_level = 3
	root.bind(_node)
	assert_eq((root._rows.get_child(0) as SlabRow)._slab.tint_color, root.maxed_tint)


func test_the_allocation_chip_hugs_its_text() -> void:
	_node.authored_modifiers = [_make_modifier(StatModifier.Operation.ADD_BASE, 4.0, &"strength")]
	var root := _ROOT_SCENE.instantiate() as GrantedModifiersRoot
	add_child_autofree(root)
	root.bind(_node)
	await _shown(root)
	var chip := root._rows.get_child(0) as SlabRow
	assert_lt(chip.size.x, root._rows.size.x, "narrower than the stack, not stretched across it")
	assert_almost_eq(chip.position.x + root._rows.position.x + chip.size.x * 0.5, 0.0, 0.5,
			"centred on the origin")


## A Container does not sort its children while hidden, and the root rests
## hidden at progress 0 — so any layout assertion has to raise it first and
## then let a frame pass, or it reads pre-sort positions.
func _shown(root: GrantedModifiersRoot) -> void:
	root.visible = true
	root._set_progress(1.0)
	await get_tree().process_frame
	await get_tree().process_frame


func _mod_slab_rows(root: GrantedModifiersRoot) -> Array:
	var out: Array = []
	for child in root._rows.get_children():
		if child is ModSlabRow:
			out.append(child)
	return out
