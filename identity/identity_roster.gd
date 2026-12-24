@tool
class_name IdentityRoster
extends Resource

## Every authored [Identity], as hard `ExtResource` edges
## (`identity/identity_roster.tres`). The [StatDefRoster] pattern: a directory
## scan of `identity/defs/` does not survive export, so runtime code reads
## [method shared] and never scans.

const PATH := "res://identity/identity_roster.tres"

@export var identities: Array[Identity] = []


## The one instance, held once read: an unheld `load()` is freed with its last
## user, and the next call would read the file again. Every caller shares it, so
## a test that writes to the roster restores what it wrote.
static var _shared: IdentityRoster = null


static func shared() -> IdentityRoster:
	if _shared == null:
		_shared = load(PATH) as IdentityRoster
	return _shared


func by_id(id: StringName) -> Identity:
	for identity in identities:
		if identity.id == id:
			return identity
	return null
