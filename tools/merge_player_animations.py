#!/usr/bin/env python3
"""Merge separately exported Blender action GLBs into one animated player GLB."""
from copy import deepcopy
from pathlib import Path
from pygltflib import GLTF2

ROOT = Path("assets/characters")
BASE_PATH = ROOT / ".mumbai_player_idle_loop.glb"
OUTPUT = ROOT / "mumbai_player.glb"
OTHER_ACTIONS = ("walk_loop", "run_loop", "punch")

base = GLTF2().load(str(BASE_PATH))
blob = bytearray(base.binary_blob())

def append_animation_accessor(source, source_blob, accessor_index):
    accessor = deepcopy(source.accessors[accessor_index])
    if accessor.bufferView is None:
        raise RuntimeError("Animation accessor has no bufferView.")
    view = deepcopy(source.bufferViews[accessor.bufferView])
    start = int(view.byteOffset or 0)
    raw = source_blob[start:start + int(view.byteLength)]
    while len(blob) % 4:
        blob.append(0)
    view.buffer = 0
    view.byteOffset = len(blob)
    blob.extend(raw)
    new_view_index = len(base.bufferViews)
    base.bufferViews.append(view)
    accessor.bufferView = new_view_index
    new_accessor_index = len(base.accessors)
    base.accessors.append(accessor)
    return new_accessor_index

base_node_by_name = {}
for index, node in enumerate(base.nodes):
    if node.name:
        base_node_by_name[node.name] = index

for action_name in OTHER_ACTIONS:
    path = ROOT / f".mumbai_player_{action_name}.glb"
    source = GLTF2().load(str(path))
    source_blob = source.binary_blob()
    if not source.animations:
        raise RuntimeError(f"{path} has no exported animation.")
    for animation in source.animations:
        merged = deepcopy(animation)
        for sampler in merged.samplers:
            sampler.input = append_animation_accessor(source, source_blob, sampler.input)
            sampler.output = append_animation_accessor(source, source_blob, sampler.output)
        for channel in merged.channels:
            target = channel.target
            if target is None or target.node is None:
                continue
            source_name = source.nodes[target.node].name
            if source_name not in base_node_by_name:
                raise RuntimeError(f"Animation bone {source_name!r} is missing from base GLB.")
            target.node = base_node_by_name[source_name]
        base.animations.append(merged)

base.buffers[0].byteLength = len(blob)
base.set_binary_blob(bytes(blob))
base.save_binary(str(OUTPUT))

for path in [BASE_PATH] + [ROOT / f".mumbai_player_{name}.glb" for name in OTHER_ACTIONS]:
    path.unlink(missing_ok=True)

print("Merged player animations:", [animation.name for animation in base.animations])
print("Saved", OUTPUT)
