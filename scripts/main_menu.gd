extends Control

const TrackRecords := preload("res://scripts/track_records.gd")
const LeaderboardClient := preload("res://scripts/leaderboard_client.gd")

@export var track_select_scene := "res://scens/track_select.tscn"
@export var settings_scene := "res://scens/settings.tscn"
@export var leaderboard_scene := "res://scens/leaderboard.tscn"
@export var credits_scene := "res://scens/credits.tscn"
@export var loading_scene := "res://scens/loading.tscn"

@onready var play_btn: Button = $Margin/MenuButtons/PlayButton
@onready var settings_btn: Button = get_node_or_null("Margin/MenuButtons/SettingsButton")
@onready var leaderboard_btn: Button = get_node_or_null("Margin/MenuButtons/LeaderboardButton")
@onready var credits_btn: Button = get_node_or_null("Margin/MenuButtons/CreditsButton")
@onready var quit_btn: Button = $Margin/MenuButtons/QuitButton
@onready var turntable: Node3D = get_node_or_null("MenuViewportContainer/MenuViewport/Turntable")
@onready var cam: Camera3D = get_node_or_null("MenuViewportContainer/MenuViewport/Camera3D")

var _t := 0.0
var _base_cam_pos := Vector3.ZERO
var _lb_rows: VBoxContainer
var _lb_status: Label
var _lb_track_lbl: Label
var _lb_tracks: Array[Dictionary] = []
var _lb_track_idx := 0
var _lb_req: HTTPRequest = null
var _name_overlay: Control


func _ready() -> void:
	Engine.time_scale = 1.0
	if cam:
		_base_cam_pos = cam.position
	if play_btn:
		play_btn.grab_focus()
		play_btn.pressed.connect(_on_play)
	if settings_btn:
		settings_btn.pressed.connect(_on_settings)
	if leaderboard_btn:
		leaderboard_btn.pressed.connect(_on_leaderboard)
	if credits_btn:
		credits_btn.pressed.connect(_on_credits)
	if quit_btn:
		quit_btn.pressed.connect(_on_quit)

	_build_mini_leaderboard()
	if not LeaderboardClient.has_player_name():
		_show_name_prompt()


func _process(delta: float) -> void:
	_t += delta
	if turntable:
		turntable.rotation.y += delta * 0.35
	if cam:
		cam.position.x = _base_cam_pos.x + sin(_t * 0.6) * 0.14
		cam.position.y = _base_cam_pos.y + cos(_t * 0.8) * 0.05


func _build_mini_leaderboard() -> void:
	_lb_tracks.clear()
	for t in TrackRecords.TRACKS:
		if String(t.get("id", "")) != "tutorial":
			_lb_tracks.append(t)
	var last_id := LeaderboardClient.get_last_track_id()
	for i in _lb_tracks.size():
		if _lb_tracks[i]["id"] == last_id:
			_lb_track_idx = i
			break

	var font := ResourceLoader.load("res://assets/fonts/NimbusSansNarrow-BoldOblique.otf") as Font
	var margin := get_node_or_null("Margin") as MarginContainer
	if not margin:
		return

	var panel := VBoxContainer.new()
	panel.name = "MiniLeaderboard"
	panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	panel.add_theme_constant_override("separation", 6)

	var head_row := HBoxContainer.new()
	head_row.add_theme_constant_override("separation", 8)
	panel.add_child(head_row)

	var prev_b := Button.new()
	prev_b.text = "<"
	prev_b.flat = true
	if font:
		prev_b.add_theme_font_override("font", font)
	prev_b.add_theme_font_size_override("font_size", 20)
	prev_b.pressed.connect(_cycle_mini_lb.bind(-1))
	head_row.add_child(prev_b)

	_lb_track_lbl = Label.new()
	_lb_track_lbl.custom_minimum_size = Vector2(160, 0)
	_lb_track_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		_lb_track_lbl.add_theme_font_override("font", font)
	_lb_track_lbl.add_theme_font_size_override("font_size", 20)
	_lb_track_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
	head_row.add_child(_lb_track_lbl)

	var next_b := Button.new()
	next_b.text = ">"
	next_b.flat = true
	if font:
		next_b.add_theme_font_override("font", font)
	next_b.add_theme_font_size_override("font_size", 20)
	next_b.pressed.connect(_cycle_mini_lb.bind(1))
	head_row.add_child(next_b)

	_lb_status = Label.new()
	_lb_status.text = "LOADING..."
	_lb_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	if font:
		_lb_status.add_theme_font_override("font", font)
	_lb_status.add_theme_font_size_override("font_size", 16)
	_lb_status.add_theme_color_override("font_color", Color(1, 1, 1, 0.45))
	panel.add_child(_lb_status)

	_lb_rows = VBoxContainer.new()
	_lb_rows.add_theme_constant_override("separation", 3)
	panel.add_child(_lb_rows)

	margin.add_child(panel)
	_refresh_mini_lb()


func _cycle_mini_lb(dir: int) -> void:
	if _lb_tracks.is_empty():
		return
	_lb_track_idx = posmod(_lb_track_idx + dir, _lb_tracks.size())
	_refresh_mini_lb()


func _refresh_mini_lb() -> void:
	if _lb_req and is_instance_valid(_lb_req):
		_lb_req.queue_free()
		_lb_req = null
	for ch in _lb_rows.get_children():
		ch.queue_free()
	if _lb_tracks.is_empty():
		return
	var info: Dictionary = _lb_tracks[_lb_track_idx]
	_lb_track_lbl.text = info["name"]
	_lb_status.text = "LOADING..."
	_lb_status.visible = true
	_lb_req = LeaderboardClient.fetch_scores(self, info["id"], func(ok: bool, entries: Array, player_rank: int, total: int) -> void:
		_lb_req = null
		if not is_inside_tree():
			return
		for ch in _lb_rows.get_children():
			ch.queue_free()
		if not ok:
			_lb_status.text = "OFFLINE"
			_lb_status.visible = true
			return
		if entries.is_empty():
			_lb_status.text = "NO SCORES YET"
			_lb_status.visible = true
			return
		_lb_status.visible = false
		var font := ResourceLoader.load("res://assets/fonts/NimbusSansNarrow-BoldOblique.otf") as Font
		var me := LeaderboardClient.get_player_name().to_lower()
		var limit := mini(5, entries.size())
		for i in limit:
			var e: Dictionary = entries[i]
			var e_name := String(e.get("name", "PLAYER"))
			var is_me := e_name.strip_edges().to_lower() == me
			var lbl := Label.new()
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			lbl.text = "%d. %s  %.2f S" % [i + 1, e_name, float(e.get("time", 0.0))]
			if font:
				lbl.add_theme_font_override("font", font)
			lbl.add_theme_font_size_override("font_size", 18)
			lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1.0 if is_me else (0.88 if i == 0 else 0.6)))
			_lb_rows.add_child(lbl)
		var rank_lbl := Label.new()
		rank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		rank_lbl.text = ("YOU: #%d / %d" % [player_rank, total]) if player_rank > 0 else "YOU: UNRANKED"
		if font:
			rank_lbl.add_theme_font_override("font", font)
		rank_lbl.add_theme_font_size_override("font_size", 17)
		rank_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
		_lb_rows.add_child(rank_lbl)
	)


func _show_name_prompt() -> void:
	var font := ResourceLoader.load("res://assets/fonts/NimbusSansNarrow-BoldOblique.otf") as Font
	_name_overlay = ColorRect.new()
	_name_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name_overlay.color = Color(0.04, 0.035, 0.06, 0.88)
	add_child(_name_overlay)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_name_overlay.add_child(center)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var title := Label.new()
	title.text = "ENTER YOUR NAME"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		title.add_theme_font_override("font", font)
	title.add_theme_font_size_override("font_size", 36)
	box.add_child(title)

	var edit := LineEdit.new()
	edit.custom_minimum_size = Vector2(280, 42)
	edit.placeholder_text = "PLAYER"
	edit.max_length = 16
	edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		edit.add_theme_font_override("font", font)
	edit.add_theme_font_size_override("font_size", 24)
	box.add_child(edit)

	var status_lbl := Label.new()
	status_lbl.text = ""
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if font:
		status_lbl.add_theme_font_override("font", font)
	status_lbl.add_theme_font_size_override("font_size", 18)
	status_lbl.add_theme_color_override("font_color", Color(1, 0.45, 0.35, 0.95))
	box.add_child(status_lbl)

	var ok_btn := Button.new()
	ok_btn.text = "START"
	ok_btn.custom_minimum_size = Vector2(140, 40)
	ok_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if font:
		ok_btn.add_theme_font_override("font", font)
	ok_btn.add_theme_font_size_override("font_size", 24)
	box.add_child(ok_btn)

	var checking := [false]
	var confirm := func() -> void:
		if checking[0]:
			return
		var candidate := edit.text.strip_edges().left(16)
		if candidate.is_empty():
			status_lbl.text = "ENTER A NAME"
			return
		checking[0] = true
		ok_btn.disabled = true
		status_lbl.text = "CHECKING..."
		LeaderboardClient.check_name_exists(self, candidate, func(ok: bool, exists: bool) -> void:
			checking[0] = false
			if not is_inside_tree() or not _name_overlay:
				return
			ok_btn.disabled = false
			if ok and exists:
				status_lbl.text = "NAME ALREADY TAKEN"
				edit.grab_focus()
				return
			LeaderboardClient.set_player_name(candidate)
			_name_overlay.queue_free()
			_name_overlay = null
			if play_btn:
				play_btn.grab_focus()
		)

	ok_btn.pressed.connect(confirm)
	edit.text_submitted.connect(func(_t: String) -> void: confirm.call())
	edit.grab_focus()


func _on_play() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)
	get_tree().change_scene_to_file(track_select_scene)


func _on_settings() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)
	get_tree().change_scene_to_file(settings_scene)


func _on_leaderboard() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)
	get_tree().change_scene_to_file(leaderboard_scene)


func _on_credits() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)
	get_tree().change_scene_to_file(credits_scene)


func _on_quit() -> void:
	get_tree().quit()
