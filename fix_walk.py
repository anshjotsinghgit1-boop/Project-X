from pygltflib import GLTF2, Accessor, BufferView
import numpy as np

src = "assets/characters/71093_rigged_v2.glb"
dst = "assets/characters/71093_rigged_fixed.glb"

g = GLTF2().load(src)
blob = bytearray(g.binary_blob())
fixed = 0

for anim in g.animations:
    for sampler in anim.samplers:
        ti = g.accessors[sampler.input]
        oi = g.accessors[sampler.output]

        if ti.count == oi.count:
            continue

        tv = g.bufferViews[ti.bufferView]
        ov = g.bufferViews[oi.bufferView]

        times = np.frombuffer(
            bytes(blob), dtype="<f4", count=ti.count,
            offset=(tv.byteOffset or 0) + (ti.byteOffset or 0)
        ).copy()

        old = np.frombuffer(
            bytes(blob), dtype="<f4", count=oi.count * 4,
            offset=(ov.byteOffset or 0) + (oi.byteOffset or 0)
        ).reshape(-1, 4).copy()

        positions = np.linspace(times[0], times[-1], len(old))
        new = []

        for t in times:
            j = max(0, min(np.searchsorted(positions, t) - 1, len(old)-2))
            alpha = (t - positions[j]) / (positions[j+1] - positions[j])
            q1, q2 = old[j].copy(), old[j+1].copy()

            if np.dot(q1, q2) < 0:
                q2 = -q2

            q = (1-alpha)*q1 + alpha*q2
            q /= np.linalg.norm(q)
            new.append(q)

        data = np.asarray(new, dtype="<f4").tobytes()

        while len(blob) % 4:
            blob.append(0)

        offset = len(blob)
        blob.extend(data)

        g.bufferViews.append(BufferView(
            buffer=0, byteOffset=offset, byteLength=len(data)
        ))
        g.accessors.append(Accessor(
            bufferView=len(g.bufferViews)-1,
            componentType=5126,
            count=len(times),
            type="VEC4"
        ))

        sampler.output = len(g.accessors)-1
        fixed += 1

g.set_binary_blob(bytes(blob))
g.buffers[0].byteLength = len(blob)
g.save_binary(dst)

print("Fixed samplers:", fixed)
print("Saved:", dst)

check = GLTF2().load(dst)
for anim in check.animations:
    for s in anim.samplers:
        assert check.accessors[s.input].count == check.accessors[s.output].count

print("Validation PASSED")
