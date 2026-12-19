from pygltflib import GLTF2

player = GLTF2().load("assets/characters/mumbai_player.glb")
if not player.meshes or not player.nodes or not player.skins:
    raise SystemExit("Player GLB must contain renderable meshes and a skin.")
if not any(node.skin is not None for node in player.nodes):
    raise SystemExit("No player mesh is bound to the armature skin.")
if not player.animations:
    raise SystemExit("Player GLB contains no animation clips.")
animated_targets = {
    channel.target.node
    for animation in player.animations
    for channel in (animation.channels or [])
    if channel.target is not None and channel.target.node is not None
}
if not animated_targets:
    raise SystemExit("Player animations contain no animated bone nodes.")
names = [animation.name.lower() for animation in (player.animations or [])]
for required in ("idle", "walk", "run", "punch"):
    if not any(required in name for name in names):
        raise SystemExit(f"Player GLB is missing its {required} animation. Found: {names}")

car = GLTF2().load("assets/vehicles/mumbai_sedan.glb")
if not car.meshes or not any(node.mesh is not None for node in car.nodes):
    raise SystemExit("Sedan GLB contains no renderable mesh.")

print("Blender asset validation passed.")
print("Player meshes:", len(player.meshes), "animations:", names)
print("Sedan meshes:", len(car.meshes))
