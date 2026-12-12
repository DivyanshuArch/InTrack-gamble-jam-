extends Control

@export var next_scene := "res://scens/main_menu.tscn"
@export var hold_time := 1.4

@onready var logo: Control = $Center


var _done := false


func _ready() -> void:
	logo.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(logo, "modulate:a", 1.0, 0.4)
	tween.tween_interval(hold_time)
	tween.tween_property(logo, "modulate:a", 0.0, 0.35)
	tween.tween_callback(_go_next)



func _unhandled_input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		_go_next()
	elif event is InputEventMouseButton and event.pressed:
		_go_next()


func _go_next() -> void:
	if _done:
		return
	_done = true
	get_tree().change_scene_to_file(next_scene)
