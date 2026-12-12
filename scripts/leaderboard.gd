extends Control

const TrackRecords := preload("res://scripts/track_records.gd")
const LeaderboardClient := preload("res://scripts/leaderboard_client.gd")

@export var main_menu_scene := "res://scens/main_menu.tscn"

@onready var track_label: Label = $Margin/Layout/TrackBar/TrackName
@onready var prev_btn: Button = $Margin/Layout/TrackBar/PrevBtn
@onready var next_btn: Button = $Margin/Layout/TrackBar/NextBtn
@onready var status_label: Label = $Margin/Layout/StatusLabel
@onready var rows_box: VBoxContainer = $Margin/Layout/Rows
@onready var back_btn: Button = $Margin/Layout/BackButton

var _track_idx := 0
var _tracks: Array[Dictionary] = []
var _active_req: HTTPRequest = null


func _ready() -> void:
	Engine.time_scale = 1.0
	for t in TrackRecords.TRACKS:
		if String(t.get("id", "")) != "tutorial":
			_tracks.append(t)

	var last_id := LeaderboardClient.get_last_track_id()
	for i in _tracks.size():
		if _tracks[i]["id"] == last_id:
			_track_idx = i
			break

	if prev_btn:
		prev_btn.pressed.connect(_cycle_track.bind(-1))
	if next_btn:
		next_btn.pressed.connect(_cycle_track.bind(1))
	if back_btn:
		back_btn.pressed.connect(_on_back)
	_load_current_track()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_on_back()
		elif event.keycode == KEY_LEFT:
			_cycle_track(-1)
		elif event.keycode == KEY_RIGHT:
			_cycle_track(1)


func _cycle_track(dir: int) -> void:
	if _tracks.is_empty():
		return
	_track_idx = posmod(_track_idx + dir, _tracks.size())
	_load_current_track()


func _load_current_track() -> void:
	if _active_req and is_instance_valid(_active_req):
		_active_req.queue_free()
		_active_req = null

	for ch in rows_box.get_children():
		ch.queue_free()

	if _tracks.is_empty():
		return

	var info: Dictionary = _tracks[_track_idx]
	track_label.text = info["name"]
	status_label.text = "LOADING..."
	status_label.visible = true

	var track_id: String = info["id"]
	_active_req = LeaderboardClient.fetch_scores(self, track_id, func(ok: bool, entries: Array, player_rank: int, total: int) -> void:
		_active_req = null
		if not is_inside_tree():
			return
		_render_entries(ok, entries, player_rank, total)
	)


func _render_entries(ok: bool, entries: Array, player_rank: int, total: int) -> void:
	for ch in rows_box.get_children():
		ch.queue_free()

	if not ok:
		status_label.text = "COULD NOT LOAD SCORES"
		status_label.visible = true
		return

	if entries.is_empty():
		status_label.text = "NO SCORES YET"
		status_label.visible = true
		return

	status_label.visible = false
	var font := ResourceLoader.load("res://assets/fonts/NimbusSansNarrow-BoldOblique.otf") as Font
	var me := LeaderboardClient.get_player_name().to_lower()
	for i in entries.size():
		var e: Dictionary = entries[i]
		var e_name := String(e.get("name", "PLAYER"))
		var is_me := e_name.strip_edges().to_lower() == me
		var lbl := Label.new()
		lbl.text = "%d.   %s   -   %.2f S" % [i + 1, e_name, float(e.get("time", 0.0))]
		if font:
			lbl.add_theme_font_override("font", font)
		lbl.add_theme_font_size_override("font_size", 24)
		lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1.0 if is_me else (0.9 if i == 0 else 0.65)))
		rows_box.add_child(lbl)

	var rank_lbl := Label.new()
	rank_lbl.text = ("YOU: #%d / %d" % [player_rank, total]) if player_rank > 0 else "YOU: UNRANKED"
	if font:
		rank_lbl.add_theme_font_override("font", font)
	rank_lbl.add_theme_font_size_override("font_size", 22)
	rank_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	rows_box.add_child(rank_lbl)


func _on_back() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 0.9)
	get_tree().change_scene_to_file(main_menu_scene)
