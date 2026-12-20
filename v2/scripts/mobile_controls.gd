extends CanvasLayer

var car: OramanatCar
var throttle := 0.0
var steering := 0.0
var braking := false
var clutch := 0.0
var left_pressed := false
var right_pressed := false
var control_buttons: Array[Button] = []
var steering_sensitivity := 1.0

func _ready() -> void:
    # Clutch-style layout: steering and gears on the left, large pedals on the right.
    _make_button("چپ", 22.0, -150.0, Vector2(104, 104), "left")
    _make_button("راست", 138.0, -150.0, Vector2(104, 104), "right")
    _make_button("دنده +", 22.0, -270.0, Vector2(104, 78), "up")
    _make_button("دنده -", 138.0, -270.0, Vector2(104, 78), "down")
    _make_button("ترمز دستی", 22.0, -360.0, Vector2(220, 66), "handbrake")

    _make_button("گاز", -132.0, -205.0, Vector2(112, 190), "gas", true)
    _make_button("ترمز", -132.0, -410.0, Vector2(112, 190), "brake", true)
    _make_button("کلاچ", -258.0, -205.0, Vector2(112, 120), "clutch", true)

    # Secondary actions stay small and away from the driving pedals.
    _make_button("چراغ", 22.0, -72.0, Vector2(70, 48), "lights")
    _make_button("راهنما چپ", 98.0, -72.0, Vector2(92, 48), "left_signal")
    _make_button("راهنما راست", 196.0, -72.0, Vector2(92, 48), "right_signal")
    _make_button("سوخت", 22.0, -18.0, Vector2(70, 42), "refuel")
    _make_button("تعمیر", 98.0, -18.0, Vector2(82, 42), "repair")
    _make_button("ماموریت", 186.0, -18.0, Vector2(92, 42), "mission")
    _make_button("مسابقه", 284.0, -18.0, Vector2(82, 42), "race")
    _make_button("بوق", 372.0, -18.0, Vector2(70, 42), "horn")
    get_viewport().size_changed.connect(_layout_mobile_controls)
    _layout_mobile_controls()

func _process(delta: float) -> void:
    var target_steering := (-1.0 if left_pressed else 0.0) + (1.0 if right_pressed else 0.0)
    target_steering = clampf(target_steering * steering_sensitivity, -1.0, 1.0)
    steering = move_toward(steering, target_steering, delta * 7.0)
    if is_instance_valid(car):
        car.set_drive_input(throttle, steering, braking, clutch)
        car.set_brake_pressure(1.0 if braking else 0.0)

func _layout_mobile_controls() -> void:
    var viewport_size := get_viewport().get_visible_rect().size
    var scale_factor := clampf(minf(viewport_size.x / 900.0, viewport_size.y / 520.0), 0.72, 1.0)
    for button in control_buttons:
        button.scale = Vector2.ONE * scale_factor
        button.pivot_offset = button.size * 0.5

func _make_button(label_text: String, x: float, y: float, button_size: Vector2, action: String, right_side := false) -> void:
    var button := Button.new()
    button.text = label_text
    button.custom_minimum_size = button_size
    button.size = button_size
    button.anchor_left = 1.0 if right_side else 0.0
    button.anchor_right = button.anchor_left
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.offset_left = x
    button.offset_right = x + button_size.x
    button.offset_top = y
    button.offset_bottom = y + button_size.y
    button.add_theme_font_size_override("font_size", 20 if button_size.y > 70.0 else 15)
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.035, 0.075, 0.12, 0.82)
    style.set_corner_radius_all(12)
    style.set_border_width_all(2)
    style.border_color = Color(0.20, 0.72, 0.95, 0.9)
    button.add_theme_stylebox_override("normal", style)
    var pressed_style := style.duplicate() as StyleBoxFlat
    pressed_style.bg_color = Color(0.08, 0.42, 0.62, 0.96)
    button.add_theme_stylebox_override("pressed", pressed_style)
    button.add_theme_stylebox_override("hover", pressed_style)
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
        "gas": throttle = 0.0
        "brake": braking = false
        "clutch": clutch = 0.0
        "handbrake":
            if is_instance_valid(car): car.set_handbrake(false)
        "horn":
            if is_instance_valid(car): car.stop_honk()
