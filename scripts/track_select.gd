extends Control

const TrackRecords := preload("res://scripts/track_records.gd")

@export var main_menu_scene := "res://scens/main_menu.tscn"
@export var loading_scene := "res://scens/loading.tscn"

@onready var list_box: VBoxContainer = $Margin/Layout/TrackList
@onready var back_btn: Button = $Margin/Layout/BackButton


func _ready() -> void:
	Engine.time_scale = 1.0
	_populate_tracks()
	if back_btn:
		back_btn.pressed.connect(_on_back)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_on_back()


func _populate_tracks() -> void:
	if not list_box:
		return
	for child in list_box.get_children():
		child.queue_free()

	var font := ResourceLoader.load("res://assets/fonts/NimbusSansNarrow-BoldOblique.otf") as Font
	var first_btn: Button = null

	for i in TrackRecords.TRACKS.size():
		var info: Dictionary = TrackRecords.TRACKS[i]
		var path: String = info["path"]
		var unlocked := TrackRecords.is_track_unlocked(path)
		var best := TrackRecords.get_best_time(path)
		var status_str := ("BEST %.2f S" % best) if best > 0.0 else "NO RECORD"
		if not unlocked:
			status_str = "LOCKED"

		var btn := Button.new()
		btn.text = "%s   -   %s" % [info["name"], status_str]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.flat = true
		btn.disabled = not unlocked
		if font:
			btn.add_theme_font_override("font", font)
		btn.add_theme_font_size_override("font_size", 32)
		if unlocked:
			btn.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
			btn.add_theme_color_override("font_focus_color", Color(1, 1, 1, 1.0))
			btn.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1.0))
			btn.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 0.85))
			btn.pressed.connect(_on_track_selected.bind(path))
			if not first_btn:
				first_btn = btn
		else:
			btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.28))
		list_box.add_child(btn)

	if first_btn:
		first_btn.grab_focus()


func _on_track_selected(track_path: String) -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)
	TrackRecords.pending_track_path = track_path
	get_tree().change_scene_to_file(loading_scene)


func _on_back() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 0.9)
	get_tree().change_scene_to_file(main_menu_scene)
