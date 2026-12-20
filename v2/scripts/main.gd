extends Node3D

# Regional road prototype: clear daytime only.
const MAP_DATA_PATH := "res://data/region_map.json"
var PlayerCar: Variant = null

var nature_audio_player: AudioStreamPlayer
var nature_audio_playback: AudioStreamGeneratorPlayback
var nature_audio_phase := 0.0
var nature_noise_state := 73421
var nature_filtered_noise := 0.0
var bird_call_timer := 5.0
var bird_call_remaining := 0.0
var bird_call_phase := 0.0


var camera_mode_index := 0
var camera_modes := ["تعقیب", "نزدیک", "کابین"]
var camera_mode_label: Label
var camera_target_offset := Vector3(0.0, 3.2, 7.5)
var camera_current_offset := Vector3(0.0, 3.2, 7.5)

func _create_camera_mode_button() -> void:
    var ui := get_node_or_null("UI")
    if not is_instance_valid(ui):
        return
    var button := Button.new()
    button.name = "CameraModeButton"
    button.text = "دوربین: تعقیب"
    button.position = Vector2(18, 175)
    button.size = Vector2(170, 52)
    ui.add_child(button)
    button.pressed.connect(_cycle_camera_mode)

func _cycle_camera_mode() -> void:
    camera_mode_index = (camera_mode_index + 1) % camera_modes.size()
    match camera_mode_index:
        0:
            camera_target_offset = Vector3(0.0, 3.2, 7.5)
        1:
            camera_target_offset = Vector3(0.0, 1.8, 4.0)
        2:
            camera_target_offset = Vector3(0.0, 1.45, 0.15)
    var button := get_node_or_null("UI/CameraModeButton") as Button
    if is_instance_valid(button):
        button.text = "دوربین: " + camera_modes[camera_mode_index]

func _update_camera_modes(delta: float) -> void:
    var cam := get_viewport().get_camera_3d()
    if not is_instance_valid(cam) or not is_instance_valid(PlayerCar):
        return
    camera_current_offset = camera_current_offset.lerp(camera_target_offset, minf(delta * 4.5, 1.0))
    if camera_mode_index == 2:
        # Cockpit camera is a child of the car, so use local coordinates.
        var cockpit_target := Vector3(0.0, 1.45, 0.15)
        cam.position = cam.position.lerp(cockpit_target, minf(delta * 7.0, 1.0))
        var steering_look := 0.0
        if "steering_input" in PlayerCar:
            steering_look = PlayerCar.steering_input * 0.075
        cam.rotation = cam.rotation.lerp(Vector3(-0.025, -steering_look, 0.0), minf(delta * 5.0, 1.0))
        cam.fov = lerpf(cam.fov, 72.0 + clampf(absf(PlayerCar.velocity.length()) * 0.12, 0.0, 7.0), minf(delta * 2.5, 1.0))
    else:
        var desired: Vector3 = PlayerCar.global_position + PlayerCar.global_transform.basis * camera_current_offset
        cam.global_position = cam.global_position.lerp(desired, minf(delta * 5.0, 1.0))
        var look_target: Vector3 = PlayerCar.global_position + Vector3.UP * 1.1
        var look_direction: Vector3 = look_target - cam.global_position
        if look_direction.length_squared() > 0.0001:
            cam.global_transform = Transform3D(Basis.looking_at(look_direction.normalized(), Vector3.UP), cam.global_position)
        cam.fov = lerpf(cam.fov, 70.0, minf(delta * 2.5, 1.0))


var hud_speed_label: Label
var hud_gear_label: Label
var hud_location_label: Label
var hud_status_label: Label
var hud_rpm_label: Label
var hud_rpm_bar: ProgressBar
var hud_panel: PanelContainer

func _to_persian_digits(value: String) -> String:
    var result := value
    var western := ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
    var persian := ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
    for index in range(western.size()):
        result = result.replace(western[index], persian[index])
    return result

func _localized_gear_label(gear_value: Variant) -> String:
    var gear_text := str(gear_value)
    if gear_text == "N":
        return "خلاص"
    if gear_text == "R":
        return "عقب"
    return _to_persian_digits(gear_text)

func _build_hud_panel() -> void:
    var ui := get_node_or_null("UI")
    if not is_instance_valid(ui):
        return
    hud_panel = PanelContainer.new()
    hud_panel.name = "ProfessionalHUD"
    hud_panel.position = Vector2(18, 18)
    hud_panel.size = Vector2(250, 174)
    ui.add_child(hud_panel)
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.025, 0.035, 0.05, 0.82)
    style.set_corner_radius_all(14)
    style.set_border_width_all(2)
    style.border_color = Color(0.25, 0.65, 0.9, 0.9)
    style.content_margin_left = 14
    style.content_margin_right = 14
    style.content_margin_top = 8
    style.content_margin_bottom = 8
    hud_panel.add_theme_stylebox_override("panel", style)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 5)
    hud_panel.add_child(column)
    hud_location_label = Label.new()
    hud_location_label.text = "رانندگی اورامانات"
    hud_location_label.add_theme_font_size_override("font_size", 17)
    column.add_child(hud_location_label)
    hud_speed_label = Label.new()
    hud_speed_label.text = "سرعت: ۰ کیلومتر/ساعت"
    hud_speed_label.add_theme_font_size_override("font_size", 23)
    column.add_child(hud_speed_label)
    hud_gear_label = Label.new()
    hud_gear_label.text = "دنده: خلاص"
    column.add_child(hud_gear_label)
    hud_rpm_label = Label.new()
    hud_rpm_label.text = "دور موتور: ۸۰۰ دور/دقیقه"
    hud_rpm_label.add_theme_font_size_override("font_size", 15)
    column.add_child(hud_rpm_label)
    hud_rpm_bar = ProgressBar.new()
    hud_rpm_bar.min_value = 0.0
    hud_rpm_bar.max_value = 6500.0
    hud_rpm_bar.value = 800.0
    hud_rpm_bar.show_percentage = false
    hud_rpm_bar.custom_minimum_size = Vector2(0, 12)
    column.add_child(hud_rpm_bar)
    hud_status_label = Label.new()
    hud_status_label.text = "آماده حرکت"
    column.add_child(hud_status_label)

func _refresh_professional_hud() -> void:
    if not is_instance_valid(PlayerCar):
        return
    if is_instance_valid(hud_speed_label):
        hud_speed_label.text = "سرعت: %s کیلومتر/ساعت" % _to_persian_digits(str(int(absf(PlayerCar.speed) * 3.6)))
    if is_instance_valid(hud_gear_label):
        hud_gear_label.text = "دنده: %s" % _localized_gear_label(PlayerCar.current_gear)
    var current_rpm := clampf(float(PlayerCar.engine_rpm), 0.0, 6500.0)
    if is_instance_valid(hud_rpm_label):
        hud_rpm_label.text = "دور موتور: %s دور/دقیقه" % _to_persian_digits(str(roundi(current_rpm)))
    if is_instance_valid(hud_rpm_bar):
        hud_rpm_bar.value = current_rpm
    if is_instance_valid(hud_status_label):
        if PlayerCar.fuel_liters <= 5.0:
            hud_status_label.text = "هشدار: بنزین کم"
        elif PlayerCar.vehicle_health <= 25.0:
            hud_status_label.text = "هشدار: خودرو آسیب دیده"
        else:
            hud_status_label.text = "آماده حرکت"


var minimap_panel: PanelContainer
var minimap_draw: Control

func _build_minimap() -> void:
    var ui := get_node_or_null("UI")
    if not is_instance_valid(ui):
        return
    minimap_panel = PanelContainer.new()
    minimap_panel.name = "MiniMapPanel"
    minimap_panel.position = Vector2(-190, 18)
    minimap_panel.anchor_left = 1.0
    minimap_panel.anchor_right = 1.0
    minimap_panel.size = Vector2(172, 190)
    ui.add_child(minimap_panel)
    var panel_style := StyleBoxFlat.new()
    panel_style.bg_color = Color(0.025, 0.035, 0.05, 0.9)
    panel_style.set_corner_radius_all(14)
    panel_style.set_border_width_all(2)
    panel_style.border_color = Color(0.25, 0.65, 0.9, 0.9)
    panel_style.content_margin_left = 5
    panel_style.content_margin_right = 5
    panel_style.content_margin_top = 5
    panel_style.content_margin_bottom = 5
    minimap_panel.add_theme_stylebox_override("panel", panel_style)
    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 2)
    minimap_panel.add_child(layout)
    var title := Label.new()
    title.text = "نقشه مسیر"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 13)
    layout.add_child(title)
    minimap_draw = Control.new()
    minimap_draw.name = "MiniMapDrawing"
    minimap_draw.custom_minimum_size = Vector2(154, 142)
    minimap_draw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
    minimap_draw.draw.connect(_draw_minimap)
    layout.add_child(minimap_draw)
    var footer := Label.new()
    footer.name = "MiniMapFooter"
    footer.text = "جوانرود و اورامانات"
    footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    footer.add_theme_font_size_override("font_size", 10)
    layout.add_child(footer)

func _draw_minimap() -> void:
    if not is_instance_valid(minimap_draw):
        return
    var rect := minimap_draw.size
    var center := rect * 0.5
    var radius := minf(rect.x, rect.y) * 0.43
    minimap_draw.draw_circle(center, radius, Color(0.045, 0.075, 0.09, 0.98))
    minimap_draw.draw_arc(center, radius, 0.0, TAU, 72, Color(0.3, 0.65, 0.82), 2.0)
    for tick in range(16):
        var angle := TAU * float(tick) / 16.0
        var outer := center + Vector2(cos(angle), sin(angle)) * (radius - 2.0)
        var inner := center + Vector2(cos(angle), sin(angle)) * (radius - (8.0 if tick % 4 == 0 else 4.0))
        minimap_draw.draw_line(inner, outer, Color(0.45, 0.62, 0.68, 0.8), 1.0)
    var heading_angle := 0.0
    var player_position := Vector3.ZERO
    if is_instance_valid(PlayerCar):
        var forward: Vector3 = -PlayerCar.global_transform.basis.z
        heading_angle = atan2(forward.x, forward.z)
        player_position = PlayerCar.global_position
    # Rotating schematic streets follow the player's heading; this is not surveyed GPS data.
    for offset: float in [-1.0, 0.0, 1.0]:
        var road_points := PackedVector2Array()
        for step in range(9):
            var along := (float(step) - 4.0) * radius * 0.22
            var side: float = offset * radius * 0.38 + sin(float(step) * 0.8 + offset) * radius * 0.055
            var local_point := Vector2(side, along).rotated(-heading_angle)
            road_points.append(center + local_point)
        for point_index in range(road_points.size() - 1):
            minimap_draw.draw_line(road_points[point_index], road_points[point_index + 1], Color(0.48, 0.53, 0.56), 3.0)
    var local_x := int(round(player_position.x))
    var local_z := int(round(player_position.z))
    minimap_draw.draw_string(ThemeDB.fallback_font, Vector2(5, rect.y - 3), "مختصات: %s ، %s" % [_to_persian_digits(str(local_x)), _to_persian_digits(str(local_z))], HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.72, 0.82, 0.86))
    minimap_draw.draw_string(ThemeDB.fallback_font, Vector2(center.x - 12.0, 12), "شمال", HORIZONTAL_ALIGNMENT_CENTER, -1, 10, Color(0.75, 0.9, 1.0))
    var points := PackedVector2Array([
        center + Vector2(0.0, -11.0),
        center + Vector2(-8.0, 8.0),
        center + Vector2(0.0, 4.0),
        center + Vector2(8.0, 8.0)
    ])
    var rotated_points := PackedVector2Array()
    for point in points:
        rotated_points.append(center + (point - center).rotated(-heading_angle))
    minimap_draw.draw_colored_polygon(rotated_points, Color(0.25, 0.95, 0.48))
    minimap_draw.draw_arc(center, 3.0, 0.0, TAU, 20, Color.WHITE, 1.0)

func _refresh_minimap() -> void:
    if is_instance_valid(minimap_draw):
        minimap_draw.queue_redraw()
    var footer := get_node_or_null("UI/MiniMapPanel/VBoxContainer/MiniMapFooter") as Label
    if is_instance_valid(footer) and is_instance_valid(PlayerCar):
        footer.text = "سرعت: %s" % _to_persian_digits(str(roundi(absf(float(PlayerCar.speed)))))


const SAVE_PATH := "user://oramanat_progress.save"
var save_status_label: Label
var save_timer := 0.0

func _save_game_progress() -> void:
    var vehicle_data: Dictionary = {}
    if is_instance_valid(PlayerCar) and PlayerCar.has_method("get_save_data"):
        vehicle_data = PlayerCar.get_save_data()
    var data := {
        "version": 2,
        "last_city": "جوانرود",
        "vehicle": vehicle_data,
        "saved_at": Time.get_datetime_string_from_system()
    }
    var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
    if file == null:
        push_warning("Could not open progress save file: %s" % error_string(FileAccess.get_open_error()))
        return
    file.store_var(data)
    file.flush()
    var save_error := file.get_error()
    file.close()
    if save_error != OK:
        push_warning("Progress save failed: %s" % error_string(save_error))

func _load_game_progress() -> void:
    if not FileAccess.file_exists(SAVE_PATH):
        return
    var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
    if file == null:
        push_warning("Could not open progress save file for reading.")
        return
    var data = file.get_var()
    file.close()
    if typeof(data) != TYPE_DICTIONARY:
        push_warning("Progress save data is invalid.")
        return
    var save_version := int(data.get("version", 0))
    if save_version < 1 or save_version > 2:
        push_warning("Progress save version is not supported.")
        return
    if is_instance_valid(PlayerCar) and data.has("vehicle") and typeof(data["vehicle"]) == TYPE_DICTIONARY:
        if PlayerCar.has_method("load_save_data"):
            PlayerCar.load_save_data(data["vehicle"])


func _apply_mobile_quality_settings() -> void:
    # Low-cost rendering preset for Android phones.
    RenderingServer.set_default_clear_color(Color(0.45, 0.72, 0.94, 1.0))
    var viewport := get_viewport()
    if is_instance_valid(viewport):
        viewport.msaa_3d = Viewport.MSAA_DISABLED
        viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
        viewport.use_taa = false
        if OS.has_feature("mobile"):
            viewport.scaling_3d_scale = 0.82
    if OS.has_feature("mobile"):
        ProjectSettings.set_setting("rendering/lights_and_shadows/directional_shadow/size", 512)



func _apply_mobile_scene_optimization() -> void:
    if not OS.has_feature("mobile"):
        return
    # Disable expensive real-time shadows on the low-end mobile preset.
    var pending: Array[Node] = [self]
    while not pending.is_empty():
        var node: Node = pending.pop_back()
        for child in node.get_children():
            pending.append(child)
        if node is Light3D:
            (node as Light3D).shadow_enabled = false
        if node is GeometryInstance3D:
            (node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _setup_nature_audio() -> void:
    # Quiet outdoor ambience only: soft wind and occasional synthesized bird calls.
    # No background music is created or played.
    nature_audio_player = AudioStreamPlayer.new()
    nature_audio_player.name = "OutdoorNatureAmbience"
    nature_audio_player.volume_db = -17.0
    var generator := AudioStreamGenerator.new()
    generator.mix_rate = 22050.0
    generator.buffer_length = 0.24
    nature_audio_player.stream = generator
    add_child(nature_audio_player)
    nature_audio_player.play()
    nature_audio_playback = nature_audio_player.get_stream_playback() as AudioStreamGeneratorPlayback


func _update_nature_audio(delta: float) -> void:
    if not is_instance_valid(nature_audio_playback):
        return
    var sample_rate := 22050.0
    bird_call_timer = maxf(0.0, bird_call_timer - delta)
    if bird_call_timer <= 0.0 and bird_call_remaining <= 0.0:
        bird_call_remaining = randf_range(0.45, 0.9)
        bird_call_timer = randf_range(7.0, 14.0)
        bird_call_phase = 0.0
    var frames := mini(nature_audio_playback.get_frames_available(), int(sample_rate * 0.10))
    for i in range(frames):
        nature_noise_state = int((nature_noise_state * 1103515245 + 12345) & 0x7fffffff)
        var white_noise := float(nature_noise_state) / 1073741824.0 - 1.0
        nature_filtered_noise = nature_filtered_noise * 0.965 + white_noise * 0.035
        nature_audio_phase += TAU * 0.07 / sample_rate
        var wind := nature_filtered_noise * 0.16 + sin(nature_audio_phase) * 0.018
        var bird := 0.0
        if bird_call_remaining > 0.0:
            var bird_frequency := 1850.0 + 420.0 * sin(bird_call_phase * 0.7)
            bird_call_phase += TAU * bird_frequency / sample_rate
            var chirp_envelope := maxf(0.0, sin(PI * clampf(bird_call_remaining / 0.9, 0.0, 1.0)))
            bird = sin(bird_call_phase) * chirp_envelope * 0.055
            bird_call_remaining -= 1.0 / sample_rate
        var sample := clampf(wind + bird, -0.22, 0.22)
        nature_audio_playback.push_frame(Vector2(sample, sample))


func _apply_audio_policy() -> void:
    # Background music is intentionally disabled for the entire game.
    # Vehicle sounds, horns, brakes and outdoor ambience use their own audio players.
    var music_bus := AudioServer.get_bus_index("Music")
    if music_bus >= 0:
        AudioServer.set_bus_mute(music_bus, true)
        AudioServer.set_bus_volume_db(music_bus, -80.0)

var loading_layer: CanvasLayer
var loading_label: Label
var loading_progress: ProgressBar

func _ready() -> void:
    _apply_audio_policy()
    _apply_mobile_quality_settings()
    _show_loading_screen()
    call_deferred("_initialize_world")

func _show_loading_screen() -> void:
    loading_layer = CanvasLayer.new()
    loading_layer.name = "LoadingScreen"
    add_child(loading_layer)
    var background := ColorRect.new()
    background.color = Color(0.035, 0.055, 0.075, 1.0)
    background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    loading_layer.add_child(background)
    var center := CenterContainer.new()
    center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    loading_layer.add_child(center)
    var box := VBoxContainer.new()
    box.custom_minimum_size = Vector2(280, 100)
    box.add_theme_constant_override("separation", 14)
    center.add_child(box)
    loading_label = Label.new()
    loading_label.text = "در حال آماده‌سازی رانندگی اورامانات..."
    loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    loading_label.add_theme_font_size_override("font_size", 20)
    box.add_child(loading_label)
    loading_progress = ProgressBar.new()
    loading_progress.min_value = 0
    loading_progress.max_value = 100
    loading_progress.value = 0
    loading_progress.custom_minimum_size = Vector2(280, 18)
    loading_progress.show_percentage = true
    box.add_child(loading_progress)

func _set_loading_progress(percent: float, message: String) -> void:
    if is_instance_valid(loading_label):
        loading_label.text = message
    if is_instance_valid(loading_progress):
        loading_progress.value = percent

func _initialize_world() -> void:
    if not OS.has_feature("mobile"):
        _setup_nature_audio()
    call_deferred("_load_game_progress")
    _build_minimap()
    _build_hud_panel()
    _create_camera_mode_button()
    _setup_daylight()
    await get_tree().process_frame
    _set_loading_progress(10, "در حال ساخت زمین و جاده‌ها...")
    _build_terrain_floor()
    _build_regional_roads()
    await get_tree().process_frame
    _set_loading_progress(25, "در حال ساخت شهرها...")
    _build_javanrud_city()
    await get_tree().process_frame
    _build_paveh_city()
    await get_tree().process_frame
    _build_ravansar_city()
    await get_tree().process_frame
    _build_salas_city()
    await get_tree().process_frame
    _set_loading_progress(50, "در حال ساخت روستاها و ساختمان‌ها...")
    _build_regional_villages()
    _add_architecture_details()
    await get_tree().process_frame
    _build_commercial_centers()
    _build_traffic_signs()
    _build_traffic_lights()
    await get_tree().process_frame
    _set_loading_progress(70, "در حال آماده‌سازی خودروها و محیط...")
    _spawn_regional_traffic()
    _spawn_regional_pedestrians()
    _build_regional_fuel_stations()
    _build_regional_repair_shops()
    _build_garage_building()
    _build_mountain_scenery()
    await get_tree().process_frame
    _spawn_player_car()
    _build_parking_showroom()
    _setup_mission_system()
    _setup_race_system()
    _apply_mobile_scene_optimization()
    await get_tree().process_frame
    _set_loading_progress(100, "آماده شد!")
    await get_tree().create_timer(0.35).timeout
    if is_instance_valid(loading_layer):
        loading_layer.queue_free()
    _show_main_menu()

func _setup_daylight() -> void:
    var world := WorldEnvironment.new()
    var environment := Environment.new()
    environment.background_mode = Environment.BG_SKY
    # The world is intentionally locked to clear daytime weather.
    environment.background_energy_multiplier = 1.0
    environment.fog_enabled = false
    environment.volumetric_fog_enabled = false

    var sky := Sky.new()
    var sky_material := ProceduralSkyMaterial.new()
    sky_material.sky_top_color = Color(0.10, 0.39, 0.78)
    sky_material.sky_horizon_color = Color(0.66, 0.84, 0.98)
    sky_material.sky_curve = 0.18
    sky_material.ground_bottom_color = Color(0.27, 0.31, 0.25)
    sky_material.ground_horizon_color = Color(0.58, 0.70, 0.57)
    sky_material.ground_curve = 0.12
    sky_material.use_debanding = true
    sky.sky_material = sky_material
    sky.radiance_size = Sky.RADIANCE_SIZE_256

    environment.sky = sky
    environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
    environment.ambient_light_energy = 0.90
    environment.ambient_light_sky_contribution = 0.92
    environment.reflected_light_source = Environment.REFLECTION_SOURCE_BG
    environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    environment.tonemap_exposure = 1.04
    environment.tonemap_white = 1.1
    environment.adjustment_enabled = true
    environment.adjustment_brightness = 1.03
    environment.adjustment_contrast = 1.07
    environment.adjustment_saturation = 1.06
    world.environment = environment
    add_child(world)

    var sun := DirectionalLight3D.new()
    sun.name = "DaylightSunWithSoftShadows"
    sun.rotation_degrees = Vector3(-48.0, -28.0, 0.0)
    sun.light_color = Color(1.0, 0.96, 0.88)
    sun.light_energy = 1.24
    sun.light_indirect_energy = 1.0
    sun.shadow_enabled = true
    sun.directional_shadow_max_distance = 105.0
    sun.directional_shadow_blend_splits = true
    sun.shadow_bias = 0.04
    sun.shadow_normal_bias = 0.95
    sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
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
        width = 7.5

    var direction := finish - start
    var side := Vector3(-direction.z, 0.0, direction.x).normalized()
    var bend_amount := minf(direction.length() * 0.14, 34.0)
    var bend_sign := -1.0 if seed_index % 2 == 0 else 1.0
    var control_a := start.lerp(finish, 0.33) + side * bend_amount * bend_sign
    var control_b := start.lerp(finish, 0.67) - side * bend_amount * bend_sign * 0.55
    var previous := start
    var segment_count := 36

    for step in range(1, segment_count + 1):
        var t := float(step) / float(segment_count)
        var inverse_t := 1.0 - t
        var point := start * pow(inverse_t, 3.0) + control_a * (3.0 * pow(inverse_t, 2.0) * t) + control_b * (3.0 * inverse_t * pow(t, 2.0)) + finish * pow(t, 3.0)
        _add_road_segment(previous, point, width, road_class)
        previous = point

func _add_road_segment(a: Vector3, b: Vector3, width: float, road_class: String) -> void:
    var delta := b - a
    var length := delta.length()
    if length < 0.1:
        return

    var segment_center := (a + b) * 0.5
    var yaw := atan2(delta.x, delta.z)
    var side := Vector3(cos(yaw), 0.0, -sin(yaw))

    var road_body := StaticBody3D.new()
    road_body.name = "RegionalRoadCollision"
    road_body.position = segment_center + Vector3(0.0, -0.12, 0.0)
    road_body.rotation.y = yaw

    var shoulder_material := StandardMaterial3D.new()
    shoulder_material.albedo_color = Color(0.42, 0.40, 0.34)
    shoulder_material.roughness = 1.0
    var shoulder := MeshInstance3D.new()
    var shoulder_mesh := BoxMesh.new()
    shoulder_mesh.size = Vector3(width + 2.0, 0.18, length + 0.4)
    shoulder.mesh = shoulder_mesh
    shoulder.material_override = shoulder_material
    road_body.add_child(shoulder)

    var road_material := StandardMaterial3D.new()
    road_material.albedo_color = Color(0.13, 0.14, 0.15)
    road_material.roughness = 0.96
    var mesh := BoxMesh.new()
    mesh.size = Vector3(width, 0.16, length + 0.4)
    var road_mesh := MeshInstance3D.new()
    road_mesh.name = "RoadSurface"
    road_mesh.mesh = mesh
    road_mesh.position.y = 0.11
    road_mesh.material_override = road_material
    road_body.add_child(road_mesh)
    _add_asphalt_surface_detail(road_body, width, length, int(round(segment_center.x + segment_center.z)), 0.205)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = Vector3(width, 0.3, length + 0.4)
    collision.shape = shape
    collision.position.y = 0.02
    road_body.add_child(collision)

    var edge_material := StandardMaterial3D.new()
    edge_material.albedo_color = Color(0.88, 0.84, 0.68)
    edge_material.roughness = 0.9
    for edge_side in [-1.0, 1.0]:
        var edge := MeshInstance3D.new()
        var edge_mesh := BoxMesh.new()
        edge_mesh.size = Vector3(0.12, 0.035, length)
        edge.mesh = edge_mesh
        edge.position = Vector3(edge_side * (width * 0.5 - 0.28), 0.205, 0.0)
        edge.material_override = edge_material
        road_body.add_child(edge)

    if road_class == "main":
        var center_line := MeshInstance3D.new()
        var line_mesh := BoxMesh.new()
        line_mesh.size = Vector3(0.14, 0.04, length * 0.42)
        center_line.mesh = line_mesh
        center_line.position = Vector3(0.0, 0.21, 0.0)
        center_line.material_override = edge_material
        road_body.add_child(center_line)

    if road_class == "mountain":
        # A low roadside barrier on the outer edge of mountain bends.
        var barrier_material := StandardMaterial3D.new()
        barrier_material.albedo_color = Color(0.58, 0.60, 0.58)
        barrier_material.metallic = 0.45
        var barrier_side := 1.0 if int(round(segment_center.x + segment_center.z)) % 2 == 0 else -1.0
        var rail := MeshInstance3D.new()
        var rail_mesh := BoxMesh.new()
        rail_mesh.size = Vector3(0.18, 0.42, length + 0.2)
        rail.mesh = rail_mesh
        rail.position = Vector3(barrier_side * (width * 0.5 + 0.65), 0.65, 0.0)
        rail.material_override = barrier_material
        road_body.add_child(rail)

        for post_z in [-length * 0.35, length * 0.35]:
            var post := MeshInstance3D.new()
            var post_mesh := BoxMesh.new()
            post_mesh.size = Vector3(0.22, 0.95, 0.22)
            post.mesh = post_mesh
            post.position = Vector3(barrier_side * (width * 0.5 + 0.65), 0.35, post_z)
            post.material_override = barrier_material
            road_body.add_child(post)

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
    var rock_materials: Array[Material] = []
    for rock_color in [
        Color(0.31, 0.34, 0.32),
        Color(0.39, 0.40, 0.36),
        Color(0.48, 0.46, 0.40),
        Color(0.27, 0.30, 0.29)
    ]:
        var material := StandardMaterial3D.new()
        material.albedo_color = rock_color
        material.roughness = 1.0
        rock_materials.append(material)

    var vegetation_material := StandardMaterial3D.new()
    vegetation_material.albedo_color = Color(0.20, 0.31, 0.19)
    vegetation_material.roughness = 1.0

    # Layered low-poly mountain silhouettes surrounding the regional roads.
    for i in range(18):
        var hill := MeshInstance3D.new()
        hill.name = "LayeredMountainMass"
        var hill_mesh := SphereMesh.new()
        hill_mesh.radial_segments = 10
        hill_mesh.rings = 6
        hill.mesh = hill_mesh
        var width := 44.0 + float((i * 7) % 29)
        var height := 18.0 + float((i * 11) % 25)
        var depth := 34.0 + float((i * 5) % 24)
        hill.scale = Vector3(width, height, depth)
        hill.position = Vector3(-520.0 + float(i) * 62.0, height * 0.38, -300.0 + float((i % 3) * 220))
        hill.material_override = rock_materials[i % rock_materials.size()]
        add_child(hill)

        # Broken ridge peaks give the mountain skyline a more natural silhouette.
        for peak_index in range(3):
            var peak := MeshInstance3D.new()
            peak.name = "JaggedMountainRidge"
            var peak_mesh := CylinderMesh.new()
            peak_mesh.top_radius = 0.8
            peak_mesh.bottom_radius = 7.0 + float((i + peak_index) % 4) * 1.8
            peak_mesh.height = 13.0 + float((i * 3 + peak_index) % 9) * 2.0
            peak_mesh.radial_segments = 7
            peak.mesh = peak_mesh
            peak.position = hill.position + Vector3(
                -width * 0.34 + float(peak_index) * width * 0.34,
                height * 0.58 + peak_mesh.height * 0.28,
                -depth * 0.22 + float((peak_index % 2)) * depth * 0.28
            )
            peak.rotation.z = deg_to_rad(float((i + peak_index) % 7 - 3) * 3.0)
            peak.material_override = rock_materials[(i + peak_index + 1) % rock_materials.size()]
            add_child(peak)

        # Exposed angular rock faces near the foot of selected ridges.
        for rock_index in range(3):
            var outcrop := MeshInstance3D.new()
            outcrop.name = "AngularRockOutcrop"
            var rock_mesh := SphereMesh.new()
            rock_mesh.radial_segments = 6
            rock_mesh.rings = 3
            outcrop.mesh = rock_mesh
            outcrop.scale = Vector3(5.0 + float(rock_index), 3.0 + float(i % 3), 4.0)
            outcrop.position = hill.position + Vector3(
                -width * 0.45 + float(rock_index) * width * 0.42,
                -height * 0.16 + float(rock_index % 2) * 2.0,
                depth * 0.58
            )
            outcrop.material_override = rock_materials[(i + rock_index + 1) % rock_materials.size()]
            add_child(outcrop)

        # Sparse scrub patches on selected mountain slopes.
        if i % 2 == 0:
            for scrub_index in range(4):
                var scrub := MeshInstance3D.new()
                scrub.name = "MountainScrub"
                var scrub_mesh := SphereMesh.new()
                scrub_mesh.radial_segments = 5
                scrub_mesh.rings = 3
                scrub.mesh = scrub_mesh
                scrub.scale = Vector3(2.2, 1.2, 2.0)
                scrub.position = hill.position + Vector3(
                    -width * 0.28 + float(scrub_index) * width * 0.18,
                    -height * 0.08,
                    depth * 0.42
                )
                scrub.material_override = vegetation_material
                add_child(scrub)


func _build_parking_showroom() -> void:
    # Compact 3D display pad around the player car for the opening parking menu.
    var showroom := Node3D.new()
    showroom.name = "ThreeDParkingShowroom"
    add_child(showroom)

    var floor_material := StandardMaterial3D.new()
    floor_material.albedo_color = Color(0.10, 0.14, 0.17)
    floor_material.roughness = 0.82
    var floor := MeshInstance3D.new()
    floor.name = "ShowroomFloor"
    var floor_mesh := BoxMesh.new()
    floor_mesh.size = Vector3(22.0, 0.18, 18.0)
    floor.mesh = floor_mesh
    floor.position = Vector3(0.0, 0.08, 0.0)
    floor.material_override = floor_material
    showroom.add_child(floor)

    var trim_material := StandardMaterial3D.new()
    trim_material.albedo_color = Color(0.12, 0.48, 0.66)
    trim_material.emission_enabled = true
    trim_material.emission = Color(0.04, 0.20, 0.28)
    var rear_strip := MeshInstance3D.new()
    var strip_mesh := BoxMesh.new()
    strip_mesh.size = Vector3(20.0, 0.12, 0.22)
    rear_strip.mesh = strip_mesh
    rear_strip.position = Vector3(0.0, 0.20, -8.55)
    rear_strip.material_override = trim_material
    showroom.add_child(rear_strip)

    var back_wall := MeshInstance3D.new()
    var wall_mesh := BoxMesh.new()
    wall_mesh.size = Vector3(22.0, 4.5, 0.35)
    back_wall.mesh = wall_mesh
    back_wall.position = Vector3(0.0, 2.25, -9.0)
    var wall_material := StandardMaterial3D.new()
    wall_material.albedo_color = Color(0.055, 0.085, 0.11)
    wall_material.roughness = 0.9
    back_wall.material_override = wall_material
    showroom.add_child(back_wall)

    var sign := Label3D.new()
    sign.text = "پارکینگ خودروها"
    sign.position = Vector3(0.0, 3.2, -8.78)
    sign.font_size = 64
    sign.modulate = Color(0.45, 0.82, 0.98)
    sign.outline_size = 8
    showroom.add_child(sign)

    for x in [-9.0, 9.0]:
        var post := MeshInstance3D.new()
        var post_mesh := BoxMesh.new()
        post_mesh.size = Vector3(0.22, 3.6, 0.22)
        post.mesh = post_mesh
        post.position = Vector3(x, 1.8, -8.55)
        post.material_override = trim_material
        showroom.add_child(post)

    var key_light := OmniLight3D.new()
    key_light.name = "ParkingDisplayLight"
    key_light.position = Vector3(0.0, 5.2, 2.5)
    key_light.light_color = Color(0.78, 0.88, 1.0)
    key_light.light_energy = 1.15
    key_light.omni_range = 17.0
    showroom.add_child(key_light)


func _spawn_player_car() -> void:
    var car := CharacterBody3D.new()
    car.name = "PlayerCar"
    car.set_script(load("res://scripts/car.gd"))
    car.position = Vector3(0.0, 1.2, 0.0)
    add_child(car)
    PlayerCar = car as OramanatCar

    var camera := Camera3D.new()
    camera.name = "FollowCamera"
    camera.position = Vector3(0.0, 4.8, 9.5)
    camera.rotation_degrees = Vector3(-18.0, 0.0, 0.0)
    car.add_child(camera)
    camera.current = true
    camera.position = Vector3(0.0, 4.8, 9.5)
    camera.look_at_from_position(camera.global_position, car.global_position + Vector3(0.0, 1.0, -4.0), Vector3.UP)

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


# Procedural first-pass town center for Javanrud. Layout is illustrative, not surveyed.
func _add_realistic_city_alley(start_point: Vector3, end_point: Vector3, width: float, surface_material: Material) -> void:
    var direction := end_point - start_point
    var distance := direction.length()
    var segment_count := maxi(2, int(ceil(distance / 8.0)))
    for segment_index in range(segment_count):
        var t0 := float(segment_index) / float(segment_count)
        var t1 := float(segment_index + 1) / float(segment_count)
        var a := start_point.lerp(end_point, t0)
        var b := start_point.lerp(end_point, t1)
        var midpoint := (a + b) * 0.5
        var segment := MeshInstance3D.new()
        var road_mesh := BoxMesh.new()
        road_mesh.size = Vector3(width, 0.16, maxf(0.5, a.distance_to(b) + 0.25))
        segment.mesh = road_mesh
        segment.position = midpoint + Vector3(0.0, 0.08, 0.0)
        segment.material_override = surface_material
        add_child(segment)
        segment.look_at_from_position(segment.global_position, Vector3(b.x, midpoint.y, b.z), Vector3.UP)
        _add_stone_paving_joints(segment, width, a.distance_to(b))

        var body := StaticBody3D.new()
        body.position = segment.position
        body.rotation = segment.rotation
        var collision := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = road_mesh.size
        collision.shape = shape
        body.add_child(collision)
        add_child(body)

    # Narrow raised curbs on both sides of the alley.
    var side := Vector3(-direction.z, 0.0, direction.x).normalized()
    for side_sign in [-1.0, 1.0]:
        var curb := MeshInstance3D.new()
        var curb_mesh := BoxMesh.new()
        curb_mesh.size = Vector3(0.22, 0.28, distance)
        curb.mesh = curb_mesh
        curb.position = (start_point + end_point) * 0.5 + side * side_sign * (width * 0.5 + 0.16) + Vector3(0.0, 0.14, 0.0)
        curb.material_override = _city_material(Color(0.48, 0.47, 0.42))
        add_child(curb)
        curb.look_at_from_position(curb.global_position, Vector3(end_point.x, curb.global_position.y, end_point.z), Vector3.UP)


func _add_tree_canopy_layers(parent: Node3D, tree_position: Vector3, canopy_scale: Vector3, variant: int = 0) -> void:
    var leaf_colors := [
        Color(0.16, 0.34, 0.18),
        Color(0.23, 0.42, 0.20),
        Color(0.31, 0.45, 0.22),
        Color(0.18, 0.38, 0.25)
    ]
    for clump_index in range(7):
        var clump := MeshInstance3D.new()
        clump.name = "LayeredTreeFoliage"
        var clump_mesh := SphereMesh.new()
        clump_mesh.radial_segments = 7
        clump_mesh.rings = 4
        clump.mesh = clump_mesh
        var spread := 0.34 if clump_index > 0 else 0.0
        var angle := float(clump_index - 1) * 1.256
        clump.scale = Vector3(
            canopy_scale.x * (0.62 if clump_index > 0 else 0.78),
            canopy_scale.y * (0.58 if clump_index > 0 else 0.72),
            canopy_scale.z * (0.62 if clump_index > 0 else 0.78)
        )
        clump.position = tree_position + Vector3(
            cos(angle) * canopy_scale.x * spread,
            0.12 + float(clump_index % 2) * canopy_scale.y * 0.12,
            sin(angle) * canopy_scale.z * spread
        )
        clump.material_override = _city_material(leaf_colors[(variant + clump_index) % leaf_colors.size()])
        if clump_index >= 5:
            clump.scale *= Vector3(0.58, 0.66, 0.58)
            clump.position += Vector3(0.0, canopy_scale.y * 0.32, 0.0)
        parent.add_child(clump)


func _add_asphalt_surface_detail(parent: Node3D, width: float, length: float, seed_value: int = 0, surface_y: float = 0.091) -> void:
    var patch_dark := _city_material(Color(0.105, 0.112, 0.116))
    var patch_light := _city_material(Color(0.17, 0.18, 0.18))
    var crack_material := _city_material(Color(0.075, 0.08, 0.08))
    for patch_index in range(5):
        var patch := MeshInstance3D.new()
        patch.name = "SubtleAsphaltWear"
        var patch_mesh := BoxMesh.new()
        patch_mesh.size = Vector3(0.35 + float((patch_index + seed_value) % 3) * 0.22, 0.012, 0.45 + float(patch_index % 2) * 0.28)
        patch.mesh = patch_mesh
        var px := -width * 0.34 + float((patch_index * 3 + seed_value) % 7) * width * 0.095
        var pz := -length * 0.42 + float((patch_index * 5 + seed_value) % 9) * length * 0.105
        patch.position = Vector3(px, surface_y, pz)
        patch.material_override = patch_dark if patch_index % 2 == 0 else patch_light
        parent.add_child(patch)

    if length > 7.0:
        var repair_strip := MeshInstance3D.new()
        repair_strip.name = "AsphaltRepairSeam"
        var seam_mesh := BoxMesh.new()
        seam_mesh.size = Vector3(0.055, 0.014, minf(length * 0.55, 5.0))
        repair_strip.mesh = seam_mesh
        repair_strip.position = Vector3(width * 0.18, surface_y + 0.003, 0.0)
        repair_strip.material_override = crack_material
        parent.add_child(repair_strip)


func _add_stone_paving_joints(parent: Node3D, width: float, length: float) -> void:
    var joint_material := _city_material(Color(0.34, 0.33, 0.30))
    var across_count := maxi(2, int(width / 1.4))
    var along_count := maxi(2, int(length / 2.2))
    for row in range(along_count):
        var z := -length * 0.5 + float(row + 1) * length / float(along_count + 1)
        var joint := MeshInstance3D.new()
        joint.name = "StonePavingJoint"
        var joint_mesh := BoxMesh.new()
        joint_mesh.size = Vector3(width * 0.94, 0.012, 0.035)
        joint.mesh = joint_mesh
        joint.position = Vector3(0.0, 0.125, z)
        joint.material_override = joint_material
        parent.add_child(joint)
    for col in range(1, across_count):
        var x := -width * 0.5 + float(col) * width / float(across_count)
        for row in range(along_count):
            var z := -length * 0.5 + float(row + 0.5) * length / float(along_count)
            var joint := MeshInstance3D.new()
            joint.name = "StonePavingCrossJoint"
            var joint_mesh := BoxMesh.new()
            joint_mesh.size = Vector3(0.035, 0.014, length / float(along_count) * 0.88)
            joint.mesh = joint_mesh
            joint.position = Vector3(x, 0.13, z)
            joint.material_override = joint_material
            parent.add_child(joint)


func _add_city_park(center: Vector3, dimensions: Vector2, park_name: String) -> void:
    var park_root := Node3D.new()
    park_root.position = center
    add_child(park_root)

    var ground := MeshInstance3D.new()
    var ground_mesh := BoxMesh.new()
    ground_mesh.size = Vector3(dimensions.x, 0.24, dimensions.y)
    ground.mesh = ground_mesh
    ground.position.y = 0.12
    ground.material_override = _city_material(Color(0.28, 0.39, 0.28))
    park_root.add_child(ground)

    var path_material := _city_material(Color(0.58, 0.55, 0.47))
    for path_index in range(2):
        var path := MeshInstance3D.new()
        var path_mesh := BoxMesh.new()
        path_mesh.size = Vector3(1.8, 0.08, dimensions.y - 2.0)
        path.mesh = path_mesh
        path.position = Vector3((float(path_index) - 0.5) * (dimensions.x * 0.42), 0.28, 0.0)
        path.material_override = path_material
        park_root.add_child(path)

    for tree_index in range(6):
        var tree_x := -dimensions.x * 0.38 + float(tree_index % 3) * dimensions.x * 0.38
        var tree_z := -dimensions.y * 0.32 + float(tree_index / 3) * dimensions.y * 0.64
        var trunk := MeshInstance3D.new()
        var trunk_mesh := CylinderMesh.new()
        trunk_mesh.top_radius = 0.16
        trunk_mesh.bottom_radius = 0.23
        trunk_mesh.height = 2.2
        trunk.mesh = trunk_mesh
        trunk.position = Vector3(tree_x, 1.35, tree_z)
        trunk.material_override = _city_material(Color(0.34, 0.22, 0.13))
        park_root.add_child(trunk)

        var crown := MeshInstance3D.new()
        var crown_mesh := SphereMesh.new()
        crown_mesh.radial_segments = 7
        crown_mesh.rings = 5
        crown.mesh = crown_mesh
        crown.scale = Vector3(1.25, 1.5, 1.25)
        crown.position = Vector3(tree_x, 2.9, tree_z)
        crown.material_override = _city_material(Color(0.20, 0.39, 0.22))
        park_root.add_child(crown)
        _add_tree_canopy_layers(park_root, Vector3(tree_x, 2.9, tree_z), Vector3(1.25, 1.5, 1.25), tree_index)

    for bench_index in range(4):
        var bench := MeshInstance3D.new()
        var bench_mesh := BoxMesh.new()
        bench_mesh.size = Vector3(2.6, 0.34, 0.62)
        bench.mesh = bench_mesh
        bench.position = Vector3(-dimensions.x * 0.28 + float(bench_index % 2) * dimensions.x * 0.56, 0.48, -dimensions.y * 0.2 + float(bench_index / 2) * dimensions.y * 0.4)
        bench.material_override = _city_material(Color(0.39, 0.25, 0.15))
        park_root.add_child(bench)

    for lamp_index in range(4):
        var lamp := MeshInstance3D.new()
        var lamp_mesh := CylinderMesh.new()
        lamp_mesh.top_radius = 0.045
        lamp_mesh.bottom_radius = 0.08
        lamp_mesh.height = 3.2
        lamp.mesh = lamp_mesh
        lamp.position = Vector3(-dimensions.x * 0.4 + float(lamp_index % 2) * dimensions.x * 0.8, 1.6, -dimensions.y * 0.38 + float(lamp_index / 2) * dimensions.y * 0.76)
        lamp.material_override = _city_material(Color(0.2, 0.21, 0.21))
        park_root.add_child(lamp)

    var sign := Label3D.new()
    sign.text = park_name
    sign.font_size = 30
    sign.position = Vector3(0.0, 3.2, -dimensions.y * 0.5 - 1.0)
    sign.modulate = Color(0.95, 0.88, 0.66)
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    park_root.add_child(sign)


func _add_civic_building(center: Vector3, building_name: String, is_hospital: bool, facade_color: Color) -> void:
    var root := Node3D.new()
    root.position = center
    add_child(root)

    var body := MeshInstance3D.new()
    var body_mesh := BoxMesh.new()
    body_mesh.size = Vector3(18.0, 7.0, 14.0)
    body.mesh = body_mesh
    body.position.y = 3.5
    body.material_override = _city_material(facade_color)
    root.add_child(body)

    var roof := MeshInstance3D.new()
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(18.8, 0.45, 14.8)
    roof.mesh = roof_mesh
    roof.position.y = 7.2
    roof.material_override = _city_material(Color(0.35, 0.36, 0.34))
    root.add_child(roof)

    for floor_index in range(2):
        for window_index in range(4):
            var window := MeshInstance3D.new()
            var window_mesh := BoxMesh.new()
            window_mesh.size = Vector3(2.0, 1.45, 0.12)
            window.mesh = window_mesh
            window.position = Vector3(-6.0 + float(window_index) * 4.0, 2.4 + float(floor_index) * 3.0, -7.08)
            window.material_override = _city_material(Color(0.28, 0.49, 0.61))
            root.add_child(window)

    var entrance := MeshInstance3D.new()
    var entrance_mesh := BoxMesh.new()
    entrance_mesh.size = Vector3(2.3, 3.2, 0.3)
    entrance.mesh = entrance_mesh
    entrance.position = Vector3(0.0, 1.6, -7.18)
    entrance.material_override = _city_material(Color(0.24, 0.19, 0.15))
    root.add_child(entrance)

    var sign := Label3D.new()
    sign.text = building_name
    sign.font_size = 34
    sign.position = Vector3(0.0, 8.3, -7.5)
    sign.modulate = Color(1.0, 0.94, 0.78)
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    root.add_child(sign)

    if is_hospital:
        var red_cross := MeshInstance3D.new()
        var cross_mesh := BoxMesh.new()
        cross_mesh.size = Vector3(2.4, 2.4, 0.2)
        red_cross.mesh = cross_mesh
        red_cross.position = Vector3(0.0, 5.2, -7.22)
        red_cross.material_override = _city_material(Color(0.82, 0.12, 0.12))
        root.add_child(red_cross)
    else:
        var school_yard := MeshInstance3D.new()
        var yard_mesh := BoxMesh.new()
        yard_mesh.size = Vector3(14.0, 0.16, 8.0)
        school_yard.mesh = yard_mesh
        school_yard.position = Vector3(0.0, 0.08, 11.0)
        school_yard.material_override = _city_material(Color(0.48, 0.49, 0.43))
        root.add_child(school_yard)

func _add_mosque_building(center: Vector3, mosque_name: String) -> void:
    var root := Node3D.new()
    root.position = center
    add_child(root)

    var wall_material := _city_material(Color(0.82, 0.78, 0.67))
    var trim_material := _city_material(Color(0.27, 0.43, 0.37))
    var dome_material := _city_material(Color(0.18, 0.48, 0.39))
    var body := MeshInstance3D.new()
    var body_mesh := BoxMesh.new()
    body_mesh.size = Vector3(18.0, 7.0, 15.0)
    body.mesh = body_mesh
    body.position.y = 3.5
    body.material_override = wall_material
    root.add_child(body)

    var dome := MeshInstance3D.new()
    var dome_mesh := SphereMesh.new()
    dome_mesh.radial_segments = 16
    dome_mesh.rings = 8
    dome.mesh = dome_mesh
    dome.scale = Vector3(5.2, 3.0, 5.2)
    dome.position = Vector3(0.0, 8.0, 0.0)
    dome.material_override = dome_material
    root.add_child(dome)

    for side in [-1.0, 1.0]:
        var minaret := MeshInstance3D.new()
        var minaret_mesh := CylinderMesh.new()
        minaret_mesh.top_radius = 0.55
        minaret_mesh.bottom_radius = 0.85
        minaret_mesh.height = 12.0
        minaret.mesh = minaret_mesh
        minaret.position = Vector3(side * 8.0, 6.0, -6.0)
        minaret.material_override = wall_material
        root.add_child(minaret)

        var cap := MeshInstance3D.new()
        var cap_mesh := CylinderMesh.new()
        cap_mesh.top_radius = 0.0
        cap_mesh.bottom_radius = 1.0
        cap_mesh.height = 2.0
        cap.mesh = cap_mesh
        cap.position = Vector3(side * 8.0, 13.0, -6.0)
        cap.material_override = trim_material
        root.add_child(cap)

    var entrance := MeshInstance3D.new()
    var entrance_mesh := BoxMesh.new()
    entrance_mesh.size = Vector3(2.6, 3.5, 0.3)
    entrance.mesh = entrance_mesh
    entrance.position = Vector3(0.0, 1.75, -7.65)
    entrance.material_override = trim_material
    root.add_child(entrance)

    for window_x in [-5.5, 5.5]:
        var window := MeshInstance3D.new()
        var window_mesh := BoxMesh.new()
        window_mesh.size = Vector3(1.7, 2.4, 0.15)
        window.mesh = window_mesh
        window.position = Vector3(window_x, 3.8, -7.62)
        window.material_override = trim_material
        root.add_child(window)

    var sign := Label3D.new()
    sign.text = mosque_name
    sign.font_size = 32
    sign.position = Vector3(0.0, 10.5, -8.0)
    sign.modulate = Color(1.0, 0.95, 0.82)
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    root.add_child(sign)

func _add_market_shop(center: Vector3, shop_name: String, shop_color: Color) -> void:
    var shop := StaticBody3D.new()
    shop.name = "MarketShop"
    shop.position = center + Vector3(0.0, 2.5, 0.0)

    var body := MeshInstance3D.new()
    var body_mesh := BoxMesh.new()
    body_mesh.size = Vector3(10.0, 5.0, 8.0)
    body.mesh = body_mesh
    body.material_override = _city_material(shop_color)
    shop.add_child(body)
    _add_facade_surface_details(shop, Vector3(10.0, 5.0, 8.0), shop_color)

    var collision := CollisionShape3D.new()
    var collision_shape := BoxShape3D.new()
    collision_shape.size = Vector3(10.0, 5.0, 8.0)
    collision.shape = collision_shape
    shop.add_child(collision)

    var roof := MeshInstance3D.new()
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(10.6, 0.35, 8.6)
    roof.mesh = roof_mesh
    roof.position.y = 2.65
    roof.material_override = _city_material(Color(0.31, 0.29, 0.26))
    shop.add_child(roof)

    var awning := MeshInstance3D.new()
    var awning_mesh := BoxMesh.new()
    awning_mesh.size = Vector3(8.5, 0.55, 1.8)
    awning.mesh = awning_mesh
    awning.position = Vector3(0.0, -0.2, -4.7)
    awning.material_override = _city_material(Color(0.58, 0.20, 0.13))
    shop.add_child(awning)

    var door := MeshInstance3D.new()
    var door_mesh := BoxMesh.new()
    door_mesh.size = Vector3(1.7, 3.0, 0.16)
    door.mesh = door_mesh
    door.position = Vector3(0.0, -1.0, -4.08)
    door.material_override = _city_material(Color(0.22, 0.15, 0.10))
    shop.add_child(door)

    var sign := Label3D.new()
    sign.text = shop_name
    sign.font_size = 24
    sign.position = Vector3(0.0, 2.0, -4.25)
    sign.modulate = Color(1.0, 0.94, 0.78)
    shop.add_child(sign)
    add_child(shop)

func _add_service_station(center: Vector3, station_name: String, station_color: Color) -> void:
    var station := StaticBody3D.new()
    station.name = "RoadsideServiceStation"
    station.add_to_group("fuel_stations")
    station.set_meta("station_name", station_name)
    station.position = center

    var forecourt := MeshInstance3D.new()
    var forecourt_mesh := BoxMesh.new()
    forecourt_mesh.size = Vector3(24.0, 0.18, 19.0)
    forecourt.mesh = forecourt_mesh
    forecourt.position.y = 0.08
    forecourt.material_override = _city_material(Color(0.35, 0.36, 0.34))
    station.add_child(forecourt)

    var building := MeshInstance3D.new()
    var building_mesh := BoxMesh.new()
    building_mesh.size = Vector3(9.0, 5.0, 7.0)
    building.mesh = building_mesh
    building.position = Vector3(-6.0, 2.5, 5.0)
    building.material_override = _city_material(Color(0.73, 0.68, 0.57))
    station.add_child(building)

    var roof := MeshInstance3D.new()
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(10.0, 0.45, 8.0)
    roof.mesh = roof_mesh
    roof.position = Vector3(-6.0, 5.2, 5.0)
    roof.material_override = _city_material(Color(0.30, 0.31, 0.31))
    station.add_child(roof)

    var canopy := MeshInstance3D.new()
    var canopy_mesh := BoxMesh.new()
    canopy_mesh.size = Vector3(13.0, 0.55, 8.0)
    canopy.mesh = canopy_mesh
    canopy.position = Vector3(5.0, 4.3, -2.0)
    canopy.material_override = _city_material(station_color)
    station.add_child(canopy)

    for post_x in [0.0, 10.0]:
        for post_z in [-5.0, 1.0]:
            var post := MeshInstance3D.new()
            var post_mesh := BoxMesh.new()
            post_mesh.size = Vector3(0.35, 4.0, 0.35)
            post.mesh = post_mesh
            post.position = Vector3(5.0 + post_x - 5.0, 2.0, post_z)
            post.material_override = _city_material(Color(0.68, 0.68, 0.64))
            station.add_child(post)

    for pump_x in [2.0, 7.0]:
        var pump := Node3D.new()
        pump.name = "FuelPump"
        pump.position = Vector3(pump_x, 0.0, -2.0)
        station.add_child(pump)

        var pump_body := MeshInstance3D.new()
        var pump_mesh := BoxMesh.new()
        pump_mesh.size = Vector3(1.0, 1.8, 0.8)
        pump_body.mesh = pump_mesh
        pump_body.position.y = 1.0
        pump_body.material_override = _city_material(Color(0.82, 0.82, 0.77))
        pump.add_child(pump_body)

        var display := MeshInstance3D.new()
        var display_mesh := BoxMesh.new()
        display_mesh.size = Vector3(0.62, 0.38, 0.045)
        display.mesh = display_mesh
        display.position = Vector3(0.0, 1.35, -0.42)
        display.material_override = _city_material(Color(0.08, 0.16, 0.12))
        pump.add_child(display)

        var hose := MeshInstance3D.new()
        var hose_mesh := CylinderMesh.new()
        hose_mesh.top_radius = 0.035
        hose_mesh.bottom_radius = 0.035
        hose_mesh.height = 1.15
        hose.mesh = hose_mesh
        hose.position = Vector3(0.48, 0.95, 0.0)
        hose.material_override = _city_material(Color(0.035, 0.04, 0.045))
        pump.add_child(hose)

    var sign := Label3D.new()
    sign.text = station_name
    sign.font_size = 26
    sign.position = Vector3(0.0, 7.0, 8.0)
    sign.modulate = Color(1.0, 0.92, 0.72)
    station.add_child(sign)
    add_child(station)

func _build_javanrud_city() -> void:
    var asphalt := _city_material(Color(0.13, 0.14, 0.15))
    var sidewalk := _city_material(Color(0.57, 0.57, 0.53))
    var road_specs := [
        [Vector3(0.0, -0.22, 0.0), Vector3(0.0, -0.22, -210.0), 12.0],
        [Vector3(0.0, -0.22, 0.0), Vector3(0.0, -0.22, 210.0), 12.0],
        [Vector3(-180.0, -0.22, 0.0), Vector3(180.0, -0.22, 0.0), 10.0],
        [Vector3(-180.0, -0.22, -105.0), Vector3(180.0, -0.22, -105.0), 8.0],
        [Vector3(-180.0, -0.22, 105.0), Vector3(180.0, -0.22, 105.0), 8.0],
        [Vector3(-90.0, -0.22, -210.0), Vector3(-90.0, -0.22, 210.0), 8.0],
        [Vector3(90.0, -0.22, -210.0), Vector3(90.0, -0.22, 210.0), 8.0]
    ]
    var road_index := 0
    for spec in road_specs:
        var a: Vector3 = spec[0]
        var b: Vector3 = spec[1]
        var width: float = spec[2]
        var delta := b - a
        var road := MeshInstance3D.new()
        var road_mesh := BoxMesh.new()
        road_mesh.size = Vector3(width, 0.18, delta.length()) if absf(delta.z) > absf(delta.x) else Vector3(delta.length(), 0.18, width)
        road.mesh = road_mesh
        road.material_override = asphalt
        road.position = (a + b) * 0.5
        road.rotation.y = atan2(delta.x, delta.z)
        add_child(road)
        _add_asphalt_surface_detail(road, width, delta.length(), road_index)
        road_index += 1

    # Sidewalk strips on both sides of the two main town streets.
    for z in [-6.8, 6.8]:
        _add_city_strip(Vector3(0.0, -0.02, z), Vector3(0.0, -0.02, -210.0), 1.5, sidewalk)
    for x in [-5.8, 5.8]:
        _add_city_strip(Vector3(x, -0.02, 0.0), Vector3(-180.0, -0.02, 0.0), 1.4, sidewalk)

    # Additional neighborhood streets make the town grid less sparse.
    for x in [-94.5, -85.5, 85.5, 94.5]:
        _add_city_strip(Vector3(x, -0.01, -210.0), Vector3(x, -0.01, 210.0), 1.1, sidewalk)
    for z in [-109.5, -100.5, 100.5, 109.5]:
        _add_city_strip(Vector3(-180.0, -0.01, z), Vector3(180.0, -0.01, z), 1.1, sidewalk)

    # Dashed center markings and stop lines clarify the main driving lanes.
    var marking_material := _city_material(Color(0.88, 0.84, 0.68))
    for z in range(-190, 191, 24):
        _add_city_strip(Vector3(0.0, -0.105, float(z)), Vector3(0.0, -0.105, float(z) + 10.0), 0.20, marking_material)
    for x in range(-160, 161, 24):
        _add_city_strip(Vector3(float(x), -0.105, 0.0), Vector3(float(x) + 10.0, -0.105, 0.0), 0.20, marking_material)

    # Pedestrian crossings at the central and outer intersections.
    var crossing_material := _city_material(Color(0.88, 0.87, 0.80))
    for crossing_z in [-105.0, 0.0, 105.0]:
        for stripe_index in range(7):
            var stripe := MeshInstance3D.new()
            var stripe_mesh := BoxMesh.new()
            stripe_mesh.size = Vector3(0.72, 0.035, 5.0)
            stripe.mesh = stripe_mesh
            stripe.position = Vector3(-4.2 + float(stripe_index) * 1.4, -0.105, crossing_z - 10.0)
            stripe.material_override = crossing_material
            add_child(stripe)
    for crossing_x in [-90.0, 0.0, 90.0]:
        for stripe_index in range(7):
            var stripe := MeshInstance3D.new()
            var stripe_mesh := BoxMesh.new()
            stripe_mesh.size = Vector3(5.0, 0.035, 0.72)
            stripe.mesh = stripe_mesh
            stripe.position = Vector3(crossing_x - 10.0, -0.105, -4.2 + float(stripe_index) * 1.4)
            stripe.material_override = crossing_material
            add_child(stripe)

    # Small planted median islands mark the central junctions.
    for junction_z in [-105.0, 105.0]:
        var island := MeshInstance3D.new()
        var island_mesh := BoxMesh.new()
        island_mesh.size = Vector3(2.2, 0.22, 8.0)
        island.mesh = island_mesh
        island.position = Vector3(0.0, 0.03, junction_z + 15.0)
        island.material_override = _city_material(Color(0.31, 0.43, 0.28))
        add_child(island)

    # Repeated street lamps along the two main avenues.
    for lamp_z in range(-180, 181, 60):
        for lamp_x in [-8.0, 8.0]:
            var lamp_pole := MeshInstance3D.new()
            var pole_mesh := CylinderMesh.new()
            pole_mesh.top_radius = 0.07
            pole_mesh.bottom_radius = 0.12
            pole_mesh.height = 5.8
            lamp_pole.mesh = pole_mesh
            lamp_pole.position = Vector3(lamp_x, 2.9, float(lamp_z))
            lamp_pole.material_override = _city_material(Color(0.22, 0.23, 0.23))
            add_child(lamp_pole)
            var lamp_globe := MeshInstance3D.new()
            var globe_mesh := SphereMesh.new()
            globe_mesh.radial_segments = 6
            globe_mesh.rings = 4
            lamp_globe.mesh = globe_mesh
            lamp_globe.scale = Vector3(0.28, 0.22, 0.28)
            lamp_globe.position = Vector3(lamp_x, 5.85, float(lamp_z))
            lamp_globe.material_override = _city_material(Color(0.95, 0.84, 0.61))
            add_child(lamp_globe)

    # A larger central town square with a paved center and planted corners.
    var town_square := MeshInstance3D.new()
    var town_square_mesh := BoxMesh.new()
    town_square_mesh.size = Vector3(30.0, 0.22, 24.0)
    town_square.mesh = town_square_mesh
    town_square.position = Vector3(35.0, 0.05, 18.0)
    town_square.material_override = _city_material(Color(0.55, 0.54, 0.48))
    add_child(town_square)
    for garden_offset in [Vector3(-11.0, 0.22, -8.0), Vector3(11.0, 0.22, -8.0), Vector3(-11.0, 0.22, 8.0), Vector3(11.0, 0.22, 8.0)]:
        var garden := MeshInstance3D.new()
        var garden_mesh := BoxMesh.new()
        garden_mesh.size = Vector3(5.0, 0.22, 4.0)
        garden.mesh = garden_mesh
        garden.position = Vector3(35.0, 0.0, 18.0) + garden_offset
        garden.material_override = _city_material(Color(0.25, 0.42, 0.24))
        add_child(garden)

    var facade_colors := [
        Color(0.72, 0.65, 0.53), Color(0.79, 0.74, 0.64),
        Color(0.61, 0.66, 0.65), Color(0.76, 0.70, 0.59),
        Color(0.68, 0.62, 0.56)
    ]
    var building_index := 0
    for z in [-155.0, -52.0, 52.0, 155.0]:
        for x in [-112.0, -62.0, 62.0, 112.0]:
            var is_shop := building_index % 3 == 0
            var height := 8.0 + float(building_index % 3) * 2.0
            _make_javanrud_building(
                Vector3(x, 0.0, z),
                Vector3(27.0, height, 25.0),
                facade_colors[building_index % facade_colors.size()],
                is_shop,
                building_index
            )
            building_index += 1

    var alley_surface := _city_material(Color(0.20, 0.21, 0.20))
    _add_realistic_city_alley(Vector3(-62.0, 0.0, -35.0), Vector3(-35.0, 0.0, -78.0), 4.2, alley_surface)
    _add_realistic_city_alley(Vector3(48.0, 0.0, -22.0), Vector3(78.0, 0.0, -60.0), 3.8, alley_surface)
    _add_realistic_city_alley(Vector3(-25.0, 0.0, 65.0), Vector3(18.0, 0.0, 92.0), 4.0, alley_surface)
    _add_city_park(Vector3(38.0, 0.0, 35.0), Vector2(30.0, 22.0), "پارک جوانرود")
    # A small central public square and a readable town sign.
    _add_city_strip(Vector3(0.0, 0.02, 48.0), Vector3(0.0, 0.02, 8.0), 24.0, _city_material(Color(0.48, 0.50, 0.45)))
    _add_market_shop(Vector3(-150.0, 0.0, -35.0), "سوپرمارکت", Color(0.78, 0.68, 0.52))
    _add_market_shop(Vector3(-150.0, 0.0, -55.0), "میوه‌فروشی", Color(0.70, 0.73, 0.53))
    _add_market_shop(Vector3(-150.0, 0.0, -75.0), "نانوایی", Color(0.78, 0.64, 0.45))
    _add_market_shop(Vector3(-150.0, 0.0, -95.0), "ابزارفروشی", Color(0.63, 0.68, 0.70))

    _add_service_station(Vector3(145.0, 0.0, -30.0), "جایگاه خدمات جاده‌ای", Color(0.70, 0.16, 0.12))

    var sign := Label3D.new()
    sign.text = "جوانرود"
    sign.font_size = 64
    sign.position = Vector3(0.0, 5.5, -18.0)
    sign.modulate = Color(1.0, 0.88, 0.48)
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(sign)


func _add_facade_surface_details(parent: Node3D, dimensions: Vector3, facade_color: Color, detail_seed: int = 0) -> void:
    # Lightweight geometry accents add readable plaster, stone courses and facade framing.
    var light_material := _city_material(facade_color.lightened(0.13))
    var dark_material := _city_material(facade_color.darkened(0.16))
    var front_z := -dimensions.z * 0.5 - 0.105
    var belt := MeshInstance3D.new()
    belt.name = "FacadeUpperStoneCourse"
    var belt_mesh := BoxMesh.new()
    belt_mesh.size = Vector3(dimensions.x + 0.16, 0.12, 0.18)
    belt.mesh = belt_mesh
    belt.position = Vector3(0.0, minf(dimensions.y * 0.22, 1.15), front_z)
    belt.material_override = light_material
    parent.add_child(belt)

    for side in [-1.0, 1.0]:
        var pilaster := MeshInstance3D.new()
        pilaster.name = "FacadeCornerTrim"
        var pilaster_mesh := BoxMesh.new()
        pilaster_mesh.size = Vector3(0.16, maxf(1.0, dimensions.y * 0.82), 0.18)
        pilaster.mesh = pilaster_mesh
        pilaster.position = Vector3(side * (dimensions.x * 0.5 - 0.12), 0.0, front_z)
        pilaster.material_override = light_material
        parent.add_child(pilaster)

    var lower_course := MeshInstance3D.new()
    lower_course.name = "FacadeLowerStoneBand"
    var lower_mesh := BoxMesh.new()
    lower_mesh.size = Vector3(dimensions.x + 0.12, 0.20, 0.20)
    lower_course.mesh = lower_mesh
    lower_course.position = Vector3(0.0, -dimensions.y * 0.5 + 0.28, front_z)
    lower_course.material_override = dark_material
    parent.add_child(lower_course)

    for block_index in range(3):
        var block := MeshInstance3D.new()
        block.name = "FacadeStoneBlock"
        var block_mesh := BoxMesh.new()
        block_mesh.size = Vector3(maxf(0.35, dimensions.x * 0.13), 0.24, 0.13)
        block.mesh = block_mesh
        block.position = Vector3(
            -dimensions.x * 0.30 + float(block_index) * dimensions.x * 0.30,
            -dimensions.y * 0.5 + 0.62 + float((block_index + detail_seed) % 2) * 0.10,
            front_z - 0.045
        )
        block.material_override = light_material if block_index % 2 == 0 else dark_material
        parent.add_child(block)

    # Window frames, sills and lintels give town facades stronger depth.
    var frame_material := _city_material(Color(0.22, 0.24, 0.24))
    var sill_material := _city_material(facade_color.lightened(0.22))
    for window_index in range(2):
        var wx := -dimensions.x * 0.22 + float(window_index) * dimensions.x * 0.44
        var wy := minf(dimensions.y * 0.18, 1.0)
        var frame := MeshInstance3D.new()
        frame.name = "FacadeWindowFrame"
        var frame_mesh := BoxMesh.new()
        frame_mesh.size = Vector3(3.2, 2.45, 0.12)
        frame.mesh = frame_mesh
        frame.position = Vector3(wx, wy, front_z - 0.06)
        frame.material_override = frame_material
        parent.add_child(frame)
        var sill := MeshInstance3D.new()
        sill.name = "FacadeWindowSill"
        var sill_mesh := BoxMesh.new()
        sill_mesh.size = Vector3(3.55, 0.16, 0.30)
        sill.mesh = sill_mesh
        sill.position = Vector3(wx, wy - 1.28, front_z - 0.10)
        sill.material_override = sill_material
        parent.add_child(sill)


func _city_material(color: Color) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = 0.94
    material.metallic = 0.02
    material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    return material

func _add_city_strip(center_a: Vector3, center_b: Vector3, width: float, material: Material) -> void:
    var delta := center_b - center_a
    var strip := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = Vector3(width, 0.16, delta.length()) if absf(delta.z) > absf(delta.x) else Vector3(delta.length(), 0.16, width)
    strip.mesh = mesh
    strip.material_override = material
    strip.position = (center_a + center_b) * 0.5
    strip.rotation.y = atan2(delta.x, delta.z)
    add_child(strip)

func _make_javanrud_building(center: Vector3, dimensions: Vector3, facade: Color, is_shop: bool, index: int) -> void:
    var building := StaticBody3D.new()
    building.name = "JavanrudShop" if is_shop else "JavanrudHouse"
    building.position = center + Vector3(0.0, dimensions.y * 0.5, 0.0)
    var body_mesh := BoxMesh.new()
    body_mesh.size = dimensions
    var body := MeshInstance3D.new()
    body.mesh = body_mesh
    var wall_material := _city_material(facade)
    body.material_override = wall_material
    building.add_child(body)
    _add_facade_surface_details(building, dimensions, facade, index)

    var collision := CollisionShape3D.new()
    var collision_box := BoxShape3D.new()
    collision_box.size = dimensions
    collision.shape = collision_box
    building.add_child(collision)

    var roof := MeshInstance3D.new()
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(dimensions.x + 1.0, 0.7, dimensions.z + 1.0)
    roof.mesh = roof_mesh
    roof.position = Vector3(0.0, dimensions.y * 0.5 + 0.35, 0.0)
    roof.material_override = _city_material(Color(0.34, 0.29, 0.25))
    building.add_child(roof)

    # Roof parapet and corner caps create a more finished town-house silhouette.
    var parapet_material := _city_material(Color(0.68, 0.64, 0.56))
    for side: float in [-1.0, 1.0]:
        var parapet := MeshInstance3D.new()
        parapet.name = "RoofParapet"
        var parapet_mesh := BoxMesh.new()
        parapet_mesh.size = Vector3(dimensions.x + 0.4, 0.48, 0.22)
        parapet.mesh = parapet_mesh
        parapet.position = Vector3(0.0, dimensions.y * 0.5 + 0.78, side * (dimensions.z * 0.5 + 0.35))
        parapet.material_override = parapet_material
        building.add_child(parapet)

    var window_material := _city_material(Color(0.13, 0.29, 0.38))
    for side in [-1.0, 1.0]:
        var window := MeshInstance3D.new()
        var window_mesh := BoxMesh.new()
        window_mesh.size = Vector3(4.0, 2.0, 0.18)
        window.mesh = window_mesh
        window.position = Vector3(side * 6.0, 0.8, -dimensions.z * 0.5 - 0.12)
        window.material_override = window_material
        building.add_child(window)
        # Window mullions and a projecting stone sill.
        var mullion := MeshInstance3D.new()
        var mullion_mesh := BoxMesh.new()
        mullion_mesh.size = Vector3(0.10, 2.0, 0.10)
        mullion.mesh = mullion_mesh
        mullion.position = window.position + Vector3(0.0, 0.0, -0.12)
        mullion.material_override = parapet_material
        building.add_child(mullion)
        var window_sill := MeshInstance3D.new()
        var sill_mesh := BoxMesh.new()
        sill_mesh.size = Vector3(4.35, 0.16, 0.38)
        window_sill.mesh = sill_mesh
        window_sill.position = window.position + Vector3(0.0, -1.08, -0.10)
        window_sill.material_override = parapet_material
        building.add_child(window_sill)

    var door := MeshInstance3D.new()
    var door_mesh := BoxMesh.new()
    door_mesh.size = Vector3(2.2, 3.8, 0.2)
    door.mesh = door_mesh
    door.position = Vector3(0.0, -dimensions.y * 0.5 + 1.9, -dimensions.z * 0.5 - 0.14)
    door.material_override = _city_material(Color(0.25, 0.17, 0.11))
    building.add_child(door)
    var door_handle := MeshInstance3D.new()
    var handle_mesh := SphereMesh.new()
    handle_mesh.radius = 0.075
    door_handle.mesh = handle_mesh
    door_handle.position = Vector3(0.72, -dimensions.y * 0.5 + 1.9, -dimensions.z * 0.5 - 0.28)
    door_handle.material_override = _city_material(Color(0.78, 0.70, 0.45))
    building.add_child(door_handle)

    if is_shop:
        var awning := MeshInstance3D.new()
        var awning_mesh := BoxMesh.new()
        awning_mesh.size = Vector3(dimensions.x * 0.72, 0.8, 2.0)
        awning.mesh = awning_mesh
        awning.position = Vector3(0.0, -dimensions.y * 0.5 + 3.8, -dimensions.z * 0.5 - 1.0)
        awning.material_override = _city_material(Color(0.62, 0.20, 0.12))
        building.add_child(awning)
        var shop_label := Label3D.new()
        shop_label.text = ["فروشگاه", "سوپرمارکت", "خدمات", "بازارچه"][index % 4]
        shop_label.font_size = 24
        shop_label.position = Vector3(0.0, -dimensions.y * 0.5 + 5.4, -dimensions.z * 0.5 - 1.2)
        shop_label.modulate = Color(1.0, 0.94, 0.78)
        building.add_child(shop_label)

    add_child(building)


# First-pass stylized Paveh district, arranged on a steep mountain slope.
func _build_paveh_city() -> void:
    var street_material := _city_material(Color(0.14, 0.15, 0.16))
    var terrace_material := _city_material(Color(0.55, 0.55, 0.50))
    var wall_colors := [
        Color(0.77, 0.70, 0.58), Color(0.70, 0.68, 0.59),
        Color(0.82, 0.76, 0.65), Color(0.62, 0.66, 0.62)
    ]

    # Main winding road and two connecting slope roads near Paveh's map marker.
    _add_paveh_road(Vector3(-180.0, 0.0, -260.0), Vector3(-265.0, 1.0, -315.0), 10.0, street_material)
    _add_paveh_road(Vector3(-265.0, 1.0, -315.0), Vector3(-335.0, 3.0, -385.0), 9.0, street_material)
    _add_paveh_road(Vector3(-265.0, 1.0, -315.0), Vector3(-150.0, 5.0, -370.0), 8.0, street_material)
    _add_paveh_road(Vector3(-335.0, 3.0, -385.0), Vector3(-405.0, 6.0, -330.0), 7.0, street_material)
    _add_paveh_road(Vector3(-150.0, 5.0, -370.0), Vector3(-85.0, 8.0, -300.0), 7.0, street_material)

    # Stepped terraces make the hillside settlement read as a mountain town.
    var terrace_points := [
        Vector3(-300.0, 0.5, -290.0), Vector3(-235.0, 3.0, -345.0),
        Vector3(-175.0, 6.0, -405.0), Vector3(-365.0, 4.0, -365.0),
        Vector3(-115.0, 9.0, -330.0)
    ]
    for i in range(terrace_points.size()):
        var terrace := MeshInstance3D.new()
        var terrace_mesh := BoxMesh.new()
        terrace_mesh.size = Vector3(44.0, 0.8, 30.0)
        terrace.mesh = terrace_mesh
        terrace.position = terrace_points[i] + Vector3(0.0, -0.5, 0.0)
        terrace.material_override = terrace_material
        add_child(terrace)

    # Compact houses placed in rows at increasing elevations.
    var building_index := 0
    for row in range(3):
        for col in range(4):
            var x := -365.0 + float(col) * 55.0 + float(row) * 18.0
            var z := -300.0 - float(row) * 55.0
            var y := float(row) * 3.0 + float(col % 2) * 1.0
            var dimensions := Vector3(23.0, 7.0 + float((row + col) % 2) * 2.0, 19.0)
            _make_paveh_house(
                Vector3(x, y, z),
                dimensions,
                wall_colors[building_index % wall_colors.size()],
                building_index % 4 == 0,
                building_index
            )
            building_index += 1

    # Additional narrow streets follow the hillside contours.
    _add_paveh_road(Vector3(-390.0, 5.0, -350.0), Vector3(-300.0, 7.0, -420.0), 5.5, street_material)
    _add_paveh_road(Vector3(-300.0, 7.0, -420.0), Vector3(-205.0, 9.0, -455.0), 5.5, street_material)
    _add_paveh_road(Vector3(-205.0, 9.0, -455.0), Vector3(-120.0, 11.0, -410.0), 5.5, street_material)
    _add_paveh_road(Vector3(-355.0, 3.5, -280.0), Vector3(-250.0, 5.0, -250.0), 5.0, street_material)

    # Stone retaining walls support the stepped streets and upper terraces.
    for wall_index in range(5):
        var retaining_wall := MeshInstance3D.new()
        var retaining_mesh := BoxMesh.new()
        retaining_mesh.size = Vector3(48.0, 2.2, 1.0)
        retaining_wall.mesh = retaining_mesh
        retaining_wall.position = Vector3(
            -345.0 + float(wall_index) * 55.0,
            1.0 + float(wall_index) * 2.2,
            -325.0 - float(wall_index) * 27.0
        )
        retaining_wall.rotation.y = -0.55
        retaining_wall.material_override = _city_material(Color(0.43, 0.41, 0.36))
        add_child(retaining_wall)

    # Stairways connect the different house terraces on the steep slope.
    for stair_index in range(4):
        for step_index in range(9):
            var hillside_step := MeshInstance3D.new()
            var step_mesh := BoxMesh.new()
            step_mesh.size = Vector3(3.0, 0.22, 1.1)
            hillside_step.mesh = step_mesh
            hillside_step.position = Vector3(
                -350.0 + float(stair_index) * 48.0,
                1.0 + float(step_index) * 0.34 + float(stair_index) * 1.4,
                -270.0 - float(step_index) * 3.0 - float(stair_index) * 36.0
            )
            hillside_step.material_override = terrace_material
            add_child(hillside_step)

    # Small roadside sidewalks and stone edge barriers on exposed bends.
    for path_index in range(5):
        var path := MeshInstance3D.new()
        var path_mesh := BoxMesh.new()
        path_mesh.size = Vector3(1.15, 0.14, 34.0)
        path.mesh = path_mesh
        path.position = Vector3(-390.0 + float(path_index) * 62.0, 0.18 + float(path_index), -340.0 - float(path_index) * 24.0)
        path.rotation.y = -0.55
        path.material_override = terrace_material
        add_child(path)

    # A compact mountain-town square with planted edges and benches.
    var paveh_square := MeshInstance3D.new()
    var square_mesh := BoxMesh.new()
    square_mesh.size = Vector3(24.0, 0.25, 19.0)
    paveh_square.mesh = square_mesh
    paveh_square.position = Vector3(-245.0, 6.1, -385.0)
    paveh_square.material_override = _city_material(Color(0.55, 0.53, 0.47))
    add_child(paveh_square)

    for garden_side in [-1.0, 1.0]:
        var square_garden := MeshInstance3D.new()
        var garden_mesh := BoxMesh.new()
        garden_mesh.size = Vector3(3.2, 0.22, 14.0)
        square_garden.mesh = garden_mesh
        square_garden.position = Vector3(-245.0 + garden_side * 9.0, 6.34, -385.0)
        square_garden.material_override = _city_material(Color(0.24, 0.42, 0.25))
        add_child(square_garden)

        var square_bench := MeshInstance3D.new()
        var bench_mesh := BoxMesh.new()
        bench_mesh.size = Vector3(4.0, 0.35, 0.65)
        square_bench.mesh = bench_mesh
        square_bench.position = Vector3(-245.0 + garden_side * 4.0, 6.7, -378.0)
        square_bench.material_override = _city_material(Color(0.39, 0.24, 0.14))
        add_child(square_bench)

    # Warm street lamps are placed along the main hillside route.
    for lamp_index in range(6):
        var lamp_position := Vector3(-390.0 + float(lamp_index) * 45.0, 0.0, -335.0 - float(lamp_index) * 23.0)
        var lamp_pole := MeshInstance3D.new()
        var pole_mesh := CylinderMesh.new()
        pole_mesh.top_radius = 0.06
        pole_mesh.bottom_radius = 0.11
        pole_mesh.height = 5.0
        lamp_pole.mesh = pole_mesh
        lamp_pole.position = lamp_position + Vector3(0.0, 2.5, 0.0)
        lamp_pole.material_override = _city_material(Color(0.22, 0.23, 0.23))
        add_child(lamp_pole)

        var lamp_head := MeshInstance3D.new()
        var head_mesh := SphereMesh.new()
        head_mesh.radial_segments = 6
        head_mesh.rings = 4
        lamp_head.mesh = head_mesh
        lamp_head.scale = Vector3(0.28, 0.22, 0.28)
        lamp_head.position = lamp_position + Vector3(0.0, 5.1, 0.0)
        lamp_head.material_override = _city_material(Color(0.95, 0.84, 0.61))
        add_child(lamp_head)

    _add_realistic_city_alley(Vector3(-375.0, 3.0, -300.0), Vector3(-340.0, 4.0, -350.0), 3.8, street_material)
    _add_realistic_city_alley(Vector3(-230.0, 6.0, -365.0), Vector3(-190.0, 7.0, -410.0), 3.6, street_material)
    _add_realistic_city_alley(Vector3(-135.0, 9.0, -345.0), Vector3(-100.0, 10.0, -385.0), 3.6, street_material)
    _add_city_park(Vector3(-210.0, 6.0, -385.0), Vector2(22.0, 18.0), "پارک پاوه")
    _add_market_shop(Vector3(-430.0, 8.0, -275.0), "سوپرمارکت", Color(0.78, 0.68, 0.52))
    _add_market_shop(Vector3(-430.0, 8.0, -295.0), "میوه‌فروشی", Color(0.70, 0.73, 0.53))
    _add_market_shop(Vector3(-430.0, 8.0, -315.0), "نانوایی", Color(0.78, 0.64, 0.45))
    _add_market_shop(Vector3(-430.0, 8.0, -335.0), "صنایع‌دستی", Color(0.63, 0.68, 0.70))

    _add_service_station(Vector3(-80.0, 8.0, -355.0), "جایگاه خدمات کوهستان", Color(0.18, 0.36, 0.62))

    var town_label := Label3D.new()
    town_label.text = "پاوه"
    town_label.font_size = 68
    town_label.position = Vector3(-265.0, 16.0, -270.0)
    town_label.modulate = Color(1.0, 0.88, 0.48)
    town_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(town_label)


func _add_paveh_road(start: Vector3, finish: Vector3, width: float, material: Material) -> void:
    var delta := finish - start
    var road := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = Vector3(width, 0.22, delta.length())
    road.mesh = mesh
    road.material_override = material
    road.position = (start + finish) * 0.5 + Vector3(0.0, -0.2, 0.0)
    _add_stone_paving_joints(road, width, delta.length())
    road.rotation.y = atan2(delta.x, delta.z)
    add_child(road)

    var body := StaticBody3D.new()
    body.position = road.position
    body.rotation = road.rotation
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = mesh.size
    collision.shape = shape
    body.add_child(collision)
    add_child(body)

func _make_paveh_house(center: Vector3, dimensions: Vector3, facade: Color, shop: bool, index: int) -> void:
    var building := StaticBody3D.new()
    building.name = "PavehShop" if shop else "PavehHouse"
    building.position = center + Vector3(0.0, dimensions.y * 0.5, 0.0)

    var body := MeshInstance3D.new()
    var body_mesh := BoxMesh.new()
    body_mesh.size = dimensions
    body.mesh = body_mesh
    body.material_override = _city_material(facade)
    building.add_child(body)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = dimensions
    collision.shape = shape
    building.add_child(collision)

    # Flat roof and stone-colored retaining wall details.
    var roof := MeshInstance3D.new()
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(dimensions.x + 0.8, 0.55, dimensions.z + 0.8)
    roof.mesh = roof_mesh
    roof.position = Vector3(0.0, dimensions.y * 0.5 + 0.28, 0.0)
    roof.material_override = _city_material(Color(0.38, 0.36, 0.32))
    building.add_child(roof)

    var window_material := _city_material(Color(0.12, 0.25, 0.34))
    for side in [-1.0, 1.0]:
        var window := MeshInstance3D.new()
        var window_mesh := BoxMesh.new()
        window_mesh.size = Vector3(3.2, 1.8, 0.16)
        window.mesh = window_mesh
        window.position = Vector3(side * 5.5, 0.8, -dimensions.z * 0.5 - 0.1)
        window.material_override = window_material
        building.add_child(window)

    if shop:
        var awning := MeshInstance3D.new()
        var awning_mesh := BoxMesh.new()
        awning_mesh.size = Vector3(dimensions.x * 0.7, 0.65, 1.7)
        awning.mesh = awning_mesh
        awning.position = Vector3(0.0, -dimensions.y * 0.5 + 3.2, -dimensions.z * 0.5 - 0.9)
        awning.material_override = _city_material(Color(0.56, 0.22, 0.15))
        building.add_child(awning)
        var label := Label3D.new()
        label.text = ["بازار پاوه", "فروشگاه", "سوغات", "خدمات"][index % 4]
        label.font_size = 22
        label.position = Vector3(0.0, -dimensions.y * 0.5 + 4.7, -dimensions.z * 0.5 - 1.0)
        label.modulate = Color(1.0, 0.94, 0.78)
        building.add_child(label)

    add_child(building)


# First-pass stylized Ravansar town: broader streets and a flatter town layout.
func _build_ravansar_city() -> void:
    var road_material := _city_material(Color(0.14, 0.15, 0.16))
    var sidewalk_material := _city_material(Color(0.61, 0.60, 0.55))
    var block_colors := [
        Color(0.82, 0.77, 0.66), Color(0.72, 0.70, 0.63),
        Color(0.76, 0.68, 0.58), Color(0.68, 0.72, 0.68)
    ]

    # Main avenues and a simple rectangular street grid around Ravansar's map marker.
    _add_ravansar_road(Vector3(260.0, -0.18, 260.0), Vector3(260.0, -0.18, 70.0), 12.0, road_material)
    _add_ravansar_road(Vector3(260.0, -0.18, 260.0), Vector3(260.0, -0.18, 450.0), 12.0, road_material)
    _add_ravansar_road(Vector3(70.0, -0.18, 260.0), Vector3(450.0, -0.18, 260.0), 11.0, road_material)
    for z in [145.0, 375.0]:
        _add_ravansar_road(Vector3(105.0, -0.18, z), Vector3(415.0, -0.18, z), 8.0, road_material)
    for x in [145.0, 375.0]:
        _add_ravansar_road(Vector3(x, -0.18, 95.0), Vector3(x, -0.18, 425.0), 8.0, road_material)

    # Sidewalks alongside the two main avenues.
    for x in [252.5, 267.5]:
        _add_city_strip(Vector3(x, 0.0, 70.0), Vector3(x, 0.0, 450.0), 1.6, sidewalk_material)
    for z in [252.5, 267.5]:
        _add_city_strip(Vector3(70.0, 0.0, z), Vector3(450.0, 0.0, z), 1.6, sidewalk_material)

    # A central landscaped square with paths and low decorative trees.
    var square := MeshInstance3D.new()
    var square_mesh := BoxMesh.new()
    square_mesh.size = Vector3(54.0, 0.35, 54.0)
    square.mesh = square_mesh
    square.position = Vector3(315.0, 0.0, 315.0)
    square.material_override = _city_material(Color(0.36, 0.43, 0.31))
    add_child(square)
    for offset in [Vector2(-19, -19), Vector2(19, -19), Vector2(-19, 19), Vector2(19, 19)]:
        var tree := MeshInstance3D.new()
        var tree_mesh := SphereMesh.new()
        tree_mesh.radial_segments = 8
        tree_mesh.rings = 4
        tree.mesh = tree_mesh
        tree.scale = Vector3(2.2, 2.8, 2.2)
        tree.position = Vector3(315.0 + offset.x, 3.2, 315.0 + offset.y)
        tree.material_override = _city_material(Color(0.18, 0.36, 0.20))
        add_child(tree)

    var index := 0
    for z in [105.0, 190.0, 355.0, 415.0]:
        for x in [105.0, 190.0, 355.0, 415.0]:
            if absf(x - 315.0) < 35.0 and absf(z - 315.0) < 35.0:
                continue
            var shop := index % 4 == 0
            _make_ravansar_building(
                Vector3(x, 0.0, z),
                Vector3(27.0, 8.0 + float(index % 3) * 2.0, 23.0),
                block_colors[index % block_colors.size()],
                shop,
                index
            )
            index += 1

    # Additional connected streets and neighborhood access lanes.
    _add_ravansar_road(Vector3(185.0, 0.0, -250.0), Vector3(265.0, 0.2, -305.0), 7.0, road_material)
    _add_ravansar_road(Vector3(265.0, 0.2, -305.0), Vector3(345.0, 0.4, -265.0), 7.0, road_material)
    _add_ravansar_road(Vector3(225.0, 0.0, -190.0), Vector3(300.0, 0.1, -155.0), 6.0, road_material)
    _add_ravansar_road(Vector3(300.0, 0.1, -155.0), Vector3(370.0, 0.2, -205.0), 6.0, road_material)

    # Sidewalk strips and curb stones along the new neighborhood roads.
    for sidewalk_index in range(6):
        var sidewalk := MeshInstance3D.new()
        var sidewalk_mesh := BoxMesh.new()
        sidewalk_mesh.size = Vector3(2.2, 0.18, 27.0)
        sidewalk.mesh = sidewalk_mesh
        sidewalk.position = Vector3(205.0 + float(sidewalk_index) * 28.0, 0.16, -275.0 - float(sidewalk_index) * 5.0)
        sidewalk.rotation.y = -0.55
        sidewalk.material_override = sidewalk_material
        add_child(sidewalk)

    # Small planted median and pedestrian crossing near the town center.
    var median := MeshInstance3D.new()
    var median_mesh := BoxMesh.new()
    median_mesh.size = Vector3(4.0, 0.3, 22.0)
    median.mesh = median_mesh
    median.position = Vector3(265.0, 0.22, -305.0)
    median.material_override = _city_material(Color(0.25, 0.43, 0.24))
    add_child(median)

    for stripe_index in range(7):
        var crossing_stripe := MeshInstance3D.new()
        var stripe_mesh := BoxMesh.new()
        stripe_mesh.size = Vector3(1.0, 0.06, 7.0)
        crossing_stripe.mesh = stripe_mesh
        crossing_stripe.position = Vector3(245.0 + float(stripe_index) * 2.0, 0.24, -298.0)
        crossing_stripe.material_override = _city_material(Color(0.88, 0.87, 0.80))
        add_child(crossing_stripe)

    # A town park with paths, planted beds and seating.
    var park_base := MeshInstance3D.new()
    var park_mesh := BoxMesh.new()
    park_mesh.size = Vector3(30.0, 0.24, 23.0)
    park_base.mesh = park_mesh
    park_base.position = Vector3(320.0, 0.18, -345.0)
    park_base.material_override = _city_material(Color(0.31, 0.39, 0.29))
    add_child(park_base)

    for park_index in range(4):
        var planted_bed := MeshInstance3D.new()
        var bed_mesh := BoxMesh.new()
        bed_mesh.size = Vector3(5.0, 0.28, 4.0)
        planted_bed.mesh = bed_mesh
        planted_bed.position = Vector3(310.0 + float(park_index % 2) * 13.0, 0.38, -352.0 + float(park_index / 2) * 12.0)
        planted_bed.material_override = _city_material(Color(0.22, 0.45, 0.25))
        add_child(planted_bed)

    for bench_index in range(3):
        var park_bench := MeshInstance3D.new()
        var bench_mesh := BoxMesh.new()
        bench_mesh.size = Vector3(3.8, 0.38, 0.65)
        park_bench.mesh = bench_mesh
        park_bench.position = Vector3(308.0 + float(bench_index) * 9.0, 0.48, -333.0)
        park_bench.material_override = _city_material(Color(0.38, 0.24, 0.14))
        add_child(park_bench)

    # Street lighting around the central commercial streets.
    for lamp_index in range(5):
        var lamp_base := Vector3(205.0 + float(lamp_index) * 38.0, 0.0, -260.0 - float(lamp_index) * 8.0)
        var lamp := MeshInstance3D.new()
        var lamp_mesh := CylinderMesh.new()
        lamp_mesh.top_radius = 0.06
        lamp_mesh.bottom_radius = 0.10
        lamp_mesh.height = 4.5
        lamp.mesh = lamp_mesh
        lamp.position = lamp_base + Vector3(0.0, 2.25, 0.0)
        lamp.material_override = _city_material(Color(0.22, 0.23, 0.23))
        add_child(lamp)

        var lamp_globe := MeshInstance3D.new()
        var globe_mesh := SphereMesh.new()
        globe_mesh.radial_segments = 6
        globe_mesh.rings = 4
        lamp_globe.mesh = globe_mesh
        lamp_globe.scale = Vector3(0.24, 0.2, 0.24)
        lamp_globe.position = lamp_base + Vector3(0.0, 4.6, 0.0)
        lamp_globe.material_override = _city_material(Color(0.96, 0.86, 0.65))
        add_child(lamp_globe)

    _add_realistic_city_alley(Vector3(210.0, 0.0, -220.0), Vector3(245.0, 0.0, -260.0), 4.0, road_material)
    _add_realistic_city_alley(Vector3(315.0, 0.0, -180.0), Vector3(350.0, 0.0, -220.0), 3.8, road_material)
    _add_realistic_city_alley(Vector3(270.0, 0.0, -330.0), Vector3(300.0, 0.0, -360.0), 3.8, road_material)
    _add_city_park(Vector3(320.0, 0.0, -345.0), Vector2(30.0, 23.0), "پارک روانسر")
    _add_market_shop(Vector3(445.0, 0.0, 290.0), "سوپرمارکت", Color(0.78, 0.68, 0.52))
    _add_market_shop(Vector3(445.0, 0.0, 310.0), "میوه‌فروشی", Color(0.70, 0.73, 0.53))
    _add_market_shop(Vector3(445.0, 0.0, 330.0), "نانوایی", Color(0.78, 0.64, 0.45))
    _add_market_shop(Vector3(445.0, 0.0, 350.0), "ابزارفروشی", Color(0.63, 0.68, 0.70))

    _add_service_station(Vector3(430.0, 0.0, 230.0), "خدمات بین‌راهی", Color(0.18, 0.43, 0.28))

    var town_label := Label3D.new()
    town_label.text = "روانسر"
    town_label.font_size = 68
    town_label.position = Vector3(260.0, 11.0, 230.0)
    town_label.modulate = Color(1.0, 0.88, 0.48)
    town_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(town_label)


func _add_ravansar_road(start: Vector3, finish: Vector3, width: float, material: Material) -> void:
    var delta := finish - start
    var road := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = Vector3(width, 0.2, delta.length()) if absf(delta.z) > absf(delta.x) else Vector3(delta.length(), 0.2, width)
    road.mesh = mesh
    road.material_override = material
    road.position = (start + finish) * 0.5
    road.rotation.y = atan2(delta.x, delta.z)
    add_child(road)
    _add_asphalt_surface_detail(road, width, delta.length(), int(round(start.x + start.z)))

    var body := StaticBody3D.new()
    body.position = road.position
    body.rotation = road.rotation
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = mesh.size
    collision.shape = shape
    body.add_child(collision)
    add_child(body)

func _make_ravansar_building(center: Vector3, dimensions: Vector3, facade: Color, shop: bool, index: int) -> void:
    var building := StaticBody3D.new()
    building.name = "RavansarShop" if shop else "RavansarHouse"
    building.position = center + Vector3(0.0, dimensions.y * 0.5, 0.0)

    var body := MeshInstance3D.new()
    var body_mesh := BoxMesh.new()
    body_mesh.size = dimensions
    body.mesh = body_mesh
    body.material_override = _city_material(facade)
    building.add_child(body)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = dimensions
    collision.shape = shape
    building.add_child(collision)

    var roof := MeshInstance3D.new()
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(dimensions.x + 0.8, 0.6, dimensions.z + 0.8)
    roof.mesh = roof_mesh
    roof.position = Vector3(0.0, dimensions.y * 0.5 + 0.3, 0.0)
    roof.material_override = _city_material(Color(0.38, 0.35, 0.31))
    building.add_child(roof)

    var glass_material := _city_material(Color(0.13, 0.28, 0.37))
    for side in [-1.0, 1.0]:
        var window := MeshInstance3D.new()
        var window_mesh := BoxMesh.new()
        window_mesh.size = Vector3(3.6, 2.0, 0.16)
        window.mesh = window_mesh
        window.position = Vector3(side * 6.5, 0.8, -dimensions.z * 0.5 - 0.1)
        window.material_override = glass_material
        building.add_child(window)

    if shop:
        var awning := MeshInstance3D.new()
        var awning_mesh := BoxMesh.new()
        awning_mesh.size = Vector3(dimensions.x * 0.72, 0.7, 1.8)
        awning.mesh = awning_mesh
        awning.position = Vector3(0.0, -dimensions.y * 0.5 + 3.4, -dimensions.z * 0.5 - 0.9)
        awning.material_override = _city_material(Color(0.58, 0.22, 0.13))
        building.add_child(awning)
        var label := Label3D.new()
        label.text = ["بازار", "سوپرمارکت", "فروشگاه", "خدمات شهری"][index % 4]
        label.font_size = 22
        label.position = Vector3(0.0, -dimensions.y * 0.5 + 4.9, -dimensions.z * 0.5 - 1.0)
        label.modulate = Color(1.0, 0.94, 0.78)
        building.add_child(label)

    add_child(building)


# First-pass stylized Salas-e Babajani town district with hillside edges.
func _build_salas_city() -> void:
    var road_material := _city_material(Color(0.14, 0.15, 0.16))
    var sidewalk_material := _city_material(Color(0.58, 0.57, 0.52))
    var wall_colors := [
        Color(0.76, 0.68, 0.57), Color(0.70, 0.67, 0.59),
        Color(0.81, 0.75, 0.64), Color(0.64, 0.68, 0.63)
    ]

    # Road network centered around the Salas settlement marker.
    _add_salas_road(Vector3(-300.0, -0.15, 160.0), Vector3(-300.0, -0.15, 20.0), 10.0, road_material)
    _add_salas_road(Vector3(-300.0, -0.15, 160.0), Vector3(-300.0, -0.15, 300.0), 10.0, road_material)
    _add_salas_road(Vector3(-430.0, -0.15, 160.0), Vector3(-170.0, -0.15, 160.0), 9.0, road_material)
    _add_salas_road(Vector3(-410.0, -0.15, 70.0), Vector3(-190.0, -0.15, 70.0), 7.0, road_material)
    _add_salas_road(Vector3(-410.0, -0.15, 245.0), Vector3(-190.0, -0.15, 245.0), 7.0, road_material)

    for x in [-307.0, -293.0]:
        _add_city_strip(Vector3(x, 0.0, 20.0), Vector3(x, 0.0, 300.0), 1.4, sidewalk_material)
    for z in [153.0, 167.0]:
        _add_city_strip(Vector3(-430.0, 0.0, z), Vector3(-170.0, 0.0, z), 1.4, sidewalk_material)

    # Gentle raised ground shelves at the edge of town.
    for i in range(5):
        var ridge := MeshInstance3D.new()
        var ridge_mesh := SphereMesh.new()
        ridge_mesh.radial_segments = 8
        ridge_mesh.rings = 4
        ridge.mesh = ridge_mesh
        ridge.scale = Vector3(30.0 + float(i % 2) * 8.0, 9.0, 22.0)
        ridge.position = Vector3(-455.0 + float(i) * 65.0, 5.0, 5.0 + float(i % 2) * 260.0)
        ridge.material_override = _city_material(Color(0.37, 0.40, 0.34))
        add_child(ridge)

    var index := 0
    for z in [35.0, 105.0, 220.0, 285.0]:
        for x in [-395.0, -345.0, -245.0, -195.0]:
            var shop := index % 4 == 0
            var height := 7.0 + float(index % 3) * 1.5
            _make_salas_building(
                Vector3(x, 0.0, z),
                Vector3(24.0, height, 21.0),
                wall_colors[index % wall_colors.size()],
                shop,
                index
            )
            index += 1

    # Additional low-rise neighborhood streets and village-edge access.
    _add_salas_road(Vector3(420.0, 0.0, -180.0), Vector3(500.0, 0.2, -225.0), 7.0, road_material)
    _add_salas_road(Vector3(500.0, 0.2, -225.0), Vector3(575.0, 0.3, -180.0), 6.5, road_material)
    _add_salas_road(Vector3(455.0, 0.0, -125.0), Vector3(535.0, 0.1, -95.0), 6.0, road_material)
    _add_salas_road(Vector3(535.0, 0.1, -95.0), Vector3(610.0, 0.2, -135.0), 6.0, road_material)

    # Sidewalks and curb strips keep the compact town center readable.
    for sidewalk_index in range(5):
        var town_sidewalk := MeshInstance3D.new()
        var sidewalk_mesh := BoxMesh.new()
        sidewalk_mesh.size = Vector3(2.0, 0.16, 25.0)
        town_sidewalk.mesh = sidewalk_mesh
        town_sidewalk.position = Vector3(435.0 + float(sidewalk_index) * 32.0, 0.14, -195.0 - float(sidewalk_index) * 6.0)
        town_sidewalk.rotation.y = -0.5
        town_sidewalk.material_override = sidewalk_material
        add_child(town_sidewalk)

    # Central traffic island and pedestrian crossing.
    var traffic_island := MeshInstance3D.new()
    var island_mesh := BoxMesh.new()
    island_mesh.size = Vector3(3.2, 0.28, 17.0)
    traffic_island.mesh = island_mesh
    traffic_island.position = Vector3(500.0, 0.2, -225.0)
    traffic_island.material_override = _city_material(Color(0.25, 0.42, 0.24))
    add_child(traffic_island)

    for stripe_index in range(6):
        var zebra_stripe := MeshInstance3D.new()
        var stripe_mesh := BoxMesh.new()
        stripe_mesh.size = Vector3(0.9, 0.06, 6.0)
        zebra_stripe.mesh = stripe_mesh
        zebra_stripe.position = Vector3(482.0 + float(stripe_index) * 2.0, 0.23, -218.0)
        zebra_stripe.material_override = _city_material(Color(0.9, 0.89, 0.82))
        add_child(zebra_stripe)

    # Small civic square with planted beds, benches and a shade shelter.
    var civic_square := MeshInstance3D.new()
    var square_mesh := BoxMesh.new()
    square_mesh.size = Vector3(25.0, 0.22, 20.0)
    civic_square.mesh = square_mesh
    civic_square.position = Vector3(555.0, 0.14, -270.0)
    civic_square.material_override = _city_material(Color(0.57, 0.55, 0.48))
    add_child(civic_square)

    for garden_index in range(4):
        var civic_bed := MeshInstance3D.new()
        var bed_mesh := BoxMesh.new()
        bed_mesh.size = Vector3(4.0, 0.28, 4.0)
        civic_bed.mesh = bed_mesh
        civic_bed.position = Vector3(546.0 + float(garden_index % 2) * 14.0, 0.39, -277.0 + float(garden_index / 2) * 12.0)
        civic_bed.material_override = _city_material(Color(0.24, 0.43, 0.25))
        add_child(civic_bed)

    for bench_index in range(3):
        var civic_bench := MeshInstance3D.new()
        var bench_mesh := BoxMesh.new()
        bench_mesh.size = Vector3(3.5, 0.36, 0.65)
        civic_bench.mesh = bench_mesh
        civic_bench.position = Vector3(545.0 + float(bench_index) * 8.0, 0.44, -260.0)
        civic_bench.material_override = _city_material(Color(0.38, 0.25, 0.15))
        add_child(civic_bench)

    var shade_roof := MeshInstance3D.new()
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(7.0, 0.28, 5.0)
    shade_roof.mesh = roof_mesh
    shade_roof.position = Vector3(562.0, 3.0, -260.0)
    shade_roof.material_override = _city_material(Color(0.43, 0.35, 0.26))
    add_child(shade_roof)
    for post_x in [-3.0, 3.0]:
        for post_z in [-2.0, 2.0]:
            var shelter_post := MeshInstance3D.new()
            var post_mesh := CylinderMesh.new()
            post_mesh.top_radius = 0.12
            post_mesh.bottom_radius = 0.15
            post_mesh.height = 3.0
            shelter_post.mesh = post_mesh
            shelter_post.position = Vector3(562.0 + post_x, 1.5, -260.0 + post_z)
            shelter_post.material_override = _city_material(Color(0.35, 0.29, 0.22))
            add_child(shelter_post)

    # Street lamps along the main road, matching a small-town scale.
    for lamp_index in range(5):
        var lamp_position := Vector3(430.0 + float(lamp_index) * 42.0, 0.0, -190.0 - float(lamp_index) * 8.0)
        var lamp_pole := MeshInstance3D.new()
        var pole_mesh := CylinderMesh.new()
        pole_mesh.top_radius = 0.05
        pole_mesh.bottom_radius = 0.09
        pole_mesh.height = 4.2
        lamp_pole.mesh = pole_mesh
        lamp_pole.position = lamp_position + Vector3(0.0, 2.1, 0.0)
        lamp_pole.material_override = _city_material(Color(0.22, 0.23, 0.23))
        add_child(lamp_pole)

        var lamp_light := MeshInstance3D.new()
        var light_mesh := SphereMesh.new()
        light_mesh.radial_segments = 6
        light_mesh.rings = 4
        lamp_light.mesh = light_mesh
        lamp_light.scale = Vector3(0.22, 0.18, 0.22)
        lamp_light.position = lamp_position + Vector3(0.0, 4.3, 0.0)
        lamp_light.material_override = _city_material(Color(0.95, 0.85, 0.64))
        add_child(lamp_light)

    _add_realistic_city_alley(Vector3(445.0, 0.0, -155.0), Vector3(480.0, 0.0, -190.0), 4.0, road_material)
    _add_realistic_city_alley(Vector3(535.0, 0.0, -120.0), Vector3(570.0, 0.0, -155.0), 3.8, road_material)
    _add_realistic_city_alley(Vector3(510.0, 0.0, -260.0), Vector3(545.0, 0.0, -295.0), 3.8, road_material)
    _add_city_park(Vector3(555.0, 0.0, -270.0), Vector2(25.0, 20.0), "پارک ثلاث باباجانی")
    _add_market_shop(Vector3(-445.0, 0.0, 180.0), "سوپرمارکت", Color(0.78, 0.68, 0.52))
    _add_market_shop(Vector3(-445.0, 0.0, 200.0), "میوه‌فروشی", Color(0.70, 0.73, 0.53))
    _add_market_shop(Vector3(-445.0, 0.0, 220.0), "نانوایی", Color(0.78, 0.64, 0.45))
    _add_market_shop(Vector3(-445.0, 0.0, 240.0), "لوازم‌یدکی", Color(0.63, 0.68, 0.70))

    _add_service_station(Vector3(-170.0, 0.0, 180.0), "جایگاه خدمات", Color(0.65, 0.37, 0.14))

    var town_label := Label3D.new()
    town_label.text = "ثلاث باباجانی"
    town_label.font_size = 60
    town_label.position = Vector3(-300.0, 12.0, 125.0)
    town_label.modulate = Color(1.0, 0.88, 0.48)
    town_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(town_label)


func _add_salas_road(start: Vector3, finish: Vector3, width: float, material: Material) -> void:
    var delta := finish - start
    var road := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = Vector3(width, 0.2, delta.length()) if absf(delta.z) > absf(delta.x) else Vector3(delta.length(), 0.2, width)
    road.mesh = mesh
    road.material_override = material
    road.position = (start + finish) * 0.5
    road.rotation.y = atan2(delta.x, delta.z)
    add_child(road)
    _add_asphalt_surface_detail(road, width, delta.length(), int(round(start.x + start.z)))

    var body := StaticBody3D.new()
    body.position = road.position
    body.rotation = road.rotation
    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = mesh.size
    collision.shape = shape
    body.add_child(collision)
    add_child(body)

func _make_salas_building(center: Vector3, dimensions: Vector3, facade: Color, shop: bool, index: int) -> void:
    var building := StaticBody3D.new()
    building.name = "SalasShop" if shop else "SalasHouse"
    building.position = center + Vector3(0.0, dimensions.y * 0.5, 0.0)

    var body := MeshInstance3D.new()
    var body_mesh := BoxMesh.new()
    body_mesh.size = dimensions
    body.mesh = body_mesh
    body.material_override = _city_material(facade)
    building.add_child(body)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = dimensions
    collision.shape = shape
    building.add_child(collision)

    var roof := MeshInstance3D.new()
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(dimensions.x + 0.8, 0.55, dimensions.z + 0.8)
    roof.mesh = roof_mesh
    roof.position = Vector3(0.0, dimensions.y * 0.5 + 0.28, 0.0)
    roof.material_override = _city_material(Color(0.38, 0.34, 0.29))
    building.add_child(roof)

    var glass := _city_material(Color(0.13, 0.27, 0.35))
    var window := MeshInstance3D.new()
    var window_mesh := BoxMesh.new()
    window_mesh.size = Vector3(3.8, 1.8, 0.16)
    window.mesh = window_mesh
    window.position = Vector3(0.0, 0.8, -dimensions.z * 0.5 - 0.1)
    window.material_override = glass
    building.add_child(window)

    if shop:
        var awning := MeshInstance3D.new()
        var awning_mesh := BoxMesh.new()
        awning_mesh.size = Vector3(dimensions.x * 0.72, 0.65, 1.8)
        awning.mesh = awning_mesh
        awning.position = Vector3(0.0, -dimensions.y * 0.5 + 3.2, -dimensions.z * 0.5 - 0.9)
        awning.material_override = _city_material(Color(0.57, 0.23, 0.14))
        building.add_child(awning)
        var label := Label3D.new()
        label.text = ["بازار", "فروشگاه", "سوپرمارکت", "خدمات"][index % 4]
        label.font_size = 22
        label.position = Vector3(0.0, -dimensions.y * 0.5 + 4.7, -dimensions.z * 0.5 - 1.0)
        label.modulate = Color(1.0, 0.94, 0.78)
        building.add_child(label)

    add_child(building)


# Procedural first-pass village and small-town clusters from region_map.json.
func _build_regional_villages() -> void:
    if not FileAccess.file_exists(MAP_DATA_PATH):
        push_warning("Regional map data was not found for village generation.")
        return
    var parsed = JSON.parse_string(FileAccess.get_file_as_string(MAP_DATA_PATH))
    if typeof(parsed) != TYPE_DICTIONARY:
        push_warning("Regional map data is invalid for village generation.")
        return

    var index := 0
    for settlement in parsed.get("settlements", []):
        var settlement_type := str(settlement.get("type", ""))
        if settlement_type != "village" and settlement_type != "town":
            continue
        var coords = settlement.get("position", [0.0, 0.0, 0.0])
        var center := Vector3(float(coords[0]), float(coords[1]), float(coords[2]))
        _build_one_village(
            center,
            str(settlement.get("name", "روستا")),
            settlement_type == "town",
            index
        )
        index += 1

    _build_village_connection_roads(parsed.get("settlements", []))

func _build_village_connection_roads(settlements: Array) -> void:
    # Provisional visual connector network for all listed settlements.
    # This is NOT a real-world road route: village positions are still placeholders.
    var points: Array[Vector3] = []
    for settlement in settlements:
        var settlement_type := str(settlement.get("type", ""))
        if settlement_type != "village" and settlement_type != "town" and settlement_type != "city":
            continue
        var coords = settlement.get("position", [0.0, 0.0, 0.0])
        if coords.size() < 3:
            continue
        points.append(Vector3(float(coords[0]), -0.12, float(coords[2])))

    if points.size() < 2:
        return

    var connected: Array[int] = [0]
    var used := {0: true}
    var road_material := _city_material(Color(0.24, 0.25, 0.26))

    # Minimum-spanning connector: every settlement joins the connected network.
    # Accurate geographic roads require verified GPS coordinates and road centerlines.
    while connected.size() < points.size():
        var best_from := -1
        var best_to := -1
        var best_distance := INF
        for from_index in connected:
            for to_index in range(points.size()):
                if used.has(to_index):
                    continue
                var distance := points[from_index].distance_to(points[to_index])
                if distance < best_distance:
                    best_distance = distance
                    best_from = from_index
                    best_to = to_index
        if best_to < 0:
            break
        _add_mountain_road_connection(points[best_from], points[best_to], 4.5, road_material, best_from + best_to)
        used[best_to] = true
        connected.append(best_to)


func _build_one_village(center: Vector3, village_name: String, is_town: bool, seed_index: int) -> void:
    var road_material := _city_material(Color(0.18, 0.19, 0.20))
    var path_material := _city_material(Color(0.48, 0.46, 0.40))
    var house_colors := [
        Color(0.76, 0.68, 0.56),
        Color(0.69, 0.70, 0.64),
        Color(0.81, 0.75, 0.63),
        Color(0.65, 0.67, 0.60)
    ]
    var half_span := 58.0 if is_town else 38.0
    var road_width := 7.0 if is_town else 5.5

    # Main village lane and two short access lanes.
    _add_village_road(
        center + Vector3(0.0, -0.18, -half_span),
        center + Vector3(0.0, -0.18, half_span),
        road_width,
        road_material
    )
    _add_village_road(
        center + Vector3(-half_span * 0.72, -0.18, 0.0),
        center + Vector3(half_span * 0.72, -0.18, 0.0),
        road_width * 0.78,
        road_material
    )

    # Short unpaved access tracks connect the village edge to nearby fields.
    var dirt_track_start_a := center + Vector3(-half_span * 0.42, -0.16, half_span * 0.18)
    var dirt_track_end_a := center + Vector3(-half_span * 1.45, -0.24, half_span * 0.82)
    var dirt_track_start_b := center + Vector3(half_span * 0.34, -0.16, -half_span * 0.22)
    var dirt_track_end_b := center + Vector3(half_span * 1.35, -0.24, -half_span * 0.92)
    _add_village_dirt_road(dirt_track_start_a, dirt_track_end_a, 3.2)
    _add_village_dirt_road(dirt_track_start_b, dirt_track_end_b, 3.0)

    # Narrow stepped alleys branch off the village lanes on sloped terrain.
    var alley_material := _city_material(Color(0.39, 0.37, 0.32))
    for alley_index in range(4):
        var alley_x := (float(alley_index) - 1.5) * (half_span * 0.34)
        var alley_start := center + Vector3(alley_x, -0.12, -half_span * 0.62)
        var alley_finish := center + Vector3(alley_x + (3.0 if alley_index % 2 == 0 else -3.0), -0.12, half_span * 0.62)
        _add_village_road(alley_start, alley_finish, 2.4, alley_material)
        for step_index in range(8):
            var step := MeshInstance3D.new()
            var step_mesh := BoxMesh.new()
            step_mesh.size = Vector3(2.7, 0.16, 1.15)
            step.mesh = step_mesh
            var t := float(step_index + 1) / 9.0
            step.position = alley_start.lerp(alley_finish, t) + Vector3(0.0, float(step_index) * 0.12, 0.0)
            step.material_override = alley_material
            add_child(step)
    _add_city_strip(
        center + Vector3(-half_span * 0.72, 0.0, -half_span * 0.5),
        center + Vector3(half_span * 0.72, 0.0, -half_span * 0.5),
        1.0,
        path_material
    )

    var house_count := 12 if is_town else 8
    for i in range(house_count):
        var side := -1.0 if i % 2 == 0 else 1.0
        var row := float(i / 2)
        var x_offset := side * (13.0 + float((i % 3)) * 4.0)
        var z_offset := -half_span * 0.78 + row * (half_span * 1.48 / maxf(1.0, float((house_count / 2) - 1)))
        var height := 5.2 + float((i + seed_index) % 3) * 1.0
        var dimensions := Vector3(11.0 + float(i % 2) * 2.0, height, 9.0)
        # Each successive row climbs the hillside; upper homes sit above
        # the flat roof terraces of the lower row, forming a stepped village.
        var terrace_rise := row * 2.45
        var house_center := center + Vector3(x_offset, terrace_rise, z_offset)
        _make_village_house(
            house_center,
            dimensions,
            house_colors[(i + seed_index) % house_colors.size()],
            village_name,
            i,
            is_town and i == 0
        )

        # Dry-stone retaining wall below the upper terrace, with a small stair link.
        if i >= 2:
            var retaining := MeshInstance3D.new()
            var retaining_mesh := BoxMesh.new()
            retaining_mesh.size = Vector3(dimensions.x + 1.8, 1.25, 0.72)
            retaining.mesh = retaining_mesh
            retaining.position = house_center + Vector3(0.0, -dimensions.y * 0.5 - 0.68, dimensions.z * 0.5 + 0.55)
            retaining.material_override = _city_material(Color(0.43, 0.40, 0.34))
            add_child(retaining)

        if i % 2 == 1:
            var terrace_stair := MeshInstance3D.new()
            var stair_mesh := BoxMesh.new()
            stair_mesh.size = Vector3(2.2, 0.22, 5.2)
            terrace_stair.mesh = stair_mesh
            terrace_stair.position = house_center + Vector3(-dimensions.x * 0.5 - 1.6, -0.75, dimensions.z * 0.5 + 2.2)
            terrace_stair.rotation.x = -0.24
            terrace_stair.material_override = _city_material(Color(0.52, 0.49, 0.42))
            add_child(terrace_stair)

    # A few trees and a small shared square give each settlement a village identity.
    var square := MeshInstance3D.new()
    var square_mesh := BoxMesh.new()
    square_mesh.size = Vector3(13.0, 0.18, 11.0)
    square.mesh = square_mesh
    square.position = center + Vector3(half_span * 0.55, 0.02, half_span * 0.48)
    square.material_override = _city_material(Color(0.48, 0.53, 0.39))
    add_child(square)

    # A small paved village plaza with planted beds, benches and lamp posts.
    var plaza_center := square.position
    var plaza_path := MeshInstance3D.new()
    var plaza_path_mesh := BoxMesh.new()
    plaza_path_mesh.size = Vector3(3.2, 0.10, 10.8)
    plaza_path.mesh = plaza_path_mesh
    plaza_path.position = plaza_center + Vector3(0.0, 0.15, 0.0)
    plaza_path.material_override = _city_material(Color(0.59, 0.56, 0.49))
    add_child(plaza_path)

    for bed_index in range(4):
        var bed_x := -4.4 if bed_index % 2 == 0 else 4.4
        var bed_z := -3.2 if bed_index < 2 else 3.2
        var flower_bed := MeshInstance3D.new()
        var bed_mesh := BoxMesh.new()
        bed_mesh.size = Vector3(2.8, 0.32, 2.2)
        flower_bed.mesh = bed_mesh
        flower_bed.position = plaza_center + Vector3(bed_x, 0.28, bed_z)
        flower_bed.material_override = _city_material(Color(0.34, 0.29, 0.21))
        add_child(flower_bed)

        var flower_patch := MeshInstance3D.new()
        var patch_mesh := BoxMesh.new()
        patch_mesh.size = Vector3(2.45, 0.18, 1.85)
        flower_patch.mesh = patch_mesh
        flower_patch.position = plaza_center + Vector3(bed_x, 0.50, bed_z)
        flower_patch.material_override = _city_material(Color(0.24, 0.43, 0.25))
        add_child(flower_patch)

        for shrub_index in range(3):
            var shrub := MeshInstance3D.new()
            var shrub_mesh := SphereMesh.new()
            shrub_mesh.radial_segments = 6
            shrub_mesh.rings = 4
            shrub.mesh = shrub_mesh
            shrub.scale = Vector3(0.34, 0.42, 0.34)
            shrub.position = plaza_center + Vector3(bed_x - 0.65 + float(shrub_index) * 0.65, 0.88, bed_z)
            shrub.material_override = _city_material(Color(0.18, 0.36, 0.19))
            add_child(shrub)

    for bench_side in [-1.0, 1.0]:
        var plaza_bench := MeshInstance3D.new()
        var bench_mesh := BoxMesh.new()
        bench_mesh.size = Vector3(3.0, 0.32, 0.62)
        plaza_bench.mesh = bench_mesh
        plaza_bench.position = plaza_center + Vector3(bench_side * 5.0, 0.52, 0.0)
        plaza_bench.material_override = _city_material(Color(0.39, 0.24, 0.14))
        add_child(plaza_bench)

        for bench_leg_x in [-1.1, 1.1]:
            var bench_leg := MeshInstance3D.new()
            var leg_mesh := BoxMesh.new()
            leg_mesh.size = Vector3(0.18, 0.48, 0.22)
            bench_leg.mesh = leg_mesh
            bench_leg.position = plaza_center + Vector3(bench_side * 5.0 + bench_leg_x, 0.24, 0.0)
            bench_leg.material_override = _city_material(Color(0.31, 0.29, 0.25))
            add_child(bench_leg)

    for lamp_side in [-1.0, 1.0]:
        var plaza_lamp := MeshInstance3D.new()
        var lamp_mesh := CylinderMesh.new()
        lamp_mesh.top_radius = 0.07
        lamp_mesh.bottom_radius = 0.11
        lamp_mesh.height = 3.6
        plaza_lamp.mesh = lamp_mesh
        plaza_lamp.position = plaza_center + Vector3(lamp_side * 6.0, 1.9, -4.2)
        plaza_lamp.material_override = _city_material(Color(0.25, 0.25, 0.23))
        add_child(plaza_lamp)

        var lamp_head := MeshInstance3D.new()
        var head_mesh := SphereMesh.new()
        head_mesh.radial_segments = 6
        head_mesh.rings = 4
        lamp_head.mesh = head_mesh
        lamp_head.scale = Vector3(0.32, 0.24, 0.32)
        lamp_head.position = plaza_center + Vector3(lamp_side * 6.0, 3.8, -4.2)
        lamp_head.material_override = _city_material(Color(0.95, 0.83, 0.55))
        add_child(lamp_head)

    for tree_index in range(3):
        var tree_pos := center + Vector3(
            half_span * 0.55 + float(tree_index - 1) * 4.0,
            0.0,
            half_span * 0.48 + 8.0
        )
        var trunk := MeshInstance3D.new()
        var trunk_mesh := CylinderMesh.new()
        trunk_mesh.top_radius = 0.12
        trunk_mesh.bottom_radius = 0.2
        trunk_mesh.height = 2.4
        trunk.mesh = trunk_mesh
        trunk.position = tree_pos + Vector3(0.0, 1.2, 0.0)
        trunk.material_override = _city_material(Color(0.30, 0.20, 0.13))
        add_child(trunk)

        var crown := MeshInstance3D.new()
        var crown_mesh := SphereMesh.new()
        crown_mesh.radial_segments = 7
        crown_mesh.rings = 4
        crown.mesh = crown_mesh
        crown.scale = Vector3(1.7, 2.0, 1.7)
        crown.position = tree_pos + Vector3(0.0, 3.2, 0.0)
        crown.material_override = _city_material(Color(0.20, 0.39, 0.22))
        add_child(crown)
        _add_tree_canopy_layers(self, tree_pos + Vector3(0.0, 3.2, 0.0), Vector3(1.7, 2.0, 1.7), tree_index)

    # Small terraced fruit orchards beside village dirt tracks.
    # A light scatter keeps the scene readable on mobile devices.
    if not is_town or seed_index % 2 == 0:
        var orchard_center := center + Vector3(half_span * 1.05, 0.0, -half_span * 0.88)
        var orchard_soil := MeshInstance3D.new()
        var soil_mesh := BoxMesh.new()
        soil_mesh.size = Vector3(22.0, 0.16, 17.0)
        orchard_soil.mesh = soil_mesh
        orchard_soil.position = orchard_center + Vector3(0.0, -0.02, 0.0)
        orchard_soil.material_override = _city_material(Color(0.39, 0.30, 0.20))
        add_child(orchard_soil)

        # Low dry-stone boundary around the planted plot.
        for fence_side in range(4):
            var fence := MeshInstance3D.new()
            var fence_mesh := BoxMesh.new()
            if fence_side < 2:
                fence_mesh.size = Vector3(22.0, 0.65, 0.42)
                fence.position = orchard_center + Vector3(0.0, 0.34, (-8.5 if fence_side == 0 else 8.5))
            else:
                fence_mesh.size = Vector3(0.42, 0.65, 17.0)
                fence.position = orchard_center + Vector3((-11.0 if fence_side == 2 else 11.0), 0.34, 0.0)
            fence.mesh = fence_mesh
            fence.material_override = _city_material(Color(0.48, 0.44, 0.36))
            add_child(fence)

        # Layered dry-stone courses and broad capstones strengthen the orchard wall.
        for wall_side in range(4):
            for course_index in range(2):
                var wall_course := MeshInstance3D.new()
                var course_mesh := BoxMesh.new()
                if wall_side < 2:
                    course_mesh.size = Vector3(21.8, 0.24, 0.48)
                    wall_course.position = orchard_center + Vector3(
                        0.0,
                        0.48 + float(course_index) * 0.24,
                        -8.5 if wall_side == 0 else 8.5
                    )
                else:
                    course_mesh.size = Vector3(0.48, 0.24, 16.8)
                    wall_course.position = orchard_center + Vector3(
                        -11.0 if wall_side == 2 else 11.0,
                        0.48 + float(course_index) * 0.24,
                        0.0
                    )
                wall_course.mesh = course_mesh
                wall_course.material_override = _city_material(Color(0.45, 0.42, 0.36) if course_index == 0 else Color(0.57, 0.53, 0.45))
                add_child(wall_course)

            var wall_cap := MeshInstance3D.new()
            var cap_mesh := BoxMesh.new()
            if wall_side < 2:
                cap_mesh.size = Vector3(22.2, 0.16, 0.62)
                wall_cap.position = orchard_center + Vector3(0.0, 0.91, -8.5 if wall_side == 0 else 8.5)
            else:
                cap_mesh.size = Vector3(0.62, 0.16, 17.2)
                wall_cap.position = orchard_center + Vector3(-11.0 if wall_side == 2 else 11.0, 0.91, 0.0)
            wall_cap.mesh = cap_mesh
            wall_cap.material_override = _city_material(Color(0.66, 0.61, 0.52))
            add_child(wall_cap)

        # A simple timber gate leaves a visible entrance into the orchard.
        var gate := MeshInstance3D.new()
        var gate_mesh := BoxMesh.new()
        gate_mesh.size = Vector3(2.4, 1.25, 0.14)
        gate.mesh = gate_mesh
        gate.position = orchard_center + Vector3(0.0, 0.72, 8.62)
        gate.material_override = _city_material(Color(0.30, 0.20, 0.12))
        add_child(gate)
        for gate_post_x in [-1.5, 1.5]:
            var gate_post := MeshInstance3D.new()
            var post_mesh := BoxMesh.new()
            post_mesh.size = Vector3(0.28, 1.55, 0.32)
            gate_post.mesh = post_mesh
            gate_post.position = orchard_center + Vector3(gate_post_x, 0.78, 8.65)
            gate_post.material_override = _city_material(Color(0.43, 0.40, 0.34))
            add_child(gate_post)

        var fruit_colors := [
            Color(0.72, 0.16, 0.10), # apple
            Color(0.86, 0.58, 0.16), # apricot
            Color(0.48, 0.62, 0.22)  # pear
        ]
        for orchard_row in range(2):
            for orchard_col in range(3):
                var tree_pos := orchard_center + Vector3(
                    -6.5 + float(orchard_col) * 6.5,
                    0.0,
                    -4.2 + float(orchard_row) * 8.4
                )
                var fruit_trunk := MeshInstance3D.new()
                var trunk_shape := CylinderMesh.new()
                trunk_shape.top_radius = 0.16
                trunk_shape.bottom_radius = 0.25
                trunk_shape.height = 2.7
                fruit_trunk.mesh = trunk_shape
                fruit_trunk.position = tree_pos + Vector3(0.0, 1.35, 0.0)
                fruit_trunk.material_override = _city_material(Color(0.31, 0.20, 0.12))
                add_child(fruit_trunk)

                var foliage := MeshInstance3D.new()
                var foliage_shape := SphereMesh.new()
                foliage_shape.radial_segments = 8
                foliage_shape.rings = 5
                foliage.mesh = foliage_shape
                foliage.scale = Vector3(1.55, 1.35, 1.55)
                foliage.position = tree_pos + Vector3(0.0, 3.25, 0.0)
                foliage.material_override = _city_material(Color(0.20, 0.39, 0.19))
                add_child(foliage)
                _add_tree_canopy_layers(self, tree_pos + Vector3(0.0, 3.25, 0.0), Vector3(1.55, 1.35, 1.55), orchard_col + orchard_row)

                for fruit_index in range(3):
                    var fruit := MeshInstance3D.new()
                    var fruit_shape := SphereMesh.new()
                    fruit_shape.radius = 0.19
                    fruit.mesh = fruit_shape
                    fruit.position = tree_pos + Vector3(
                        -0.72 + float(fruit_index) * 0.68,
                        3.0 + float((fruit_index + orchard_col) % 2) * 0.48,
                        0.52 if fruit_index % 2 == 0 else -0.48
                    )
                    fruit.material_override = _city_material(fruit_colors[(fruit_index + seed_index) % fruit_colors.size()])
                    add_child(fruit)

    # Small agricultural terraces on the outer edge of selected villages.
    # Limit the number of plots to keep procedural scene complexity manageable.
    if seed_index % 3 == 0:
        var field_center := center + Vector3(-half_span * 1.18, -0.08, half_span * 0.92)
        var field_ground := MeshInstance3D.new()
        var field_ground_mesh := BoxMesh.new()
        field_ground_mesh.size = Vector3(27.0, 0.18, 19.0)
        field_ground.mesh = field_ground_mesh
        field_ground.position = field_center
        field_ground.material_override = _city_material(Color(0.42, 0.34, 0.23))
        add_child(field_ground)

        # Raised earthen borders divide the sloped plot into narrow terraces.
        for terrace_index in range(3):
            var terrace_edge := MeshInstance3D.new()
            var edge_mesh := BoxMesh.new()
            edge_mesh.size = Vector3(27.0, 0.48, 0.55)
            terrace_edge.mesh = edge_mesh
            terrace_edge.position = field_center + Vector3(0.0, 0.24, -6.2 + float(terrace_index) * 6.2)
            terrace_edge.material_override = _city_material(Color(0.50, 0.40, 0.28))
            add_child(terrace_edge)

        # Stone boundary walls keep the agricultural terraces distinct.
        for boundary_side in [-1.0, 1.0]:
            for stone_index in range(9):
                var boundary_stone := MeshInstance3D.new()
                var boundary_mesh := BoxMesh.new()
                boundary_mesh.size = Vector3(0.62, 0.58, 1.95)
                boundary_stone.mesh = boundary_mesh
                boundary_stone.position = field_center + Vector3(
                    boundary_side * 13.2,
                    0.28,
                    -8.0 + float(stone_index) * 2.0
                )
                boundary_stone.material_override = _city_material(Color(0.49, 0.45, 0.38) if stone_index % 2 == 0 else Color(0.59, 0.55, 0.47))
                add_child(boundary_stone)

            var boundary_cap := MeshInstance3D.new()
            var boundary_cap_mesh := BoxMesh.new()
            boundary_cap_mesh.size = Vector3(0.78, 0.18, 18.5)
            boundary_cap.mesh = boundary_cap_mesh
            boundary_cap.position = field_center + Vector3(boundary_side * 13.2, 0.66, 0.0)
            boundary_cap.material_override = _city_material(Color(0.66, 0.61, 0.52))
            add_child(boundary_cap)

        # Parallel crop rows: green seedlings alternate with golden grain rows.
        for crop_row in range(7):
            var row_z := -7.5 + float(crop_row) * 2.45
            var furrow := MeshInstance3D.new()
            var furrow_mesh := BoxMesh.new()
            furrow_mesh.size = Vector3(24.0, 0.07, 0.16)
            furrow.mesh = furrow_mesh
            furrow.position = field_center + Vector3(0.0, 0.12, row_z)
            furrow.material_override = _city_material(Color(0.25, 0.20, 0.14))
            add_child(furrow)

            for plant_index in range(9):
                var plant := MeshInstance3D.new()
                var plant_mesh := BoxMesh.new()
                plant_mesh.size = Vector3(0.16, 0.62, 0.16)
                plant.mesh = plant_mesh
                plant.position = field_center + Vector3(
                    -10.5 + float(plant_index) * 2.6,
                    0.43,
                    row_z + (0.25 if plant_index % 2 == 0 else -0.25)
                )
                plant.rotation.z = -0.12 if plant_index % 2 == 0 else 0.12
                plant.material_override = _city_material(Color(0.55, 0.62, 0.25) if crop_row % 2 == 0 else Color(0.72, 0.57, 0.25))
                add_child(plant)

        # A narrow irrigation channel follows the lower edge of the field.
        var irrigation := MeshInstance3D.new()
        var irrigation_mesh := BoxMesh.new()
        irrigation_mesh.size = Vector3(26.0, 0.12, 0.42)
        irrigation.mesh = irrigation_mesh
        irrigation.position = field_center + Vector3(0.0, 0.08, 9.2)
        irrigation.material_override = _city_material(Color(0.20, 0.38, 0.43))
        add_child(irrigation)

    # Mountain spring and a narrow winding stream in selected settlements.
    if seed_index % 4 == 0:
        var water_material := _city_material(Color(0.20, 0.48, 0.58))
        var bank_material := _city_material(Color(0.39, 0.36, 0.29))
        var stream_points: Array[Vector3] = []
        for point_index in range(9):
            var t := float(point_index) / 8.0
            var bend := sin(t * PI * 2.0 + float(seed_index)) * 5.0
            stream_points.append(center + Vector3(
                -half_span * 1.15 + bend,
                -0.22 - t * 0.45,
                -half_span * 1.2 + t * half_span * 2.4
            ))

        # Short water segments follow the valley line and remain lightweight.
        for point_index in range(stream_points.size() - 1):
            var a := stream_points[point_index]
            var b := stream_points[point_index + 1]
            var mid := a.lerp(b, 0.5)
            var direction := b - a
            var stream_piece := MeshInstance3D.new()
            var stream_mesh := BoxMesh.new()
            stream_mesh.size = Vector3(2.6, 0.10, direction.length() + 0.25)
            stream_piece.mesh = stream_mesh
            stream_piece.position = mid
            stream_piece.material_override = water_material
            add_child(stream_piece)
            stream_piece.look_at_from_position(stream_piece.global_position, a, Vector3.UP)

            # Natural banks on both sides of the stream.
            for bank_side in [-1.0, 1.0]:
                var bank := MeshInstance3D.new()
                var bank_mesh := BoxMesh.new()
                bank_mesh.size = Vector3(0.55, 0.42, direction.length() + 0.35)
                bank.mesh = bank_mesh
                bank.position = mid + Vector3(bank_side * 1.55, 0.12, 0.0)
                bank.material_override = bank_material
                add_child(bank)
                bank.look_at_from_position(bank.global_position, a, Vector3.UP)

        # A small spring pool at the upper end of the stream.
        var spring := MeshInstance3D.new()
        var spring_mesh := CylinderMesh.new()
        spring_mesh.top_radius = 2.0
        spring_mesh.bottom_radius = 2.25
        spring_mesh.height = 0.18
        spring.mesh = spring_mesh
        spring.position = stream_points[0] + Vector3(0.0, 0.02, 0.0)
        spring.material_override = water_material
        add_child(spring)

        var spring_label := Label3D.new()
        spring_label.text = "چشمه"
        spring_label.font_size = 22
        spring_label.position = stream_points[0] + Vector3(0.0, 1.5, -2.6)
        spring_label.modulate = Color(0.78, 0.92, 0.96)
        spring_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        add_child(spring_label)

        # A compact rural bridge crosses the stream near its middle.
        var bridge_center := stream_points[4] + Vector3(0.0, 0.62, 0.0)
        var bridge_body := StaticBody3D.new()
        bridge_body.name = "RuralStoneBridge"
        bridge_body.position = bridge_center

        var deck := MeshInstance3D.new()
        var deck_mesh := BoxMesh.new()
        deck_mesh.size = Vector3(8.8, 0.42, 4.2)
        deck.mesh = deck_mesh
        deck.material_override = _city_material(Color(0.48, 0.45, 0.39))
        bridge_body.add_child(deck)

        var deck_collision := CollisionShape3D.new()
        var deck_shape := BoxShape3D.new()
        deck_shape.size = Vector3(8.8, 0.48, 4.2)
        deck_collision.shape = deck_shape
        bridge_body.add_child(deck_collision)

        # Stone parapets and pale capstones on both sides of the crossing.
        for rail_side in [-1.0, 1.0]:
            var parapet := MeshInstance3D.new()
            var parapet_mesh := BoxMesh.new()
            parapet_mesh.size = Vector3(8.8, 0.82, 0.38)
            parapet.mesh = parapet_mesh
            parapet.position = Vector3(0.0, 0.58, rail_side * 1.92)
            parapet.material_override = bank_material
            bridge_body.add_child(parapet)

            var capstone := MeshInstance3D.new()
            var cap_mesh := BoxMesh.new()
            cap_mesh.size = Vector3(8.95, 0.16, 0.48)
            capstone.mesh = cap_mesh
            capstone.position = Vector3(0.0, 1.07, rail_side * 1.92)
            capstone.material_override = _city_material(Color(0.65, 0.61, 0.53))
            bridge_body.add_child(capstone)

        # Short stone abutments anchor the bridge at both stream banks.
        for bank_side in [-1.0, 1.0]:
            var abutment := MeshInstance3D.new()
            var abutment_mesh := BoxMesh.new()
            abutment_mesh.size = Vector3(1.0, 1.5, 5.0)
            abutment.mesh = abutment_mesh
            abutment.position = Vector3(bank_side * 4.35, -0.22, 0.0)
            abutment.material_override = bank_material
            bridge_body.add_child(abutment)

        add_child(bridge_body)

        var bridge_sign := Label3D.new()
        bridge_sign.text = "پل روستایی"
        bridge_sign.font_size = 20
        bridge_sign.position = bridge_center + Vector3(0.0, 2.0, -3.2)
        bridge_sign.modulate = Color(0.94, 0.89, 0.73)
        bridge_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        add_child(bridge_sign)

        # Low-poly rocks around the spring head and stream bends.
        for rock_index in range(12):
            var t := float(rock_index) / 11.0
            var point := stream_points[int(round(t * float(stream_points.size() - 1)))]
            var rock := MeshInstance3D.new()
            var rock_mesh := SphereMesh.new()
            rock_mesh.radial_segments = 6
            rock_mesh.rings = 4
            rock.mesh = rock_mesh
            rock.scale = Vector3(0.55, 0.32, 0.7)
            rock.position = point + Vector3(2.0 if rock_index % 2 == 0 else -2.0, 0.0, 0.0)
            rock.material_override = bank_material
            add_child(rock)

    # A modest village cemetery on the outer edge of selected settlements.
    if seed_index % 3 == 1:
        var cemetery_center := center + Vector3(-half_span * 0.92, 0.0, half_span * 0.72)
        var cemetery_stone := _city_material(Color(0.43, 0.41, 0.36))
        var cemetery_ground := MeshInstance3D.new()
        var cemetery_ground_mesh := BoxMesh.new()
        cemetery_ground_mesh.size = Vector3(19.0, 0.18, 14.0)
        cemetery_ground.mesh = cemetery_ground_mesh
        cemetery_ground.position = cemetery_center + Vector3(0.0, 0.08, 0.0)
        cemetery_ground.material_override = _city_material(Color(0.52, 0.49, 0.41))
        add_child(cemetery_ground)

        # Low stone boundary walls with a visible entrance gap.
        for wall_data in [
            [Vector3(19.0, 0.9, 0.55), Vector3(0.0, 0.55, -7.0)],
            [Vector3(19.0, 0.9, 0.55), Vector3(0.0, 0.55, 7.0)],
            [Vector3(0.55, 0.9, 14.0), Vector3(-9.5, 0.55, 0.0)],
            [Vector3(0.55, 0.9, 5.0), Vector3(9.5, 0.55, -4.5)],
            [Vector3(0.55, 0.9, 5.0), Vector3(9.5, 0.55, 4.5)]
        ]:
            var cemetery_wall := MeshInstance3D.new()
            var cemetery_wall_mesh := BoxMesh.new()
            cemetery_wall_mesh.size = wall_data[0]
            cemetery_wall.mesh = cemetery_wall_mesh
            cemetery_wall.position = cemetery_center + wall_data[1]
            cemetery_wall.material_override = cemetery_stone
            add_child(cemetery_wall)

        # Simple upright stone markers arranged in short rows.
        for grave_index in range(8):
            var grave := MeshInstance3D.new()
            var grave_mesh := BoxMesh.new()
            grave_mesh.size = Vector3(0.72, 0.95, 0.22)
            grave.mesh = grave_mesh
            grave.position = cemetery_center + Vector3(
                -5.8 + float(grave_index % 4) * 3.8,
                0.58,
                -3.2 + float(grave_index / 4) * 6.0
            )
            grave.rotation.z = -0.08
            grave.material_override = _city_material(Color(0.68, 0.66, 0.59))
            add_child(grave)

        var cemetery_label := Label3D.new()
        cemetery_label.text = "قبرستان"
        cemetery_label.font_size = 22
        cemetery_label.position = cemetery_center + Vector3(0.0, 2.2, -8.5)
        cemetery_label.modulate = Color(0.92, 0.88, 0.78)
        cemetery_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        add_child(cemetery_label)

    # A small open-sided public shelter beside the shared village square.
    if seed_index % 2 == 0:
        var shelter_center := center + Vector3(half_span * 0.55, 0.0, half_span * 0.48 + 15.0)
        var shelter_material := _city_material(Color(0.55, 0.49, 0.38))
        var shelter_roof := MeshInstance3D.new()
        var shelter_roof_mesh := BoxMesh.new()
        shelter_roof_mesh.size = Vector3(8.0, 0.35, 5.0)
        shelter_roof.mesh = shelter_roof_mesh
        shelter_roof.position = shelter_center + Vector3(0.0, 3.0, 0.0)
        shelter_roof.material_override = _city_material(Color(0.39, 0.31, 0.23))
        add_child(shelter_roof)

        for post_x in [-3.5, 3.5]:
            for post_z in [-2.0, 2.0]:
                var shelter_post := MeshInstance3D.new()
                var shelter_post_mesh := BoxMesh.new()
                shelter_post_mesh.size = Vector3(0.28, 3.0, 0.28)
                shelter_post.mesh = shelter_post_mesh
                shelter_post.position = shelter_center + Vector3(post_x, 1.5, post_z)
                shelter_post.material_override = shelter_material
                add_child(shelter_post)

        var shelter_bench := MeshInstance3D.new()
        var shelter_bench_mesh := BoxMesh.new()
        shelter_bench_mesh.size = Vector3(4.0, 0.35, 0.65)
        shelter_bench.mesh = shelter_bench_mesh
        shelter_bench.position = shelter_center + Vector3(0.0, 0.85, 0.0)
        shelter_bench.material_override = _city_material(Color(0.42, 0.25, 0.14))
        add_child(shelter_bench)

        var shelter_label := Label3D.new()
        shelter_label.text = "فضای عمومی"
        shelter_label.font_size = 20
        shelter_label.position = shelter_center + Vector3(0.0, 4.0, -3.2)
        shelter_label.modulate = Color(0.96, 0.91, 0.78)
        shelter_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
        add_child(shelter_label)

    var sign := Label3D.new()
    sign.text = village_name
    sign.font_size = 38 if is_town else 32
    sign.position = center + Vector3(0.0, 8.0, -half_span - 9.0)
    sign.modulate = Color(1.0, 0.88, 0.5)
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(sign)



func _add_hilly_road_segment(start: Vector3, finish: Vector3, width: float, material: Material) -> void:
    # Build short ramp pieces that follow a gradual elevation profile.
    # This creates visible and collidable uphill/downhill road geometry.
    var delta := finish - start
    var horizontal := Vector3(delta.x, 0.0, delta.z)
    var horizontal_length := horizontal.length()
    if horizontal_length < 0.1:
        return

    var segment_count := maxi(2, int(ceil(horizontal_length / 7.0)))
    var forward := horizontal.normalized()
    var yaw := atan2(forward.x, forward.z)
    var pitch := atan2(delta.y, horizontal_length)
    var segment_length := horizontal_length / float(segment_count)
    var shoulder_material := _city_material(Color(0.39, 0.36, 0.30))

    for segment_index in range(segment_count):
        var t := (float(segment_index) + 0.5) / float(segment_count)
        var center := start.lerp(finish, t)
        var road_body := StaticBody3D.new()
        road_body.name = "MountainSlopeRoad"
        road_body.position = center
        road_body.rotation = Vector3(-pitch, yaw, 0.0)

        var shoulder_mesh := BoxMesh.new()
        shoulder_mesh.size = Vector3(width + 1.0, 0.20, segment_length + 0.12)
        var shoulder := MeshInstance3D.new()
        shoulder.mesh = shoulder_mesh
        shoulder.position.y = -0.10
        shoulder.material_override = shoulder_material
        road_body.add_child(shoulder)

        var surface_mesh := BoxMesh.new()
        surface_mesh.size = Vector3(width, 0.16, segment_length + 0.10)
        var surface := MeshInstance3D.new()
        surface.mesh = surface_mesh
        surface.position.y = 0.02
        surface.material_override = material
        road_body.add_child(surface)

        var collision := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = Vector3(width, 0.30, segment_length + 0.14)
        collision.shape = shape
        collision.position.y = -0.02
        road_body.add_child(collision)
        add_child(road_body)

    # Slope-edge markers make steep sections easier to read while driving.
    for marker_index in range(0, segment_count + 1, 3):
        var t := float(marker_index) / float(segment_count)
        var point := start.lerp(finish, t)
        var marker := MeshInstance3D.new()
        var marker_mesh := BoxMesh.new()
        marker_mesh.size = Vector3(0.16, 0.85, 0.16)
        marker.mesh = marker_mesh
        marker.position = point + Vector3(width * 0.5 + 0.55, 0.38, 0.0)
        marker.material_override = _city_material(Color(0.88, 0.82, 0.64))
        add_child(marker)


func _add_mountain_road_connection(start: Vector3, finish: Vector3, width: float, material: Material, seed_value: int) -> void:
    # Winding mountain connector with alternating bends, outer guardrails
    # and reflective curve-warning boards. Route geometry is illustrative only.
    var flat_delta := Vector3(finish.x - start.x, 0.0, finish.z - start.z)
    var route_length := flat_delta.length()
    if route_length < 0.1:
        return

    var forward := flat_delta.normalized()
    var side := Vector3(-forward.z, 0.0, forward.x)
    var bend_amount := clampf(route_length * 0.075, 5.0, 24.0)
    var sample_count := maxi(8, int(ceil(route_length / 9.0)))
    var road_points: Array[Vector3] = []

    for sample_index in range(sample_count + 1):
        var t := float(sample_index) / float(sample_count)
        var wave := sin(t * PI * 2.0) * sin(t * PI)
        var bend_sign := -1.0 if seed_value % 2 == 0 else 1.0
        var offset := side * wave * bend_amount * bend_sign
        var point := start.lerp(finish, t) + offset
        road_points.append(point)

    var shoulder_material := _city_material(Color(0.35, 0.34, 0.31))
    var rail_material := _city_material(Color(0.20, 0.22, 0.23))
    var post_material := _city_material(Color(0.68, 0.67, 0.59))
    var warning_material := _city_material(Color(0.92, 0.66, 0.12))

    for segment_index in range(sample_count):
        var a := road_points[segment_index]
        var b := road_points[segment_index + 1]
        _add_hilly_road_segment(a, b, width, material)

        # Guardrail on the outside of alternating bends.
        var t_mid := (float(segment_index) + 0.5) / float(sample_count)
        var curve_side := -1.0 if sin(t_mid * PI * 2.0) * (1.0 if seed_value % 2 == 0 else -1.0) >= 0.0 else 1.0
        var segment_direction := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
        var outer := Vector3(-segment_direction.z, 0.0, segment_direction.x) * curve_side
        var rail_center := (a + b) * 0.5 + outer * (width * 0.5 + 0.85)
        var rail_length := Vector3(b.x - a.x, 0.0, b.z - a.z).length()
        var rail := MeshInstance3D.new()
        var rail_mesh := BoxMesh.new()
        rail_mesh.size = Vector3(0.16, 0.42, rail_length + 0.15)
        rail.mesh = rail_mesh
        rail.position = rail_center + Vector3(0.0, 0.62, 0.0)
        rail.rotation.y = atan2(segment_direction.x, segment_direction.z)
        rail.material_override = rail_material
        add_child(rail)

        if segment_index % 3 == 0:
            var post := MeshInstance3D.new()
            var post_mesh := BoxMesh.new()
            post_mesh.size = Vector3(0.12, 0.78, 0.12)
            post.mesh = post_mesh
            post.position = rail_center + Vector3(0.0, 0.38, 0.0)
            post.material_override = post_material
            add_child(post)

    # Curve warning chevrons are placed at the middle of the winding section.
    var warning_point := road_points[int(sample_count * 0.5)]
    var warning := MeshInstance3D.new()
    var warning_mesh := BoxMesh.new()
    warning_mesh.size = Vector3(1.0, 0.72, 0.10)
    warning.mesh = warning_mesh
    warning.position = warning_point + Vector3(0.0, 1.25, 0.0) + side * (width + 2.0)
    warning.material_override = warning_material
    add_child(warning)


func _add_village_road(start: Vector3, finish: Vector3, width: float, material: Material) -> void:
    # Asphalt road built from short, aligned segments so bends look smoother
    # than one long rectangular slab. Position data remains provisional.
    var delta := finish - start
    var horizontal := Vector2(delta.x, delta.z)
    var horizontal_length := horizontal.length()
    if horizontal_length < 0.1:
        return

    var segment_count := maxi(1, int(ceil(horizontal_length / 10.0)))
    var segment_length := horizontal_length / float(segment_count)
    var road_direction := Vector3(delta.x, 0.0, delta.z).normalized()
    var road_rotation := atan2(road_direction.x, road_direction.z)
    var asphalt_material := material
    var shoulder_material := _city_material(Color(0.35, 0.34, 0.31))
    var edge_material := _city_material(Color(0.78, 0.76, 0.66))
    var dash_material := _city_material(Color(0.88, 0.85, 0.70))

    for segment_index in range(segment_count):
        var t0 := float(segment_index) / float(segment_count)
        var t1 := float(segment_index + 1) / float(segment_count)
        var segment_start := start.lerp(finish, t0)
        var segment_finish := start.lerp(finish, t1)
        var segment_center := (segment_start + segment_finish) * 0.5
        var local_length := Vector3(segment_finish.x - segment_start.x, 0.0, segment_finish.z - segment_start.z).length()

        var road := StaticBody3D.new()
        road.name = "AsphaltRoadSegment"
        road.position = segment_center
        road.rotation.y = road_rotation

        var shoulder_mesh := BoxMesh.new()
        shoulder_mesh.size = Vector3(width + 1.0, 0.12, local_length + 0.12)
        var shoulder := MeshInstance3D.new()
        shoulder.mesh = shoulder_mesh
        shoulder.position.y = -0.10
        shoulder.material_override = shoulder_material
        road.add_child(shoulder)

        var asphalt_mesh := BoxMesh.new()
        asphalt_mesh.size = Vector3(width, 0.16, local_length + 0.08)
        var asphalt := MeshInstance3D.new()
        asphalt.mesh = asphalt_mesh
        asphalt.material_override = asphalt_material
        road.add_child(asphalt)
        _add_asphalt_surface_detail(road, width, local_length, segment_index)

        # Thin edge lines help the player read the road at mobile resolution.
        for side in [-1.0, 1.0]:
            var edge_mesh := BoxMesh.new()
            edge_mesh.size = Vector3(0.10, 0.018, local_length)
            var edge := MeshInstance3D.new()
            edge.mesh = edge_mesh
            edge.position = Vector3(side * (width * 0.5 - 0.16), 0.091, 0.0)
            edge.material_override = edge_material
            road.add_child(edge)

        # Dashed center markings on wider settlement roads.
        if width >= 4.0:
            var dash_mesh := BoxMesh.new()
            dash_mesh.size = Vector3(0.09, 0.02, minf(2.2, local_length * 0.55))
            var dash := MeshInstance3D.new()
            dash.mesh = dash_mesh
            dash.position.y = 0.095
            dash.material_override = dash_material
            road.add_child(dash)

        var collision := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = Vector3(width, 0.30, local_length + 0.10)
        collision.shape = shape
        road.add_child(collision)
        add_child(road)



func _add_village_dirt_road(start: Vector3, finish: Vector3, width: float) -> void:
    # Compact rural dirt track with a packed-earth bed, two wheel ruts,
    # scattered stones and collision. Coordinates are still provisional.
    var delta := finish - start
    var flat_delta := Vector3(delta.x, 0.0, delta.z)
    var road_length := flat_delta.length()
    if road_length < 0.1:
        return

    var midpoint := (start + finish) * 0.5
    var angle := atan2(flat_delta.x, flat_delta.z)
    var segment_count := maxi(1, int(ceil(road_length / 8.0)))
    var segment_length := road_length / float(segment_count)
    var earth_material := _city_material(Color(0.39, 0.30, 0.20))
    var rut_material := _city_material(Color(0.29, 0.23, 0.17))
    var stone_material := _city_material(Color(0.48, 0.44, 0.37))

    for segment_index in range(segment_count):
        var t := (float(segment_index) + 0.5) / float(segment_count)
        var segment_center := start.lerp(finish, t)
        var track := StaticBody3D.new()
        track.name = "RuralDirtRoadSegment"
        track.position = Vector3(segment_center.x, segment_center.y - 0.08, segment_center.z)
        track.rotation.y = angle

        var bed_mesh := BoxMesh.new()
        bed_mesh.size = Vector3(width, 0.13, segment_length + 0.10)
        var bed := MeshInstance3D.new()
        bed.mesh = bed_mesh
        bed.material_override = earth_material
        track.add_child(bed)

        for rut_side in [-1.0, 1.0]:
            var rut_mesh := BoxMesh.new()
            rut_mesh.size = Vector3(0.24, 0.025, segment_length * 0.82)
            var rut := MeshInstance3D.new()
            rut.mesh = rut_mesh
            rut.position = Vector3(rut_side * width * 0.23, 0.075, 0.0)
            rut.material_override = rut_material
            track.add_child(rut)

        # A few small embedded stones add variation without heavy geometry.
        if segment_index % 2 == 0:
            var stone_mesh := BoxMesh.new()
            stone_mesh.size = Vector3(0.28, 0.07, 0.22)
            var stone := MeshInstance3D.new()
            stone.mesh = stone_mesh
            stone.position = Vector3(0.0, 0.075, -segment_length * 0.22)
            stone.rotation.y = float(segment_index) * 0.37
            stone.material_override = stone_material
            track.add_child(stone)

        var collision := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = Vector3(width, 0.32, segment_length + 0.12)
        collision.shape = shape
        track.add_child(collision)
        add_child(track)


func _make_village_house(center: Vector3, dimensions: Vector3, facade: Color, settlement_name: String, index: int, is_shop: bool) -> void:
    var house := StaticBody3D.new()
    house.name = "VillageShop" if is_shop else "VillageHouse"
    house.position = center + Vector3(0.0, dimensions.y * 0.5, 0.0)

    var body_mesh := BoxMesh.new()
    body_mesh.size = dimensions
    var body := MeshInstance3D.new()
    body.mesh = body_mesh
    body.material_override = _city_material(facade)
    house.add_child(body)
    _add_facade_surface_details(house, dimensions, facade, index)

    var collision := CollisionShape3D.new()
    var shape := BoxShape3D.new()
    shape.size = dimensions
    collision.shape = shape
    house.add_child(collision)

    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(dimensions.x + 0.7, 0.45, dimensions.z + 0.7)
    var roof := MeshInstance3D.new()
    roof.mesh = roof_mesh
    roof.position.y = dimensions.y * 0.5 + 0.23
    roof.material_override = _city_material(Color(0.38, 0.34, 0.29))
    house.add_child(roof)

    var window_mesh := BoxMesh.new()
    window_mesh.size = Vector3(2.0, 1.35, 0.12)
    var window := MeshInstance3D.new()
    window.mesh = window_mesh
    window.position = Vector3(0.0, 0.6, -dimensions.z * 0.5 - 0.08)
    window.material_override = _city_material(Color(0.13, 0.27, 0.35))
    house.add_child(window)

    # Traditional stepped-stone facade details inspired by Hawraman villages.
    var stone_material := _city_material(Color(0.48, 0.45, 0.39))
    for course in range(3):
        var stone_band := MeshInstance3D.new()
        var band_mesh := BoxMesh.new()
        band_mesh.size = Vector3(dimensions.x + 0.12, 0.22, 0.16)
        stone_band.mesh = band_mesh
        stone_band.position = Vector3(0.0, -dimensions.y * 0.5 + 0.45 + float(course) * 0.72, -dimensions.z * 0.5 - 0.09)
        stone_band.material_override = stone_material
        house.add_child(stone_band)

    var door := MeshInstance3D.new()
    var door_mesh := BoxMesh.new()
    door_mesh.size = Vector3(1.35, 2.35, 0.16)
    door.mesh = door_mesh
    door.position = Vector3(-dimensions.x * 0.27, -dimensions.y * 0.5 + 1.18, -dimensions.z * 0.5 - 0.11)
    door.material_override = _city_material(Color(0.28, 0.19, 0.12))
    house.add_child(door)

    var lintel := MeshInstance3D.new()
    var lintel_mesh := BoxMesh.new()
    lintel_mesh.size = Vector3(1.7, 0.22, 0.24)
    lintel.mesh = lintel_mesh
    lintel.position = door.position + Vector3(0.0, 1.28, -0.02)
    lintel.material_override = stone_material
    house.add_child(lintel)

    # Flat usable rooftop terrace with a low parapet wall.
    var parapet_material := _city_material(Color(0.61, 0.57, 0.49))
    for side in range(4):
        var parapet := MeshInstance3D.new()
        var parapet_mesh := BoxMesh.new()
        if side < 2:
            parapet_mesh.size = Vector3(dimensions.x + 0.5, 0.8, 0.22)
            parapet.position = Vector3(0.0, dimensions.y * 0.5 + 0.84, (-1.0 if side == 0 else 1.0) * (dimensions.z * 0.5 + 0.08))
        else:
            parapet_mesh.size = Vector3(0.22, 0.8, dimensions.z + 0.5)
            parapet.position = Vector3((-1.0 if side == 2 else 1.0) * (dimensions.x * 0.5 + 0.08), dimensions.y * 0.5 + 0.84, 0.0)
        parapet.mesh = parapet_mesh
        parapet.material_override = parapet_material
        house.add_child(parapet)

    # Short stone entrance steps.
    for step_index in range(3):
        var step := MeshInstance3D.new()
        var step_mesh := BoxMesh.new()
        step_mesh.size = Vector3(1.8, 0.18, 0.42)
        step.mesh = step_mesh
        step.position = door.position + Vector3(0.0, -1.05 - float(step_index) * 0.16, -0.28 - float(step_index) * 0.34)
        step.material_override = stone_material
        house.add_child(step)

    # Irregular dry-stone masonry blocks on the front and side elevations.
    var block_materials: Array[Material] = [
        _city_material(Color(0.55, 0.51, 0.44)),
        _city_material(Color(0.43, 0.41, 0.36)),
        _city_material(Color(0.63, 0.59, 0.51))
    ]
    for row in range(3):
        var block_count := maxi(2, int(dimensions.x / 1.15))
        for block_index in range(block_count):
            var block := MeshInstance3D.new()
            var block_mesh := BoxMesh.new()
            var block_width := dimensions.x / float(block_count) * 0.82
            block_mesh.size = Vector3(block_width, 0.28, 0.13)
            block.mesh = block_mesh
            var stagger := 0.5 if row % 2 == 1 else 0.0
            block.position = Vector3(
                -dimensions.x * 0.5 + (float(block_index) + 0.5 + stagger * 0.2) * dimensions.x / float(block_count),
                -dimensions.y * 0.5 + 0.72 + float(row) * 0.82,
                -dimensions.z * 0.5 - 0.17
            )
            block.material_override = block_materials[(block_index + row) % block_materials.size()]
            house.add_child(block)

    # Heavy corner stones emphasize the thick local stone-wall construction.
    for corner_x in [-1.0, 1.0]:
        for corner_z in [-1.0, 1.0]:
            for row in range(3):
                var corner_stone := MeshInstance3D.new()
                var corner_mesh := BoxMesh.new()
                corner_mesh.size = Vector3(0.38, 0.58, 0.38)
                corner_stone.mesh = corner_mesh
                corner_stone.position = Vector3(
                    corner_x * (dimensions.x * 0.5 - 0.12),
                    -dimensions.y * 0.5 + 0.42 + float(row) * 0.78,
                    corner_z * (dimensions.z * 0.5 - 0.12)
                )
                corner_stone.material_override = block_materials[(row + int(corner_x + corner_z + 2.0)) % block_materials.size()]
                house.add_child(corner_stone)

    # Timber lintel detail and recessed dark window opening.
    var timber_material := _city_material(Color(0.25, 0.17, 0.11))
    var window_frame := MeshInstance3D.new()
    var frame_mesh := BoxMesh.new()
    frame_mesh.size = Vector3(2.22, 1.58, 0.18)
    window_frame.mesh = frame_mesh
    window_frame.position = window.position + Vector3(0.0, 0.0, 0.035)
    window_frame.material_override = stone_material
    house.add_child(window_frame)
    var timber_lintel := MeshInstance3D.new()
    var timber_mesh := BoxMesh.new()
    timber_mesh.size = Vector3(1.82, 0.14, 0.2)
    timber_lintel.mesh = timber_mesh
    timber_lintel.position = door.position + Vector3(0.0, 1.42, 0.02)
    timber_lintel.material_override = timber_material
    house.add_child(timber_lintel)

    # Flat roof terrace surface and timber edge beams.
    var terrace_mesh := BoxMesh.new()
    terrace_mesh.size = Vector3(dimensions.x + 0.45, 0.12, dimensions.z + 0.45)
    var terrace := MeshInstance3D.new()
    terrace.mesh = terrace_mesh
    terrace.position.y = dimensions.y * 0.5 + 0.48
    terrace.material_override = _city_material(Color(0.52, 0.48, 0.41))
    house.add_child(terrace)
    for beam_side in [-1.0, 1.0]:
        var beam := MeshInstance3D.new()
        var beam_mesh := BoxMesh.new()
        beam_mesh.size = Vector3(dimensions.x + 0.35, 0.12, 0.16)
        beam.mesh = beam_mesh
        beam.position = Vector3(0.0, dimensions.y * 0.5 + 0.34, beam_side * (dimensions.z * 0.5 + 0.10))
        beam.material_override = timber_material
        house.add_child(beam)

    if is_shop:
        var shop_sign := Label3D.new()
        shop_sign.text = "فروشگاه"
        shop_sign.font_size = 18
        shop_sign.position = Vector3(0.0, 1.9, -dimensions.z * 0.5 - 0.15)
        shop_sign.modulate = Color(1.0, 0.93, 0.75)
        house.add_child(shop_sign)

    add_child(house)


# Shared facade pass: doors, balconies, trim, stairs and rooftop details.
func _add_architecture_details() -> void:
    var wall_trim := _city_material(Color(0.88, 0.82, 0.70))
    var dark_trim := _city_material(Color(0.25, 0.22, 0.19))
    var door_material := _city_material(Color(0.27, 0.18, 0.12))
    var metal_material := _city_material(Color(0.20, 0.23, 0.24))
    var glass_material := _city_material(Color(0.10, 0.23, 0.31))
    var ac_material := _city_material(Color(0.72, 0.74, 0.72))

    for building in get_children():
        if not building is StaticBody3D:
            continue
        var building_name := str(building.name)
        if not (building_name.contains("House") or building_name.contains("Shop")):
            continue

        var collision: CollisionShape3D = null
        for child in building.get_children():
            if child is CollisionShape3D and child.shape is BoxShape3D:
                collision = child
                break
        if collision == null:
            continue

        var dimensions: Vector3 = (collision.shape as BoxShape3D).size
        var front_z := -dimensions.z * 0.5 - 0.16
        var front_y := -dimensions.y * 0.5

        # A clearly visible front door and small entrance landing.
        _add_building_box(building, Vector3(2.0, 3.2, 0.16), Vector3(0.0, front_y + 1.6, front_z), door_material)
        _add_building_box(building, Vector3(2.45, 0.18, 1.0), Vector3(0.0, front_y + 0.08, front_z - 0.45), dark_trim)

        # Decorative horizontal floor bands make multi-storey facades read better.
        if dimensions.y > 7.0:
            _add_building_box(building, Vector3(dimensions.x + 0.25, 0.22, 0.22), Vector3(0.0, 0.0, front_z), wall_trim)
            var balcony_y := 1.65
            _add_building_box(building, Vector3(minf(dimensions.x * 0.68, 10.0), 0.18, 1.3), Vector3(0.0, balcony_y - 0.75, front_z - 0.72), dark_trim)
            _add_building_box(building, Vector3(minf(dimensions.x * 0.68, 10.0), 0.12, 0.12), Vector3(0.0, balcony_y + 0.15, front_z - 1.25), metal_material)
            for rail_x in [-3.8, -1.9, 0.0, 1.9, 3.8]:
                if absf(rail_x) < dimensions.x * 0.34:
                    _add_building_box(building, Vector3(0.10, 0.9, 0.10), Vector3(rail_x, balcony_y - 0.3, front_z - 1.25), metal_material)

        # Small wall-mounted air-conditioning unit and paired facade lamps.
        _add_building_box(building, Vector3(1.25, 0.65, 0.55), Vector3(dimensions.x * 0.34, 1.0, front_z - 0.28), ac_material)
        for lamp_x in [-dimensions.x * 0.34, dimensions.x * 0.34]:
            _add_building_box(building, Vector3(0.18, 0.48, 0.18), Vector3(lamp_x, 2.7, front_z - 0.2), wall_trim)

        # A second pair of upper windows for taller homes.
        if dimensions.y > 6.5:
            for window_x in [-dimensions.x * 0.24, dimensions.x * 0.24]:
                _add_building_box(building, Vector3(2.4, 1.55, 0.14), Vector3(window_x, 2.0, front_z - 0.12), glass_material)
                _add_building_box(building, Vector3(2.55, 0.12, 0.25), Vector3(window_x, 1.18, front_z - 0.18), wall_trim)

func _add_building_box(parent: Node3D, size: Vector3, local_position: Vector3, material: Material) -> void:
    var detail := MeshInstance3D.new()
    var mesh := BoxMesh.new()
    mesh.size = size
    detail.mesh = mesh
    detail.position = local_position
    detail.material_override = material
    parent.add_child(detail)


# Small commercial squares and distinct public-service storefronts in the four towns.
func _build_commercial_centers() -> void:
    _build_commercial_hub(Vector3(38.0, 0.0, 38.0), "جوانرود", ["بازار مرکزی", "داروخانه", "بانک", "کافه"])
    _build_commercial_hub(Vector3(-218.0, 0.0, -220.0), "پاوه", ["بازار پاوه", "سوغات", "نانوایی", "کافه"])
    _build_commercial_hub(Vector3(300.0, 0.0, 300.0), "روانسر", ["مرکز خرید", "داروخانه", "بانک", "سوپرمارکت"])
    _build_commercial_hub(Vector3(-340.0, 0.0, 205.0), "ثلاث باباجانی", ["بازار", "نانوایی", "فروشگاه", "خدمات"])

func _build_commercial_hub(center: Vector3, town_name: String, shop_names: Array) -> void:
    var plaza := StaticBody3D.new()
    plaza.name = "CommercialPlaza"
    plaza.position = center + Vector3(0.0, -0.18, 0.0)

    var plaza_mesh := BoxMesh.new()
    plaza_mesh.size = Vector3(76.0, 0.28, 54.0)
    var plaza_surface := MeshInstance3D.new()
    plaza_surface.mesh = plaza_mesh
    plaza_surface.material_override = _city_material(Color(0.52, 0.51, 0.46))
    plaza.add_child(plaza_surface)

    var plaza_collision := CollisionShape3D.new()
    var plaza_shape := BoxShape3D.new()
    plaza_shape.size = plaza_mesh.size
    plaza_collision.shape = plaza_shape
    plaza.add_child(plaza_collision)
    add_child(plaza)

    var offsets := [
        Vector3(-25.0, 0.0, -12.0),
        Vector3(-8.0, 0.0, -12.0),
        Vector3(9.0, 0.0, -12.0),
        Vector3(26.0, 0.0, -12.0)
    ]
    for i in range(shop_names.size()):
        _make_commercial_shop(
            center + offsets[i],
            str(shop_names[i]),
            town_name,
            i
        )

    var plaza_sign := Label3D.new()
    plaza_sign.text = "مرکز خدمات و خرید " + town_name
    plaza_sign.font_size = 34
    plaza_sign.position = center + Vector3(0.0, 9.0, -27.0)
    plaza_sign.modulate = Color(1.0, 0.9, 0.62)
    plaza_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    add_child(plaza_sign)

func _make_commercial_shop(center: Vector3, shop_name: String, town_name: String, index: int) -> void:
    var shop := StaticBody3D.new()
    shop.name = "Commercial_" + shop_name
    shop.position = center + Vector3(0.0, 4.0, 0.0)

    var wall_colors := [
        Color(0.78, 0.70, 0.59),
        Color(0.70, 0.73, 0.69),
        Color(0.78, 0.75, 0.65),
        Color(0.68, 0.67, 0.61)
    ]
    var body_mesh := BoxMesh.new()
    body_mesh.size = Vector3(15.0, 8.0, 12.0)
    var body := MeshInstance3D.new()
    body.mesh = body_mesh
    body.material_override = _city_material(wall_colors[index % wall_colors.size()])
    shop.add_child(body)

    var collision := CollisionShape3D.new()
    var collision_shape := BoxShape3D.new()
    collision_shape.size = body_mesh.size
    collision.shape = collision_shape
    shop.add_child(collision)

    # Shopfront glazing and entrance.
    _add_building_box(shop, Vector3(5.2, 3.2, 0.18), Vector3(-3.2, -0.7, -6.1), _city_material(Color(0.10, 0.25, 0.33)))
    _add_building_box(shop, Vector3(2.2, 3.2, 0.2), Vector3(3.0, -0.7, -6.15), _city_material(Color(0.26, 0.17, 0.11)))
    _add_building_box(shop, Vector3(12.0, 0.65, 2.0), Vector3(0.0, -1.0, -7.0), _city_material(Color(0.58, 0.22, 0.14)))
    _add_building_box(shop, Vector3(15.6, 0.45, 12.6), Vector3(0.0, 4.25, 0.0), _city_material(Color(0.34, 0.30, 0.26)))

    var sign := Label3D.new()
    sign.text = shop_name
    sign.font_size = 24
    sign.position = Vector3(0.0, 2.1, -6.3)
    sign.modulate = Color(1.0, 0.95, 0.78)
    shop.add_child(sign)

    # Two outdoor display stands, kept clear of the doorway.
    for side in [-1.0, 1.0]:
        var display := MeshInstance3D.new()
        var display_mesh := BoxMesh.new()
        display_mesh.size = Vector3(1.8, 1.1, 0.9)
        display.mesh = display_mesh
        display.position = Vector3(side * 5.3, -3.0, -7.2)
        display.material_override = _city_material(Color(0.35, 0.39, 0.33))
        shop.add_child(display)

    add_child(shop)


# Initial Persian road-sign set for the regional towns and mountain routes.
func _build_traffic_signs() -> void:
    var sign_points := [
        [Vector3(24.0, 0.0, 12.0), "جوانرود", "۳۰"],
        [Vector3(-232.0, 0.0, -245.0), "پاوه", "۴۰"],
        [Vector3(280.0, 0.0, 278.0), "روانسر", "۴۰"],
        [Vector3(-356.0, 0.0, 180.0), "ثلاث باباجانی", "۳۰"],
        [Vector3(-80.0, 0.0, -90.0), "پاوه ←", "۶۰"],
        [Vector3(150.0, 0.0, 150.0), "جوانرود ←", "۶۰"],
        [Vector3(-180.0, 0.0, 110.0), "اورامانات", "۴۰"]
    ]
    for entry in sign_points:
        _add_road_sign(entry[0], str(entry[1]), str(entry[2]))

    _add_warning_sign(Vector3(-115.0, 0.0, -130.0), "پیچ خطرناک")
    _add_warning_sign(Vector3(185.0, 0.0, 190.0), "شیب تند")


func _add_road_sign(world_position: Vector3, destination: String, speed_text: String) -> void:
    var sign_root := Node3D.new()
    sign_root.name = "PersianRoadSign"
    sign_root.position = world_position

    var pole := MeshInstance3D.new()
    var pole_mesh := CylinderMesh.new()
    pole_mesh.top_radius = 0.09
    pole_mesh.bottom_radius = 0.13
    pole_mesh.height = 3.6
    pole.mesh = pole_mesh
    pole.position.y = 1.8
    pole.material_override = _city_material(Color(0.35, 0.37, 0.39))
    sign_root.add_child(pole)

    var board := MeshInstance3D.new()
    var board_mesh := BoxMesh.new()
    board_mesh.size = Vector3(3.8, 1.35, 0.16)
    board.mesh = board_mesh
    board.position = Vector3(0.0, 3.25, 0.0)
    board.material_override = _city_material(Color(0.08, 0.34, 0.20))
    sign_root.add_child(board)

    var label := Label3D.new()
    label.text = destination
    label.font_size = 30
    label.position = Vector3(0.0, 3.25, -0.11)
    label.modulate = Color(1.0, 1.0, 1.0)
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sign_root.add_child(label)

    var speed_board := MeshInstance3D.new()
    var speed_mesh := CylinderMesh.new()
    speed_mesh.top_radius = 0.58
    speed_mesh.bottom_radius = 0.58
    speed_mesh.height = 0.12
    speed_board.mesh = speed_mesh
    speed_board.position = Vector3(0.0, 4.65, 0.0)
    speed_board.material_override = _city_material(Color(0.88, 0.12, 0.10))
    sign_root.add_child(speed_board)

    var speed_label := Label3D.new()
    speed_label.text = speed_text
    speed_label.font_size = 22
    speed_label.position = Vector3(0.0, 4.65, -0.09)
    speed_label.modulate = Color(1.0, 1.0, 1.0)
    speed_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sign_root.add_child(speed_label)
    add_child(sign_root)


func _add_warning_sign(world_position: Vector3, warning_text: String) -> void:
    var sign_root := Node3D.new()
    sign_root.name = "MountainWarningSign"
    sign_root.position = world_position

    var pole := MeshInstance3D.new()
    var pole_mesh := CylinderMesh.new()
    pole_mesh.top_radius = 0.08
    pole_mesh.bottom_radius = 0.12
    pole_mesh.height = 2.8
    pole.mesh = pole_mesh
    pole.position.y = 1.4
    pole.material_override = _city_material(Color(0.35, 0.37, 0.39))
    sign_root.add_child(pole)

    var board := MeshInstance3D.new()
    var board_mesh := BoxMesh.new()
    board_mesh.size = Vector3(2.8, 1.2, 0.14)
    board.mesh = board_mesh
    board.position.y = 2.55
    board.material_override = _city_material(Color(0.88, 0.72, 0.08))
    sign_root.add_child(board)

    var label := Label3D.new()
    label.text = warning_text
    label.font_size = 24
    label.position = Vector3(0.0, 2.55, -0.1)
    label.modulate = Color(0.12, 0.12, 0.12)
    label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    sign_root.add_child(label)
    add_child(sign_root)


# Basic three-aspect traffic signals at selected town intersections.
func _build_traffic_lights() -> void:
    var intersections := [
        Vector3(12.0, 0.0, 28.0),
        Vector3(-226.0, 0.0, -218.0),
        Vector3(292.0, 0.0, 286.0),
        Vector3(-348.0, 0.0, 194.0)
    ]
    for intersection in intersections:
        _add_traffic_signal(intersection, 0.0)
        _add_traffic_signal(intersection + Vector3(0.0, 0.0, 8.0), 180.0)


func _add_traffic_signal(world_position: Vector3, facing_degrees: float) -> void:
    var signal_root := Node3D.new()
    signal_root.name = "TrafficSignal"
    signal_root.position = world_position
    signal_root.rotation_degrees.y = facing_degrees
    signal_root.add_to_group("animated_traffic_signals")
    signal_root.set_meta("phase_offset", randf_range(0.0, 8.0))

    var pole := MeshInstance3D.new()
    var pole_mesh := CylinderMesh.new()
    pole_mesh.top_radius = 0.09
    pole_mesh.bottom_radius = 0.13
    pole_mesh.height = 5.0
    pole.mesh = pole_mesh
    pole.position.y = 2.5
    pole.material_override = _city_material(Color(0.20, 0.22, 0.23))
    signal_root.add_child(pole)

    var housing := MeshInstance3D.new()
    var housing_mesh := BoxMesh.new()
    housing_mesh.size = Vector3(0.9, 2.5, 0.65)
    housing.mesh = housing_mesh
    housing.position = Vector3(0.0, 4.5, -0.48)
    housing.material_override = _city_material(Color(0.12, 0.13, 0.14))
    signal_root.add_child(housing)

    var lamp_colors := [
        Color(0.95, 0.08, 0.06),
        Color(0.98, 0.68, 0.04),
        Color(0.08, 0.78, 0.18)
    ]
    for i in range(3):
        var lamp := MeshInstance3D.new()
        var lamp_mesh := SphereMesh.new()
        lamp_mesh.radius = 0.27
        lamp_mesh.height = 0.54
        lamp.mesh = lamp_mesh
        lamp.position = Vector3(0.0, 5.25 - float(i) * 0.75, -0.86)
        lamp.name = ["TrafficLampRed", "TrafficLampYellow", "TrafficLampGreen"][i]
        lamp.material_override = _city_material(lamp_colors[i])
        signal_root.add_child(lamp)

    add_child(signal_root)


const TRAFFIC_VEHICLE_SCRIPT = preload("res://scripts/traffic_vehicle.gd")

# Light mobile-friendly traffic loops on selected regional roads.
func _spawn_regional_traffic() -> void:
    var routes := [
        [Vector3(-18.0, 0.5, 5.0), Vector3(18.0, 0.5, 5.0), Vector3(18.0, 0.5, 42.0), Vector3(-18.0, 0.5, 42.0)],
        [Vector3(-260.0, 0.5, -250.0), Vector3(-205.0, 0.5, -250.0), Vector3(-205.0, 0.5, -190.0), Vector3(-260.0, 0.5, -190.0)],
        [Vector3(260.0, 0.5, 260.0), Vector3(320.0, 0.5, 260.0), Vector3(320.0, 0.5, 320.0), Vector3(260.0, 0.5, 320.0)],
        [Vector3(-370.0, 0.5, 170.0), Vector3(-315.0, 0.5, 170.0), Vector3(-315.0, 0.5, 220.0), Vector3(-370.0, 0.5, 220.0)]
    ]
    for route_index in range(routes.size()):
        for car_index in range(2):
            var traffic_car := CharacterBody3D.new()
            traffic_car.set_script(TRAFFIC_VEHICLE_SCRIPT)
            traffic_car.name = "RegionalTrafficCar"
            traffic_car.position = routes[route_index][0] + Vector3(float(car_index) * 7.0, 0.0, float(car_index) * 5.0)
            traffic_car.set("route_points", routes[route_index])
            traffic_car.set("cruise_speed", 7.0 + float((route_index + car_index) % 3) * 1.5)
            var traffic_colors := [Color(0.72, 0.08, 0.06), Color(0.82, 0.82, 0.78), Color(0.12, 0.16, 0.20), Color(0.12, 0.32, 0.68)]
            traffic_car.set("paint_color", traffic_colors[(route_index + car_index) % traffic_colors.size()])
            add_child(traffic_car)


const PEDESTRIAN_SCRIPT = preload("res://scripts/pedestrian.gd")

# Small pedestrian groups on illustrative sidewalks in the regional towns.
func _spawn_regional_pedestrians() -> void:
    var walking_routes := [
        [Vector3(-12.0, 0.2, 18.0), Vector3(-12.0, 0.2, 34.0), Vector3(-5.0, 0.2, 34.0), Vector3(-5.0, 0.2, 18.0)],
        [Vector3(-270.0, 0.2, -238.0), Vector3(-270.0, 0.2, -205.0), Vector3(-263.0, 0.2, -205.0), Vector3(-263.0, 0.2, -238.0)],
        [Vector3(250.0, 0.2, 270.0), Vector3(250.0, 0.2, 305.0), Vector3(258.0, 0.2, 305.0), Vector3(258.0, 0.2, 270.0)],
        [Vector3(-380.0, 0.2, 180.0), Vector3(-380.0, 0.2, 210.0), Vector3(-372.0, 0.2, 210.0), Vector3(-372.0, 0.2, 180.0)]
    ]
    var clothing_colors := [
        Color(0.18, 0.32, 0.58),
        Color(0.42, 0.22, 0.16),
        Color(0.22, 0.38, 0.25),
        Color(0.42, 0.39, 0.32)
    ]
    for route_index in range(walking_routes.size()):
        for person_index in range(3):
            var pedestrian := CharacterBody3D.new()
            pedestrian.set_script(PEDESTRIAN_SCRIPT)
            pedestrian.name = "RegionalPedestrian"
            pedestrian.position = walking_routes[route_index][0] + Vector3(float(person_index) * 1.8, 0.0, float(person_index) * 1.2)
            pedestrian.set("walk_points", walking_routes[route_index])
            pedestrian.set("walk_speed", 1.0 + float(person_index) * 0.12)
            pedestrian.set("clothing_color", clothing_colors[(route_index + person_index) % clothing_colors.size()])
            add_child(pedestrian)


# Basic regional fuel stations with pumps, canopy, shop and Persian signs.
func _build_regional_fuel_stations() -> void:
    var stations := [
        {"name": "جوانرود - پمپ بنزین", "position": Vector3(38.0, 0.0, 18.0)},
        {"name": "پاوه - جایگاه سوخت", "position": Vector3(-285.0, 0.0, -175.0)},
        {"name": "روانسر - پمپ بنزین", "position": Vector3(330.0, 0.0, 250.0)},
        {"name": "ثلاث باباجانی - جایگاه سوخت", "position": Vector3(-395.0, 0.0, 235.0)}
    ]
    for station in stations:
        _add_fuel_station(station["name"], station["position"])


func _add_fuel_station(station_name: String, world_position: Vector3) -> void:
    var root := Node3D.new()
    root.name = "RegionalFuelStation"
    root.add_to_group("fuel_stations")
    root.position = world_position

    var concrete := _city_material(Color(0.48, 0.49, 0.47))
    var canopy_mat := _city_material(Color(0.86, 0.86, 0.82))
    var red := _city_material(Color(0.82, 0.10, 0.07))
    var white := _city_material(Color(0.92, 0.92, 0.88))
    var dark := _city_material(Color(0.16, 0.18, 0.19))

    var forecourt := MeshInstance3D.new()
    var forecourt_mesh := BoxMesh.new()
    forecourt_mesh.size = Vector3(25.0, 0.18, 19.0)
    forecourt.mesh = forecourt_mesh
    forecourt.position = Vector3(0.0, 0.09, 0.0)
    forecourt.material_override = concrete
    root.add_child(forecourt)

    var canopy := MeshInstance3D.new()
    var canopy_mesh := BoxMesh.new()
    canopy_mesh.size = Vector3(18.0, 0.55, 10.0)
    canopy.mesh = canopy_mesh
    canopy.position = Vector3(0.0, 4.1, -1.0)
    canopy.material_override = canopy_mat
    root.add_child(canopy)

    for x in [-7.5, 7.5]:
        for z in [-4.5, 2.5]:
            var column := MeshInstance3D.new()
            var column_mesh := BoxMesh.new()
            column_mesh.size = Vector3(0.45, 4.0, 0.45)
            column.mesh = column_mesh
            column.position = Vector3(x, 2.0, z)
            column.material_override = red
            root.add_child(column)

    for pump_index in range(3):
        var pump_root := Node3D.new()
        pump_root.position = Vector3(-5.0 + float(pump_index) * 5.0, 0.0, -1.0)
        root.add_child(pump_root)

        var base := MeshInstance3D.new()
        var base_mesh := BoxMesh.new()
        base_mesh.size = Vector3(1.0, 1.55, 0.8)
        base.mesh = base_mesh
        base.position.y = 0.95
        base.material_override = white
        pump_root.add_child(base)

        var display := MeshInstance3D.new()
        var display_mesh := BoxMesh.new()
        display_mesh.size = Vector3(0.68, 0.38, 0.08)
        display.mesh = display_mesh
        display.position = Vector3(0.0, 1.25, -0.44)
        display.material_override = dark
        pump_root.add_child(display)

        var hose := MeshInstance3D.new()
        var hose_mesh := CylinderMesh.new()
        hose_mesh.top_radius = 0.035
        hose_mesh.bottom_radius = 0.035
        hose_mesh.height = 0.9
        hose.mesh = hose_mesh
        hose.position = Vector3(0.48, 0.95, 0.0)
        hose.material_override = dark
        pump_root.add_child(hose)

        var nozzle := MeshInstance3D.new()
        var nozzle_mesh := BoxMesh.new()
        nozzle_mesh.size = Vector3(0.12, 0.32, 0.12)
        nozzle.mesh = nozzle_mesh
        nozzle.position = Vector3(0.48, 1.48, -0.08)
        nozzle.material_override = dark
        pump_root.add_child(nozzle)

    var shop := MeshInstance3D.new()
    var shop_mesh := BoxMesh.new()
    shop_mesh.size = Vector3(6.0, 3.2, 4.0)
    shop.mesh = shop_mesh
    shop.position = Vector3(0.0, 1.6, -7.0)
    shop.material_override = _city_material(Color(0.77, 0.72, 0.60))
    root.add_child(shop)

    var shop_window := MeshInstance3D.new()
    var window_mesh := BoxMesh.new()
    window_mesh.size = Vector3(2.2, 1.1, 0.08)
    shop_window.mesh = window_mesh
    shop_window.position = Vector3(0.0, 1.9, -4.94)
    shop_window.material_override = _city_material(Color(0.22, 0.48, 0.62))
    root.add_child(shop_window)

    var sign := Label3D.new()
    sign.text = station_name
    sign.font_size = 30
    sign.position = Vector3(0.0, 5.0, -6.0)
    sign.modulate = Color(0.9, 0.12, 0.08)
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    root.add_child(sign)

    add_child(root)


# Basic regional vehicle repair garages.
func _build_regional_repair_shops() -> void:
    var garages := [
        {"name": "تعمیرگاه خودرو جوانرود", "position": Vector3(58.0, 0.0, 34.0)},
        {"name": "تعمیرگاه پاوه", "position": Vector3(-305.0, 0.0, -155.0)},
        {"name": "تعمیرگاه روانسر", "position": Vector3(350.0, 0.0, 275.0)},
        {"name": "تعمیرگاه ثلاث باباجانی", "position": Vector3(-415.0, 0.0, 255.0)}
    ]
    for garage in garages:
        _add_repair_garage(garage["name"], garage["position"])


func _add_repair_garage(garage_name: String, world_position: Vector3) -> void:
    var root := Node3D.new()
    root.name = "RegionalRepairGarage"
    root.add_to_group("repair_garages")
    root.position = world_position

    var wall_mat := _city_material(Color(0.66, 0.68, 0.67))
    var roof_mat := _city_material(Color(0.20, 0.24, 0.27))
    var trim_mat := _city_material(Color(0.88, 0.16, 0.08))
    var floor_mat := _city_material(Color(0.38, 0.40, 0.40))

    var floor := MeshInstance3D.new()
    var floor_mesh := BoxMesh.new()
    floor_mesh.size = Vector3(16.0, 0.18, 13.0)
    floor.mesh = floor_mesh
    floor.position.y = 0.09
    floor.material_override = floor_mat
    root.add_child(floor)

    var back_wall := MeshInstance3D.new()
    var back_mesh := BoxMesh.new()
    back_mesh.size = Vector3(15.0, 5.0, 0.45)
    back_wall.mesh = back_mesh
    back_wall.position = Vector3(0.0, 2.5, -5.7)
    back_wall.material_override = wall_mat
    root.add_child(back_wall)

    for x in [-7.3, 7.3]:
        var side_wall := MeshInstance3D.new()
        var side_mesh := BoxMesh.new()
        side_mesh.size = Vector3(0.45, 5.0, 11.0)
        side_wall.mesh = side_mesh
        side_wall.position = Vector3(x, 2.5, -0.2)
        side_wall.material_override = wall_mat
        root.add_child(side_wall)

    var roof := MeshInstance3D.new()
    var roof_mesh := BoxMesh.new()
    roof_mesh.size = Vector3(16.0, 0.45, 13.0)
    roof.mesh = roof_mesh
    roof.position = Vector3(0.0, 5.1, 0.0)
    roof.material_override = roof_mat
    root.add_child(roof)

    var fascia := MeshInstance3D.new()
    var fascia_mesh := BoxMesh.new()
    fascia_mesh.size = Vector3(16.0, 0.55, 0.35)
    fascia.mesh = fascia_mesh
    fascia.position = Vector3(0.0, 4.65, 6.35)
    fascia.material_override = trim_mat
    root.add_child(fascia)

    for x in [-5.0, 5.0]:
        var lift_post := MeshInstance3D.new()
        var post_mesh := BoxMesh.new()
        post_mesh.size = Vector3(0.18, 1.8, 0.18)
        lift_post.mesh = post_mesh
        lift_post.position = Vector3(x, 0.9, 0.0)
        lift_post.material_override = trim_mat
        root.add_child(lift_post)

    var lift_beam := MeshInstance3D.new()
    var beam_mesh := BoxMesh.new()
    beam_mesh.size = Vector3(10.2, 0.18, 0.2)
    lift_beam.mesh = beam_mesh
    lift_beam.position = Vector3(0.0, 1.75, 0.0)
    lift_beam.material_override = trim_mat
    root.add_child(lift_beam)

    var workbench := MeshInstance3D.new()
    var bench_mesh := BoxMesh.new()
    bench_mesh.size = Vector3(3.0, 0.9, 0.8)
    workbench.mesh = bench_mesh
    workbench.position = Vector3(-5.4, 0.55, -4.6)
    workbench.material_override = _city_material(Color(0.25, 0.27, 0.28))
    root.add_child(workbench)

    var sign := Label3D.new()
    sign.text = garage_name
    sign.font_size = 28
    sign.position = Vector3(0.0, 5.7, 6.5)
    sign.modulate = Color(1.0, 1.0, 1.0)
    sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    root.add_child(sign)

    add_child(root)


var mission_active := false
var mission_completed := 0
var mission_target := Vector3.ZERO
var mission_reward := 500
var mission_label: Label
var mission_root: CanvasLayer
var mission_time_left := 0.0
var mission_time_limit := 0.0
var mission_title := ""
var mission_description := ""

func _setup_mission_system() -> void:
    mission_root = CanvasLayer.new()
    mission_root.name = "MissionUI"
    mission_label = Label.new()
    mission_label.text = "ماموریت: آماده"
    mission_label.position = Vector2(18.0, 170.0)
    mission_label.add_theme_font_size_override("font_size", 22)
    mission_label.add_theme_color_override("font_color", Color(1.0, 1.0, 0.85))
    mission_root.add_child(mission_label)
    add_child(mission_root)

func start_delivery_mission() -> bool:
    if mission_active:
        return false
    var missions := [
        {"title": "تحویل بار", "name": "بازار جوانرود", "position": Vector3(24.0, 0.0, 92.0), "time": 210.0, "reward": 650},
        {"title": "سفر بین‌شهری", "name": "مرکز پاوه", "position": Vector3(-230.0, 0.0, -180.0), "time": 360.0, "reward": 1100},
        {"title": "رساندن سفارش", "name": "بازار روانسر", "position": Vector3(280.0, 0.0, 285.0), "time": 260.0, "reward": 850},
        {"title": "رانندگی زمان‌دار", "name": "مرکز ثلاث باباجانی", "position": Vector3(-355.0, 0.0, 205.0), "time": 330.0, "reward": 1000},
        {"title": "گشت منطقه‌ای", "name": "مقصد گشت جوانرود", "position": Vector3(-42.0, 0.0, 145.0), "time": 240.0, "reward": 750},
        {"title": "تحویل قطعه خودرو", "name": "تعمیرگاه پاوه", "position": Vector3(-285.0, 0.0, -175.0), "time": 300.0, "reward": 900}
    ]
    var mission: Dictionary = missions[mission_completed % missions.size()]
    mission_title = str(mission["title"])
    mission_target = mission["position"]
    mission_time_limit = float(mission["time"])
    mission_time_left = mission_time_limit
    mission_reward = int(mission["reward"]) + int(mission_completed / missions.size()) * 100
    mission_description = str(mission["name"])
    mission_active = true
    _update_mission_label()
    return true

func _update_mission_label() -> void:
    if not is_instance_valid(mission_label):
        return
    if mission_active:
        var seconds_left := int(ceil(mission_time_left))
        mission_label.text = "%s: %s | زمان: %02d:%02d | جایزه: %d" % [mission_title, mission_description, int(seconds_left / 60), seconds_left % 60, mission_reward]
    else:
        mission_label.text = "ماموریت: آماده"

func _process_missions(delta: float) -> void:
    _process_race(delta)
    if not mission_active:
        return
    mission_time_left = maxf(0.0, mission_time_left - delta)
    var player := get_node_or_null("PlayerCar") as Node3D
    if not is_instance_valid(player):
        return
    var distance := Vector2(player.global_position.x - mission_target.x, player.global_position.z - mission_target.z).length()
    if distance < 12.0:
        mission_active = false
        mission_completed += 1
        if is_instance_valid(mission_label):
            mission_label.text = "ماموریت موفق! جایزه: %d سکه" % mission_reward
        if player.has_method("add_mission_reward"):
            player.add_mission_reward(mission_reward)
        return
    if mission_time_left <= 0.0:
        mission_active = false
        if is_instance_valid(mission_label):
            mission_label.text = "زمان ماموریت تمام شد؛ دوباره تلاش کن"
        return
    _update_mission_label()


var race_active := false
var race_time := 0.0
var race_finish_position := 0
var race_opponent: CharacterBody3D
var race_label: Label
var race_ui: CanvasLayer
var race_start_position := Vector3.ZERO
var race_finish_position_world := Vector3(0.0, 0.0, -180.0)
var race_countdown := 0.0
var race_time_limit := 120.0
var race_player_finished := false
var race_opponent_finished := false
var race_event_index := 0
var race_event_reward := 0
var race_reward_paid := false

func _setup_race_system() -> void:
    race_ui = CanvasLayer.new()
    race_ui.name = "RaceUI"
    race_label = Label.new()
    race_label.text = "مسابقه: آماده"
    race_label.position = Vector2(18.0, 205.0)
    race_label.add_theme_font_size_override("font_size", 22)
    race_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.75))
    race_ui.add_child(race_label)
    add_child(race_ui)

func start_race_event() -> bool:
    if race_active:
        return false
    var player := get_node_or_null("PlayerCar") as Node3D
    if not is_instance_valid(player):
        return false

    var race_events := [
        {"name": "مسابقه کوتاه جوانرود", "distance": 180.0, "limit": 120.0, "reward": 1200},
        {"name": "مسابقه جاده کوهستانی", "distance": 260.0, "limit": 165.0, "reward": 1800},
        {"name": "مسابقه سرعت منطقه‌ای", "distance": 340.0, "limit": 210.0, "reward": 2500}
    ]
    var event: Dictionary = race_events[race_event_index % race_events.size()]
    race_event_index += 1
    race_start_position = player.global_position
    race_finish_position_world = race_start_position + Vector3(0.0, 0.0, -float(event["distance"]))
    race_time_limit = float(event["limit"])
    race_event_reward = int(event["reward"])
    race_reward_paid = false
    race_time = 0.0
    race_countdown = 3.0
    race_player_finished = false
    race_opponent_finished = false
    race_finish_position = 0
    race_active = true

    if is_instance_valid(race_opponent):
        race_opponent.queue_free()
    race_opponent = CharacterBody3D.new()
    race_opponent.set_script(TRAFFIC_VEHICLE_SCRIPT)
    race_opponent.name = "RaceOpponent"
    race_opponent.position = race_start_position + Vector3(3.5, 0.5, 5.0)
    race_opponent.set("route_points", [race_opponent.position, race_finish_position_world + Vector3(3.5, 0.5, 0.0)])
    race_opponent.set("cruise_speed", 0.0)
    race_opponent.set("paint_color", Color(0.85, 0.12, 0.08))
    add_child(race_opponent)
    if is_instance_valid(race_label):
        race_label.text = "%s | آماده شو!" % str(event["name"])
    return true

func _finish_race(player: Node3D, player_won: bool, timed_out: bool = false) -> void:
    race_active = false
    if is_instance_valid(race_opponent):
        race_opponent.set("cruise_speed", 0.0)
    if player_won:
        race_finish_position = 1
        var final_reward := maxi(race_event_reward, 0)
        if not race_reward_paid and player.has_method("add_mission_reward"):
            player.add_mission_reward(final_reward)
            race_reward_paid = true
        var wallet_balance := int(player.get("mission_coins"))
        if is_instance_valid(race_label):
            race_label.text = "اول شدی! زمان: %.1f ثانیه | جایزه: %d سکه | موجودی: %d" % [race_time, final_reward, wallet_balance]
    elif race_opponent_finished:
        race_finish_position = 2
        if is_instance_valid(race_label):
            race_label.text = "حریف زودتر رسید! دوباره تلاش کن"
    elif timed_out:
        if is_instance_valid(race_label):
            race_label.text = "زمان مسابقه تمام شد؛ دوباره تلاش کن"

func _process_race(delta: float) -> void:
    if not race_active:
        return
    var player := get_node_or_null("PlayerCar") as Node3D
    if not is_instance_valid(player):
        race_active = false
        return

    if race_countdown > 0.0:
        race_countdown = maxf(0.0, race_countdown - delta)
        if is_instance_valid(race_label):
            race_label.text = "شروع مسابقه: %.1f" % race_countdown
        if race_countdown <= 0.0 and is_instance_valid(race_opponent):
            race_opponent.set("cruise_speed", 11.0)
        return

    race_time += delta
    var player_distance := Vector2(player.global_position.x - race_finish_position_world.x, player.global_position.z - race_finish_position_world.z).length()
    if player_distance < 9.0 and not race_player_finished:
        race_player_finished = true
        _finish_race(player, not race_opponent_finished)
        return

    if is_instance_valid(race_opponent):
        var opponent_distance := Vector2(race_opponent.global_position.x - (race_finish_position_world.x + 3.5), race_opponent.global_position.z - race_finish_position_world.z).length()
        if opponent_distance < 9.0:
            race_opponent_finished = true
            _finish_race(player, false)
            return

    if race_time >= race_time_limit:
        _finish_race(player, false, true)
        return
    if is_instance_valid(race_label):
        race_label.text = "مسابقه | زمان: %.1f / %.0f ثانیه | تا پایان: %.0f متر" % [race_time, race_time_limit, player_distance]


func _build_garage_building() -> void:
    var garage := StaticBody3D.new()
    garage.name = "PlayerGarage"
    garage.position = Vector3(0.0, 0.0, 18.0)
    add_child(garage)
    var floor_mesh := MeshInstance3D.new()
    var floor_box := BoxMesh.new()
    floor_box.size = Vector3(22.0, 0.25, 16.0)
    floor_mesh.mesh = floor_box
    floor_mesh.position = Vector3(0.0, 0.12, 0.0)
    var floor_mat := StandardMaterial3D.new()
    floor_mat.albedo_color = Color(0.24, 0.27, 0.29)
    floor_mesh.material_override = floor_mat
    garage.add_child(floor_mesh)
    var floor_collision := CollisionShape3D.new()
    var floor_shape := BoxShape3D.new()
    floor_shape.size = floor_box.size
    floor_collision.shape = floor_shape
    floor_collision.position = floor_mesh.position
    garage.add_child(floor_collision)
    var sign := Label3D.new()
    sign.text = "گاراژ رانندگی اورامانات"
    sign.position = Vector3(0.0, 3.2, -7.5)
    sign.font_size = 48
    garage.add_child(sign)
    garage.add_to_group("player_garage")

func _process_traffic_lights(delta: float) -> void:
    # Each junction runs a staggered red -> green -> yellow cycle.
    var cycle_length := 18.0
    var elapsed := Time.get_ticks_msec() / 1000.0
    for signal_root in get_tree().get_nodes_in_group("animated_traffic_signals"):
        if not is_instance_valid(signal_root):
            continue
        var phase := fposmod(elapsed + float(signal_root.get_meta("phase_offset", 0.0)), cycle_length)
        var active_lamp := 0
        if phase >= 8.0 and phase < 16.0:
            active_lamp = 2
        elif phase >= 16.0:
            active_lamp = 1
        var state_names := ["red", "yellow", "green"]
        signal_root.set_meta("light_state", state_names[active_lamp])
        var lamp_names := ["TrafficLampRed", "TrafficLampYellow", "TrafficLampGreen"]
        for lamp_index in range(lamp_names.size()):
            var lamp := signal_root.get_node_or_null(lamp_names[lamp_index]) as MeshInstance3D
            if not is_instance_valid(lamp):
                continue
            var material := lamp.material_override as StandardMaterial3D
            if not is_instance_valid(material):
                continue
            var base_colors := [Color(0.95, 0.08, 0.06), Color(0.98, 0.68, 0.04), Color(0.08, 0.78, 0.18)]
            var is_active := lamp_index == active_lamp
            material.albedo_color = base_colors[lamp_index] if is_active else base_colors[lamp_index] * 0.22
            material.emission_enabled = is_active
            material.emission = base_colors[lamp_index] if is_active else Color.BLACK
            material.emission_energy_multiplier = 1.8 if is_active else 0.0

var ui_refresh_timer := 0.0
var minimap_refresh_timer := 0.0

func _process(delta: float) -> void:
    # Keep expensive decorative audio and UI redraws off the per-frame path on phones.
    if not OS.has_feature("mobile"):
        _update_nature_audio(delta)
    _process_traffic_lights(delta)
    _process_missions(delta)
    save_timer += delta
    if save_timer >= 30.0:
        save_timer = 0.0
        _save_game_progress()
    ui_refresh_timer += delta
    minimap_refresh_timer += delta
    if ui_refresh_timer >= 0.10:
        ui_refresh_timer = 0.0
        _refresh_professional_hud()
    if minimap_refresh_timer >= 0.25:
        minimap_refresh_timer = 0.0
        _refresh_minimap()
