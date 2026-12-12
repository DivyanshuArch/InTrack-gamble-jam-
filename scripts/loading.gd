extends Control

const TrackRecords := preload("res://scripts/track_records.gd")

@export var target_scene := "res://scens/test.tscn"
@export var min_load_time := 0.6

@onready var pct_label: Label = $Margin/BottomRight/PctGroup/PctValue


var _elapsed := 0.0
var _display_pct := 0.0
var _switching := false


func _ready() -> void:
	if not TrackRecords.pending_track_path.is_empty():
		target_scene = TrackRecords.pending_track_path
	ResourceLoader.load_threaded_request(target_scene)


func _process(delta: float) -> void:
	if _switching:
		return

	_elapsed += delta
	var progress := []
	var status := ResourceLoader.load_threaded_get_status(target_scene, progress)
	var raw_pct := float(progress[0]) * 100.0 if progress.size() > 0 else 0.0
	if status == ResourceLoader.THREAD_LOAD_LOADED:
		raw_pct = 100.0

	var time_cap := clampf(_elapsed / maxf(min_load_time, 0.05), 0.0, 1.0) * 100.0
	_display_pct = lerpf(_display_pct, minf(raw_pct, time_cap), minf(1.0, delta * 12.0))

	if pct_label:
		pct_label.text = str(roundi(_display_pct))


	if status == ResourceLoader.THREAD_LOAD_LOADED and _elapsed >= min_load_time and _display_pct >= 98.5:
		_switching = true
		var packed := ResourceLoader.load_threaded_get(target_scene) as PackedScene
		if packed:
			get_tree().change_scene_to_packed(packed)
		else:
			get_tree().change_scene_to_file(target_scene)
