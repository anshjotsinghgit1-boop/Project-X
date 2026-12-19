extends CanvasLayer

@export var show_diagnostics := false

var move_touch_id := -1
var look_touch_id := -1
var jump_touch_id := -1
var sprint_touch_id := -1
var punch_touch_id := -1
var drive_touch_id := -1
var power_touch_id := -1
var move_origin := Vector2.ZERO
var move_vector := Vector2.ZERO
var jump_requested := false
var sprint_pressed := false
var joystick_base: Panel
var joystick_knob: Panel
var diagnostic_label: Label
var touch_status := "waiting for touch"
var diagnostic_timer := 0.0
var default_joystick_position := Vector2.ZERO
var health_fill: ColorRect
var power_fill: ColorRect
var health_value_label: Label
var power_value_label: Label
var city_map: Control
const JOYSTICK_RADIUS := 66.0

func _ready() -> void:
    layer = 10
    _build_hud()

func _build_hud() -> void:
    var screen := get_viewport().get_visible_rect().size
    default_joystick_position = Vector2(28, screen.y - 182)

    diagnostic_label = Label.new()
    diagnostic_label.name = "LiveDiagnostics"
    diagnostic_label.position = Vector2(16, 42)
    diagnostic_label.size = Vector2(760, 150)
    diagnostic_label.add_theme_font_size_override("font_size", 17)
    diagnostic_label.add_theme_color_override("font_color", Color.WHITE)
    diagnostic_label.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.04, 1.0))
    diagnostic_label.add_theme_constant_override("outline_size", 5)
    diagnostic_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    diagnostic_label.visible = show_diagnostics
    add_child(diagnostic_label)

    joystick_base = Panel.new()
    var base_style := StyleBoxFlat.new()
    base_style.bg_color = Color(0.03, 0.05, 0.08, 0.34)
    base_style.set_corner_radius_all(77)
    base_style.set_border_width_all(2)
    base_style.border_color = Color(0.78, 0.84, 0.92, 0.24)
    joystick_base.add_theme_stylebox_override("panel", base_style)
    joystick_base.size = Vector2(154, 154)
    joystick_base.position = Vector2(28, -182)
    joystick_base.anchor_top = 1.0
    joystick_base.anchor_bottom = 1.0
    joystick_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(joystick_base)

    joystick_knob = Panel.new()
    var knob_style := StyleBoxFlat.new()
    knob_style.bg_color = Color(0.88, 0.92, 1.0, 0.82)
    knob_style.set_corner_radius_all(31)
    knob_style.set_border_width_all(2)
    knob_style.border_color = Color(1.0, 1.0, 1.0, 0.58)
    joystick_knob.add_theme_stylebox_override("panel", knob_style)
    joystick_knob.size = Vector2(62, 62)
    joystick_knob.anchor_top = 1.0
    joystick_knob.anchor_bottom = 1.0
    joystick_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(joystick_knob)
    _center_knob()

    _add_visual_button("DRIVE / EXIT", Vector2(-490, -128), Vector2(-370, -34), Color(0.42, 0.22, 0.08, 0.94))
    _add_visual_button("PUNCH", Vector2(-362, -128), Vector2(-250, -34), Color(0.58, 0.12, 0.12, 0.94))
    _add_visual_button("SPRINT", Vector2(-242, -118), Vector2(-132, -42), Color(0.10, 0.30, 0.58, 0.92))
    _add_visual_button("JUMP", Vector2(-122, -126), Vector2(-20, -30), Color(0.10, 0.48, 0.27, 0.94))
    _add_visual_button("POWER", Vector2(-122, -238), Vector2(-20, -148), Color(0.45, 0.20, 0.62, 0.95))
    _build_status_bars()
    _build_city_map()


func _build_city_map() -> void:
    var map_script := load("res://scripts/city_map.gd")
    if map_script == null:
        return
    city_map = Control.new()
    city_map.name = "CityMap"
    city_map.set_script(map_script)
    city_map.anchor_left = 1.0
    city_map.anchor_right = 1.0
    city_map.anchor_top = 0.0
    city_map.anchor_bottom = 0.0
    city_map.offset_left = -190
    city_map.offset_top = 14
    city_map.offset_right = -14
    city_map.offset_bottom = 190
    add_child(city_map)
    var player := get_parent().get_node_or_null("Player") as Node3D
    if player != null and city_map.has_method("setup_player"):
        city_map.setup_player(player)

func _build_status_bars() -> void:
    var health_back := ColorRect.new()
    health_back.position = Vector2(16, 56)
    health_back.size = Vector2(190, 14)
    health_back.color = Color(0.08, 0.08, 0.10, 0.82)
    health_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(health_back)
    health_fill = ColorRect.new()
    health_fill.size = health_back.size
    health_fill.color = Color(0.20, 0.82, 0.34, 0.98)
    health_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    health_back.add_child(health_fill)
    health_value_label = Label.new()
    health_value_label.text = "HEALTH 100"
    health_value_label.position = Vector2(0, -20)
    health_value_label.add_theme_font_size_override("font_size", 15)
    health_value_label.add_theme_color_override("font_color", Color.WHITE)
    health_value_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03))
    health_value_label.add_theme_constant_override("outline_size", 4)
    health_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    health_back.add_child(health_value_label)

    var power_back := ColorRect.new()
    power_back.position = Vector2(16, 91)
    power_back.size = Vector2(190, 14)
    power_back.color = Color(0.08, 0.08, 0.10, 0.82)
    power_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
    add_child(power_back)
    power_fill = ColorRect.new()
    power_fill.size = Vector2(0, 14)
    power_fill.color = Color(0.62, 0.28, 0.96, 0.98)
    power_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
    power_back.add_child(power_fill)
    power_value_label = Label.new()
    power_value_label.text = "POWER 0%"
    power_value_label.position = Vector2(0, -20)
    power_value_label.add_theme_font_size_override("font_size", 15)
    power_value_label.add_theme_color_override("font_color", Color.WHITE)
    power_value_label.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.03))
    power_value_label.add_theme_constant_override("outline_size", 4)
    power_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
    power_back.add_child(power_value_label)

func _add_visual_button(text_value: String, top_left: Vector2, bottom_right: Vector2, tint: Color) -> void:
    var panel := Panel.new()
    var button_style := StyleBoxFlat.new()
    button_style.bg_color = tint
    button_style.set_corner_radius_all(16)
    button_style.set_border_width_all(1)
    button_style.border_color = Color(1.0, 1.0, 1.0, 0.22)
    panel.add_theme_stylebox_override("panel", button_style)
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
    if diagnostic_timer < 0.12:
        return
    diagnostic_timer = 0.0
    var player := get_parent().get_node_or_null("Player") as CharacterBody3D
    if player != null:
        var health_amount := clampf(float(player.get("health")) / 100.0, 0.0, 1.0)
        var power_amount := clampf(float(player.get("power")) / 100.0, 0.0, 1.0)
        health_fill.size = Vector2(190.0 * health_amount, 14.0)
        power_fill.size = Vector2(190.0 * power_amount, 14.0)
        health_value_label.text = "HEALTH %d" % int(health_amount * 100.0)
        power_value_label.text = "POWER %d%%" % int(power_amount * 100.0)
    if diagnostic_label == null:
        return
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
        if city_map != null and bool(city_map.get("expanded")):
            return
        if city_map != null and event.pressed and event.position.x > screen.x - 205.0 and event.position.y < 205.0:
            city_map.toggle_map()
            return
        if event.pressed:
            if _is_power_zone(event.position, screen) and power_touch_id == -1:
                power_touch_id = event.index
                var player_power := get_parent().get_node_or_null("Player")
                if player_power != null:
                    player_power.request_power()
                touch_status = "POWER touch detected"
            elif _is_jump_zone(event.position, screen) and jump_touch_id == -1:
                jump_touch_id = event.index
                jump_requested = true
                touch_status = "JUMP touch detected"
            elif _is_sprint_zone(event.position, screen) and sprint_touch_id == -1:
                sprint_touch_id = event.index
                sprint_pressed = true
                touch_status = "SPRINT touch detected"
            elif _is_punch_zone(event.position, screen) and punch_touch_id == -1:
                punch_touch_id = event.index
                var player_punch := get_parent().get_node_or_null("Player")
                if player_punch != null:
                    player_punch.request_punch()
                touch_status = "PUNCH touch detected"
            elif _is_drive_zone(event.position, screen) and drive_touch_id == -1:
                drive_touch_id = event.index
                var player_drive := get_parent().get_node_or_null("Player")
                if player_drive != null:
                    player_drive.request_enter_exit_vehicle()
                touch_status = "DRIVE touch detected"
            elif move_touch_id == -1 and event.position.x < screen.x * 0.62 and event.position.y > screen.y * 0.30:
                move_touch_id = event.index
                move_origin = event.position
                move_vector = Vector2.ZERO
                _place_joystick(move_origin)
                touch_status = "MOVE touch detected"
            elif look_touch_id == -1 and event.position.x >= screen.x * 0.38:
                # The right thumb owns camera look while the left thumb keeps
                # controlling the joystick. Each finger keeps its own touch ID.
                look_touch_id = event.index
                touch_status = "RIGHT THUMB: CAMERA LOOK"
        else:
            _release_touch(event.index)
    elif event is InputEventScreenDrag:
        if event.index == move_touch_id:
            _update_move(event.position)
            touch_status = "MOVE drag detected"
        elif event.index == look_touch_id:
            var player := get_parent().get_node_or_null("Player")
            if player != null:
                player.add_touch_look(event.relative)
                touch_status = "LOOK drag detected"

func _is_power_zone(point: Vector2, screen: Vector2) -> bool:
    return point.x > screen.x - 145.0 and point.y > screen.y - 260.0 and point.y <= screen.y - 165.0

func _is_jump_zone(point: Vector2, screen: Vector2) -> bool:
    return point.x > screen.x - 145.0 and point.y > screen.y - 160.0

func _is_sprint_zone(point: Vector2, screen: Vector2) -> bool:
    return point.x > screen.x - 270.0 and point.x <= screen.x - 145.0 and point.y > screen.y - 145.0

func _is_punch_zone(point: Vector2, screen: Vector2) -> bool:
    return point.x > screen.x - 365.0 and point.x <= screen.x - 250.0 and point.y > screen.y - 155.0

func _is_drive_zone(point: Vector2, screen: Vector2) -> bool:
    return point.x > screen.x - 490.0 and point.x <= screen.x - 370.0 and point.y > screen.y - 155.0

func _release_touch(index: int) -> void:
    touch_status = "touch released"
    if index == move_touch_id:
        move_touch_id = -1
        move_vector = Vector2.ZERO
        _restore_joystick()
    if index == look_touch_id:
        look_touch_id = -1
    if index == jump_touch_id:
        jump_touch_id = -1
    if index == sprint_touch_id:
        sprint_touch_id = -1
        sprint_pressed = false
    if index == punch_touch_id:
        punch_touch_id = -1
    if index == drive_touch_id:
        drive_touch_id = -1
    if index == power_touch_id:
        power_touch_id = -1

func _place_joystick(center: Vector2) -> void:
    joystick_base.position = center - joystick_base.size * 0.5
    joystick_base.anchor_left = 0.0
    joystick_base.anchor_right = 0.0
    joystick_base.anchor_top = 0.0
    joystick_base.anchor_bottom = 0.0
    joystick_knob.anchor_left = 0.0
    joystick_knob.anchor_right = 0.0
    joystick_knob.anchor_top = 0.0
    joystick_knob.anchor_bottom = 0.0
    _center_knob()

func _restore_joystick() -> void:
    var screen := get_viewport().get_visible_rect().size
    joystick_base.anchor_left = 0.0
    joystick_base.anchor_right = 0.0
    joystick_base.anchor_top = 0.0
    joystick_base.anchor_bottom = 0.0
    joystick_base.position = Vector2(28.0, screen.y - 182.0)
    _center_knob()

func _update_move(point: Vector2) -> void:
    var delta := point - move_origin
    var raw_vector := delta / JOYSTICK_RADIUS
    var strength := minf(raw_vector.length(), 1.0)
    # Small centre dead-zone filters accidental finger jitter.
    if strength < 0.10:
        move_vector = Vector2.ZERO
    else:
        var adjusted_strength := (strength - 0.10) / 0.90
        move_vector = raw_vector.normalized() * adjusted_strength
    joystick_knob.position = move_origin + raw_vector.limit_length(1.0) * JOYSTICK_RADIUS - joystick_knob.size * 0.5

func _center_knob() -> void:
    if joystick_knob != null and joystick_base != null:
        joystick_knob.position = joystick_base.position + joystick_base.size * 0.5 - joystick_knob.size * 0.5

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        move_touch_id = -1
        look_touch_id = -1
        jump_touch_id = -1
        sprint_touch_id = -1
        punch_touch_id = -1
        drive_touch_id = -1
        power_touch_id = -1
        move_vector = Vector2.ZERO
        jump_requested = false
        sprint_pressed = false
        if joystick_base != null:
            _restore_joystick()
