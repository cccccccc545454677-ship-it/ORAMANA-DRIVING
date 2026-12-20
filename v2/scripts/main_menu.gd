extends CanvasLayer

var root_control: Control
var selected_color := Color(0.72, 0.08, 0.06)
var selected_vehicle := "پراید"
var coins := 25000
var owned_vehicles := {"پراید": true, "پژو ۲۰۶": false, "پژو ۴۰۵": false, "سمند": false, "تیبا": false, "دنا پلاس": false, "پیکان وانت": false}
const VEHICLE_PRICES := {"پراید": 0, "پژو ۲۰۶": 18000, "پژو ۴۰۵": 24000, "سمند": 30000, "تیبا": 20000, "دنا پلاس": 42000, "پیکان وانت": 22000}
var upgrades := {"engine": 0, "tires": 0, "suspension": 0}
var settings := {"volume": 0.8, "engine_volume": 0.85, "effects_volume": 0.85, "nature_volume": 0.65, "shadows": false, "steering": 1.65, "graphics_quality": 1}
const SAVE_PATH := "user://oramanat_settings.cfg"
const VEHICLE_PROFILES := {
    "پراید": {"power": 20.0, "speed": 42.0, "steering": 1.65, "paint": Color(0.72, 0.08, 0.06)},
    "پژو ۲۰۶": {"power": 23.0, "speed": 48.0, "steering": 1.85, "paint": Color(0.12, 0.30, 0.72)},
    "پژو ۴۰۵": {"power": 24.0, "speed": 49.0, "steering": 1.55, "paint": Color(0.68, 0.70, 0.72)},
    "سمند": {"power": 25.0, "speed": 50.0, "steering": 1.45, "paint": Color(0.78, 0.78, 0.74)},
    "تیبا": {"power": 21.0, "speed": 44.0, "steering": 1.72, "paint": Color(0.18, 0.36, 0.62)},
    "دنا پلاس": {"power": 27.0, "speed": 53.0, "steering": 1.62, "paint": Color(0.08, 0.10, 0.14)},
    "پیکان وانت": {"power": 17.0, "speed": 36.0, "steering": 1.35, "paint": Color(0.12, 0.42, 0.20)}
}
const UPGRADE_COSTS := {"engine": [5000, 9000, 15000], "tires": [3500, 6500, 10000], "suspension": [4000, 7500, 12000]}

func _ready() -> void:
    _load_settings()
    var car := get_parent().get_node_or_null("PlayerCar")
    if is_instance_valid(car):
        if int(car.mission_coins) == 0 and coins > 0:
            car.mission_coins = coins
        coins = int(car.mission_coins)
    _build_menu()

func _refresh_wallet() -> void:
    var car := get_parent().get_node_or_null("PlayerCar")
    if is_instance_valid(car):
        coins = maxi(0, int(car.mission_coins))

func _set_wallet_balance(value: int) -> void:
    coins = maxi(0, value)
    var car := get_parent().get_node_or_null("PlayerCar")
    if is_instance_valid(car):
        car.mission_coins = coins
    _save_settings()

func _spend_wallet(amount: int) -> bool:
    _refresh_wallet()
    if amount <= 0 or coins < amount:
        return false
    var car := get_parent().get_node_or_null("PlayerCar")
    if is_instance_valid(car) and car.has_method("spend_coins"):
        if not car.spend_coins(amount):
            return false
        coins = int(car.mission_coins)
    else:
        coins -= amount
    _save_settings()
    return true

func _make_base(title_text: String) -> VBoxContainer:
    _refresh_wallet()
    if is_instance_valid(root_control):
        root_control.queue_free()
    root_control = Control.new()
    root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(root_control)

    var shade := ColorRect.new()
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    shade.color = Color(0.018, 0.035, 0.055, 0.94)
    shade.mouse_filter = Control.MOUSE_FILTER_STOP
    root_control.add_child(shade)

    var viewport_size := get_viewport().get_visible_rect().size
    var side_margin := clampf(viewport_size.x * 0.045, 10.0, 24.0)
    var scroll := ScrollContainer.new()
    scroll.name = "MenuScroll"
    scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    scroll.offset_left = side_margin
    scroll.offset_top = 12.0
    scroll.offset_right = -side_margin
    scroll.offset_bottom = -12.0
    scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
    root_control.add_child(scroll)

    var content := VBoxContainer.new()
    content.custom_minimum_size = Vector2(maxf(280.0, viewport_size.x - side_margin * 2.0), 0.0)
    content.add_theme_constant_override("separation", 0)
    scroll.add_child(content)

    var panel := PanelContainer.new()
    panel.name = "MenuPanel"
    panel.custom_minimum_size = Vector2(minf(520.0, maxf(280.0, viewport_size.x - side_margin * 2.0)), 0.0)
    content.add_child(panel)
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.055, 0.085, 0.115, 0.99)
    style.set_corner_radius_all(20)
    style.set_border_width_all(2)
    style.border_color = Color(0.25, 0.62, 0.82)
    style.content_margin_left = 18
    style.content_margin_right = 18
    style.content_margin_top = 18
    style.content_margin_bottom = 18
    panel.add_theme_stylebox_override("panel", style)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 13)
    panel.add_child(layout)
    var title := Label.new()
    title.text = title_text
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 26)
    title.add_theme_color_override("font_color", Color(0.48, 0.82, 0.98))
    layout.add_child(title)

    var divider := HSeparator.new()
    layout.add_child(divider)
    return layout

func _build_menu() -> void:
    var layout := _make_base("رانندگی اورامانات")
    _add_label(layout, "جاده‌های جوانرود و اورامانات")
    _add_label(layout, "هوای آفتابی • رانندگی آزاد • بدون موسیقی")
    _add_label(layout, "موجودی: " + str(coins) + " سکه")
    _add_button(layout, "شروع رانندگی", _start_game, true)
    _add_button(layout, "پارکینگ و انتخاب خودرو", _show_parking)
    _add_button(layout, "گاراژ و نگهداری خودرو", _show_garage)
    _add_button(layout, "ارتقای خودرو", _show_upgrades)
    _add_button(layout, "تنظیمات بازی", _show_settings)
    _add_button(layout, "خروج از بازی", _exit_game)

func _show_parking() -> void:
    var layout := _make_base("پارکینگ خودرو")
    _add_label(layout, "موجودی: " + str(coins) + " سکه")
    _add_label(layout, "خودروی انتخاب‌شده: " + selected_vehicle)
    var selected_profile: Dictionary = VEHICLE_PROFILES.get(selected_vehicle, VEHICLE_PROFILES["پراید"])
    _add_label(layout, "قدرت موتور: " + str(selected_profile["power"]) + " | سرعت هدف: " + str(selected_profile["speed"]))
    _add_label(layout, "رنگ فعلی خودرو در نمایشگاه")
    for model_name in VEHICLE_PROFILES.keys():
        if bool(owned_vehicles.get(model_name, false)):
            var selection_caption := ("✓ خودروی فعال: " if model_name == selected_vehicle else "انتخاب ")
            _add_button(layout, selection_caption + model_name, _select_vehicle.bind(model_name))
            if model_name != "پراید":
                _add_button(layout, "فروش " + model_name + " — " + str(int(VEHICLE_PRICES[model_name] * 0.7)) + " سکه", _sell_vehicle.bind(model_name))
        else:
            _add_button(layout, "خرید " + model_name + " — " + str(VEHICLE_PRICES[model_name]) + " سکه", _buy_vehicle.bind(model_name))
    _add_label(layout, "رنگ بدنه")
    _add_color_button(layout, "قرمز", Color(0.72, 0.08, 0.06))
    _add_color_button(layout, "سفید", Color(0.88, 0.88, 0.84))
    _add_color_button(layout, "مشکی", Color(0.025, 0.03, 0.04))
    _add_color_button(layout, "نقره‌ای", Color(0.48, 0.53, 0.57))
    _add_button(layout, "تأیید خودرو و شروع", _start_game, true)
    _add_button(layout, "بازگشت به منو", _build_menu)

func _buy_vehicle(model_name: String) -> void:
    if not VEHICLE_PRICES.has(model_name) or bool(owned_vehicles.get(model_name, false)):
        return
    var price: int = VEHICLE_PRICES[model_name]
    if not _spend_wallet(price):
        _show_parking()
        return
    owned_vehicles[model_name] = true
    selected_vehicle = model_name
    _save_settings()
    _show_parking()

func _sell_vehicle(model_name: String) -> void:
    if model_name == "پراید" or not bool(owned_vehicles.get(model_name, false)):
        return
    var sale_price := int(VEHICLE_PRICES[model_name] * 0.7)
    owned_vehicles[model_name] = false
    if selected_vehicle == model_name:
        selected_vehicle = "پراید"
        selected_color = VEHICLE_PROFILES["پراید"]["paint"]
        _apply_vehicle_to_player()
    _set_wallet_balance(coins + sale_price)
    _show_parking()

func _select_vehicle(model_name: String) -> void:
    if not bool(owned_vehicles.get(model_name, false)):
        return
    selected_vehicle = model_name
    selected_color = VEHICLE_PROFILES[model_name]["paint"]
    _apply_vehicle_to_player()
    _show_parking()

func _apply_vehicle_to_player() -> void:
    var car := get_parent().get_node_or_null("PlayerCar")
    if car:
        var profile: Dictionary = VEHICLE_PROFILES[selected_vehicle]
        var engine_level := clampi(int(upgrades["engine"]), 0, 3)
        var tire_level := clampi(int(upgrades["tires"]), 0, 3)
        var suspension_level := clampi(int(upgrades["suspension"]), 0, 3)
        var engine_bonus := float(engine_level) * 3.0
        var tire_speed_bonus := float(tire_level) * 0.8
        car.apply_vehicle_profile(selected_vehicle, profile["power"] + engine_bonus, profile["speed"] + engine_bonus + tire_speed_bonus, profile["steering"])
        car.upgrade_tire_grip = 1.0 + float(tire_level) * 0.12
        car.upgrade_suspension_strength = 1.0 + float(suspension_level) * 0.10
        _paint_car(car)

func _paint_car(car: Node) -> void:
    for part_name in ["LowerBody", "Cabin", "HoodPanel", "TrunkPanel", "WindowPillar"]:
        var part := car.get_node_or_null(part_name) as MeshInstance3D
        if part:
            var material := StandardMaterial3D.new()
            material.albedo_color = selected_color
            material.roughness = 0.72
            part.material_override = material

func _add_color_button(parent: VBoxContainer, caption: String, paint: Color) -> void:
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size = Vector2(0, 44)
    parent.add_child(button)
    button.pressed.connect(_select_car_color.bind(paint))

func _select_car_color(paint: Color) -> void:
    selected_color = paint
    var car := get_parent().get_node_or_null("PlayerCar")
    if car:
        _paint_car(car)

func _show_garage() -> void:
    _refresh_wallet()
    var layout := _make_base("گاراژ و تعمیرگاه")
    _add_label(layout, "موجودی: " + str(coins) + " سکه")
    _add_label(layout, "خودروی فعال: " + selected_vehicle)
    var car := get_parent().get_node_or_null("PlayerCar")
    if is_instance_valid(car):
        var health := clampf(float(car.vehicle_health), 0.0, 100.0)
        var fuel := clampf(float(car.fuel_liters), 0.0, float(car.FUEL_CAPACITY))
        var missing_health := 100.0 - health
        var missing_fuel := float(car.FUEL_CAPACITY) - fuel
        var repair_cost := int(ceil(missing_health * 30.0))
        var fuel_cost := int(ceil(missing_fuel * 40.0))
        _add_label(layout, "سلامت خودرو: " + str(roundi(health)) + " از ۱۰۰")
        _add_label(layout, "بنزین: " + str(snappedf(fuel, 0.1)) + " از " + str(car.FUEL_CAPACITY) + " لیتر")
        _add_label(layout, "وضعیت: " + ("آماده حرکت" if health > 0.0 and fuel > 0.0 else "نیازمند تعمیر یا سوخت"))
        _add_button(layout, "تعمیر کامل — " + str(repair_cost) + " سکه", _garage_repair)
        _add_button(layout, "سوخت‌گیری — " + str(fuel_cost) + " سکه", _garage_refuel)
        _add_button(layout, "شست‌وشوی خودرو — ۳۰۰ سکه", _garage_wash)
        if absf(float(car.speed)) > 0.5:
            _add_label(layout, "برای تعمیر و سوخت‌گیری، خودرو باید متوقف باشد.")
    else:
        _add_label(layout, "خودرو هنوز وارد محیط بازی نشده است.")
        _add_label(layout, "پس از شروع رانندگی، گاراژ در دسترس خواهد بود.")
    _add_button(layout, "بازگشت به منو", _build_menu)

func _garage_wash() -> void:
    var car := get_parent().get_node_or_null("PlayerCar")
    if not is_instance_valid(car) or absf(float(car.speed)) > 0.5:
        _show_garage()
        return
    if not _spend_wallet(300):
        _show_garage()
        return
    _paint_car(car)
    _save_settings()
    _show_garage()

func _garage_repair() -> void:
    var car := get_parent().get_node_or_null("PlayerCar")
    if not is_instance_valid(car) or absf(float(car.speed)) > 0.5:
        _show_garage()
        return
    var missing_health := 100.0 - clampf(float(car.vehicle_health), 0.0, 100.0)
    var cost := int(ceil(missing_health * 30.0))
    if missing_health <= 0.0:
        _show_garage()
        return
    if not _spend_wallet(cost):
        _show_garage()
        return
    car.vehicle_health = 100.0
    car.engine_stalled = false
    car._update_damage_visuals()
    _save_settings()
    _show_garage()

func _garage_refuel() -> void:
    var car := get_parent().get_node_or_null("PlayerCar")
    if not is_instance_valid(car) or absf(float(car.speed)) > 0.5:
        _show_garage()
        return
    var missing_fuel := float(car.FUEL_CAPACITY) - clampf(float(car.fuel_liters), 0.0, float(car.FUEL_CAPACITY))
    var cost := int(ceil(missing_fuel * 40.0))
    if missing_fuel <= 0.0:
        _show_garage()
        return
    if not _spend_wallet(cost):
        _show_garage()
        return
    car.fuel_liters = car.FUEL_CAPACITY
    if car.vehicle_health > 0.0:
        car.engine_stalled = false
    _save_settings()
    _show_garage()

func _show_upgrades() -> void:
    var layout := _make_base("ارتقای خودرو")
    _add_label(layout, "موجودی شما: " + str(coins) + " سکه")
    _add_upgrade_row(layout, "engine", "تقویت موتور", "هر سطح: قدرت و سرعت بیشتر")
    _add_upgrade_row(layout, "tires", "لاستیک بهتر", "هر سطح: چسبندگی بیشتر و کنترل بهتر")
    _add_upgrade_row(layout, "suspension", "تقویت کمک‌فنر", "هر سطح: تعادل و جذب ضربه بهتر")
    _add_label(layout, "ارتقاها تا سطح ۳ هستند و برای خودروی فعال اعمال می‌شوند.")
    _add_button(layout, "بازگشت به منو", _build_menu)

func _add_upgrade_row(parent: VBoxContainer, key: String, title: String, detail: String) -> void:
    var level := int(upgrades[key])
    var row := VBoxContainer.new()
    parent.add_child(row)
    _add_label(row, title + " — سطح " + str(level) + " از ۳")
    _add_label(row, detail)
    var button := Button.new()
    if level >= 3:
        button.text = "حداکثر ارتقا"
        button.disabled = true
    else:
        var cost: int = UPGRADE_COSTS[key][level]
        button.text = "خرید ارتقا — " + str(cost) + " سکه"
        button.pressed.connect(_buy_upgrade.bind(key))
    button.custom_minimum_size = Vector2(0, 44)
    row.add_child(button)

func _buy_upgrade(key: String) -> void:
    var level := int(upgrades[key])
    if level >= 3:
        return
    var cost: int = UPGRADE_COSTS[key][level]
    if coins < cost:
        _show_upgrades()
        return
    if not _spend_wallet(cost):
        _show_upgrades()
        return
    upgrades[key] = level + 1
    _apply_vehicle_to_player()
    _save_settings()
    _show_upgrades()

func _show_settings() -> void:
    var layout := _make_base("تنظیمات بازی")
    _add_label(layout, "کیفیت گرافیک")
    var quality_option := OptionButton.new()
    quality_option.add_item("سبک — مناسب گوشی‌های ضعیف", 0)
    quality_option.add_item("متعادل — پیشنهاد‌شده", 1)
    quality_option.add_item("بالا — جزئیات بیشتر", 2)
    quality_option.select(clampi(int(settings["graphics_quality"]), 0, 2))
    quality_option.custom_minimum_size = Vector2(0, 48)
    layout.add_child(quality_option)
    quality_option.item_selected.connect(_set_graphics_quality)
    _add_label(layout, "صدای بازی")
    var volume_slider := HSlider.new()
    volume_slider.min_value = 0.0
    volume_slider.max_value = 1.0
    volume_slider.step = 0.05
    volume_slider.value = float(settings["volume"])
    layout.add_child(volume_slider)
    volume_slider.value_changed.connect(_set_volume)
    _add_audio_slider(layout, "صدای موتور خودرو", "engine_volume", _set_engine_volume)
    _add_audio_slider(layout, "صدای بوق و ترمز", "effects_volume", _set_effects_volume)
    _add_audio_slider(layout, "صدای باد و پرندگان", "nature_volume", _set_nature_volume)
    var shadow_toggle := CheckButton.new()
    shadow_toggle.text = "سایه‌های خورشید"
    shadow_toggle.button_pressed = bool(settings["shadows"])
    layout.add_child(shadow_toggle)
    shadow_toggle.toggled.connect(_set_shadows)
    _add_label(layout, "حساسیت فرمان")
    var steering_slider := HSlider.new()
    steering_slider.min_value = 0.8
    steering_slider.max_value = 2.8
    steering_slider.step = 0.1
    steering_slider.value = float(settings["steering"])
    layout.add_child(steering_slider)
    steering_slider.value_changed.connect(_set_steering)
    _add_button(layout, "ذخیره تنظیمات", _save_settings, true)
    _add_button(layout, "بازگشت به منو", _build_menu)

func _set_graphics_quality(index: int) -> void:
    var quality := clampi(index, 0, 2)
    settings["graphics_quality"] = quality
    var viewport := get_viewport()
    if viewport:
        # Reduce rendering cost on low-end phones and improve edges on stronger devices.
        viewport.scaling_3d_scale = [0.70, 0.85, 1.0][quality]
        viewport.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X][quality]
    var enable_shadows := bool(settings["shadows"]) and quality >= 1
    for node in get_parent().get_children():
        if node is DirectionalLight3D:
            node.shadow_enabled = enable_shadows
    _save_settings()

func _add_audio_slider(parent: VBoxContainer, caption: String, key: String, callback: Callable) -> void:
    _add_label(parent, caption)
    var slider := HSlider.new()
    slider.min_value = 0.0
    slider.max_value = 1.0
    slider.step = 0.05
    slider.value = clampf(float(settings[key]), 0.0, 1.0)
    slider.custom_minimum_size = Vector2(0, 30)
    parent.add_child(slider)
    slider.value_changed.connect(callback)

func _set_engine_volume(value: float) -> void:
    settings["engine_volume"] = clampf(value, 0.0, 1.0)
    var car := get_parent().get_node_or_null("PlayerCar")
    if is_instance_valid(car):
        var player := car.get_node_or_null("EngineAudio") as AudioStreamPlayer3D
        if player:
            player.volume_db = linear_to_db(maxf(float(settings["engine_volume"]), 0.001))
            player.stream_paused = value <= 0.001
    _save_settings()

func _set_effects_volume(value: float) -> void:
    settings["effects_volume"] = clampf(value, 0.0, 1.0)
    var car := get_parent().get_node_or_null("PlayerCar")
    if is_instance_valid(car):
        var player := car.get_node_or_null("VehicleEffectsAudio") as AudioStreamPlayer3D
        if player:
            player.volume_db = linear_to_db(maxf(float(settings["effects_volume"]), 0.001))
            player.stream_paused = value <= 0.001
    _save_settings()

func _set_nature_volume(value: float) -> void:
    settings["nature_volume"] = clampf(value, 0.0, 1.0)
    var player := get_parent().get_node_or_null("OutdoorNatureAmbience") as AudioStreamPlayer
    if player:
        player.volume_db = linear_to_db(maxf(float(settings["nature_volume"]), 0.001))
        player.stream_paused = value <= 0.001
    _save_settings()

func _set_volume(value: float) -> void:
    settings["volume"] = value
    var bus := AudioServer.get_bus_index("Master")
    if bus >= 0:
        AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(value, 0.001)))
        AudioServer.set_bus_mute(bus, value <= 0.001)

func _set_shadows(enabled: bool) -> void:
    settings["shadows"] = enabled
    var quality := clampi(int(settings["graphics_quality"]), 0, 2)
    for node in get_parent().get_children():
        if node is DirectionalLight3D:
            node.shadow_enabled = enabled and quality >= 1

func _set_steering(value: float) -> void:
    settings["steering"] = value
    var car := get_parent().get_node_or_null("PlayerCar")
    if car:
        car.steering_speed = value

func _save_settings() -> void:
    var config := ConfigFile.new()
    _refresh_wallet()
    config.set_value("player", "coins", coins)
    config.set_value("player", "owned_vehicles", owned_vehicles)
    config.set_value("player", "upgrades", upgrades)
    config.set_value("player", "vehicle", selected_vehicle)
    for key in settings:
        config.set_value("game", key, settings[key])
    config.save(SAVE_PATH)

func _load_settings() -> void:
    var config := ConfigFile.new()
    if config.load(SAVE_PATH) == OK:
        coins = int(config.get_value("player", "coins", coins))
        owned_vehicles = config.get_value("player", "owned_vehicles", owned_vehicles)
        upgrades = config.get_value("player", "upgrades", upgrades)
        selected_vehicle = str(config.get_value("player", "vehicle", selected_vehicle))
        for key in settings:
            settings[key] = config.get_value("game", key, settings[key])
    settings["graphics_quality"] = clampi(int(settings.get("graphics_quality", 1)), 0, 2)
    for audio_key in ["engine_volume", "effects_volume", "nature_volume"]:
        settings[audio_key] = clampf(float(settings.get(audio_key, 0.8)), 0.0, 1.0)
    _set_volume(float(settings["volume"]))
    _set_engine_volume(float(settings["engine_volume"]))
    _set_effects_volume(float(settings["effects_volume"]))
    _set_nature_volume(float(settings["nature_volume"]))
    _set_graphics_quality(int(settings["graphics_quality"]))
    _set_shadows(bool(settings["shadows"]))

func _to_persian_digits(value: String) -> String:
    var result := value
    var western := ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]
    var persian := ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
    for index in range(western.size()):
        result = result.replace(western[index], persian[index])
    return result

func _add_label(parent: VBoxContainer, caption: String) -> void:
    var label := Label.new()
    label.text = _to_persian_digits(caption)
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", 16)
    label.add_theme_color_override("font_color", Color(0.82, 0.88, 0.92))
    parent.add_child(label)

func _add_button(parent: VBoxContainer, caption: String, callback: Callable, primary := false) -> void:
    var button := Button.new()
    button.text = _to_persian_digits(caption)
    button.custom_minimum_size = Vector2(0, 48)
    button.add_theme_font_size_override("font_size", 18)
    if primary:
        button.modulate = Color(1.0, 0.82, 0.48)
    parent.add_child(button)
    button.pressed.connect(callback)

func _start_game() -> void:
    _apply_vehicle_to_player()
    _save_settings()
    queue_free()

func _exit_game() -> void:
    get_tree().quit()
