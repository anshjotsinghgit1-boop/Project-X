import math
import struct
from pygltflib import (
    GLTF2, Animation, AnimationSampler, AnimationChannel,
    AnimationChannelTarget, Accessor, BufferView
)

SOURCE = "assets/characters/71093_rigged_fixed.glb"
OUTPUT = "assets/characters/71093_walk_test.glb"

g = GLTF2().load(SOURCE)
nodes = {n.name: i for i, n in enumerate(g.nodes)}

required = [
    "Hips", "Spine", "Chest",
    "LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
    "RightUpperLeg", "RightLowerLeg", "RightFoot",
    "LeftClavicle", "LeftUpperArm", "LeftLowerArm",
    "RightClavicle", "RightUpperArm", "RightLowerArm"
]

missing = [name for name in required if name not in nodes]
if missing:
    raise RuntimeError(f"Missing bones: {missing}")

# Nine evenly spaced keys; the first and last poses match.
times = [i / 8.0 for i in range(9)]
two_pi = 2.0 * math.pi

def qx(angle):
    return [
        math.sin(angle / 2.0),
        0.0,
        0.0,
        math.cos(angle / 2.0)
    ]

def qz(angle):
    return [
        0.0,
        0.0,
        math.sin(angle / 2.0),
        math.cos(angle / 2.0)
    ]

tracks = {}

for t in times:
    phase = two_pi * t
    swing = math.sin(phase)

    # Alternating legs.
    left_leg = 0.34 * swing
    right_leg = -left_leg

    # Knees bend during the forward swing.
    left_knee = 0.48 * max(0.0, -swing)
    right_knee = 0.48 * max(0.0, swing)

    # Feet compensate slightly for the leg movement.
    left_foot = -0.20 * left_knee - 0.08 * swing
    right_foot = -0.20 * right_knee + 0.08 * swing

    # Arms swing opposite to their corresponding legs.
    left_arm = -0.27 * swing
    right_arm = 0.27 * swing

    left_elbow = 0.12 * max(0.0, swing)
    right_elbow = 0.12 * max(0.0, -swing)

    # Subtle body movement.
    bounce = 0.012 * (1.0 - math.cos(2.0 * phase))
    hip_sway = 0.035 * math.sin(phase)
    chest_sway = -0.018 * math.sin(phase)

    values = {
        "Hips": (qx(0.0), [0.0, -0.08 + bounce, 0.0]),
        "Spine": (qx(-0.025 * swing), None),
        "Chest": (qz(chest_sway), None),

        "LeftUpperLeg": (qx(left_leg), None),
        "RightUpperLeg": (qx(right_leg), None),
        "LeftLowerLeg": (qx(left_knee), None),
        "RightLowerLeg": (qx(right_knee), None),
        "LeftFoot": (qx(left_foot), None),
        "RightFoot": (qx(right_foot), None),

        "LeftClavicle": (qx(-0.035 * swing), None),
        "RightClavicle": (qx(0.035 * swing), None),
        "LeftUpperArm": (qx(left_arm), None),
        "RightUpperArm": (qx(right_arm), None),
        "LeftLowerArm": (qx(left_elbow), None),
        "RightLowerArm": (qx(right_elbow), None),
    }

    for name, (rotation, translation) in values.items():
        tracks.setdefault((name, "rotation"), []).append(rotation)
        if translation is not None:
            tracks.setdefault((name, "translation"), []).append(translation)

# Append animation data to the existing GLB binary.
blob = bytearray(g.binary_blob())
while len(blob) % 4:
    blob.append(0)

def add_accessor(data, value_type, components):
    while len(blob) % 4:
        blob.append(0)

    offset = len(blob)
    flat = [v for row in data for v in row]
    blob.extend(struct.pack("<" + "f" * len(flat), *flat))

    view_index = len(g.bufferViews)
    g.bufferViews.append(BufferView(
        buffer=0,
        byteOffset=offset,
        byteLength=len(flat) * 4
    ))

    accessor_index = len(g.accessors)
    g.accessors.append(Accessor(
        bufferView=view_index,
        byteOffset=0,
        componentType=5126,
        count=len(data),
        type=value_type
    ))
    return accessor_index

time_accessor = add_accessor([[t] for t in times], "SCALAR", 1)

channels = []
samplers = []

for (name, path), values in tracks.items():
    output_accessor = add_accessor(
        values,
        "VEC4" if path == "rotation" else "VEC3",
        4 if path == "rotation" else 3
    )

    sampler_index = len(samplers)
    samplers.append(AnimationSampler(
        input=time_accessor,
        output=output_accessor,
        interpolation="LINEAR"
    ))

    channels.append(AnimationChannel(
        sampler=sampler_index,
        target=AnimationChannelTarget(
            node=nodes[name],
            path=path
        )
    ))

# Replace only Walk-loop. Keep Idle-loop unchanged.
g.animations = [
    animation for animation in g.animations
    if animation.name != "Walk-loop"
]

g.animations.append(Animation(
    name="Walk-loop",
    samplers=samplers,
    channels=channels
))

g.buffers[0].byteLength = len(blob)
g.set_binary_blob(bytes(blob))
g.save_binary(OUTPUT)

print("Created:", OUTPUT)
print("Animation channels:", len(channels))
print("Keyframes per channel:", len(times))
print("Animations:", [a.name for a in g.animations])
print("Original character file unchanged.")
