extends CharacterBody3D

@export var move_speed := 5.0
@export var gravity := 18.0

func _ready() -> void:
    if ResourceLoader.exists("res://assets/character.glb"):
        var character_scene := load("res://assets/character.glb") as PackedScene
        if character_scene:
            var model := character_scene.instantiate()
            add_child(model)
            $Body.visible = false

func _physics_process(delta: float) -> void:
    var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
    var direction := Vector3(input_dir.x, 0.0, input_dir.y).normalized()
    velocity.x = direction.x * move_speed
    velocity.z = direction.z * move_speed
    if not is_on_floor():
        velocity.y -= gravity * delta
    else:
        velocity.y = 0.0
    move_and_slide()
