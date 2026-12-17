import numpy as np
from pygltflib import (
    GLTF2, Node, Skin, BufferView, Accessor,
    Animation, AnimationSampler, AnimationChannel,
    AnimationChannelTarget
)

SOURCE = "assets/characters/71093.glb"
OUTPUT = "assets/characters/71093_rigged.glb"

g = GLTF2().load(SOURCE)
primitive = g.meshes[0].primitives[0]

# Read original vertex positions
a = g.accessors[primitive.attributes.POSITION]
bv = g.bufferViews[a.bufferView]
blob = g.binary_blob()

xyz = np.ndarray(
    (a.count, 3),
    dtype=np.float32,
    buffer=blob,
    offset=(bv.byteOffset or 0) + (a.byteOffset or 0),
    strides=(bv.byteStride or 12, 4)
).copy()

print("Vertices:", len(xyz))

# Joint positions are approximate, based on mesh bounds.
# Y is vertical. X is left/right.
specs = [
    ("Root", None, (0, 0, 0)),
    ("Hips", "Root", (0, -0.08, 0)),
    ("Spine", "Hips", (0, 0.08, 0)),
    ("Chest", "Spine", (0, 0.25, 0)),
    ("Neck", "Chest", (0, 0.38, 0)),
    ("Head", "Neck", (0, 0.44, 0)),
    ("HeadTip", "Head", (0, 0.50, 0)),

    ("LeftUpperLeg", "Hips", (-0.075, -0.14, 0)),
    ("LeftLowerLeg", "LeftUpperLeg", (-0.075, -0.32, 0)),
    ("LeftFoot", "LeftLowerLeg", (-0.075, -0.46, 0)),
    ("LeftToe", "LeftFoot", (-0.075, -0.50, 0)),

    ("RightUpperLeg", "Hips", (0.075, -0.14, 0)),
    ("RightLowerLeg", "RightUpperLeg", (0.075, -0.32, 0)),
    ("RightFoot", "RightLowerLeg", (0.075, -0.46, 0)),
    ("RightToe", "RightFoot", (0.075, -0.50, 0)),

    ("LeftClavicle", "Chest", (-0.105, 0.29, 0)),
    ("LeftUpperArm", "LeftClavicle", (-0.145, 0.27, 0)),
    ("LeftLowerArm", "LeftUpperArm", (-0.17, 0.14, 0)),
    ("LeftHand", "LeftLowerArm", (-0.16, 0.03, 0)),
    ("LeftHandTip", "LeftHand", (-0.16, 0.00, 0)),

    ("RightClavicle", "Chest", (0.105, 0.29, 0)),
    ("RightUpperArm", "RightClavicle", (0.145, 0.27, 0)),
    ("RightLowerArm", "RightUpperArm", (0.17, 0.14, 0)),
    ("RightHand", "RightLowerArm", (0.16, 0.03, 0)),
    ("RightHandTip", "RightHand", (0.16, 0.00, 0)),
]

names = [s[0] for s in specs]
joint_index = {name: i for i, name in enumerate(names)}
positions = {name: np.array(pos, dtype=np.float32)
             for name, parent, pos in specs}

# Find original scene nodes
world_idx = next(
    i for i, n in enumerate(g.nodes) if n.name == "world"
)
mesh_idx = next(
    i for i, n in enumerate(g.nodes) if n.mesh == 0
)

# Create skeleton nodes
node_index = {}
for name, parent, pos in specs:
    if parent is None:
        local = pos
    else:
        local = positions[name] - positions[parent]

    node = Node(
        name=name,
        translation=[float(x) for x in local],
        children=[]
    )

    node_index[name] = len(g.nodes)
    g.nodes.append(node)

    if parent is None:
        g.nodes[world_idx].children = (
            list(g.nodes[world_idx].children or []) +
            [node_index[name]]
        )
    else:
        pi = node_index[parent]
        g.nodes[pi].children = (
            list(g.nodes[pi].children or []) +
            [node_index[name]]
        )

# Calculate distance from every vertex to each bone segment.
# Multiple segments belonging to one joint are combined.
joint_count = len(specs)
distances = np.full(
    (len(xyz), joint_count), np.inf, dtype=np.float32
)

for name, parent, pos in specs:
    if parent is None:
        continue

    p0 = positions[parent]
    p1 = positions[name]
    direction = p1 - p0
    length_sq = float(np.dot(direction, direction))

    if length_sq < 1e-10:
        continue

    t = ((xyz - p0) @ direction) / length_sq
    t = np.clip(t, 0.0, 1.0)

    closest = p0 + t[:, None] * direction
    d = np.linalg.norm(xyz - closest, axis=1)

    # Blend influence between both ends of the bone segment.
    # The previous version assigned every segment only to its parent,
    # which prevented the generated knees, elbows and feet from deforming correctly.
    parent_influence = joint_index[parent]
    child_influence = joint_index[name]
    parent_distance = d + t * np.sqrt(length_sq) * 0.55
    child_distance = d + (1.0 - t) * np.sqrt(length_sq) * 0.55
    distances[:, parent_influence] = np.minimum(
        distances[:, parent_influence], parent_distance
    )
    distances[:, child_influence] = np.minimum(
        distances[:, child_influence], child_distance
    )

# Four strongest joint influences per vertex
chosen = np.argpartition(distances, 4, axis=1)[:, :4]

chosen_dist = np.take_along_axis(distances, chosen, axis=1)
order = np.argsort(chosen_dist, axis=1)

chosen = np.take_along_axis(chosen, order, axis=1)
chosen_dist = np.take_along_axis(chosen_dist, order, axis=1)

nearest = chosen_dist[:, :1]
weights = np.exp(
    -((chosen_dist - nearest) / 0.055) ** 2
).astype(np.float32)

weights /= np.maximum(
    weights.sum(axis=1, keepdims=True), 1e-12
)

joints = chosen.astype(np.uint16)
weights = weights.astype(np.float32)

# Prepare original binary data for appended GLB data
binary = bytearray(blob)

def add_accessor(data, component_type, accessor_type, target=None):
    global binary

    data = np.ascontiguousarray(data)
    while len(binary) % 4:
        binary.append(0)

    offset = len(binary)
    raw = data.tobytes()
    binary.extend(raw)

    view = BufferView(
        buffer=0,
        byteOffset=offset,
        byteLength=len(raw),
        target=target
    )
    view_index = len(g.bufferViews)
    g.bufferViews.append(view)

    accessor = Accessor(
        bufferView=view_index,
        byteOffset=0,
        componentType=component_type,
        count=len(data),
        type=accessor_type
    )
    accessor_index = len(g.accessors)
    g.accessors.append(accessor)
    return accessor_index

joint_accessor = add_accessor(
    joints, 5123, "VEC4", 34962
)
weight_accessor = add_accessor(
    weights, 5126, "VEC4", 34962
)

primitive.attributes.JOINTS_0 = joint_accessor
primitive.attributes.WEIGHTS_0 = weight_accessor

# Inverse bind matrices: all joint positions are in mesh-local space.
matrices = []
for name, parent, pos in specs:
    m = np.eye(4, dtype=np.float32)
    m[:3, 3] = -positions[name]
    matrices.append(m.flatten(order="F"))

ibm = np.asarray(matrices, dtype=np.float32)

ibm_accessor = add_accessor(
    ibm, 5126, "MAT4"
)

joint_nodes = [node_index[name] for name in names]

g.skins.append(
    Skin(
        name="HumanoidSkin",
        joints=joint_nodes,
        skeleton=node_index["Root"],
        inverseBindMatrices=ibm_accessor
    )
)

g.nodes[mesh_idx].skin = len(g.skins) - 1

# Build animation clips
def add_clip(name, times, tracks):
    samplers = []
    channels = []

    for bone_name, angles in tracks.items():
        angles = np.asarray(angles, dtype=np.float32)

        quats = np.column_stack((
            np.zeros(len(angles)),
            np.zeros(len(angles)),
            np.sin(angles / 2),
            np.cos(angles / 2)
        )).astype(np.float32)

        input_accessor = add_accessor(
            np.asarray(times, dtype=np.float32), 5126, "SCALAR"
        )
        output_accessor = add_accessor(
            quats, 5126, "VEC4"
        )

        sampler_index = len(samplers)
        samplers.append(
            AnimationSampler(
                input=input_accessor,
                output=output_accessor,
                interpolation="LINEAR"
            )
        )

        channels.append(
            AnimationChannel(
                sampler=sampler_index,
                target=AnimationChannelTarget(
                    node=node_index[bone_name],
                    path="rotation"
                )
            )
        )

    g.animations.append(
        Animation(
            name=name,
            samplers=samplers,
            channels=channels
        )
    )

# Idle
add_clip(
    "Idle-loop",
    [0.0, 0.5, 1.0],
    {
        "Chest": [0.0, 0.018, 0.0],
        "Head": [0.0, -0.012, 0.0]
    }
)

# Walk
swing = [0.0, 0.42, 0.0, -0.42, 0.0]

add_clip(
    "Walk-loop",
    [0.0, 0.25, 0.5, 0.75, 1.0],
    {
        "LeftUpperLeg": swing,
        "RightUpperLeg": [-x for x in swing],
        "LeftUpperArm": [-x * 0.65 for x in swing],
        "RightUpperArm": [x * 0.65 for x in swing]
    }
)

# Save new GLB
g.buffers[0].byteLength = len(binary)
g.set_binary_blob(bytes(binary))
g.save_binary(OUTPUT)

print("\nRIG CREATED")
print("Joints:", len(joint_nodes))
print("Vertices weighted:", len(joints))
print("Animations:", [a.name for a in g.animations])
print("Output:", OUTPUT)
