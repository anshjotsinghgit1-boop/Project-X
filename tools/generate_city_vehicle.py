#!/usr/bin/env python3
"""Generate a detailed reusable Mumbai compact sedan for Project-X."""
import bpy
import math
import os

OUT = "assets/vehicles/mumbai_sedan.glb"

def mat(name, color, rough=0.55, metallic=0.0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1.0)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metallic
    return m

def rounded_box(name, loc, dims, material, bevel=0.08):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.dimensions = dims
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(material)
    mod = o.modifiers.new("Rounded automotive edges", "BEVEL")
    mod.width = bevel
    mod.segments = 4
    o.modifiers.new("Weighted normals", "WEIGHTED_NORMAL")
    return o

def uv(name, loc, scale, material):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.data.materials.append(material)
    for p in o.data.polygons:
        p.use_smooth = True
    return o

def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    paint_colors = [
        ("Pearl white", (0.78,0.79,0.75)),
        ("Deep metallic blue", (0.035,0.10,0.24)),
        ("Graphite grey", (0.13,0.15,0.17)),
        ("Maroon red", (0.31,0.035,0.045)),
    ]
    paint = mat(*paint_colors[1], rough=0.28, metallic=0.62)
    glass = mat("Tinted automotive glass", (0.025,0.075,0.095), 0.16, 0.25)
    rubber = mat("Tyre rubber", (0.018,0.021,0.024), 0.94)
    chrome = mat("Brushed chrome", (0.48,0.52,0.54), 0.28, 0.82)
    lamp = mat("Headlamp glass", (0.88,0.91,0.84), 0.2, 0.12)
    tail = mat("Tail lamp red", (0.55,0.025,0.018), 0.24, 0.08)
    black = mat("Grille black", (0.018,0.023,0.026), 0.5)
    interior = mat("Interior dark fabric", (0.035,0.042,0.048), 0.9)
    plate = mat("Number plate", (0.86,0.86,0.78), 0.7)

    # Origin is at the road; the car faces Blender -Y (Godot -Z after export).
    rounded_box("Lower chassis", (0,0,0.53), (1.78,3.85,0.48), black, 0.16)
    rounded_box("Sculpted body", (0,0,0.78), (1.88,3.95,0.72), paint, 0.20)
    rounded_box("Front bonnet", (0,-1.28,1.10), (1.72,1.12,0.15), paint, 0.12)
    rounded_box("Rear deck", (0,1.40,1.10), (1.68,0.72,0.15), paint, 0.10)
    rounded_box("Roof", (0,0.12,1.62), (1.48,1.78,0.18), paint, 0.13)
    # Cabin glass and pillars.
    rounded_box("Windshield", (0,-0.83,1.39), (1.43,0.10,0.58), glass, 0.07).rotation_euler.x = math.radians(-17)
    rounded_box("Rear windshield", (0,1.02,1.39), (1.40,0.10,0.48), glass, 0.06).rotation_euler.x = math.radians(18)
    for side in (-1,1):
        x = side*0.755
        rounded_box("Side window front", (x,-0.42,1.40), (0.045,0.90,0.48), glass, 0.055)
        rounded_box("Side window rear", (x,0.57,1.40), (0.045,0.78,0.46), glass, 0.055)
        rounded_box("Window pillar", (side*0.76,0.10,1.42), (0.07,0.12,0.55), paint, 0.025)
        rounded_box("Door handle", (side*0.955,-0.02,1.02), (0.035,0.24,0.055), chrome, 0.02)
        rounded_box("Side mirror", (side*0.94,-0.78,1.30), (0.22,0.27,0.16), paint, 0.07)
        rounded_box("Side sill", (side*0.87,0,0.43), (0.09,2.45,0.12), black, 0.035)
        for y in (-1.22,1.22):
            bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.37, depth=0.20, location=(side*0.91,y,0.39), rotation=(0,math.pi/2,0))
            wheel = bpy.context.object
            wheel.name = "All-season tyre"
            wheel.data.materials.append(rubber)
            for p in wheel.data.polygons:
                p.use_smooth = True
            bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=0.22, depth=0.215, location=(side*1.02,y,0.39), rotation=(0,math.pi/2,0))
            hub = bpy.context.object
            hub.name = "Alloy wheel hub"
            hub.data.materials.append(chrome)
            for p in hub.data.polygons:
                p.use_smooth = True
            uv("Wheel centre cap", (side*1.14,y,0.39), (0.025,0.09,0.09), black)
    # Front and rear details.
    rounded_box("Front bumper", (0,-1.98,0.58), (1.84,0.16,0.25), black, 0.07)
    rounded_box("Front grille", (0,-2.035,0.83), (0.68,0.045,0.22), black, 0.035)
    rounded_box("Front grille chrome bar", (0,-2.065,0.84), (0.55,0.025,0.025), chrome, 0.01)
    for side in (-1,1):
        uv("LED headlight", (side*0.67,-1.99,0.98), (0.25,0.055,0.11), lamp)
        uv("Rear tail light", (side*0.69,1.99,0.91), (0.20,0.055,0.13), tail)
        rounded_box("Fog lamp", (side*0.65,-2.04,0.57), (0.20,0.045,0.09), lamp, 0.025)
    rounded_box("Rear bumper", (0,1.99,0.58), (1.82,0.16,0.24), black, 0.07)
    rounded_box("Front number plate", (0,-2.06,0.68), (0.46,0.025,0.11), plate, 0.015)
    rounded_box("Rear number plate", (0,2.06,0.68), (0.46,0.025,0.11), plate, 0.015)
    # Subtle cabin interior visible through glass.
    rounded_box("Dashboard", (0,-0.67,1.16), (1.25,0.30,0.12), interior, 0.04)
    for side in (-1,1):
        rounded_box("Front seat", (side*0.39,-0.05,1.12), (0.42,0.48,0.48), interior, 0.08)
        rounded_box("Rear seat", (side*0.34,0.83,1.10), (0.46,0.42,0.40), interior, 0.07)

    os.makedirs("assets/vehicles", exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = bpy.context.selected_objects[0]
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    print("Exported", OUT)

if __name__ == "__main__":
    main()
