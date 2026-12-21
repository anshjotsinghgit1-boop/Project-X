extends CharacterBody3D

@export var move_speed := 5.0
@export var gravity := 18.0
@export var look_sensitivity := 0.004
@export var pitch_limit := 1.15

@onready var camera_pivot: Node3D = $CameraPivot
var look_touch_index := -1

func _ready() -> void:
    if ResourceLoader.exists("res://assets/character.glb"):
        var character_scene := load("res://assets/character.glb") as PackedScene
        if character_scene:
            var model := character_scene.instantiate()
            add_child(model)
            $Body.visible = false

func _unhandled_input(event: InputEvent) -> void:
    # Drag anywhere on the screen to orbit the camera on touch devices.
    if event is InputEventScreenTouch:
        if event.pressed and look_touch_index == -1:
            look_touch_index = event.index
        elif not event.pressed and event.index == look_touch_index:
            look_touch_index = -1
    elif event is InputEventScreenDrag and event.index == look_touch_index:
        _apply_look(event.relative)
    elif event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
        _apply_look(event.relative)

func _apply_look(delta: Vector2) -> void:
    rotate_y(-delta.x * look_sensitivity)
    camera_pivot.rotation.x = clamp(
        camera_pivot.rotation.x - delta.y * look_sensitivity,
        -pitch_limit,
        pitch_limit
    )

func _physics_process(delta: float) -> void:
    var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
    var local_dir := Vector3(input_dir.x, 0.0, input_dir.y)
    var direction := (global_transform.basis * local_dir).normalized()
    velocity.x = direction.x * move_speed
    velocity.z = direction.z * move_speed
    if not is_on_floor():
        velocity.y -= gravity * delta
    else:
        velocity.y = 0.0
    move_and_slide()
