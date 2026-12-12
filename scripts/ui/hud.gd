class_name Hud
extends CanvasLayer
## Shows which limbs are left, the movement mode, the held item and the controls.

const LAYOUT := {
	"head": Rect2(22, 0, 26, 26), "torso": Rect2(17, 28, 36, 44),
	"arm_l": Rect2(2, 28, 13, 40), "arm_r": Rect2(55, 28, 13, 40),
	"leg_l": Rect2(19, 74, 15, 46), "leg_r": Rect2(36, 74, 15, 46),
}
const MODE_NAMES := ["Walking", "Hopping", "Crawling", "Wriggling"]
const WHOLE_COLOR := Color(0.85, 0.85, 0.85, 0.85)
const WOUND_COLOR := Color(0.9, 0.6, 0.6, 0.85)
const STUMP_COLOR := Color(1.0, 0.55, 0.1, 0.85)
const GONE_COLOR := Color(0.8, 0.1, 0.1, 0.6)
const STAMINA_COLOR := Color(0.85, 0.85, 0.8, 0.9)
const EXHAUSTED_COLOR := Color(1.0, 0.55, 0.1, 0.9)
const STAMINA_WIDTH := 240.0

var target: Node   # anything with .body (LimbBody) and .hands (Hands)
var _rects := {}
var _status: Label
var _cross: Label
var fps_label: Label
var stamina_bar: ColorRect   # background; hidden while stamina is full
var stamina_fill: ColorRect

func _ready() -> void:
	var panel := Control.new()
	panel.position = Vector2(20, 20)
	add_child(panel)
	for l in LAYOUT:
		var r := ColorRect.new()
		r.position = LAYOUT[l].position
		r.size = LAYOUT[l].size
		panel.add_child(r)
		_rects[l] = r
	_status = Label.new()
	_status.position = Vector2(90, 0)
	panel.add_child(_status)
	var help := Label.new()
	help.text = "WASD move · Shift run · Space jump · C crouch · V first/third person · T reload · Mouse look (click to capture, Esc to release)\nLMB attack/shoot · RMB aim · E pick up · Q drop\nDebug: 1/2 cut left/right arm · 3/4 cut left/right leg · 5 cut head · K die · R reset"
	help.add_theme_font_size_override("font_size", 13)
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_left = 20
	help.offset_top = -70
	add_child(help)
	_cross = Label.new()
	_cross.text = "+"
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	add_child(_cross)
	stamina_bar = ColorRect.new()
	stamina_bar.color = Color(0, 0, 0, 0.45)
	stamina_bar.anchor_left = 0.5
	stamina_bar.anchor_right = 0.5
	stamina_bar.anchor_top = 1.0
	stamina_bar.anchor_bottom = 1.0
	stamina_bar.offset_left = -STAMINA_WIDTH / 2
	stamina_bar.offset_right = STAMINA_WIDTH / 2
	stamina_bar.offset_top = -96
	stamina_bar.offset_bottom = -90
	stamina_bar.visible = false
	add_child(stamina_bar)
	stamina_fill = ColorRect.new()
	stamina_fill.size = Vector2(STAMINA_WIDTH, 6)
	stamina_bar.add_child(stamina_fill)
	fps_label = Label.new()
	fps_label.text = "FPS --"
	fps_label.anchor_left = 1.0
	fps_label.anchor_right = 1.0
	fps_label.offset_left = -90
	fps_label.offset_top = 10
	add_child(fps_label)

func _process(_d: float) -> void:
	fps_label.text = "FPS %d" % Engine.get_frames_per_second()
	if target == null or not is_instance_valid(target):
		return
	var b: LimbBody = target.body
	_update_stamina()
	for l in _rects:
		_rects[l].color = limb_color(l)
	var held := "nothing"
	if target.hands.held:
		held = target.hands.held.id
		var g := GunData.by_id(held)
		if g:
			held = "%s %d/%d" % [g.display_name, target.hands.held.ammo, g.mag]
			if "gun" in target and target.gun.reloading > 0.0:
				held += " (reloading)"
	# aiming down the sights in first person: the sights are the crosshair
	_cross.visible = not ("gun" in target and target.get("first_person") and target.gun.ads > 0.5)
	var mode_name: String = "Crouching" if target.get("crouching") else MODE_NAMES[b.locomotion_mode()]
	_status.text = ("DEAD (press R)" if not b.alive else mode_name) + "\nHolding: " + held

func crosshair() -> Label:
	return _cross

## Whole (light), wounded (redder the more voxels are lost), stump (orange) or gone (red).
func limb_color(l: String) -> Color:
	var b: LimbBody = target.body
	if not b.is_attached(l) or (l in LimbBody.VITAL and not b.has_limb(l)):
		return GONE_COLOR
	if b.state(l) == LimbBody.State.STUMP:
		return STUMP_COLOR
	var vp: VoxelPart = target.rig.voxel_part(l) if "rig" in target else null
	if vp == null:
		return GONE_COLOR if b.alive else WHOLE_COLOR
	var cells := vp.grid.count()
	var full := vp.grid.size.x * vp.grid.size.y * vp.grid.size.z
	var lvp: VoxelPart = target.rig.lower_voxel_part(l)
	if lvp:
		cells += lvp.grid.count()
		full += lvp.grid.size.x * lvp.grid.size.y * lvp.grid.size.z
	var lost := 1.0 - float(cells) / float(full)
	if l in LimbBody.VITAL:
		lost = maxf(lost, 1.0 - b.hp(l) / b.max_hp[l])
	return WHOLE_COLOR.lerp(WOUND_COLOR, clampf(lost * 3.0, 0.0, 1.0))

func _update_stamina() -> void:
	var st: Stamina = target.stamina if "stamina" in target else null
	if st == null:
		stamina_bar.visible = false
		return
	stamina_bar.visible = st.value < Stamina.MAX
	stamina_fill.size = Vector2(STAMINA_WIDTH * st.value / Stamina.MAX, 6)
	stamina_fill.color = EXHAUSTED_COLOR if st.exhausted else STAMINA_COLOR
