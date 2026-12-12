extends RigidBody3D

signal lever_changed(notch: int)
signal heat_updated(heat: float, max_heat: float)
signal part_detached(stage: int)
signal van_exploded
signal damage_changed(current_hp: float, max_hp: float)

const WHEELS: Array[String] = ["wheel-fr", "wheel-fl", "wheel-br", "wheel-bl"]
const WHEEL_HEAT_LIMITS: Array[float] = [2.0, 4.0, 6.0, 7.0]

@onready var susp_ray: RayCast3D = $SuspensionRay
@onready var visual_body: Node3D = $visual_body
@onready var truck_mesh: MeshInstance3D = $"visual_body/vehicle-suv2/vehicle-suv"
@onready var cam_rig: Node3D = $CAM_RIG
@onready var cam: Camera3D = $CAM_RIG/Camera3D

@onready var spark_nodes: Array[GPUParticles3D] = [
	$visual_body/SparksFR,
	$visual_body/SparksFL,
	$visual_body/SparksBR,
	$visual_body/SparksBL,
]
@onready var dust_particles: GPUParticles3D = $visual_body/DustParticles
@onready var exhaust_particles: GPUParticles3D = $visual_body/ExhaustParticles
@onready var wheel_pop_burst: GPUParticles3D = $WheelPopBurst
@onready var impact_burst: GPUParticles3D = $ImpactBurst
@onready var explosion_particles: GPUParticles3D = $ExplosionParticles

@onready var hull_label: Label = get_node_or_null("HUD/MarginContainer/TopLeft/HullGroup/HullValue")
@onready var heat_label: Label = get_node_or_null("HUD/MarginContainer/TopLeft/HeatGroup/HeatValue")
@onready var heat_icon: TextureRect = get_node_or_null("HUD/MarginContainer/TopLeft/HeatGroup/HeatIcon")
@onready var wheels_group: HBoxContainer = get_node_or_null("HUD/MarginContainer/TopLeft/WheelsGroup")
@onready var speed_label: Label = get_node_or_null("HUD/MarginContainer/BottomRight/SpeedGroup/SpeedValue")
@onready var notch_header: Label = get_node_or_null("HUD/MarginContainer/BottomRight/NotchGroup/NotchHeader")
@onready var notch_label: Label = get_node_or_null("HUD/MarginContainer/BottomRight/NotchGroup/NotchValues/NotchValue")
@onready var wrecked_screen: Control = get_node_or_null("HUD/WreckedScreen")

@export_range(1, 11) var notch := 1
@export var auto_transmission := false
@export_range(1, 10) var auto_max_notch := 10
@export var shift_cooldown := 0.55
@export var max_heat := 8.0
@export var notch_10_heat_rate := 0.22
@export var notch_11_heat_rate := 1.45
@export var cool_rate := 1.5
@export var max_hp := 100.0
@export var crash_speed_threshold := 6.0
@export var crash_damage_scale := 3.2

@export_group("Drive")
@export var max_speed := 10.5
@export var boost_duration := 2.8
@export var boost_max_speed := 24.0
@export var boost_force_mult := 1.45
@export var boost_fov_kick := 66.0
@export var low_notch_force := 12.0
@export var notch_3_force := 17.0
@export var high_notch_force := 21.0
@export var reverse_force := 11.0

@export var low_notch_steer := 2.2
@export var notch_3_steer := 2.5
@export var high_notch_steer := 2.1

@export var low_notch_grip := 11.0
@export var notch_3_grip := 10.0
@export var high_notch_grip := 8.5

@export_group("Camera")
@export var cam_offset := Vector3(0.0, 18.0, 11.0)
@export var cam_pitch := -58.0
@export var cam_follow_speed := 8.0
@export var look_ahead := 0.22
@export var base_fov := 55.0
@export var boost_fov := 62.0

var controls_enabled := true
var camera_follow_enabled := true
var heat := 0.0
var hp := 100.0
var is_dead := false
var popped_wheels := 0
var cam_shake := 0.0
var default_gravity := 1.0
var _prev_vel := Vector3.ZERO
var _ground_normal := Vector3.UP
var _missing_wheels: Array[bool] = [false, false, false, false]
var _juice_scale := Vector3.ONE
var _pitch_kick := 0.0
var _flash_timer := 0.0
var _hitstop_timer := 0.0
var _impact_cooldown := 0.0
var _wreck_timer := 0.0
var _wreck_slowmo_timer := 0.0
var _throttle_input := 0.0
var _shift_timer := 0.0
var _boost_timer := 0.0
var _display_speed := 0.0
var _speed_ui_timer := 0.0
var _shown_kph := 0
var _body_mat: Material
var _engine_player: AudioStreamPlayer
var _shift_combo := 0
var _shift_feedback := ""
var _shift_feedback_timer := 0.0
var _boost_trail_l: GPUParticles3D
var _boost_trail_r: GPUParticles3D
var _skid_trail_l: GPUParticles3D
var _skid_trail_r: GPUParticles3D
var _vignette_mat: ShaderMaterial
var _vignette_intensity := 0.0
var _loop_cam_t := 0.0
var _base_cam_local_pos := Vector3.ZERO
var _wheel_spin := 0.0
var _wheel_mat: ShaderMaterial


func _ready() -> void:
	hp = max_hp
	default_gravity = gravity_scale
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = max(max_contacts_reported, 4)

	var am := get_node_or_null("/root/AudioManager")
	if am:
		var eng_stream: AudioStream = am.call("load_wav", "res://assets/audio/sfx_engine.wav", true)
		if eng_stream:
			_engine_player = AudioStreamPlayer.new()
			_engine_player.stream = eng_stream
			_engine_player.volume_db = -16.0
			add_child(_engine_player)
			_engine_player.play()

	if truck_mesh and truck_mesh.material_override:
		_body_mat = truck_mesh.material_override.duplicate()
		truck_mesh.material_override = _body_mat

	for wn in ["%wheel-fr", "%wheel-fl", "%wheel-br", "%wheel-bl"]:
		var w := get_node_or_null(wn) as MeshInstance3D
		if w and w.material_override is ShaderMaterial:
			if not _wheel_mat:
				_wheel_mat = w.material_override.duplicate() as ShaderMaterial
			w.material_override = _wheel_mat

	var root_scene := get_tree().current_scene
	if root_scene and root_scene != get_parent() and has_node("HUD"):
		$HUD.reparent.call_deferred(root_scene)

	cam_rig.top_level = true
	cam_rig.global_position = global_position + (global_transform.basis * cam_offset)
	cam_rig.rotation = Vector3(0.0, global_rotation.y, 0.0)
	_base_cam_local_pos = cam.position
	cam.near = 0.05
	cam.rotation_degrees = Vector3(cam_pitch, 0.0, 0.0)
	cam.fov = base_fov

	lever_changed.emit(notch)
	heat_updated.emit(heat, max_heat)
	damage_changed.emit(hp, max_hp)
	_setup_trails_and_vignette()
	_sync_hud()


func _setup_trails_and_vignette() -> void:
	var base_mesh: Mesh = dust_particles.draw_pass_1 if (dust_particles and dust_particles.draw_pass_1) else null
	if base_mesh:
		var boost_proc := ParticleProcessMaterial.new()
		boost_proc.direction = Vector3(0, 0.25, 1)
		boost_proc.spread = 16.0
		boost_proc.initial_velocity_min = 1.6
		boost_proc.initial_velocity_max = 3.2
		boost_proc.angular_velocity_min = -90.0
		boost_proc.angular_velocity_max = 90.0
		boost_proc.gravity = Vector3(0, 0.8, 0)
		boost_proc.scale_min = 0.45
		boost_proc.scale_max = 0.9
		boost_proc.color = Color(1.0, 0.55, 0.16, 0.85)

		_boost_trail_l = _make_trail_emitter(Vector3(-0.42, 0.16, 0.62), boost_proc, base_mesh, 18, 0.28)
		_boost_trail_r = _make_trail_emitter(Vector3(0.42, 0.16, 0.62), boost_proc, base_mesh, 18, 0.28)

		var skid_proc := ParticleProcessMaterial.new()
		skid_proc.direction = Vector3(0, 0.15, 1)
		skid_proc.spread = 18.0
		skid_proc.initial_velocity_min = 0.4
		skid_proc.initial_velocity_max = 1.1
		skid_proc.angular_velocity_min = -60.0
		skid_proc.angular_velocity_max = 60.0
		skid_proc.gravity = Vector3(0, 0.4, 0)
		skid_proc.scale_min = 0.45
		skid_proc.scale_max = 0.85
		skid_proc.color = Color(0.28, 0.27, 0.3, 0.45)

		_skid_trail_l = _make_trail_emitter(Vector3(-0.42, 0.08, 0.5), skid_proc, base_mesh, 20, 0.45)
		_skid_trail_r = _make_trail_emitter(Vector3(0.42, 0.08, 0.5), skid_proc, base_mesh, 20, 0.45)

	var sh_path := "res://assets/shaders/speed_vignette.gdshader"
	if ResourceLoader.exists(sh_path):
		var sh := ResourceLoader.load(sh_path) as Shader
		if sh:
			_vignette_mat = ShaderMaterial.new()
			_vignette_mat.shader = sh
			_vignette_mat.set_shader_parameter("intensity", 0.0)
			var cl := CanvasLayer.new()
			cl.name = "SpeedVignetteLayer"
			cl.layer = 5
			var rect := ColorRect.new()
			rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			rect.material = _vignette_mat
			cl.add_child(rect)
			add_child(cl)


func _make_trail_emitter(pos: Vector3, proc_mat: ParticleProcessMaterial, mesh: Mesh, amount: int, lifetime: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.position = pos
	p.process_material = proc_mat
	p.draw_pass_1 = mesh
	p.amount = amount
	p.lifetime = lifetime
	p.local_coords = false
	p.emitting = false
	add_child(p)
	return p


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R:
		Engine.time_scale = 1.0
		get_tree().reload_current_scene()
		return

	if is_dead:
		if event.is_action_pressed("ui_accept"):
			Engine.time_scale = 1.0
			get_tree().reload_current_scene()
		return

	if not controls_enabled:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_E:
				set_notch(notch + 1)
			KEY_Q:
				set_notch(notch - 1)
			KEY_SPACE, KEY_SHIFT:
				set_notch(11)
			KEY_T:
				auto_transmission = not auto_transmission
				_sync_hud()

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_WHEEL_UP:
			set_notch(notch + 1)
		elif event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			set_notch(notch - 1)


func _get_notch_max_speed(n: int) -> float:
	if n >= 11:
		return boost_max_speed
	var t := clampf(float(n - 1) / 9.0, 0.0, 1.0)
	return max_speed * lerpf(0.32, 1.45, t)


func _get_notch_ideal_min_speed(n: int) -> float:
	if n <= 1 or n >= 11:
		return 0.0
	return _get_notch_max_speed(n - 1) * 0.65


func set_notch(new_notch: int) -> void:
	var clamped := clampi(new_notch, 1, 11)
	if clamped == notch:
		return

	var prev_notch := notch
	var shifting_up := clamped > notch
	notch = clamped
	lever_changed.emit(notch)

	Engine.time_scale = 1.0
	gravity_scale = default_gravity
	var horiz_speed := Vector2(linear_velocity.x, linear_velocity.z).length()
	var am := get_node_or_null("/root/AudioManager")
	if notch == 11:
		_boost_timer = boost_duration
		_pitch_kick = 0.14
		_juice_scale = Vector3(0.92, 1.08, 1.08)
		if am:
			am.call("play_sfx", "res://assets/audio/sfx_boost.wav", -3.0, 1.0)
		susp_ray.force_raycast_update()
		if susp_ray.is_colliding():
			apply_central_impulse(-global_transform.basis.z * mass * 3.5)
	else:
		_boost_timer = 0.0
		_pitch_kick = 0.09 if shifting_up else -0.05
		_juice_scale = Vector3(0.95, 1.06, 0.95)
		if am:
			if shifting_up:
				am.call("play_sfx", "res://assets/audio/sfx_shift_up.wav", -4.0, randf_range(0.96, 1.05))
			else:
				am.call("play_sfx", "res://assets/audio/sfx_shift_down.wav", -4.0, randf_range(0.96, 1.04))
		if shifting_up and susp_ray.is_colliding():
			var prev_cap := _get_notch_max_speed(prev_notch)
			if horiz_speed >= prev_cap * 0.72:
				_shift_combo = mini(_shift_combo + 1, 5)
				var kick := 2.2 + float(_shift_combo - 1) * 0.45
				apply_central_impulse(-global_transform.basis.z * mass * kick)
				_pitch_kick = 0.13
				_juice_scale = Vector3(0.92, 1.09, 1.05)
				_shift_feedback = ("PERFECT x%d!" % _shift_combo) if _shift_combo >= 2 else "PERFECT!"
				_shift_feedback_timer = 0.65
			elif prev_cap > 0.0 and horiz_speed < prev_cap * 0.42:
				_shift_combo = 0
				_shift_feedback = "EARLY"
				_shift_feedback_timer = 0.45
		elif not shifting_up:
			_shift_feedback = ""
			_shift_feedback_timer = 0.0

	_sync_hud()


func apply_damage(amount: float) -> void:
	if is_dead or amount <= 0.0:
		return

	hp = maxf(0.0, hp - amount)
	cam_shake = maxf(cam_shake, clampf(amount / 50.0, 0.08, 0.45))
	damage_changed.emit(hp, max_hp)

	while popped_wheels < WHEELS.size() and hp <= max_hp * (0.75 - popped_wheels * 0.2):
		pop_next_wheel()

	if hp <= 0.0:
		explode()

	_sync_hud()


func pop_next_wheel() -> void:
	if popped_wheels >= WHEELS.size():
		return

	var wheel_idx := popped_wheels
	var wheel_name: String = WHEELS[wheel_idx]
	_missing_wheels[wheel_idx] = true
	popped_wheels += 1
	part_detached.emit(popped_wheels)

	var wheel_node := visual_body.find_child(wheel_name, true, false) as Node3D
	if not wheel_node:
		return

	var start_xform := wheel_node.global_transform
	var loose_body := RigidBody3D.new()
	var wheel_col := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.125
	wheel_col.shape = sphere
	loose_body.add_child(wheel_col)
	get_parent().add_child(loose_body)
	loose_body.global_transform = start_xform

	wheel_node.reparent(loose_body)
	wheel_node.transform = Transform3D.IDENTITY

	var side_sign := 1.0 if (wheel_idx == 0 or wheel_idx == 2) else -1.0
	var right_dir := global_transform.basis.x
	var side_dir := right_dir * side_sign
	loose_body.apply_central_impulse(side_dir * randf_range(3.0, 5.5) + Vector3(0.0, 5.5, 0.0))
	loose_body.apply_torque_impulse(Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)))
	get_tree().create_timer(6.0).timeout.connect(func() -> void:
		if is_instance_valid(loose_body):
			loose_body.queue_free()
	)

	if wheel_pop_burst:
		wheel_pop_burst.global_position = start_xform.origin
		wheel_pop_burst.restart()

	apply_central_impulse(Vector3(0.0, 140.0, 0.0) + side_dir * 85.0)
	apply_torque_impulse(Vector3(0.0, side_sign * 42.0, 0.0))
	cam_shake = maxf(cam_shake, 0.42)
	_juice_scale = Vector3(1.12, 0.85, 1.12)
	_flash_timer = 0.12
	_trigger_hitstop(0.035)
	_sync_hud()


func explode() -> void:
	if is_dead:
		return

	is_dead = true
	hp = 0.0
	_hitstop_timer = 0.0
	_wreck_timer = 0.0
	_wreck_slowmo_timer = 0.65
	Engine.time_scale = 0.4
	gravity_scale = default_gravity
	cam_shake = 0.55
	_flash_timer = 0.16
	_juice_scale = Vector3(1.14, 0.84, 1.14)

	for spark in spark_nodes:
		if spark:
			spark.emitting = false
	if dust_particles:
		dust_particles.emitting = false
	if explosion_particles:
		explosion_particles.global_position = global_position + Vector3(0.0, 0.2, 0.0)
		explosion_particles.restart()

	if wrecked_screen:
		wrecked_screen.visible = true
		wrecked_screen.modulate.a = 0.0

	axis_lock_angular_x = false
	axis_lock_angular_z = false
	linear_damp = 0.75
	angular_damp = 0.55
	apply_central_impulse(Vector3(randf_range(-1.5, 1.5), 3.2, randf_range(-1.5, 1.5)) * mass * 0.12)
	apply_torque_impulse(Vector3(randf_range(1.8, 3.2), randf_range(1.5, 3.0), randf_range(-2.5, 2.5)) * mass * 0.1)

	damage_changed.emit(hp, max_hp)
	van_exploded.emit()
	_sync_hud()


func _process(delta: float) -> void:
	var dt := delta / maxf(Engine.time_scale, 0.01)
	_impact_cooldown = maxf(0.0, _impact_cooldown - dt)
	_update_hitstop(dt)
	_update_hit_flash(dt)

	if is_dead:
		_update_wreck_transition(dt)
	else:
		if notch == 11 and _boost_timer > 0.0:
			_boost_timer = maxf(0.0, _boost_timer - dt)
			if _boost_timer <= 0.0:
				set_notch(10)
		_update_auto_transmission(dt)
		_update_heat(dt)
		_update_body_tilt(dt)

	_update_speed_display(dt)
	_update_particles()
	if camera_follow_enabled:
		_update_camera(dt)
	_sync_hud()


func _physics_process(delta: float) -> void:
	if is_dead:
		_prev_vel = linear_velocity
		return

	_check_impact_damage()

	var throttle := 0.0
	var steer := 0.0
	if controls_enabled:
		throttle = Input.get_axis("ui_down", "ui_up")
		if Input.is_key_pressed(KEY_W):
			throttle = 1.0
		elif Input.is_key_pressed(KEY_S):
			throttle = -1.0

		steer = Input.get_axis("ui_right", "ui_left")
		if Input.is_key_pressed(KEY_A):
			steer = 1.0
		elif Input.is_key_pressed(KEY_D):
			steer = -1.0
	_throttle_input = throttle

	var force_power := low_notch_force
	var steer_power := low_notch_steer
	var lateral_grip := low_notch_grip

	if notch == 3:
		force_power = notch_3_force
		steer_power = notch_3_steer
		lateral_grip = notch_3_grip
	elif notch > 3:
		var extra_ratio := float(notch - 3) / 8.0
		force_power = lerpf(notch_3_force, high_notch_force, extra_ratio)
		steer_power = lerpf(notch_3_steer, high_notch_steer, extra_ratio)
		lateral_grip = lerpf(notch_3_grip, high_notch_grip, extra_ratio)

	var front_missing := int(_missing_wheels[0]) + int(_missing_wheels[1])
	var back_missing := int(_missing_wheels[2]) + int(_missing_wheels[3])
	var right_missing := int(_missing_wheels[0]) + int(_missing_wheels[2])
	var left_missing := int(_missing_wheels[1]) + int(_missing_wheels[3])
	var pull_bias := float(right_missing - left_missing)

	force_power *= maxf(0.45, 1.0 - back_missing * 0.22 - front_missing * 0.06)
	steer_power *= maxf(0.4, 1.0 - front_missing * 0.25)
	lateral_grip *= maxf(0.35, 1.0 - popped_wheels * 0.16)

	var boosting := notch == 11 and _boost_timer > 0.0
	if boosting:
		if throttle < 0.0:
			set_notch(10)
			boosting = false
		else:
			throttle = 1.0
			_throttle_input = 1.0
			force_power *= boost_force_mult

	var effective_max_speed := boost_max_speed if boosting else _get_notch_max_speed(notch)
	if not boosting and notch > 1:
		var horiz_spd := Vector2(linear_velocity.x, linear_velocity.z).length()
		var ideal_min := _get_notch_ideal_min_speed(notch)
		if horiz_spd < ideal_min and ideal_min > 0.01:
			var bog_ratio := clampf(horiz_spd / ideal_min, 0.0, 1.0)
			force_power *= lerpf(0.38, 1.0, bog_ratio)

	var fwd := -global_transform.basis.z
	var right := global_transform.basis.x
	var grounded := susp_ray.is_colliding()
	if grounded:
		var hit_normal := susp_ray.get_collision_normal().normalized()
		_ground_normal = _ground_normal.lerp(hit_normal, minf(1.0, delta * 18.0)).normalized()
	else:
		_ground_normal = _ground_normal.lerp(Vector3.UP, minf(1.0, delta * 4.0)).normalized()

	var slope_fwd := fwd - _ground_normal * fwd.dot(_ground_normal)
	if slope_fwd.length_squared() > 0.001:
		slope_fwd = slope_fwd.normalized()
	else:
		slope_fwd = fwd
	var slope_right := slope_fwd.cross(_ground_normal).normalized()

	var fwd_speed := linear_velocity.dot(slope_fwd)
	var side_speed := linear_velocity.dot(slope_right)

	if _wheel_mat:
		_wheel_spin += fwd_speed * delta * 6.5
		_wheel_mat.set_shader_parameter("spin_angle", _wheel_spin)
		_wheel_mat.set_shader_parameter("blur_amount", clampf(absf(fwd_speed) / maxf(boost_max_speed, 1.0), 0.0, 1.0))

	var up_vec := global_transform.basis.y
	var align_strength := 12.0 if grounded else 3.0
	var align_axis := up_vec.cross(_ground_normal)
	var align_ang := align_axis * align_strength

	if grounded:
		var uphill_assist := 1.0 + maxf(0.0, slope_fwd.y) * 0.95
		if throttle > 0.0 and fwd_speed < effective_max_speed:
			apply_central_force(slope_fwd * throttle * force_power * uphill_assist * mass)
		elif throttle < 0.0 and fwd_speed > -max_speed * 0.6:
			var rev_power := reverse_force if fwd_speed <= 1.0 else force_power * 1.1
			apply_central_force(slope_fwd * throttle * rev_power * mass)

		apply_central_force(-slope_right * side_speed * lateral_grip * mass)
		if absf(fwd_speed) > 6.0:
			apply_central_force(-_ground_normal * mass * clampf(absf(fwd_speed) * 0.45, 0.0, 14.0))

		var speed_ratio := clampf(absf(fwd_speed) / 3.5, 0.0, 1.0)
		var dir_sign := -1.0 if fwd_speed < -0.5 else 1.0
		var desired_yaw := steer * steer_power * speed_ratio * dir_sign
		desired_yaw -= pull_bias * 0.55 * speed_ratio * dir_sign
		if popped_wheels >= 2 and absf(fwd_speed) > 2.0:
			desired_yaw += sin(Time.get_ticks_msec() * 0.018) * 0.16 * popped_wheels

		var target_ang := align_ang + _ground_normal * desired_yaw
		angular_velocity = angular_velocity.lerp(target_ang, minf(1.0, delta * 12.0))
	else:
		var air_ang := align_ang + Vector3.UP * (steer * 0.8)
		angular_velocity = angular_velocity.lerp(air_ang, minf(1.0, delta * 4.5))

	var normal_vel := _ground_normal * linear_velocity.dot(_ground_normal)
	var tangent_vel := linear_velocity - normal_vel
	var tangent_speed := tangent_vel.length()
	if grounded and tangent_speed > effective_max_speed:
		var target_spd := effective_max_speed if boosting else lerpf(tangent_speed, effective_max_speed, minf(1.0, delta * 4.0))
		linear_velocity = tangent_vel.normalized() * target_spd + normal_vel

	_prev_vel = linear_velocity


func _check_impact_damage() -> void:
	if _impact_cooldown > 0.0 or get_contact_count() == 0:
		return

	var delta_v := (_prev_vel - linear_velocity).length()
	if delta_v > crash_speed_threshold:
		var dmg := (delta_v - crash_speed_threshold) * crash_damage_scale
		_impact_cooldown = 0.15
		var am := get_node_or_null("/root/AudioManager")
		if am:
			am.call("play_sfx", "res://assets/audio/sfx_crash.wav", clampf(-10.0 + dmg * 0.2, -10.0, -1.0), randf_range(0.9, 1.12))
		if impact_burst:
			impact_burst.global_position = global_position + Vector3(0.0, 0.2, 0.0)
			impact_burst.restart()
		_flash_timer = 0.1
		_juice_scale = Vector3(1.1, 0.88, 1.1)
		cam_shake = maxf(cam_shake, clampf(dmg / 30.0, 0.14, 0.48))
		if dmg > 10.0:
			_trigger_hitstop(0.03)
		apply_damage(dmg)


func _update_heat(dt: float) -> void:
	if notch >= 11:
		heat += dt * notch_11_heat_rate

		while popped_wheels < WHEEL_HEAT_LIMITS.size() and heat >= WHEEL_HEAT_LIMITS[popped_wheels]:
			cam_shake = 0.35
			pop_next_wheel()

		if heat >= max_heat:
			explode()
	elif notch == 10:
		heat += dt * notch_10_heat_rate

		while popped_wheels < WHEEL_HEAT_LIMITS.size() and heat >= WHEEL_HEAT_LIMITS[popped_wheels]:
			cam_shake = 0.28
			pop_next_wheel()

		if heat >= max_heat:
			explode()
	else:
		heat = maxf(0.0, heat - dt * cool_rate)

	heat_updated.emit(heat, max_heat)


func _update_body_tilt(dt: float) -> void:
	var local_vel := global_transform.basis.inverse() * linear_velocity
	var front_missing := int(_missing_wheels[0]) + int(_missing_wheels[1])
	var back_missing := int(_missing_wheels[2]) + int(_missing_wheels[3])
	var right_missing := int(_missing_wheels[0]) + int(_missing_wheels[2])
	var left_missing := int(_missing_wheels[1]) + int(_missing_wheels[3])

	var missing_roll := float(left_missing - right_missing) * 0.075
	var missing_pitch := float(back_missing - front_missing) * 0.055
	var target_roll := clampf(-local_vel.x * 0.015 + missing_roll, -0.25, 0.25)
	var target_pitch := clampf(local_vel.z * 0.008 + missing_pitch + _pitch_kick, -0.22, 0.22)

	visual_body.rotation.z = lerpf(visual_body.rotation.z, target_roll, dt * 10.0)
	visual_body.rotation.x = lerpf(visual_body.rotation.x, target_pitch, dt * 10.0)
	_pitch_kick = lerpf(_pitch_kick, 0.0, dt * 12.0)

	_juice_scale = _juice_scale.lerp(Vector3.ONE, dt * 14.0)
	visual_body.scale = _juice_scale

	var sag_pos := Vector3(0.0, -0.022 * popped_wheels, 0.0)
	if notch >= 10:
		visual_body.position = sag_pos + Vector3(randf_range(-0.008, 0.008), randf_range(-0.006, 0.006), randf_range(-0.008, 0.008))
	else:
		visual_body.position = visual_body.position.lerp(sag_pos, minf(1.0, dt * 15.0))


func _update_particles() -> void:
	var horiz_speed := Vector2(linear_velocity.x, linear_velocity.z).length()
	var grounded := susp_ray.is_colliding()
	var local_vel := global_transform.basis.inverse() * linear_velocity

	for i in spark_nodes.size():
		if spark_nodes[i]:
			spark_nodes[i].emitting = not is_dead and _missing_wheels[i] and grounded and horiz_speed > 2.2

	if dust_particles:
		var sliding := absf(local_vel.x) > 2.4
		var hard_accel := absf(_throttle_input) > 0.5 and horiz_speed > 4.0
		dust_particles.emitting = not is_dead and grounded and (sliding or hard_accel)

	var boosting_now := not is_dead and notch == 11 and _boost_timer > 0.0
	var drifting_now := not is_dead and grounded and absf(local_vel.x) > 2.2 and horiz_speed > 3.5
	if _boost_trail_l:
		_boost_trail_l.emitting = boosting_now
	if _boost_trail_r:
		_boost_trail_r.emitting = boosting_now
	if _skid_trail_l:
		_skid_trail_l.emitting = drifting_now or (boosting_now and grounded)
	if _skid_trail_r:
		_skid_trail_r.emitting = drifting_now or (boosting_now and grounded)

	if _vignette_mat:
		var target_vig := 0.0
		if boosting_now:
			target_vig = 1.0
		elif not is_dead and horiz_speed > max_speed * 0.8:
			target_vig = clampf((horiz_speed - max_speed * 0.8) / (boost_max_speed - max_speed * 0.8), 0.0, 0.55)
		_vignette_intensity = lerpf(_vignette_intensity, target_vig, 0.14)
		_vignette_mat.set_shader_parameter("intensity", _vignette_intensity)
		_vignette_mat.set_shader_parameter("time_sec", Time.get_ticks_msec() * 0.001)

	if exhaust_particles:
		var mat := exhaust_particles.process_material as ParticleProcessMaterial
		if is_dead:
			exhaust_particles.amount_ratio = 1.0
			if mat:
				mat.color = Color(0.18, 0.18, 0.18, 0.75)
		else:
			var heat_ratio := clampf(heat / maxf(max_heat, 0.01), 0.0, 1.0)
			exhaust_particles.amount_ratio = clampf(0.25 + float(notch) * 0.07, 0.25, 1.0)
			if mat:
				if notch >= 10 or heat_ratio > 0.65:
					mat.color = Color(0.95, 0.45, 0.18, 0.65)
				else:
					mat.color = Color(0.75, 0.75, 0.78, 0.42)


func _trigger_hitstop(duration: float) -> void:
	_hitstop_timer = maxf(_hitstop_timer, duration)
	Engine.time_scale = 0.25


func _update_hitstop(dt: float) -> void:
	if _hitstop_timer > 0.0:
		_hitstop_timer -= dt
		if _hitstop_timer <= 0.0:
			_hitstop_timer = 0.0
			Engine.time_scale = 1.0


func _update_hit_flash(dt: float) -> void:
	if not _body_mat:
		return
	if _flash_timer > 0.0:
		_flash_timer = maxf(0.0, _flash_timer - dt)
		var strength := clampf(_flash_timer / 0.12, 0.0, 1.0)
		if _body_mat is ShaderMaterial:
			(_body_mat as ShaderMaterial).set_shader_parameter("flash_amount", strength)
		elif _body_mat is StandardMaterial3D:
			var std := _body_mat as StandardMaterial3D
			std.emission_enabled = true
			std.emission = Color(1.0, 0.85, 0.65)
			std.emission_energy_multiplier = strength * 1.4
	else:
		if _body_mat is ShaderMaterial:
			(_body_mat as ShaderMaterial).set_shader_parameter("flash_amount", 0.0)
		elif _body_mat is StandardMaterial3D and (_body_mat as StandardMaterial3D).emission_enabled:
			(_body_mat as StandardMaterial3D).emission_enabled = false


func _update_wreck_transition(dt: float) -> void:
	_wreck_timer += dt
	_juice_scale = _juice_scale.lerp(Vector3.ONE, dt * 10.0)
	visual_body.scale = _juice_scale

	if _wreck_slowmo_timer > 0.0:
		_wreck_slowmo_timer = maxf(0.0, _wreck_slowmo_timer - dt)
		var t := 1.0 - (_wreck_slowmo_timer / 0.65)
		Engine.time_scale = lerpf(0.4, 1.0, t * t)
		if _wreck_slowmo_timer <= 0.0:
			Engine.time_scale = 1.0

	if wrecked_screen:
		if get_tree().current_scene and get_tree().current_scene.has_node("RaceManager"):
			wrecked_screen.visible = false
		else:
			wrecked_screen.visible = true
			wrecked_screen.modulate.a = clampf(_wreck_timer / 0.45, 0.0, 1.0)


func _update_camera(dt: float) -> void:
	var in_loop := _ground_normal.y < 0.72
	_loop_cam_t = lerpf(_loop_cam_t, 1.0 if (in_loop and not is_dead) else 0.0, minf(1.0, dt * 3.8))
	var w := _loop_cam_t * _loop_cam_t * (3.0 - 2.0 * _loop_cam_t)

	if w < 0.99 and not is_dead:
		cam_rig.rotation.y = lerp_angle(cam_rig.rotation.y, global_rotation.y, dt * lerpf(8.0, 1.5, w))

	var lead := Vector3(linear_velocity.x, 0.0, linear_velocity.z) * (look_ahead * 0.5)
	var base_target_offset := cam_offset + (Vector3(0.0, 2.0, 2.0) if is_dead else Vector3.ZERO)
	var chase_rig_pos := global_position + (Basis(Vector3.UP, cam_rig.rotation.y) * base_target_offset) + lead
	var chase_cam_world := chase_rig_pos + (Basis(Vector3.UP, cam_rig.rotation.y) * _base_cam_local_pos)

	var truck_up := global_transform.basis.y.normalized()
	var truck_fwd := (-global_transform.basis.z).normalized()
	var ray_from := global_position + truck_up * 0.65
	var loop_cam_world := global_position + truck_up * 1.9 - truck_fwd * 4.2

	if w > 0.01:
		var space := get_world_3d().direct_space_state
		if space:
			var q := PhysicsRayQueryParameters3D.create(ray_from, loop_cam_world)
			q.exclude = [get_rid()]
			var hit := space.intersect_ray(q)
			if not hit.is_empty():
				var hit_pos: Vector3 = hit["position"]
				var dir := (ray_from - loop_cam_world).normalized()
				loop_cam_world = hit_pos + dir * 0.45

	var desired_cam_world := chase_cam_world.lerp(loop_cam_world, w)
	var follow_rate := 3.5 if is_dead else lerpf(cam_follow_speed, 14.0, w)
	cam_rig.global_position = cam_rig.global_position.lerp(desired_cam_world, minf(1.0, dt * follow_rate))
	cam.position = cam.position.lerp(Vector3.ZERO, minf(1.0, dt * 12.0))

	var chase_quat := (Basis(Vector3.UP, cam_rig.rotation.y) * Basis.from_euler(Vector3(deg_to_rad(cam_pitch), 0.0, 0.0))).get_rotation_quaternion()
	var look_target := global_position + truck_fwd * 3.8 + truck_up * 0.55
	var loop_quat := cam.global_transform.looking_at(look_target, truck_up).basis.get_rotation_quaternion()
	var target_quat := chase_quat.slerp(loop_quat, w)
	cam.global_transform.basis = Basis(cam.global_transform.basis.get_rotation_quaternion().slerp(target_quat, minf(1.0, dt * 10.0)))

	var speed_t := clampf(Vector2(linear_velocity.x, linear_velocity.z).length() / maxf(max_speed, 1.0), 0.0, 1.35)
	var target_fov := boost_fov_kick if (notch == 11 and _boost_timer > 0.0) else ((boost_fov if notch >= 9 else base_fov) + speed_t * 5.0)
	target_fov += w * 10.0
	var desired_fov := base_fov if is_dead else target_fov
	cam.fov = lerpf(cam.fov, desired_fov, dt * 5.0)

	var local_vel := global_transform.basis.inverse() * linear_velocity
	cam.rotation.z = lerpf(cam.rotation.z, 0.0 if is_dead else clampf(-local_vel.x * 0.0035, -0.05, 0.05), dt * 6.0)

	if cam_shake > 0.0:
		cam.h_offset = randf_range(-cam_shake, cam_shake)
		cam.v_offset = randf_range(-cam_shake, cam_shake)
		cam_shake = lerpf(cam_shake, 0.0, dt * 6.0)
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func _update_auto_transmission(dt: float) -> void:
	if not auto_transmission:
		return

	if notch == 11 and _boost_timer > 0.0:
		return

	_shift_timer = maxf(0.0, _shift_timer - dt)
	if _shift_timer > 0.0:
		return

	var horiz_speed := Vector2(linear_velocity.x, linear_velocity.z).length()
	var speed_ratio := clampf(horiz_speed / maxf(max_speed, 1.0), 0.0, 1.0)

	if notch > auto_max_notch:
		if _throttle_input <= 0.1 or speed_ratio < 0.72:
			set_notch(notch - 1)
			_shift_timer = shift_cooldown
		return

	var target_notch: int
	if _throttle_input > 0.1:
		if speed_ratio >= 0.88 and auto_max_notch >= 10:
			target_notch = 10
		else:
			var base_max := mini(auto_max_notch, 9)
			target_notch = clampi(1 + floori((speed_ratio / 0.84) * float(base_max - 1)), 1, base_max)
	else:
		var coast_max := mini(auto_max_notch, 9)
		target_notch = clampi(1 + floori(maxf(0.0, speed_ratio - 0.08) * float(coast_max - 1)), 1, coast_max)

	if target_notch > notch:
		set_notch(notch + 1)
		_shift_timer = shift_cooldown
	elif target_notch < notch:
		set_notch(notch - 1)
		_shift_timer = shift_cooldown


func _update_speed_display(dt: float) -> void:
	var horiz_speed := Vector2(linear_velocity.x, linear_velocity.z).length()
	var target_kph := horiz_speed * 3.6
	if target_kph < 0.5:
		target_kph = 0.0

	_display_speed = lerpf(_display_speed, target_kph, minf(1.0, dt * 8.5))
	if target_kph == 0.0 and _display_speed < 0.6:
		_display_speed = 0.0
		_shown_kph = 0
		return

	_speed_ui_timer += dt
	var rounded := roundi(_display_speed)
	if _speed_ui_timer >= 0.06 and rounded != _shown_kph:
		_speed_ui_timer = 0.0
		_shown_kph = rounded


func _sync_hud() -> void:
	if hull_label:
		var hull_pct := roundi((hp / maxf(max_hp, 0.01)) * 100.0)
		hull_label.text = str(hull_pct)

	if heat_label:
		var heat_ratio := clampf(heat / maxf(max_heat, 0.01), 0.0, 1.0)
		heat_label.text = str(roundi(heat_ratio * 100.0))
		if heat_icon:
			heat_icon.modulate = Color(1.0, 0.35, 0.25, 0.85) if (heat_ratio > 0.65 or notch >= 10) else Color(1.0, 1.0, 1.0, 0.58)

	if wheels_group:
		var total_wheels := wheels_group.get_child_count()
		var intact_wheels := maxi(0, total_wheels - popped_wheels)
		for i in total_wheels:
			var wheel_icon := wheels_group.get_child(i) as CanvasItem
			if wheel_icon:
				wheel_icon.modulate.a = 0.72 if i < intact_wheels else 0.16

	if speed_label:
		speed_label.text = str(_shown_kph)

	if _engine_player:
		var am := get_node_or_null("/root/AudioManager")
		var sfx_db := -80.0 if not am else float(am.call("get_sfx_gain_db"))
		if is_dead or sfx_db <= -70.0:
			_engine_player.volume_db = -80.0
		else:
			var horiz_spd := Vector2(linear_velocity.x, linear_velocity.z).length()
			var gear_cap := maxf(_get_notch_max_speed(notch), 1.0)
			var rpm_ratio := clampf(horiz_spd / gear_cap, 0.0, 1.15)
			var target_pitch := 0.75 + rpm_ratio * 0.85 + float(notch) * 0.04
			_engine_player.pitch_scale = lerpf(_engine_player.pitch_scale, clampf(target_pitch, 0.65, 2.3), 0.2)
			_engine_player.volume_db = lerpf(_engine_player.volume_db, -18.0 + rpm_ratio * 6.0 + sfx_db, 0.2)

	if notch_header:
		if _shift_feedback_timer > 0.0:
			_shift_feedback_timer = maxf(0.0, _shift_feedback_timer - get_physics_process_delta_time())
			notch_header.text = _shift_feedback
		elif auto_transmission:
			notch_header.text = "AUTO"
		elif notch == 11:
			notch_header.text = "BOOST"
		else:
			var horiz_spd := Vector2(linear_velocity.x, linear_velocity.z).length()
			var gear_cap := _get_notch_max_speed(notch)
			if notch < 10 and horiz_spd >= gear_cap * 0.88:
				notch_header.text = "SHIFT!"
			else:
				notch_header.text = "GEAR"

	if notch_label:
		notch_label.text = str(notch)

	if wrecked_screen:
		var has_rm := get_tree().current_scene and get_tree().current_scene.has_node("RaceManager")
		wrecked_screen.visible = is_dead and not has_rm
