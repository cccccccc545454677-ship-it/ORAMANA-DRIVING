extends CharacterBody3D
class_name OramanatCar

# Manual-transmission compact sedan prototype with clutch and selectable gears.
@export var acceleration := 20.0
@export var max_speed := 42.0
@export var steering_speed := 1.65
@export var brake_strength := 16.0
@export var abs_enabled := true

var throttle_input := 0.0
var steering_input := 0.0
var brake_input := false
var brake_pressure := 0.0
var abs_active := false
var brake_temperature := 0.0
var brake_clock := 0.0
var handbrake_input := false
var handbrake_amount := 0.0
var rear_wheel_spin := 0.0
var handbrake_lever_mesh: MeshInstance3D
var clutch_input := 0.0
var clutch_engagement := 1.0
var clutch_wear := 0.0
var engine_stalled := false
var gear := 0 # -1 reverse, 0 neutral, 1..5 forward
var gear_shift_cooldown := 0.0
var gear_shift_count := 0
const GEAR_TORQUE_MULTIPLIERS := [0.0, 1.00, 0.78, 0.62, 0.50, 0.42]
var speed := 0.0
var engine_rpm := 850.0
var steering_wheel_mesh: MeshInstance3D
var front_wheels: Array[MeshInstance3D] = []
var all_wheels: Array[MeshInstance3D] = []
var wheel_rest_positions: Array[Vector3] = []
var suspension_compression := 0.0
var suspension_velocity := 0.0
var body_pitch_visual := 0.0
var body_roll_visual := 0.0
var gear_lever_mesh: MeshInstance3D
var headlights_on := false
var left_signal_on := false
var right_signal_on := false
var brake_lights_on := false
var _signal_clock := 0.0
var _signal_visible := true
var _headlamp_nodes: Array[MeshInstance3D] = []
var _headlight_beams: Array[SpotLight3D] = []
var _brake_glow_lights: Array[OmniLight3D] = []
var _tail_lamp_nodes: Array[MeshInstance3D] = []
var _brake_lamp_nodes: Array[MeshInstance3D] = []
var _indicator_nodes: Array[MeshInstance3D] = []
var vehicle_model_name := "پراید"
var vehicle_health := 100.0
var _damage_visuals: Array[MeshInstance3D] = []
var _damage_level := 0
var crash_cooldown := 0.0
var last_crash_intensity := 0.0
var collision_count := 0
var mission_coins := 0
var total_coins_earned := 0
var total_coins_spent := 0
var economy_transaction_count := 0
var fuel_liters := 35.0
const FUEL_CAPACITY := 45.0
var _fuel_warning_clock := 0.0

var steering_wheel_node: Node3D
var gear_lever_node: Node3D
var gear_lever_home := Vector3.ZERO
var steering_visual_angle := 0.0
var door_hinges: Array[Node3D] = []
var doors_open := false
var door_open_angle := deg_to_rad(62.0)
var pedal_hinges: Array[Node3D] = []

func _find_cabin_controls() -> void:
    steering_wheel_node = steering_wheel_mesh as Node3D
    gear_lever_node = gear_lever_mesh as Node3D
    if is_instance_valid(gear_lever_node):
        gear_lever_home = gear_lever_node.position
    pedal_hinges.clear()
    var cabin := get_node_or_null("Cabin") as Node3D
    if is_instance_valid(cabin):
        for pedal_name in ["ClutchPedalHinge", "BrakePedalHinge", "ThrottlePedalHinge"]:
            var pedal := cabin.find_child(pedal_name, true, false) as Node3D
            if is_instance_valid(pedal):
                pedal_hinges.append(pedal)

func _animate_cabin_controls(delta: float) -> void:
    if is_instance_valid(steering_wheel_node):
        var target_angle := -smoothed_steering_input * 1.05
        steering_visual_angle = lerpf(steering_visual_angle, target_angle, minf(delta * 9.0, 1.0))
        steering_wheel_node.rotation.z = steering_visual_angle
    if is_instance_valid(gear_lever_node):
        var target := gear_lever_home
        if gear == 0:
            target.x -= 0.10
        elif gear < 0:
            target.z += 0.11
        else:
            target.x += float(gear - 1) * 0.035
            target.z -= 0.08
        if clutch_input > 0.5:
            target.y += 0.025
        gear_lever_node.position = gear_lever_node.position.lerp(target, minf(delta * 12.0, 1.0))
    for i in range(pedal_hinges.size()):
        var amount := 0.0
        if i == 0:
            amount = clutch_input
        elif i == 1:
            amount = 1.0 if brake_input else 0.0
        else:
            amount = throttle_input
        var target_rotation := -amount * 0.32
        pedal_hinges[i].rotation.x = lerpf(pedal_hinges[i].rotation.x, target_rotation, minf(delta * 14.0, 1.0))

var engine_audio_player: AudioStreamPlayer3D
var engine_audio_generator: AudioStreamGeneratorPlayback
var engine_audio_phase := 0.0
var engine_sound_frequency_scale := 1.0
var engine_sound_body := 0.28
var engine_sound_pulse := 0.12
var effect_audio_player: AudioStreamPlayer3D
var horn_active := false
var skid_sound_clock := 0.0
var _mobile_visual_timer := 0.0
var _mobile_visual_delta := 0.0

func apply_vehicle_profile(model_name: String, power: float, speed_limit: float, steering: float) -> void:
    vehicle_model_name = model_name
    _configure_engine_sound()
    acceleration = power
    max_speed = speed_limit
    steering_speed = steering
    _build_selected_vehicle_profile_visuals()

func _build_selected_vehicle_profile_visuals() -> void:
    var previous := get_node_or_null("VehicleProfileVisuals")
    if is_instance_valid(previous):
        previous.queue_free()
    var profile_root := Node3D.new()
    profile_root.name = "VehicleProfileVisuals"
    add_child(profile_root)
    var paint := StandardMaterial3D.new()
    paint.albedo_color = Color(0.72, 0.08, 0.06)
    paint.roughness = 0.3
    paint.metallic = 0.2
    var dark_glass := StandardMaterial3D.new()
    dark_glass.albedo_color = Color(0.07, 0.12, 0.16, 0.82)
    dark_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    dark_glass.roughness = 0.16
    var trim := _material(Color(0.10, 0.11, 0.12))
    var roof_size := Vector3(1.48, 0.10, 1.18)
    var roof_z := -0.18
    var rear_deck_size := Vector3(1.45, 0.10, 0.48)
    var rear_deck_z := 1.12
    match vehicle_model_name:
        "پژو ۲۰۶", "پژو 206", "۲۰۶", "206":
            roof_size = Vector3(1.48, 0.12, 1.05)
            roof_z = -0.10
            rear_deck_size = Vector3(1.35, 0.12, 0.42)
            rear_deck_z = 1.12
        "پژو ۴۰۵", "پژو 405", "۴۰۵", "405", "سمند":
            roof_size = Vector3(1.52, 0.12, 1.30)
            roof_z = -0.12
            rear_deck_size = Vector3(1.50, 0.12, 0.58)
            rear_deck_z = 1.08
        "دنا", "دنا پلاس":
            roof_size = Vector3(1.50, 0.12, 1.22)
            roof_z = -0.12
            rear_deck_size = Vector3(1.48, 0.13, 0.55)
            rear_deck_z = 1.10
        "تیبا", "تیبا ۱":
            roof_size = Vector3(1.46, 0.11, 1.16)
            roof_z = -0.14
        "پیکان وانت":
            roof_size = Vector3(1.42, 0.12, 0.82)
            roof_z = -0.42
            var bed := MeshInstance3D.new()
            bed.name = "PickupCargoBed"
            var bed_mesh := BoxMesh.new()
            bed_mesh.size = Vector3(1.48, 0.24, 1.22)
            bed.mesh = bed_mesh
            bed.position = Vector3(0.0, 0.91, 1.12)
            bed.material_override = trim
            profile_root.add_child(bed)
            for side in [-1.0, 1.0]:
                var rail := MeshInstance3D.new()
                rail.name = "PickupBedRail"
                var rail_mesh := BoxMesh.new()
                rail_mesh.size = Vector3(0.07, 0.48, 1.25)
                rail.mesh = rail_mesh
                rail.position = Vector3(side * 0.73, 1.13, 1.12)
                rail.material_override = paint
                profile_root.add_child(rail)
    var roof := MeshInstance3D.new()
    roof.name = "VehicleProfileRoof"
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = roof_size
    roof.mesh = roof_mesh
    roof.position = Vector3(0.0, 1.82, roof_z)
    roof.material_override = paint
    profile_root.add_child(roof)
    var rear_deck := MeshInstance3D.new()
    rear_deck.name = "VehicleProfileRearDeck"
    var deck_mesh := BoxMesh.new()
    deck_mesh.size = rear_deck_size
    rear_deck.mesh = deck_mesh
    rear_deck.position = Vector3(0.0, 1.12, rear_deck_z)
    rear_deck.material_override = paint
    profile_root.add_child(rear_deck)

    # Model-specific hood creases, trunk seam, door handles and side protection.
    var chrome := _material(Color(0.68, 0.71, 0.73))
    var dark_trim := _material(Color(0.045, 0.05, 0.055))
    var handle_z_front := -0.48
    var handle_z_rear := 0.48
    var hood_line_spacing := 0.54
    var trunk_width := 1.18
    match vehicle_model_name:
        "پژو ۲۰۶", "پژو 206", "۲۰۶", "206":
            handle_z_front = -0.43
            handle_z_rear = 0.42
            hood_line_spacing = 0.48
            trunk_width = 1.02
        "پژو ۴۰۵", "پژو 405", "۴۰۵", "405", "سمند":
            hood_line_spacing = 0.59
            trunk_width = 1.28
        "دنا", "دنا پلاس":
            hood_line_spacing = 0.56
            trunk_width = 1.26
        "تیبا", "تیبا ۱":
            hood_line_spacing = 0.50
            trunk_width = 1.10
        "پیکان وانت":
            hood_line_spacing = 0.52
            trunk_width = 1.20
    for side in [-1.0, 1.0]:
        var hood_line := MeshInstance3D.new()
        hood_line.name = "VehicleHoodCrease"
        var hood_mesh := BoxMesh.new()
        hood_mesh.size = Vector3(0.025, 0.018, 0.72)
        hood_line.mesh = hood_mesh
        hood_line.position = Vector3(side * hood_line_spacing, 1.105, -1.32)
        hood_line.material_override = chrome
        profile_root.add_child(hood_line)
        var handle := MeshInstance3D.new()
        handle.name = "VehicleDoorHandle"
        var handle_mesh := BoxMesh.new()
        handle_mesh.size = Vector3(0.035, 0.05, 0.17)
        handle.mesh = handle_mesh
        handle.position = Vector3(side * 0.955, 1.06, handle_z_front)
        handle.material_override = chrome
        profile_root.add_child(handle)
        if vehicle_model_name != "پیکان وانت":
            var rear_handle := MeshInstance3D.new()
            rear_handle.name = "VehicleRearDoorHandle"
            rear_handle.mesh = handle_mesh
            rear_handle.position = Vector3(side * 0.955, 1.06, handle_z_rear)
            rear_handle.material_override = chrome
            profile_root.add_child(rear_handle)
        var side_line := MeshInstance3D.new()
        side_line.name = "VehicleSideCharacterLine"
        var side_mesh := BoxMesh.new()
        side_mesh.size = Vector3(0.025, 0.025, 1.45)
        side_line.mesh = side_mesh
        side_line.position = Vector3(side * 0.955, 0.83, 0.08)
        side_line.material_override = trim
        profile_root.add_child(side_line)

    var trunk_seam := MeshInstance3D.new()
    trunk_seam.name = "VehicleTrunkSeam"
    var trunk_mesh := BoxMesh.new()
    trunk_mesh.size = Vector3(trunk_width, 0.018, 0.025)
    trunk_seam.mesh = trunk_mesh
    trunk_seam.position = Vector3(0.0, 1.18, 1.46)
    trunk_seam.material_override = dark_trim
    profile_root.add_child(trunk_seam)

    # Extra pickup bed tailgate detail, separate from sedan trunk trim.
    if vehicle_model_name == "پیکان وانت":
        var tailgate := MeshInstance3D.new()
        tailgate.name = "PickupTailgate"
        var tailgate_mesh := BoxMesh.new()
        tailgate_mesh.size = Vector3(1.38, 0.32, 0.07)
        tailgate.mesh = tailgate_mesh
        tailgate.position = Vector3(0.0, 1.02, 1.78)
        tailgate.material_override = paint
        profile_root.add_child(tailgate)

    # A model-specific dashboard trim and seat accent suggest each cabin variant.
    var cabin_trim_color := Color(0.12, 0.13, 0.14)
    var seat_accent_color := Color(0.16, 0.17, 0.18)
    match vehicle_model_name:
        "پژو ۲۰۶", "پژو 206", "۲۰۶", "206":
            cabin_trim_color = Color(0.16, 0.17, 0.18)
            seat_accent_color = Color(0.10, 0.12, 0.14)
        "پژو ۴۰۵", "پژو 405", "۴۰۵", "405":
            cabin_trim_color = Color(0.20, 0.19, 0.17)
        "سمند":
            cabin_trim_color = Color(0.18, 0.17, 0.15)
        "دنا", "دنا پلاس":
            cabin_trim_color = Color(0.08, 0.10, 0.12)
            seat_accent_color = Color(0.13, 0.14, 0.16)
        "تیبا", "تیبا ۱":
            cabin_trim_color = Color(0.14, 0.15, 0.16)
        "پیکان وانت":
            cabin_trim_color = Color(0.19, 0.17, 0.14)
    var cabin_trim := _material(cabin_trim_color)
    var seat_accent := _material(seat_accent_color)
    for side in [-1.0, 1.0]:
        var cabin_door_insert := MeshInstance3D.new()
        cabin_door_insert.name = "VehicleCabinDoorInsert"
        var insert_mesh := BoxMesh.new()
        insert_mesh.size = Vector3(0.025, 0.18, 0.50)
        cabin_door_insert.mesh = insert_mesh
        cabin_door_insert.position = Vector3(side * 0.79, 0.68, 0.06)
        cabin_door_insert.material_override = cabin_trim
        profile_root.add_child(cabin_door_insert)
        var seat_stripe := MeshInstance3D.new()
        seat_stripe.name = "VehicleSeatAccent"
        var stripe_mesh := BoxMesh.new()
        stripe_mesh.size = Vector3(0.045, 0.38, 0.035)
        seat_stripe.mesh = stripe_mesh
        seat_stripe.position = Vector3(side * 0.48, 0.90, 0.43)
        seat_stripe.material_override = seat_accent
        profile_root.add_child(seat_stripe)

const GEAR_LIMITS := [0.0, 12.0, 22.0, 32.0, 42.0, 52.0]

func _ready() -> void:
    _build_car_body()
    _build_detailed_cabin()
    _find_cabin_controls()
    _configure_engine_sound()
    _setup_engine_audio()
    _setup_effect_audio()
    floor_snap_length = 0.35


var lateral_velocity := 0.0
var traction_factor := 1.0
var upgrade_tire_grip := 1.0
var upgrade_suspension_strength := 1.0
var lateral_drift_speed := 0.0
var tire_slip_ratio := 0.0
var drift_angle := 0.0
var suspension_bounce := 0.0
var previous_vertical_speed := 0.0
var update_mobile_visuals := true
var smoothed_steering_input: float = 0.0

func _apply_driving_physics(delta: float) -> void:
    var forward := -global_transform.basis.z
    var right := global_transform.basis.x
    var forward_speed := velocity.dot(forward)
    var lateral_speed := lateral_drift_speed
    var speed_ratio := clampf(absf(forward_speed) / maxf(max_speed, 1.0), 0.0, 1.0)

    # Tire grip varies with speed, steering load and rear handbrake use.
    var grip := lerpf(10.0, 4.2, speed_ratio) * clampf(upgrade_tire_grip, 1.0, 1.45)
    if handbrake_input:
        grip *= lerpf(1.0, 0.24, handbrake_amount)
    if abs_active:
        grip *= 0.82
    # Smooth steering response to prevent abrupt direction changes on touch controls.
    var steering_response := 7.5 if OS.has_feature("mobile") else 10.0
    smoothed_steering_input = move_toward(smoothed_steering_input, steering_input, steering_response * delta)
    var steering_load := absf(smoothed_steering_input) * speed_ratio
    var grip_limit := lerpf(1.0, 0.58, steering_load)
    grip *= grip_limit
    # Steering generates a small lateral force; reduced grip lets the car slide naturally.
    var cornering_force := smoothed_steering_input * absf(forward_speed) * 0.16 * (1.0 - grip_limit + 0.25)
    lateral_speed += cornering_force * delta
    lateral_speed = move_toward(lateral_speed, 0.0, grip * delta)
    lateral_drift_speed = clampf(lateral_speed, -absf(speed) * 0.48, absf(speed) * 0.48)
    drift_angle = rad_to_deg(atan2(lateral_drift_speed, maxf(absf(forward_speed), 0.1)))
    tire_slip_ratio = clampf(absf(lateral_drift_speed) / maxf(absf(forward_speed), 1.0), 0.0, 1.0)
    velocity = forward * forward_speed + right * lateral_drift_speed

    # Steering becomes less aggressive as speed rises.
    var steering_scale := lerpf(1.0, 0.42, speed_ratio)
    var steering_amount := smoothed_steering_input * steering_scale
    if absf(forward_speed) > 0.25:
        var direction_sign := signf(forward_speed)
        var turn_rate := steering_amount * steering_speed * clampf(absf(forward_speed) / 5.0, 0.0, 1.0)
        rotate_y(-turn_rate * direction_sign * delta)

    # Gradual drag and stronger braking instead of abrupt speed changes.
    var drag := 0.18 + speed_ratio * 0.55
    velocity.x = move_toward(velocity.x, 0.0, drag * delta)
    velocity.z = move_toward(velocity.z, 0.0, drag * delta)

    # Small visual body response to acceleration and braking.
    var vertical_impact := absf(previous_vertical_speed - velocity.y)
    suspension_bounce = move_toward(suspension_bounce, minf(vertical_impact * 0.012, 0.08), delta * 0.6)
    previous_vertical_speed = velocity.y
    # Spring-damper response: impacts compress the suspension, then it rebounds.
    var impact_force := clampf(vertical_impact * 0.018, 0.0, 0.22)
    var braking_pitch := (1.0 if brake_input else 0.0) * 0.035
    var acceleration_pitch := throttle_input * 0.018
    var target_compression := impact_force + braking_pitch + acceleration_pitch
    suspension_velocity += (target_compression - suspension_compression) * (18.0 * clampf(upgrade_suspension_strength, 1.0, 1.4)) * delta
    suspension_velocity = move_toward(suspension_velocity, 0.0, 4.5 * delta)
    suspension_compression = clampf(suspension_compression + suspension_velocity * delta, -0.10, 0.22)
    body_pitch_visual = lerpf(body_pitch_visual, braking_pitch - acceleration_pitch, minf(delta * 5.0, 1.0))
    body_roll_visual = lerpf(body_roll_visual, -smoothed_steering_input * clampf(absf(speed) / 35.0, 0.0, 1.0) * 0.045, minf(delta * 4.0, 1.0))
    if not OS.has_feature("mobile") or update_mobile_visuals:
        for wheel_index in range(all_wheels.size()):
            var wheel := all_wheels[wheel_index]
            var rest := wheel_rest_positions[wheel_index]
            var axle_factor := 1.0 if rest.z < 0.0 else 0.82
            var wheel_offset := -suspension_compression * axle_factor + sin(float(wheel_index) * 1.7 + float(Time.get_ticks_msec()) * 0.012) * minf(impact_force, 0.025)
            wheel.position.y = lerpf(wheel.position.y, rest.y + wheel_offset, minf(delta * 12.0, 1.0))
            # Roll the wheel around its axle using signed forward speed.
            wheel.rotate_object_local(Vector3.RIGHT, -forward_speed * delta / 0.39)
            # Front wheels visibly follow the smoothed steering input.
            if rest.z < 0.0:
                wheel.rotation.y = -smoothed_steering_input * 0.42
        var steering_visual := find_child("DetailedSteeringWheelRim", true, false) as Node3D
        if steering_visual:
            steering_visual.rotation.z = -smoothed_steering_input * 0.62
    rotation.x = lerpf(rotation.x, body_pitch_visual, minf(delta * 4.0, 1.0))
    rotation.z = lerpf(rotation.z, body_roll_visual, minf(delta * 4.0, 1.0))

func _physics_process(delta: float) -> void:
    crash_cooldown = maxf(crash_cooldown - delta, 0.0)
    last_crash_intensity = move_toward(last_crash_intensity, 0.0, delta * 2.5)
    gear_shift_cooldown = maxf(gear_shift_cooldown - delta, 0.0)
    # Throttle expensive cosmetic updates on mobile; core vehicle physics stays full-rate.
    if OS.has_feature("mobile"):
        _mobile_visual_timer += delta
        update_mobile_visuals = _mobile_visual_timer >= 0.05
        if update_mobile_visuals:
            _mobile_visual_delta = _mobile_visual_timer
            _mobile_visual_timer = 0.0
    else:
        _mobile_visual_delta = delta
    if update_mobile_visuals:
        _update_engine_audio(_mobile_visual_delta)
        _update_tire_effects(_mobile_visual_delta)
        _animate_cabin_controls(_mobile_visual_delta)
        _animate_vehicle_doors(_mobile_visual_delta)
    _apply_driving_physics(delta)
    # Clutch pedal is 1.0 when fully pressed. Engagement happens gradually near the bite point.
    clutch_engagement = clampf((0.82 - clutch_input) / 0.42, 0.0, 1.0)
    var clutch_slip := clutch_engagement * (1.0 - clutch_engagement)
    var gear_limit := 0.0
    if gear > 0:
        gear_limit = GEAR_LIMITS[gear]
    elif gear == -1:
        gear_limit = 10.0

    if vehicle_health <= 0.0 or fuel_liters <= 0.0:
        throttle_input = 0.0
    var coupled_rpm := 850.0 + absf(speed) * (420.0 / float(maxi(gear, 1)))
    if gear == 0 or clutch_engagement < 0.05:
        engine_stalled = false
        var free_rev_target := 850.0 + throttle_input * 5200.0
        engine_rpm = move_toward(engine_rpm, free_rev_target, 2600.0 * delta)
    else:
        var engine_load_rpm := lerpf(850.0 + throttle_input * 2200.0, clampf(coupled_rpm, 850.0, 6500.0), clutch_engagement)
        engine_rpm = move_toward(engine_rpm, engine_load_rpm, (1800.0 + clutch_engagement * 2200.0) * delta)
        if clutch_engagement > 0.78 and throttle_input < 0.12 and absf(speed) < 2.2 and gear > 0:
            engine_rpm = move_toward(engine_rpm, 0.0, 2400.0 * delta)
            if engine_rpm < 420.0:
                engine_stalled = true
        elif engine_rpm > 650.0:
            engine_stalled = false

    var drive_force := 0.0
    if not engine_stalled and clutch_engagement > 0.02 and gear != 0 and fuel_liters > 0.0:
        if gear == -1:
            drive_force = -throttle_input * acceleration * 0.48
        else:
            drive_force = throttle_input * acceleration * GEAR_TORQUE_MULTIPLIERS[gear]
        drive_force *= clutch_engagement
        if absf(speed) >= gear_limit and gear != -1 and signf(drive_force) == signf(speed):
            drive_force = 0.0
    speed += drive_force * delta
    if throttle_input > 0.05 and clutch_engagement > 0.05 and gear != 0 and fuel_liters > 0.0 and vehicle_health > 0.0:
        fuel_liters = maxf(0.0, fuel_liters - (0.0015 + throttle_input * 0.0045) * delta)
    if clutch_slip > 0.05 and throttle_input > 0.35:
        clutch_wear = clampf(clutch_wear + clutch_slip * throttle_input * 0.0015 * delta, 0.0, 1.0)

    brake_clock += delta
    var requested_brake := clampf(brake_pressure if brake_input else 0.0, 0.0, 1.0)
    # ABS pulses under hard braking at speed to reduce sustained wheel lock.
    abs_active = abs_enabled and requested_brake > 0.82 and absf(speed) > 5.0 and fposmod(brake_clock, 0.12) < 0.035
    handbrake_amount = move_toward(handbrake_amount, 1.0 if handbrake_input else 0.0, delta * (5.0 if handbrake_input else 7.0))
    if handbrake_amount > 0.01:
        # Rear-axle handbrake: stronger lock effect, reduced lateral grip and controlled rotation.
        var rear_brake_force := brake_strength * 0.95 * handbrake_amount
        speed = move_toward(speed, 0.0, rear_brake_force * delta)
        if absf(speed) > 3.0:
            rotation.y -= steering_input * handbrake_amount * 0.32 * delta * signf(speed)
        rear_wheel_spin = move_toward(rear_wheel_spin, 1.0, delta * 8.0)
    else:
        rear_wheel_spin = move_toward(rear_wheel_spin, 0.0, delta * 5.0)
    if handbrake_amount <= 0.01 and requested_brake > 0.01:
        var abs_factor := 0.62 if abs_active else 1.0
        var braking_force := brake_strength * requested_brake * abs_factor
        speed = move_toward(speed, 0.0, braking_force * delta)
        brake_temperature = clampf(brake_temperature + requested_brake * absf(speed) * 0.0018 * delta, 0.0, 1.0)
    else:
        brake_temperature = move_toward(brake_temperature, 0.0, 0.025 * delta)
        # Engine braking when the clutch is coupled and accelerator is released.
        var engine_braking := 2.0 if clutch_engagement > 0.75 and gear != 0 and throttle_input < 0.05 else 0.0
        speed = move_toward(speed, 0.0, (1.2 if clutch_engagement < 0.05 else engine_braking) * delta)

    speed = clampf(speed, -10.0, minf(max_speed, gear_limit if gear > 0 else max_speed))
    # Steering rotation is already integrated in _apply_driving_physics; do not apply it twice.
    # Cosmetic controls and wheel visuals update at a reduced rate on mobile.
    if update_mobile_visuals:
        for front_wheel in front_wheels:
            front_wheel.rotation.y = -smoothed_steering_input * 0.38
        # Rotate all tire meshes around their axle so wheel motion follows vehicle speed.
        var wheel_spin_delta := -speed * _mobile_visual_delta / 0.39
        for wheel in all_wheels:
            wheel.rotate_object_local(Vector3.UP, wheel_spin_delta)
        if is_instance_valid(handbrake_lever_mesh):
            handbrake_lever_mesh.rotation.x = lerpf(handbrake_lever_mesh.rotation.x, -handbrake_amount * 0.62, minf(_mobile_visual_delta * 10.0, 1.0))
    var forward := -global_transform.basis.z
    velocity.x = forward.x * speed + global_transform.basis.x.x * lateral_drift_speed
    velocity.z = forward.z * speed + global_transform.basis.x.z * lateral_drift_speed
    velocity.y -= 24.0 * delta
    var impact_velocity := velocity
    move_and_slide()
    _process_collision_damage(impact_velocity)
    brake_lights_on = (brake_input and brake_pressure > 0.05) or handbrake_input
    if update_mobile_visuals:
        _update_lights(_mobile_visual_delta if OS.has_feature("mobile") else delta)

func _process_collision_damage(impact_velocity: Vector3) -> void:
    if crash_cooldown > 0.0:
        return
    var strongest_impact := 0.0
    var strongest_normal := Vector3.ZERO
    for collision_index in range(get_slide_collision_count()):
        var collision := get_slide_collision(collision_index)
        if collision == null:
            continue
        var impact_speed := absf(impact_velocity.dot(collision.get_normal()))
        if impact_speed > strongest_impact:
            strongest_impact = impact_speed
            strongest_normal = collision.get_normal()
    if strongest_impact < 5.0:
        return
    collision_count += 1
    last_crash_intensity = clampf((strongest_impact - 5.0) / 18.0, 0.0, 1.0)
    var damage_amount := pow(maxf(strongest_impact - 4.5, 0.0), 1.35) * 0.22
    apply_vehicle_damage(damage_amount)
    crash_cooldown = 0.65 if strongest_impact < 12.0 else 1.1
    # Small rebound from the collision surface; avoid launching the car.
    if strongest_impact > 8.0 and strongest_normal.length() > 0.5:
        velocity += strongest_normal * minf(strongest_impact * 0.12, 2.2)
        speed *= 0.82
    if strongest_impact > 10.0:
        _play_effect_sound(180.0 + strongest_impact * 18.0, 0.45, 0.22, "crash")

func set_drive_input(throttle: float, steering: float, braking: bool, clutch: float) -> void:
    throttle_input = clampf(throttle, 0.0, 1.0)
    steering_input = clampf(steering, -1.0, 1.0)
    brake_input = braking
    brake_pressure = 1.0 if braking else 0.0
    clutch_input = clampf(clutch, 0.0, 1.0)

func set_handbrake(active: bool) -> void:
    handbrake_input = active

func set_brake_pressure(amount: float) -> void:
    brake_pressure = clampf(amount, 0.0, 1.0)
    brake_input = brake_pressure > 0.01

func shift_up() -> void:
    if clutch_input < 0.72 or gear_shift_cooldown > 0.0:
        return
    _set_manual_gear(mini(gear + 1, 5))

func shift_down() -> void:
    if clutch_input < 0.72 or gear_shift_cooldown > 0.0:
        return
    _set_manual_gear(maxi(gear - 1, -1))

func _set_manual_gear(target_gear: int) -> void:
    if target_gear < -1 or target_gear > 5 or target_gear == gear:
        return
    # Prevent selecting reverse while rolling forward, or a forward gear while reversing.
    if target_gear == -1 and speed > 1.0:
        return
    if target_gear >= 1 and speed < -1.0:
        return
    var previous_gear := gear
    gear = target_gear
    gear_shift_count += 1
    gear_shift_cooldown = 0.22
    # A shift briefly settles engine speed instead of instantly snapping RPM.
    if gear == 0:
        engine_rpm = maxf(engine_rpm, 850.0)
    elif previous_gear != gear:
        engine_rpm = maxf(engine_rpm, 700.0)


func _add_cabin_detail(parent: Node3D, part_name: String, mesh: Mesh, position: Vector3, material: Material) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = part_name
    part.mesh = mesh
    part.position = position
    part.material_override = material
    parent.add_child(part)
    return part

func _build_detailed_cabin() -> void:
    var cabin := get_node_or_null("Cabin") as Node3D
    if not is_instance_valid(cabin):
        return
    var dark_mat := StandardMaterial3D.new()
    dark_mat.albedo_color = Color(0.055, 0.065, 0.075)
    var seat_mat := StandardMaterial3D.new()
    seat_mat.albedo_color = Color(0.12, 0.14, 0.16)
    var trim_mat := StandardMaterial3D.new()
    trim_mat.albedo_color = Color(0.28, 0.30, 0.31)
    var glass_mat := StandardMaterial3D.new()
    glass_mat.albedo_color = Color(0.12, 0.22, 0.29, 0.48)
    glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glass_mat.roughness = 0.18
    var dash_mesh := BoxMesh.new()
    dash_mesh.size = Vector3(1.7, 0.16, 0.34)
    _add_cabin_detail(cabin, "DashboardTop", dash_mesh, Vector3(0.0, 0.82, -0.55), dark_mat)
    var console_mesh := BoxMesh.new()
    console_mesh.size = Vector3(0.32, 0.42, 0.32)
    _add_cabin_detail(cabin, "CenterConsole", console_mesh, Vector3(0.0, 0.52, -0.10), trim_mat)
    var screen_mesh := BoxMesh.new()
    screen_mesh.size = Vector3(0.23, 0.13, 0.025)
    _add_cabin_detail(cabin, "CenterDisplay", screen_mesh, Vector3(0.0, 0.72, -0.285), glass_mat)
    var seat_mesh := BoxMesh.new()
    seat_mesh.size = Vector3(0.62, 0.20, 0.62)
    var back_mesh := BoxMesh.new()
    back_mesh.size = Vector3(0.62, 0.72, 0.18)
    for side: float in [-1.0, 1.0]:
        var x: float = side * 0.48
        _add_cabin_detail(cabin, "SeatBase" + str(side), seat_mesh, Vector3(x, 0.40, 0.30), seat_mat)
        _add_cabin_detail(cabin, "SeatBack" + str(side), back_mesh, Vector3(x, 0.83, 0.52), seat_mat)
        _add_cabin_detail(cabin, "HeadRest" + str(side), BoxMesh.new(), Vector3(x, 1.25, 0.55), seat_mat).mesh.size = Vector3(0.34, 0.22, 0.16)
    var mirror_mesh := BoxMesh.new()
    mirror_mesh.size = Vector3(0.38, 0.12, 0.08)
    _add_cabin_detail(cabin, "RearViewMirror", mirror_mesh, Vector3(0.0, 1.38, -0.92), dark_mat)
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(1.45, 0.07, 1.45)
    _add_cabin_detail(cabin, "InteriorRoofLiner", roof_mesh, Vector3(0.0, 1.52, 0.0), trim_mat)
    var door_mesh := BoxMesh.new()
    door_mesh.size = Vector3(0.08, 0.42, 1.1)
    for side in [-1.0, 1.0]:
        _add_cabin_detail(cabin, "DoorTrim" + str(side), door_mesh, Vector3(side * 0.86, 0.60, 0.05), trim_mat)
    # Three separate hinged pedals: clutch, brake and accelerator.
    var pedal_names := ["ClutchPedalHinge", "BrakePedalHinge", "ThrottlePedalHinge"]
    for i in range(3):
        var hinge := Node3D.new()
        hinge.name = pedal_names[i]
        hinge.position = Vector3(-0.34 + float(i) * 0.18, 0.255, -0.67)
        cabin.add_child(hinge)
        var pedal_mesh := BoxMesh.new()
        pedal_mesh.size = Vector3(0.12, 0.035, 0.19)
        var pedal_plate := MeshInstance3D.new()
        pedal_plate.name = "PedalPlate"
        pedal_plate.mesh = pedal_mesh
        pedal_plate.position = Vector3(0.0, 0.0, -0.075)
        pedal_plate.material_override = dark_mat
        hinge.add_child(pedal_plate)
        var pedal_face := BoxMesh.new()
        pedal_face.size = Vector3(0.105, 0.018, 0.13)
        var grip := MeshInstance3D.new()
        grip.name = "PedalGrip"
        grip.mesh = pedal_face
        grip.position = Vector3(0.0, 0.022, -0.075)
        grip.material_override = trim_mat
        hinge.add_child(grip)
    var instrument_mesh := BoxMesh.new()
    instrument_mesh.size = Vector3(0.48, 0.18, 0.06)
    _add_cabin_detail(cabin, "InstrumentCluster", instrument_mesh, Vector3(-0.40, 0.91, -0.74), dark_mat)

    # Richer interior: instrument binnacle, gauge faces, vents, switches and door hardware.
    var gauge_housing := BoxMesh.new()
    gauge_housing.size = Vector3(0.62, 0.25, 0.16)
    _add_cabin_detail(cabin, "GaugeBinnacle", gauge_housing, Vector3(-0.40, 0.99, -0.78), dark_mat)
    var gauge_face := CylinderMesh.new()
    gauge_face.top_radius = 0.075
    gauge_face.bottom_radius = 0.075
    gauge_face.height = 0.018
    for gauge_index in range(3):
        var gauge := _add_cabin_detail(cabin, "GaugeFace" + str(gauge_index), gauge_face, Vector3(-0.59 + float(gauge_index) * 0.19, 1.00, -0.87), glass_mat)
        gauge.rotation.x = PI * 0.5
    var vent_mesh := BoxMesh.new()
    vent_mesh.size = Vector3(0.24, 0.055, 0.025)
    for side in [-1.0, 1.0]:
        _add_cabin_detail(cabin, "DashboardVent" + str(side), vent_mesh, Vector3(side * 0.58, 0.87, -0.78), dark_mat)
    var radio_mesh := BoxMesh.new()
    radio_mesh.size = Vector3(0.25, 0.10, 0.045)
    _add_cabin_detail(cabin, "RadioPanel", radio_mesh, Vector3(0.0, 0.63, -0.285), dark_mat)
    var climate_mesh := BoxMesh.new()
    climate_mesh.size = Vector3(0.25, 0.07, 0.045)
    _add_cabin_detail(cabin, "ClimateControls", climate_mesh, Vector3(0.0, 0.48, -0.285), dark_mat)
    for button_index in range(4):
        var button := BoxMesh.new()
        button.size = Vector3(0.035, 0.035, 0.025)
        _add_cabin_detail(cabin, "ConsoleButton" + str(button_index), button, Vector3(-0.105 + float(button_index) * 0.07, 0.57, -0.29), trim_mat)
    var handbrake_mesh := BoxMesh.new()
    handbrake_mesh.size = Vector3(0.055, 0.20, 0.28)
    handbrake_lever_mesh = _add_cabin_detail(cabin, "HandbrakeLever", handbrake_mesh, Vector3(0.23, 0.42, 0.22), dark_mat)
    var glovebox_mesh := BoxMesh.new()
    glovebox_mesh.size = Vector3(0.48, 0.17, 0.035)
    _add_cabin_detail(cabin, "Glovebox", glovebox_mesh, Vector3(0.49, 0.63, -0.48), trim_mat)
    var center_armrest := BoxMesh.new()
    center_armrest.size = Vector3(0.22, 0.10, 0.44)
    _add_cabin_detail(cabin, "CenterArmrest", center_armrest, Vector3(0.0, 0.50, 0.38), seat_mat)
    var seat_cushion := BoxMesh.new()
    seat_cushion.size = Vector3(0.50, 0.035, 0.48)
    for side in [-1.0, 1.0]:
        _add_cabin_detail(cabin, "SeatCushionPanel" + str(side), seat_cushion, Vector3(side * 0.48, 0.52, 0.30), trim_mat)
        var door_pull := BoxMesh.new()
        door_pull.size = Vector3(0.16, 0.045, 0.12)
        _add_cabin_detail(cabin, "DoorPullHandle" + str(side), door_pull, Vector3(side * 0.84, 0.58, 0.22), dark_mat)
        var inner_latch := BoxMesh.new()
        inner_latch.size = Vector3(0.12, 0.025, 0.035)
        _add_cabin_detail(cabin, "InteriorDoorLatch" + str(side), inner_latch, Vector3(side * 0.83, 0.68, 0.05), trim_mat)
        var door_armrest := BoxMesh.new()
        door_armrest.size = Vector3(0.12, 0.075, 0.58)
        _add_cabin_detail(cabin, "DoorArmrest" + str(side), door_armrest, Vector3(side * 0.82, 0.52, 0.30), soft_mat)
        var lock_pin := CylinderMesh.new()
        lock_pin.top_radius = 0.012
        lock_pin.bottom_radius = 0.012
        lock_pin.height = 0.11
        _add_cabin_detail(cabin, "DoorLockPin" + str(side), lock_pin, Vector3(side * 0.82, 0.79, 0.72), dark_mat)
        var window_switch := BoxMesh.new()
        window_switch.size = Vector3(0.10, 0.035, 0.06)
        _add_cabin_detail(cabin, "WindowSwitch" + str(side), window_switch, Vector3(side * 0.79, 0.55, 0.28), dark_mat)
        var speaker_grille := BoxMesh.new()
        speaker_grille.size = Vector3(0.18, 0.012, 0.18)
        _add_cabin_detail(cabin, "DoorSpeakerGrille" + str(side), speaker_grille, Vector3(side * 0.82, 0.36, 0.43), dark_mat)
    var floor_mesh := BoxMesh.new()
    floor_mesh.size = Vector3(1.48, 0.06, 1.70)
    _add_cabin_detail(cabin, "CabinFloor", floor_mesh, Vector3(0.0, 0.19, 0.05), dark_mat)
    var roof_handle := BoxMesh.new()
    roof_handle.size = Vector3(0.20, 0.035, 0.06)
    for side in [-1.0, 1.0]:
        _add_cabin_detail(cabin, "RoofGrabHandle" + str(side), roof_handle, Vector3(side * 0.57, 1.43, 0.12), dark_mat)


    # Additional Pride cabin finish: seat belts, buckles, visor panels and roof light.
    var belt_mat := _material(Color(0.10, 0.12, 0.13))
    var buckle_mat := _material(Color(0.72, 0.58, 0.16))
    var soft_mat := _material(Color(0.19, 0.20, 0.21))
    for side: float in [-1.0, 1.0]:
        var belt := BoxMesh.new()
        belt.size = Vector3(0.035, 0.58, 0.045)
        var belt_part := _add_cabin_detail(cabin, "FrontSeatBelt" + str(side), belt, Vector3(side * 0.69, 0.88, 0.43), belt_mat)
        belt_part.rotation.z = side * deg_to_rad(24.0)
        var buckle := BoxMesh.new()
        buckle.size = Vector3(0.075, 0.045, 0.055)
        _add_cabin_detail(cabin, "SeatBeltBuckle" + str(side), buckle, Vector3(side * 0.30, 0.48, 0.18), buckle_mat)
        var speaker := CylinderMesh.new()
        speaker.top_radius = 0.085
        speaker.bottom_radius = 0.085
        speaker.height = 0.025
        var speaker_part := _add_cabin_detail(cabin, "DoorSpeaker" + str(side), speaker, Vector3(side * 0.82, 0.39, 0.43), dark_mat)
        speaker_part.rotation.z = PI * 0.5
        var visor := BoxMesh.new()
        visor.size = Vector3(0.48, 0.045, 0.16)
        _add_cabin_detail(cabin, "SunVisor" + str(side), visor, Vector3(side * 0.34, 1.38, -0.78), soft_mat)
    var roof_light := BoxMesh.new()
    roof_light.size = Vector3(0.16, 0.035, 0.10)
    _add_cabin_detail(cabin, "InteriorRoofLight", roof_light, Vector3(0.0, 1.47, 0.02), buckle_mat)
    var dash_lower := BoxMesh.new()
    dash_lower.size = Vector3(1.48, 0.12, 0.22)
    _add_cabin_detail(cabin, "DashboardLowerTrim", dash_lower, Vector3(0.0, 0.68, -0.48), trim_mat)
    for gauge_index in range(3):
        var needle := BoxMesh.new()
        needle.size = Vector3(0.012, 0.095, 0.018)
        var needle_part := _add_cabin_detail(cabin, "GaugeNeedle" + str(gauge_index), needle, Vector3(-0.59 + float(gauge_index) * 0.19, 1.015, -0.89), buckle_mat)
        needle_part.rotation.z = deg_to_rad(-18.0 + float(gauge_index) * 14.0)
    var gear_pattern := BoxMesh.new()
    gear_pattern.size = Vector3(0.12, 0.012, 0.08)
    _add_cabin_detail(cabin, "GearPatternPlate", gear_pattern, Vector3(0.0, 0.985, 0.12), trim_mat)


    # Fine cabin finish: seat stitching, dashboard vent slats and steering badge.
    var stitch_mat := _material(Color(0.42, 0.43, 0.41))
    for side: float in [-1.0, 1.0]:
        for seam_index in range(3):
            var seam := BoxMesh.new()
            seam.size = Vector3(0.012, 0.012, 0.34)
            var seam_part := _add_cabin_detail(cabin, "SeatStitch" + str(side) + "_" + str(seam_index), seam, Vector3(side * 0.48 - 0.19 + float(seam_index) * 0.19, 0.626, 0.30), stitch_mat)
        for vent_index in range(3):
            var slat := BoxMesh.new()
            slat.size = Vector3(0.19, 0.009, 0.012)
            _add_cabin_detail(cabin, "VentSlat" + str(side) + "_" + str(vent_index), slat, Vector3(side * 0.58, 0.87 - float(vent_index) * 0.018, -0.80), trim_mat)
    var steering_badge := CylinderMesh.new()
    steering_badge.top_radius = 0.045
    steering_badge.bottom_radius = 0.045
    steering_badge.height = 0.012
    var badge := _add_cabin_detail(cabin, "SteeringCenterBadge", steering_badge, Vector3(-0.43, 1.27, -0.765), buckle_mat)
    badge.rotation.x = deg_to_rad(68.0)
    var seat_adjuster := BoxMesh.new()
    seat_adjuster.size = Vector3(0.22, 0.025, 0.045)
    for side: float in [-1.0, 1.0]:
        _add_cabin_detail(cabin, "SeatAdjuster" + str(side), seat_adjuster, Vector3(side * 0.48, 0.31, 0.56), dark_mat)


    # Refined Pride dashboard: layered fascia, instrument hood and tactile controls.
    var fascia_mat := _material(Color(0.095, 0.105, 0.112))
    var satin_mat := _material(Color(0.24, 0.25, 0.25))
    var display_mat := StandardMaterial3D.new()
    display_mat.albedo_color = Color(0.025, 0.07, 0.075)
    display_mat.emission_enabled = true
    display_mat.emission = Color(0.04, 0.22, 0.18)
    display_mat.emission_energy_multiplier = 0.35
    var fascia := BoxMesh.new()
    fascia.size = Vector3(1.58, 0.20, 0.10)
    _add_cabin_detail(cabin, "DashboardFasciaLayer", fascia, Vector3(0.0, 0.79, -0.70), fascia_mat)
    var hood := BoxMesh.new()
    hood.size = Vector3(0.68, 0.12, 0.23)
    _add_cabin_detail(cabin, "InstrumentClusterHood", hood, Vector3(-0.40, 1.095, -0.77), dark_mat)
    var display := BoxMesh.new()
    display.size = Vector3(0.30, 0.075, 0.018)
    _add_cabin_detail(cabin, "DashboardDigitalDisplay", display, Vector3(-0.40, 0.965, -0.89), display_mat)
    var trim_line := BoxMesh.new()
    trim_line.size = Vector3(1.48, 0.012, 0.014)
    _add_cabin_detail(cabin, "DashboardSatinTrim", trim_line, Vector3(0.0, 0.735, -0.762), satin_mat)
    for knob_index in range(3):
        var knob := CylinderMesh.new()
        knob.top_radius = 0.027
        knob.bottom_radius = 0.027
        knob.height = 0.025
        var knob_part := _add_cabin_detail(cabin, "ClimateKnob" + str(knob_index), knob, Vector3(-0.09 + float(knob_index) * 0.09, 0.455, -0.315), satin_mat)
        knob_part.rotation.x = deg_to_rad(90.0)
    var glovebox_line := BoxMesh.new()
    glovebox_line.size = Vector3(0.40, 0.012, 0.012)
    _add_cabin_detail(cabin, "GloveboxAccentLine", glovebox_line, Vector3(0.49, 0.655, -0.505), satin_mat)


    # More detailed front seats with layered cushions, bolsters and stitching.
    var seat_fabric := _material(Color(0.105, 0.115, 0.12))
    var seat_side := _material(Color(0.075, 0.082, 0.088))
    var seat_stitch := _material(Color(0.30, 0.31, 0.30))
    for seat_index in range(2):
        var x_pos := -0.43 + float(seat_index) * 0.86
        var cushion := BoxMesh.new()
        cushion.size = Vector3(0.62, 0.16, 0.58)
        _add_cabin_detail(cabin, "SeatCushion" + str(seat_index), cushion, Vector3(x_pos, 0.34, -0.02), seat_fabric)
        var backrest := BoxMesh.new()
        backrest.size = Vector3(0.62, 0.78, 0.18)
        var back_part := _add_cabin_detail(cabin, "SeatBackrest" + str(seat_index), backrest, Vector3(x_pos, 0.76, 0.25), seat_fabric)
        back_part.rotation.x = deg_to_rad(-7.0)
        var headrest := BoxMesh.new()
        headrest.size = Vector3(0.34, 0.22, 0.16)
        _add_cabin_detail(cabin, "SeatHeadrest" + str(seat_index), headrest, Vector3(x_pos, 1.24, 0.28), seat_fabric)
        for side in [-1.0, 1.0]:
            var bolster := BoxMesh.new()
            bolster.size = Vector3(0.10, 0.68, 0.20)
            var bolster_part := _add_cabin_detail(cabin, "SeatBolster" + str(seat_index) + "_" + str(side), bolster, Vector3(x_pos + side * 0.27, 0.77, 0.16), seat_side)
            bolster_part.rotation.x = deg_to_rad(-7.0)
            var seam := BoxMesh.new()
            seam.size = Vector3(0.012, 0.58, 0.012)
            var seam_part := _add_cabin_detail(cabin, "SeatStitch" + str(seat_index) + "_" + str(side), seam, Vector3(x_pos + side * 0.19, 0.77, 0.145), seat_stitch)
            seam_part.rotation.x = deg_to_rad(-7.0)
        var cushion_seam := BoxMesh.new()
        cushion_seam.size = Vector3(0.012, 0.012, 0.42)
        _add_cabin_detail(cabin, "SeatCushionSeam" + str(seat_index), cushion_seam, Vector3(x_pos, 0.425, -0.02), seat_stitch)


    # Refined steering wheel and manual gear selector details.
    var wheel_rubber := _material(Color(0.035, 0.04, 0.043))
    var wheel_trim := _material(Color(0.32, 0.34, 0.35))
    var wheel_ring := TorusMesh.new()
    wheel_ring.inner_radius = 0.018
    wheel_ring.outer_radius = 0.038
    wheel_ring.rings = 12
    wheel_ring.ring_segments = 24
    var wheel := _add_cabin_detail(cabin, "DetailedSteeringWheelRim", wheel_ring, Vector3(-0.43, 1.27, -0.765), wheel_rubber)
    wheel.rotation.x = deg_to_rad(90.0)
    var wheel_hub := CylinderMesh.new()
    wheel_hub.top_radius = 0.075
    wheel_hub.bottom_radius = 0.075
    wheel_hub.height = 0.045
    var hub := _add_cabin_detail(cabin, "SteeringWheelHub", wheel_hub, Vector3(-0.43, 1.27, -0.765), wheel_trim)
    hub.rotation.x = deg_to_rad(90.0)
    for spoke_index in range(3):
        var spoke := BoxMesh.new()
        spoke.size = Vector3(0.035, 0.22, 0.035)
        var spoke_part := _add_cabin_detail(cabin, "SteeringWheelSpoke" + str(spoke_index), spoke, Vector3(-0.43, 1.27, -0.765), wheel_trim)
        spoke_part.rotation.z = deg_to_rad(float(spoke_index) * 120.0)
    var gear_boot := BoxMesh.new()
    gear_boot.size = Vector3(0.16, 0.10, 0.15)
    _add_cabin_detail(cabin, "GearLeverRubberBoot", gear_boot, Vector3(0.0, 0.995, 0.12), wheel_rubber)
    var gear_shaft := CylinderMesh.new()
    gear_shaft.top_radius = 0.012
    gear_shaft.bottom_radius = 0.018
    gear_shaft.height = 0.20
    _add_cabin_detail(cabin, "ManualGearLeverShaft", gear_shaft, Vector3(0.0, 1.13, 0.12), wheel_trim)
    var gear_knob := SphereMesh.new()
    gear_knob.radius = 0.052
    gear_knob.height = 0.10
    _add_cabin_detail(cabin, "ManualGearLeverKnob", gear_knob, Vector3(0.0, 1.25, 0.12), wheel_rubber)
    var shift_mark := BoxMesh.new()
    shift_mark.size = Vector3(0.025, 0.008, 0.025)
    _add_cabin_detail(cabin, "GearKnobShiftMark", shift_mark, Vector3(0.0, 1.295, 0.12), wheel_trim)


    # Instrument cluster finish: dial bezels, calibrated tick marks and unit labels.
    var bezel_mat := _material(Color(0.30, 0.32, 0.33))
    var dial_mark_mat := _material(Color(0.88, 0.89, 0.84))
    var needle_red_mat := _material(Color(0.82, 0.12, 0.075))
    var dial_centers := [Vector2(-0.59, 1.00), Vector2(-0.40, 1.00), Vector2(-0.21, 1.00)]
    for dial_index in range(3):
        var center: Vector2 = dial_centers[dial_index]
        var bezel := TorusMesh.new()
        bezel.inner_radius = 0.066
        bezel.outer_radius = 0.074
        bezel.rings = 8
        bezel.ring_segments = 24
        var bezel_part := _add_cabin_detail(cabin, "InstrumentBezel" + str(dial_index), bezel, Vector3(center.x, center.y, -0.888), bezel_mat)
        bezel_part.rotation.x = PI * 0.5
        for mark_index in range(11):
            var angle := deg_to_rad(-135.0 + float(mark_index) * 27.0)
            var mark := BoxMesh.new()
            mark.size = Vector3(0.006, 0.016 if mark_index % 5 == 0 else 0.010, 0.006)
            var mark_part := _add_cabin_detail(cabin, "DialTick" + str(dial_index) + "_" + str(mark_index), mark, Vector3(center.x + sin(angle) * 0.052, center.y + cos(angle) * 0.052, -0.901), dial_mark_mat)
            mark_part.rotation.z = -angle
        var needle := BoxMesh.new()
        needle.size = Vector3(0.008, 0.055, 0.008)
        var needle_part := _add_cabin_detail(cabin, "InstrumentNeedleTip" + str(dial_index), needle, Vector3(center.x, center.y + 0.018, -0.909), needle_red_mat)
        needle_part.rotation.z = deg_to_rad(-12.0 + float(dial_index) * 12.0)
    var speed_unit := Label3D.new()
    speed_unit.name = "SpeedometerUnitLabel"
    speed_unit.text = "km/h"
    speed_unit.font_size = 24
    speed_unit.pixel_size = 0.001
    speed_unit.modulate = Color(0.92, 0.92, 0.86)
    speed_unit.position = Vector3(-0.59, 0.965, -0.91)
    cabin.add_child(speed_unit)
    var rpm_unit := Label3D.new()
    rpm_unit.name = "TachometerUnitLabel"
    rpm_unit.text = "x1000 r/min"
    rpm_unit.font_size = 17
    rpm_unit.pixel_size = 0.001
    rpm_unit.modulate = Color(0.92, 0.92, 0.86)
    rpm_unit.position = Vector3(-0.40, 0.965, -0.91)
    cabin.add_child(rpm_unit)


    # Cabin material pass: distinct matte plastics, woven-look upholstery and rubber.
    var dashboard_finish := StandardMaterial3D.new()
    dashboard_finish.albedo_color = Color(0.075, 0.083, 0.088)
    dashboard_finish.roughness = 0.94
    dashboard_finish.metallic = 0.02
    var fabric_finish := StandardMaterial3D.new()
    fabric_finish.albedo_color = Color(0.115, 0.125, 0.13)
    fabric_finish.roughness = 1.0
    var rubber_finish := StandardMaterial3D.new()
    rubber_finish.albedo_color = Color(0.035, 0.04, 0.043)
    rubber_finish.roughness = 0.98
    var soft_trim_finish := StandardMaterial3D.new()
    soft_trim_finish.albedo_color = Color(0.20, 0.21, 0.215)
    soft_trim_finish.roughness = 0.88
    var metal_finish := StandardMaterial3D.new()
    metal_finish.albedo_color = Color(0.34, 0.36, 0.37)
    metal_finish.metallic = 0.62
    metal_finish.roughness = 0.34
    for part in cabin.get_children():
        if not (part is MeshInstance3D):
            continue
        var mesh_part := part as MeshInstance3D
        var part_name := mesh_part.name.to_lower()
        if part_name.contains("seat") or part_name.contains("headrest") or part_name.contains("stitch"):
            mesh_part.material_override = fabric_finish
        elif part_name.contains("pedal") or part_name.contains("floor") or part_name.contains("gearboot"):
            mesh_part.material_override = rubber_finish
        elif part_name.contains("dashboard") or part_name.contains("glovebox") or part_name.contains("console") or part_name.contains("vent"):
            mesh_part.material_override = dashboard_finish
        elif part_name.contains("trim") or part_name.contains("door") or part_name.contains("visor"):
            mesh_part.material_override = soft_trim_finish
        elif part_name.contains("spoke") or part_name.contains("bezel") or part_name.contains("adjuster"):
            mesh_part.material_override = metal_finish
    var carpet := BoxMesh.new()
    carpet.size = Vector3(1.38, 0.018, 1.52)
    _add_cabin_detail(cabin, "TexturedCabinCarpet", carpet, Vector3(0.0, 0.225, 0.12), rubber_finish)
    var door_insert := BoxMesh.new()
    door_insert.size = Vector3(0.018, 0.20, 0.52)
    for side: float in [-1.0, 1.0]:
        _add_cabin_detail(cabin, "DoorFabricInsert" + str(side), door_insert, Vector3(side * 0.815, 0.62, 0.04), fabric_finish)

func _build_car_body() -> void:
    var body_material := _material(Color(0.72, 0.08, 0.06))
    var glass_material := _material(Color(0.10, 0.17, 0.22))
    var glass_surface := glass_material as StandardMaterial3D
    if glass_surface:
        glass_surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
        glass_surface.albedo_color.a = 0.48
        glass_surface.roughness = 0.12
        glass_surface.metallic = 0.18
    var mirror_material := _material(Color(0.48, 0.55, 0.60))
    var mirror_surface := mirror_material as StandardMaterial3D
    if mirror_surface:
        mirror_surface.metallic = 0.82
        mirror_surface.roughness = 0.10
    var tire_material := _material(Color(0.035, 0.035, 0.04))
    var trim_material := _material(Color(0.72, 0.72, 0.68))
    var body_surface := body_material as StandardMaterial3D
    if body_surface:
        body_surface.roughness = 0.26
        body_surface.metallic = 0.24
        body_surface.clearcoat_enabled = true
        body_surface.clearcoat = 0.42
    var rim_material := _material(Color(0.58, 0.61, 0.64))
    rim_material.metallic = 0.88
    rim_material.roughness = 0.22
    var rim_dark_material := _material(Color(0.045, 0.05, 0.055))
    rim_dark_material.metallic = 0.25
    rim_dark_material.roughness = 0.38

    _add_box("LowerBody", Vector3(1.85, 0.58, 3.65), Vector3(0.0, 0.78, 0.0), body_material)
    _add_box("Cabin", Vector3(1.55, 0.68, 1.85), Vector3(0.0, 1.36, -0.18), body_material)
    _add_box("FrontWindshield", Vector3(1.43, 0.48, 0.06), Vector3(0.0, 1.43, -1.12), glass_material)
    _add_box("RearWindow", Vector3(1.40, 0.44, 0.06), Vector3(0.0, 1.43, 0.78), glass_material)
    # Side glazing, window seals and mirror assemblies for the Pride sedan.
    var window_seal := _material(Color(0.035, 0.04, 0.045))
    var mirror_shell := _material(Color(0.68, 0.075, 0.055))
    for side: float in [-1.0, 1.0]:
        _add_box("FrontSideWindow", Vector3(0.035, 0.39, 0.72), Vector3(side * 0.785, 1.43, -0.48), glass_material)
        _add_box("RearSideWindow", Vector3(0.035, 0.37, 0.58), Vector3(side * 0.785, 1.43, 0.34), glass_material)
        _add_box("FrontWindowUpperSeal", Vector3(0.035, 0.025, 0.74), Vector3(side * 0.812, 1.635, -0.48), window_seal)
        _add_box("FrontWindowLowerSeal", Vector3(0.035, 0.025, 0.74), Vector3(side * 0.812, 1.225, -0.48), window_seal)
        _add_box("RearWindowUpperSeal", Vector3(0.035, 0.025, 0.60), Vector3(side * 0.812, 1.625, 0.34), window_seal)
        _add_box("RearWindowLowerSeal", Vector3(0.035, 0.025, 0.60), Vector3(side * 0.812, 1.235, 0.34), window_seal)
        _add_box("WindowCenterPillar", Vector3(0.045, 0.40, 0.045), Vector3(side * 0.817, 1.43, -0.06), window_seal)
        _add_box("WindowBeltTrim", Vector3(0.045, 0.035, 1.42), Vector3(side * 0.814, 1.205, -0.06), trim_material)
        _add_box("MirrorMount", Vector3(0.10, 0.075, 0.18), Vector3(side * 0.91, 1.30, -0.88), window_seal)
        _add_box("MirrorHousing", Vector3(0.20, 0.15, 0.27), Vector3(side * 1.015, 1.36, -0.91), mirror_shell)
        _add_box("MirrorGlass", Vector3(0.018, 0.105, 0.205), Vector3(side * 1.121, 1.37, -0.91), mirror_material)
        _add_box("MirrorIndicator", Vector3(0.012, 0.025, 0.13), Vector3(side * 1.13, 1.315, -0.91), trim_material)
    _add_box("FrontWiperLeft", Vector3(0.035, 0.025, 0.48), Vector3(-0.34, 1.20, -1.17), trim_material)
    _add_box("FrontWiperRight", Vector3(0.035, 0.025, 0.48), Vector3(0.18, 1.20, -1.17), trim_material)
    _add_box("RearWiper", Vector3(0.38, 0.025, 0.035), Vector3(0.0, 1.19, 0.82), trim_material)
    # Subtle windshield reflection bands and detailed wiper pivots.
    var glass_glint := _material(Color(0.48, 0.61, 0.67))
    var glint_surface := glass_glint as StandardMaterial3D
    glint_surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glint_surface.albedo_color.a = 0.32
    glint_surface.roughness = 0.12
    _add_box("WindshieldReflectionLeft", Vector3(0.025, 0.36, 0.012), Vector3(-0.56, 1.45, -1.158), glass_glint)
    _add_box("WindshieldReflectionRight", Vector3(0.018, 0.29, 0.012), Vector3(0.48, 1.48, -1.158), glass_glint)
    _add_box("RearGlassReflection", Vector3(0.62, 0.018, 0.012), Vector3(0.0, 1.58, 0.815), glass_glint)
    var wiper_pivot := _material(Color(0.035, 0.04, 0.045))
    _add_box("WiperPivotLeft", Vector3(0.075, 0.045, 0.045), Vector3(-0.34, 1.20, -1.19), wiper_pivot)
    _add_box("WiperPivotRight", Vector3(0.075, 0.045, 0.045), Vector3(0.18, 1.20, -1.19), wiper_pivot)
    _add_box("RearWiperPivot", Vector3(0.075, 0.045, 0.045), Vector3(0.0, 1.19, 0.80), wiper_pivot)

    # Basic visible cabin layout prototype: dashboard, steering wheel and seats.
    var dashboard_material := _material(Color(0.075, 0.085, 0.09))
    var seat_material := _material(Color(0.12, 0.13, 0.14))
    var wheel_material := _material(Color(0.025, 0.025, 0.028))
    _add_box("Dashboard", Vector3(1.42, 0.22, 0.42), Vector3(0.0, 1.08, -1.02), dashboard_material)
    _add_box("InstrumentCluster", Vector3(0.58, 0.16, 0.10), Vector3(-0.38, 1.23, -0.91), wheel_material)
    _add_box("CenterConsole", Vector3(0.30, 0.42, 0.62), Vector3(0.0, 0.92, -0.05), dashboard_material)
    _add_gear_lever(dashboard_material, wheel_material)
    for x: float in [-0.48, 0.48]:
        _add_box("FrontSeatBase", Vector3(0.58, 0.18, 0.62), Vector3(x, 0.94, 0.30), seat_material)
        _add_box("FrontSeatBack", Vector3(0.58, 0.72, 0.18), Vector3(x, 1.34, 0.58), seat_material)
    _add_steering_wheel(wheel_material)
    _add_box("FrontBumper", Vector3(1.92, 0.18, 0.16), Vector3(0.0, 0.52, -1.86), trim_material)
    _add_box("RearBumper", Vector3(1.92, 0.18, 0.16), Vector3(0.0, 0.52, 1.86), trim_material)

    for x in [-0.98, 0.98]:
        for z in [-1.22, 1.22]:
            var wheel := MeshInstance3D.new()
            wheel.name = "Wheel"
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.39
            wheel_mesh.bottom_radius = 0.39
            wheel_mesh.height = 0.22
            wheel.mesh = wheel_mesh
            wheel.rotation.z = PI * 0.5
            wheel.position = Vector3(x, 0.42, z)
            wheel.material_override = tire_material
            add_child(wheel)
            # Raised sidewall rings and restrained tread blocks add tire definition.
            var sidewall_material := _material(Color(0.055, 0.057, 0.06))
            sidewall_material.roughness = 0.92
            for tire_face: float in [-1.0, 1.0]:
                var sidewall_ring := MeshInstance3D.new()
                sidewall_ring.name = "TireSidewallRing"
                var sidewall_mesh := TorusMesh.new()
                sidewall_mesh.inner_radius = 0.315
                sidewall_mesh.outer_radius = 0.335
                sidewall_ring.mesh = sidewall_mesh
                sidewall_ring.position = Vector3(x + tire_face * 0.113, 0.42, z)
                sidewall_ring.rotation.z = PI * 0.5
                sidewall_ring.material_override = sidewall_material
                add_child(sidewall_ring)
            # Directional zig-zag tread blocks across the tire crown.
            var tread_groove_material := _material(Color(0.018, 0.019, 0.021))
            tread_groove_material.roughness = 0.98
            for tread_index in range(28):
                var tread_angle := TAU * float(tread_index) / 28.0
                for tread_lane: float in [-1.0, 0.0, 1.0]:
                    var tread := MeshInstance3D.new()
                    tread.name = "TireTreadBlock"
                    var tread_mesh := BoxMesh.new()
                    tread_mesh.size = Vector3(0.115, 0.035, 0.052)
                    tread.mesh = tread_mesh
                    tread.position = Vector3(x + tread_lane * 0.065, 0.42 + sin(tread_angle) * 0.384, z + cos(tread_angle) * 0.384)
                    tread.rotation.x = tread_angle
                    tread.rotation.y = tread_lane * 0.22
                    tread.material_override = tire_material
                    add_child(tread)
            # Fine circumferential grooves at both shoulders.
            for shoulder: float in [-1.0, 1.0]:
                var groove := MeshInstance3D.new()
                groove.name = "TireShoulderGroove"
                var groove_mesh := TorusMesh.new()
                groove_mesh.inner_radius = 0.365
                groove_mesh.outer_radius = 0.372
                groove.mesh = groove_mesh
                groove.position = Vector3(x + shoulder * 0.075, 0.42, z)
                groove.rotation.z = PI * 0.5
                groove.material_override = tread_groove_material
                add_child(groove)
            # Brake rotor and caliper details, visible through the alloy spokes.
            var brake_rotor_material := _material(Color(0.30, 0.32, 0.33))
            brake_rotor_material.metallic = 0.72
            brake_rotor_material.roughness = 0.48
            var brake_caliper_material := _material(Color(0.58, 0.075, 0.035))
            for brake_side: float in [-1.0, 1.0]:
                var rotor := MeshInstance3D.new()
                rotor.name = "BrakeDiscRotor"
                var rotor_mesh := CylinderMesh.new()
                rotor_mesh.top_radius = 0.215
                rotor_mesh.bottom_radius = 0.215
                rotor_mesh.height = 0.026
                rotor.mesh = rotor_mesh
                rotor.position = Vector3(x + brake_side * 0.087, 0.42, z)
                rotor.rotation.z = PI * 0.5
                rotor.material_override = brake_rotor_material
                add_child(rotor)
            var caliper := MeshInstance3D.new()
            caliper.name = "BrakeCaliper"
            var caliper_mesh := BoxMesh.new()
            caliper_mesh.size = Vector3(0.075, 0.19, 0.13)
            caliper.mesh = caliper_mesh
            caliper.position = Vector3(x + 0.105, 0.55, z - 0.12)
            caliper.material_override = brake_caliper_material
            add_child(caliper)
            # Detailed alloy-style wheel faces on both sides of each tire.
            for face_side: float in [-1.0, 1.0]:
                var rim := MeshInstance3D.new()
                rim.name = "AlloyRim"
                var rim_mesh := TorusMesh.new()
                rim_mesh.inner_radius = 0.185
                rim_mesh.outer_radius = 0.285
                rim.mesh = rim_mesh
                rim.position = Vector3(x + face_side * 0.116, 0.42, z)
                rim.rotation.z = PI * 0.5
                rim.material_override = rim_material
                add_child(rim)
                # Raised polished lip and dark inner barrel for a deeper alloy-wheel look.
                var rim_lip := MeshInstance3D.new()
                rim_lip.name = "AlloyRimOuterLip"
                var lip_mesh := TorusMesh.new()
                lip_mesh.inner_radius = 0.255
                lip_mesh.outer_radius = 0.272
                rim_lip.mesh = lip_mesh
                rim_lip.position = Vector3(x + face_side * 0.124, 0.42, z)
                rim_lip.rotation.z = PI * 0.5
                rim_lip.material_override = rim_material
                add_child(rim_lip)
                var hub := MeshInstance3D.new()
                hub.name = "WheelHub"
                var hub_mesh := CylinderMesh.new()
                hub_mesh.top_radius = 0.105
                hub_mesh.bottom_radius = 0.105
                hub_mesh.height = 0.035
                hub.mesh = hub_mesh
                hub.position = Vector3(x + face_side * 0.132, 0.42, z)
                hub.rotation.z = PI * 0.5
                hub.material_override = rim_dark_material
                add_child(hub)
                var center_cap := MeshInstance3D.new()
                center_cap.name = "WheelCenterCap"
                var cap_mesh := CylinderMesh.new()
                cap_mesh.top_radius = 0.065
                cap_mesh.bottom_radius = 0.065
                cap_mesh.height = 0.045
                center_cap.mesh = cap_mesh
                center_cap.position = Vector3(x + face_side * 0.158, 0.42, z)
                center_cap.rotation.z = PI * 0.5
                center_cap.material_override = rim_material
                add_child(center_cap)
                for spoke_index in range(5):
                    var spoke_angle := TAU * float(spoke_index) / 5.0
                    var spoke := MeshInstance3D.new()
                    spoke.name = "RimSpoke"
                    var spoke_mesh := BoxMesh.new()
                    spoke_mesh.size = Vector3(0.035, 0.045, 0.19)
                    spoke.mesh = spoke_mesh
                    spoke.position = Vector3(x + face_side * 0.137, 0.42 + sin(spoke_angle) * 0.105, z + cos(spoke_angle) * 0.105)
                    spoke.rotation.x = spoke_angle
                    spoke.material_override = rim_material
                    add_child(spoke)
                for bolt_index in range(5):
                    var bolt_angle := TAU * float(bolt_index) / 5.0
                    var bolt := MeshInstance3D.new()
                    bolt.name = "WheelLug"
                    var bolt_mesh := SphereMesh.new()
                    bolt_mesh.radius = 0.018
                    bolt_mesh.height = 0.036
                    bolt.mesh = bolt_mesh
                    bolt.position = Vector3(x + face_side * 0.145, 0.42 + sin(bolt_angle) * 0.145, z + cos(bolt_angle) * 0.145)
                    bolt.material_override = rim_material
                    add_child(bolt)
            all_wheels.append(wheel)
            wheel_rest_positions.append(wheel.position)
            # Raised tread blocks on the tire shoulder improve the visible rubber profile.
            for tread_index: int in range(12):
                var tread := MeshInstance3D.new()
                tread.name = "TireTreadBlock"
                var tread_mesh := BoxMesh.new()
                tread_mesh.size = Vector3(0.235, 0.045, 0.075)
                tread.mesh = tread_mesh
                var tread_angle := TAU * float(tread_index) / 12.0
                tread.position = Vector3(x, 0.42 + sin(tread_angle) * 0.365, z + cos(tread_angle) * 0.365)
                tread.rotation.x = tread_angle
                tread.material_override = tire_material
                add_child(tread)
            if z < 0.0:
                front_wheels.append(wheel)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(1.9, 1.25, 3.7)
    collision.shape = shape
    collision.position = Vector3(0.0, 0.85, 0.0)
    add_child(collision)
    _build_lights()
    # Additional Pride-style exterior details: grille, badge, handles and hood creases.
    var grille_material := _material(Color(0.035, 0.045, 0.05))
    var chrome_material := _material(Color(0.68, 0.70, 0.68))
    var grille_surface := chrome_material as StandardMaterial3D
    if grille_surface:
        grille_surface.metallic = 0.72
        grille_surface.roughness = 0.24
    _add_box("FrontGrille", Vector3(0.78, 0.16, 0.045), Vector3(0.0, 0.79, -1.855), grille_material)
    _add_box("GrilleUpperTrim", Vector3(0.92, 0.035, 0.035), Vector3(0.0, 0.90, -1.87), chrome_material)
    _add_box("FrontBadge", Vector3(0.13, 0.09, 0.025), Vector3(0.0, 0.82, -1.89), chrome_material)
    _add_box("HoodCreaseLeft", Vector3(0.035, 0.018, 0.92), Vector3(-0.57, 1.085, -1.23), chrome_material)
    _add_box("HoodCreaseRight", Vector3(0.035, 0.018, 0.92), Vector3(0.57, 1.085, -1.23), chrome_material)
    for side: float in [-1.0, 1.0]:
        _add_box("DoorHandle", Vector3(0.035, 0.055, 0.19), Vector3(side * 0.94, 0.91, -0.40), chrome_material)
        _add_box("SideMarker", Vector3(0.035, 0.075, 0.12), Vector3(side * 0.94, 0.76, -1.35), chrome_material)
        _add_box("MudFlap", Vector3(0.035, 0.32, 0.22), Vector3(side * 0.94, 0.30, 1.38), grille_material)
    _add_box("RearPlate", Vector3(0.48, 0.12, 0.025), Vector3(0.0, 0.73, 1.86), chrome_material)
    _build_exterior_details(body_material, glass_material, tire_material, trim_material, mirror_material)
    _build_openable_doors(body_material, glass_material, trim_material)
    _build_damage_visuals()
    match vehicle_model_name:
        "پیکان وانت":
            _build_peykan_pickup_details(body_material, glass_material, trim_material)
        "پژو ۲۰۶", "پژو 206", "۲۰۶", "206":
            _build_peugeot_206_details(body_material, glass_material, trim_material)
        "پژو ۴۰۵", "پژو 405", "۴۰۵", "405":
            _build_peugeot_405_details(body_material, glass_material, trim_material)
        "تیبا", "تیبا ۱":
            _build_tiba_sedan_details(body_material, glass_material, trim_material)
        "دنا", "دنا پلاس":
            _build_denaplus_details(body_material, glass_material, trim_material)
        "سمند":
            _build_samand_sedan_details(body_material, glass_material, trim_material)
        _:
            _build_pride_sedan_details(body_material, glass_material, trim_material)
    _build_vehicle_specific_front_details()

func _build_vehicle_specific_front_details() -> void:
    var dark := _material(Color(0.025, 0.032, 0.04))
    var chrome := _material(Color(0.68, 0.71, 0.73))
    var red := _material(Color(0.72, 0.025, 0.025))
    var amber := _material(Color(1.0, 0.38, 0.035))
    var grille_width := 0.82
    var grille_height := 0.15
    match vehicle_model_name:
        "پژو ۲۰۶", "پژو 206", "۲۰۶", "206":
            grille_width = 0.72
            grille_height = 0.12
            _add_box("VehicleFrontBadge", Vector3(0.12, 0.10, 0.035), Vector3(0.0, 0.86, -1.91), chrome)
            _add_box("VehicleLowerIntake", Vector3(1.12, 0.13, 0.045), Vector3(0.0, 0.58, -1.91), dark)
        "پژو ۴۰۵", "پژو 405", "۴۰۵", "405":
            grille_width = 1.02
            _add_box("VehicleFrontChromeBar", Vector3(1.08, 0.035, 0.035), Vector3(0.0, 0.85, -1.91), chrome)
            _add_box("VehicleLowerIntake", Vector3(1.20, 0.12, 0.045), Vector3(0.0, 0.57, -1.91), dark)
        "سمند":
            grille_width = 0.90
            _add_box("VehicleFrontBadge", Vector3(0.16, 0.11, 0.035), Vector3(0.0, 0.85, -1.92), chrome)
            _add_box("VehicleLowerIntake", Vector3(1.18, 0.14, 0.045), Vector3(0.0, 0.58, -1.91), dark)
        "دنا", "دنا پلاس":
            grille_width = 0.88
            grille_height = 0.20
            _add_box("VehicleFrontChromeBar", Vector3(0.96, 0.045, 0.04), Vector3(0.0, 0.89, -1.92), chrome)
            _add_box("VehicleLowerIntake", Vector3(1.22, 0.16, 0.045), Vector3(0.0, 0.56, -1.91), dark)
        "تیبا", "تیبا ۱":
            grille_width = 0.76
            _add_box("VehicleFrontBadge", Vector3(0.12, 0.09, 0.035), Vector3(0.0, 0.84, -1.91), chrome)
        "پیکان وانت":
            grille_width = 0.92
            _add_box("VehicleFrontChromeBar", Vector3(1.02, 0.045, 0.04), Vector3(0.0, 0.84, -1.91), chrome)
        _:
            grille_width = 0.82
    _add_box("VehicleSpecificGrille", Vector3(grille_width, grille_height, 0.045), Vector3(0.0, 0.77, -1.91), dark)
    for side in [-1.0, 1.0]:
        _add_box("VehicleFrontIndicatorTrim", Vector3(0.16, 0.055, 0.025), Vector3(side * 0.78, 0.76, -1.91), amber)
        _add_box("VehicleRearReflectorTrim", Vector3(0.30, 0.045, 0.025), Vector3(side * 0.63, 0.73, 1.91), red)

func _build_openable_doors(body_material: Material, glass_material: Material, trim_material: Material) -> void:
    door_hinges.clear()
    var dark_trim := _material(Color(0.045, 0.05, 0.055))
    for side in [-1.0, 1.0]:
        for row in range(2):
            var front_door := row == 0
            var hinge := Node3D.new()
            hinge.name = ("Left" if side < 0.0 else "Right") + ("FrontDoorHinge" if front_door else "RearDoorHinge")
            hinge.position = Vector3(side * 0.91, 0.88, -0.91 if front_door else 0.05)
            add_child(hinge)
            door_hinges.append(hinge)

            var panel := MeshInstance3D.new()
            panel.name = "DoorPanel"
            var panel_mesh := BoxMesh.new()
            panel_mesh.size = Vector3(0.075, 0.42, 0.86)
            panel.mesh = panel_mesh
            panel.position = Vector3(side * 0.035, -0.01, 0.43)
            panel.material_override = body_material
            hinge.add_child(panel)

            var window := MeshInstance3D.new()
            window.name = "DoorWindow"
            var window_mesh := BoxMesh.new()
            window_mesh.size = Vector3(0.045, 0.34, 0.78)
            window.mesh = window_mesh
            window.position = Vector3(side * 0.035, 0.39, 0.43)
            window.material_override = glass_material
            hinge.add_child(window)

            var sill := MeshInstance3D.new()
            sill.name = "DoorSill"
            var sill_mesh := BoxMesh.new()
            sill_mesh.size = Vector3(0.09, 0.045, 0.88)
            sill.mesh = sill_mesh
            sill.position = Vector3(side * 0.035, 0.22, 0.43)
            sill.material_override = dark_trim
            hinge.add_child(sill)

            var handle := MeshInstance3D.new()
            handle.name = "DoorHandle"
            var handle_mesh := BoxMesh.new()
            handle_mesh.size = Vector3(0.025, 0.045, 0.16)
            handle.mesh = handle_mesh
            handle.position = Vector3(side * 0.08, 0.02, 0.48)
            handle.material_override = trim_material
            hinge.add_child(handle)

func toggle_vehicle_doors() -> void:
    doors_open = not doors_open

func close_vehicle_doors() -> void:
    doors_open = false

func _animate_vehicle_doors(delta: float) -> void:
    for i in range(door_hinges.size()):
        var hinge := door_hinges[i]
        if not is_instance_valid(hinge):
            continue
        var side_sign := -1.0 if i < 2 else 1.0
        var target_angle := 0.0
        if doors_open:
            target_angle = door_open_angle * side_sign
        hinge.rotation.y = lerpf(hinge.rotation.y, target_angle, minf(delta * 6.0, 1.0))

func _build_exterior_details(body_material: Material, glass_material: Material, tire_material: Material, trim_material: Material, mirror_material: Material) -> void:
    var dark_trim := _material(Color(0.055, 0.06, 0.065))
    var chrome := _material(Color(0.72, 0.75, 0.78))
    var rubber := _material(Color(0.018, 0.02, 0.022))
    var red := _material(Color(0.42, 0.018, 0.012))
    var amber := _material(Color(1.0, 0.36, 0.025))
    var mirror_width := 0.16
    var mirror_height := 0.14
    var mirror_length := 0.24
    var side_molding_height := 0.075
    match vehicle_model_name:
        "پژو ۲۰۶", "پژو 206", "۲۰۶", "206":
            mirror_width = 0.18
            mirror_height = 0.13
            mirror_length = 0.22
            side_molding_height = 0.055
        "پژو ۴۰۵", "پژو 405", "۴۰۵", "405", "سمند":
            mirror_width = 0.19
            mirror_height = 0.15
            mirror_length = 0.26
        "دنا", "دنا پلاس":
            mirror_width = 0.20
            mirror_height = 0.14
            mirror_length = 0.27
            side_molding_height = 0.045
        "تیبا", "تیبا ۱":
            mirror_width = 0.15
            mirror_height = 0.13
            mirror_length = 0.21
        "پیکان وانت":
            mirror_width = 0.21
            mirror_height = 0.17
            mirror_length = 0.29
            side_molding_height = 0.09

    # Hood and trunk panel seams, front grille and registration plates.
    _add_box("HoodPanel", Vector3(1.58, 0.035, 0.88), Vector3(0.0, 1.095, -1.30), body_material)
    _add_box("TrunkPanel", Vector3(1.58, 0.035, 0.72), Vector3(0.0, 1.095, 1.38), body_material)
    _add_box("FrontGrille", Vector3(0.72, 0.22, 0.045), Vector3(0.0, 0.78, -1.89), dark_trim)
    for y_offset in [-0.065, 0.0, 0.065]:
        _add_box("GrilleSlat", Vector3(0.62, 0.018, 0.018), Vector3(0.0, 0.78 + y_offset, -1.92), chrome)
    _add_box("FrontPlate", Vector3(0.48, 0.12, 0.025), Vector3(0.0, 0.55, -1.96), chrome)
    _add_box("RearPlate", Vector3(0.48, 0.12, 0.025), Vector3(0.0, 0.70, 1.96), chrome)
    _add_box("RearPlateInset", Vector3(0.40, 0.075, 0.018), Vector3(0.0, 0.70, 1.98), dark_trim)

    # Side glazing, pillars, door handles and protective side strips.
    for side in [-1.0, 1.0]:
        for z_pos in [-0.58, 0.34]:
            _add_box("SideWindow", Vector3(0.035, 0.39, 0.72), Vector3(side * 0.785, 1.51, z_pos), glass_material)
        _add_box("WindowPillar", Vector3(0.07, 0.55, 0.075), Vector3(side * 0.80, 1.48, -0.08), body_material)
        _add_box("DoorHandleFront", Vector3(0.035, 0.045, 0.18), Vector3(side * 0.94, 1.05, -0.48), chrome)
        _add_box("DoorHandleRear", Vector3(0.035, 0.045, 0.18), Vector3(side * 0.94, 1.05, 0.48), chrome)
        _add_box("SideMolding", Vector3(0.035, side_molding_height, 1.48), Vector3(side * 0.94, 0.76, 0.0), dark_trim)
        _add_box("SideMirrorStem", Vector3(0.10, 0.12, 0.10), Vector3(side * 0.88, 1.30, -0.86), dark_trim)
        _add_box("SideMirror", Vector3(mirror_width, mirror_height, mirror_length), Vector3(side * 0.96, 1.34, -0.86), dark_trim)
        _add_box("MirrorGlass", Vector3(0.025, mirror_height * 0.68, mirror_length * 0.70), Vector3(side * 1.045, 1.35, -0.86), mirror_material)
        _add_box("MirrorIndicatorLens", Vector3(0.018, 0.025, mirror_length * 0.56), Vector3(side * 1.052, 1.285, -0.86), amber)
        _add_box("MirrorInnerBezel", Vector3(0.012, mirror_height * 0.82, mirror_length * 0.82), Vector3(side * 1.035, 1.35, -0.86), dark_trim)
        _add_box("FrontMudflap", Vector3(0.035, 0.30, 0.26), Vector3(side * 0.98, 0.38, -1.28), rubber)
        _add_box("RearMudflap", Vector3(0.035, 0.30, 0.26), Vector3(side * 0.98, 0.38, 1.28), rubber)

    # Wheel hubs and simple multi-spoke alloy-style rims.
    for side in [-1.0, 1.0]:
        for z_pos in [-1.22, 1.22]:
            var rim := MeshInstance3D.new()
            rim.name = "WheelRim"
            var rim_mesh := CylinderMesh.new()
            rim_mesh.top_radius = 0.235
            rim_mesh.bottom_radius = 0.235
            rim_mesh.height = 0.235
            rim.mesh = rim_mesh
            rim.rotation.z = PI * 0.5
            rim.position = Vector3(side * 1.105, 0.42, z_pos)
            rim.material_override = chrome
            add_child(rim)
            var hub := MeshInstance3D.new()
            hub.name = "WheelHub"
            var hub_mesh := CylinderMesh.new()
            hub_mesh.top_radius = 0.075
            hub_mesh.bottom_radius = 0.075
            hub_mesh.height = 0.25
            hub.mesh = hub_mesh
            hub.rotation.z = PI * 0.5
            hub.position = Vector3(side * 1.115, 0.42, z_pos)
            hub.material_override = dark_trim
            add_child(hub)

    # Tail reflectors, indicators and windshield wiper details.
    for side in [-1.0, 1.0]:
        _add_box("RearReflector", Vector3(0.24, 0.10, 0.035), Vector3(side * 0.72, 0.70, 1.91), red)
        _add_box("SideRepeater", Vector3(0.035, 0.09, 0.16), Vector3(side * 0.955, 0.90, -0.82), amber)
    _add_box("WiperLeft", Vector3(0.035, 0.025, 0.52), Vector3(-0.34, 1.19, -1.18), dark_trim)
    _add_box("WiperRight", Vector3(0.035, 0.025, 0.52), Vector3(0.25, 1.19, -1.18), dark_trim)

func _build_pride_sedan_details(body_material: Material, glass_material: Material, trim_material: Material) -> void:
    var black := _material(Color(0.035, 0.04, 0.045))
    var chrome := _material(Color(0.72, 0.74, 0.72))
    var glass_edge := _material(Color(0.055, 0.065, 0.07))
    var lamp_white := _material(Color(0.92, 0.88, 0.72))
    var tail_red := _material(Color(0.48, 0.025, 0.018))

    # More recognizable compact-sedan roof and window frame silhouette.
    _add_box("PrideRoofPanel", Vector3(1.38, 0.12, 1.30), Vector3(0.0, 1.82, -0.12), body_material)
    for side in [-1.0, 1.0]:
        _add_box("FrontPillar", Vector3(0.075, 0.66, 0.09), Vector3(side * 0.70, 1.54, -1.02), body_material)
        _add_box("RearPillar", Vector3(0.075, 0.64, 0.09), Vector3(side * 0.70, 1.53, 0.76), body_material)
        _add_box("CenterPillar", Vector3(0.075, 0.62, 0.09), Vector3(side * 0.80, 1.52, -0.08), body_material)
        _add_box("FrontDoorSeam", Vector3(0.018, 0.48, 0.018), Vector3(side * 0.952, 0.91, -0.08), black)
        _add_box("RearDoorSeam", Vector3(0.018, 0.48, 0.018), Vector3(side * 0.952, 0.91, 0.90), black)
        _add_box("SideSkirt", Vector3(0.08, 0.12, 1.95), Vector3(side * 0.91, 0.48, 0.0), black)
        _add_box("FrontFenderMarker", Vector3(0.035, 0.10, 0.20), Vector3(side * 0.96, 0.91, -1.45), lamp_white)
        _add_box("RoofRainGutter", Vector3(0.035, 0.035, 1.20), Vector3(side * 0.70, 1.89, -0.12), chrome)

    # Hood character lines, front fascia and rear trunk trim.
    for side in [-1.0, 1.0]:
        _add_box("HoodCrease", Vector3(0.025, 0.018, 0.72), Vector3(side * 0.55, 1.12, -1.32), trim_material)
    _add_box("FrontLowerIntake", Vector3(0.90, 0.12, 0.045), Vector3(0.0, 0.61, -1.91), black)
    _add_box("FrontBadge", Vector3(0.12, 0.12, 0.035), Vector3(0.0, 0.80, -1.95), chrome)
    _add_box("RearTrunkTrim", Vector3(0.82, 0.055, 0.035), Vector3(0.0, 0.88, 1.91), chrome)
    _add_box("RearLowerValance", Vector3(1.25, 0.12, 0.05), Vector3(0.0, 0.48, 1.89), black)

    # More defined headlamp and tail-lamp housings, with amber indicator sections.
    for side in [-1.0, 1.0]:
        _add_box("HeadlampHousing", Vector3(0.48, 0.24, 0.10), Vector3(side * 0.66, 0.94, -1.88), black)
        _add_box("HeadlampLens", Vector3(0.40, 0.17, 0.035), Vector3(side * 0.66, 0.95, -1.94), lamp_white)
        _add_box("HeadlampIndicator", Vector3(0.10, 0.15, 0.04), Vector3(side * 0.82, 0.94, -1.95), _material(Color(1.0, 0.36, 0.025)))
        _add_box("TailLampHousing", Vector3(0.34, 0.36, 0.09), Vector3(side * 0.72, 0.91, 1.89), black)
        _add_box("TailLampLens", Vector3(0.27, 0.27, 0.04), Vector3(side * 0.72, 0.92, 1.94), tail_red)
        _add_box("RearIndicatorLens", Vector3(0.10, 0.12, 0.045), Vector3(side * 0.72, 0.78, 1.95), lamp_white)

    # Exterior details: fuel flap, exhaust tip and short radio antenna.
    _add_box("FuelFillerDoor", Vector3(0.025, 0.20, 0.22), Vector3(0.94, 1.02, 1.12), trim_material)
    _add_box("ExhaustTip", Vector3(0.12, 0.09, 0.22), Vector3(-0.68, 0.39, 1.94), chrome)
    _add_box("RadioAntennaBase", Vector3(0.08, 0.04, 0.08), Vector3(0.48, 1.91, 0.62), black)
    _add_box("RadioAntenna", Vector3(0.025, 0.30, 0.025), Vector3(0.48, 2.08, 0.62), black)

    # Final exterior trim pass: wheel-arch edging, side glass and practical details.
    var arch_material := _material(Color(0.055, 0.06, 0.065))
    var window_material := _material(Color(0.055, 0.095, 0.12))
    var rubber_material := _material(Color(0.025, 0.028, 0.03))
    var glass_surface := window_material as StandardMaterial3D
    glass_surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    glass_surface.albedo_color.a = 0.58
    glass_surface.roughness = 0.16
    for side: float in [-1.0, 1.0]:
        for wheel_z: float in [-1.22, 1.22]:
            var arch := MeshInstance3D.new()
            arch.name = "PrideWheelArchTrim"
            var arch_mesh := TorusMesh.new()
            arch_mesh.inner_radius = 0.405
            arch_mesh.outer_radius = 0.455
            arch.mesh = arch_mesh
            arch.position = Vector3(side * 0.965, 0.43, wheel_z)
            arch.rotation.y = PI * 0.5
            arch.material_override = arch_material
            add_child(arch)
        _add_box("PrideFrontSideGlass", Vector3(0.035, 0.35, 0.72), Vector3(side * 0.79, 1.55, -0.48), window_material)
        _add_box("PrideRearSideGlass", Vector3(0.035, 0.32, 0.48), Vector3(side * 0.79, 1.54, 0.40), window_material)
        _add_box("PrideWindowBeltTrim", Vector3(0.045, 0.045, 1.30), Vector3(side * 0.80, 1.34, -0.08), rubber_material)
        _add_box("PrideMirrorBase", Vector3(0.09, 0.10, 0.12), Vector3(side * 0.91, 1.30, -0.87), black)
        _add_box("PrideMirrorGlass", Vector3(0.045, 0.14, 0.20), Vector3(side * 0.99, 1.36, -0.87), chrome)
        _add_box("PrideMirrorHousing", Vector3(0.12, 0.19, 0.25), Vector3(side * 1.015, 1.36, -0.87), black)
        _add_box("PrideMirrorIndicator", Vector3(0.018, 0.035, 0.12), Vector3(side * 1.078, 1.31, -0.87), _material(Color(1.0, 0.34, 0.02)))
        _add_box("PrideMudguardEdge", Vector3(0.035, 0.045, 0.66), Vector3(side * 0.97, 0.24, 0.0), rubber_material)
    # Rear-window defroster strips and boot-lid panel line.
    for line_index in range(6):
        var defroster := BoxMesh.new()
        defroster.size = Vector3(1.12, 0.012, 0.012)
        var line := MeshInstance3D.new()
        line.name = "PrideRearWindowDefroster"
        line.mesh = defroster
        line.position = Vector3(0.0, 1.48 - float(line_index) * 0.055, 0.815)
        line.material_override = chrome
        add_child(line)
    _add_box("PrideTrunkPanelLine", Vector3(1.38, 0.018, 0.018), Vector3(0.0, 1.02, 1.90), black)
    _add_box("PrideRearReflector", Vector3(0.42, 0.055, 0.025), Vector3(0.0, 0.70, 1.94), tail_red)

    # Body-shape refinement: layered bumpers, hood edge, rocker and trunk contours.
    var bumper_black := _material(Color(0.045, 0.05, 0.055))
    var body_highlight := _material(Color(0.34, 0.36, 0.38))
    var grille_dark := _material(Color(0.018, 0.022, 0.025))
    var reflector := _material(Color(0.78, 0.025, 0.012))
    # Front bumper upper/lower lips and recessed air intake.
    _add_box("PrideFrontBumperMain", Vector3(1.72, 0.22, 0.16), Vector3(0.0, 0.52, -1.88), body_material)
    _add_box("PrideFrontBumperLowerLip", Vector3(1.62, 0.055, 0.12), Vector3(0.0, 0.405, -1.91), bumper_black)
    _add_box("PrideFrontBumperUpperLine", Vector3(1.58, 0.025, 0.035), Vector3(0.0, 0.635, -1.965), body_highlight)
    _add_box("PrideFrontAirIntakeInset", Vector3(0.72, 0.085, 0.025), Vector3(0.0, 0.535, -1.975), grille_dark)
    for side: float in [-1.0, 1.0]:
        _add_box("PrideFrontBumperCorner", Vector3(0.12, 0.14, 0.08), Vector3(side * 0.80, 0.51, -1.94), bumper_black)
        _add_box("PrideFrontFogBlank", Vector3(0.13, 0.075, 0.025), Vector3(side * 0.67, 0.52, -1.985), chrome)
        _add_box("PrideRearBumperMain", Vector3(1.72, 0.22, 0.16), Vector3(0.0, 0.52, 1.88), body_material)
        _add_box("PrideRearBumperCorner", Vector3(0.12, 0.14, 0.08), Vector3(side * 0.80, 0.51, 1.94), bumper_black)
        _add_box("PrideRearBumperReflector", Vector3(0.18, 0.045, 0.025), Vector3(side * 0.62, 0.52, 1.985), reflector)
        _add_box("PrideHoodOuterEdge", Vector3(0.025, 0.025, 1.16), Vector3(side * 0.78, 1.105, -1.24), body_highlight)
        _add_box("PrideLowerDoorRidge", Vector3(0.025, 0.055, 1.34), Vector3(side * 0.963, 0.69, -0.02), body_highlight)
    _add_box("PrideHoodFrontSeam", Vector3(1.42, 0.018, 0.018), Vector3(0.0, 1.105, -1.82), black)
    _add_box("PrideTrunkRearSeam", Vector3(1.34, 0.018, 0.018), Vector3(0.0, 1.105, 1.82), black)
    _add_box("PrideRearBumperLowerTrim", Vector3(1.45, 0.055, 0.06), Vector3(0.0, 0.405, 1.93), bumper_black)
    _add_box("PrideFrontLicensePlateFrame", Vector3(0.48, 0.13, 0.025), Vector3(0.0, 0.70, -1.985), chrome)
    _add_box("PrideFrontLicensePlate", Vector3(0.42, 0.09, 0.012), Vector3(0.0, 0.70, -2.002), _material(Color(0.88, 0.89, 0.86)))

func _build_peugeot_206_details(body_material: Material, glass_material: Material, trim_material: Material) -> void:
    var black := _material(Color(0.025, 0.03, 0.035))
    var dark_glass := _material(Color(0.055, 0.095, 0.12))
    var silver := _material(Color(0.70, 0.73, 0.75))
    var red := _material(Color(0.55, 0.018, 0.012))
    var amber := _material(Color(1.0, 0.32, 0.02))

    # Compact hatchback silhouette: shorter rear, rounded roof and sloped glass.
    _add_box("P206_Roof", Vector3(1.42, 0.12, 1.18), Vector3(0.0, 1.82, -0.02), body_material)
    _add_box("P206_RearHatch", Vector3(1.38, 0.56, 0.10), Vector3(0.0, 1.38, 1.48), body_material)
    _add_box("P206_RearGlass", Vector3(1.20, 0.40, 0.035), Vector3(0.0, 1.55, 1.55), dark_glass)
    for side in [-1.0, 1.0]:
        _add_box("P206_A_Pillar", Vector3(0.075, 0.62, 0.10), Vector3(side * 0.70, 1.53, -0.93), body_material)
        _add_box("P206_C_Pillar", Vector3(0.09, 0.62, 0.12), Vector3(side * 0.70, 1.52, 0.68), body_material)
        _add_box("P206_WindowBelt", Vector3(0.035, 0.07, 1.42), Vector3(side * 0.79, 1.28, -0.05), black)
        _add_box("P206_SideWindowFront", Vector3(0.035, 0.37, 0.80), Vector3(side * 0.79, 1.53, -0.43), dark_glass)
        _add_box("P206_SideWindowRear", Vector3(0.035, 0.34, 0.42), Vector3(side * 0.79, 1.52, 0.36), dark_glass)
        _add_box("P206_DoorHandle", Vector3(0.035, 0.045, 0.16), Vector3(side * 0.95, 1.04, -0.20), silver)
        _add_box("P206_Mirror", Vector3(0.16, 0.14, 0.22), Vector3(side * 0.96, 1.36, -0.83), black)
        _add_box("P206_SideMolding", Vector3(0.035, 0.065, 1.40), Vector3(side * 0.94, 0.76, 0.0), black)

    # Distinctive front fascia and swept headlamp housings.
    _add_box("P206_FrontGrille", Vector3(0.78, 0.16, 0.045), Vector3(0.0, 0.79, -1.91), black)
    _add_box("P206_LowerAirIntake", Vector3(1.12, 0.14, 0.05), Vector3(0.0, 0.59, -1.92), black)
    _add_box("P206_FrontBadge", Vector3(0.12, 0.12, 0.035), Vector3(0.0, 0.88, -1.95), silver)
    for side in [-1.0, 1.0]:
        _add_box("P206_HeadlampHousing", Vector3(0.48, 0.20, 0.09), Vector3(side * 0.66, 0.96, -1.87), black)
        _add_box("P206_HeadlampLens", Vector3(0.40, 0.13, 0.035), Vector3(side * 0.66, 0.97, -1.93), silver)
        _add_box("P206_FrontIndicator", Vector3(0.10, 0.10, 0.035), Vector3(side * 0.83, 0.91, -1.94), amber)
        _add_box("P206_TailLampHousing", Vector3(0.30, 0.36, 0.08), Vector3(side * 0.72, 0.94, 1.88), black)
        _add_box("P206_TailLampLens", Vector3(0.23, 0.29, 0.035), Vector3(side * 0.72, 0.95, 1.93), red)
    _add_box("P206_RearBumperTrim", Vector3(1.65, 0.16, 0.10), Vector3(0.0, 0.52, 1.88), black)
    _add_box("P206_FrontBumperLip", Vector3(1.60, 0.10, 0.09), Vector3(0.0, 0.46, -1.88), black)
    _add_box("P206_RearWiper", Vector3(0.42, 0.025, 0.035), Vector3(0.0, 1.72, 1.61), black)
    _add_box("P206_RoofAntenna", Vector3(0.025, 0.22, 0.025), Vector3(0.42, 1.99, 0.48), black)
    _add_box("P206_Exhaust", Vector3(0.12, 0.08, 0.18), Vector3(-0.66, 0.38, 1.94), silver)

func _build_samand_sedan_details(body_material: Material, glass_material: Material, trim_material: Material) -> void:
    var black := _material(Color(0.025, 0.03, 0.035))
    var dark_glass := _material(Color(0.055, 0.09, 0.12))
    var chrome := _material(Color(0.72, 0.75, 0.76))
    var red := _material(Color(0.50, 0.018, 0.012))
    var amber := _material(Color(1.0, 0.34, 0.025))

    # Longer three-box sedan roof, rear deck and defined window pillars.
    _add_box("Samand_RoofPanel", Vector3(1.48, 0.13, 1.48), Vector3(0.0, 1.82, -0.02), body_material)
    _add_box("Samand_RearDeck", Vector3(1.62, 0.12, 0.68), Vector3(0.0, 1.12, 1.43), body_material)
    _add_box("Samand_FrontHood", Vector3(1.62, 0.10, 0.82), Vector3(0.0, 1.12, -1.42), body_material)
    for side in [-1.0, 1.0]:
        _add_box("Samand_A_Pillar", Vector3(0.08, 0.66, 0.10), Vector3(side * 0.72, 1.53, -1.02), body_material)
        _add_box("Samand_B_Pillar", Vector3(0.075, 0.62, 0.10), Vector3(side * 0.80, 1.52, -0.12), body_material)
        _add_box("Samand_C_Pillar", Vector3(0.08, 0.64, 0.10), Vector3(side * 0.72, 1.52, 0.82), body_material)
        _add_box("Samand_FrontSideGlass", Vector3(0.035, 0.38, 0.74), Vector3(side * 0.79, 1.53, -0.56), dark_glass)
        _add_box("Samand_RearSideGlass", Vector3(0.035, 0.36, 0.70), Vector3(side * 0.79, 1.52, 0.39), dark_glass)
        _add_box("Samand_DoorHandleFront", Vector3(0.035, 0.045, 0.17), Vector3(side * 0.95, 1.04, -0.48), chrome)
        _add_box("Samand_DoorHandleRear", Vector3(0.035, 0.045, 0.17), Vector3(side * 0.95, 1.04, 0.53), chrome)
        _add_box("Samand_SideMolding", Vector3(0.035, 0.07, 1.65), Vector3(side * 0.94, 0.76, 0.02), black)
        _add_box("Samand_SideMirror", Vector3(0.17, 0.14, 0.23), Vector3(side * 0.97, 1.34, -0.88), black)
        _add_box("Samand_RoofGutter", Vector3(0.03, 0.035, 1.36), Vector3(side * 0.73, 1.90, -0.02), chrome)

    # Sedan-specific grille, headlamp and rear lamp arrangement.
    _add_box("Samand_FrontGrilleFrame", Vector3(0.86, 0.24, 0.055), Vector3(0.0, 0.82, -1.91), chrome)
    _add_box("Samand_FrontGrilleInset", Vector3(0.74, 0.16, 0.025), Vector3(0.0, 0.82, -1.95), black)
    for y_offset in [-0.045, 0.0, 0.045]:
        _add_box("Samand_GrilleBar", Vector3(0.68, 0.014, 0.015), Vector3(0.0, 0.82 + y_offset, -1.97), chrome)
    _add_box("Samand_LowerIntake", Vector3(1.12, 0.12, 0.05), Vector3(0.0, 0.59, -1.91), black)
    for side in [-1.0, 1.0]:
        _add_box("Samand_HeadlampHousing", Vector3(0.48, 0.22, 0.09), Vector3(side * 0.67, 0.96, -1.88), black)
        _add_box("Samand_HeadlampLens", Vector3(0.40, 0.15, 0.035), Vector3(side * 0.67, 0.97, -1.94), chrome)
        _add_box("Samand_FrontIndicator", Vector3(0.10, 0.12, 0.035), Vector3(side * 0.83, 0.91, -1.95), amber)
        _add_box("Samand_TailLampHousing", Vector3(0.34, 0.30, 0.08), Vector3(side * 0.70, 0.91, 1.89), black)
        _add_box("Samand_TailLampLens", Vector3(0.27, 0.23, 0.035), Vector3(side * 0.70, 0.92, 1.94), red)
    _add_box("Samand_RearChromeStrip", Vector3(1.10, 0.045, 0.03), Vector3(0.0, 0.83, 1.94), chrome)
    _add_box("Samand_RearBumperTrim", Vector3(1.78, 0.16, 0.10), Vector3(0.0, 0.51, 1.88), black)
    _add_box("Samand_FrontBumperLip", Vector3(1.72, 0.10, 0.09), Vector3(0.0, 0.46, -1.88), black)
    _add_box("Samand_TrunkBadge", Vector3(0.22, 0.08, 0.025), Vector3(0.0, 1.00, 1.92), chrome)
    _add_box("Samand_RearWindowWiper", Vector3(0.42, 0.025, 0.03), Vector3(0.0, 1.69, 0.94), black)
    _add_box("Samand_ExhaustTip", Vector3(0.13, 0.08, 0.18), Vector3(-0.68, 0.38, 1.94), chrome)

func _build_peykan_pickup_details(body_material: Material, glass_material: Material, trim_material: Material) -> void:
    var black := _material(Color(0.025, 0.028, 0.03))
    var dark_glass := _material(Color(0.055, 0.085, 0.10))
    var silver := _material(Color(0.68, 0.70, 0.69))
    var red := _material(Color(0.48, 0.018, 0.012))
    var amber := _material(Color(1.0, 0.32, 0.02))

    # Compact single-cab pickup: upright cabin and open rear cargo bed.
    _add_box("PeykanPickup_CabRoof", Vector3(1.48, 0.14, 1.12), Vector3(0.0, 1.78, -0.57), body_material)
    _add_box("PeykanPickup_Windshield", Vector3(1.34, 0.48, 0.045), Vector3(0.0, 1.43, -1.18), dark_glass)
    _add_box("PeykanPickup_RearCabWindow", Vector3(1.12, 0.34, 0.045), Vector3(0.0, 1.43, 0.12), dark_glass)
    _add_box("PeykanPickup_CabRearWall", Vector3(1.48, 0.60, 0.09), Vector3(0.0, 1.37, 0.19), body_material)
    for side in [-1.0, 1.0]:
        _add_box("PeykanPickup_A_Pillar", Vector3(0.075, 0.68, 0.09), Vector3(side * 0.70, 1.48, -1.02), body_material)
        _add_box("PeykanPickup_DoorWindow", Vector3(0.035, 0.40, 0.76), Vector3(side * 0.76, 1.49, -0.50), dark_glass)
        _add_box("PeykanPickup_B_Pillar", Vector3(0.07, 0.62, 0.09), Vector3(side * 0.76, 1.46, -0.06), body_material)
        _add_box("PeykanPickup_Mirror", Vector3(0.16, 0.13, 0.20), Vector3(side * 0.94, 1.30, -0.91), black)
        _add_box("PeykanPickup_DoorHandle", Vector3(0.035, 0.045, 0.16), Vector3(side * 0.91, 1.02, -0.43), silver)

    # Cargo floor, raised side panels, wheel-side guards and tailgate.
    _add_box("PeykanPickup_BedFloor", Vector3(1.54, 0.10, 1.45), Vector3(0.0, 0.91, 1.13), black)
    _add_box("PeykanPickup_BedFrontPanel", Vector3(1.54, 0.50, 0.10), Vector3(0.0, 1.17, 0.39), body_material)
    _add_box("PeykanPickup_Tailgate", Vector3(1.58, 0.48, 0.10), Vector3(0.0, 1.16, 1.88), body_material)
    for side in [-1.0, 1.0]:
        _add_box("PeykanPickup_BedSide", Vector3(0.10, 0.48, 1.48), Vector3(side * 0.82, 1.16, 1.13), body_material)
        _add_box("PeykanPickup_BedRail", Vector3(0.12, 0.055, 1.50), Vector3(side * 0.82, 1.42, 1.13), silver)
        _add_box("PeykanPickup_FrontFenderTrim", Vector3(0.055, 0.16, 0.72), Vector3(side * 0.94, 0.68, -1.15), black)
        _add_box("PeykanPickup_RearFenderTrim", Vector3(0.055, 0.16, 0.72), Vector3(side * 0.94, 0.68, 1.20), black)

    # Classic front fascia, rectangular lamps and simple rear lights.
    _add_box("PeykanPickup_Grille", Vector3(0.78, 0.22, 0.055), Vector3(0.0, 0.82, -1.91), black)
    for side in [-1.0, 1.0]:
        _add_box("PeykanPickup_Headlamp", Vector3(0.38, 0.22, 0.07), Vector3(side * 0.66, 0.91, -1.89), silver)
        _add_box("PeykanPickup_Indicator", Vector3(0.11, 0.12, 0.04), Vector3(side * 0.88, 0.82, -1.90), amber)
        _add_box("PeykanPickup_TailLamp", Vector3(0.16, 0.27, 0.07), Vector3(side * 0.72, 0.93, 1.93), red)
    _add_box("PeykanPickup_FrontBumper", Vector3(1.82, 0.14, 0.12), Vector3(0.0, 0.48, -1.88), silver)
    _add_box("PeykanPickup_RearBumper", Vector3(1.72, 0.13, 0.12), Vector3(0.0, 0.49, 1.91), silver)
    _add_box("PeykanPickup_Exhaust", Vector3(0.12, 0.08, 0.18), Vector3(-0.68, 0.36, 1.92), silver)

func _build_peugeot_405_details(body_material: Material, glass_material: Material, trim_material: Material) -> void:
    var black := _material(Color(0.025, 0.03, 0.035))
    var glass := _material(Color(0.06, 0.10, 0.13))
    var chrome := _material(Color(0.70, 0.72, 0.73))
    var red := _material(Color(0.48, 0.018, 0.012))
    var amber := _material(Color(1.0, 0.34, 0.02))
    _add_box("P405_Roof", Vector3(1.50, 0.13, 1.58), Vector3(0.0, 1.81, -0.02), body_material)
    _add_box("P405_Hood", Vector3(1.62, 0.10, 0.82), Vector3(0.0, 1.12, -1.42), body_material)
    _add_box("P405_Trunk", Vector3(1.62, 0.12, 0.68), Vector3(0.0, 1.12, 1.43), body_material)
    for side in [-1.0, 1.0]:
        _add_box("P405_A_Pillar", Vector3(0.08, 0.64, 0.10), Vector3(side * 0.72, 1.51, -1.02), body_material)
        _add_box("P405_B_Pillar", Vector3(0.07, 0.62, 0.10), Vector3(side * 0.79, 1.51, -0.12), body_material)
        _add_box("P405_C_Pillar", Vector3(0.08, 0.62, 0.10), Vector3(side * 0.72, 1.51, 0.83), body_material)
        _add_box("P405_FrontGlass", Vector3(0.035, 0.37, 0.72), Vector3(side * 0.79, 1.52, -0.56), glass)
        _add_box("P405_RearGlass", Vector3(0.035, 0.35, 0.68), Vector3(side * 0.79, 1.51, 0.39), glass)
        _add_box("P405_Mirror", Vector3(0.16, 0.13, 0.20), Vector3(side * 0.96, 1.32, -0.88), black)
        _add_box("P405_HandleFront", Vector3(0.035, 0.045, 0.16), Vector3(side * 0.95, 1.04, -0.47), chrome)
        _add_box("P405_HandleRear", Vector3(0.035, 0.045, 0.16), Vector3(side * 0.95, 1.04, 0.53), chrome)
        _add_box("P405_SideMolding", Vector3(0.035, 0.06, 1.60), Vector3(side * 0.94, 0.75, 0.02), black)
    _add_box("P405_Grille", Vector3(0.80, 0.22, 0.05), Vector3(0.0, 0.83, -1.92), black)
    for side in [-1.0, 1.0]:
        _add_box("P405_Headlamp", Vector3(0.42, 0.20, 0.07), Vector3(side * 0.67, 0.94, -1.91), chrome)
        _add_box("P405_Indicator", Vector3(0.11, 0.12, 0.04), Vector3(side * 0.86, 0.83, -1.92), amber)
        _add_box("P405_TailLamp", Vector3(0.30, 0.29, 0.07), Vector3(side * 0.70, 0.91, 1.93), red)
    _add_box("P405_FrontBumper", Vector3(1.82, 0.14, 0.10), Vector3(0.0, 0.48, -1.89), black)
    _add_box("P405_RearBumper", Vector3(1.82, 0.14, 0.10), Vector3(0.0, 0.48, 1.89), black)
    _add_box("P405_Exhaust", Vector3(0.12, 0.08, 0.17), Vector3(-0.68, 0.37, 1.94), chrome)


func _build_tiba_sedan_details(body_material: Material, glass_material: Material, trim_material: Material) -> void:
    var black := _material(Color(0.025, 0.03, 0.035))
    var glass := _material(Color(0.055, 0.09, 0.12))
    var silver := _material(Color(0.72, 0.74, 0.75))
    var red := _material(Color(0.50, 0.02, 0.015))
    var amber := _material(Color(1.0, 0.34, 0.02))
    _add_box("Tiba_Roof", Vector3(1.44, 0.12, 1.42), Vector3(0.0, 1.80, -0.05), body_material)
    _add_box("Tiba_Hood", Vector3(1.60, 0.09, 0.82), Vector3(0.0, 1.10, -1.42), body_material)
    _add_box("Tiba_Trunk", Vector3(1.58, 0.11, 0.62), Vector3(0.0, 1.10, 1.43), body_material)
    for side in [-1.0, 1.0]:
        _add_box("Tiba_A_Pillar", Vector3(0.075, 0.62, 0.09), Vector3(side * 0.70, 1.49, -1.00), body_material)
        _add_box("Tiba_B_Pillar", Vector3(0.07, 0.60, 0.09), Vector3(side * 0.77, 1.49, -0.10), body_material)
        _add_box("Tiba_C_Pillar", Vector3(0.075, 0.60, 0.09), Vector3(side * 0.70, 1.49, 0.78), body_material)
        _add_box("Tiba_FrontWindow", Vector3(0.035, 0.35, 0.70), Vector3(side * 0.76, 1.50, -0.55), glass)
        _add_box("Tiba_RearWindow", Vector3(0.035, 0.34, 0.66), Vector3(side * 0.76, 1.49, 0.35), glass)
        _add_box("Tiba_Mirror", Vector3(0.15, 0.13, 0.19), Vector3(side * 0.93, 1.30, -0.87), black)
        _add_box("Tiba_DoorHandleFront", Vector3(0.035, 0.04, 0.15), Vector3(side * 0.93, 1.02, -0.45), silver)
        _add_box("Tiba_DoorHandleRear", Vector3(0.035, 0.04, 0.15), Vector3(side * 0.93, 1.02, 0.48), silver)
    _add_box("Tiba_Grille", Vector3(0.72, 0.20, 0.05), Vector3(0.0, 0.82, -1.91), black)
    _add_box("Tiba_GrilleBar", Vector3(0.64, 0.025, 0.02), Vector3(0.0, 0.84, -1.94), silver)
    for side in [-1.0, 1.0]:
        _add_box("Tiba_Headlamp", Vector3(0.43, 0.19, 0.07), Vector3(side * 0.66, 0.93, -1.90), silver)
        _add_box("Tiba_Indicator", Vector3(0.10, 0.10, 0.035), Vector3(side * 0.86, 0.84, -1.92), amber)
        _add_box("Tiba_TailLamp", Vector3(0.27, 0.29, 0.07), Vector3(side * 0.70, 0.91, 1.92), red)
    _add_box("Tiba_FrontBumper", Vector3(1.78, 0.14, 0.10), Vector3(0.0, 0.48, -1.88), black)
    _add_box("Tiba_RearBumper", Vector3(1.78, 0.14, 0.10), Vector3(0.0, 0.48, 1.88), black)


func _build_denaplus_details(body_material: Material, glass_material: Material, trim_material: Material) -> void:
    var black := _material(Color(0.02, 0.025, 0.03))
    var glass := _material(Color(0.045, 0.08, 0.11))
    var chrome := _material(Color(0.72, 0.74, 0.75))
    var red := _material(Color(0.48, 0.015, 0.012))
    var amber := _material(Color(1.0, 0.32, 0.02))
    _add_box("DenaPlus_Roof", Vector3(1.48, 0.13, 1.48), Vector3(0.0, 1.83, -0.03), body_material)
    _add_box("DenaPlus_Hood", Vector3(1.64, 0.10, 0.84), Vector3(0.0, 1.12, -1.42), body_material)
    _add_box("DenaPlus_Trunk", Vector3(1.62, 0.12, 0.68), Vector3(0.0, 1.12, 1.43), body_material)
    for side in [-1.0, 1.0]:
        _add_box("DenaPlus_A_Pillar", Vector3(0.08, 0.65, 0.10), Vector3(side * 0.72, 1.53, -1.02), body_material)
        _add_box("DenaPlus_B_Pillar", Vector3(0.07, 0.62, 0.10), Vector3(side * 0.79, 1.52, -0.12), body_material)
        _add_box("DenaPlus_C_Pillar", Vector3(0.08, 0.63, 0.10), Vector3(side * 0.72, 1.52, 0.82), body_material)
        _add_box("DenaPlus_FrontGlass", Vector3(0.035, 0.37, 0.73), Vector3(side * 0.79, 1.53, -0.56), glass)
        _add_box("DenaPlus_RearGlass", Vector3(0.035, 0.35, 0.69), Vector3(side * 0.79, 1.52, 0.39), glass)
        _add_box("DenaPlus_Mirror", Vector3(0.16, 0.13, 0.20), Vector3(side * 0.96, 1.34, -0.88), black)
        _add_box("DenaPlus_ChromeSill", Vector3(0.035, 0.045, 1.62), Vector3(side * 0.94, 0.64, 0.03), chrome)
    _add_box("DenaPlus_GrilleFrame", Vector3(0.90, 0.27, 0.06), Vector3(0.0, 0.83, -1.92), chrome)
    _add_box("DenaPlus_Grille", Vector3(0.78, 0.17, 0.025), Vector3(0.0, 0.83, -1.96), black)
    for side in [-1.0, 1.0]:
        _add_box("DenaPlus_Headlamp", Vector3(0.46, 0.20, 0.07), Vector3(side * 0.68, 0.95, -1.92), chrome)
        _add_box("DenaPlus_Indicator", Vector3(0.10, 0.10, 0.035), Vector3(side * 0.87, 0.86, -1.93), amber)
        _add_box("DenaPlus_TailLamp", Vector3(0.28, 0.32, 0.07), Vector3(side * 0.70, 0.92, 1.93), red)
    _add_box("DenaPlus_FrontBumper", Vector3(1.84, 0.15, 0.10), Vector3(0.0, 0.48, -1.89), black)
    _add_box("DenaPlus_RearBumper", Vector3(1.84, 0.15, 0.10), Vector3(0.0, 0.48, 1.89), black)


func _add_box(node_name: String, size: Vector3, local_position: Vector3, material: Material) -> void:
    var part := MeshInstance3D.new()
    part.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = size
    part.mesh = mesh
    part.position = local_position
    part.material_override = material
    add_child(part)

func _material(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.72
    return material

func _add_steering_wheel(material: Material) -> void:
    var wheel := MeshInstance3D.new()
    wheel.name = "SteeringWheel"
    steering_wheel_mesh = wheel
    var torus := TorusMesh.new()
    torus.inner_radius = 0.27
    torus.outer_radius = 0.34
    wheel.mesh = torus
    wheel.position = Vector3(-0.43, 1.27, -0.72)
    wheel.rotation.x = deg_to_rad(68.0)
    wheel.material_override = material
    add_child(wheel)
    # Three-spoke steering wheel and metallic center cap.
    for spoke_index in range(3):
        var spoke_angle := TAU * float(spoke_index) / 3.0
        var spoke := MeshInstance3D.new()
        spoke.name = "SteeringWheelSpoke"
        var spoke_mesh := BoxMesh.new()
        spoke_mesh.size = Vector3(0.045, 0.28, 0.055)
        spoke.mesh = spoke_mesh
        spoke.position = Vector3(-0.43 + sin(spoke_angle) * 0.16, 1.27 + cos(spoke_angle) * 0.16, -0.72)
        spoke.rotation.z = -spoke_angle
        spoke.rotation.x = deg_to_rad(68.0)
        spoke.material_override = material
        add_child(spoke)
    var hub := MeshInstance3D.new()
    var hub_mesh := CylinderMesh.new()
    hub_mesh.top_radius = 0.10
    hub_mesh.bottom_radius = 0.10
    hub_mesh.height = 0.10
    hub.mesh = hub_mesh
    hub.position = Vector3(-0.43, 1.27, -0.72)
    hub.rotation.x = deg_to_rad(68.0)
    hub.material_override = material
    add_child(hub)


func _add_gear_lever(base_material: Material, knob_material: Material) -> void:
    var lever := MeshInstance3D.new()
    lever.name = "GearLever"
    var shaft := CylinderMesh.new()
    shaft.top_radius = 0.035
    shaft.bottom_radius = 0.05
    shaft.height = 0.32
    lever.mesh = shaft
    lever.position = Vector3(0.0, 1.10, 0.12)
    lever.material_override = base_material
    add_child(lever)
    gear_lever_mesh = lever

    var knob := MeshInstance3D.new()
    knob.name = "GearKnob"
    var knob_shape := SphereMesh.new()
    knob_shape.radius = 0.095
    knob_shape.height = 0.19
    knob.mesh = knob_shape
    knob.position = Vector3(0.0, 0.18, 0.0)
    knob.material_override = knob_material
    lever.add_child(knob)
    var boot := MeshInstance3D.new()
    boot.name = "GearLeverBoot"
    var boot_mesh := BoxMesh.new()
    boot_mesh.size = Vector3(0.20, 0.045, 0.20)
    boot.mesh = boot_mesh
    boot.position = Vector3(0.0, -0.13, 0.0)
    boot.material_override = base_material
    lever.add_child(boot)


func toggle_headlights() -> void:
    headlights_on = not headlights_on

func set_signal(direction: String) -> void:
    left_signal_on = direction == "left"
    right_signal_on = direction == "right"

func clear_signals() -> void:
    left_signal_on = false
    right_signal_on = false

func _make_lamp(node_name: String, local_position: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
    var lamp := MeshInstance3D.new()
    lamp.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = size
    lamp.mesh = mesh
    lamp.position = local_position
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.emission_enabled = true
    material.emission = color
    material.emission_energy_multiplier = 0.0
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    lamp.material_override = material
    add_child(lamp)
    return lamp

func _build_lights() -> void:
    _headlight_beams.clear()
    _brake_glow_lights.clear()
    var lamp_width := 0.42
    var lamp_height := 0.22
    var lamp_spacing := 0.66
    match vehicle_model_name:
        "پژو ۲۰۶", "پژو 206", "۲۰۶", "206":
            lamp_width = 0.48
            lamp_height = 0.18
            lamp_spacing = 0.68
        "پژو ۴۰۵", "پژو 405", "۴۰۵", "405", "سمند":
            lamp_width = 0.50
            lamp_height = 0.20
            lamp_spacing = 0.70
        "دنا", "دنا پلاس":
            lamp_width = 0.52
            lamp_height = 0.18
            lamp_spacing = 0.69
        "تیبا", "تیبا ۱":
            lamp_width = 0.40
            lamp_height = 0.19
            lamp_spacing = 0.65
        "پیکان وانت":
            lamp_width = 0.44
            lamp_height = 0.24
            lamp_spacing = 0.67
    for x in [-lamp_spacing, lamp_spacing]:
        var headlamp := _make_lamp("Headlight", Vector3(x, 0.91, -1.84), Vector3(lamp_width, lamp_height, 0.055), Color(1.0, 0.94, 0.72))
        _headlamp_nodes.append(headlamp)
        _add_box("HeadlightInnerReflector", Vector3(lamp_width * 0.72, lamp_height * 0.64, 0.018), Vector3(x, 0.91, -1.878), _material(Color(0.82, 0.84, 0.80)))
        # Twin projector lenses and a slim daytime-running-light strip.
        for projector_offset: float in [-0.105, 0.105]:
            var projector := MeshInstance3D.new()
            projector.name = "HeadlightProjectorLens"
            var projector_mesh := SphereMesh.new()
            projector_mesh.radius = 0.052
            projector_mesh.height = 0.035
            projector.mesh = projector_mesh
            projector.position = Vector3(x + projector_offset, 0.91, -1.904)
            var projector_material := StandardMaterial3D.new()
            projector_material.albedo_color = Color(0.92, 0.96, 1.0)
            projector_material.emission_enabled = true
            projector_material.emission = Color(0.78, 0.88, 1.0)
            projector_material.emission_energy_multiplier = 0.0
            projector_material.metallic = 0.35
            projector_material.roughness = 0.18
            projector.material_override = projector_material
            add_child(projector)
            _headlamp_nodes.append(projector)
        var drl := _make_lamp("DaytimeRunningLight", Vector3(x, 0.805, -1.902), Vector3(lamp_width * 0.76, 0.018, 0.018), Color(0.72, 0.86, 1.0))
        _headlamp_nodes.append(drl)
        _add_box("HeadlightAmberCorner", Vector3(0.075, 0.15, 0.02), Vector3(x + (0.17 if x > 0.0 else -0.17), 0.91, -1.88), _material(Color(1.0, 0.34, 0.015)))
        _add_box("HeadlightLowerTrim", Vector3(0.40, 0.025, 0.025), Vector3(x, 0.79, -1.88), _material(Color(0.16, 0.17, 0.17)))
        var beam := SpotLight3D.new()
        beam.name = "HeadlightBeam"
        beam.position = Vector3(x, 0.92, -1.88)
        beam.rotation.y = PI
        beam.light_color = Color(1.0, 0.91, 0.72)
        beam.light_energy = 0.0
        beam.spot_range = 32.0
        beam.spot_angle = 32.0
        beam.shadow_enabled = false
        add_child(beam)
        _headlight_beams.append(beam)

        _tail_lamp_nodes.append(_make_lamp("TailLight", Vector3(x, 0.91, 1.84), Vector3(lamp_width, lamp_height, 0.055), Color(0.65, 0.015, 0.01)))
        _add_box("TailLightReverseSection", Vector3(0.11, 0.075, 0.025), Vector3(x, 0.84, 1.88), _material(Color(0.82, 0.86, 0.84)))
        _add_box("TailLightUpperRedSection", Vector3(0.30, 0.055, 0.025), Vector3(x, 1.025, 1.88), _material(Color(0.52, 0.012, 0.008)))
        _add_box("TailLightAmberSection", Vector3(0.09, 0.10, 0.025), Vector3(x + (0.16 if x > 0.0 else -0.16), 0.91, 1.88), _material(Color(1.0, 0.28, 0.012)))
        # Layered LED signature bars inside each rear lamp.
        for led_index: int in range(3):
            var led_bar := _make_lamp("RearTailLED", Vector3(x, 0.865 + float(led_index) * 0.045, 1.967), Vector3(0.22, 0.014, 0.012), Color(1.0, 0.025, 0.012))
            _tail_lamp_nodes.append(led_bar)
        var reverse_lamp := _make_lamp("ReverseLight", Vector3(x, 0.825, 1.969), Vector3(0.12, 0.045, 0.012), Color(0.88, 0.94, 1.0))
        reverse_lamp.material_override.emission_energy_multiplier = 0.0
        _brake_lamp_nodes.append(_make_lamp("BrakeLight", Vector3(x, 0.91, 1.975), Vector3(0.30, 0.16, 0.018), Color(1.0, 0.015, 0.005)))
        var brake_glow := OmniLight3D.new()
        brake_glow.name = "BrakeGlow"
        brake_glow.position = Vector3(x, 0.92, 1.98)
        brake_glow.light_color = Color(1.0, 0.025, 0.01)
        brake_glow.light_energy = 0.0
        brake_glow.omni_range = 3.5
        brake_glow.shadow_enabled = false
        add_child(brake_glow)
        _brake_glow_lights.append(brake_glow)

        _indicator_nodes.append(_make_lamp("FrontIndicator", Vector3(x * 1.25, 0.90, -1.86), Vector3(0.16, 0.12, 0.04), Color(1.0, 0.38, 0.015)))
        _indicator_nodes.append(_make_lamp("RearIndicator", Vector3(x * 1.25, 0.90, 1.87), Vector3(0.16, 0.12, 0.04), Color(1.0, 0.38, 0.015)))

    # High-mounted center brake lamp at the top of the rear window.
    _brake_lamp_nodes.append(_make_lamp("CenterHighMountedBrakeLight", Vector3(0.0, 1.72, 1.63), Vector3(0.42, 0.045, 0.018), Color(1.0, 0.012, 0.004)))

func _set_lamp_energy(lamp: MeshInstance3D, energy: float) -> void:
    var material := lamp.material_override as StandardMaterial3D
    if material:
        material.emission_energy_multiplier = energy

func _update_lights(delta: float) -> void:
    _signal_clock += delta
    if _signal_clock >= 0.5:
        _signal_clock = 0.0
        _signal_visible = not _signal_visible
    for lamp in _headlamp_nodes:
        _set_lamp_energy(lamp, 2.2 if headlights_on else 0.0)
    for beam in _headlight_beams:
        beam.light_energy = 2.4 if headlights_on else 0.0
    for lamp in _tail_lamp_nodes:
        _set_lamp_energy(lamp, 0.7)
    for lamp in _brake_lamp_nodes:
        _set_lamp_energy(lamp, 2.8 if brake_lights_on else 0.0)
    for glow in _brake_glow_lights:
        glow.light_energy = 0.8 if brake_lights_on else 0.0
    for i in range(_indicator_nodes.size()):
        var is_left := i == 0 or i == 1
        var active := left_signal_on if is_left else right_signal_on
        _set_lamp_energy(_indicator_nodes[i], 2.0 if active and _signal_visible else 0.0)


func try_refuel() -> bool:
    # Refueling is only available while stopped beside a marked fuel station.
    if absf(speed) > 0.5:
        return false
    for station in get_tree().get_nodes_in_group("fuel_stations"):
        if not is_instance_valid(station):
            continue
        if global_position.distance_to(station.global_position) > 18.0:
            continue
        var missing_liters := maxf(0.0, FUEL_CAPACITY - fuel_liters)
        if missing_liters < 0.1:
            return false
        var price_per_liter := 40
        var total_cost := int(ceil(missing_liters * float(price_per_liter)))
        if not spend_coins(total_cost):
            return false
        fuel_liters = FUEL_CAPACITY
        return true
    return false


func repair_vehicle() -> bool:
    if absf(speed) > 0.5:
        return false
    for garage in get_tree().get_nodes_in_group("repair_garages"):
        if is_instance_valid(garage) and global_position.distance_to(garage.global_position) <= 18.0:
            vehicle_health = 100.0
            _update_damage_visuals()
            return true
    return false

func apply_vehicle_damage(amount: float) -> void:
    vehicle_health = clampf(vehicle_health - maxf(amount, 0.0), 0.0, 100.0)
    if vehicle_health <= 0.0:
        throttle_input = 0.0
        engine_stalled = true
    _update_damage_visuals()

func _build_damage_visuals() -> void:
    _damage_visuals.clear()
    var dent_material := _material(Color(0.12, 0.13, 0.14))
    var scratch_material := _material(Color(0.32, 0.30, 0.27))
    var damage_specs = [
        ["FrontDent", Vector3(0.62, 0.16, 0.045), Vector3(0.38, 0.67, -1.94), dent_material],
        ["FrontScratch", Vector3(0.48, 0.025, 0.018), Vector3(-0.34, 0.91, -1.96), scratch_material],
        ["RearDent", Vector3(0.58, 0.15, 0.045), Vector3(-0.30, 0.68, 1.94), dent_material],
        ["LeftDoorDent", Vector3(0.035, 0.20, 0.48), Vector3(-0.965, 0.78, 0.12), dent_material],
        ["RightDoorDent", Vector3(0.035, 0.20, 0.48), Vector3(0.965, 0.78, 0.12), dent_material],
        ["LeftSideScratch", Vector3(0.025, 0.025, 0.72), Vector3(-0.98, 0.91, -0.15), scratch_material],
        ["RightSideScratch", Vector3(0.025, 0.025, 0.72), Vector3(0.98, 0.91, -0.15), scratch_material]
    ]
    for spec in damage_specs:
        var visual := MeshInstance3D.new()
        visual.name = str(spec[0])
        var mesh := BoxMesh.new()
        mesh.size = spec[1]
        visual.mesh = mesh
        visual.position = spec[2]
        visual.material_override = spec[3]
        visual.visible = false
        add_child(visual)
        _damage_visuals.append(visual)

func _update_damage_visuals() -> void:
    var new_level := 0
    if vehicle_health <= 75.0:
        new_level = 1
    if vehicle_health <= 50.0:
        new_level = 2
    if vehicle_health <= 25.0:
        new_level = 3
    _damage_level = new_level
    for i in range(_damage_visuals.size()):
        _damage_visuals[i].visible = i < _damage_level * 2 and vehicle_health < 100.0


func add_mission_reward(amount: int) -> void:
    var reward := maxi(amount, 0)
    if reward <= 0:
        return
    mission_coins += reward
    total_coins_earned += reward
    economy_transaction_count += 1

func can_afford_coins(amount: int) -> bool:
    return amount >= 0 and mission_coins >= amount

func spend_coins(amount: int) -> bool:
    if amount <= 0 or not can_afford_coins(amount):
        return false
    mission_coins -= amount
    total_coins_spent += amount
    economy_transaction_count += 1
    return true

func get_wallet_data() -> Dictionary:
    return {
        "balance": mission_coins,
        "earned_total": total_coins_earned,
        "spent_total": total_coins_spent,
        "transactions": economy_transaction_count
    }


func _setup_engine_audio() -> void:
    engine_audio_player = AudioStreamPlayer3D.new()
    engine_audio_player.name = "EngineAudio"
    engine_audio_player.max_distance = 55.0
    engine_audio_player.unit_size = 8.0
    var generator := AudioStreamGenerator.new()
    generator.mix_rate = 22050.0
    generator.buffer_length = 0.18
    engine_audio_player.stream = generator
    add_child(engine_audio_player)
    engine_audio_player.play()
    engine_audio_generator = engine_audio_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _update_engine_audio(delta: float) -> void:
    if not is_instance_valid(engine_audio_generator):
        return
    var sample_rate := 22050.0
    var target_fill := int(sample_rate * 0.12)
    var rpm_ratio := clampf(engine_rpm / 6500.0, 0.08, 1.0)
    var load := clampf(throttle_input + absf(speed) / maxf(max_speed, 1.0) * 0.32, 0.0, 1.0)
    var idle_blend := 1.0 - clampf(rpm_ratio * 2.4, 0.0, 1.0)
    var frequency := (34.0 + rpm_ratio * 142.0 + load * 9.0) * engine_sound_frequency_scale
    var amplitude := 0.022 + rpm_ratio * 0.064 + load * 0.025
    if engine_stalled or vehicle_health <= 0.0 or fuel_liters <= 0.0:
        amplitude *= 0.035
    # Slightly soften the engine at idle and let it become fuller under throttle.
    var body_amount := engine_sound_body * (0.72 + load * 0.55)
    var exhaust_amount := 0.018 + load * 0.052
    var frames_to_push := mini(engine_audio_generator.get_frames_available(), target_fill)
    for i in range(frames_to_push):
        engine_audio_phase += TAU * frequency / sample_rate
        if engine_audio_phase > TAU * 1024.0:
            engine_audio_phase = fmod(engine_audio_phase, TAU)
        var fundamental := sin(engine_audio_phase)
        var second_harmonic := sin(engine_audio_phase * 2.0 + 0.12) * body_amount
        var third_harmonic := sin(engine_audio_phase * 3.0) * (0.045 + load * 0.035)
        var fourth_harmonic := sin(engine_audio_phase * 4.0 + 0.3) * exhaust_amount
        var low_idle_rumble := sin(engine_audio_phase * 0.5) * engine_sound_pulse * idle_blend
        var firing_pulse := pow(maxf(0.0, sin(engine_audio_phase * 0.5 + 0.35)), 5.0) * (0.035 + load * 0.045)
        var sample := (fundamental + second_harmonic + third_harmonic + fourth_harmonic + low_idle_rumble + firing_pulse) * amplitude
        # A gentle soft clip keeps generated samples from becoming harsh.
        sample = tanh(sample * 1.7) * 0.72
        engine_audio_generator.push_frame(Vector2(sample, sample))

func _configure_engine_sound() -> void:
    var model := vehicle_model_name.to_lower()
    engine_sound_frequency_scale = 1.0
    engine_sound_body = 0.28
    engine_sound_pulse = 0.12
    if model.contains("206") or model.contains("پژو"):
        engine_sound_frequency_scale = 1.08
        engine_sound_body = 0.23
        engine_sound_pulse = 0.09
    elif model.contains("سمند") or model.contains("دنا"):
        engine_sound_frequency_scale = 0.94
        engine_sound_body = 0.34
        engine_sound_pulse = 0.15
    elif model.contains("وانت") or model.contains("پیکان"):
        engine_sound_frequency_scale = 0.82
        engine_sound_body = 0.42
        engine_sound_pulse = 0.19
    elif model.contains("تیبا"):
        engine_sound_frequency_scale = 1.02
        engine_sound_body = 0.30
        engine_sound_pulse = 0.11
    elif model.contains("405"):
        engine_sound_frequency_scale = 0.98
        engine_sound_body = 0.32
        engine_sound_pulse = 0.14


func _setup_effect_audio() -> void:
    effect_audio_player = AudioStreamPlayer3D.new()
    effect_audio_player.name = "VehicleEffectsAudio"
    effect_audio_player.max_distance = 48.0
    effect_audio_player.unit_size = 7.0
    add_child(effect_audio_player)

func _play_effect_sound(frequency: float, duration: float, volume: float, tone: String) -> void:
    if not is_instance_valid(effect_audio_player):
        return
    var generator := AudioStreamGenerator.new()
    generator.mix_rate = 22050.0
    generator.buffer_length = maxf(duration + 0.08, 0.16)
    effect_audio_player.stream = generator
    effect_audio_player.play()
    var playback := effect_audio_player.get_stream_playback() as AudioStreamGeneratorPlayback
    if not is_instance_valid(playback):
        return
    var sample_rate := 22050.0
    var count := int(sample_rate * duration)
    var phase := 0.0
    var noise_state := 9173
    var previous_noise := 0.0
    for i in range(mini(count, playback.get_frames_available())):
        var t := float(i) / sample_rate
        var progress := clampf(float(i) / float(maxi(count, 1)), 0.0, 1.0)
        var envelope := pow(1.0 - progress, 1.35)
        var sample := 0.0
        if tone == "horn":
            var wobble := 1.0 + 0.012 * sin(TAU * 3.2 * t)
            var horn_phase := phase * wobble
            sample = sin(horn_phase) * 0.62 + sin(horn_phase * 1.26 + 0.18) * 0.28 + sin(horn_phase * 2.0) * 0.10
        elif tone == "brake":
            # Brief friction squeal that rises slightly then fades, mixed with filtered tire noise.
            var squeal_frequency := frequency * (0.82 + 0.32 * sin(progress * PI))
            phase += TAU * squeal_frequency / sample_rate
            noise_state = int((noise_state * 1103515245 + 12345) & 0x7fffffff)
            var white_noise := float(noise_state) / 1073741824.0 - 1.0
            previous_noise = previous_noise * 0.78 + white_noise * 0.22
            sample = sin(phase) * 0.48 + sin(phase * 2.03) * 0.12 + previous_noise * 0.22
        else:
            phase += TAU * frequency / sample_rate
            noise_state = int((noise_state * 1103515245 + 12345) & 0x7fffffff)
            var white_noise := float(noise_state) / 1073741824.0 - 1.0
            previous_noise = previous_noise * 0.68 + white_noise * 0.32
            sample = sin(phase) * 0.24 + previous_noise * 0.62
        if tone == "horn":
            phase += TAU * frequency / sample_rate
        sample = tanh(sample * 1.4) * volume * envelope
        playback.push_frame(Vector2(sample, sample))


func honk() -> void:
    if not horn_active:
        horn_active = true
        _play_effect_sound(420.0, 0.65, 0.24, "horn")


func stop_honk() -> void:
    horn_active = false


func play_brake_sound() -> void:
    _play_effect_sound(520.0, 0.32, 0.19, "brake")

func _update_tire_effects(delta: float) -> void:
    skid_sound_clock = maxf(0.0, skid_sound_clock - delta)
    if skid_sound_clock == 0.0 and absf(speed) > 8.0 and tire_slip_ratio > 0.16:
        _play_effect_sound(950.0, 0.3, 0.12, "skid")
        skid_sound_clock = 0.55


func get_save_data() -> Dictionary:
    return {
        "fuel_liters": fuel_liters,
        "vehicle_health": vehicle_health,
        "mission_coins": mission_coins,
        "total_coins_earned": total_coins_earned,
        "total_coins_spent": total_coins_spent,
        "economy_transaction_count": economy_transaction_count,
        "position_x": global_position.x,
        "position_y": global_position.y,
        "position_z": global_position.z,
        "rotation_y": rotation.y
    }

func load_save_data(data: Dictionary) -> void:
    fuel_liters = clampf(float(data.get("fuel_liters", fuel_liters)), 0.0, FUEL_CAPACITY)
    vehicle_health = clampf(float(data.get("vehicle_health", vehicle_health)), 0.0, 100.0)
    mission_coins = maxi(0, int(data.get("mission_coins", mission_coins)))
    total_coins_earned = maxi(0, int(data.get("total_coins_earned", total_coins_earned)))
    total_coins_spent = maxi(0, int(data.get("total_coins_spent", total_coins_spent)))
    economy_transaction_count = maxi(0, int(data.get("economy_transaction_count", economy_transaction_count)))
    global_position = Vector3(
        float(data.get("position_x", global_position.x)),
        float(data.get("position_y", global_position.y)),
        float(data.get("position_z", global_position.z))
    )
    rotation.y = float(data.get("rotation_y", rotation.y))

