from pygltflib import GLTF2

path = "assets/characters/71093_walk_test.glb"
gltf = GLTF2().load(path)

animations = {animation.name: animation for animation in (gltf.animations or [])}
required_clips = ("Idle-loop", "Walk-loop")
for name in required_clips:
    if name not in animations:
        raise SystemExit(f"Missing required animation: {name}")

walk = animations["Walk-loop"]
targets = {
    gltf.nodes[channel.target.node].name
    for channel in walk.channels
    if channel.target is not None and channel.target.node is not None
}
required_bones = {
    "LeftUpperLeg", "RightUpperLeg",
    "LeftLowerLeg", "RightLowerLeg",
    "LeftFoot", "RightFoot",
    "LeftUpperArm", "RightUpperArm",
}
missing = required_bones - targets
if missing:
    raise SystemExit("Walk animation is missing bone channels: " + ", ".join(sorted(missing)))

for animation in animations.values():
    for sampler in animation.samplers:
        input_count = gltf.accessors[sampler.input].count
        output_count = gltf.accessors[sampler.output].count
        if input_count != output_count:
            raise SystemExit(
                f"{animation.name}: sampler key count mismatch "
                f"({input_count} input, {output_count} output)"
            )

print("Character animation validation passed.")
print("Clips:", ", ".join(required_clips))
print("Walk bone channels:", len(targets))
