extends Node

const TrackRecords := preload("res://scripts/track_records.gd")
const LeaderboardClient := preload("res://scripts/leaderboard_client.gd")

static var best_time := -1.0

@export var time_limit := 45.0
@export var truck_path: NodePath
@export var checkpoints_path: NodePath

@onready var truck: RigidBody3D = get_node_or_null(truck_path)
@onready var checkpoints_root: Node3D = get_node_or_null(checkpoints_path)

@onready var timer_value: Label = get_node_or_null("../RaceHUD/Margin/TopCenter/TimeGroup/TimeValue")
@onready var limit_value: Label = get_node_or_null("../RaceHUD/Margin/TopCenter/LimitGroup/LimitValue")
@onready var cp_value: Label = get_node_or_null("../RaceHUD/Margin/TopCenter/CpGroup/CpValues/CpValue")
@onready var cp_max: Label = get_node_or_null("../RaceHUD/Margin/TopCenter/CpGroup/CpValues/CpMax")
@onready var preview_hint: Label = get_node_or_null("../RaceHUD/Margin/PreviewHint")

@onready var result_screen: Control = get_node_or_null("../RaceHUD/ResultScreen")
@onready var result_title: Label = get_node_or_null("../RaceHUD/ResultScreen/Center/ResultTitle")
@onready var result_time: Label = get_node_or_null("../RaceHUD/ResultScreen/Center/ResultTime")
@onready var result_best: Label = get_node_or_null("../RaceHUD/ResultScreen/Center/ResultBest")

var _checkpoints: Array[Area3D] = []
var _current_cp := 0
var _elapsed := 0.0
var _state := "intro" # intro, racing, finished, gameover
var _pan_tween: Tween
var _track_path := ""
var _next_btn: Button
var _retry_btn: Button
var _menu_btn: Button
var _ghost_node: Node3D
var _ghost_samples: Array = []
var _ghost_playback: Array = []
var _ghost_sample_timer := 0.0
var _ai_waypoints: Array[Vector3] = []
var _ai_normals: Array[Vector3] = []
var _ai_times: Array[float] = []
var _ai_total_len := 0.0
var _ai_target_time := 30.0
var _ai_elapsed := 0.0


func _ready() -> void:
	Engine.time_scale = 1.0
	if get_tree().current_scene:
		_track_path = get_tree().current_scene.scene_file_path
		var t_info := TrackRecords.get_track_info(_track_path)
		var t_id: String = t_info.get("id", "")
		if not t_id.is_empty() and t_id != "tutorial":
			LeaderboardClient.set_last_track_id(t_id)
	var saved_best := TrackRecords.get_best_time(_track_path)
	if saved_best > 0.0:
		best_time = saved_best
	else:
		best_time = -1.0

	var race_hud := get_node_or_null("../RaceHUD")
	if race_hud and race_hud is CanvasLayer:
		(race_hud as CanvasLayer).layer = 20
		for grp_name in ["TimeGroup", "LimitGroup", "CpGroup"]:
			var grp := race_hud.get_node_or_null("Margin/TopCenter/" + grp_name) as BoxContainer
			if grp:
				grp.add_theme_constant_override("separation", 6)

	var level_root := get_node_or_null("../PixelViewportContainer/PixelViewport/Level")
	if level_root:
		_ensure_track_collisions(level_root)
	var tracks_root := get_node_or_null("../PixelViewportContainer/PixelViewport/tracks")
	if tracks_root:
		_ensure_track_collisions(tracks_root)

	if checkpoints_root:
		for child in checkpoints_root.get_children():
			if child is Area3D:
				var area := child as Area3D
				var pad_mesh := area.get_node_or_null("PadMesh") as MeshInstance3D
				if pad_mesh and pad_mesh.material_override:
					pad_mesh.material_override = pad_mesh.material_override.duplicate()
				var idx := _checkpoints.size()
				_checkpoints.append(area)
				area.body_entered.connect(_on_checkpoint_entered.bind(idx))

	if cp_max:
		cp_max.text = str(_checkpoints.size())
	if limit_value:
		limit_value.text = "%.1f" % time_limit
	if result_screen:
		result_screen.visible = false
		_ensure_result_buttons()

	_refresh_checkpoint_visuals()
	_setup_ghost()
	_sync_ui()
	_start_intro_pan()


func _unhandled_input(event: InputEvent) -> void:
	if _state == "intro":
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_SPACE, KEY_ENTER, KEY_W]:
				_finish_intro_pan()
		elif event is InputEventMouseButton and event.pressed:
			get_viewport().set_input_as_handled()
			_finish_intro_pan()
	elif _state in ["finished", "gameover"]:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_R:
				_on_retry_pressed()
			elif event.keycode == KEY_ESCAPE:
				_on_menu_pressed()
	elif _state == "racing":
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_R:
				_on_retry_pressed()
			elif event.keycode == KEY_ESCAPE:
				_on_menu_pressed()


func _process(delta: float) -> void:
	if _state != "racing":
		return

	if truck and truck.get("is_dead"):
		_on_game_over("WRECKED")
		return

	if truck and truck.global_position.y < -18.0:
		_respawn_at_checkpoint()

	_elapsed += delta
	_record_ghost_sample(delta)
	_update_ghost(delta)
	if _elapsed >= time_limit:
		_elapsed = time_limit
		_on_timeout()
	_sync_ui()


func _setup_ghost() -> void:
	if not truck:
		return
	var visual := truck.get_node_or_null("visual_body") as Node3D
	if not visual:
		return

	_ghost_node = Node3D.new()
	_ghost_node.name = "GhostCar"
	var dup := visual.duplicate() as Node3D
	_ghost_node.add_child(dup)

	var ghost_mat := StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.albedo_color = Color(0.72, 0.92, 1.0, 0.42)
	ghost_mat.emission_enabled = true
	ghost_mat.emission = Color(0.4, 0.82, 1.0)
	ghost_mat.emission_energy_multiplier = 0.65
	ghost_mat.roughness = 0.25
	ghost_mat.metallic = 0.3
	_apply_ghost_material(dup, ghost_mat)

	truck.get_parent().add_child(_ghost_node)
	_ghost_node.global_transform = truck.global_transform

	_ghost_playback = TrackRecords.load_ghost(_track_path)
	if _ghost_playback.size() < 2:
		_build_ai_waypoints()


func _apply_ghost_material(node: Node, mat: Material) -> void:
	if node is GPUParticles3D or node is CPUParticles3D:
		node.emitting = false
		node.queue_free()
		return
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
		(node as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_apply_ghost_material(child, mat)


func _build_ai_waypoints() -> void:
	_ai_waypoints.clear()
	_ai_normals.clear()
	_ai_times.clear()
	_ai_total_len = 0.0
	if not truck or _checkpoints.is_empty():
		return

	var anchors: Array[Vector3] = [truck.global_position]
	var tracks_root := get_node_or_null("../PixelViewportContainer/PixelViewport/tracks") as Node3D
	if tracks_root and tracks_root.get_child_count() > 0:
		var pool: Array[Vector3] = []
		for ch in tracks_root.get_children():
			if ch is Node3D:
				pool.append((ch as Node3D).global_position)
		var cur := truck.global_position
		var finish_pos := _checkpoints[_checkpoints.size() - 1].global_position
		while not pool.is_empty():
			var best_i := 0
			var best_d := INF
			for i in pool.size():
				var d := cur.distance_to(pool[i])
				if d < best_d:
					best_d = d
					best_i = i
			if best_d > 38.0:
				break
			var nxt := pool[best_i]
			pool.remove_at(best_i)
			anchors.append(nxt)
			cur = nxt
			if cur.distance_to(finish_pos) < 12.0:
				break
		if anchors[anchors.size() - 1].distance_to(finish_pos) > 4.0:
			anchors.append(finish_pos)
	else:
		for cp in _checkpoints:
			anchors.append(cp.global_position)

	if anchors.size() < 2:
		return

	var space := truck.get_world_3d().direct_space_state
	for i in range(anchors.size() - 1):
		var a := anchors[i]
		var b := anchors[i + 1]
		var steps := maxi(5, int(a.distance_to(b) / 2.2))
		var p0 := anchors[maxi(0, i - 1)]
		var p3 := anchors[mini(anchors.size() - 1, i + 2)]
		for s in range(steps):
			var t := float(s) / float(steps)
			var pt := _catmull_rom(p0, a, b, p3, t)
			var nrm := Vector3.UP
			if space:
				var q := PhysicsRayQueryParameters3D.create(pt + Vector3(0, 14.0, 0), pt - Vector3(0, 10.0, 0))
				q.exclude = [truck.get_rid()]
				var hit := space.intersect_ray(q)
				if not hit.is_empty():
					nrm = (hit["normal"] as Vector3).normalized()
					pt = hit["position"] + nrm * 0.35
			_ai_waypoints.append(pt)
			_ai_normals.append(nrm)

	var last_pt := anchors[anchors.size() - 1]
	_ai_waypoints.append(last_pt)
	_ai_normals.append(Vector3.UP)

	var count := _ai_waypoints.size()
	if count < 2:
		return

	_ai_target_time = maxf(6.0, time_limit * 0.76)
	var weights: Array[float] = [0.0]
	var total_w := 0.0
	for i in range(1, count):
		var seg_len := _ai_waypoints[i - 1].distance_to(_ai_waypoints[i])
		_ai_total_len += seg_len
		var spd := 1.0
		if i < 6:
			spd = lerpf(0.35, 1.0, float(i) / 6.0)
		elif i + 1 < count:
			var d1 := (_ai_waypoints[i] - _ai_waypoints[i - 1]).normalized()
			var d2 := (_ai_waypoints[i + 1] - _ai_waypoints[i]).normalized()
			var turn := clampf(1.0 - d1.dot(d2), 0.0, 1.0)
			spd = lerpf(1.0, 0.55, clampf(turn * 3.5, 0.0, 1.0))
		total_w += seg_len / maxf(spd, 0.25)
		weights.append(total_w)

	for i in count:
		_ai_times.append((weights[i] / maxf(total_w, 0.001)) * _ai_target_time)


func _catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1)
		+ (-p0 + p2) * t
		+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


func _record_ghost_sample(delta: float) -> void:
	if not truck:
		return
	_ghost_sample_timer += delta
	if _ghost_sample_timer >= 0.025 or _ghost_samples.is_empty():
		_ghost_sample_timer = 0.0
		var p := truck.global_position
		var q := truck.global_transform.basis.get_rotation_quaternion()
		_ghost_samples.append([_elapsed, p.x, p.y, p.z, q.x, q.y, q.z, q.w])


func _sample_to_quat(s: Array) -> Quaternion:
	if s.size() >= 8:
		return Quaternion(float(s[4]), float(s[5]), float(s[6]), float(s[7])).normalized()
	return Basis.from_euler(Vector3(float(s[4]), float(s[5]), float(s[6]))).get_rotation_quaternion()


func _update_ghost(delta: float) -> void:
	if not _ghost_node:
		return

	if _ghost_playback.size() >= 2:
		var idx := 0
		while idx + 1 < _ghost_playback.size() and float(_ghost_playback[idx + 1][0]) < _elapsed:
			idx += 1
		if idx + 1 >= _ghost_playback.size():
			var last: Array = _ghost_playback[_ghost_playback.size() - 1]
			_ghost_node.global_position = Vector3(float(last[1]), float(last[2]), float(last[3]))
			_ghost_node.global_transform.basis = Basis(_sample_to_quat(last))
		else:
			var a: Array = _ghost_playback[idx]
			var b: Array = _ghost_playback[idx + 1]
			var t0 := float(a[0])
			var t1 := float(b[0])
			var f := clampf((_elapsed - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
			var pa := Vector3(float(a[1]), float(a[2]), float(a[3]))
			var pb := Vector3(float(b[1]), float(b[2]), float(b[3]))
			var qa := _sample_to_quat(a)
			var qb := _sample_to_quat(b)
			_ghost_node.global_position = pa.lerp(pb, f)
			_ghost_node.global_transform.basis = Basis(qa.slerp(qb, f))
		return

	if _ai_waypoints.size() >= 2 and _ai_times.size() == _ai_waypoints.size():
		var pace := 1.0
		if truck and _ai_total_len > 1.0:
			var finish_pos := _ai_waypoints[_ai_waypoints.size() - 1]
			var player_rem := truck.global_position.distance_to(finish_pos)
			var ai_rem := _ghost_node.global_position.distance_to(finish_pos)
			var gap := ai_rem - player_rem
			if gap > 6.0:
				pace = clampf(1.0 + (gap - 6.0) * 0.025, 1.0, 1.45)
			elif gap < -10.0:
				pace = clampf(1.0 + (gap + 10.0) * 0.015, 0.72, 1.0)
		_ai_elapsed += delta * pace

		var idx := 0
		while idx + 1 < _ai_times.size() and _ai_times[idx + 1] < _ai_elapsed:
			idx += 1
		if idx + 1 >= _ai_waypoints.size():
			_ghost_node.global_position = _ai_waypoints[_ai_waypoints.size() - 1]
		else:
			var t0 := _ai_times[idx]
			var t1 := _ai_times[idx + 1]
			var f := clampf((_ai_elapsed - t0) / maxf(t1 - t0, 0.0001), 0.0, 1.0)
			var pos := _ai_waypoints[idx].lerp(_ai_waypoints[idx + 1], f)
			var nrm := _ai_normals[idx].lerp(_ai_normals[idx + 1], f).normalized()
			var look_idx := mini(_ai_waypoints.size() - 1, idx + 2)
			var dir := (_ai_waypoints[look_idx] - pos).normalized()
			_ghost_node.global_position = _ghost_node.global_position.lerp(pos, 0.4)
			if dir.length_squared() > 0.01:
				var up_v := nrm if absf(dir.dot(nrm)) < 0.96 else Vector3.UP
				var desired_basis := _ghost_node.global_transform.looking_at(_ghost_node.global_position + dir, up_v).basis
				_ghost_node.global_transform.basis = Basis(_ghost_node.global_transform.basis.get_rotation_quaternion().slerp(desired_basis.get_rotation_quaternion(), 0.28))


func _respawn_at_checkpoint() -> void:
	if not truck:
		return
	var target_tf := Transform3D(Basis.IDENTITY, Vector3(0, 1.0, -2))
	if _current_cp > 0 and _current_cp - 1 < _checkpoints.size():
		var cp := _checkpoints[_current_cp - 1]
		target_tf = cp.global_transform
		target_tf.origin += Vector3(0, 1.2, 0)
	truck.global_transform = target_tf
	truck.linear_velocity = Vector3.ZERO
	truck.angular_velocity = Vector3.ZERO
	if truck.has_method("set_notch"):
		truck.set_notch(2)


func _start_intro_pan() -> void:
	if not truck or _checkpoints.is_empty():
		_finish_intro_pan()
		return

	truck.controls_enabled = false
	truck.camera_follow_enabled = false
	if preview_hint:
		preview_hint.visible = true

	var cam_rig := truck.get("cam_rig") as Node3D
	var cam_offset: Vector3 = truck.get("cam_offset")
	if not cam_rig:
		_finish_intro_pan()
		return

	var start_cam := truck.global_position + (Basis(Vector3.UP, truck.global_rotation.y) * cam_offset)
	cam_rig.global_position = start_cam
	cam_rig.rotation.y = truck.global_rotation.y

	_pan_tween = create_tween()
	_pan_tween.set_trans(Tween.TRANS_SINE)
	_pan_tween.set_ease(Tween.EASE_IN_OUT)

	for cp in _checkpoints:
		var target_pos := cp.global_position + cam_offset + Vector3(0.0, 4.0, 4.0)
		_pan_tween.tween_property(cam_rig, "global_position", target_pos, 0.95)

	_pan_tween.tween_interval(0.35)
	_pan_tween.tween_property(cam_rig, "global_position", start_cam, 0.9)
	_pan_tween.tween_callback(_finish_intro_pan)


func _finish_intro_pan() -> void:
	if _state != "intro":
		return
	if _pan_tween and _pan_tween.is_valid():
		_pan_tween.kill()

	_state = "racing"
	if preview_hint:
		preview_hint.visible = false
	if truck:
		var cam_rig := truck.get("cam_rig") as Node3D
		var cam_offset: Vector3 = truck.get("cam_offset")
		if cam_rig:
			cam_rig.global_position = truck.global_position + (Basis(Vector3.UP, truck.global_rotation.y) * cam_offset)
			cam_rig.rotation.y = truck.global_rotation.y
		truck.camera_follow_enabled = true
		truck.controls_enabled = true


func _on_checkpoint_entered(body: Node3D, idx: int) -> void:
	if _state != "racing" or body != truck or idx != _current_cp:
		return

	_current_cp += 1
	_refresh_checkpoint_visuals()

	var am := get_node_or_null("/root/AudioManager")
	if _current_cp >= _checkpoints.size():
		if am:
			am.call("play_sfx", "res://assets/audio/sfx_finish.wav", -3.0, 1.0)
		_on_finish()
	else:
		if am:
			am.call("play_sfx", "res://assets/audio/sfx_checkpoint.wav", -4.0, 1.0)
		_sync_ui()


func _on_finish() -> void:
	_state = "finished"
	if truck:
		truck.controls_enabled = false

	var is_new_record := TrackRecords.save_best_time(_track_path, _elapsed)
	var track_info := TrackRecords.get_track_info(_track_path)
	var track_id: String = track_info.get("id", _track_path.get_file().get_basename())
	if track_id != "tutorial":
		LeaderboardClient.submit_score(self, track_id, _elapsed)
	if is_new_record and truck:
		var p := truck.global_position
		var q := truck.global_transform.basis.get_rotation_quaternion()
		_ghost_samples.append([_elapsed, p.x, p.y, p.z, q.x, q.y, q.z, q.w])
		TrackRecords.save_ghost(_track_path, _ghost_samples)
	var saved_best := TrackRecords.get_best_time(_track_path)
	if saved_best > 0.0:
		best_time = saved_best
	elif best_time < 0.0 or _elapsed < best_time:
		best_time = _elapsed

	_sync_ui()
	var best_txt := ("NEW RECORD! BEST %.2f S" % best_time) if is_new_record else ("BEST %.2f S" % best_time)
	_show_result("TRACK COMPLETE", "%.2f S" % _elapsed, best_txt, true)


func _on_timeout() -> void:
	_on_game_over("TIME UP")


func _on_game_over(reason: String) -> void:
	if _state in ["finished", "gameover"]:
		return
	_state = "gameover"
	if truck:
		truck.controls_enabled = false
		var wrecked := get_node_or_null("../HUD/WreckedScreen") as Control
		if not wrecked:
			wrecked = truck.get_node_or_null("HUD/WreckedScreen") as Control
		if wrecked:
			wrecked.visible = false

	_sync_ui()
	var saved_best := TrackRecords.get_best_time(_track_path)
	var best_txt := ("BEST %.2f S" % saved_best) if saved_best > 0.0 else "NO RECORD"
	_show_result("GAME OVER", reason, best_txt, false)


func _show_result(title: String, time_txt: String, best_txt: String, is_win: bool) -> void:
	if not result_screen:
		return
	_ensure_result_buttons()
	if _next_btn:
		var next_path := TrackRecords.get_next_track(_track_path)
		_next_btn.visible = is_win and not next_path.is_empty()
	result_screen.visible = true
	result_screen.modulate.a = 0.0
	if result_title:
		result_title.text = title
	if result_time:
		result_time.text = time_txt
	if result_best:
		result_best.text = best_txt
	var tw := create_tween()
	tw.tween_property(result_screen, "modulate:a", 1.0, 0.3)
	if _next_btn and _next_btn.visible:
		_next_btn.grab_focus()
	elif _retry_btn:
		_retry_btn.grab_focus()


func _ensure_result_buttons() -> void:
	if _retry_btn or not result_screen:
		return
	var center := result_screen.get_node_or_null("Center")
	if not center:
		return
	var old_hint := center.get_node_or_null("RestartHint") as Control
	if old_hint:
		old_hint.visible = false

	var row := HBoxContainer.new()
	row.name = "ActionButtons"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)

	_next_btn = _make_result_button("NEXT TRACK", _on_next_pressed)
	_retry_btn = _make_result_button("RETRY (R)", _on_retry_pressed)
	_menu_btn = _make_result_button("MAIN MENU", _on_menu_pressed)

	row.add_child(_next_btn)
	row.add_child(_retry_btn)
	row.add_child(_menu_btn)
	center.add_child(row)


func _make_result_button(label_text: String, cb: Callable) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(150, 42)
	btn.add_theme_font_size_override("font_size", 16)
	btn.pressed.connect(cb)
	return btn


func _on_next_pressed() -> void:
	var next_path := TrackRecords.get_next_track(_track_path)
	if next_path.is_empty():
		return
	Engine.time_scale = 1.0
	TrackRecords.pending_track_path = next_path
	get_tree().change_scene_to_file("res://scens/loading.tscn")


func _on_retry_pressed() -> void:
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


func _on_menu_pressed() -> void:
	Engine.time_scale = 1.0
	get_tree().change_scene_to_file("res://scens/main_menu.tscn")


func _refresh_checkpoint_visuals() -> void:
	for i in _checkpoints.size():
		var cp := _checkpoints[i]
		var pad := cp.get_node_or_null("Pad") as CanvasItem
		var mesh := cp.get_node_or_null("PadMesh") as MeshInstance3D
		if mesh and mesh.material_override is StandardMaterial3D:
			var mat := mesh.material_override as StandardMaterial3D
			if i < _current_cp:
				mat.albedo_color = Color(0.827, 0.108, 0.329, 0.549)
			elif i == _current_cp:
				mat.albedo_color = Color(0.357, 0.851, 0.157, 0.851)
			else:
				mat.albedo_color = Color(1.0, 1.0, 1.0, 0.2)
		if pad:
			pad.visible = i == _current_cp


func _sync_ui() -> void:
	if timer_value:
		timer_value.text = "%.1f" % _elapsed
	if cp_value:
		cp_value.text = str(mini(_current_cp + 1, _checkpoints.size())) if _state != "finished" else str(_checkpoints.size())


func _ensure_track_collisions(node: Node) -> void:
	if node is RigidBody3D or node is StaticBody3D or node is CSGShape3D:
		return
	if node is MeshInstance3D:
		var has_body := false
		for child in node.get_children():
			if child is StaticBody3D:
				has_body = true
				break
		if not has_body and (node as MeshInstance3D).mesh:
			(node as MeshInstance3D).create_trimesh_collision()
	for child in node.get_children():
		_ensure_track_collisions(child)
