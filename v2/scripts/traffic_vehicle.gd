extends CharacterBody3D
class_name OramanatTrafficCar

@export var cruise_speed := 8.0
@export var paint_color := Color(0.68, 0.12, 0.08)
var route_points: Array[Vector3] = []
var route_index := 0

func _ready() -> void:
    add_to_group("traffic_vehicles")
    _build_visual_vehicle()

func _physics_process(delta: float) -> void:
    if route_points.size() < 2:
        return
    var target := route_points[route_index]
    var flat_target := Vector3(target.x, global_position.y, target.z)
    var offset := flat_target - global_position
    if offset.length() < 2.0:
        route_index = (route_index + 1) % route_points.size()
        target = route_points[route_index]
        flat_target = Vector3(target.x, global_position.y, target.z)
        offset = flat_target - global_position
    if offset.length() > 0.1:
        var direction := offset.normalized()
        var desired_yaw := atan2(-direction.x, -direction.z)
        rotation.y = lerp_angle(rotation.y, desired_yaw, 2.2 * delta)
        var safe_speed := _get_safe_speed(direction)
        velocity.x = direction.x * safe_speed
        velocity.z = direction.z * safe_speed
    else:
        velocity.x = 0.0
        velocity.z = 0.0
    velocity.y -= 24.0 * delta
    move_and_slide()

func _get_safe_speed(direction: Vector3) -> float:
    var safe_speed := cruise_speed
    var vehicles := get_tree().get_nodes_in_group("traffic_vehicles")
    vehicles.append_array(get_tree().get_nodes_in_group("player_vehicle"))
    for other in vehicles:
        if other == self or not is_instance_valid(other):
            continue
        var offset := other.global_position - global_position
        var distance := offset.length()
        if distance < 10.0 and distance > 0.1:
            var ahead := direction.dot(offset.normalized())
            if ahead > 0.72:
                safe_speed = minf(safe_speed, cruise_speed * clampf((distance - 2.5) / 7.5, 0.0, 1.0))
    return safe_speed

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
