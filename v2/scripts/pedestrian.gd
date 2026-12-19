extends CharacterBody3D
class_name OramanatPedestrian

@export var walk_speed := 1.25
@export var clothing_color := Color(0.18, 0.32, 0.58)
var walk_points: Array[Vector3] = []
var point_index := 0
var _step_clock := 0.0
var _legs: Array[MeshInstance3D] = []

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
    if offset.length() > 0.05:
        var direction := offset.normalized()
        rotation.y = lerp_angle(rotation.y, atan2(-direction.x, -direction.z), 5.0 * delta)
        velocity.x = direction.x * walk_speed
        velocity.z = direction.z * walk_speed
        _step_clock += delta * 7.0
        if _legs.size() == 2:
            _legs[0].rotation.x = sin(_step_clock) * 0.32
            _legs[1].rotation.x = -sin(_step_clock) * 0.32
    else:
        velocity.x = 0.0
        velocity.z = 0.0
    velocity.y -= 24.0 * delta
    move_and_slide()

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
