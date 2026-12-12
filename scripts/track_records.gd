extends RefCounted

const SAVE_PATH := "user://track_records.cfg"
const SECTION := "best_times"

const TRACKS := [
	{
		"id": "tutorial",
		"name": "00 TUTORIAL",
		"desc": "LEARN DRIVE, GEARS & BOOST",
		"path": "res://tracks/track_00_tutorial.tscn",
	},
	{
		"id": "sprint",
		"name": "01 SPRINT",
		"desc": "BUMPS & CORNER RAMP",
		"path": "res://tracks/track_01_sprint.tscn",
	},
	{
		"id": "loop",
		"name": "02 LOOP",
		"desc": "LOOP-DE-LOOP & MEGA LAUNCH",
		"path": "res://tracks/track_02_loop.tscn",
	},
	{
		"id": "circuit",
		"name": "03 CIRCUIT",
		"desc": "DOUBLE LOOP CANYON",
		"path": "res://tracks/track_03_circuit.tscn",
	},
	{
		"id": "rollercoaster",
		"name": "04 ROLLERCOASTER",
		"desc": "DIPS, HILLS & HAIRPIN",
		"path": "res://tracks/track_04_rollercoaster.tscn",
	},
	{
		"id": "apex",
		"name": "05 APEX GAUNTLET",
		"desc": "SWEEPING CORNERS & CLIMBS",
		"path": "res://tracks/track_05_apex.tscn",
	},
]

static var pending_track_path: String = "res://tracks/track_01_sprint.tscn"


static func get_best_time(track_path: String) -> float:
	if track_path.is_empty():
		return -1.0
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return -1.0
	return float(cfg.get_value(SECTION, track_path, -1.0))


static func save_best_time(track_path: String, elapsed: float) -> bool:
	if track_path.is_empty() or elapsed <= 0.0:
		return false
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	var prev := float(cfg.get_value(SECTION, track_path, -1.0))
	var is_new := prev < 0.0 or elapsed < prev
	if is_new:
		cfg.set_value(SECTION, track_path, elapsed)
		cfg.save(SAVE_PATH)
	return is_new


static func get_next_track(current_path: String) -> String:
	for i in TRACKS.size():
		if TRACKS[i]["path"] == current_path:
			if i + 1 < TRACKS.size():
				return TRACKS[i + 1]["path"]
			return ""
	return TRACKS[1]["path"] if TRACKS.size() > 1 else ""


static func get_track_info(track_path: String) -> Dictionary:
	for t in TRACKS:
		if t["path"] == track_path:
			return t
	return {}


static func is_track_unlocked(track_path: String) -> bool:
	for i in TRACKS.size():
		if TRACKS[i]["path"] == track_path:
			if i == 0:
				return true
			return get_best_time(TRACKS[i - 1]["path"]) > 0.0
	return false


static func _ghost_file_path(track_path: String) -> String:
	var safe := track_path.get_file().get_basename()
	return "user://ghost_%s.json" % safe


static func save_ghost(track_path: String, samples: Array) -> void:
	if track_path.is_empty() or samples.size() < 2:
		return
	var f := FileAccess.open(_ghost_file_path(track_path), FileAccess.WRITE)
	if not f:
		return
	f.store_string(JSON.stringify(samples))


static func load_ghost(track_path: String) -> Array:
	if track_path.is_empty():
		return []
	var p := _ghost_file_path(track_path)
	if not FileAccess.file_exists(p):
		return []
	var f := FileAccess.open(p, FileAccess.READ)
	if not f:
		return []
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Array:
		return parsed
	return []
