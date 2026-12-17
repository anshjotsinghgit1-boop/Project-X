extends CanvasLayer
## Responsive virtual joystick, camera-look zone, jump and sprint touch buttons.

var move_touch_id := -1
var look_touch_id := -1
var jump_touch_id := -1
var sprint_touch_id := -1
var move_origin := Vector2.ZERO
var move_current := Vector2.ZERO
var move_vector := Vector2.ZERO
var jump_pressed := false
var sprint_pressed := false
var joystick_base: ColorRect
var joystick_knob: ColorRect

func _ready() -> void:
    _create_ui()

func _create_ui() -> void:
    joystick_base = ColorRect.new()
    joystick_base.color = Color(0.04, 0.06, 0.09, 0.42)
    joystick_base.size = Vector2(156, 156)
    joystick_base.position = Vector2(28, -184)
    joystick_base.anchor_top = 1.0
    joystick_base.anchor_bottom = 1.0
    add_child(joystick_base)

    joystick_knob = ColorRect.new()
    joystick_knob.color = Color(0.82, 0.88, 0.96, 0.78)
    joystick_knob.size = Vector2(64, 64)
    joystick_knob.anchor_top = 1.0
    joystick_knob.anchor_bottom = 1.0
    add_child(joystick_knob)
    _center_knob()

    _make_button("SPRINT", Vector2(-218, -112), Vector2(92, 62), Color(0.12, 0.34, 0.55, 0.72))
    _make_button("JUMP", Vector2(-112, -190), Vector2(92, 76), Color(0.12, 0.48, 0.30, 0.78))

    var hint := Label.new()
    hint.text = "LEFT: MOVE     DRAG RIGHT: LOOK"
    hint.position = Vector2(18, 18)
    hint.add_theme_font_size_override("font_size", 16)
    hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.82))
    add_child(hint)

func _make_button(label_text: String, offset: Vector2, button_size: Vector2, tint: Color) -> void:
    var panel := ColorRect.new()
    panel.color = tint
    panel.size = button_size
    panel.position = offset
    panel.anchor_left = 1.0
    panel.anchor_right = 1.0
    panel.anchor_top = 1.0
    panel.anchor_bottom = 1.0
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(panel)
    var label := Label.new()
    label.text = label_text
    label.size = button_size
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", 17)
    label.add_theme_color_override("font_color", Color.WHITE)
    panel.add_child(label)

func get_move_vector() -> Vector2:
    return move_vector

func get_jump_pressed() -> bool:
    return jump_pressed

func get_sprint_pressed() -> bool:
    return sprint_pressed

func _input(event: InputEvent) -> void:
    var screen_size := get_viewport().get_visible_rect().size
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x < screen_size.x * 0.48 and move_touch_id == -1:
                move_touch_id = event.index
                move_origin = joystick_base.global_position + joystick_base.size * 0.5
                move_current = event.position
                _update_joystick()
            elif event.position.x > screen_size.x - 125 and event.position.y > screen_size.y - 205 and jump_touch_id == -1:
                jump_touch_id = event.index
                jump_pressed = true
            elif event.position.x > screen_size.x - 235 and event.position.x <= screen_size.x - 120 and event.position.y > screen_size.y - 145 and sprint_touch_id == -1:
                sprint_touch_id = event.index
                sprint_pressed = true
            elif look_touch_id == -1:
                look_touch_id = event.index
        else:
            if event.index == move_touch_id:
                move_touch_id = -1
                move_vector = Vector2.ZERO
                _center_knob()
            if event.index == look_touch_id:
                look_touch_id = -1
            if event.index == jump_touch_id:
                jump_touch_id = -1
                jump_pressed = false
            if event.index == sprint_touch_id:
                sprint_touch_id = -1
                sprint_pressed = false
    elif event is InputEventScreenDrag:
        if event.index == move_touch_id:
            move_current = event.position
            _update_joystick()
        elif event.index == look_touch_id:
            var player := get_parent().get_node_or_null("Player")
            if player:
                player.add_touch_look(event.relative)

func _update_joystick() -> void:
    var delta := move_current - move_origin
    var distance := delta.length()
    var deadzone := 9.0
    if distance < deadzone:
        move_vector = Vector2.ZERO
    else:
        move_vector = (delta / 62.0).limit_length(1.0)
    joystick_knob.position = move_origin + move_vector * 62.0 - joystick_knob.size * 0.5

func _center_knob() -> void:
    if joystick_knob:
        var center := joystick_base.global_position + joystick_base.size * 0.5
        joystick_knob.position = center - joystick_knob.size * 0.5
