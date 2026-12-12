class_name ItemData
extends Resource
## An item a character can hold. hands_required decides which bodies can use it.

@export var id: String
@export var hands_required: int = 1
## Rounds in the magazine (guns only). Stays with the item when it is dropped.
@export var ammo: int = 0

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

static func rifle() -> ItemData:
	return by_id("rifle")

## Any item by id; guns come with a full magazine.
static func by_id(item_id: String) -> ItemData:
	var g := GunData.by_id(item_id)
	if g:
		var d := make(item_id, g.hands)
		d.ammo = g.mag
		return d
	match item_id:
		"bow": return bow()
		"knife": return knife()
		"sword": return sword()
	return stick()
