extends CharacterBody3D

@export var move_speed: float = 6.0
@export var sprint_speed: float = 9.0
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.0025
@export var touch_look_sensitivity: float = 0.006

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camera_pitch := -0.12

@onready var pivot: Node3D = $CameraPivot

func _ready() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _rotate_camera(event.relative * mouse_sensitivity)
    elif event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _rotate_camera(delta: Vector2) -> void:
    rotate_y(-delta.x)
    camera_pitch = clamp(camera_pitch - delta.y, -0.9, 0.35)
    pivot.rotation.x = camera_pitch

func add_touch_look(delta: Vector2) -> void:
    _rotate_camera(delta * touch_look_sensitivity)

func _physics_process(delta: float) -> void:
    if not is_on_floor():
        velocity.y -= gravity * delta
    elif Input.is_action_just_pressed("jump"):
        velocity.y = jump_velocity

    var input_vector := Vector2(
        Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
        Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
    )

    if has_node("../HUD"):
        input_vector += get_node("../HUD").get_move_vector()

    input_vector = input_vector.limit_length(1.0)
    var direction := (global_transform.basis * Vector3(input_vector.x, 0, input_vector.y)).normalized()
    var speed := sprint_speed if Input.is_key_pressed(KEY_SHIFT) else move_speed

    if direction.length() > 0.01:
        velocity.x = direction.x * speed
        velocity.z = direction.z * speed
        var target_yaw := atan2(-direction.x, -direction.z)
        rotation.y = lerp_angle(rotation.y, target_yaw, 8.0 * delta)
    else:
        velocity.x = move_toward(velocity.x, 0.0, move_speed * 7.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, move_speed * 7.0 * delta)

    move_and_slide()
