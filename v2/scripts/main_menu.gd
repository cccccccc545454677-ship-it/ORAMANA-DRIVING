extends CanvasLayer

var root_control: Control

func _ready() -> void:
    _build_menu()

func _build_menu() -> void:
    root_control = Control.new()
    root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    add_child(root_control)

    var shade := ColorRect.new()
    shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    shade.color = Color(0.025, 0.045, 0.065, 0.88)
    root_control.add_child(shade)

    var panel := PanelContainer.new()
    panel.custom_minimum_size = Vector2(330, 430)
    panel.set_anchors_preset(Control.PRESET_CENTER)
    panel.position = Vector2(-165, -215)
    root_control.add_child(panel)

    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.07, 0.10, 0.13, 0.98)
    style.set_corner_radius_all(18)
    style.set_border_width_all(2)
    style.border_color = Color(0.85, 0.58, 0.18)
    panel.add_theme_stylebox_override("panel", style)

    var layout := VBoxContainer.new()
    layout.add_theme_constant_override("separation", 14)
    panel.add_child(layout)

    var title := Label.new()
    title.text = "رانندگی اورامانات"
    title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    title.add_theme_font_size_override("font_size", 28)
    title.add_theme_color_override("font_color", Color(1.0, 0.78, 0.32))
    layout.add_child(title)

    var subtitle := Label.new()
    subtitle.text = "جاده‌های کوهستانی • تجربه رانندگی"
    subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    subtitle.add_theme_font_size_override("font_size", 15)
    subtitle.add_theme_color_override("font_color", Color(0.82, 0.88, 0.92))
    layout.add_child(subtitle)

    _add_menu_button(layout, "شروع رانندگی", _start_game, true)
    _add_menu_button(layout, "پارکینگ خودروها", _show_coming_soon)
    _add_menu_button(layout, "تنظیمات", _show_coming_soon)
    _add_menu_button(layout, "خروج", _exit_game)

    var footer := Label.new()
    footer.text = "نسخه آزمایشی"
    footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    footer.add_theme_color_override("font_color", Color(0.65, 0.72, 0.76))
    layout.add_child(footer)

func _add_menu_button(parent: VBoxContainer, caption: String, callback: Callable, primary := false) -> void:
    var button := Button.new()
    button.text = caption
    button.custom_minimum_size = Vector2(0, 54)
    button.add_theme_font_size_override("font_size", 20)
    if primary:
        button.modulate = Color(1.0, 0.82, 0.48)
    parent.add_child(button)
    button.pressed.connect(callback)

func _start_game() -> void:
    root_control.queue_free()

func _show_coming_soon() -> void:
    var popup := AcceptDialog.new()
    popup.title = "به‌زودی"
    popup.dialog_text = "این بخش در مراحل بعدی تکمیل می‌شود."
    add_child(popup)
    popup.popup_centered()

func _exit_game() -> void:
    get_tree().quit()
