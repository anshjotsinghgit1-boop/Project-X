extends CharacterBody3D

@export var walk_speed := 5.2
@export var sprint_multiplier := 1.55
@export var acceleration := 22.0
@export var deceleration := 28.0
@export var gravity := 18.0
@export var jump_velocity := 6.0
@export var look_sensitivity := 0.004
@export var pitch_limit := 1.05

@onready var camera_pivot: Node3D = $CameraPivot
var _move_input := Vector2.ZERO
var _sprinting := false
var _look_touch_index := -1
var _move_touch_index := -1
var _move_touch_origin := Vector2.ZERO
var _move_touch_radius := 105.0

# Handle movement directly on the player so movement does not depend on
# the joystick Control receiving GUI events correctly on every Android device.
func _input(event: InputEvent) -> void:
    var screen_width := get_viewport().get_visible_rect().size.x
    if event is InputEventScreenTouch:
        if event.pressed and _move_touch_index == -1 and event.position.x < screen_width * 0.48:
            _move_touch_index = event.index
            _move_touch_origin = event.position
            _move_input = Vector2.ZERO
        elif not event.pressed and event.index == _move_touch_index:
            _move_touch_index = -1
            _move_input = Vector2.ZERO
    elif event is InputEventScreenDrag and event.index == _move_touch_index:
        var drag := (event.position - _move_touch_origin) / _move_touch_radius
        _move_input = Vector2(drag.x, drag.y).limit_length(1.0)

func _ready() -> void:
    _setup_keyboard_controls()
    if ResourceLoader.exists("res://assets/character.glb"):
        var character_scene := load("res://assets/character.glb") as PackedScene
        if character_scene:
            var model := character_scene.instantiate()
            add_child(model)
            $Body.visible = false
    _create_mobile_controls()

func _setup_keyboard_controls() -> void:
    var bindings := {
        "move_left": [KEY_A, KEY_LEFT],
        "move_right": [KEY_D, KEY_RIGHT],
        "move_forward": [KEY_W, KEY_UP],
        "move_back": [KEY_S, KEY_DOWN]
    }
    for action in bindings:
        if not InputMap.has_action(action):
            InputMap.add_action(action)
        for keycode in bindings[action]:
            var key_event := InputEventKey.new()
            key_event.physical_keycode = keycode
            if not InputMap.action_has_event(action, key_event):
                InputMap.action_add_event(action, key_event)

func _create_mobile_controls() -> void:
    var layer := CanvasLayer.new()
    layer.name = "MobileControls"
    layer.layer = 10
    add_child(layer)

    var ui := Control.new()
    ui.name = "TouchUI"
    ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    ui.mouse_filter = Control.MOUSE_FILTER_PASS
    layer.add_child(ui)

    var look_area := Control.new()
    look_area.name = "CameraLookArea"
    look_area.anchor_left = 0.40
    look_area.anchor_right = 1.0
    look_area.anchor_bottom = 1.0
    look_area.mouse_filter = Control.MOUSE_FILTER_STOP
    ui.add_child(look_area)
    look_area.gui_input.connect(_on_look_area_input)

    var joystick_script = load("res://scripts/mobile_joystick.gd")
    if joystick_script:
        var joystick: Control = joystick_script.new()
        joystick.name = "MovementJoystick"
        joystick.anchor_left = 0.0
        joystick.anchor_top = 1.0
        joystick.anchor_right = 0.0
        joystick.anchor_bottom = 1.0
        joystick.offset_left = 28.0
        joystick.offset_top = -258.0
        joystick.offset_right = 258.0
        joystick.offset_bottom = -28.0
        ui.add_child(joystick)
        joystick.vector_changed.connect(_on_joystick_changed)

    var jump_button := _make_action_button("JUMP", Vector2(-142, -218), Vector2(116, 90))
    ui.add_child(jump_button)
    jump_button.button_down.connect(_jump)

    var sprint_button := _make_action_button("SPRINT", Vector2(-270, -126), Vector2(116, 78))
    ui.add_child(sprint_button)
    sprint_button.button_down.connect(func(): _sprinting = true)
    sprint_button.button_up.connect(func(): _sprinting = false)

func _make_action_button(caption: String, offset: Vector2, button_size: Vector2) -> Button:
    var button := Button.new()
    button.text = caption
    button.focus_mode = Control.FOCUS_NONE
    button.custom_minimum_size = button_size
    button.anchor_left = 1.0
    button.anchor_top = 1.0
    button.anchor_right = 1.0
    button.anchor_bottom = 1.0
    button.offset_left = offset.x
    button.offset_top = offset.y
    button.offset_right = offset.x + button_size.x
    button.offset_bottom = offset.y + button_size.y
    button.add_theme_font_size_override("font_size", 20)
    return button

func _on_joystick_changed(value: Vector2) -> void:
    _move_input = value.limit_length(1.0)

func _on_look_area_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed and _look_touch_index == -1:
            _look_touch_index = event.index
        elif not event.pressed and event.index == _look_touch_index:
            _look_touch_index = -1
    elif event is InputEventScreenDrag and event.index == _look_touch_index:
        _apply_look(event.relative)
    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        _apply_look(event.relative)

func _apply_look(delta: Vector2) -> void:
    rotate_y(-delta.x * look_sensitivity)
    camera_pivot.rotation.x = clamp(camera_pivot.rotation.x - delta.y * look_sensitivity, -pitch_limit, pitch_limit)

func _jump() -> void:
    # Keep the mobile jump button responsive even if terrain-floor detection
    # has not settled on the first frames after spawning.
    velocity.y = jump_velocity

func _physics_process(delta: float) -> void:
    var input_dir := _move_input
    if input_dir.length() < 0.08:
        input_dir = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
    var local_dir := Vector3(input_dir.x, 0.0, input_dir.y)
    var direction := (global_transform.basis * local_dir).normalized()
    var speed := walk_speed * (sprint_multiplier if _sprinting else 1.0)
    var rate := acceleration if direction.length_squared() > 0.001 else deceleration
    velocity.x = move_toward(velocity.x, direction.x * speed, rate * delta)
    velocity.z = move_toward(velocity.z, direction.z * speed, rate * delta)

    if not is_on_floor():
        velocity.y -= gravity * delta
    elif velocity.y < 0.0:
        velocity.y = 0.0
    move_and_slide()
