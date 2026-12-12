class_name ItemData
extends Resource
## An item a character can hold. hands_required decides which bodies can use it.

@export var id: String
@export var hands_required: int = 1

static func make(item_id: String, hands: int) -> ItemData:
	var d := ItemData.new()
	d.id = item_id
	d.hands_required = hands
	return d

static func bow() -> ItemData:
	return make("bow", 2)

static func stick() -> ItemData:
	return make("stick", 1)

static func knife() -> ItemData:
	return make("knife", 1)

static func sword() -> ItemData:
	return make("sword", 1)

static func by_id(item_id: String) -> ItemData:
	match item_id:
		"bow": return bow()
		"knife": return knife()
		"sword": return sword()
	return stick()
