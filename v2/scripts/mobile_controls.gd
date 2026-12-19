extends CanvasLayer

var car: OramanatCar
var throttle := 0.0
var steering := 0.0
var braking := false
var clutch := 0.0
var left_pressed := false
var right_pressed := false
var control_buttons: Array[Button] = []
var layout_scale := 1.0
var steering_sensitivity := 1.0
var sensitivity_slider: HSlider
var sensitivity_label: Label

func _ready() -> void:
    _make_button("چپ", Vector2(24, -120), Vector2(86, 76), "left")
    _make_button("راست", Vector2(118, -120), Vector2(86, 76), "right")
    _make_button("گاز", Vector2(-110, -120), Vector2(96, 76), "gas")
    _make_button("ترمز", Vector2(-218, -120), Vector2(96, 76), "brake")
    _make_button("کلاچ", Vector2(-326, -120), Vector2(96, 76), "clutch")
    _make_button("دنده +", Vector2(-110, -210), Vector2(96, 68), "up")
    _make_button("دنده -", Vector2(-218, -210), Vector2(96, 68), "down")
    _make_button("ترمز دستی", Vector2(-326, -210), Vector2(96, 68), "handbrake")
    _make_button("چراغ", Vector2(-110, -300), Vector2(96, 62), "lights")
    _make_button("راهنما چپ", Vector2(-218, -300), Vector2(96, 62), "left_signal")
    _make_button("راهنما راست", Vector2(-326, -300), Vector2(96, 62), "right_signal")
    _make_button("سوخت‌گیری", Vector2(-326, -380), Vector2(96, 62), "refuel")
    _make_button("تعمیر خودرو", Vector2(-218, -380), Vector2(96, 62), "repair")
    _make_button("ماموریت", Vector2(-110, -380), Vector2(96, 62), "mission")
    _make_button("مسابقه", Vector2(-110, -460), Vector2(96, 62), "race")
    _make_button("بوق", Vector2(-218, -460), Vector2(96, 62), "horn")
    get_viewport().size_changed.connect(_layout_mobile_controls)
    _layout_mobile_controls()
    _build_steering_sensitivity_control()

func _process(delta: float) -> void:
    var target_steering := (-1.0 if left_pressed else 0.0) + (1.0 if right_pressed else 0.0)
    target_steering = clampf(target_steering * steering_sensitivity, -1.0, 1.0)
    steering = move_toward(steering, target_steering, delta * 5.5)
    if is_instance_valid(car):
        car.set_drive_input(throttle, steering, braking, clutch)
        car.set_brake_pressure(1.0 if braking else 0.0)


func _build_steering_sensitivity_control() -> void:
    var panel := PanelContainer.new()
    panel.name = "SteeringSensitivityPanel"
    panel.position = Vector2(250.0, 18.0)
    panel.size = Vector2(250.0, 66.0)
    add_child(panel)
    var column := VBoxContainer.new()
    column.add_theme_constant_override("separation", 2)
    panel.add_child(column)
    sensitivity_label = Label.new()
    sensitivity_label.text = "حساسیت فرمان: ۱۰۰٪"
    sensitivity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    column.add_child(sensitivity_label)
    sensitivity_slider = HSlider.new()
    sensitivity_slider.min_value = 0.5
    sensitivity_slider.max_value = 1.5
    sensitivity_slider.step = 0.05
    sensitivity_slider.value = steering_sensitivity
    sensitivity_slider.custom_minimum_size = Vector2(220.0, 24.0)
    sensitivity_slider.value_changed.connect(_on_steering_sensitivity_changed)
    column.add_child(sensitivity_slider)

func _on_steering_sensitivity_changed(value: float) -> void:
    steering_sensitivity = clampf(value, 0.5, 1.5)
    if is_instance_valid(sensitivity_label):
        sensitivity_label.text = "حساسیت فرمان: %d%%" % int(round(steering_sensitivity * 100.0))

func _layout_mobile_controls() -> void:
    var viewport_size := get_viewport().get_visible_rect().size
    layout_scale = clampf(minf(viewport_size.x / 900.0, viewport_size.y / 520.0), 0.72, 1.0)
    for button in control_buttons:
        button.scale = Vector2.ONE * layout_scale
        button.pivot_offset = button.size * 0.5
        if viewport_size.y < 560.0:
            button.offset_top = minf(button.offset_top + 70.0, -48.0)
            button.offset_bottom = minf(button.offset_bottom + 70.0, 12.0)

func _make_button(label_text: String, offset: Vector2, size: Vector2, action: String) -> void:
    var button := Button.new()
    button.text = label_text
    button.custom_minimum_size = size
    button.size = size
    button.anchor_left = 1.0 if offset.x < 0 else 0.0
    button.anchor_right = button.anchor_left
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.offset_left = offset.x
    button.offset_right = offset.x + size.x
    button.offset_top = offset.y
    button.offset_bottom = offset.y + size.y
    button.add_theme_font_size_override("font_size", 20)
    add_child(button)
    control_buttons.append(button)
    button.button_down.connect(_press.bind(action))
    button.button_up.connect(_release.bind(action))

func _press(action: String) -> void:
    match action:
        "left": left_pressed = true
        "right": right_pressed = true
        "gas": throttle = 1.0
        "brake": braking = true
        "clutch": clutch = 1.0
        "handbrake":
            if is_instance_valid(car): car.set_handbrake(true)
        "up":
            if is_instance_valid(car): car.shift_up()
        "down":
            if is_instance_valid(car): car.shift_down()
        "lights":
            if is_instance_valid(car): car.toggle_headlights()
        "left_signal":
            if is_instance_valid(car):
                if car.left_signal_on: car.clear_signals()
                else: car.set_signal("left")
        "right_signal":
            if is_instance_valid(car):
                if car.right_signal_on: car.clear_signals()
                else: car.set_signal("right")
        "refuel":
            if is_instance_valid(car): car.try_refuel()
        "repair":
            if is_instance_valid(car): car.repair_vehicle()
        "mission":
            var mission_manager := get_tree().current_scene
            if mission_manager and mission_manager.has_method("start_delivery_mission"):
                mission_manager.start_delivery_mission()
        "race":
            var race_manager := get_tree().current_scene
            if race_manager and race_manager.has_method("start_race_event"):
                race_manager.start_race_event()
        "horn":
            if is_instance_valid(car): car.honk()

func _release(action: String) -> void:
    match action:
        "left": left_pressed = false
        "right": right_pressed = false
        "gas":
            throttle = 0.0
        "brake":
            braking = false
        "clutch":
            clutch = 0.0
        "handbrake":
            if is_instance_valid(car): car.set_handbrake(false)
        "horn":
            if is_instance_valid(car): car.stop_honk()
