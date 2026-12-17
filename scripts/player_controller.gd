extends CharacterBody3D

@export var move_speed: float = 6.0
@export var sprint_speed: float = 9.0
@export var jump_velocity: float = 4.8
@export var mouse_sensitivity: float = 0.0025
@export var touch_look_sensitivity: float = 0.0032

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camera_pitch := -0.12
var hud: Node
var character_root: Node3D

@onready var pivot: Node3D = $CameraPivot

func _ready() -> void:
    Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
    hud = get_node_or_null("../HUD")
    _build_character()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
        _rotate_camera(event.relative * mouse_sensitivity)
    elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
        Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
    elif event is InputEventKey and event.keycode == KEY_ESCAPE and event.pressed:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _rotate_camera(delta: Vector2) -> void:
    rotate_y(-delta.x)
    camera_pitch = clamp(camera_pitch - delta.y, -0.75, 0.25)
    pivot.rotation.x = camera_pitch

func add_touch_look(delta: Vector2) -> void:
    _rotate_camera(delta * touch_look_sensitivity)

func _physics_process(delta: float) -> void:
    if not is_on_floor():
        velocity.y -= gravity * delta
    else:
        var jump_now := Input.is_action_just_pressed("jump")
        if hud != null and hud.has_method("consume_jump_request"):
            jump_now = jump_now or hud.consume_jump_request()
        if jump_now:
            velocity.y = jump_velocity

    var input_vector := Vector2(
        Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
        Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
    )
    if hud != null and hud.has_method("get_move_vector"):
        input_vector += hud.get_move_vector()
    input_vector = input_vector.limit_length(1.0)

    # Use yaw only, so camera pitch never changes the movement direction.
    var yaw_basis := Basis(Vector3.UP, pivot.global_rotation.y)
    var camera_forward := yaw_basis * Vector3(0, 0, -1)
    var camera_right := yaw_basis * Vector3.RIGHT
    var direction := (camera_right * input_vector.x + camera_forward * -input_vector.y).normalized()

    var sprinting := Input.is_key_pressed(KEY_SHIFT)
    if hud != null and hud.has_method("get_sprint_pressed"):
        sprinting = sprinting or hud.get_sprint_pressed()
    var speed := sprint_speed if sprinting else move_speed

    if direction.length() > 0.01:
        velocity.x = direction.x * speed
        velocity.z = direction.z * speed
        if input_vector.y < -0.18:
            var target_yaw := atan2(-direction.x, -direction.z)
            rotation.y = lerp_angle(rotation.y, target_yaw, min(1.0, 9.0 * delta))
    else:
        velocity.x = move_toward(velocity.x, 0.0, move_speed * 10.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, move_speed * 10.0 * delta)

    move_and_slide()

func _build_character() -> void:
    var old_visual := get_node_or_null("Visual")
    if old_visual is MeshInstance3D:
        old_visual.visible = false

    character_root = Node3D.new()
    character_root.name = "CharacterModel"
    add_child(character_root)

    # The collision capsule is centered on the player origin. Keep the model
    # centered on that same origin, with the feet at approximately -0.9m.
    _make_part("Torso", CapsuleMesh.new(), Vector3(0, -0.02, 0), Vector3(0.29, 0.43, 0.19), Color(0.08, 0.25, 0.68))
    _make_part("Neck", CylinderMesh.new(), Vector3(0, 0.48, 0), Vector3(0.11, 0.10, 0.11), Color(0.66, 0.45, 0.32))
    _make_part("Head", SphereMesh.new(), Vector3(0, 0.68, 0), Vector3(0.23, 0.25, 0.22), Color(0.72, 0.51, 0.37))
    _make_part("Hair", SphereMesh.new(), Vector3(0, 0.82, 0.015), Vector3(0.235, 0.13, 0.225), Color(0.075, 0.055, 0.045))
    _make_part("LeftArm", CapsuleMesh.new(), Vector3(-0.34, -0.05, 0), Vector3(0.105, 0.34, 0.105), Color(0.72, 0.51, 0.37))
    _make_part("RightArm", CapsuleMesh.new(), Vector3(0.34, -0.05, 0), Vector3(0.105, 0.34, 0.105), Color(0.72, 0.51, 0.37))
    _make_part("LeftLeg", CapsuleMesh.new(), Vector3(-0.14, -0.58, 0), Vector3(0.13, 0.34, 0.13), Color(0.10, 0.12, 0.17))
    _make_part("RightLeg", CapsuleMesh.new(), Vector3(0.14, -0.58, 0), Vector3(0.13, 0.34, 0.13), Color(0.10, 0.12, 0.17))
    _make_part("LeftShoe", BoxMesh.new(), Vector3(-0.14, -0.84, -0.055), Vector3(0.17, 0.09, 0.29), Color(0.035, 0.04, 0.05))
    _make_part("RightShoe", BoxMesh.new(), Vector3(0.14, -0.84, -0.055), Vector3(0.17, 0.09, 0.29), Color(0.035, 0.04, 0.05))

func _make_part(label: String, mesh: Mesh, pos: Vector3, scale_value: Vector3, tint: Color) -> void:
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
