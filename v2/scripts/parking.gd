extends Node3D

# Mobile-friendly 3D showroom parking bay for the current compact sedan.
func _ready() -> void:
    _build_floor()
    _build_bay_markings()
    _build_canopy()
    _build_lighting()
    _build_backdrop()

func _mat(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = color
    m.roughness = roughness
    m.metallic = metallic
    return m

func _box(label: String, size: Vector3, pos: Vector3, material: Material, parent: Node = self) -> MeshInstance3D:
    var n := MeshInstance3D.new()
    n.name = label
    var mesh := BoxMesh.new()
    mesh.size = size
    n.mesh = mesh
    n.position = pos
    n.material_override = material
    parent.add_child(n)
    return n

func _build_floor() -> void:
    var concrete := _mat(Color(0.25, 0.28, 0.30), 0.96)
    var floor := _box("PolishedConcreteFloor", Vector3(34.0, 0.35, 30.0), Vector3(0.0, -0.32, 0.0), concrete)
    var edge := _mat(Color(0.12, 0.15, 0.17), 0.9)
    _box("FrontApron", Vector3(34.0, 0.12, 5.0), Vector3(0.0, -0.12, 15.0), edge)

func _build_bay_markings() -> void:
    var line := _mat(Color(0.92, 0.84, 0.52), 0.75)
    for x in [-5.0, 5.0]:
        _box("ParkingBayLine", Vector3(0.13, 0.025, 12.0), Vector3(x, -0.125, 1.0), line)
    _box("ParkingBayStopLine", Vector3(10.0, 0.025, 0.13), Vector3(0.0, -0.125, -5.0), line)
    var rubber := _mat(Color(0.045, 0.05, 0.055), 0.95)
    _box("WheelStop", Vector3(3.0, 0.22, 0.30), Vector3(0.0, 0.02, -4.1), rubber)
    var white := _mat(Color(0.86, 0.88, 0.88), 0.8)
    _box("ParkingArrowStem", Vector3(0.18, 0.025, 2.2), Vector3(0.0, -0.12, 8.0), white)
    _box("ParkingArrowHead", Vector3(1.0, 0.025, 0.18), Vector3(0.0, -0.12, 7.0), white)

func _build_canopy() -> void:
    var steel := _mat(Color(0.10, 0.14, 0.17), 0.55, 0.55)
    var roof := _mat(Color(0.075, 0.10, 0.13), 0.48, 0.35)
    for x in [-8.0, 8.0]:
        for z in [-7.0, 7.0]:
            _box("CanopyPillar", Vector3(0.38, 5.2, 0.38), Vector3(x, 2.45, z), steel)
    _box("CanopyRoof", Vector3(19.0, 0.42, 18.0), Vector3(0.0, 5.2, 0.0), roof)
    _box("FrontCanopyBeam", Vector3(19.0, 0.35, 0.35), Vector3(0.0, 4.65, 8.9), steel)
    _box("RearCanopyBeam", Vector3(19.0, 0.35, 0.35), Vector3(0.0, 4.65, -8.9), steel)

func _build_lighting() -> void:
    var lamp_mat := _mat(Color(1.0, 0.86, 0.62), 0.35)
    for x in [-5.0, 5.0]:
        for z in [-5.0, 5.0]:
            _box("CeilingLightPanel", Vector3(2.4, 0.08, 0.7), Vector3(x, 4.94, z), lamp_mat)
    var sun := DirectionalLight3D.new()
    sun.name = "ShowroomSunlight"
    sun.rotation_degrees = Vector3(-52.0, -25.0, 0.0)
    sun.light_energy = 0.75
    sun.shadow_enabled = true
    add_child(sun)

func _build_backdrop() -> void:
    var wall := _mat(Color(0.18, 0.22, 0.25), 0.9)
    _box("RearShowroomWall", Vector3(34.0, 6.0, 0.45), Vector3(0.0, 2.6, -14.5), wall)
    var accent := _mat(Color(0.78, 0.49, 0.16), 0.62, 0.25)
    _box("ShowroomAccentBand", Vector3(34.0, 0.22, 0.50), Vector3(0.0, 4.1, -14.22), accent)
    var sign_mat := _mat(Color(0.025, 0.045, 0.06), 0.45)
    _box("InstaStyleParkingSign", Vector3(7.5, 1.6, 0.18), Vector3(0.0, 3.0, -14.15), sign_mat)
    var lettering := _mat(Color(1.0, 0.76, 0.30), 0.4, 0.15)
    _box("ParkingSignAccent", Vector3(4.8, 0.10, 0.05), Vector3(0.0, 2.65, -14.02), lettering)
