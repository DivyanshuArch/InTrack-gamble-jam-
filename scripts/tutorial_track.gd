extends CanvasLayer

@export var truck_path: NodePath
@export var zones_path: NodePath

@onready var truck: Node = get_node_or_null(truck_path)
@onready var zones_root: Node3D = get_node_or_null(zones_path)

const LESSONS := [
	{"key": "w", "prompt": "PRESS  [ W ]", "desc": "DRIVE FORWARD"},
	{"key": "steer", "prompt": "PRESS  [ A ]  OR  [ D ]", "desc": "STEER LEFT / RIGHT"},
	{"key": "lmb", "prompt": "PRESS  [ LEFT CLICK ]", "desc": "SHIFT UP FOR MORE SPEED"},
	{"key": "rmb", "prompt": "PRESS  [ RIGHT CLICK ]", "desc": "SHIFT DOWN FOR MORE POWER"},
	{"key": "space", "prompt": "PRESS  [ SPACE ]", "desc": "BOOST 11! WATCH YOUR HEAT"},
	{"key": "s", "prompt": "PRESS  [ S ]", "desc": "BRAKE / REVERSE  -  REACH THE FINISH!"},
]

var _panel: PanelContainer
var _prompt_lbl: Label
var _desc_lbl: Label
var _waiting := false
var _waiting_idx := -1
var _done_lessons: Dictionary = {}
var _started_first := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 25
	_build_ui()
	_panel.visible = false

	if zones_root:
		var children := zones_root.get_children()
		for i in children.size():
			if children[i] is Area3D:
				(children[i] as Area3D).body_entered.connect(_on_zone_entered.bind(i + 1))


func _exit_tree() -> void:
	if get_tree().paused:
		get_tree().paused = false


func _process(_delta: float) -> void:
	if not _started_first and truck and truck.get("controls_enabled"):
		_started_first = true
		_trigger_lesson(0)


func _unhandled_input(event: InputEvent) -> void:
	if not _waiting:
		return

	var lesson_key: String = LESSONS[_waiting_idx]["key"]
	var matched := false

	if lesson_key == "w" and event is InputEventKey and event.pressed:
		if event.keycode in [KEY_W, KEY_UP]:
			matched = true
	elif lesson_key == "steer" and event is InputEventKey and event.pressed:
		if event.keycode in [KEY_A, KEY_D, KEY_LEFT, KEY_RIGHT]:
			matched = true
	elif lesson_key == "lmb" and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			matched = true
			if truck and truck.has_method("set_notch"):
				truck.set_notch(int(truck.get("notch")) + 1)
	elif lesson_key == "rmb" and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			matched = true
			if truck and truck.has_method("set_notch"):
				truck.set_notch(int(truck.get("notch")) - 1)
	elif lesson_key == "space" and event is InputEventKey and event.pressed:
		if event.keycode in [KEY_SPACE, KEY_SHIFT]:
			matched = true
			if truck and truck.has_method("set_notch"):
				truck.set_notch(11)
	elif lesson_key == "s" and event is InputEventKey and event.pressed:
		if event.keycode in [KEY_S, KEY_DOWN]:
			matched = true

	if matched:
		get_viewport().set_input_as_handled()
		_complete_lesson()


func _on_zone_entered(body: Node3D, lesson_idx: int) -> void:
	if truck and body != truck:
		return
	_trigger_lesson(lesson_idx)


func _trigger_lesson(idx: int) -> void:
	if idx < 0 or idx >= LESSONS.size() or _done_lessons.has(idx):
		return
	_done_lessons[idx] = true
	_waiting = true
	_waiting_idx = idx
	_prompt_lbl.text = LESSONS[idx]["prompt"]
	_desc_lbl.text = LESSONS[idx]["desc"]
	_panel.visible = true
	get_tree().paused = true


func _complete_lesson() -> void:
	_waiting = false
	_waiting_idx = -1
	_panel.visible = false
	get_tree().paused = false
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)


func _build_ui() -> void:
	var font := ResourceLoader.load("res://assets/fonts/NimbusSansNarrow-BoldOblique.otf") as Font

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.055, 0.09, 0.82)
	style.set_content_margin_all(22)
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_panel.add_child(vbox)

	_prompt_lbl = Label.new()
	_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		_prompt_lbl.add_theme_font_override("font", font)
	_prompt_lbl.add_theme_font_size_override("font_size", 42)
	vbox.add_child(_prompt_lbl)

	_desc_lbl = Label.new()
	_desc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		_desc_lbl.add_theme_font_override("font", font)
	_desc_lbl.add_theme_font_size_override("font_size", 22)
	vbox.add_child(_desc_lbl)
