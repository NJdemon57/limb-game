class_name Hud
extends CanvasLayer
## Shows which limbs are left, the movement mode, the held item and the controls.

const LAYOUT := {
	"head": Rect2(22, 0, 26, 26), "torso": Rect2(17, 28, 36, 44),
	"arm_l": Rect2(2, 28, 13, 40), "arm_r": Rect2(55, 28, 13, 40),
	"leg_l": Rect2(19, 74, 15, 46), "leg_r": Rect2(36, 74, 15, 46),
}
const MODE_NAMES := ["Walking", "Hopping", "Crawling", "Wriggling"]

var target: Node   # anything with .body (LimbBody) and .hands (Hands)
var _rects := {}
var _status: Label
var fps_label: Label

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
	help.text = "WASD move · Space jump · Mouse look (click to capture, Esc to release)\nLMB attack/shoot · E pick up · Q drop\nDebug: 1/2 cut left/right arm · 3/4 cut left/right leg · 5 cut head · K die · R reset"
	help.add_theme_font_size_override("font_size", 13)
	help.anchor_top = 1.0
	help.anchor_bottom = 1.0
	help.offset_left = 20
	help.offset_top = -70
	add_child(help)
	var cross := Label.new()
	cross.text = "+"
	cross.set_anchors_preset(Control.PRESET_CENTER)
	add_child(cross)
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
	for l in _rects:
		_rects[l].color = Color(0.85, 0.85, 0.85, 0.85) if b.has_limb(l) else Color(0.8, 0.1, 0.1, 0.6)
	var held := "nothing"
	if target.hands.held:
		held = target.hands.held.id
	_status.text = ("DEAD (press R)" if not b.alive else MODE_NAMES[b.locomotion_mode()]) + "\nHolding: " + held
