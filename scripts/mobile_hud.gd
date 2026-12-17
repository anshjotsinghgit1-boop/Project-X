extends CanvasLayer
## Mobile joystick, camera look, jump and sprint controls.

var move_touch_id := -1
var look_touch_id := -1
var move_origin := Vector2.ZERO
var move_current := Vector2.ZERO
var move_vector := Vector2.ZERO
var jump_requested := false
var sprint_pressed := false
var joystick_base: ColorRect
var joystick_knob: ColorRect
var jump_button: Button
var sprint_button: Button

func _ready() -> void:
    layer = 10
    _create_ui()
    set_process_input(true)

func _create_ui() -> void:
    joystick_base = ColorRect.new()
    joystick_base.name = "MoveJoystickBase"
    joystick_base.color = Color(0.04, 0.06, 0.09, 0.48)
    joystick_base.size = Vector2(156, 156)
    joystick_base.position = Vector2(24, -180)
    joystick_base.anchor_top = 1.0
    joystick_base.anchor_bottom = 1.0
    joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(joystick_base)

    joystick_knob = ColorRect.new()
    joystick_knob.name = "MoveJoystickKnob"
    joystick_knob.color = Color(0.88, 0.92, 1.0, 0.9)
    joystick_knob.size = Vector2(62, 62)
    joystick_knob.anchor_top = 1.0
    joystick_knob.anchor_bottom = 1.0
    joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(joystick_knob)
    _center_knob()

    jump_button = _make_button("JUMP", Vector2(-116, -112), Vector2(-20, -24), Color(0.10, 0.48, 0.27, 0.92))
    jump_button.button_down.connect(_on_jump_down)
    jump_button.button_up.connect(_on_jump_up)

    sprint_button = _make_button("SPRINT", Vector2(-224, -92), Vector2(-128, -24), Color(0.10, 0.30, 0.58, 0.92))
    sprint_button.button_down.connect(_on_sprint_down)
    sprint_button.button_up.connect(_on_sprint_up)

    var hint := Label.new()
    hint.text = "LEFT SIDE: MOVE     RIGHT SIDE: LOOK"
    hint.position = Vector2(18, 16)
    hint.add_theme_font_size_override("font_size", 15)
    hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.9))
    hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(hint)

func _make_button(label_text: String, top_left: Vector2, bottom_right: Vector2, tint: Color) -> Button:
    var button := Button.new()
    button.text = label_text
    button.anchor_left = 1.0
    button.anchor_right = 1.0
    button.anchor_top = 1.0
    button.anchor_bottom = 1.0
    button.offset_left = top_left.x
    button.offset_top = top_left.y
    button.offset_right = bottom_right.x
    button.offset_bottom = bottom_right.y
    button.custom_minimum_size = Vector2(92, 68)
    button.focus_mode = Control.FOCUS_NONE
    button.add_theme_font_size_override("font_size", 17)
    button.add_theme_color_override("font_color", Color.WHITE)
    var style := StyleBoxFlat.new()
    style.bg_color = tint
    style.corner_radius_top_left = 14
    style.corner_radius_top_right = 14
    style.corner_radius_bottom_left = 14
    style.corner_radius_bottom_right = 14
    button.add_theme_stylebox_override("normal", style)
    button.add_theme_stylebox_override("hover", style)
    button.add_theme_stylebox_override("pressed", style)
    add_child(button)
    return button

func _on_jump_down() -> void:
    jump_requested = true

func _on_jump_up() -> void:
    pass

func _on_sprint_down() -> void:
    sprint_pressed = true

func _on_sprint_up() -> void:
    sprint_pressed = false

func get_move_vector() -> Vector2:
    return move_vector

func consume_jump_request() -> bool:
    var result := jump_requested
    jump_requested = false
    return result

func get_sprint_pressed() -> bool:
    return sprint_pressed

func _input(event: InputEvent) -> void:
    var screen_size := get_viewport().get_visible_rect().size
    if event is InputEventScreenTouch:
        if event.pressed:
            if _over_action_button(event.position):
                return
            if event.position.x < screen_size.x * 0.50 and move_touch_id == -1:
                move_touch_id = event.index
                move_origin = event.position
                move_current = event.position
                move_vector = Vector2.ZERO
                _place_knob(event.position)
            elif event.position.x >= screen_size.x * 0.50 and look_touch_id == -1:
                look_touch_id = event.index
        else:
            if event.index == move_touch_id:
                move_touch_id = -1
                move_vector = Vector2.ZERO
                _center_knob()
            if event.index == look_touch_id:
                look_touch_id = -1
    elif event is InputEventScreenDrag:
        if event.index == move_touch_id:
            move_current = event.position
            _update_joystick()
        elif event.index == look_touch_id:
            var player := get_parent().get_node_or_null("Player")
            if player and player.has_method("add_touch_look"):
                player.add_touch_look(event.relative)

func _over_action_button(point: Vector2) -> bool:
    return (jump_button != null and jump_button.get_global_rect().has_point(point)) or (sprint_button != null and sprint_button.get_global_rect().has_point(point))

func _place_knob(point: Vector2) -> void:
    joystick_knob.position = point - joystick_knob.size * 0.5

func _update_joystick() -> void:
    var delta := move_current - move_origin
    if delta.length() < 8.0:
        move_vector = Vector2.ZERO
    else:
        move_vector = (delta / 62.0).limit_length(1.0)
    joystick_knob.position = move_origin + move_vector * 62.0 - joystick_knob.size * 0.5

func _center_knob() -> void:
    if joystick_knob and joystick_base:
        joystick_knob.position = joystick_base.global_position + joystick_base.size * 0.5 - joystick_knob.size * 0.5
