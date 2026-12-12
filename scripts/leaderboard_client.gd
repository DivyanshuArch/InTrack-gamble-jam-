extends RefCounted

const API_URL := "https://script.google.com/macros/s/AKfycbzvICGIjK-KoiA-m9x-izTo0WwDZ09Y1nYgD8x3BZCwYBnbdUt1XUvw2X96ZPnD9oUq9w/exec"
const SETTINGS_PATH := "user://settings.cfg"


static func has_player_name() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return false
	return not String(cfg.get_value("player", "name", "")).strip_edges().is_empty()


static func get_player_name() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return "PLAYER"
	var n := String(cfg.get_value("player", "name", "PLAYER")).strip_edges()
	return n.left(16) if not n.is_empty() else "PLAYER"


static func set_player_name(new_name: String) -> void:
	var clean := new_name.strip_edges().left(16)
	if clean.is_empty():
		clean = "PLAYER"
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("player", "name", clean)
	cfg.save(SETTINGS_PATH)


static func get_last_track_id() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return "sprint"
	var tid := String(cfg.get_value("player", "last_track_id", "sprint")).strip_edges()
	if tid.is_empty() or tid == "tutorial":
		return "sprint"
	return tid


static func set_last_track_id(track_id: String) -> void:
	if track_id.is_empty() or track_id == "tutorial":
		return
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	cfg.set_value("player", "last_track_id", track_id)
	cfg.save(SETTINGS_PATH)


static func check_name_exists(parent: Node, candidate: String, on_done: Callable) -> void:
	var clean := candidate.strip_edges().to_lower()
	if API_URL.is_empty() or not parent or clean.is_empty():
		on_done.call(true, false)
		return
	var req := HTTPRequest.new()
	req.timeout = 8.0
	parent.add_child(req)
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
			on_done.call(false, false)
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		var exists := false
		if parsed is Dictionary and parsed.get("ok", false) and parsed.get("entries") is Array:
			for e in parsed["entries"]:
				if e is Dictionary and String(e.get("name", "")).strip_edges().to_lower() == clean:
					exists = true
					break
		on_done.call(true, exists)
	)
	req.request("%s?limit=100" % API_URL)


static func submit_score(parent: Node, track_id: String, elapsed: float) -> void:
	if API_URL.is_empty() or not parent or track_id.is_empty() or elapsed <= 0.0:
		return
	var req := HTTPRequest.new()
	req.timeout = 10.0
	parent.add_child(req)
	req.request_completed.connect(func(_result: int, _code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
		req.queue_free()
	)
	var url := "%s?action=submit&track=%s&name=%s&time=%.2f" % [
		API_URL,
		track_id.uri_encode(),
		get_player_name().uri_encode(),
		elapsed,
	]
	req.request(url)


static func fetch_scores(parent: Node, track_id: String, on_done: Callable) -> HTTPRequest:
	if API_URL.is_empty() or not parent:
		on_done.call(false, [], -1, 0)
		return null
	var req := HTTPRequest.new()
	req.timeout = 10.0
	parent.add_child(req)
	req.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
		req.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
			on_done.call(false, [], -1, 0)
			return
		var parsed = JSON.parse_string(body.get_string_from_utf8())
		if parsed is Dictionary and parsed.get("ok", false) and parsed.get("entries") is Array:
			var entries: Array = parsed["entries"]
			var rank := int(parsed.get("player_rank", -1))
			var total := int(parsed.get("total", entries.size()))
			if rank <= 0:
				var me := get_player_name().to_lower()
				for i in entries.size():
					if entries[i] is Dictionary and String(entries[i].get("name", "")).strip_edges().to_lower() == me:
						rank = i + 1
						break
			on_done.call(true, entries, rank, total)
		else:
			on_done.call(false, [], -1, 0)
	)
	var url := "%s?track=%s&player=%s&limit=10" % [
		API_URL,
		track_id.uri_encode(),
		get_player_name().uri_encode(),
	]
	req.request(url)
	return req
