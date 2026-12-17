extends CharacterBody3D

@export var move_speed: float = 6.0
@export var sprint_speed: float = 9.0
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.0025
@export var touch_look_sensitivity: float = 0.0042

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camera_pitch := -0.12
var hud: Node
var character_root: Node3D

@onready var pivot: Node3D = $CameraPivot

func _ready() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    hud = get_node_or_null("../HUD")
    _build_character()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _rotate_camera(event.relative * mouse_sensitivity)
    elif event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _rotate_camera(delta: Vector2) -> void:
    rotate_y(-delta.x)
    camera_pitch = clamp(camera_pitch - delta.y, -0.85, 0.3)
    pivot.rotation.x = camera_pitch

func add_touch_look(delta: Vector2) -> void:
    _rotate_camera(delta * touch_look_sensitivity)

func _physics_process(delta: float) -> void:
    if not is_on_floor():
        velocity.y -= gravity * delta
    elif Input.is_action_just_pressed("jump") or (hud != null and hud.get_jump_pressed()):
        velocity.y = jump_velocity

    var input_vector := Vector2(
        Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
        Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
    )
    if hud != null:
        input_vector += hud.get_move_vector()
    input_vector = input_vector.limit_length(1.0)

    # Use the camera's flat basis, not the body's changing basis. This prevents
    # reverse movement from feeding the body's rotation back into its direction.
    var camera_forward := -pivot.global_basis.z
    camera_forward.y = 0.0
    camera_forward = camera_forward.normalized()
    var camera_right := pivot.global_basis.x
    camera_right.y = 0.0
    camera_right = camera_right.normalized()
    var direction := (camera_right * input_vector.x - camera_forward * input_vector.y).normalized()

    var sprinting := Input.is_key_pressed(KEY_SHIFT) or (hud != null and hud.get_sprint_pressed())
    var speed := sprint_speed if sprinting else move_speed
    if direction.length() > 0.01:
        velocity.x = direction.x * speed
        velocity.z = direction.z * speed
        # Only turn to face forward travel. Reverse and side-step input do not
        # spin the character around.
        if input_vector.y < -0.18:
            var target_yaw := atan2(-direction.x, -direction.z)
            rotation.y = lerp_angle(rotation.y, target_yaw, min(1.0, 7.5 * delta))
    else:
        velocity.x = move_toward(velocity.x, 0.0, move_speed * 8.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, move_speed * 8.0 * delta)

    move_and_slide()

func _build_character() -> void:
    var old_visual := get_node_or_null("Visual")
    if old_visual:
        old_visual.visible = false
    character_root = Node3D.new()
    character_root.name = "CharacterModel"
    add_child(character_root)
    _part("Torso", CapsuleMesh.new(), Vector3(0, 1.03, 0), Vector3(0.58, 0.82, 0.38), Color(0.12, 0.28, 0.62))
    _part("Head", SphereMesh.new(), Vector3(0, 1.72, 0), Vector3(0.34, 0.36, 0.32), Color(0.72, 0.52, 0.38))
    _part("Hair", SphereMesh.new(), Vector3(0, 1.88, 0.015), Vector3(0.35, 0.18, 0.34), Color(0.12, 0.09, 0.07))
    _part("LeftArm", CapsuleMesh.new(), Vector3(-0.39, 1.05, 0), Vector3(0.19, 0.68, 0.19), Color(0.72, 0.52, 0.38))
    _part("RightArm", CapsuleMesh.new(), Vector3(0.39, 1.05, 0), Vector3(0.19, 0.68, 0.19), Color(0.72, 0.52, 0.38))
    _part("LeftLeg", CapsuleMesh.new(), Vector3(-0.16, 0.39, 0), Vector3(0.22, 0.78, 0.23), Color(0.10, 0.12, 0.17))
    _part("RightLeg", CapsuleMesh.new(), Vector3(0.16, 0.39, 0), Vector3(0.22, 0.78, 0.23), Color(0.10, 0.12, 0.17))

func _part(label: String, mesh: Mesh, pos: Vector3, scale_value: Vector3, tint: Color) -> void:
    var item := MeshInstance3D.new()
    item.name = label
    item.mesh = mesh
    item.position = pos
    item.scale = scale_value
    var material := StandardMaterial3D.new()
    material.albedo_color = tint
    material.roughness = 0.78
    item.material_override = material
    character_root.add_child(item)
