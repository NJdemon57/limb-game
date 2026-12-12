extends Node3D
## Test level: builds the room, spawns the player, a creature, items and HUD.

var player: Player
var hud: Hud
var creature: Creature
var spawn_creature := true

func _ready() -> void:
	RoomBuilder.build(self)
	player = Player.new()
	player.name = "Player"
	player.position = Vector3(0, 0.05, 4)
	add_child(player)
	Pickup.spawn(self, ItemData.bow(), Vector3(2, 0.6, 2))
	Pickup.spawn(self, ItemData.stick(), Vector3(-2, 0.3, 2))
	if spawn_creature:
		creature = Creature.new()
		creature.name = "Creature"
		creature.position = Vector3(-6, 0.05, -7)
		creature.target = player
		creature.dormant = true
		add_child(creature)
	hud = Hud.new()
	hud.target = player
	add_child(hud)

func find_pickup(id: String) -> Pickup:
	for p in get_tree().get_nodes_in_group("pickups"):
		if p.item.id == id and not p.is_queued_for_deletion():
			return p
	return null
