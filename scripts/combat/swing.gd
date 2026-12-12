class_name Swing
extends RefCounted
## A timed melee swing: wind-up, strike, follow-through, recover. The hit lands on the strike
## frame (advance() returns true once), and pose() bends the body through the motion.
## Slashes sweep the arm sideways and alternate direction from one swing to the next.

## windup: end of wind-up (s); strike: the moment the blow lands; total: whole swing.
## arc: half-width of a slash sweep (rad); twist: how much the torso turns with the arm.
const PROFILES := {
	"knife": {"style": "slash", "windup": 0.08, "strike": 0.10, "total": 0.30, "arc": 0.8, "twist": 0.25},
	"sword": {"style": "slash", "windup": 0.18, "strike": 0.22, "total": 0.55, "arc": 1.2, "twist": 0.45},
	"stick": {"style": "slash", "windup": 0.12, "strike": 0.16, "total": 0.38, "arc": 1.0, "twist": 0.35},
	"fist": {"style": "punch", "windup": 0.08, "strike": 0.12, "total": 0.30},
	"headbutt": {"style": "head", "windup": 0.10, "strike": 0.14, "total": 0.32},
}
const INWARD := 0.25  # rad the sweep's centre leans toward the body's middle
const FOLLOW := 0.7  # how far past centre a slash carries (share of arc)

var kind := ""
var t := 0.0
var dir := 1.0  # +1 sweeps the arm's yaw from negative to positive (right to left)
var _p := {}
var _struck := true

static func has_profile(k: String) -> bool:
	return PROFILES.has(k)

func active() -> bool:
	return kind != "" and t < _p.total

func start(k: String, sweep_dir: float) -> void:
	kind = k
	_p = PROFILES[k]
	t = 0.0
	dir = signf(sweep_dir)
	_struck = false

## Moves the swing on; true on the frame the blow lands.
func advance(delta: float) -> bool:
	if kind == "":
		return false
	t += delta
	if not _struck and t >= _p.strike:
		_struck = true
		return true
	return false

## Where the sweep is: -1 wound up, 0 at the strike, FOLLOW at the end of the follow-through,
## easing back to 0 while recovering. weight: how much the swing overrides the normal pose.
func _phase() -> Vector2:
	var w := 1.0
	var s := 0.0
	var follow_end: float = float(_p.strike) + (float(_p.total) - float(_p.strike)) * 0.45
	if t < _p.windup:
		s = -_ease(t / _p.windup)
	elif t < _p.strike:
		s = -1.0 + (t - _p.windup) / (_p.strike - _p.windup)
	elif t < follow_end:
		s = FOLLOW * _ease((t - _p.strike) / (follow_end - _p.strike))
	else:
		var r := clampf((t - follow_end) / (_p.total - follow_end), 0.0, 1.0)
		s = FOLLOW
		w = 1.0 - _ease(r)
	return Vector2(s, w)

static func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)

## Bends `pose` through the swing. arm/elbow: the working arm's pose keys; aim: view pitch
## the arm follows; low: crawling or lying (an overhead chop instead of a sideways sweep).
func pose(p: Dictionary, arm: String, elbow: String, aim: float, low: bool) -> void:
	var side := 1.0 if arm == "arm_r" else -1.0
	if not active():
		return
	var ph := _phase()
	var s := ph.x
	var w := ph.y
	match _p.style:
		"slash":
			if not p.has(arm): return
			var raise := 2.9 if low else 1.7 + clampf(aim, -0.4, 0.6)
			# centred on the body's middle line, not the shoulder, so the blow crosses the view
			var yaw: float = 0.0 if low else s * float(_p.arc) * dir + INWARD * side
			var target := Vector3(raise, yaw, 0)
			p[arm] = p[arm].lerp(target, w)
			# bent while winding up, straight through the blow, then relaxing
			var bend := lerpf(0.15, 0.6, clampf(-s, 0.0, 1.0)) if s < 0.0 else 0.15 + 0.25 * s
			p[elbow] = p.get(elbow, Vector3.ZERO).lerp(Vector3(bend, 0, 0), w)
			if p.has("torso") and not low:
				p["torso"] += Vector3(0, yaw * _p.twist, 0) * w
		"punch":
			if not p.has(arm): return
			var raise := 1.45 + clampf(aim, -0.4, 0.6)
			var pull := clampf(-s, 0.0, 1.0)  # 1 = fist drawn back
			p[arm] = p[arm].lerp(Vector3(raise - 0.9 * pull, 0, 0), w)
			p[elbow] = p.get(elbow, Vector3.ZERO).lerp(Vector3(0.05 + 1.6 * pull, 0, 0), w)
			if p.has("torso"):
				p["torso"] += Vector3(0, 0.25 * s * dir, 0) * w
		"head":
			# head back on the wind-up, driven forward through the strike, torso following
			var nod := clampf(s, -1.0, 1.0)
			if p.has("head"):
				p["head"] += Vector3(0.5 * -nod, 0, 0) * w
			if p.has("torso"):
				p["torso"] += Vector3(-0.35 * maxf(nod, 0.0) + 0.15 * maxf(-nod, 0.0), 0, 0) * w
