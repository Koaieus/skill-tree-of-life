extends GutTest

## [SaveFile] — the disk codec around a [WorldImage]. The halves are opaque to
## it (it nests the image's own envelope, never decodes a snapshot), so most
## cases need no scene: a hand-made image with non-empty halves is a world as
## far as the codec can tell.

const _GRAPH_SCENE := preload("res://graph/graph.tscn")
const _TEST_SLOT := "user://test_save_file.bin"

## [member SaveFile.FORMAT_VERSION] → [method SaveFile.row_layout_hash] at that
## version. Red when a `_R_*` row layout (or the WorldImage envelope) changes
## without a version bump, and when a bump lands without its pin: bump the
## version, then add the new hash here.
const _ROW_LAYOUT_PINS := {
	1: "8d2ad82f2df3252642749fab0700d38b3b7f3a4340a3344272186ebf0bc1bcb7",
	# 2: an `_R_STATUSES` entry grew `[def_idx, power]` → `[def_idx, power,
	# key, camp_id, applier_id]` (status rows keyed by group_by). The indices
	# did not move, so the hash is 1's; the bump is the entry shape.
	2: "8d2ad82f2df3252642749fab0700d38b3b7f3a4340a3344272186ebf0bc1bcb7",
	# 3: the xp stat's dict gained `banked` (lifetime XP). No row moved, so the
	# hash is 2's; the bump is the stat dict's shape.
	3: "8d2ad82f2df3252642749fab0700d38b3b7f3a4340a3344272186ebf0bc1bcb7",
	# 4: GraphSnapshot gained `_R_LAST_OWNED_VISION` (a node's remembered sight).
	4: "2f2af3cc83555396e3dd69b5864bec2d12f52dbcb125bbd81661ae3f353dbfa2",
	# 5: the board lost two stat ids (ADR 0045). No row moved, so the hash is
	# 4's; the bump is the stat set's shape.
	5: "2f2af3cc83555396e3dd69b5864bec2d12f52dbcb125bbd81661ae3f353dbfa2",
	# 6: an `_R_STATUSES` entry grew `decay_step`. No row moved, so the hash
	# is 5's; the bump is the entry shape.
	6: "2f2af3cc83555396e3dd69b5864bec2d12f52dbcb125bbd81661ae3f353dbfa2",
	# 7: EntitySnapshot gained `_R_CORE_MOVED` (the core-move exert latch).
	7: "a947145a33c12afa7ccdfedb81a1605126696059aefda1a137a470768664152a",
	# 8: GraphSnapshot gained `_R_CHANNEL_TARGET`, `_R_CHANNEL_PROGRESS` and
	# `_R_STAKE_CEILING_LIFTS`; a 7 still loads (the rows are a prefix).
	8: "361baaae99c44377a776aa1b303c572bc244059f9a620be7e1229776f7e35b17",
	# 9: the turn cursor grew a sixth element (the world turn's progress). It
	# is not an `_R_*` row, so the hash is 8's; the bump is the cursor's shape.
	9: "361baaae99c44377a776aa1b303c572bc244059f9a620be7e1229776f7e35b17",
	# 10: EntitySnapshot gained `_R_RING_SPENT` (the inner-ring cells bought);
	# a 9 still loads (the row is a suffix, decoded as "nothing spent").
	10: "16d7861e9a130a0e4b6cffd1c835ccf58c0839a0132067d9c9079ec58a77bfdd",
	# 11: the armor-debuff aspect's resources took the name Sunder, and a save
	# interns `res://` paths. No row moved, so the hash is 10's; older files
	# are refused (MIN is 11).
	11: "16d7861e9a130a0e4b6cffd1c835ccf58c0839a0132067d9c9079ec58a77bfdd",
	# 12: the crit-taken aspect's resources took the name Mark, freeing `hex`
	# for another status. No row moved, so the hash is 11's; older files are
	# refused (MIN is 12).
	12: "16d7861e9a130a0e4b6cffd1c835ccf58c0839a0132067d9c9079ec58a77bfdd",
	# 13: EntitySnapshot lost `_R_TAGS` (slot 8); every later entity index
	# moved down one.
	13: "b30ee89faecde946a28d1a0e48b160d66107c7f6424687d6562e1ae0dc26d485",
	# 14: GraphSnapshot gained `_R_TERRAIN_T` (20) and `_R_CHARGE` (21), the
	# node's terrain (#1794). A 13 still loads: its short rows decode as none.
	14: "4bc004d19d93bf5ed8d09b9c486f4d0a84da50f75d2f70cfe6cfb88cd40fe51e",
	# 15: the explosive aspect's resources and stat ids took the name Catalyst,
	# a save interns the paths and its board names the ids. No row moved, so the hash is 14's; older files
	# are refused (MIN is 15).
	15: "4bc004d19d93bf5ed8d09b9c486f4d0a84da50f75d2f70cfe6cfb88cd40fe51e",
	# 16: the board lost `spikes`, `spike_regen` and `blunting`. No row moved,
	# so the hash is 15's; older files are refused (MIN is 16).
	16: "4bc004d19d93bf5ed8d09b9c486f4d0a84da50f75d2f70cfe6cfb88cd40fe51e",
	# 17: `_R_VOLLEYS` went from one int to `[stable_id, count]` pairs, and the
	# board lost a volley stat. No row moved, so the hash is 16's; older files
	# are refused (MIN is 17).
	17: "4bc004d19d93bf5ed8d09b9c486f4d0a84da50f75d2f70cfe6cfb88cd40fe51e",
	# 18: the ammo types `fire`, `ice` and `lightning` are gone and a quiver's
	# `bins` name ammo ids. No row moved, so the hash is 17's; older files are
	# refused (MIN is 18).
	18: "4bc004d19d93bf5ed8d09b9c486f4d0a84da50f75d2f70cfe6cfb88cd40fe51e",
	# 19: EntitySnapshot gained `_R_SHOTS` (16), the shots each leaf fired this
	# turn. An 18 still loads: its short row decodes as nothing fired.
	19: "393474dd65f0619b3f987c188d568f36c338d214e5d61f6034f0e951333750d9",
	# 20: GraphSnapshot gained `_R_DAMAGED` (22), the closed regen gate. A 19
	# still loads: its short row decodes as not damaged.
	20: "0b945bf821917e4c5883ac512a16ac6dc089d1bca87ac4e10baa37477982f42a",
	# 21: EntitySnapshot gained `_R_READY` (17), who is due but not yet served. A
	# 20 still loads: its short row decodes as not ready.
	21: "792c749f79a83cef85a7aeb9dac9fd81cc8c2ad6a9b5113687276888af3ae969",
}


func after_each() -> void:
	for path in [_TEST_SLOT, _TEST_SLOT + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	GameSession.end()


func _sample() -> SaveFile:
	var save := SaveFile.new()
	save.build_sha = "abc1234"
	save.level_scene_path = "res://scenes/level.tscn"
	save.config = {"seed": 42, "participants": [{"name": "Red"}]}
	save.roster = {"participants": [{"name": "Red", "kind": 1}]}
	save.world = WorldImage.new(PackedByteArray([1, 2, 3]), PackedByteArray([4, 5, 6, 7]))
	return save


func test_round_trip_carries_every_field() -> void:
	var src := _sample()
	var got := SaveFile.from_bytes(src.to_bytes())
	assert_eq(got.load_result, SaveFile.LoadResult.OK)
	assert_eq(got.format_version, SaveFile.FORMAT_VERSION)
	assert_eq(got.build_sha, src.build_sha)
	assert_eq(got.level_scene_path, src.level_scene_path)
	assert_eq(got.config, src.config)
	assert_eq(got.roster, src.roster)
	assert_eq(got.world.entity_bytes, src.world.entity_bytes)
	assert_eq(got.world.graph_bytes, src.world.graph_bytes)


func test_flipped_body_byte_is_corrupt() -> void:
	var bytes := _sample().to_bytes()
	assert_gt(bytes.size(), SaveFile.HEADER_SIZE, "a body follows the header")
	@warning_ignore("integer_division")  # intended truncation: index/count/offset
	var i := SaveFile.HEADER_SIZE + (bytes.size() - SaveFile.HEADER_SIZE) / 2
	bytes[i] = bytes[i] ^ 0xFF
	var got := SaveFile.from_bytes(bytes)
	assert_eq(got.load_result, SaveFile.LoadResult.CORRUPT)
	assert_true(got.world.is_empty(), "a corrupt load carries no world to apply")


func test_flipped_magic_and_truncation_are_corrupt() -> void:
	var bytes := _sample().to_bytes()
	var bad_magic := bytes.duplicate()
	bad_magic[0] = bad_magic[0] ^ 0xFF
	assert_eq(SaveFile.from_bytes(bad_magic).load_result, SaveFile.LoadResult.CORRUPT)
	assert_eq(SaveFile.from_bytes(bytes.slice(0, 6)).load_result, SaveFile.LoadResult.CORRUPT)
	assert_eq(SaveFile.from_bytes(bytes.slice(0, bytes.size() - 3)).load_result,
			SaveFile.LoadResult.CORRUPT)
	assert_eq(SaveFile.from_bytes(PackedByteArray()).load_result, SaveFile.LoadResult.CORRUPT)


func test_other_version_is_a_version_mismatch() -> void:
	var bytes := _sample().to_bytes()
	bytes.encode_u32(SaveFile.VERSION_OFFSET, SaveFile.FORMAT_VERSION + 1)
	var got := SaveFile.from_bytes(bytes)
	assert_eq(got.load_result, SaveFile.LoadResult.VERSION_MISMATCH)
	assert_eq(got.format_version, SaveFile.FORMAT_VERSION + 1, "the file's version, for the message")
	assert_true(got.world.is_empty())


## A v10 file interns the pre-Sunder `res://` paths its statuses name, so it
## is refused rather than decoded against resources that moved.
func test_a_version_10_file_is_refused() -> void:
	var bytes := _sample().to_bytes()
	bytes.encode_u32(SaveFile.VERSION_OFFSET, 10)
	assert_eq(SaveFile.from_bytes(bytes).load_result, SaveFile.LoadResult.VERSION_MISMATCH)


## A v11 file interns the pre-Mark `res://` paths its statuses name, and its
## `hex` rows mean the crit-taken status that id no longer names, so it is
## refused.
func test_a_version_11_file_is_refused() -> void:
	var bytes := _sample().to_bytes()
	bytes.encode_u32(SaveFile.VERSION_OFFSET, 11)
	assert_eq(SaveFile.from_bytes(bytes).load_result, SaveFile.LoadResult.VERSION_MISMATCH)


## A v14 file interns the pre-Catalyst `res://` paths (the explosive status,
## the explosive barrel addon) and names the old stat ids; loading it would
## `load()` paths that no longer exist and drop those rows silently, so it is
## refused.
func test_a_version_14_file_is_refused() -> void:
	var bytes := _sample().to_bytes()
	bytes.encode_u32(SaveFile.VERSION_OFFSET, 14)
	assert_eq(SaveFile.from_bytes(bytes).load_result, SaveFile.LoadResult.VERSION_MISMATCH)


## A v15 file's boards name `spikes`, `spike_regen` and `blunting`, stats this
## build no longer defines, so it is refused.
func test_a_version_15_file_is_refused() -> void:
	var bytes := _sample().to_bytes()
	bytes.encode_u32(SaveFile.VERSION_OFFSET, 15)
	assert_eq(SaveFile.from_bytes(bytes).load_result, SaveFile.LoadResult.VERSION_MISMATCH)


func test_a_version_below_the_oldest_loadable_is_a_version_mismatch() -> void:
	var bytes := _sample().to_bytes()
	bytes.encode_u32(SaveFile.VERSION_OFFSET, SaveFile.MIN_FORMAT_VERSION - 1)
	assert_eq(SaveFile.from_bytes(bytes).load_result, SaveFile.LoadResult.VERSION_MISMATCH)


func test_missing_slot_is_missing() -> void:
	var got := SaveFile.read_slot("user://no_such_save_file.bin")
	assert_eq(got.load_result, SaveFile.LoadResult.MISSING)


func test_slot_round_trip_is_atomic() -> void:
	var src := _sample()
	assert_eq(src.write_slot(_TEST_SLOT), OK)
	assert_true(FileAccess.file_exists(_TEST_SLOT))
	assert_false(FileAccess.file_exists(_TEST_SLOT + ".tmp"), "the tmp is renamed over the slot")
	src.build_sha = "def5678"
	assert_eq(src.write_slot(_TEST_SLOT), OK, "a second write replaces the slot")
	var got := SaveFile.read_slot(_TEST_SLOT)
	assert_eq(got.load_result, SaveFile.LoadResult.OK)
	assert_eq(got.build_sha, "def5678")
	assert_eq(got.world.graph_bytes, src.world.graph_bytes)


func test_row_layout_hash_is_pinned_to_format_version() -> void:
	assert_true(_ROW_LAYOUT_PINS.has(SaveFile.FORMAT_VERSION),
			"bumped FORMAT_VERSION needs its pin: %s" % SaveFile.row_layout_hash())
	assert_eq(SaveFile.row_layout_hash(), _ROW_LAYOUT_PINS.get(SaveFile.FORMAT_VERSION),
			"a _R_* row layout changed: bump SaveFile.FORMAT_VERSION and pin the new hash")


func test_capture_reads_the_session_and_the_level() -> void:
	var cfg := RunConfig.new()
	cfg.seed = 777
	GameSession.start(cfg)
	var level := Node.new()
	level.scene_file_path = "res://scenes/level.tscn"
	add_child_autofree(level)
	var graph: Graph = _GRAPH_SCENE.instantiate()
	level.add_child(graph)
	graph.owner = level
	await get_tree().process_frame
	var save := SaveFile.capture(graph)
	assert_eq(save.level_scene_path, "res://scenes/level.tscn")
	assert_eq(save.config, GameSession.config.to_dict())
	assert_eq(save.roster, GameSession.roster.to_dict())
	assert_eq(save.build_sha, BuildInfo.short_sha)
	assert_eq(save.world.graph_bytes, GraphSnapshot.encode(graph))
	assert_eq(SaveFile.from_bytes(save.to_bytes()).load_result, SaveFile.LoadResult.OK)
