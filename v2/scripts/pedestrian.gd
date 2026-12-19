extends CharacterBody3D
class_name OramanatPedestrian

@export var walk_speed := 1.25
@export var clothing_color := Color(0.18, 0.32, 0.58)
var walk_points: Array[Vector3] = []
var point_index := 0
var _step_clock := 0.0
var _legs: Array[MeshInstance3D] = []
var _arms: Array[MeshInstance3D] = []
var _walk_blend := 0.0
var pedestrian_state := "راه رفتن"

func _ready() -> void:
    add_to_group("pedestrians")
    _build_person()

func _physics_process(delta: float) -> void:
    if walk_points.size() < 2:
        return
    var target: Vector3 = walk_points[point_index]
    var offset := Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)
    if offset.length() < 0.8:
        point_index = (point_index + 1) % walk_points.size()
        target = walk_points[point_index]
        offset = Vector3(target.x - global_position.x, 0.0, target.z - global_position.z)

    var desired_speed := walk_speed
    var nearby_vehicle := _get_vehicle_safety_factor()
    if nearby_vehicle <= 0.0:
        desired_speed = 0.0
        pedestrian_state = "توقف برای خودرو"
    elif nearby_vehicle < 1.0:
        desired_speed *= nearby_vehicle
        pedestrian_state = "احتیاط"
    else:
        pedestrian_state = "راه رفتن"

    if offset.length() > 0.05:
        var direction := offset.normalized()
        rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), minf(5.0 * delta, 1.0))
        _walk_blend = move_toward(_walk_blend, desired_speed / maxf(walk_speed, 0.1), delta * 3.5)
        velocity.x = direction.x * desired_speed
        velocity.z = direction.z * desired_speed
    else:
        _walk_blend = move_toward(_walk_blend, 0.0, delta * 3.5)
        velocity.x = move_toward(velocity.x, 0.0, walk_speed * delta * 3.0)
        velocity.z = move_toward(velocity.z, 0.0, walk_speed * delta * 3.0)

    _step_clock += delta * (7.0 * _walk_blend)
    if _legs.size() == 2:
        _legs[0].rotation.x = sin(_step_clock) * 0.32 * _walk_blend
        _legs[1].rotation.x = -sin(_step_clock) * 0.32 * _walk_blend
    if _arms.size() == 2:
        _arms[0].rotation.x = -sin(_step_clock) * 0.22 * _walk_blend
        _arms[1].rotation.x = sin(_step_clock) * 0.22 * _walk_blend

    velocity.y -= 24.0 * delta
    move_and_slide()

func _get_vehicle_safety_factor() -> float:
    var vehicles := get_tree().get_nodes_in_group("traffic_vehicles")
    vehicles.append_array(get_tree().get_nodes_in_group("player_vehicle"))
    var safety_factor := 1.0
    for vehicle in vehicles:
        if not is_instance_valid(vehicle) or not vehicle is Node3D:
            continue
        var offset: Vector3 = vehicle.global_position - global_position
        offset.y = 0.0
        var distance := offset.length()
        if distance > 7.0 or distance < 0.1:
            continue
        var vehicle_velocity := Vector3.ZERO
        if "velocity" in vehicle:
            vehicle_velocity = vehicle.velocity
        var approaching := vehicle_velocity.length() < 0.2 or vehicle_velocity.normalized().dot(-offset.normalized()) > 0.25
        if approaching:
            if distance < 2.8:
                return 0.0
            safety_factor = minf(safety_factor, clampf((distance - 2.8) / 3.8, 0.0, 1.0))
    return safety_factor

func _build_person() -> void:
    var skin := _material(Color(0.72, 0.53, 0.39))
    var clothes := _material(clothing_color)
    var dark := _material(Color(0.12, 0.12, 0.14))

    var torso := MeshInstance3D.new()
    var torso_mesh := CapsuleMesh.new()
    torso_mesh.radius = 0.28
    torso_mesh.height = 0.9
    torso.mesh = torso_mesh
    torso.position.y = 1.15
    torso.material_override = clothes
    add_child(torso)

    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.19
    head.mesh = head_mesh
    head.position.y = 1.82
    head.material_override = skin
    add_child(head)

    for side in [-0.13, 0.13]:
        var leg := MeshInstance3D.new()
        var leg_mesh := CylinderMesh.new()
        leg_mesh.top_radius = 0.085
        leg_mesh.bottom_radius = 0.11
        leg_mesh.height = 0.62
        leg.mesh = leg_mesh
        leg.position = Vector3(side, 0.42, 0.0)
        leg.material_override = dark
        add_child(leg)
        _legs.append(leg)

    for side in [-0.36, 0.36]:
        var arm := MeshInstance3D.new()
        var arm_mesh := CylinderMesh.new()
        arm_mesh.top_radius = 0.065
        arm_mesh.bottom_radius = 0.075
        arm_mesh.height = 0.58
        arm.mesh = arm_mesh
        arm.position = Vector3(side, 1.16, 0.0)
        arm.rotation.z = side * 0.55
        arm.material_override = clothes
        add_child(arm)
        _arms.append(arm)

    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.3
    capsule.height = 1.9
    collision.shape = capsule
    collision.position.y = 0.95
    add_child(collision)

func _material(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.9
    return material
