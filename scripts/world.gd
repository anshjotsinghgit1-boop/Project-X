extends Node3D

func _ready() -> void:
    if ResourceLoader.exists("res://assets/environment.glb"):
        var environment_scene := load("res://assets/environment.glb") as PackedScene
        if environment_scene:
            var environment := environment_scene.instantiate()
            add_child(environment)
            _add_terrain_collision(environment)

func _add_terrain_collision(root: Node) -> void:
    var pending: Array[Node] = [root]
    while not pending.is_empty():
        var node: Node = pending.pop_back()
        if node is MeshInstance3D and node.name.begins_with("Terrain"):
            (node as MeshInstance3D).create_trimesh_collision()
        for child in node.get_children():
            pending.append(child)
