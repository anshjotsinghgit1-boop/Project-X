import numpy as np
from pygltflib import (
    GLTF2, BufferView, Accessor,
    Animation, AnimationSampler,
    AnimationChannel, AnimationChannelTarget
)

src = "assets/characters/71093_rigged.glb"
out = "assets/characters/71093_rigged_v2.glb"

g = GLTF2().load(src)
binary = bytearray(g.binary_blob())

nodes = {n.name: i for i, n in enumerate(g.nodes)}

def add_accessor(data, component, kind, minimum=None, maximum=None):
    global binary

    data = np.ascontiguousarray(data)
    while len(binary) % 4:
        binary.append(0)

    offset = len(binary)
    raw = data.tobytes()
    binary.extend(raw)

    vi = len(g.bufferViews)
    g.bufferViews.append(BufferView(
        buffer=0,
        byteOffset=offset,
        byteLength=len(raw)
    ))

    ai = len(g.accessors)
    g.accessors.append(Accessor(
        bufferView=vi,
        componentType=component,
        count=len(data),
        type=kind,
        min=minimum,
        max=maximum
    ))
    return ai

def quaternion(x, z):
    sx, cx = np.sin(x / 2), np.cos(x / 2)
    sz, cz = np.sin(z / 2), np.cos(z / 2)

    return np.array([
        cz*sx,
        sz*sx,
        sz*cx,
        cz*cx
    ], dtype=np.float32)

def make_clip(name, times, tracks):
    samplers = []
    channels = []

    for bone, (x_angles, z_angle) in tracks.items():
        quats = np.array([
            quaternion(float(x), float(z_angle))
            for x in x_angles
        ], dtype=np.float32)

        ti = add_accessor(
            np.array(times, dtype=np.float32),
            5126, "SCALAR",
            [float(min(times))],
            [float(max(times))]
        )

        qi = add_accessor(quats, 5126, "VEC4")

        si = len(samplers)
        samplers.append(AnimationSampler(
            input=ti,
            output=qi,
            interpolation="LINEAR"
        ))

        channels.append(AnimationChannel(
            sampler=si,
            target=AnimationChannelTarget(
                node=nodes[bone],
                path="rotation"
            )
        ))

    return Animation(
        name=name,
        samplers=samplers,
        channels=channels
    )

# Gentle outward resting pose
zero3 = [0, 0, 0]

g.animations = []

g.animations.append(make_clip(
    "Idle-loop",
    [0, 0.5, 1],
    {
        "Chest": ([0, 0.018, 0], 0),
        "Head": ([0, -0.012, 0], 0),
        "LeftClavicle": (zero3, -0.18),
        "RightClavicle": (zero3, 0.18),
        "LeftUpperLeg": (zero3, -0.08),
        "RightUpperLeg": (zero3, 0.08)
    }
))

# Forward/backward alternating walk
swing = [0, 0.42, 0, -0.42, 0]

g.animations.append(make_clip(
    "Walk-loop",
    [0, 0.25, 0.5, 0.75, 1],
    {
        "LeftUpperLeg": (swing, -0.08),
        "RightUpperLeg": ([-x for x in swing], 0.08),
        "LeftUpperArm": ([-x*0.75 for x in swing], -0.12),
        "RightUpperArm": ([x*0.75 for x in swing], 0.12),
        "LeftClavicle": (zero3, -0.18),
        "RightClavicle": (zero3, 0.18)
    }
))

g.buffers[0].byteLength = len(binary)
g.set_binary_blob(bytes(binary))
g.save_binary(out)

print("Corrected animations created!")
print("Output:", out)
print("Animations:", [a.name for a in g.animations])
print("Walk axis: X")
