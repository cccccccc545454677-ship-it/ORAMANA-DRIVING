extends CharacterBody3D
class_name OramanatCar

# Stylized compact sedan prototype. Replace meshes with licensed detailed assets later.
@export var acceleration := 18.0
@export var reverse_acceleration := 9.0
@export var max_speed := 34.0
@export var steering_speed := 1.65
@export var brake_strength := 28.0

var throttle_input := 0.0
var steering_input := 0.0
var brake_input := false
var speed := 0.0

func _ready() -> void:
    _build_car_body()
    floor_snap_length = 0.35

func _physics_process(delta: float) -> void:
    var drive := throttle_input * acceleration
    if throttle_input < 0.0:
        drive = throttle_input * reverse_acceleration
    speed += drive * delta

    if brake_input:
        speed = move_toward(speed, 0.0, brake_strength * delta)
    else:
        speed = move_toward(speed, 0.0, 2.8 * delta)

    speed = clampf(speed, -max_speed * 0.35, max_speed)
    rotation.y -= steering_input * steering_speed * delta * clampf(absf(speed) / 8.0, 0.0, 1.0)
    var forward := -global_transform.basis.z
    velocity.x = forward.x * speed
    velocity.z = forward.z * speed
    velocity.y -= 24.0 * delta
    move_and_slide()

func set_drive_input(throttle: float, steering: float, braking: bool) -> void:
    throttle_input = clampf(throttle, -1.0, 1.0)
    steering_input = clampf(steering, -1.0, 1.0)
    brake_input = braking

func _build_car_body() -> void:
    var body_material := _material(Color(0.72, 0.08, 0.06))
    var glass_material := _material(Color(0.10, 0.17, 0.22))
    var tire_material := _material(Color(0.035, 0.035, 0.04))
    var trim_material := _material(Color(0.72, 0.72, 0.68))

    _add_box("LowerBody", Vector3(1.85, 0.58, 3.65), Vector3(0.0, 0.78, 0.0), body_material)
    _add_box("Cabin", Vector3(1.55, 0.68, 1.85), Vector3(0.0, 1.36, -0.18), body_material)
    _add_box("FrontWindshield", Vector3(1.43, 0.48, 0.06), Vector3(0.0, 1.43, -1.12), glass_material)
    _add_box("RearWindow", Vector3(1.40, 0.44, 0.06), Vector3(0.0, 1.43, 0.78), glass_material)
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

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(1.9, 1.25, 3.7)
    collision.shape = shape
    collision.position = Vector3(0.0, 0.85, 0.0)
    add_child(collision)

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
