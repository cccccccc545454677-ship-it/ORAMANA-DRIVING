extends Node3D

# Regional road prototype: clear daytime only.
const MAP_DATA_PATH := "res://data/region_map.json"

func _ready() -> void:
    _setup_daylight()
    _build_regional_roads()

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

    # Short segments approximate a smooth mountain-road curve.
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

    var road := MeshInstance3D.new()
    road.name = "RegionalRoad"
    var mesh := BoxMesh.new()
    mesh.size = Vector3(width, 0.28, length + 0.35)
    road.mesh = mesh
    road.position = (a + b) * 0.5 + Vector3(0.0, -0.12, 0.0)
    road.rotation.y = atan2(delta.x, delta.z)

    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.16, 0.17, 0.18)
    material.roughness = 0.98
    road.material_override = material
    add_child(road)
