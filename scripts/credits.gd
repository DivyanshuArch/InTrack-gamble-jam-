extends Control

const STUDIO_URL := "https://mithilagames.com"

@export var main_menu_scene := "res://scens/main_menu.tscn"

@onready var studio_btn: Button = get_node_or_null("Margin/Layout/StudioBtn")
@onready var back_btn: Button = $Margin/Layout/BackButton


func _ready() -> void:
	Engine.time_scale = 1.0
	if studio_btn:
		studio_btn.pressed.connect(_on_studio_link)
	if back_btn:
		back_btn.grab_focus()
		back_btn.pressed.connect(_on_back)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_on_back()


func _on_studio_link() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 1.0)
	OS.shell_open(STUDIO_URL)


func _on_back() -> void:
	var am := get_node_or_null("/root/AudioManager")
	if am:
		am.call("play_sfx", "res://assets/audio/sfx_ui_click.wav", -4.0, 0.9)
	get_tree().change_scene_to_file(main_menu_scene)
