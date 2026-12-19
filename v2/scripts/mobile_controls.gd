extends CanvasLayer

var car: OramanatCar
var throttle := 0.0
var steering := 0.0
var braking := false
var clutch := 0.0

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

func _process(_delta: float) -> void:
    if is_instance_valid(car):
        car.set_drive_input(throttle, steering, braking, clutch)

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
    button.button_down.connect(_press.bind(action))
    button.button_up.connect(_release.bind(action))

func _press(action: String) -> void:
    match action:
        "left": steering = -1.0
        "right": steering = 1.0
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
        "left":
            if steering < 0.0: steering = 0.0
        "right":
            if steering > 0.0: steering = 0.0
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
