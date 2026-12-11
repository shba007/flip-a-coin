extends Node3D

enum State { IDLE, CHARGING, FLIPPING, SETTLING }

const MAX_CHARGE_TIME := 0.85
const MIN_FLIP_DURATION := 1.05
const MAX_FLIP_DURATION := 1.45
const REST_TILT_X := 0.0

@onready var coin_pivot: Node3D = $Coin/CoinPivot
@onready var coin_mesh: MeshInstance3D = $Coin/CoinPivot/CoinMesh
@onready var rim_glint: MeshInstance3D = $Coin/CoinPivot/RimGlint
@onready var camera: Camera3D = $Camera3D
@onready var key_light: DirectionalLight3D = $KeyLight
@onready var rim_light: OmniLight3D = $RimLight
@onready var audio: AudioStreamPlayer = $CoinAudio
@onready var table_mesh: MeshInstance3D = $TableMesh
@onready var result_label: Label = $HUD/BottomBar/ResultLabel
@onready var hint_label: Label = $HUD/BottomBar/HintLabel

var _state: State = State.IDLE
var _is_heads: bool = true
var _target_is_heads: bool = true

# Charge tracking
var _hold_active: bool = false
var _active_touch_id: int = -1
var _touch_start_pos: Vector2 = Vector2.ZERO
var _swipe_boost: float = 0.0
var _charge: float = 0.0
var _idle_time: float = 0.0

# Flip animation
var _flip_elapsed: float = 0.0
var _flip_duration: float = 1.15
var _start_rot_x: float = 0.0
var _target_rot_x: float = 0.0
var _peak_height: float = 2.6
var _wobble_z_amp: float = 0.35
var _sweep_dir: float = 1.0
var _landed_sound_played: bool = false

# Settle bounce
var _settle_elapsed: float = 0.0
var _settle_duration: float = 0.34

# Camera framing
var _base_cam_dist: float = 5.6
var _cam_pos_smooth: Vector3 = Vector3.ZERO
var _cam_look_smooth: Vector3 = Vector3.ZERO

var _glint_mat: ShaderMaterial
var _table_mat: ShaderMaterial


func _ready() -> void:
	CoinFactory.build_silver_coin(coin_mesh)
	_glint_mat = rim_glint.get_active_material(0) as ShaderMaterial
	_table_mat = table_mesh.get_active_material(0) as ShaderMaterial
	_set_glint(0.0, 0.52)

	coin_pivot.rotation = Vector3(REST_TILT_X, 0.0, 0.0)
	_start_rot_x = coin_pivot.rotation.x
	result_label.modulate.a = 0.0

	get_viewport().size_changed.connect(_update_camera_framing)
	_update_camera_framing()
	_cam_pos_smooth = _top_down_cam_pos()
	_cam_look_smooth = Vector3.ZERO
	camera.position = _cam_pos_smooth
	camera.look_at(_cam_look_smooth, Vector3.UP)


func _update_camera_framing() -> void:
	var vp_size := get_viewport().get_visible_rect().size
	if vp_size.y <= 0.0:
		return
	var aspect := vp_size.x / vp_size.y
	_base_cam_dist = 5.6 if aspect >= 0.85 else lerpf(7.4, 5.6, clampf((aspect - 0.45) / 0.40, 0.0, 1.0))


func _top_down_cam_pos() -> Vector3:
	return Vector3(0.0, _base_cam_dist, 0.08)


func _hero_apex_cam_pos(arc_y: float) -> Vector3:
	# 3/4 side-angle framing at apex with comfortable screen margin
	var close_dist := _base_cam_dist * 0.72
	return Vector3(-0.65 * _sweep_dir, arc_y + close_dist * 0.36, close_dist * 0.86)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed and _active_touch_id == -1:
			_active_touch_id = te.index
			_touch_start_pos = te.position
			_swipe_boost = 0.0
			_begin_charge()
		elif not te.pressed and te.index == _active_touch_id:
			_active_touch_id = -1
			_release_charge()
		return

	if event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == _active_touch_id:
			var upward_px := maxf(0.0, _touch_start_pos.y - de.position.y)
			_swipe_boost = clampf(upward_px / 220.0, 0.0, 0.55)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_swipe_boost = 0.0
				_begin_charge()
			else:
				_release_charge()
		return

	if event.is_action_pressed("toss"):
		_swipe_boost = 0.0
		_begin_charge()
	elif event.is_action_released("toss"):
		_release_charge()


func _begin_charge() -> void:
	if _state == State.FLIPPING or _state == State.SETTLING:
		return
	_hold_active = true
	_state = State.CHARGING
	_charge = 0.06
	_hide_result_and_hint()


func _release_charge() -> void:
	if not _hold_active:
		return
	_hold_active = false
	if _state != State.CHARGING:
		return

	var total_power := clampf(_charge + _swipe_boost, 0.24, 1.0)
	_launch_flip(total_power)


func _launch_flip(power: float) -> void:
	_state = State.FLIPPING
	_flip_elapsed = 0.0
	_flip_duration = lerpf(MIN_FLIP_DURATION, MAX_FLIP_DURATION, power)
	_peak_height = lerpf(2.2, 3.4, power)
	_wobble_z_amp = lerpf(0.28, 0.42, power)
	_sweep_dir = 1.0
	_landed_sound_played = false

	_target_is_heads = randi() % 2 == 0
	_start_rot_x = coin_pivot.rotation.x

	var full_turns := roundi(lerpf(3.0, 6.0, power))
	var target_face_offset := 0.0 if _target_is_heads else PI
	_target_rot_x = float(full_turns) * TAU + target_face_offset
	while _target_rot_x <= _start_rot_x + TAU * 2.0:
		_target_rot_x += TAU

	audio.play_flip_ping(power)
	if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
		Input.vibrate_handheld(25)


func _process(delta: float) -> void:
	match _state:
		State.IDLE:
			_process_idle(delta)
		State.CHARGING:
			_process_charging(delta)
		State.FLIPPING:
			_process_flipping(delta)
		State.SETTLING:
			_process_settling(delta)
	if _table_mat:
		_table_mat.set_shader_parameter("coin_height", maxf(0.0, coin_pivot.position.y))


func _process_idle(delta: float) -> void:
	_idle_time += delta
	var rest_x := REST_TILT_X if _is_heads else (PI + REST_TILT_X)
	coin_pivot.position = coin_pivot.position.lerp(Vector3.ZERO, delta * 10.0)
	coin_pivot.scale = coin_pivot.scale.lerp(Vector3.ONE, delta * 12.0)
	coin_pivot.rotation.x = lerp_angle(coin_pivot.rotation.x, rest_x, delta * 10.0)
	coin_pivot.rotation.y = lerpf(coin_pivot.rotation.y, sin(_idle_time * 0.5) * 0.03, delta * 4.0)
	coin_pivot.rotation.z = lerpf(coin_pivot.rotation.z, 0.0, delta * 10.0)

	_update_camera(delta, _top_down_cam_pos(), Vector3.ZERO, 38.0)
	rim_light.light_energy = lerpf(rim_light.light_energy, 1.1, delta * 6.0)
	key_light.rotation_degrees.y = lerpf(key_light.rotation_degrees.y, 40.0, delta * 4.0)
	_set_glint(lerpf(_get_glint_intensity(), 0.0, delta * 10.0), 0.52)


func _process_charging(delta: float) -> void:
	_charge = clampf(_charge + delta / MAX_CHARGE_TIME, 0.0, 1.0)
	var effective := ease(clampf(_charge + _swipe_boost, 0.0, 1.0), 0.65)
	var rest_x := REST_TILT_X if _is_heads else (PI + REST_TILT_X)

	# Lift slightly when tilting so the lower edge never clips TableMesh
	var tilt := 0.12 * effective
	coin_pivot.position = coin_pivot.position.lerp(Vector3(0.0, sin(tilt) * 0.65, 0.0), delta * 12.0)
	coin_pivot.scale = coin_pivot.scale.lerp(Vector3(1.0 + 0.02 * effective, 1.0 - 0.10 * effective, 1.0 + 0.02 * effective), delta * 12.0)
	coin_pivot.rotation.x = lerp_angle(coin_pivot.rotation.x, rest_x + tilt, delta * 12.0)
	coin_pivot.rotation.y = lerpf(coin_pivot.rotation.y, 0.08 * effective, delta * 8.0)
	coin_pivot.rotation.z = lerpf(coin_pivot.rotation.z, 0.0, delta * 12.0)

	_update_camera(delta, _top_down_cam_pos(), Vector3.ZERO, lerpf(38.0, 34.0, effective))

	rim_light.light_energy = lerpf(1.1, 2.0, effective)
	key_light.rotation_degrees.y = lerpf(40.0, 56.0, effective)
	_set_glint(effective * 0.65, 0.52)


func _process_flipping(delta: float) -> void:
	_flip_elapsed += delta
	var u := clampf(_flip_elapsed / _flip_duration, 0.0, 1.0)

	var arc_y := 4.0 * u * (1.0 - u) * _peak_height
	coin_pivot.position = Vector3(0.0, arc_y, 0.0)
	coin_pivot.scale = coin_pivot.scale.lerp(Vector3.ONE, delta * 16.0)

	# Spin decelerates slightly near apex for dramatic hang, then drops fast to table
	var spin_t := 1.0 - pow(1.0 - u, 1.55)
	coin_pivot.rotation.x = lerpf(_start_rot_x, _target_rot_x, spin_t)
	coin_pivot.rotation.y = sin(u * PI) * 0.35 * _sweep_dir
	coin_pivot.rotation.z = sin(u * PI) * _wobble_z_amp

	# Top-Down (u=0) -> Close-up 3/4 Side View at Peak (u=0.45..0.55) -> Top-Down on Table (u=1.0)
	var side_weight := pow(sin(u * PI), 1.15)
	var cam_pos := _top_down_cam_pos().lerp(_hero_apex_cam_pos(arc_y), side_weight)
	var cam_look := Vector3(0.0, arc_y * side_weight, 0.0)
	var flip_fov := lerpf(38.0, 35.5, side_weight)
	_update_camera(delta * 2.0, cam_pos, cam_look, flip_fov)

	# High-contrast key sweep + diagonal 4-point star glint peaking at apex
	key_light.rotation_degrees.y = lerpf(56.0, 22.0, u)
	var apex_glint := exp(-pow((u - 0.48) / 0.13, 2.0)) * 3.4
	rim_light.light_energy = 1.2 + apex_glint * 0.45
	_set_glint(apex_glint, 0.52 + (u - 0.48) * 0.35)

	if u >= 1.0:
		_is_heads = _target_is_heads
		_state = State.SETTLING
		_settle_elapsed = 0.0
		if not _landed_sound_played:
			_landed_sound_played = true
			audio.play_land_clink()
			if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
				Input.vibrate_handheld(15)


func _process_settling(delta: float) -> void:
	_settle_elapsed += delta
	var u := clampf(_settle_elapsed / _settle_duration, 0.0, 1.0)

	var bounce := absf(sin(u * PI * 2.0)) * (1.0 - u) * 0.11
	var rest_x := REST_TILT_X if _is_heads else (PI + REST_TILT_X)
	coin_pivot.position = Vector3(0.0, bounce, 0.0)
	coin_pivot.rotation.x = lerp_angle(coin_pivot.rotation.x, rest_x, delta * 18.0)
	coin_pivot.rotation.y = lerpf(coin_pivot.rotation.y, 0.0, delta * 14.0)
	coin_pivot.rotation.z = sin(u * PI * 3.0) * (1.0 - u) * 0.05

	_update_camera(delta * 1.6, _top_down_cam_pos(), Vector3.ZERO, 38.0)
	_set_glint((1.0 - u) * 0.65, 0.52)
	rim_light.light_energy = lerpf(rim_light.light_energy, 1.1, delta * 10.0)

	if u >= 1.0:
		_state = State.IDLE
		_show_result()


func _update_camera(delta: float, target_pos: Vector3, target_look: Vector3, target_fov: float) -> void:
	var t := clampf(delta * 13.0, 0.0, 1.0)
	_cam_pos_smooth = _cam_pos_smooth.lerp(target_pos, t)
	_cam_look_smooth = _cam_look_smooth.lerp(target_look, t)
	camera.position = _cam_pos_smooth
	camera.look_at(_cam_look_smooth, Vector3.UP)
	camera.fov = lerpf(camera.fov, target_fov, t)


func _show_result() -> void:
	result_label.text = "HEADS" if _is_heads else "TAILS"
	var tw := create_tween()
	tw.tween_property(result_label, "modulate:a", 0.92, 0.22)


func _hide_result_and_hint() -> void:
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(result_label, "modulate:a", 0.0, 0.12)
	if hint_label.modulate.a > 0.01:
		tw.tween_property(hint_label, "modulate:a", 0.0, 0.18)


func _set_glint(val: float, rot: float) -> void:
	if _glint_mat:
		_glint_mat.set_shader_parameter("intensity", val)
		_glint_mat.set_shader_parameter("rotation_angle", rot)


func _get_glint_intensity() -> float:
	if _glint_mat:
		return float(_glint_mat.get_shader_parameter("intensity"))
	return 0.0
