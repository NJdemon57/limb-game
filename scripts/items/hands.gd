class_name Hands
extends RefCounted
## What a character holds, limited by how many arms it has left.

signal dropped(item: ItemData)
signal changed(item: ItemData)  # what is held now (null: empty hands)

var held: ItemData
var _body: LimbBody

func _init(body: LimbBody) -> void:
	_body = body
	body.limb_disabled.connect(_on_limb_lost)
	body.died.connect(func(): _drop_and_emit())

func can_hold(item: ItemData) -> bool:
	return _body.alive and _body.arm_count() >= item.hands_required and _body.arm_count() > 0

func pick_up(item: ItemData) -> bool:
	if not can_hold(item):
		return false
	_drop_and_emit()
	held = item
	changed.emit(held)
	return true

## Drops the held item and returns it (caller spawns it in the world). No signal.
func drop() -> ItemData:
	var it := held
	held = null
	if it:
		changed.emit(null)
	return it

func _drop_and_emit() -> void:
	if held:
		dropped.emit(drop())

func _on_limb_lost(_l: String) -> void:
	if held and _body.arm_count() < held.hands_required:
		_drop_and_emit()
