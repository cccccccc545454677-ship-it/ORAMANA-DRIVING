extends CharacterBody3D
class_name OramanatTrafficCar

@export var cruise_speed := 8.0
@export var acceleration := 3.2
@export var braking := 7.5
@export var paint_color := Color(0.68, 0.12, 0.08)
var route_points: Array[Vector3] = []
var route_index := 0
var current_speed := 0.0
var stopped_for_obstacle := false
var traffic_state := "حرکت"
var steering_smooth := 0.0

func _ready() -> void:
    add_to_group("traffic_vehicles")
    _build_visual_vehicle()
    current_speed = cruise_speed * 0.65

func _physics_process(delta: float) -> void:
    if route_points.size() < 2:
        velocity = Vector3.ZERO
        return

    var target := route_points[route_index]
    var flat_target := Vector3(target.x, global_position.y, target.z)
    var offset := flat_target - global_position
    if offset.length() < 3.0:
        route_index = (route_index + 1) % route_points.size()
        target = route_points[route_index]
        flat_target = Vector3(target.x, global_position.y, target.z)
        offset = flat_target - global_position

    if offset.length() <= 0.1:
        current_speed = move_toward(current_speed, 0.0, braking * delta)
        velocity.x = 0.0
        velocity.z = 0.0
        traffic_state = "توقف"
    else:
        var direction := offset.normalized()
        var desired_yaw := atan2(-direction.x, -direction.z)
        var turn_error := wrapf(desired_yaw - rotation.y, -PI, PI)
        steering_smooth = lerpf(steering_smooth, turn_error, minf(delta * 3.0, 1.0))
        rotation.y = lerp_angle(rotation.y, desired_yaw, minf(2.6 * delta, 1.0))

        var target_speed := cruise_speed
        if absf(turn_error) > 0.45:
            target_speed *= 0.65
        var light_distance := _traffic_light_stop_distance(direction)
        if light_distance >= 0.0:
            target_speed = 0.0
            traffic_state = "چراغ قرمز"
        else:
            var obstacle_speed := _safe_follow_speed(direction)
            target_speed = minf(target_speed, obstacle_speed)
            if obstacle_speed < cruise_speed * 0.95:
                traffic_state = "رعایت فاصله"
            else:
                traffic_state = "حرکت"

        var rate := braking if target_speed < current_speed else acceleration
        current_speed = move_toward(current_speed, target_speed, rate * delta)
        velocity.x = direction.x * current_speed
        velocity.z = direction.z * current_speed

    velocity.y -= 24.0 * delta
    move_and_slide()

func _safe_follow_speed(direction: Vector3) -> float:
    var safe_speed := cruise_speed
    var vehicles := get_tree().get_nodes_in_group("traffic_vehicles")
    vehicles.append_array(get_tree().get_nodes_in_group("player_vehicle"))
    for other in vehicles:
        if other == self or not is_instance_valid(other) or not other is Node3D:
            continue
        var offset: Vector3 = other.global_position - global_position
        offset.y = 0.0
        var distance := offset.length()
        if distance < 0.1 or distance > 16.0:
            continue
        var ahead := direction.dot(offset / distance)
        var lateral := absf(direction.cross(offset.normalized()).y) * distance
        if ahead > 0.72 and lateral < 2.7:
            var following_speed := cruise_speed * clampf((distance - 4.0) / 10.0, 0.0, 1.0)
            safe_speed = minf(safe_speed, following_speed)
    return safe_speed

func _traffic_light_stop_distance(direction: Vector3) -> float:
    var nearest_stop := -1.0
    var nearest_distance := 100000.0
    for signal_root in get_tree().get_nodes_in_group("animated_traffic_signals"):
        if not is_instance_valid(signal_root) or not signal_root is Node3D:
            continue
        var offset: Vector3 = signal_root.global_position - global_position
        offset.y = 0.0
        var distance := offset.length()
        if distance < 1.0 or distance > 17.0:
            continue
        var ahead := direction.dot(offset / distance)
        if ahead < 0.86:
            continue
        var lateral := absf(direction.cross(offset.normalized()).y) * distance
        if lateral > 5.0:
            continue
        var light_state := str(signal_root.get_meta("light_state", "red"))
        if light_state == "red" or light_state == "yellow":
            if distance < nearest_distance:
                nearest_distance = distance
                nearest_stop = distance
    return nearest_stop

func _build_visual_vehicle() -> void:
    var body_material := _traffic_material(paint_color)
    var glass_material := _traffic_material(Color(0.10, 0.20, 0.25))
    var tire_material := _traffic_material(Color(0.035, 0.035, 0.035))

    var body_mesh := BoxMesh.new()
    body_mesh.size = Vector3(1.9, 0.75, 4.0)
    var body := MeshInstance3D.new()
    body.mesh = body_mesh
    body.position.y = 0.85
    body.material_override = body_material
    add_child(body)

    var cabin_mesh := BoxMesh.new()
    cabin_mesh.size = Vector3(1.55, 0.72, 1.8)
    var cabin := MeshInstance3D.new()
    cabin.mesh = cabin_mesh
    cabin.position = Vector3(0.0, 1.48, 0.15)
    cabin.material_override = glass_material
    add_child(cabin)

    for x in [-0.98, 0.98]:
        for z in [-1.25, 1.25]:
            var wheel := MeshInstance3D.new()
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.34
            wheel_mesh.bottom_radius = 0.34
            wheel_mesh.height = 0.20
            wheel.mesh = wheel_mesh
            wheel.position = Vector3(x, 0.42, z)
            wheel.rotation.z = PI * 0.5
            wheel.material_override = tire_material
            add_child(wheel)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(1.9, 1.6, 4.0)
    collision.shape = shape
    collision.position.y = 0.9
    add_child(collision)

func _traffic_material(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.82
    return material
