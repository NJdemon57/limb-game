class_name LightFlicker
extends Node
## Makes its parent Light3D (and an optional glowing material) flicker like a failing lamp:
## mostly on, with short random dropouts and stutters.

var base_energy := 1.0
var glow_mat: StandardMaterial3D
var glow_energy := 2.0
var rng := RandomNumberGenerator.new()
var _t := 0.0
var _off := 0.0

func _ready() -> void:
	var l := get_parent() as Light3D
	if l:
		base_energy = l.light_energy
	if glow_mat:
		glow_energy = glow_mat.emission_energy_multiplier

func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		var r := rng.randf()
		if r < 0.25:
			_off = rng.randf_range(0.04, 0.15)  # a quick stutter
		elif r < 0.32:
			_off = rng.randf_range(0.4, 1.4)    # a longer blackout
		else:
			_off = 0.0
		_t = rng.randf_range(0.05, 1.8) if _off == 0.0 else _off
	var on := 1.0 if _off == 0.0 else rng.randf_range(0.0, 0.15)
	var l := get_parent() as Light3D
	if l:
		l.light_energy = base_energy * on
	if glow_mat:
		glow_mat.emission_energy_multiplier = glow_energy * on
