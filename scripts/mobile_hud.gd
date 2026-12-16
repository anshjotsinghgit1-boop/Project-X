extends CanvasLayer
## Left side virtual joystick; right side touch drag rotates the camera.

var move_touch_id := -1
var look_touch_id := -1
var move_origin := Vector2.ZERO
var move_current := Vector2.ZERO
var move_vector := Vector2.ZERO
var joystick_base: ColorRect
var joystick_knob: ColorRect

func _ready() -> void:
    _create_ui()

func _create_ui() -> void:
    joystick_base = ColorRect.new()
    joystick_base.color = Color(0.05, 0.07, 0.09, 0.35)
    joystick_base.size = Vector2(150, 150)
    joystick_base.position = Vector2(35, -185)
    joystick_base.anchor_top = 1.0
    joystick_base.anchor_bottom = 1.0
    add_child(joystick_base)

    joystick_knob = ColorRect.new()
    joystick_knob.color = Color(0.8, 0.85, 0.9, 0.65)
    joystick_knob.size = Vector2(62, 62)
    joystick_knob.position = joystick_base.position + Vector2(44, 44)
    joystick_knob.anchor_top = 1.0
    joystick_knob.anchor_bottom = 1.0
    add_child(joystick_knob)

    var hint := Label.new()
    hint.text = "LEFT: MOVE     RIGHT: LOOK"
    hint.position = Vector2(18, 18)
    hint.add_theme_font_size_override("font_size", 18)
    add_child(hint)

func get_move_vector() -> Vector2:
    return move_vector

func _input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x < get_viewport().get_visible_rect().size.x * 0.48 and move_touch_id == -1:
                move_touch_id = event.index
                move_origin = joystick_base.global_position + joystick_base.size * 0.5
                move_current = event.position
                _update_joystick()
            elif look_touch_id == -1:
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
            if player:
                player.add_touch_look(event.relative)

func _update_joystick() -> void:
    var delta := move_current - move_origin
    move_vector = (delta / 58.0).limit_length(1.0)
    joystick_knob.position = move_origin + move_vector * 58.0 - joystick_knob.size * 0.5

func _center_knob() -> void:
    joystick_knob.position = joystick_base.position + Vector2(44, 44)
