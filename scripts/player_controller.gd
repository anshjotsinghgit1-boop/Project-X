extends CharacterBody3D

@export var move_speed := 6.0
@export var sprint_speed := 9.0
@export var jump_velocity := 5.0
@export var touch_look_sensitivity := 0.003

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camera_pitch := -0.12
var hud: Node
var character_root: Node3D
var debug_input_vector := Vector2.ZERO

@onready var pivot: Node3D = $CameraPivot

func _ready() -> void:
    hud = get_node_or_null("../HUD")
    pivot.rotation.x = camera_pitch
    _build_character()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func add_touch_look(delta: Vector2) -> void:
    rotate_y(-delta.x * touch_look_sensitivity)
    camera_pitch = clamp(camera_pitch - delta.y * touch_look_sensitivity, -0.65, 0.22)
    pivot.rotation.x = camera_pitch

func _physics_process(delta: float) -> void:
    if not is_on_floor():
        velocity.y -= gravity * delta
    else:
        var jump_now := Input.is_action_just_pressed("jump")
        if hud != null:
            jump_now = jump_now or hud.consume_jump_request()
        if jump_now:
            velocity.y = jump_velocity

    var input_vector := Vector2(
        Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
        Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
    )
    if hud != null:
        input_vector += hud.get_move_vector()
    input_vector = input_vector.limit_length(1.0)
    debug_input_vector = input_vector

    var yaw := global_rotation.y
    var forward := Vector3(sin(yaw), 0.0, -cos(yaw))
    var right := Vector3(cos(yaw), 0.0, sin(yaw))
    var direction := (right * input_vector.x + forward * -input_vector.y).normalized()

    var sprinting := Input.is_key_pressed(KEY_SHIFT)
    if hud != null:
        sprinting = sprinting or hud.get_sprint_pressed()
    var speed := sprint_speed if sprinting else move_speed

    if direction.length_squared() > 0.001:
        velocity.x = direction.x * speed
        velocity.z = direction.z * speed
        if input_vector.y < -0.18:
            var target_yaw := atan2(-direction.x, -direction.z)
            rotation.y = lerp_angle(rotation.y, target_yaw, min(1.0, 8.0 * delta))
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

    _part("Torso", CapsuleMesh.new(), Vector3(0, -0.02, 0), Vector3(0.30, 0.43, 0.20), Color(0.08, 0.25, 0.68))
    _part("Neck", CylinderMesh.new(), Vector3(0, 0.43, 0), Vector3(0.11, 0.10, 0.11), Color(0.66, 0.45, 0.32))
    _part("Head", SphereMesh.new(), Vector3(0, 0.66, 0), Vector3(0.23, 0.25, 0.22), Color(0.72, 0.51, 0.37))
    _part("Hair", SphereMesh.new(), Vector3(0, 0.80, 0.015), Vector3(0.235, 0.13, 0.225), Color(0.075, 0.055, 0.045))
    _part("LeftArm", CapsuleMesh.new(), Vector3(-0.35, -0.06, 0), Vector3(0.105, 0.34, 0.105), Color(0.72, 0.51, 0.37))
    _part("RightArm", CapsuleMesh.new(), Vector3(0.35, -0.06, 0), Vector3(0.105, 0.34, 0.105), Color(0.72, 0.51, 0.37))
    _part("LeftLeg", CapsuleMesh.new(), Vector3(-0.14, -0.57, 0), Vector3(0.13, 0.34, 0.13), Color(0.10, 0.12, 0.17))
    _part("RightLeg", CapsuleMesh.new(), Vector3(0.14, -0.57, 0), Vector3(0.13, 0.34, 0.13), Color(0.10, 0.12, 0.17))
    _part("LeftShoe", BoxMesh.new(), Vector3(-0.14, -0.84, -0.055), Vector3(0.17, 0.09, 0.29), Color(0.035, 0.04, 0.05))
    _part("RightShoe", BoxMesh.new(), Vector3(0.14, -0.84, -0.055), Vector3(0.17, 0.09, 0.29), Color(0.035, 0.04, 0.05))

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
