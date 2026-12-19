extends Node3D

# Prototype controls: W/up = accelerate, S/down = brake, A/D = steer.
# On-screen buttons are added for touch devices.

var car: CharacterBody3D
var speed := 0.0
var steering := 0.0
var acceleration := 18.0
var max_speed := 38.0
var braking := 28.0
var reverse_speed := 9.0
var lateral_grip := 7.5
var steering_response := 5.0
var current_steer_angle := 0.0
var touch_accel := false
var touch_brake := false
var touch_left := false
var touch_right := false
var touch_clutch := false
var current_gear := 1
var gear_limits := [0.0, 12.0, 22.0, 32.0, 42.0, 52.0]
var traffic_cars: Array[Node3D] = []
var pedestrians: Array[Node3D] = []
var player_wheels: Array[MeshInstance3D] = []
var engine_player: AudioStreamPlayer
var engine_playback: AudioStreamGeneratorPlayback
var audio_phase := 0.0
var horn_phase := 0.0
var engine_frequency_smoothed := 55.0
var horn_active := false
var world_environment: WorldEnvironment
var sun_light: DirectionalLight3D
var mission_label: Label
var mission_index := 0
var mission_targets := [-45.0, -112.0, -168.0]
var mission_names := ["مأموریت ۱: رانندگی در خیابان جوانرود", "مأموریت ۲: رسیدن به چهارراه", "مأموریت ۳: رسیدن به پمپ بنزین"]
var mission_complete := false

func _ready() -> void:
    _make_world()
    _make_car()
    _make_camera()
    _make_hud()
    _make_audio()

func _physics_process(delta: float) -> void:
    if car == null:
        return
    var accel_input := maxf(Input.get_action_strength("ui_up"), 1.0 if Input.is_key_pressed(KEY_W) else 0.0)
    var brake_input := maxf(Input.get_action_strength("ui_down"), 1.0 if Input.is_key_pressed(KEY_S) else 0.0)
    var left_input := maxf(Input.get_action_strength("ui_left"), 1.0 if Input.is_key_pressed(KEY_A) else 0.0)
    var right_input := maxf(Input.get_action_strength("ui_right"), 1.0 if Input.is_key_pressed(KEY_D) else 0.0)
    if touch_accel: accel_input = 1.0
    if touch_brake: brake_input = 1.0
    steering = right_input - left_input
    if touch_left: steering = -1.0
    if touch_right: steering = 1.0

    # Progressive throttle, braking and reverse: the car must stop before reversing.
    if accel_input > 0.0 and not touch_clutch:
        var gear_max: float = minf(max_speed, float(gear_limits[clampi(current_gear, 1, 5)]))
        var drive_force: float = acceleration * (1.0 - clampf(absf(speed) / maxf(gear_max, 1.0), 0.0, 0.72))
        speed = move_toward(speed, gear_max, drive_force * delta)
    elif brake_input > 0.0:
        if speed > 0.35:
            speed = move_toward(speed, 0.0, braking * delta)
        else:
            speed = move_toward(speed, -reverse_speed, acceleration * 0.42 * delta)
    else:
        speed = move_toward(speed, 0.0, 2.8 * delta)

    # Steering becomes smoother at high speed; lateral grip reduces sideways sliding.
    var speed_factor := clampf(absf(speed) / 18.0, 0.0, 1.0)
    current_steer_angle = move_toward(current_steer_angle, steering, steering_response * delta)
    var direction_sign := 1.0 if speed >= 0.0 else -1.0
    var turn_rate := lerpf(1.65, 0.72, speed_factor)
    car.rotation.y -= current_steer_angle * delta * speed_factor * direction_sign * turn_rate
    var forward := -car.global_transform.basis.z
    var desired_velocity := Vector3(forward.x * speed, 0.0, forward.z * speed)
    var grip := lerpf(lateral_grip * 1.8, lateral_grip * 0.85, speed_factor)
    car.velocity.x = move_toward(car.velocity.x, desired_velocity.x, grip * delta)
    car.velocity.z = move_toward(car.velocity.z, desired_velocity.z, grip * delta)
    car.velocity.y = 0.0
    car.move_and_slide()
    for wheel in player_wheels:
        wheel.rotate_object_local(Vector3.RIGHT, speed * delta / 0.38)

    # Move the Javanrud traffic toward the player and recycle cars beyond the road.
    for traffic_car in traffic_cars:
        traffic_car.position.z += 9.0 * delta
        if traffic_car.position.z > 22.0:
            traffic_car.position.z = -220.0

    # Pedestrians walk safely along Javanrud sidewalks.
    for pedestrian in pedestrians:
        pedestrian.position.z += 1.1 * delta
        if pedestrian.position.z > 18.0:
            pedestrian.position.z = -220.0

func _make_world() -> void:
    var env := WorldEnvironment.new()
    world_environment = env
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    var clear_sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.12, 0.43, 0.82)
    sky_material.sky_horizon_color = Color(0.62, 0.82, 0.98)
    sky_material.ground_bottom_color = Color(0.28, 0.32, 0.25)
    sky_material.ground_horizon_color = Color(0.62, 0.72, 0.58)
    sky_material.use_debanding = true
    clear_sky.sky_material = sky_material
    environment.sky = clear_sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.72, 0.78, 0.84)
    environment.ambient_light_energy = 0.8
    env.environment = environment
    add_child(env)

    var sun := DirectionalLight3D.new()
    sun_light = sun
    sun.rotation_degrees = Vector3(-48, -28, 0)
    sun.light_energy = 1.2
    add_child(sun)

    var asphalt_noise := FastNoiseLite.new()
    asphalt_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    asphalt_noise.frequency = 0.08
    var asphalt_texture := NoiseTexture2D.new()
    asphalt_texture.width = 256
    asphalt_texture.height = 256
    asphalt_texture.noise = asphalt_noise
    var asphalt_material := StandardMaterial3D.new()
    asphalt_material.albedo_color = Color(0.42, 0.43, 0.44)
    asphalt_material.albedo_texture = asphalt_texture
    asphalt_material.roughness = 0.95

    _box("Road", Vector3(0, -0.15, -90), Vector3(14, 0.3, 240), Color(0.16, 0.17, 0.18), true, asphalt_material)
    _box("Left shoulder", Vector3(-8, -0.12, -90), Vector3(2, 0.25, 240), Color(0.48, 0.43, 0.32), true)
    _box("Right shoulder", Vector3(8, -0.12, -90), Vector3(2, 0.25, 240), Color(0.48, 0.43, 0.32), true)
    for z in range(-205, 30, 12):
        _box("Road marking", Vector3(0, 0.02, z), Vector3(0.18, 0.04, 5), Color(0.95, 0.9, 0.65), false)

    # Javanrud street improvements: sidewalks, curbs, lane edges and neighborhood streets.
    _box("Left sidewalk", Vector3(-10.2, -0.02, -90.0), Vector3(2.4, 0.22, 240.0), Color(0.52, 0.52, 0.49), true)
    _box("Right sidewalk", Vector3(10.2, -0.02, -90.0), Vector3(2.4, 0.22, 240.0), Color(0.52, 0.52, 0.49), true)
    _box("Left curb", Vector3(-9.05, 0.08, -90.0), Vector3(0.18, 0.38, 240.0), Color(0.78, 0.76, 0.68), true)
    _box("Right curb", Vector3(9.05, 0.08, -90.0), Vector3(0.18, 0.38, 240.0), Color(0.78, 0.76, 0.68), true)
    _box("Left lane edge", Vector3(-6.6, 0.025, -90.0), Vector3(0.12, 0.045, 240.0), Color(0.88, 0.87, 0.8), false)
    _box("Right lane edge", Vector3(6.6, 0.025, -90.0), Vector3(0.12, 0.045, 240.0), Color(0.88, 0.87, 0.8), false)
    for street_z in [-52.0, -174.0]:
        _box("Javanrud neighborhood side street", Vector3(0.0, -0.12, street_z), Vector3(44.0, 0.26, 10.0), Color(0.16, 0.17, 0.18), true)
        for stripe_index in range(7):
            _box("Neighborhood crosswalk stripe", Vector3(-3.0 + float(stripe_index) * 1.0, 0.035, street_z - 5.6), Vector3(0.55, 0.05, 1.8), Color(0.92, 0.92, 0.88), false)
            _box("Neighborhood crosswalk stripe", Vector3(-3.0 + float(stripe_index) * 1.0, 0.035, street_z + 5.6), Vector3(0.55, 0.05, 1.8), Color(0.92, 0.92, 0.88), false)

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

    # Javanrud city entrance sign.
    _box("Javanrud welcome sign board", Vector3(0, 4.2, -18.0), Vector3(8.0, 1.5, 0.22), Color(0.08, 0.34, 0.18), true)
    _box("Javanrud sign support left", Vector3(-3.2, 2.7, -18.0), Vector3(0.18, 3.0, 0.18), Color(0.35, 0.35, 0.32), true)
    _box("Javanrud sign support right", Vector3(3.2, 2.7, -18.0), Vector3(0.18, 3.0, 0.18), Color(0.35, 0.35, 0.32), true)

    # Roadside details for the first Javanrud-inspired town block.
    for i in range(8):
        var zpos := -12.0 - float(i) * 26.0
        _box("Street lamp pole", Vector3(-9.2, 2.6, zpos), Vector3(0.16, 5.2, 0.16), Color(0.22, 0.23, 0.24), true)
        _box("Street lamp arm", Vector3(-8.55, 5.05, zpos), Vector3(1.35, 0.14, 0.14), Color(0.22, 0.23, 0.24), true)
        _box("Street lamp light", Vector3(-7.95, 4.9, zpos), Vector3(0.55, 0.16, 0.35), Color(1.0, 0.88, 0.58), false)
        _box("Street lamp pole", Vector3(9.2, 2.6, zpos - 10.0), Vector3(0.16, 5.2, 0.16), Color(0.22, 0.23, 0.24), true)
        _box("Street lamp arm", Vector3(8.55, 5.05, zpos - 10.0), Vector3(1.35, 0.14, 0.14), Color(0.22, 0.23, 0.24), true)
        _box("Street lamp light", Vector3(7.95, 4.9, zpos - 10.0), Vector3(0.55, 0.16, 0.35), Color(1.0, 0.88, 0.58), false)


    # Moving traffic cars on the Javanrud road.
    for i in range(4):
        var traffic_z := -55.0 - float(i) * 62.0
        var traffic_car := Node3D.new()
        traffic_car.name = "JavanrudTrafficCar_%d" % i
        traffic_car.position = Vector3(5.2, 0.0, traffic_z)
        _car_part(traffic_car, Vector3(0, 0.85, 0), Vector3(2.0, 0.9, 4.0), Color(0.12, 0.34, 0.72))
        _car_part(traffic_car, Vector3(0, 1.48, -0.15), Vector3(1.65, 0.55, 1.9), Color(0.18, 0.22, 0.27))
        _decorate_traffic_car(traffic_car, Color(0.12, 0.34, 0.72))
        add_child(traffic_car)
        traffic_cars.append(traffic_car)

        var opposite_car := Node3D.new()
        opposite_car.name = "JavanrudTrafficCar_Opposite_%d" % i
        opposite_car.position = Vector3(-5.4, 0.0, traffic_z - 30.0)
        _car_part(opposite_car, Vector3(0, 0.85, 0), Vector3(2.0, 0.9, 4.0), Color(0.72, 0.18, 0.12))
        _car_part(opposite_car, Vector3(0, 1.48, -0.15), Vector3(1.65, 0.55, 1.9), Color(0.18, 0.22, 0.27))
        _decorate_traffic_car(opposite_car, Color(0.72, 0.18, 0.12))
        add_child(opposite_car)
        traffic_cars.append(opposite_car)

    # Walking pedestrians on Javanrud sidewalks (independent prototype models).
    for pedestrian_index in range(6):
        var pedestrian := Node3D.new()
        pedestrian.name = "JavanrudPedestrian_%d" % pedestrian_index
        var side := -1.0 if pedestrian_index % 2 == 0 else 1.0
        pedestrian.position = Vector3(side * 11.35, 0.0, -30.0 - float(pedestrian_index) * 32.0)
        _make_pedestrian(pedestrian, pedestrian_index)
        add_child(pedestrian)
        pedestrians.append(pedestrian)

    # Prototype Javanrud intersection with traffic lights and crosswalk markings.
    _box("Javanrud cross street", Vector3(0, -0.13, -112.0), Vector3(48, 0.28, 12), Color(0.16, 0.17, 0.18), true)
    for i in range(7):
        _box("Crosswalk stripe", Vector3(-3.0 + float(i) * 1.0, 0.035, -104.8), Vector3(0.55, 0.05, 2.2), Color(0.92, 0.92, 0.88), false)
        _box("Crosswalk stripe", Vector3(-3.0 + float(i) * 1.0, 0.035, -119.2), Vector3(0.55, 0.05, 2.2), Color(0.92, 0.92, 0.88), false)

    for x in [-8.0, 8.0]:
        _box("Traffic signal pole", Vector3(x, 3.0, -106.0), Vector3(0.18, 6.0, 0.18), Color(0.2, 0.21, 0.22), true)
        _box("Traffic signal housing", Vector3(x, 5.4, -106.0), Vector3(0.72, 1.8, 0.48), Color(0.08, 0.08, 0.08), false)
        _box("Traffic light red", Vector3(x, 5.95, -105.72), Vector3(0.34, 0.34, 0.08), Color(0.9, 0.04, 0.03), false)
        _box("Traffic light yellow", Vector3(x, 5.4, -105.72), Vector3(0.34, 0.34, 0.08), Color(1.0, 0.68, 0.02), false)
        _box("Traffic light green", Vector3(x, 4.85, -105.72), Vector3(0.34, 0.34, 0.08), Color(0.04, 0.78, 0.16), false)

    # Javanrud roadside fuel station (visual prototype).
    _box("Fuel station forecourt", Vector3(-19.0, -0.02, -168.0), Vector3(18.0, 0.18, 22.0), Color(0.34, 0.34, 0.31), true)
    _box("Fuel station shop", Vector3(-25.0, 1.8, -176.0), Vector3(7.0, 3.6, 6.0), Color(0.82, 0.78, 0.66), true)
    _box("Fuel station red canopy", Vector3(-16.5, 4.0, -168.0), Vector3(10.0, 0.35, 8.0), Color(0.78, 0.06, 0.04), true)
    for pump_x in [-19.5, -14.5]:
        _box("Fuel pump base", Vector3(pump_x, 1.0, -168.0), Vector3(1.0, 2.0, 1.0), Color(0.88, 0.88, 0.84), true)
        _box("Fuel pump display", Vector3(pump_x, 1.55, -167.45), Vector3(0.62, 0.42, 0.08), Color(0.08, 0.12, 0.14), false)
        _box("Fuel pump hose", Vector3(pump_x + 0.42, 1.0, -168.0), Vector3(0.08, 0.85, 0.08), Color(0.025, 0.025, 0.025), false)
    _box("Fuel station sign post", Vector3(-10.5, 3.0, -174.0), Vector3(0.18, 6.0, 0.18), Color(0.28, 0.28, 0.27), true)
    _box("Fuel station sign", Vector3(-10.5, 5.7, -174.0), Vector3(3.2, 1.4, 0.2), Color(0.08, 0.34, 0.18), false)

    # Javanrud vehicle repair workshop (visual prototype).
    _box("Repair shop yard", Vector3(20.0, -0.02, -190.0), Vector3(18.0, 0.18, 20.0), Color(0.38, 0.38, 0.36), true)
    _box("Repair shop building", Vector3(25.0, 2.2, -196.0), Vector3(8.0, 4.4, 9.0), Color(0.72, 0.68, 0.58), true)
    _box("Repair shop roof", Vector3(25.0, 4.5, -196.0), Vector3(8.6, 0.3, 9.6), Color(0.18, 0.2, 0.22), true)
    _box("Repair shop garage opening", Vector3(20.85, 1.65, -191.42), Vector3(0.12, 2.8, 4.2), Color(0.08, 0.09, 0.1), false)
    _box("Repair shop sign", Vector3(25.0, 3.65, -191.35), Vector3(5.8, 0.85, 0.18), Color(0.08, 0.28, 0.48), false)
    _box("Repair shop sign support", Vector3(21.0, 2.0, -185.0), Vector3(0.16, 4.0, 0.16), Color(0.25, 0.25, 0.24), true)
    _box("Repair shop tool cabinet", Vector3(28.0, 0.8, -191.8), Vector3(1.0, 1.6, 0.7), Color(0.72, 0.12, 0.06), true)
    _box("Repair shop workbench", Vector3(27.0, 0.65, -199.0), Vector3(3.0, 0.18, 1.0), Color(0.28, 0.2, 0.13), true)

    # More varied low-rise buildings along the road.
    for i in range(6):
        var zpos := -35.0 - float(i) * 31.0
        var wall_color := Color(0.68, 0.62, 0.52) if i % 2 == 0 else Color(0.76, 0.72, 0.63)
        _box("Town building", Vector3(-15.0, 2.0, zpos), Vector3(6.5, 4.0, 8.0), wall_color, true)
        _box("Town building", Vector3(15.0, 2.3, zpos - 12.0), Vector3(7.0, 4.6, 8.0), wall_color, true)
        _box("Shop awning", Vector3(-15.0, 2.2, zpos - 4.1), Vector3(5.5, 0.22, 0.35), Color(0.65, 0.12, 0.08), false)


    # Additional stylized Javanrud town blocks and green roadside spaces.
    for block_z in [-78.0, -138.0]:
        _box("Javanrud side street", Vector3(0.0, -0.12, block_z), Vector3(38.0, 0.26, 8.0), Color(0.17, 0.18, 0.19), true)
        for stripe_index in range(6):
            _box("Javanrud pedestrian crossing", Vector3(-2.5 + float(stripe_index) * 1.0, 0.035, block_z - 4.5), Vector3(0.55, 0.05, 1.5), Color(0.92, 0.92, 0.88), false)
            _box("Javanrud pedestrian crossing", Vector3(-2.5 + float(stripe_index) * 1.0, 0.035, block_z + 4.5), Vector3(0.55, 0.05, 1.5), Color(0.92, 0.92, 0.88), false)

    # Small planted areas and trees make the prototype town feel less empty.
    for i in range(10):
        var tree_z := -28.0 - float(i) * 19.0
        var side := -1.0 if i % 2 == 0 else 1.0
        var tree_x := side * 12.2
        _box("Javanrud tree planter", Vector3(tree_x, 0.12, tree_z), Vector3(2.0, 0.24, 2.0), Color(0.34, 0.3, 0.22), true)
        var trunk := MeshInstance3D.new()
        trunk.position = Vector3(tree_x, 1.15, tree_z)
        var trunk_mesh := CylinderMesh.new()
        trunk_mesh.top_radius = 0.16
        trunk_mesh.bottom_radius = 0.22
        trunk_mesh.height = 2.1
        trunk.mesh = trunk_mesh
        var trunk_mat := StandardMaterial3D.new()
        trunk_mat.albedo_color = Color(0.3, 0.19, 0.1)
        trunk.material_override = trunk_mat
        add_child(trunk)
        var crown := MeshInstance3D.new()
        crown.position = Vector3(tree_x, 2.55, tree_z)
        var crown_mesh := SphereMesh.new()
        crown_mesh.radius = 1.15
        crown_mesh.height = 2.0
        crown.mesh = crown_mesh
        var crown_mat := StandardMaterial3D.new()
        crown_mat.albedo_color = Color(0.16, 0.36, 0.19)
        crown.material_override = crown_mat
        add_child(crown)

        # Layered foliage gives the roadside trees a fuller silhouette.
        for leaf_index in range(3):
            var leaf_cluster := MeshInstance3D.new()
            var offset_x := [-0.62, 0.58, 0.0][leaf_index]
            var offset_y := [0.18, 0.22, 0.72][leaf_index]
            leaf_cluster.position = Vector3(tree_x + offset_x, 2.55 + offset_y, tree_z)
            var leaf_mesh := SphereMesh.new()
            leaf_mesh.radius = 0.72 if leaf_index < 2 else 0.82
            leaf_mesh.height = 1.35 if leaf_index < 2 else 1.5
            leaf_cluster.mesh = leaf_mesh
            var leaf_material := StandardMaterial3D.new()
            leaf_material.albedo_color = Color(0.12, 0.31 + float(leaf_index) * 0.025, 0.15)
            leaf_cluster.material_override = leaf_material
            add_child(leaf_cluster)

        # Small shrubs and rocks along the sidewalks and park edges.
        var shrub := MeshInstance3D.new()
        shrub.position = Vector3(tree_x + side * 1.6, 0.48, tree_z - 3.0)
        var shrub_mesh := SphereMesh.new()
        shrub_mesh.radius = 0.62
        shrub_mesh.height = 0.85
        shrub.mesh = shrub_mesh
        var shrub_material := StandardMaterial3D.new()
        shrub_material.albedo_color = Color(0.18, 0.34, 0.16)
        shrub.material_override = shrub_material
        add_child(shrub)

    # A small central plaza landmark for the fictionalized Javanrud test route.
    _box("Javanrud plaza pavement", Vector3(20.0, -0.01, -82.0), Vector3(13.0, 0.16, 12.0), Color(0.57, 0.55, 0.49), true)
    _box("Javanrud plaza planter", Vector3(20.0, 0.18, -82.0), Vector3(4.0, 0.35, 4.0), Color(0.34, 0.3, 0.22), true)

    # Expanded Javanrud city district: longer roads, connected streets and urban blocks.
    _box("Javanrud extended main road", Vector3(0.0, -0.16, -390.0), Vector3(14.0, 0.28, 520.0), Color(0.15, 0.16, 0.17), true, asphalt_material)
    _box("Javanrud extended left sidewalk", Vector3(-10.2, -0.02, -390.0), Vector3(2.4, 0.22, 520.0), Color(0.52, 0.52, 0.49), true)
    _box("Javanrud extended right sidewalk", Vector3(10.2, -0.02, -390.0), Vector3(2.4, 0.22, 520.0), Color(0.52, 0.52, 0.49), true)
    for z in range(-220, -650, -12):
        _box("Javanrud extended road marking", Vector3(0.0, 0.025, float(z)), Vector3(0.18, 0.045, 5.0), Color(0.95, 0.9, 0.65), false)

    # Three connected east-west streets create a larger explorable town grid.
    for street_z in [-250.0, -370.0, -490.0, -610.0]:
        _box("Javanrud district cross street", Vector3(0.0, -0.13, street_z), Vector3(110.0, 0.26, 10.0), Color(0.16, 0.17, 0.18), true)
        for stripe_index in range(9):
            _box("Javanrud district crosswalk", Vector3(-4.0 + float(stripe_index) * 1.0, 0.04, street_z - 5.8), Vector3(0.55, 0.05, 1.6), Color(0.92, 0.92, 0.88), false)
            _box("Javanrud district crosswalk", Vector3(-4.0 + float(stripe_index) * 1.0, 0.04, street_z + 5.8), Vector3(0.55, 0.05, 1.6), Color(0.92, 0.92, 0.88), false)

    # Side roads and rows of independent low-rise buildings along the new district.
    for side_x in [-38.0, 38.0]:
        _box("Javanrud district parallel road", Vector3(side_x, -0.13, -390.0), Vector3(9.0, 0.26, 500.0), Color(0.17, 0.18, 0.19), true)
        for building_index in range(8):
            var building_z := -225.0 - float(building_index) * 62.0
            var inward_x: float = side_x - 8.0 if side_x > 0.0 else side_x + 8.0
            var facade_color := Color(0.73, 0.68, 0.58) if building_index % 2 == 0 else Color(0.64, 0.69, 0.7)
            _box("Javanrud district building", Vector3(inward_x, 2.4, building_z), Vector3(10.0, 4.8, 15.0), facade_color, true)
            _box("Javanrud district shopfront", Vector3(inward_x, 1.25, building_z - 7.58), Vector3(5.2, 2.2, 0.12), Color(0.16, 0.24, 0.3), false)
            _box("Javanrud district roof", Vector3(inward_x, 4.9, building_z), Vector3(10.5, 0.25, 15.5), Color(0.32, 0.3, 0.28), true)

    # More detailed Javanrud-style shopfronts: awnings, display windows, doors and signs.
    for shop_index in range(8):
        var shop_z := -245.0 - float(shop_index) * 55.0
        var shop_side := -1.0 if shop_index % 2 == 0 else 1.0
        var shop_x := shop_side * 30.0
        var shop_color := Color(0.78, 0.69, 0.55) if shop_index % 2 == 0 else Color(0.67, 0.73, 0.76)
        _box("Javanrud shop facade", Vector3(shop_x, 2.5, shop_z), Vector3(9.0, 5.0, 12.0), shop_color, true)
        _box("Javanrud shop glass display", Vector3(shop_x, 1.55, shop_z - 6.08), Vector3(5.2, 2.25, 0.12), Color(0.12, 0.28, 0.34), false)
        _box("Javanrud shop entrance", Vector3(shop_x + shop_side * 3.0, 1.35, shop_z - 6.16), Vector3(1.35, 2.5, 0.16), Color(0.28, 0.19, 0.12), false)
        _box("Javanrud shop awning", Vector3(shop_x, 2.85, shop_z - 6.45), Vector3(9.4, 0.32, 1.15), Color(0.68, 0.12, 0.08) if shop_index % 2 == 0 else Color(0.08, 0.28, 0.48), false)
        _box("Javanrud shop signboard", Vector3(shop_x, 4.25, shop_z - 6.18), Vector3(6.4, 0.85, 0.18), Color(0.12, 0.18, 0.2), false)
        for window_side in [-1.0, 1.0]:
            _box("Javanrud upper window", Vector3(shop_x + window_side * 2.25, 3.75, shop_z - 6.12), Vector3(1.45, 1.15, 0.12), Color(0.18, 0.3, 0.36), false)

    # Apartment blocks with balconies and repeated windows along the expanded district.
    for block_index in range(6):
        var block_z := -265.0 - float(block_index) * 68.0
        var block_side := -1.0 if block_index % 2 == 0 else 1.0
        var block_x := block_side * 48.0
        _box("Javanrud apartment block", Vector3(block_x, 6.0, block_z), Vector3(15.0, 12.0, 18.0), Color(0.72, 0.68, 0.6), true)
        for floor_index in range(3):
            var window_y := 2.5 + float(floor_index) * 3.3
            for window_index in range(3):
                var window_x := block_x - 4.5 + float(window_index) * 4.5
                _box("Apartment window", Vector3(window_x, window_y, block_z - 9.12), Vector3(1.55, 1.55, 0.12), Color(0.13, 0.25, 0.32), false)
                # Raised balcony slab, metal handrail and window frame details.
                _box("Apartment balcony floor", Vector3(window_x, window_y - 0.86, block_z - 9.62), Vector3(2.05, 0.16, 1.05), Color(0.58, 0.56, 0.51), true)
                _box("Apartment balcony rail", Vector3(window_x, window_y - 0.55, block_z - 10.12), Vector3(2.05, 0.08, 0.08), Color(0.24, 0.26, 0.27), false)
                _box("Apartment balcony rail left", Vector3(window_x - 0.96, window_y - 0.69, block_z - 9.78), Vector3(0.08, 0.36, 0.65), Color(0.24, 0.26, 0.27), false)
                _box("Apartment balcony rail right", Vector3(window_x + 0.96, window_y - 0.69, block_z - 9.78), Vector3(0.08, 0.36, 0.65), Color(0.24, 0.26, 0.27), false)
                _box("Apartment window top frame", Vector3(window_x, window_y + 0.82, block_z - 9.2), Vector3(1.72, 0.1, 0.16), Color(0.82, 0.8, 0.73), false)
                _box("Apartment window side frame", Vector3(window_x - 0.82, window_y, block_z - 9.2), Vector3(0.1, 1.65, 0.16), Color(0.82, 0.8, 0.73), false)
                _box("Apartment window side frame", Vector3(window_x + 0.82, window_y, block_z - 9.2), Vector3(0.1, 1.65, 0.16), Color(0.82, 0.8, 0.73), false)

    # Green public spaces and trees in the expanded city area.
    for park_index in range(4):
        var park_z := -285.0 - float(park_index) * 105.0
        var park_x := 23.0 if park_index % 2 == 0 else -23.0
        _box("Javanrud district park", Vector3(park_x, -0.01, park_z), Vector3(13.0, 0.16, 24.0), Color(0.24, 0.38, 0.22), true)
        for tree_index in range(3):
            var park_tree := MeshInstance3D.new()
            park_tree.position = Vector3(park_x - 4.0 + float(tree_index) * 4.0, 1.5, park_z)
            var park_tree_mesh := SphereMesh.new()
            park_tree_mesh.radius = 1.3
            park_tree_mesh.height = 2.4
            park_tree.mesh = park_tree_mesh
            var park_tree_material := StandardMaterial3D.new()
            park_tree_material.albedo_color = Color(0.13, 0.34, 0.16)
            park_tree.material_override = park_tree_material
            add_child(park_tree)

func _box(label: String, pos: Vector3, size: Vector3, color: Color, collision: bool, custom_material: Material = null) -> void:
    var body := StaticBody3D.new()
    body.name = label
    body.position = pos
    var mesh := MeshInstance3D.new()
    var box := BoxMesh.new()
    box.size = size
    mesh.mesh = box
    if custom_material != null:
        mesh.material_override = custom_material
    else:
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

    # Independent placeholder sedan body with recognizable Iranian compact-car proportions.
    _car_part(car, Vector3(0, 0.28, 0), Vector3(1.9, 0.58, 4.05), Color(0.78, 0.08, 0.055))
    _car_part(car, Vector3(0, 0.72, -0.28), Vector3(1.62, 0.78, 2.05), Color(0.72, 0.08, 0.05))
    _car_part(car, Vector3(0, 0.78, -0.31), Vector3(1.48, 0.53, 1.82), Color(0.13, 0.2, 0.25))
    _car_part(car, Vector3(0, 0.22, -2.04), Vector3(1.72, 0.18, 0.12), Color(0.12, 0.12, 0.12))
    _car_part(car, Vector3(0, 0.22, 2.04), Vector3(1.72, 0.18, 0.12), Color(0.12, 0.12, 0.12))

    # Wheels and simple hubs.
    for x in [-0.98, 0.98]:
        for z in [-1.3, 1.3]:
            var wheel := MeshInstance3D.new()
            wheel.position = Vector3(x, -0.02, z)
            wheel.rotation_degrees.z = 90
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.38
            wheel_mesh.bottom_radius = 0.38
            wheel_mesh.height = 0.24
            wheel.mesh = wheel_mesh
            var rubber := StandardMaterial3D.new()
            rubber.albedo_color = Color(0.035, 0.035, 0.04)
            wheel.material_override = rubber
            car.add_child(wheel)
            player_wheels.append(wheel)
            var hub := MeshInstance3D.new()
            hub.position = Vector3(x * 1.13, -0.02, z)
            hub.rotation_degrees.z = 90
            var hub_mesh := CylinderMesh.new()
            hub_mesh.top_radius = 0.18
            hub_mesh.bottom_radius = 0.18
            hub_mesh.height = 0.25
            hub.mesh = hub_mesh
            var metal := StandardMaterial3D.new()
            metal.albedo_color = Color(0.62, 0.64, 0.67)
            hub.material_override = metal
            car.add_child(hub)

        # Extra sedan styling: mirrors, side windows, grille, bumpers, plates and indicators.
    _car_part(car, Vector3(-0.98, 0.78, -0.65), Vector3(0.28, 0.16, 0.42), Color(0.68, 0.07, 0.045))
    _car_part(car, Vector3(0.98, 0.78, -0.65), Vector3(0.28, 0.16, 0.42), Color(0.68, 0.07, 0.045))
    _car_part(car, Vector3(-0.83, 0.78, -0.38), Vector3(0.08, 0.42, 1.15), Color(0.1, 0.16, 0.2))
    _car_part(car, Vector3(0.83, 0.78, -0.38), Vector3(0.08, 0.42, 1.15), Color(0.1, 0.16, 0.2))
    _car_part(car, Vector3(0, 0.32, -2.12), Vector3(0.82, 0.22, 0.12), Color(0.12, 0.13, 0.14))
    _car_part(car, Vector3(0, 0.38, -2.19), Vector3(0.72, 0.16, 0.05), Color(0.82, 0.84, 0.82))
    _car_part(car, Vector3(-0.83, 0.36, -2.02), Vector3(0.18, 0.12, 0.08), Color(1.0, 0.55, 0.05))
    _car_part(car, Vector3(0.83, 0.36, -2.02), Vector3(0.18, 0.12, 0.08), Color(1.0, 0.55, 0.05))
    _car_part(car, Vector3(0, 0.32, 2.12), Vector3(0.82, 0.2, 0.12), Color(0.12, 0.13, 0.14))
    _car_part(car, Vector3(0, 0.38, 2.19), Vector3(0.72, 0.16, 0.05), Color(0.82, 0.84, 0.82))

    # Headlights and rear lamps.
    _car_part(car, Vector3(-0.62, 0.34, -2.08), Vector3(0.42, 0.18, 0.08), Color(1.0, 0.92, 0.68))
    _car_part(car, Vector3(0.62, 0.34, -2.08), Vector3(0.42, 0.18, 0.08), Color(1.0, 0.92, 0.68))
    _car_part(car, Vector3(-0.62, 0.34, 2.08), Vector3(0.42, 0.2, 0.08), Color(0.8, 0.015, 0.01))
    _car_part(car, Vector3(0.62, 0.34, 2.08), Vector3(0.42, 0.2, 0.08), Color(0.8, 0.015, 0.01))

    # Extra bodywork for a more detailed compact Iranian sedan prototype.
    _car_part(car, Vector3(0, 1.18, -0.22), Vector3(1.28, 0.12, 1.35), Color(0.12, 0.19, 0.23))
    _car_part(car, Vector3(0, 1.18, 0.95), Vector3(1.28, 0.12, 0.62), Color(0.12, 0.19, 0.23))
    _car_part(car, Vector3(-0.84, 0.28, -0.2), Vector3(0.08, 0.12, 1.2), Color(0.42, 0.42, 0.43))
    _car_part(car, Vector3(0.84, 0.28, -0.2), Vector3(0.08, 0.12, 1.2), Color(0.42, 0.42, 0.43))
    _car_part(car, Vector3(-0.5, 0.67, -1.38), Vector3(0.22, 0.07, 0.08), Color(0.16, 0.16, 0.17))
    _car_part(car, Vector3(0.5, 0.67, -1.38), Vector3(0.22, 0.07, 0.08), Color(0.16, 0.16, 0.17))
    _car_part(car, Vector3(0, 0.62, -2.13), Vector3(0.7, 0.12, 0.08), Color(0.08, 0.09, 0.1))
    _car_part(car, Vector3(-0.98, 0.62, -0.72), Vector3(0.22, 0.12, 0.28), Color(0.12, 0.12, 0.13))
    _car_part(car, Vector3(0.98, 0.62, -0.72), Vector3(0.22, 0.12, 0.28), Color(0.12, 0.12, 0.13))

    var shape := CollisionShape3D.new()
    var box_shape := BoxShape3D.new()
    box_shape.size = Vector3(2.0, 1.1, 4.0)
    shape.shape = box_shape
    car.add_child(shape)

func _make_pedestrian(person: Node3D, variant: int) -> void:
    var shirt_colors := [Color(0.12, 0.28, 0.68), Color(0.68, 0.18, 0.12), Color(0.16, 0.42, 0.24)]
    var shirt := MeshInstance3D.new()
    var torso := CapsuleMesh.new()
    torso.radius = 0.22
    torso.height = 0.85
    shirt.mesh = torso
    shirt.position = Vector3(0.0, 1.05, 0.0)
    var shirt_material := StandardMaterial3D.new()
    shirt_material.albedo_color = shirt_colors[variant % shirt_colors.size()]
    shirt.material_override = shirt_material
    person.add_child(shirt)

    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.17
    head_mesh.height = 0.34
    head.mesh = head_mesh
    head.position = Vector3(0.0, 1.62, 0.0)
    var skin := StandardMaterial3D.new()
    skin.albedo_color = Color(0.72, 0.52, 0.38)
    head.material_override = skin
    person.add_child(head)

    for side in [-1.0, 1.0]:
        var leg := MeshInstance3D.new()
        var leg_mesh := BoxMesh.new()
        leg_mesh.size = Vector3(0.15, 0.58, 0.18)
        leg.mesh = leg_mesh
        leg.position = Vector3(side * 0.12, 0.34, 0.0)
        var leg_material := StandardMaterial3D.new()
        leg_material.albedo_color = Color(0.12, 0.14, 0.18)
        leg.material_override = leg_material
        person.add_child(leg)

        var arm := MeshInstance3D.new()
        var arm_mesh := BoxMesh.new()
        arm_mesh.size = Vector3(0.13, 0.55, 0.15)
        arm.mesh = arm_mesh
        arm.position = Vector3(side * 0.29, 1.08, 0.0)
        arm.rotation.z = side * -0.12
        arm.material_override = shirt_material
        person.add_child(arm)

func _decorate_traffic_car(vehicle: Node3D, body_color: Color) -> void:
    # Add wheels, glass, bumpers and lamps to the low-poly traffic sedans.
    for side in [-1.0, 1.0]:
        for axle_z in [-1.25, 1.25]:
            var wheel := MeshInstance3D.new()
            wheel.position = Vector3(side * 1.02, 0.42, axle_z)
            wheel.rotation_degrees.z = 90.0
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.34
            wheel_mesh.bottom_radius = 0.34
            wheel_mesh.height = 0.18
            wheel.mesh = wheel_mesh
            var tire_mat := StandardMaterial3D.new()
            tire_mat.albedo_color = Color(0.025, 0.025, 0.03)
            wheel.material_override = tire_mat
            vehicle.add_child(wheel)
        _car_part(vehicle, Vector3(side * 0.84, 1.45, -0.2), Vector3(0.08, 0.38, 1.25), Color(0.08, 0.16, 0.2))
        _car_part(vehicle, Vector3(side * 1.02, 0.9, -0.65), Vector3(0.2, 0.14, 0.28), body_color.darkened(0.12))
    _car_part(vehicle, Vector3(0, 1.52, -1.05), Vector3(1.45, 0.38, 0.08), Color(0.12, 0.18, 0.22))
    _car_part(vehicle, Vector3(0, 1.52, 0.82), Vector3(1.4, 0.34, 0.08), Color(0.12, 0.18, 0.22))
    _car_part(vehicle, Vector3(0, 0.45, -2.02), Vector3(1.7, 0.2, 0.12), Color(0.16, 0.16, 0.17))
    _car_part(vehicle, Vector3(0, 0.45, 2.02), Vector3(1.7, 0.2, 0.12), Color(0.16, 0.16, 0.17))
    _car_part(vehicle, Vector3(-0.62, 0.88, -2.05), Vector3(0.32, 0.18, 0.08), Color(1.0, 0.9, 0.66))
    _car_part(vehicle, Vector3(0.62, 0.88, -2.05), Vector3(0.32, 0.18, 0.08), Color(1.0, 0.9, 0.66))
    _car_part(vehicle, Vector3(-0.62, 0.88, 2.05), Vector3(0.32, 0.18, 0.08), Color(0.78, 0.02, 0.015))
    _car_part(vehicle, Vector3(0.62, 0.88, 2.05), Vector3(0.32, 0.18, 0.08), Color(0.78, 0.02, 0.015))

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

    var quality_button := Button.new()
    quality_button.text = "کیفیت گرافیک"
    quality_button.position = Vector2(24, 105)
    quality_button.custom_minimum_size = Vector2(190, 52)
    quality_button.pressed.connect(_show_graphics_settings)
    layer.add_child(quality_button)

    mission_label = Label.new()
    mission_label.name = "MissionLabel"
    mission_label.text = mission_names[0]
    mission_label.position = Vector2(24, 155)
    mission_label.add_theme_font_size_override("font_size", 20)
    layer.add_child(mission_label)

    var speed_label := Label.new()
    speed_label.name = "SpeedLabel"
    speed_label.position = Vector2(24, 58)
    speed_label.add_theme_font_size_override("font_size", 22)
    layer.add_child(speed_label)

    var gear_label := Label.new()
    gear_label.name = "GearLabel"
    gear_label.text = "دنده: ۱"
    gear_label.position = Vector2(24, 84)
    gear_label.add_theme_font_size_override("font_size", 20)
    layer.add_child(gear_label)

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
    _touch_button(controls, "بوق", "horn")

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
        "horn":
            button.button_down.connect(func(): horn_active = true)
            button.button_up.connect(func(): horn_active = false)

func _show_graphics_settings() -> void:
    var dialog := AcceptDialog.new()
    dialog.title = "تنظیم کیفیت گرافیک"
    dialog.dialog_text = "کیفیت موردنظر را انتخاب کنید:"
    var choices := OptionButton.new()
    choices.add_item("کم - مناسب گوشی‌های ضعیف", 0)
    choices.add_item("متوسط", 1)
    choices.add_item("زیاد - کیفیت بهتر")
    choices.position = Vector2(20, 70)
    choices.custom_minimum_size = Vector2(300, 48)
    dialog.add_child(choices)
    dialog.confirmed.connect(func(): _apply_graphics_quality(choices.selected))
    add_child(dialog)
    dialog.popup_centered(Vector2i(360, 190))

func _apply_graphics_quality(level: int) -> void:
    var viewport := get_viewport()
    match level:
        0:
            viewport.msaa_3d = Viewport.MSAA_DISABLED
            if sun_light != null:
                sun_light.shadow_enabled = false
            if world_environment != null:
                world_environment.environment.glow_enabled = false
        1:
            viewport.msaa_3d = Viewport.MSAA_2X
            if sun_light != null:
                sun_light.shadow_enabled = false
            if world_environment != null:
                world_environment.environment.glow_enabled = false
        _:
            viewport.msaa_3d = Viewport.MSAA_4X
            if sun_light != null:
                sun_light.shadow_enabled = true
            if world_environment != null:
                world_environment.environment.glow_enabled = true

func _make_audio() -> void:
    engine_player = AudioStreamPlayer.new()
    var generator := AudioStreamGenerator.new()
    generator.mix_rate = 22050.0
    generator.buffer_length = 0.15
    engine_player.stream = generator
    engine_player.volume_db = -10.0
    add_child(engine_player)
    engine_player.play()
    engine_playback = engine_player.get_stream_playback() as AudioStreamGeneratorPlayback

func _process(delta: float) -> void:
    var label := get_node_or_null("CanvasLayer/SpeedLabel")
    if label:
        label.text = "سرعت: %d کیلومتر/ساعت" % int(abs(speed) * 3.6)
    var gear_label := get_node_or_null("CanvasLayer/GearLabel")
    if gear_label:
        gear_label.text = "دنده: %d" % current_gear
    _update_mission()
    if engine_playback == null:
        return
    var throttle := 1.0 if touch_accel or Input.is_action_pressed("ui_up") else 0.0
    var target_frequency: float = 48.0 + absf(speed) * 3.0 + throttle * 24.0
    engine_frequency_smoothed = lerpf(engine_frequency_smoothed, target_frequency, clampf(delta * 5.0, 0.0, 1.0))
    var sample_rate := 22050.0
    var frames := 256
    if not engine_playback.can_push_buffer(frames):
        return
    for i in range(frames):
        var fundamental := sin(audio_phase)
        var second_harmonic := sin(audio_phase * 2.0) * 0.32
        var third_harmonic := sin(audio_phase * 3.0) * 0.14
        var engine_sample := (fundamental + second_harmonic + third_harmonic) * 0.035
        var horn_sample := 0.0
        if horn_active:
            horn_sample = sin(horn_phase) * 0.11 + sin(horn_phase * 1.26) * 0.075
            horn_phase += TAU * 410.0 / sample_rate
            if horn_phase > TAU:
                horn_phase = fmod(horn_phase, TAU)
        var sample := clampf(engine_sample + horn_sample, -0.8, 0.8)
        audio_phase += TAU * engine_frequency_smoothed / sample_rate
        if audio_phase > TAU:
            audio_phase = fmod(audio_phase, TAU)
        engine_playback.push_frame(Vector2(sample, sample))

func _update_mission() -> void:
    if car == null or mission_complete or mission_label == null:
        return
    if mission_index >= mission_targets.size():
        mission_complete = true
        mission_label.text = "همه مأموریت‌های آزمایشی انجام شد!"
        return
    var target_z: float = mission_targets[mission_index]
    var travelled: float = maxf(0.0, 8.0 - car.global_position.z)
    var required: float = 8.0 - target_z
    mission_label.text = "%s | پیشرفت: %d%%" % [mission_names[mission_index], int(clampf(travelled / required * 100.0, 0.0, 100.0))]
    if car.global_position.z <= target_z:
        mission_index += 1
        if mission_index >= mission_targets.size():
            mission_complete = true
            mission_label.text = "آفرین! همه مأموریت‌های جوانرود تمام شد."
        else:
            mission_label.text = "مأموریت انجام شد! " + mission_names[mission_index]
