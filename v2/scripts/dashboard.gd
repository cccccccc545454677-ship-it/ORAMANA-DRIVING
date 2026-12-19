extends CanvasLayer

var car: OramanatCar
var speed_label: Label
var gear_label: Label
var rpm_label: Label

func _ready() -> void:
    var panel := PanelContainer.new()
    panel.anchor_left = 0.5
    panel.anchor_right = 0.5
    panel.anchor_top = 0.0
    panel.anchor_bottom = 0.0
    panel.offset_left = -125.0
    panel.offset_right = 125.0
    panel.offset_top = 18.0
    panel.offset_bottom = 122.0
    add_child(panel)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 2)
    panel.add_child(layout)

    speed_label = _make_label("سرعت: ۰ km/h", 26)
    gear_label = _make_label("دنده: خلاص", 20)
    rpm_label = _make_label("دور موتور: ۸۰۰", 16)
    layout.add_child(speed_label)
    layout.add_child(gear_label)
    layout.add_child(rpm_label)

func _process(_delta: float) -> void:
    if not is_instance_valid(car):
        return
    var kmh := int(round(absf(car.speed) * 3.6))
    speed_label.text = "سرعت: %d km/h" % kmh

    if car.throttle_input < -0.05 and car.speed < -0.5:
        gear_label.text = "دنده: عقب (R)"
    elif absf(car.speed) < 0.4 and absf(car.throttle_input) < 0.05:
        gear_label.text = "دنده: خلاص (N)"
    else:
        gear_label.text = "دنده: جلو (D)"

    var rpm := 800 + int(absf(car.throttle_input) * 5200.0 * clampf(absf(car.speed) / 12.0 + 0.25, 0.25, 1.0))
    rpm_label.text = "دور موتور: %d" % rpm

func _make_label(value: String, font_size: int) -> Label:
    var label := Label.new()
    label.text = value
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", font_size)
    label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
    return label
