extends Node3D
## Test level: builds the room, spawns the player, a creature, items and HUD.
## R resets the whole level: player, creature and items go back to where they started.

const PLAYER_START := Vector3(0, 0.05, 4)
const CREATURE_START := Vector3(-6, 0.05, -7)
const ITEM_STARTS := {"bow": Vector3(2, 0.6, 2), "stick": Vector3(-2, 0.3, 2), "knife": Vector3(0, 0.3, 2), "sword": Vector3(4, 0.3, 1), "rifle": Vector3(-4, 0.3, 2)}

var player: Player
var hud: Hud
var creature: Creature
var spawn_creature := true

func _ready() -> void:
	RoomBuilder.build(self)
	player = Player.new()
	player.name = "Player"
	player.position = PLAYER_START
	add_child(player)
	_spawn_creature()
	_spawn_items()
	hud = Hud.new()
	hud.target = player
	add_child(hud)

func _physics_process(_delta: float) -> void:
	if Input.is_action_just_pressed("reset"):
		reset_level()

func reset_level() -> void:
	for group in ["debris", "arrows", "pickups"]:
		for n in get_tree().get_nodes_in_group(group):
			n.remove_from_group(group)
			n.queue_free()
	player.reset_player()
	if creature and is_instance_valid(creature):
		creature.queue_free()
	_spawn_creature()
	_spawn_items()

func _spawn_creature() -> void:
	if not spawn_creature:
		return
	creature = Creature.new()
	creature.name = "Creature"
	creature.position = CREATURE_START
	creature.target = player
	creature.dormant = true
	add_child(creature)

func _spawn_items() -> void:
	for id in ITEM_STARTS:
		Pickup.spawn(self, ItemData.by_id(id), ITEM_STARTS[id])

func find_pickup(id: String) -> Pickup:
	for p in get_tree().get_nodes_in_group("pickups"):
		if p.item.id == id and not p.is_queued_for_deletion():
			return p
	return null
