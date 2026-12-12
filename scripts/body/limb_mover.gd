class_name LimbMover
extends RefCounted
## Moves a CharacterBody3D according to its locomotion mode (walk, hop, crawl, wriggle).
## Shared by Player and Creature so both move by the same rules.

const GRAVITY := 14.0
const PUSH := 0.8
const HOP_UP := 2.3        # vertical speed of a hop (m/s)
const HOP_FORWARD := 1.27  # hop forward speed as a share of the profile speed

var hop_timer := 0.0
var hopped := false  # true on the step a forward hop (or a jump-hop) took off

const FAST_HOP := 0.5  # fast hops wait half as long between hops

## dir: desired horizontal direction (length 0..1). Returns the horizontal velocity used.
## fast_hop: on one leg, wait half as long between hops (the player pays stamina for it).
func step(cb: CharacterBody3D, delta: float, mode: int, dir: Vector3, jump: bool, anim_phase: float, speed_mult := 1.0, fast_hop := false) -> Vector3:
	hopped = false
	var prof := Locomotion.profile(mode)
	var speed: float = prof.speed * speed_mult
	if not cb.is_on_floor():
		cb.velocity.y -= GRAVITY * delta
	var horiz := Vector3(cb.velocity.x, 0, cb.velocity.z)
	match mode:
		Locomotion.Mode.WALK:
			horiz = horiz.move_toward(dir * speed, (30.0 if cb.is_on_floor() else 8.0) * delta)
			if cb.is_on_floor() and jump:
				cb.velocity.y = prof.jump_velocity
		Locomotion.Mode.HOP:
			if cb.is_on_floor():
				hop_timer -= delta  # recovery between hops only counts on the ground
				horiz = horiz.move_toward(Vector3.ZERO, 25.0 * delta)
				# each hop varies a little in height and length so it doesn't feel mechanical
				var vary := randf_range(0.88, 1.12)
				if jump:
					cb.velocity.y = prof.jump_velocity
					horiz = dir * speed * 1.1 * vary
					hop_timer = prof.hop_interval * (FAST_HOP if fast_hop else 1.0)
					hopped = true
				elif dir.length() > 0.1 and hop_timer <= 0.0:
					cb.velocity.y = HOP_UP * vary
					horiz = dir * speed * HOP_FORWARD * vary
					hop_timer = prof.hop_interval * randf_range(0.85, 1.15) * (FAST_HOP if fast_hop else 1.0)
					hopped = true
		_:
			# crawling surges with each arm pull; wriggling is a slow steady squirm
			var surge := 0.35 + 1.0 * absf(sin(anim_phase)) if mode == Locomotion.Mode.CRAWL else 1.0
			horiz = horiz.move_toward(dir * speed * surge, 10.0 * delta)
	cb.velocity.x = horiz.x
	cb.velocity.z = horiz.z
	cb.move_and_slide()
	_push_debris(cb)
	return horiz

func _push_debris(cb: CharacterBody3D) -> void:
	for i in cb.get_slide_collision_count():
		var c := cb.get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb:
			var push_dir := -c.get_normal()
			push_dir.y = maxf(push_dir.y, 0.0)
			rb.apply_impulse(push_dir * PUSH, c.get_position() - rb.global_position)
