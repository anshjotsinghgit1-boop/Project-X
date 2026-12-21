extends Node3D

func _ready() -> void:
    if ResourceLoader.exists("res://assets/environment.glb"):
        var environment_scene := load("res://assets/environment.glb") as PackedScene
        if environment_scene:
            add_child(environment_scene.instantiate())
