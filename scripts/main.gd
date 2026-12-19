extends Node3D

# Prototype controls: W/up = accelerate, S/down = brake, A/D = steer.
# On-screen buttons are added for touch devices.

var car: CharacterBody3D
var speed := 0.0
var steering := 0.0
var acceleration := 18.0
var max_speed := 38.0
var braking := 28.0
var touch_accel := false
var touch_brake := false
var touch_left := false
var touch_right := false
var touch_clutch := false
var current_gear := 1
var gear_limits := [0.0, 12.0, 22.0, 32.0, 42.0, 52.0]

func _ready() -> void:
    _make_world()
    _make_car()
    _make_camera()
    _make_hud()

func _physics_process(delta: float) -> void:
    if car == null:
        return
    var accel_input := Input.get_action_strength("ui_up")
    var brake_input := Input.get_action_strength("ui_down")
    var left_input := Input.get_action_strength("ui_left")
    var right_input := Input.get_action_strength("ui_right")
    if touch_accel: accel_input = 1.0
    if touch_brake: brake_input = 1.0
    steering = right_input - left_input
    if touch_left: steering = -1.0
    if touch_right: steering = 1.0

    if accel_input > 0.0 and not touch_clutch:
        var gear_max := min(max_speed, gear_limits[clampi(current_gear, 1, 5)])
        speed = move_toward(speed, gear_max, acceleration * delta)
    elif brake_input > 0.0:
        speed = move_toward(speed, 0.0, braking * delta)
    else:
        speed = move_toward(speed, 0.0, 5.0 * delta)

    car.rotation.y -= steering * delta * clamp(abs(speed) / 12.0, 0.0, 1.4)
    var forward := -car.global_transform.basis.z
    car.velocity.x = forward.x * speed
    car.velocity.z = forward.z * speed
    car.move_and_slide()

func _make_world() -> void:
    var env := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    environment.sky = Sky.new()
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.72, 0.78, 0.84)
    environment.ambient_light_energy = 0.8
    env.environment = environment
    add_child(env)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48, -28, 0)
    sun.light_energy = 1.2
    add_child(sun)

    _box("Road", Vector3(0, -0.15, -90), Vector3(14, 0.3, 240), Color(0.16, 0.17, 0.18), true)
    _box("Left shoulder", Vector3(-8, -0.12, -90), Vector3(2, 0.25, 240), Color(0.48, 0.43, 0.32), true)
    _box("Right shoulder", Vector3(8, -0.12, -90), Vector3(2, 0.25, 240), Color(0.48, 0.43, 0.32), true)
    for z in range(-205, 30, 12):
        _box("Road marking", Vector3(0, 0.02, z), Vector3(0.18, 0.04, 5), Color(0.95, 0.9, 0.65), false)

    # Stylized Zagros/Oramanat hills framing the road.
    for i in range(9):
        var zpos := -20.0 - float(i) * 24.0
        _hill(Vector3(-25.0 - float(i % 3) * 5.0, 2.0, zpos), Vector3(24, 18 + float(i % 4) * 3, 34))
        _hill(Vector3(25.0 + float(i % 2) * 7.0, 2.0, zpos - 8.0), Vector3(26, 20 + float(i % 3) * 4, 38))

    # Small roadside houses as placeholders for Javanrud village buildings.
    for i in range(5):
        var zpos := -24.0 - float(i) * 38.0
        _box("Village house", Vector3(-13, 1.3, zpos), Vector3(5, 2.6, 6), Color(0.72, 0.63, 0.48), true)
        _box("Village house", Vector3(14, 1.5, zpos - 14), Vector3(6, 3, 7), Color(0.78, 0.72, 0.6), true)

func _box(label: String, pos: Vector3, size: Vector3, color: Color, collision: bool) -> void:
    var body: StaticBody3D = StaticBody3D.new() if collision else StaticBody3D.new()
    body.name = label
    body.position = pos
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mesh.material_override = mat
    body.add_child(mesh)
    if collision:
        var shape := CollisionShape3D.new()
        var box_shape := BoxShape3D.new()
        box_shape.size = size
        shape.shape = box_shape
        body.add_child(shape)
    add_child(body)

func _hill(pos: Vector3, size: Vector3) -> void:
    var hill := MeshInstance3D.new()
    hill.position = pos
    var mesh := SphereMesh.new()
    mesh.radius = 1.0
    mesh.height = 2.0
    hill.mesh = mesh
    hill.scale = size
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.25, 0.38, 0.28)
    hill.material_override = mat
    add_child(hill)

func _make_car() -> void:
    car = CharacterBody3D.new()
    car.name = "PlayerCar"
    car.position = Vector3(0, 0.8, 8)
    add_child(car)
    _car_part(car, Vector3(0, 0.25, 0), Vector3(2.0, 0.65, 4.0), Color(0.82, 0.12, 0.08))
    _car_part(car, Vector3(0, 0.78, -0.25), Vector3(1.55, 0.75, 1.9), Color(0.16, 0.22, 0.27))
    for x in [-1.05, 1.05]:
        for z in [-1.25, 1.25]:
            _car_part(car, Vector3(x, -0.08, z), Vector3(0.35, 0.55, 0.75), Color(0.05, 0.05, 0.05))
    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = Vector3(2.0, 1.1, 4.0)
    shape.shape = box_shape
    car.add_child(shape)

func _car_part(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
    var part := MeshInstance3D.new()
    part.position = pos
    var mesh := BoxMesh.new()
    mesh.size = size
    part.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    part.material_override = mat
    parent.add_child(part)

func _make_camera() -> void:
    var camera := Camera3D.new()
    camera.position = Vector3(0, 5.5, 12)
    camera.rotation_degrees = Vector3(-17, 0, 0)
    camera.current = true
    car.add_child(camera)

func _make_hud() -> void:
    var layer := CanvasLayer.new()
    add_child(layer)
    var title := Label.new()
    title.text = "رانندگی اورامانات"
    title.position = Vector2(24, 18)
    title.add_theme_font_size_override("font_size", 28)
    layer.add_child(title)

    var speed_label := Label.new()
    speed_label.name = "SpeedLabel"
    speed_label.position = Vector2(24, 58)
    speed_label.add_theme_font_size_override("font_size", 22)
    layer.add_child(speed_label)

    var controls := HBoxContainer.new()
    controls.anchor_left = 0.5
    controls.anchor_top = 1.0
    controls.anchor_right = 0.5
    controls.anchor_bottom = 1.0
    controls.offset_left = -300
    controls.offset_top = -95
    controls.offset_right = 300
    controls.offset_bottom = -20
    controls.add_theme_constant_override("separation", 14)
    layer.add_child(controls)
    _touch_button(controls, "چپ", "left")
    _touch_button(controls, "گاز", "accel")
    _touch_button(controls, "ترمز", "brake")
    _touch_button(controls, "راست", "right")
    _touch_button(controls, "کلاچ", "clutch")
    _touch_button(controls, "دنده +", "gear_up")
    _touch_button(controls, "دنده -", "gear_down")

    set_process(true)
    speed_label.set_meta("hud_speed", true)

func _touch_button(parent: HBoxContainer, caption: String, action: String) -> void:
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size = Vector2(125, 68)
    button.add_theme_font_size_override("font_size", 22)
    parent.add_child(button)
    match action:
        "accel":
            button.button_down.connect(func(): touch_accel = true)
            button.button_up.connect(func(): touch_accel = false)
        "brake":
            button.button_down.connect(func(): touch_brake = true)
            button.button_up.connect(func(): touch_brake = false)
        "left":
            button.button_down.connect(func(): touch_left = true)
            button.button_up.connect(func(): touch_left = false)
        "right":
            button.button_down.connect(func(): touch_right = true)
            button.button_up.connect(func(): touch_right = false)
        "clutch":
            button.button_down.connect(func(): touch_clutch = true)
            button.button_up.connect(func(): touch_clutch = false)
        "gear_up":
            button.pressed.connect(func(): current_gear = mini(current_gear + 1, 5))
        "gear_down":
            button.pressed.connect(func(): current_gear = maxi(current_gear - 1, 1))

func _process(_delta: float) -> void:
    var label := get_node_or_null("CanvasLayer/SpeedLabel")
    if label:
        label.text = "سرعت: %d" % int(abs(speed) * 3.6)
