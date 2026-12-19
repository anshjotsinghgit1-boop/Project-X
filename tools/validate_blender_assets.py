from pygltflib import GLTF2

player = GLTF2().load("assets/characters/mumbai_player.glb")
if not player.meshes or not player.nodes or not player.skins:
    raise SystemExit("Player GLB must contain renderable meshes and an armature skin.")
if not any(node.skin is not None for node in player.nodes):
    raise SystemExit("No player mesh is bound to the armature skin.")
joint_names = {
    player.nodes[joint].name
    for skin in player.skins
    for joint in skin.joints
    if player.nodes[joint].name
}
required_bones = {
    "Hips", "Chest", "Head",
    "LeftUpperLeg", "LeftLowerLeg",
    "RightUpperLeg", "RightLowerLeg",
    "LeftUpperArm", "LeftLowerArm",
    "RightUpperArm", "RightLowerArm",
}
missing = required_bones - joint_names
if missing:
    raise SystemExit("Player skin is missing bones: " + ", ".join(sorted(missing)))

car = GLTF2().load("assets/vehicles/mumbai_sedan.glb")
if not car.meshes or not any(node.mesh is not None for node in car.nodes):
    raise SystemExit("Sedan GLB contains no renderable mesh.")

print("Blender asset validation passed.")
print("Player meshes:", len(player.meshes), "skin joints:", len(joint_names))
print("Sedan meshes:", len(car.meshes))
