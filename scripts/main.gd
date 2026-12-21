extends Node3D

enum State { IDLE, CHARGING, FLIPPING, SETTLING }

const MAX_CHARGE_TIME := 0.55
const MIN_FLIP_DURATION := 1.28
const MAX_FLIP_DURATION := 1.68
const REST_TILT_X := 0.0
const SWIPE_SWITCH_PX := 56.0

@onready var coin_pivot: Node3D = $Coin/CoinPivot
@onready var coin_mesh: MeshInstance3D = $Coin/CoinPivot/CoinMesh
@onready var rim_glint: MeshInstance3D = $Coin/CoinPivot/RimGlint
@onready var camera: Camera3D = $Camera3D
@onready var audio: AudioStreamPlayer = $CoinAudio
@onready var table_mesh: MeshInstance3D = $TableMesh
@onready var bottom_bar: VBoxContainer = $HUD/BottomBar
@onready var result_label: Label = $HUD/BottomBar/ResultLabel
@onready var hint_label: Label = $HUD/BottomBar/HintLabel

var _state: State = State.IDLE
var _is_heads: bool = true
var _target_is_heads: bool = true

# Charge tracking
var _hold_active: bool = false
var _active_touch_id: int = -1
var _pointer_down: bool = false
var _touch_start_pos: Vector2 = Vector2.ZERO
var _swipe_boost: float = 0.0
var _swipe_switched: bool = false
var _charge: float = 0.0

# Coin design catalog
var _design_index: int = 0
var _switching_design: bool = false
var _label_tween: Tween = null

# Flip animation (matched frame-by-frame to preview)
var _flip_elapsed: float = 0.0
var _flip_duration: float = 1.60
var _start_rot_x: float = 0.0
var _target_rot_x: float = 0.0
var _peak_height: float = 2.8
var _wobble_z_amp: float = 0.35
var _sweep_dir: float = 1.0
var _landed_sound_played: bool = false

# Settle bounce
var _settle_elapsed: float = 0.0
var _settle_duration: float = 0.35

# Camera framing
var _base_cam_dist: float = 8.4
var _launch_fov: float = 38.0
var _cam_pos_smooth: Vector3 = Vector3.ZERO
var _cam_look_smooth: Vector3 = Vector3.ZERO

var _coin_mats: Array[ShaderMaterial] = []
var _glint_mat: ShaderMaterial
var _table_mat: ShaderMaterial


func _ready() -> void:
	randomize()
	_apply_coin_design(_design_index, false)
	_glint_mat = rim_glint.get_active_material(0) as ShaderMaterial
	_table_mat = table_mesh.get_active_material(0) as ShaderMaterial
	_set_glint(0.0, 0.52)
	_set_key_yaw(0.7)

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
	var landscape_dist := 8.4
	var portrait_dist := 6.05 / maxf(aspect, 0.35)
	# Portrait uses the (smaller) portrait distance so the coin can be framed
	# closer on tall screens; landscape keeps the wider framing distance.
	_base_cam_dist = landscape_dist if aspect >= 1.0 else portrait_dist

	var is_portrait := aspect < 1.0
	if result_label and result_label.label_settings:
		result_label.label_settings.font_size = 38 if is_portrait else 26
	if hint_label:
		hint_label.add_theme_font_size_override("font_size", 20 if is_portrait else 16)
	if bottom_bar:
		bottom_bar.offset_bottom = -56.0 if is_portrait else -32.0
		bottom_bar.offset_top = -156.0 if is_portrait else -112.0


func _top_down_cam_pos() -> Vector3:
	return Vector3(0.0, _base_cam_dist, 0.08)


func _hero_apex_cam_pos(arc_y: float) -> Vector3:
	var close_dist := _base_cam_dist * 0.72
	return Vector3(-0.65 * _sweep_dir, arc_y + close_dist * 0.36, close_dist * 0.86)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_MOUSE_EXIT:
		_cancel_hold()


func _cancel_hold() -> void:
	_pointer_down = false
	_active_touch_id = -1
	_swipe_boost = 0.0
	_swipe_switched = false
	if _hold_active:
		_hold_active = false
		if _state == State.CHARGING:
			_state = State.IDLE
			_charge = 0.0
			_show_hint()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed and _active_touch_id == -1:
			_active_touch_id = te.index
			_touch_start_pos = te.position
			_swipe_boost = 0.0
			_swipe_switched = false
			_begin_charge()
		elif not te.pressed and te.index == _active_touch_id:
			_active_touch_id = -1
			if not _swipe_switched:
				_release_charge()
		return

	if event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == _active_touch_id and not _swipe_switched:
			if _try_horizontal_swipe(de.position):
				return
			var upward_px := maxf(0.0, _touch_start_pos.y - de.position.y)
			_swipe_boost = clampf(upward_px / 220.0, 0.0, 0.55)
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pointer_down = true
				_touch_start_pos = mb.position
				_swipe_boost = 0.0
				_swipe_switched = false
				_begin_charge()
			else:
				_pointer_down = false
				if not _swipe_switched:
					_release_charge()
		return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _pointer_down and not _swipe_switched:
			if _try_horizontal_swipe(mm.position):
				return
			var upward_px := maxf(0.0, _touch_start_pos.y - mm.position.y)
			_swipe_boost = clampf(upward_px / 220.0, 0.0, 0.55)
		return

	if event.is_action_pressed("ui_left"):
		if _state == State.CHARGING:
			return
		_cycle_coin_design(-1)
		return
	if event.is_action_pressed("ui_right"):
		if _state == State.CHARGING:
			return
		_cycle_coin_design(1)
		return

	if event.is_action_pressed("toss") and not event.is_echo():
		_swipe_boost = 0.0
		_begin_charge()
	elif event.is_action_released("toss"):
		_release_charge()


func _try_horizontal_swipe(current_pos: Vector2) -> bool:
	if _state == State.FLIPPING or _state == State.SETTLING or _switching_design:
		return false
	if CoinCatalog.count() <= 1:
		return false
	var delta_vec := current_pos - _touch_start_pos
	if absf(delta_vec.x) >= SWIPE_SWITCH_PX and absf(delta_vec.x) > absf(delta_vec.y) * 1.35:
		_swipe_switched = true
		_hold_active = false
		_state = State.IDLE
		_charge = 0.0
		var direction := 1 if delta_vec.x < 0.0 else -1
		_cycle_coin_design(direction)
		return true
	return false


func _cycle_coin_design(step: int) -> void:
	if _state == State.FLIPPING or _state == State.SETTLING or _state == State.CHARGING or _switching_design:
		return
	if CoinCatalog.count() <= 1:
		return
	_switching_design = true
	var next_index := CoinCatalog.wrap_index(_design_index + step)
	var slide_out_x := -2.6 * float(step)
	var slide_in_x := 2.6 * float(step)

	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(coin_pivot, "position:x", slide_out_x, 0.14)
	tw.tween_callback(func() -> void:
		_design_index = next_index
		_apply_coin_design(_design_index, true)
		coin_pivot.position.x = slide_in_x
		if OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"):
			Input.vibrate_handheld(12)
	)
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(coin_pivot, "position:x", 0.0, 0.22)
	tw.tween_callback(func() -> void:
		_switching_design = false
		# Restore the hint once the switch settles back to IDLE.
		if _state == State.IDLE:
			_show_hint()
	)


func _apply_coin_design(index: int, announce: bool) -> void:
	var design := CoinCatalog.get_design(index)
	if design.is_empty():
		return
	var current_yaw := _get_key_yaw()

	# All designs are procedural (see CoinCatalog); there is no scene path.
	coin_mesh.visible = true
	_coin_mats = CoinFactory.build_coin(coin_mesh, design)
	_set_key_yaw(current_yaw)

	if announce:
		_show_banner(str(design.get("name", "")))


func _begin_charge() -> void:
	if _state == State.FLIPPING or _state == State.SETTLING or _state == State.CHARGING or _switching_design:
		return
	_hold_active = true
	_state = State.CHARGING
	_charge = 0.08
	_hide_result_and_hint()


func _release_charge() -> void:
	if not _hold_active:
		return
	_hold_active = false
	if _state != State.CHARGING:
		return

	var total_power := clampf(_charge + _swipe_boost, 0.35, 1.0)
	_launch_flip(total_power)


func _launch_flip(power: float) -> void:
	_state = State.FLIPPING
	_flip_elapsed = 0.0
	_flip_duration = lerpf(MIN_FLIP_DURATION, MAX_FLIP_DURATION, power)
	_peak_height = lerpf(2.3, 2.9, power)
	_wobble_z_amp = lerpf(0.28, 0.38, power)
	_sweep_dir = 1.0 if randi() % 2 == 0 else -1.0
	_launch_fov = camera.fov
	_landed_sound_played = false

	_target_is_heads = randi() % 2 == 0
	_start_rot_x = coin_pivot.rotation.x

	var full_turns := roundi(lerpf(3.0, 4.0, power))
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
	var rest_x := REST_TILT_X if _is_heads else (PI + REST_TILT_X)
	if not _switching_design:
		coin_pivot.position = coin_pivot.position.lerp(Vector3.ZERO, delta * 12.0)
	coin_pivot.scale = coin_pivot.scale.lerp(Vector3.ONE, delta * 12.0)
	coin_pivot.rotation.x = lerp_angle(coin_pivot.rotation.x, rest_x, delta * 12.0)
	coin_pivot.rotation.y = lerpf(coin_pivot.rotation.y, 0.0, delta * 8.0)
	coin_pivot.rotation.z = lerpf(coin_pivot.rotation.z, 0.0, delta * 12.0)

	_update_camera_smooth(delta, _top_down_cam_pos(), Vector3.ZERO, 38.0)
	_set_key_yaw(lerpf(_get_key_yaw(), 0.7, delta * 6.0))
	_set_glint(lerpf(_get_glint_intensity(), 0.0, delta * 10.0), 0.52)


func _process_charging(delta: float) -> void:
	_charge = clampf(_charge + delta / MAX_CHARGE_TIME, 0.0, 1.0)
	var e := clampf(_charge + _swipe_boost, 0.0, 1.0)
	var smooth_e := e * e * (3.0 - 2.0 * e)
	var rest_x := REST_TILT_X if _is_heads else (PI + REST_TILT_X)

	var tilt := 0.12 * smooth_e
	coin_pivot.position = Vector3(0.0, sin(tilt) * 0.65, 0.0)
	coin_pivot.scale = Vector3.ONE
	coin_pivot.rotation = Vector3(rest_x + tilt, 0.08 * smooth_e, 0.0)

	_set_camera_direct(_top_down_cam_pos(), Vector3.ZERO, lerpf(38.0, 34.0, smooth_e))
	_set_key_yaw(lerpf(0.7, 0.98, smooth_e))
	_set_glint(smooth_e * 0.6, 0.52)


func _process_flipping(delta: float) -> void:
	_flip_elapsed += delta
	var u := clampf(_flip_elapsed / _flip_duration, 0.0, 1.0)

	var arc_y := 4.0 * u * (1.0 - u) * _peak_height
	coin_pivot.position = Vector3(0.0, arc_y, 0.0)
	coin_pivot.scale = Vector3.ONE

	var spin_t := 1.0 - pow(1.0 - u, 1.55)
	coin_pivot.rotation.x = lerpf(_start_rot_x, _target_rot_x, spin_t)
	coin_pivot.rotation.y = sin(u * PI) * 0.35 * _sweep_dir
	# Single-arc Z tilt peaking at the 3/4 apex (matches preview.png / preview.mp4)
	coin_pivot.rotation.z = sin(u * PI) * _wobble_z_amp * _sweep_dir

	var sw := pow(sin(u * PI), 1.15)
	var cam_pos := _top_down_cam_pos().lerp(_hero_apex_cam_pos(arc_y), sw)
	var cam_look := Vector3(0.0, arc_y * sw, 0.0)
	var base_fov := lerpf(_launch_fov, 38.0, minf(u * 2.5, 1.0))
	var flip_fov := lerpf(base_fov, 35.5, sw)
	_set_camera_direct(cam_pos, cam_look, flip_fov)

	_set_key_yaw(lerpf(0.98, 0.38, u))
	var apex_glint := exp(-pow((u - 0.48) / 0.13, 2.0)) * 2.2
	_set_glint(apex_glint, 0.52)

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
	coin_pivot.rotation.x = lerp_angle(coin_pivot.rotation.x, rest_x, delta * 22.0)
	coin_pivot.rotation.y = lerpf(coin_pivot.rotation.y, 0.0, delta * 18.0)
	coin_pivot.rotation.z = lerpf(coin_pivot.rotation.z, 0.0, delta * 18.0)

	_set_camera_direct(_top_down_cam_pos(), Vector3.ZERO, 38.0)
	_set_key_yaw(lerpf(_get_key_yaw(), 0.7, delta * 10.0))
	_set_glint((1.0 - u) * 0.5, 0.52)

	if u >= 1.0:
		_state = State.IDLE
		_show_result()
		_show_hint()


func _set_camera_direct(pos: Vector3, look: Vector3, fov_val: float) -> void:
	_cam_pos_smooth = pos
	_cam_look_smooth = look
	camera.position = pos
	camera.look_at(look, Vector3.UP)
	camera.fov = fov_val


func _update_camera_smooth(delta: float, target_pos: Vector3, target_look: Vector3, target_fov: float) -> void:
	var t := clampf(delta * 13.0, 0.0, 1.0)
	_cam_pos_smooth = _cam_pos_smooth.lerp(target_pos, t)
	_cam_look_smooth = _cam_look_smooth.lerp(target_look, t)
	camera.position = _cam_pos_smooth
	camera.look_at(_cam_look_smooth, Vector3.UP)
	camera.fov = lerpf(camera.fov, target_fov, t)


func _show_result() -> void:
	_show_banner("HEADS" if _is_heads else "TAILS")


func _show_banner(text: String) -> void:
	if _label_tween and _label_tween.is_valid():
		_label_tween.kill()
	result_label.text = text
	_label_tween = create_tween()
	_label_tween.tween_property(result_label, "modulate:a", 0.92, 0.22)


func _hide_result_and_hint() -> void:
	# Reuse the tracked tween so rapid charge/release cycles never leave
	# competing, untracked tweens fighting over the same alpha properties.
	if _label_tween and _label_tween.is_valid():
		_label_tween.kill()
	_label_tween = create_tween()
	_label_tween.set_parallel(true)
	_label_tween.tween_property(result_label, "modulate:a", 0.0, 0.12)
	_label_tween.tween_property(hint_label, "modulate:a", 0.0, 0.18)


func _show_hint() -> void:
	if _label_tween and _label_tween.is_valid():
		_label_tween.kill()
	_label_tween = create_tween()
	_label_tween.tween_property(hint_label, "modulate:a", 0.42, 0.25)


func _set_glint(val: float, rot: float) -> void:
	if _glint_mat:
		_glint_mat.set_shader_parameter("intensity", val)
		_glint_mat.set_shader_parameter("rotation_angle", rot)


func _get_glint_intensity() -> float:
	if _glint_mat:
		return float(_glint_mat.get_shader_parameter("intensity"))
	return 0.0


func _set_key_yaw(yaw: float) -> void:
	for mat in _coin_mats:
		mat.set_shader_parameter("key_yaw", yaw)


func _get_key_yaw() -> float:
	if _coin_mats.size() > 0:
		return float(_coin_mats[0].get_shader_parameter("key_yaw"))
	return 0.7
