extends CanvasLayer

var move_touch_id := -1
var look_touch_id := -1
var jump_touch_id := -1
var sprint_touch_id := -1
var move_origin := Vector2.ZERO
var move_vector := Vector2.ZERO
var jump_requested := false
var sprint_pressed := false
var joystick_base: ColorRect
var joystick_knob: ColorRect
var diagnostic_label: Label
var touch_status := "waiting for touch"
var diagnostic_timer := 0.0

func _ready() -> void:
    layer = 10
    _build_hud()

func _build_hud() -> void:
    var screen := get_viewport().get_visible_rect().size

    diagnostic_label = Label.new()
    diagnostic_label.name = "LiveDiagnostics"
    diagnostic_label.position = Vector2(16, 42)
    diagnostic_label.size = Vector2(760, 150)
    diagnostic_label.add_theme_font_size_override("font_size", 17)
    diagnostic_label.add_theme_color_override("font_color", Color.WHITE)
    diagnostic_label.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.04, 1.0))
    diagnostic_label.add_theme_constant_override("outline_size", 5)
    diagnostic_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(diagnostic_label)

    joystick_base = ColorRect.new()
    joystick_base.color = Color(0.03, 0.05, 0.08, 0.48)
    joystick_base.size = Vector2(154, 154)
    joystick_base.position = Vector2(28, -182)
    joystick_base.anchor_top = 1.0
    joystick_base.anchor_bottom = 1.0
    joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(joystick_base)

    joystick_knob = ColorRect.new()
    joystick_knob.color = Color(0.88, 0.92, 1.0, 0.9)
    joystick_knob.size = Vector2(62, 62)
    joystick_knob.anchor_top = 1.0
    joystick_knob.anchor_bottom = 1.0
    joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(joystick_knob)
    _center_knob()

    _add_visual_button("SPRINT", Vector2(-242, -118), Vector2(-132, -42), Color(0.10, 0.30, 0.58, 0.92))
    _add_visual_button("JUMP", Vector2(-122, -126), Vector2(-20, -30), Color(0.10, 0.48, 0.27, 0.94))

    var hint := Label.new()
    hint.text = "MOVE: LEFT JOYSTICK     LOOK: DRAG RIGHT"
    hint.position = Vector2(16, 14)
    hint.add_theme_font_size_override("font_size", 15)
    hint.add_theme_color_override("font_color", Color.WHITE)
    hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(hint)

func _add_visual_button(text_value: String, top_left: Vector2, bottom_right: Vector2, tint: Color) -> void:
    var panel := ColorRect.new()
    panel.color = tint
    panel.anchor_left = 1.0
    panel.anchor_right = 1.0
    panel.anchor_top = 1.0
    panel.anchor_bottom = 1.0
    panel.offset_left = top_left.x
    panel.offset_top = top_left.y
    panel.offset_right = bottom_right.x
    panel.offset_bottom = bottom_right.y
    panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(panel)

    var label := Label.new()
    label.text = text_value
    label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    label.add_theme_font_size_override("font_size", 17)
    label.add_theme_color_override("font_color", Color.WHITE)
    label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    panel.add_child(label)

func _process(delta: float) -> void:
    diagnostic_timer += delta
    if diagnostic_timer < 0.12 or diagnostic_label == null:
        return
    diagnostic_timer = 0.0
    var player := get_parent().get_node_or_null("Player") as CharacterBody3D
    var world := get_parent().get_node_or_null("World")
    var world_nodes := world.get_child_count() if world != null else -1
    if player != null:
        var input_value: Vector2 = player.get("debug_input_vector")
        diagnostic_label.text = "DIAGNOSTICS | world nodes: %d\nPlayer: %s | grounded: %s\nVelocity: %s\nJoystick: %s | touch: %s" % [
            world_nodes,
            str(player.global_position.round()),
            str(player.is_on_floor()),
            str(player.velocity.round()),
            str(input_value.snapped(Vector2(0.01, 0.01))),
            touch_status
        ]
    else:
        diagnostic_label.text = "DIAGNOSTICS | Player node missing | world nodes: %d" % world_nodes

func get_move_vector() -> Vector2:
    return move_vector

func consume_jump_request() -> bool:
    var value := jump_requested
    jump_requested = false
    return value

func get_sprint_pressed() -> bool:
    return sprint_pressed

func _input(event: InputEvent) -> void:
    var screen := get_viewport().get_visible_rect().size
    if event is InputEventScreenTouch:
        if event.pressed:
            if event.position.x > screen.x - 145 and event.position.y > screen.y - 160:
                touch_status = "JUMP touch detected"
                jump_touch_id = event.index
                jump_requested = true
            elif event.position.x > screen.x - 270 and event.position.x <= screen.x - 145 and event.position.y > screen.y - 145:
                touch_status = "SPRINT touch detected"
                sprint_touch_id = event.index
                sprint_pressed = true
            elif event.position.x < screen.x * 0.55 and event.position.y > screen.y * 0.35 and move_touch_id == -1:
                touch_status = "MOVE touch detected"
                move_touch_id = event.index
                move_origin = Vector2(min(105.0, screen.x * 0.22), screen.y - 105.0)
                _update_move(event.position)
            elif event.position.x >= screen.x * 0.55 and look_touch_id == -1:
                touch_status = "LOOK touch detected"
                look_touch_id = event.index
        else:
            touch_status = "touch released"
            if event.index == move_touch_id:
                move_touch_id = -1
                move_vector = Vector2.ZERO
                _center_knob()
            if event.index == look_touch_id:
                look_touch_id = -1
            if event.index == jump_touch_id:
                jump_touch_id = -1
            if event.index == sprint_touch_id:
                sprint_touch_id = -1
                sprint_pressed = false
    elif event is InputEventScreenDrag:
        if event.index == move_touch_id:
            touch_status = "MOVE drag detected"
            _update_move(event.position)
        elif event.index == look_touch_id:
            var player := get_parent().get_node_or_null("Player")
            if player != null:
                player.add_touch_look(event.relative)

func _update_move(point: Vector2) -> void:
    var delta := point - move_origin
    move_vector = Vector2(delta.x / 62.0, delta.y / 62.0).limit_length(1.0)
    joystick_knob.position = move_origin + move_vector * 62.0 - joystick_knob.size * 0.5

func _center_knob() -> void:
    if joystick_knob != null and joystick_base != null:
        joystick_knob.position = joystick_base.global_position + joystick_base.size * 0.5 - joystick_knob.size * 0.5
