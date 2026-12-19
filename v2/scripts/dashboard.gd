extends CanvasLayer

var car: OramanatCar
var speed_label: Label
var gear_label: Label
var rpm_label: Label
var clutch_label: Label
var fuel_label: Label
var health_label: Label

func _ready() -> void:
    var panel := PanelContainer.new()
    panel.anchor_left = 0.5
    panel.anchor_right = 0.5
    panel.anchor_top = 0.0
    panel.anchor_bottom = 0.0
    panel.offset_left = -135.0
    panel.offset_right = 135.0
    panel.offset_top = 18.0
    panel.offset_bottom = 145.0
    add_child(panel)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 2)
    panel.add_child(layout)
    speed_label = _make_label("سرعت: ۰ km/h", 24)
    gear_label = _make_label("دنده: خلاص (N)", 20)
    rpm_label = _make_label("دور موتور: ۸۵۰", 16)
    clutch_label = _make_label("کلاچ: رها", 16)
    fuel_label = _make_label("بنزین: ۳۵ لیتر", 16)
    health_label = _make_label("سلامت خودرو: ۱۰۰٪", 16)
    layout.add_child(speed_label)
    layout.add_child(gear_label)
    layout.add_child(rpm_label)
    layout.add_child(clutch_label)
    layout.add_child(fuel_label)
    layout.add_child(health_label)

func _process(_delta: float) -> void:
    if not is_instance_valid(car):
        return
    speed_label.text = "سرعت: %d km/h" % int(round(absf(car.speed) * 3.6))
    if car.gear == -1:
        gear_label.text = "دنده: عقب (R)"
    elif car.gear == 0:
        gear_label.text = "دنده: خلاص (N)"
    else:
        gear_label.text = "دنده: %d" % car.gear
    rpm_label.text = "دور موتور: %d" % int(round(car.engine_rpm))
    clutch_label.text = "کلاچ: گرفته" if car.clutch_input > 0.5 else "کلاچ: رها"
    fuel_label.text = "بنزین: %.1f لیتر" % car.fuel_liters
    health_label.text = "سلامت خودرو: %d٪" % int(round(car.vehicle_health))

func _make_label(value: String, font_size: int) -> Label:
    var label := Label.new()
    label.text = value
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
    return label
