extends Node3D

# Regional road prototype: clear daytime only.
const MAP_DATA_PATH := "res://data/region_map.json"

func _ready() -> void:
    _setup_daylight()
    _build_terrain_floor()
    _build_regional_roads()
    _build_mountain_scenery()
    _spawn_player_car()
    _show_main_menu()

func _setup_daylight() -> void:
    var world := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY

    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.12, 0.43, 0.82)
    sky_material.sky_horizon_color = Color(0.62, 0.82, 0.98)
    sky_material.ground_bottom_color = Color(0.28, 0.32, 0.25)
    sky_material.ground_horizon_color = Color(0.62, 0.72, 0.58)
    sky.sky_material = sky_material

    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    environment.ambient_light_color = Color(0.78, 0.82, 0.88)
    environment.ambient_light_energy = 0.85
    world.environment = environment
    add_child(world)

    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
    sun.light_energy = 1.15
    sun.shadow_enabled = true
    add_child(sun)

func _build_regional_roads() -> void:
    if not FileAccess.file_exists(MAP_DATA_PATH):
        push_warning("Regional map data was not found.")
        return

    var parsed = JSON.parse_string(FileAccess.get_file_as_string(MAP_DATA_PATH))
    if typeof(parsed) != TYPE_DICTIONARY:
        push_warning("Regional map data is invalid.")
        return

    var positions: Dictionary = {}
    for settlement in parsed.get("settlements", []):
        positions[settlement["id"]] = Vector3(
            settlement["position"][0],
            settlement["position"][1],
            settlement["position"][2]
        )

    var road_index := 0
    for route in parsed.get("roads", []):
        var from_id: String = route["from"]
        var to_id: String = route["to"]
        if not positions.has(from_id) or not positions.has(to_id):
            continue
        _create_curved_road(
            positions[from_id],
            positions[to_id],
            str(route.get("class", "local")),
            road_index
        )
        road_index += 1

func _create_curved_road(start: Vector3, finish: Vector3, road_class: String, seed_index: int) -> void:
    var width := 8.0
    if road_class == "main":
        width = 11.0
    elif road_class == "mountain":
        width = 7.0

    var direction := finish - start
    var side := Vector3(-direction.z, 0.0, direction.x).normalized()
    var bend := side * (float((seed_index % 3) - 1) * minf(direction.length() * 0.10, 22.0))
    var control := (start + finish) * 0.5 + bend
    var previous := start

    for step in range(1, 25):
        var t := float(step) / 24.0
        var point := start.lerp(control, t).lerp(control.lerp(finish, t), t)
        _add_road_segment(previous, point, width, road_class)
        previous = point

func _add_road_segment(a: Vector3, b: Vector3, width: float, road_class: String) -> void:
    var delta := b - a
    var length := delta.length()
    if length < 0.1:
        return

    var road_body := StaticBody3D.new()
    road_body.name = "RegionalRoadCollision"
    road_body.position = (a + b) * 0.5 + Vector3(0.0, -0.12, 0.0)
    road_body.rotation.y = atan2(delta.x, delta.z)

    var mesh := BoxMesh.new()
    mesh.size = Vector3(width, 0.28, length + 0.35)
    var road_mesh := MeshInstance3D.new()
    road_mesh.name = "RoadSurface"
    road_mesh.mesh = mesh
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.16, 0.17, 0.18)
    material.roughness = 0.98
    road_mesh.material_override = material
    road_body.add_child(road_mesh)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = mesh.size
    collision.shape = shape
    road_body.add_child(collision)
    add_child(road_body)

func _build_terrain_floor() -> void:
    var floor_body := StaticBody3D.new()
    floor_body.name = "WorldGround"
    var floor_mesh := MeshInstance3D.new()
    var plane := BoxMesh.new()
    plane.size = Vector3(1800.0, 0.5, 1800.0)
    floor_mesh.mesh = plane
    var ground_material := StandardMaterial3D.new()
    ground_material.albedo_color = Color(0.30, 0.38, 0.25)
    ground_material.roughness = 1.0
    floor_mesh.material_override = ground_material
    floor_body.add_child(floor_mesh)

    var floor_collision := CollisionShape3D.new()
    var floor_shape := BoxShape3D.new()
    floor_shape.size = plane.size
    floor_collision.shape = floor_shape
    floor_body.add_child(floor_collision)
    floor_body.position.y = -0.55
    add_child(floor_body)

func _build_mountain_scenery() -> void:
    var rng := RandomNumberGenerator.new()
    rng.seed = 24681357

    var rock_material := StandardMaterial3D.new()
    rock_material.albedo_color = Color(0.34, 0.38, 0.34)
    rock_material.roughness = 1.0

    var tree_material := StandardMaterial3D.new()
    tree_material.albedo_color = Color(0.16, 0.34, 0.19)
    tree_material.roughness = 1.0

    var trunk_material := StandardMaterial3D.new()
    trunk_material.albedo_color = Color(0.28, 0.19, 0.12)

    # Low-poly mountain forms placed around the settlement corridor.
    for i in range(34):
        var hill := MeshInstance3D.new()
        hill.name = "DistantMountain"
        var hill_mesh := SphereMesh.new()
        hill_mesh.radial_segments = 8
        hill_mesh.rings = 4
        hill.mesh = hill_mesh
        var scale_x := rng.randf_range(24.0, 55.0)
        var scale_y := rng.randf_range(18.0, 42.0)
        var scale_z := rng.randf_range(24.0, 55.0)
        hill.scale = Vector3(scale_x, scale_y, scale_z)
        hill.position = Vector3(
            rng.randf_range(-620.0, 420.0),
            scale_y * 0.55 - 3.0,
            rng.randf_range(-700.0, 440.0)
        )
        hill.material_override = rock_material
        add_child(hill)

    # Small roadside tree groups; visual prototypes without collision yet.
    for i in range(90):
        var x := rng.randf_range(-560.0, 360.0)
        var z := rng.randf_range(-620.0, 360.0)
        var trunk_height := rng.randf_range(2.2, 4.0)

        var trunk := MeshInstance3D.new()
        var trunk_mesh := CylinderMesh.new()
        trunk_mesh.top_radius = 0.18
        trunk_mesh.bottom_radius = 0.28
        trunk_mesh.height = trunk_height
        trunk.mesh = trunk_mesh
        trunk.position = Vector3(x, trunk_height * 0.5, z)
        trunk.material_override = trunk_material
        add_child(trunk)

        var crown := MeshInstance3D.new()
        var crown_mesh := SphereMesh.new()
        crown_mesh.radial_segments = 7
        crown_mesh.rings = 4
        crown.mesh = crown_mesh
        var crown_size := rng.randf_range(1.7, 2.8)
        crown.scale = Vector3(crown_size, crown_size * 1.25, crown_size)
        crown.position = Vector3(x, trunk_height + crown_size * 0.55, z)
        crown.material_override = tree_material
        add_child(crown)


func _spawn_player_car() -> void:
    var car := CharacterBody3D.new()
    car.name = "PlayerCar"
    car.set_script(load("res://scripts/car.gd"))
    car.position = Vector3(0.0, 1.2, 0.0)
    add_child(car)

    var camera := Camera3D.new()
    camera.name = "FollowCamera"
    camera.position = Vector3(0.0, 4.8, 9.5)
    camera.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
    car.add_child(camera)
    camera.current = true
    camera.position = Vector3(0.0, 4.8, 9.5)
    camera.look_at(car.position + Vector3(0.0, 1.0, -4.0), Vector3.UP)

    var controls_script = load("res://scripts/mobile_controls.gd")
    var controls = CanvasLayer.new()
    controls.set_script(controls_script)
    controls.car = car
    add_child(controls)


    var dashboard_script = load("res://scripts/dashboard.gd")
    var dashboard = CanvasLayer.new()
    dashboard.set_script(dashboard_script)
    dashboard.car = car
    add_child(dashboard)

func _show_main_menu() -> void:
    var menu := CanvasLayer.new()
    menu.name = "MainMenu"
    menu.set_script(load("res://scripts/main_menu.gd"))
    add_child(menu)
