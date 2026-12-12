class_name LimbMover
extends RefCounted
## Moves a CharacterBody3D according to its locomotion mode (walk, hop, crawl, wriggle).
## Shared by Player and Creature so both move by the same rules.

const GRAVITY := 14.0
const PUSH := 0.8
const HOP_UP := 2.3        # vertical speed of a hop (m/s)
const HOP_FORWARD := 1.27  # hop forward speed as a share of the profile speed
const STEP_UP := 0.35      # highest ledge walked/hopped up without jumping (m)
const STEP_UP_LOW := 0.15  # and while crawling or wriggling
const STEP_PROBE := 0.05   # extra reach past the ledge's edge when checking where we'd land

var hop_timer := 0.0
var hopped := false  # true on the step a forward hop (or a jump-hop) took off
var _step_hold := 0.0  # after a step-up: no gravity until the body is over the ledge
var stagger := 0.0  # seconds left of being knocked off balance: no steering, slow to stop
const STAGGER_GRIP := 0.2
const STOP_POWER := 2.0  # how much charging speed a hit can cancel, per m/s of knock  # share of the normal ground grip while staggering

## A hit shoves the body: adds horizontal speed and takes away control for a moment.
func knock(cb: CharacterBody3D, impulse: Vector3, time: float) -> void:
	var push := Vector3(impulse.x, 0, impulse.z)
	var along := push.normalized()
	var horiz := Vector3(cb.velocity.x, 0, cb.velocity.z)
	var against := -horiz.dot(along)  # speed running into the hit
	if against > 0.0:
		horiz += along * minf(against, push.length() * STOP_POWER)  # a hit checks a charge
	horiz += push
	cb.velocity.x = horiz.x
	cb.velocity.z = horiz.z
	stagger = maxf(stagger, time)


## dir: desired horizontal direction (length 0..1). Returns the horizontal velocity used.
## hop_wait: scales the wait between hops on one leg (player: 0.5 with stamina, 3 when out of breath).
func step(cb: CharacterBody3D, delta: float, mode: int, dir: Vector3, jump: bool, anim_phase: float, speed_mult := 1.0, hop_wait := 1.0) -> Vector3:
	hopped = false
	stagger = maxf(stagger - delta, 0.0)
	var grip := 1.0
	if stagger > 0.0:
		dir = Vector3.ZERO
		jump = false
		grip = STAGGER_GRIP
	var prof := Locomotion.profile(mode)
	var speed: float = prof.speed * speed_mult
	_step_hold -= delta
	if _step_hold > 0.0:
		cb.velocity.y = maxf(cb.velocity.y, 0.0)
	elif not cb.is_on_floor():
		cb.velocity.y -= GRAVITY * delta
	var horiz := Vector3(cb.velocity.x, 0, cb.velocity.z)
	match mode:
		Locomotion.Mode.WALK:
			horiz = horiz.move_toward(dir * speed, (30.0 if cb.is_on_floor() else 8.0) * grip * delta)
			if cb.is_on_floor() and jump:
				cb.velocity.y = prof.jump_velocity
		Locomotion.Mode.HOP:
			if cb.is_on_floor():
				hop_timer -= delta  # recovery between hops only counts on the ground
				horiz = horiz.move_toward(Vector3.ZERO, 25.0 * grip * delta)
				# each hop varies a little in height and length so it doesn't feel mechanical
				var vary := randf_range(0.88, 1.12)
				if jump and hop_timer <= 0.0:  # a big hop waits for the same recovery as any hop
					cb.velocity.y = prof.jump_velocity
					horiz = dir * speed * 1.1 * vary
					hop_timer = prof.hop_interval * hop_wait
					hopped = true
				elif dir.length() > 0.1 and hop_timer <= 0.0:
					cb.velocity.y = HOP_UP * vary
					horiz = dir * speed * HOP_FORWARD * vary
					hop_timer = prof.hop_interval * randf_range(0.85, 1.15) * hop_wait
					hopped = true
		_:
			# crawling surges with each arm pull; wriggling is a slow steady squirm
			var surge := 0.35 + 1.0 * absf(sin(anim_phase)) if mode == Locomotion.Mode.CRAWL else 1.0
			horiz = horiz.move_toward(dir * speed * surge, 10.0 * grip * delta)
	cb.velocity.x = horiz.x
	cb.velocity.z = horiz.z
	if (cb.is_on_floor() or _step_hold > 0.0) and horiz.length() > 0.1:
		var upright := mode == Locomotion.Mode.WALK or mode == Locomotion.Mode.HOP
		_step_up(cb, horiz, delta, STEP_UP if upright else STEP_UP_LOW)
	cb.move_and_slide()
	_push_debris(cb)
	return horiz

## Lifts the body onto a ledge no higher than `height` that blocks it, so the normal move
## then carries it over. Checks there is headroom and flat ground a body-width past the edge.
## Only for steep blockers (walls, box edges); slopes are left to sliding.
## Returns true if the body was lifted.
func _step_up(cb: CharacterBody3D, horiz: Vector3, delta: float, height: float) -> bool:
	var xf := cb.global_transform
	var motion := horiz * delta
	var hit := KinematicCollision3D.new()
	if not cb.test_move(xf, motion, hit):
		return false
	if hit.get_normal().y > cos(cb.floor_max_angle) + 0.05:
		return false  # walkable slope: move_and_slide handles it
	if not _is_level(hit.get_collider()):
		return false  # loose body parts and items get pushed, not climbed
	var up := Vector3.UP * height
	if cb.test_move(xf, up):
		return false  # no headroom
	var raised := xf.translated(up)
	var fwd := horiz.normalized() * (motion.length() + _radius(cb) + STEP_PROBE)
	if cb.test_move(raised, fwd):
		return false  # still blocked up there: too tall
	var ahead := raised.translated(fwd)
	var down := KinematicCollision3D.new()
	if not cb.test_move(ahead, -up, down):
		return false
	if down.get_normal().y < cos(cb.floor_max_angle) or not _is_level(down.get_collider()):
		return false  # would stand on an edge or a slope too steep
	var lift := (ahead.origin + down.get_travel()).y - xf.origin.y
	if lift < 0.01:
		return false
	cb.global_position.y += lift + 0.01
	# keep level while the body's middle crosses the edge, or it would slide back off the corner
	_step_hold = clampf((_radius(cb) + STEP_PROBE) / horiz.length(), 0.05, 0.4)
	return true

static func _is_level(o: Object) -> bool:
	return o is CollisionObject3D and (o.collision_layer & BodyRig.LAYER_WORLD) != 0 and not o is RigidBody3D

## Horizontal half-width of the body's first collision shape (capsule radius or box half x).
static func _radius(cb: CharacterBody3D) -> float:
	for c in cb.get_children():
		if c is CollisionShape3D and not c.disabled:
			if c.shape is CapsuleShape3D: return c.shape.radius
			if c.shape is BoxShape3D: return c.shape.size.x / 2.0
	return 0.3

func _push_debris(cb: CharacterBody3D) -> void:
	for i in cb.get_slide_collision_count():
		var c := cb.get_slide_collision(i)
		var rb := c.get_collider() as RigidBody3D
		if rb:
			var push_dir := -c.get_normal()
			push_dir.y = maxf(push_dir.y, 0.0)
			rb.apply_impulse(push_dir * PUSH, c.get_position() - rb.global_position)
