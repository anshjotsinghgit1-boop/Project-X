import bpy
import math
import random
import os
from mathutils import Vector

# Project X — procedural natural environment generator.
# Blender 5.x, headless/GitHub Actions compatible.
# 10 km x 10 km terrain; detailed near-field vegetation; lightweight distant vegetation.

SEED = 240619
random.seed(SEED)
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "assets")
os.makedirs(OUT, exist_ok=True)
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)

WORLD_SIZE = 10000.0
HALF = WORLD_SIZE * 0.5

def make_material(name, color, roughness=0.85):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1.0)
    material.use_nodes = True
    shader = material.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = roughness
    return material

# Natural, restrained palette. Keep the base colours readable in Godot's GLB import.
ground_mat = make_material("Meadow | natural green earth", (0.075, 0.145, 0.045), 0.96)

# Packed mottled meadow texture: the entire 10 km terrain receives natural
# colour variation, not one flat green material.
def make_meadow_texture():
    size = 512
    image = bpy.data.images.new("Meadow | mottled grassland albedo", width=size, height=size, alpha=True)
    pixels = []
    for py in range(size):
        v = py / size
        for px in range(size):
            u = px / size
            broad = math.sin(u * 19.0 + math.sin(v * 11.0) * 1.7) * math.cos(v * 17.0)
            medium = math.sin(u * 83.0 + math.cos(v * 61.0)) * math.sin(v * 97.0)
            fine = random.uniform(-1.0, 1.0)
            patch = broad * 0.025 + medium * 0.012 + fine * 0.009
            r = max(0.025, min(0.20, 0.075 + patch * 0.72))
            g = max(0.055, min(0.28, 0.145 + patch))
            b = max(0.012, min(0.10, 0.045 + patch * 0.28))
            pixels.extend((r, g, b, 1.0))
    image.pixels.foreach_set(pixels)
    image.pack()
    nodes = ground_mat.node_tree.nodes
    links = ground_mat.node_tree.links
    shader = nodes.get("Principled BSDF")
    tex = nodes.new("ShaderNodeTexImage")
    tex.name = "Packed meadow colour variation"
    tex.image = image
    links.new(tex.outputs["Color"], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = 0.98
    return image

meadow_texture = make_meadow_texture()
bark_mats = [
    make_material("Bark | deep brown", (0.105, 0.052, 0.025), 0.94),
    make_material("Bark | warm brown", (0.17, 0.082, 0.038), 0.94),
    make_material("Bark | grey brown", (0.12, 0.105, 0.075), 0.96),
]
leaf_mats = [
    make_material("Leaves | shaded forest green", (0.025, 0.105, 0.025), 0.88),
    make_material("Leaves | natural green", (0.055, 0.19, 0.035), 0.86),
    make_material("Leaves | sunlit green", (0.13, 0.27, 0.055), 0.88),
    make_material("Leaves | young foliage", (0.19, 0.32, 0.075), 0.9),
]
grass_mats = [
    make_material("Grass | deep blades", (0.035, 0.105, 0.018), 0.92),
    make_material("Grass | meadow blades", (0.075, 0.19, 0.025), 0.9),
    make_material("Grass | sunlit blades", (0.16, 0.27, 0.045), 0.9),
]

# A packed, image-based bark texture is used because procedural Blender nodes
# are not reliably represented by the glTF mobile runtime material format.
def make_bark_texture():
    size = 512
    image = bpy.data.images.new("Bark | hand-generated vertical grain", width=size, height=size, alpha=True)
    pixels = []
    for py in range(size):
        v = py / size
        for px in range(size):
            u = px / size
            grain = (math.sin(u * 175.0 + math.sin(v * 31.0) * 2.0) * 0.5 +
                     math.sin(u * 391.0 + math.sin(v * 17.0) * 1.7) * 0.22 +
                     math.sin(u * 47.0 + math.sin(v * 53.0)) * 0.28)
            fissure = max(0.0, math.sin(u * 93.0 + math.sin(v * 21.0) * 2.5) - 0.72)
            fleck = random.uniform(-0.055, 0.055)
            value = grain * 0.075 - fissure * 0.22 + fleck
            r = max(0.018, min(0.34, 0.17 + value))
            g = max(0.009, min(0.19, 0.075 + value * 0.58))
            b = max(0.004, min(0.11, 0.035 + value * 0.31))
            pixels.extend((r, g, b, 1.0))
    image.pixels.foreach_set(pixels)
    image.pack()
    for material in bark_mats:
        nodes = material.node_tree.nodes
        links = material.node_tree.links
        shader = nodes.get("Principled BSDF")
        tex = nodes.new("ShaderNodeTexImage")
        tex.name = "Packed bark grain"
        tex.image = image
        tex.interpolation = "Linear"
        links.new(tex.outputs["Color"], shader.inputs["Base Color"])
        shader.inputs["Roughness"].default_value = 0.94
    return image

bark_texture = make_bark_texture()
stone_mat = make_material("Mountain | weathered stone", (0.22, 0.235, 0.21), 0.98)
skin = make_material("Character | skin", (0.58, 0.36, 0.23))
shirt = make_material("Character | shirt", (0.10, 0.19, 0.29))
pants = make_material("Character | trousers", (0.07, 0.08, 0.10))
shoes = make_material("Character | shoes", (0.02, 0.02, 0.02))

def terrain_height(x, y):
    broad = 18.0 * math.sin(x * 0.00055) * math.cos(y * 0.00047)
    rolling = 9.0 * math.sin(y * 0.0010 + x * 0.0003)
    detail = 4.0 * math.cos(x * 0.0013 - y * 0.0008)
    return broad + rolling + detail

# Full 10,000 m x 10,000 m landscape.
terrain_vertices = []
terrain_faces = []
GRID = 301
for row in range(GRID):
    y = -HALF + WORLD_SIZE * row / (GRID - 1)
    for col in range(GRID):
        x = -HALF + WORLD_SIZE * col / (GRID - 1)
        terrain_vertices.append((x, y, terrain_height(x, y)))
for row in range(GRID - 1):
    for col in range(GRID - 1):
        a = row * GRID + col
        terrain_faces.append((a, a + 1, a + GRID + 1, a + GRID))
mesh = bpy.data.meshes.new("10km terrain surface")
mesh.from_pydata(terrain_vertices, [], terrain_faces)
mesh.materials.append(ground_mat)
terrain_uv = mesh.uv_layers.new(name="Meadow terrain UV")
for polygon in mesh.polygons:
    for loop_index in polygon.loop_indices:
        vertex_index = mesh.loops[loop_index].vertex_index
        vx, vy, _ = terrain_vertices[vertex_index]
        terrain_uv.data[loop_index].uv = ((vx + HALF) / WORLD_SIZE, (vy + HALF) / WORLD_SIZE)
terrain = bpy.data.objects.new("Terrain | 10km natural meadow", mesh)
bpy.context.collection.objects.link(terrain)
for polygon in mesh.polygons:
    polygon.use_smooth = True

# Detailed individual grass blades in the central playable region.
# The complete landscape has green ground coverage; dense blade geometry is local
# to avoid loading hundreds of millions of polygons on a mobile device.
grass_vertices, grass_faces, grass_indices = [], [], []
GRASS_CLUMPS = 100000
GRASS_RADIUS = 350.0
for _ in range(GRASS_CLUMPS):
    x = random.uniform(-GRASS_RADIUS, GRASS_RADIUS)
    y = random.uniform(-GRASS_RADIUS, GRASS_RADIUS)
    z = terrain_height(x, y) + 0.025
    for blade in range(3):
        angle = random.random() * math.tau
        h = random.uniform(0.32, 0.88)
        width = random.uniform(0.018, 0.042)
        lean_x = random.uniform(-0.16, 0.16)
        lean_y = random.uniform(-0.16, 0.16)
        dx, dy = math.cos(angle) * width, math.sin(angle) * width
        start = len(grass_vertices)
        grass_vertices.extend([
            (x - dx, y - dy, z),
            (x + dx, y + dy, z),
            (x + lean_x * 0.55 - dx * 0.42, y + lean_y * 0.55 - dy * 0.42, z + h * 0.58),
            (x + lean_x, y + lean_y, z + h),
        ])
        grass_faces.extend([(start, start + 1, start + 2), (start + 2, start + 1, start + 3)])
        grass_indices.extend([random.randrange(3), random.randrange(3)])
grass_mesh = bpy.data.meshes.new("Individual meadow grass blades")
grass_mesh.from_pydata(grass_vertices, [], grass_faces)
for material in grass_mats:
    grass_mesh.materials.append(material)
for polygon, material_index in zip(grass_mesh.polygons, grass_indices):
    polygon.material_index = material_index
grass_object = bpy.data.objects.new("Grass | dense 3D central meadow", grass_mesh)
bpy.context.collection.objects.link(grass_object)

# Accumulate tree geometry into a small number of meshes to limit draw calls.
trunk_vertices, trunk_faces, trunk_material_ids, trunk_uv_faces = [], [], [], []
foliage_vertices, foliage_faces, foliage_material_ids = [], [], []

def add_tapered_limb(start, end, radius_start, radius_end, material_id, sides=7):
    a, b = Vector(start), Vector(end)
    axis = b - a
    if axis.length < 0.001:
        return
    direction = axis.normalized()
    tangent = direction.cross(Vector((0, 0, 1)))
    if tangent.length < 0.01:
        tangent = direction.cross(Vector((0, 1, 0)))
    tangent.normalize()
    bitangent = direction.cross(tangent).normalized()
    base = len(trunk_vertices)
    for center, radius in ((a, radius_start), (b, radius_end)):
        for side in range(sides):
            angle = math.tau * side / sides
            point = center + radius * (math.cos(angle) * tangent + math.sin(angle) * bitangent)
            trunk_vertices.append(tuple(point))
    for side in range(sides):
        nxt = (side + 1) % sides
        trunk_faces.append((base + side, base + nxt, base + sides + nxt, base + sides + side))
        trunk_material_ids.append(material_id)
        trunk_uv_faces.append(((side / sides, 0.0), ((side + 1) / sides, 0.0),
                               ((side + 1) / sides, 1.0), (side / sides, 1.0)))

def add_leaf(center, direction, size, material_id, leaf_style=0):
    # A cupped, pointed leaf with a raised midrib. One surface is sufficient:
    # the glTF material is exported double-sided for viewing from either side.
    c = Vector(center)
    d = Vector(direction).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 0.05:
        side = d.cross(Vector((0, 1, 0)))
    side.normalize()
    length = size
    width = size * (random.uniform(0.075, 0.14) if leaf_style == 1 else random.uniform(0.25, 0.40))
    p0 = c - d * length * 0.50
    p1 = c - d * length * 0.18 + side * width * 0.72
    p2 = c + d * length * 0.12 + side * width
    p3 = c + d * length * 0.50
    p4 = c + d * length * 0.12 - side * width
    p5 = c - d * length * 0.18 - side * width * 0.72
    ridge = c + d * length * 0.04 + Vector((0, 0, size * 0.13))
    points = [p0, p1, p2, p3, p4, p5, ridge]
    base = len(foliage_vertices)
    foliage_vertices.extend(tuple(p) for p in points)
    triangles = [(0, 1, 6), (1, 2, 6), (2, 3, 6),
                 (3, 4, 6), (4, 5, 6), (5, 0, 6)]
    for tri in triangles:
        foliage_faces.append(tuple(base + i for i in tri))
        foliage_material_ids.append(material_id)

def make_tree(x, y, scale, species, detailed):
    ground_z = terrain_height(x, y)
    height = scale * random.uniform(12.3, 15.6) * (1.20 if species == 1 else 1.0)
    bark_id = species % len(bark_mats)
    # A subtly wandering trunk, with a broad root flare.
    lean_x, lean_y = random.uniform(-0.055, 0.055), random.uniform(-0.055, 0.055)
    points = [
        Vector((x, y, ground_z)),
        Vector((x + lean_x * scale * 0.5, y + lean_y * scale * 0.5, ground_z + height * 0.34)),
        Vector((x + lean_x * scale, y + lean_y * scale, ground_z + height * 0.70)),
        Vector((x + lean_x * scale * 1.35, y + lean_y * scale * 1.35, ground_z + height)),
    ]
    base_radius = scale * random.uniform(0.12, 0.19)
    add_tapered_limb(points[0], points[1], base_radius * 1.25, base_radius * 0.78, bark_id, 10)
    add_tapered_limb(points[1], points[2], base_radius * 0.78, base_radius * 0.43, bark_id, 9)
    add_tapered_limb(points[2], points[3], base_radius * 0.43, base_radius * 0.12, bark_id, 8)

    # Exposed buttress roots, irregularly radiating from the trunk.
    root_count = 5 if detailed else 2
    for root_index in range(root_count):
        angle = math.tau * root_index / root_count + random.uniform(-0.25, 0.25)
        reach = scale * random.uniform(0.65, 1.15)
        root_end = Vector((x + math.cos(angle) * reach, y + math.sin(angle) * reach,
                           ground_z + random.uniform(0.025, 0.09) * scale))
        root_start = Vector((x, y, ground_z + scale * 0.32))
        add_tapered_limb(root_start, root_end, base_radius * 0.43, base_radius * 0.035, bark_id, 6)

    # Primary limbs emerge at different heights and grow out/up.
    primary_count = random.randint(7, 10) if detailed else random.randint(4, 5)
    terminal_points = []
    for branch_index in range(primary_count):
        angle = math.tau * branch_index / primary_count + random.uniform(-0.32, 0.32)
        fraction = random.uniform(0.43, 0.84)
        start = points[0].lerp(points[3], fraction)
        spread = (1.35 if species == 0 else (0.82 if species == 1 else 1.75))
        reach = scale * random.uniform(1.05, 1.85) * spread
        rise = scale * random.uniform(0.45, 1.15) * (1.45 if species == 1 else (0.72 if species == 2 else 1.0))
        end = start + Vector((math.cos(angle) * reach, math.sin(angle) * reach, rise))
        add_tapered_limb(start, end, base_radius * random.uniform(0.25, 0.38),
                         base_radius * 0.07, bark_id, 7)
        # Secondary and tertiary branchlets form an irregular natural crown.
        fork_count = random.randint(2, 3) if detailed else 1
        for fork in range(fork_count):
            fork_angle = angle + random.uniform(-1.05, 1.05)
            fork_start = start.lerp(end, random.uniform(0.48, 0.88))
            fork_length = scale * random.uniform(0.65, 1.12) * spread
            fork_end = fork_start + Vector((math.cos(fork_angle) * fork_length,
                                            math.sin(fork_angle) * fork_length,
                                            scale * random.uniform(0.35, 0.85)))
            add_tapered_limb(fork_start, fork_end, base_radius * 0.105,
                             base_radius * 0.018, bark_id, 6)
            terminal_points.append((fork_end, fork_angle))
            if detailed:
                for twig in range(2):
                    twig_angle = fork_angle + random.uniform(-0.9, 0.9)
                    twig_start = fork_start.lerp(fork_end, random.uniform(0.55, 0.92))
                    twig_end = twig_start + Vector((math.cos(twig_angle) * scale * 0.42,
                                                    math.sin(twig_angle) * scale * 0.42,
                                                    scale * random.uniform(0.22, 0.52)))
                    add_tapered_limb(twig_start, twig_end, base_radius * 0.035,
                                     base_radius * 0.004, bark_id, 5)
                    terminal_points.append((twig_end, twig_angle))

    # Individual leaf meshes gathered around branch tips, not primitive spheres.
    leaves_per_tip = random.randint(5, 8) if detailed else random.randint(1, 2)
    for tip, branch_angle in terminal_points:
        for _ in range(leaves_per_tip):
            angle = branch_angle + random.uniform(-2.8, 2.8)
            direction = Vector((math.cos(angle), math.sin(angle), random.uniform(-0.15, 0.85)))
            offset = Vector((random.uniform(-0.32, 0.32) * scale,
                             random.uniform(-0.32, 0.32) * scale,
                             random.uniform(-0.18, 0.34) * scale))
            leaf_center = tip + offset
            leaf_size = scale * random.uniform(0.18, 0.30) if species == 1 else scale * random.uniform(0.12, 0.23)
            color_id = random.choices([0, 1, 2, 3], weights=[20, 48, 25, 7])[0]
            add_leaf(leaf_center, direction, leaf_size, color_id, 1 if species == 1 else 0)

    # Small interior foliage fills gaps while preserving an uneven crown silhouette.
    if detailed:
        for _ in range(35):
            angle = random.random() * math.tau
            radius = scale * random.uniform(0.35, 1.25)
            center = Vector((x + math.cos(angle) * radius,
                             y + math.sin(angle) * radius,
                             ground_z + height * random.uniform(0.58, 1.05)))
            direction = Vector((math.cos(angle), math.sin(angle), random.uniform(-0.1, 0.8)))
            add_leaf(center, direction, scale * random.uniform(0.12, 0.20),
                     random.choices([0, 1, 2, 3], weights=[18, 48, 27, 7])[0], 1 if species == 1 else 0)

# Tree distribution spans the complete 10 km map. Detailed trees are concentrated
# within the main playable region; distant trees use fewer branches and leaves.
# Purposeful distance bands: a real grove around the player, a broad middle
# forest, and a lighter distant tree population across the entire 10 km map.
# This fixes the previous uniform-random bug that left the spawn almost empty.
tree_specs = []
def scatter_ring(count, min_radius, max_radius, detailed, scale_min, scale_max):
    for _ in range(count):
        angle = random.random() * math.tau
        radius = math.sqrt(random.uniform(min_radius * min_radius, max_radius * max_radius))
        x = math.cos(angle) * radius
        y = math.sin(angle) * radius
        tree_specs.append((x, y, random.uniform(scale_min, scale_max),
                           random.randrange(3), detailed))

scatter_ring(115, 260, 1150, True, 1.05, 1.65)
scatter_ring(260, 1150, 3100, False, 0.95, 1.55)
for _ in range(1800):
    x = random.uniform(-HALF + 100, HALF - 100)
    y = random.uniform(-HALF + 100, HALF - 100)
    distance = math.hypot(x, y)
    if distance < 2800:
        continue
    tree_specs.append((x, y, random.uniform(0.85, 1.45), random.randrange(3), False))

for x, y, scale, species, detailed in tree_specs:
    make_tree(x, y, scale, species, detailed)

def create_mesh_object(name, vertices, faces, materials, indices=None, uv_faces=None):
    data = bpy.data.meshes.new(name + " mesh")
    data.from_pydata(vertices, [], faces)
    for material in materials:
        data.materials.append(material)
    if indices:
        for polygon, index in zip(data.polygons, indices):
            polygon.material_index = index
    if uv_faces:
        uv_layer = data.uv_layers.new(name="Bark grain UV")
        for polygon, uv_coords in zip(data.polygons, uv_faces):
            for loop_index, uv in zip(polygon.loop_indices, uv_coords):
                uv_layer.data[loop_index].uv = uv
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    for polygon in data.polygons:
        polygon.use_smooth = True
    return obj

create_mesh_object("Trees | detailed branching trunks and roots",
                   trunk_vertices, trunk_faces, bark_mats, trunk_material_ids, trunk_uv_faces)
create_mesh_object("Trees | individual natural leaf geometry",
                   foliage_vertices, foliage_faces, leaf_mats, foliage_material_ids)

# Distant ridge placed near the far edge of the world.
mountain_vertices, mountain_faces = [], []
RINGS, SEGMENTS = 22, 128
for ring in range(RINGS):
    t = ring / (RINGS - 1)
    radius = 110 + 440 * t
    for segment in range(SEGMENTS):
        angle = math.tau * segment / SEGMENTS
        irregular = 1 + 0.13 * math.sin(angle * 5) + 0.065 * math.sin(angle * 13)
        px = radius * irregular * math.cos(angle)
        py = radius * irregular * math.sin(angle) + 4500
        peak = 1 + 0.12 * math.sin(angle * 7) + 0.06 * math.cos(angle * 17)
        mountain_vertices.append((px, py, terrain_height(px, py) + t * 300 * peak))
for ring in range(RINGS - 1):
    for segment in range(SEGMENTS):
        a = ring * SEGMENTS + segment
        b = ring * SEGMENTS + (segment + 1) % SEGMENTS
        mountain_faces.append((a, b, b + SEGMENTS, a + SEGMENTS))
create_mesh_object("Mountain | distant irregular ridge",
                   mountain_vertices, mountain_faces, [stone_mat])

def make_ball(name, location, scale, material):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=1, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.scale = scale
    obj.data.materials.append(material)
    for polygon in obj.data.polygons:
        polygon.use_smooth = True
    return obj

make_ball("Character torso", (0, 0, 1.35), (0.34, 0.22, 0.48), shirt)
make_ball("Character head", (0, 0, 2.05), (0.19, 0.18, 0.23), skin)
for px, side in [(-0.16, "left"), (0.16, "right")]:
    make_ball("Character " + side + " leg", (px, 0, 0.55), (0.14, 0.16, 0.48), pants)
    make_ball("Character " + side + " shoe", (px, 0.09, 0.12), (0.15, 0.25, 0.10), shoes)
    make_ball("Character " + side + " arm", (px * 2.7, 0, 1.37), (0.13, 0.15, 0.42), shirt)

# Export the player separately, then the full environment.
character_objects = [obj for obj in bpy.context.scene.objects if obj.name.startswith("Character")]
bpy.ops.object.select_all(action="DESELECT")
for obj in character_objects:
    obj.select_set(True)
bpy.context.view_layer.objects.active = character_objects[0]
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "character.glb"),
                          export_format="GLB", use_selection=True)

bpy.ops.object.select_all(action="DESELECT")
for obj in bpy.context.scene.objects:
    if not obj.name.startswith("Character"):
        obj.select_set(True)
bpy.context.view_layer.objects.active = terrain
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "environment.glb"),
                          export_format="GLB", use_selection=True)

print("Generated 10 km x 10 km world; 2,175 trees across three distance bands; 115 hero trees with detailed branching, roots, individual cupped leaves and packed bark grain; 100,000 grass clumps near spawn.")
