extends Node3D

# Clean foundation for the independent Oramanat driving game.
# All scenery and vehicle assets will be added in later development stages.

func _ready() -> void:
    _setup_daylight()
    _create_test_road()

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

func _create_test_road() -> void:
    var road := MeshInstance3D.new()
    road.name = "TemporaryTestRoad"
    var road_mesh := BoxMesh.new()
    road_mesh.size = Vector3(12.0, 0.25, 180.0)
    road.mesh = road_mesh
    road.position = Vector3(0.0, -0.15, -75.0)

    var road_material := StandardMaterial3D.new()
    road_material.albedo_color = Color(0.18, 0.19, 0.20)
    road_material.roughness = 0.96
    road.material_override = road_material
    add_child(road)

    for z in range(-160, 10, 12):
        var marking := MeshInstance3D.new()
        var marking_mesh := BoxMesh.new()
        marking_mesh.size = Vector3(0.16, 0.03, 4.5)
        marking.mesh = marking_mesh
        marking.position = Vector3(0.0, 0.0, float(z))
        var marking_material := StandardMaterial3D.new()
        marking_material.albedo_color = Color(0.92, 0.88, 0.72)
        marking.material_override = marking_material
        add_child(marking)
