extends Control

const LeaderboardClient := preload("res://scripts/leaderboard_client.gd")

@export var main_menu_scene := "res://scens/main_menu.tscn"

@onready var name_edit: LineEdit = get_node_or_null("Margin/Layout/Rows/NameRow/NameEdit")
@onready var master_slider: HSlider = $Margin/Layout/Rows/MasterRow/MasterSlider
@onready var master_pct: Label = $Margin/Layout/Rows/MasterRow/MasterPct
@onready var music_slider: HSlider = $Margin/Layout/Rows/MusicRow/MusicSlider
@onready var music_pct: Label = $Margin/Layout/Rows/MusicRow/MusicPct
@onready var music_mute_btn: Button = $Margin/Layout/Rows/MusicRow/MusicMute
@onready var sfx_slider: HSlider = $Margin/Layout/Rows/SfxRow/SfxSlider
@onready var sfx_pct: Label = $Margin/Layout/Rows/SfxRow/SfxPct
@onready var sfx_mute_btn: Button = $Margin/Layout/Rows/SfxRow/SfxMute
@onready var fullscreen_btn: Button = $Margin/Layout/Rows/DisplayRow/FullscreenBtn
@onready var back_btn: Button = $Margin/Layout/BackButton


func _ready() -> void:
	Engine.time_scale = 1.0
	var am := get_node_or_null("/root/AudioManager")
	if am:
		master_slider.value = float(am.get("master_volume")) * 100.0
		music_slider.value = float(am.get("music_volume")) * 100.0
		sfx_slider.value = float(am.get("sfx_volume")) * 100.0
		_sync_mute_buttons(bool(am.get("music_muted")), bool(am.get("sfx_muted")))

	_update_pct_labels()
	_sync_fullscreen_btn()

	if name_edit:
		name_edit.text = LeaderboardClient.get_player_name()
		name_edit.text_changed.connect(_on_name_changed)

	master_slider.value_changed.connect(_on_master_changed)
	music_slider.value_changed.connect(_on_music_changed)
	sfx_slider.value_changed.connect(_on_sfx_changed)
	music_mute_btn.pressed.connect(_on_music_mute_pressed)
	sfx_mute_btn.pressed.connect(_on_sfx_mute_pressed)
	fullscreen_btn.pressed.connect(_on_fullscreen_pressed)
	back_btn.pressed.connect(_on_back)
	master_slider.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_on_back()


func _on_name_changed(new_text: String) -> void:
	LeaderboardClient.set_player_name(new_text)


func _on_master_changed(val: float) -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("set_master_volume", val / 100.0)
	_update_pct_labels()


func _on_music_changed(val: float) -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("set_music_volume", val / 100.0)
	_update_pct_labels()


func _on_sfx_changed(val: float) -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("set_sfx_volume", val / 100.0)
	_update_pct_labels()


func _on_music_mute_pressed() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		var next_muted := not bool(am.get("music_muted"))
		am.call("set_music_muted", next_muted)
		_sync_mute_buttons(next_muted, bool(am.get("sfx_muted")))
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)


func _on_sfx_mute_pressed() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		var next_muted := not bool(am.get("sfx_muted"))
		am.call("set_sfx_muted", next_muted)
		_sync_mute_buttons(bool(am.get("music_muted")), next_muted)
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)


func _on_fullscreen_pressed() -> void:
	var mode := DisplayServer.window_get_mode()
	if mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	else:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_sync_fullscreen_btn()
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)


func _update_pct_labels() -> void:
	master_pct.text = "%d%%" % roundi(master_slider.value)
	music_pct.text = "%d%%" % roundi(music_slider.value)
	sfx_pct.text = "%d%%" % roundi(sfx_slider.value)


func _sync_mute_buttons(m_muted: bool, s_muted: bool) -> void:
	music_mute_btn.text = "MUTED" if m_muted else "ON"
	sfx_mute_btn.text = "MUTED" if s_muted else "ON"


func _sync_fullscreen_btn() -> void:
	var is_fs := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
	fullscreen_btn.text = "ON" if is_fs else "OFF"


func _on_back() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 0.9)
	get_tree().change_scene_to_file(main_menu_scene)
