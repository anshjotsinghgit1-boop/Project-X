#!/usr/bin/env python3
"""Build one reusable, enterable Mumbai-style apartment tower in Blender.

Run:
  blender --background --python tools/generate_enterable_building.py -- --output assets/buildings/mumbai_enterable_tower.glb
"""
import argparse
import os
import sys
import bpy
from mathutils import Vector

def arguments():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--output", default="assets/buildings/mumbai_enterable_tower.glb")
    return parser.parse_args(argv)

def material(name, color, roughness=0.78, metallic=0.0):
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    return mat

def main():
    args = arguments()
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for datablocks in (bpy.data.meshes, bpy.data.curves, bpy.data.materials):
        for block in list(datablocks):
            if block.users == 0:
                datablocks.remove(block)

    plaster = material("Warm Mumbai exterior plaster", (0.72, 0.64, 0.52))
    concrete = material("Weathered concrete", (0.43, 0.45, 0.43))
    trim = material("Cream painted trim", (0.88, 0.82, 0.68))
    glass = material("Blue green glass", (0.055, 0.19, 0.23), 0.22, 0.18)
    dark = material("Dark metal", (0.075, 0.09, 0.095), 0.48, 0.55)
    wood = material("Dark teak wood", (0.25, 0.105, 0.045))
    tile = material("Lobby terrazzo", (0.52, 0.50, 0.44))
    interior = material("Interior warm white", (0.78, 0.75, 0.66))
    accent = material("Terracotta accent", (0.48, 0.16, 0.095))
    green = material("Planter foliage", (0.09, 0.25, 0.12))
    fabric = material("Muted sofa fabric", (0.30, 0.35, 0.34))
    lightmat = material("Warm light fixtures", (0.95, 0.78, 0.48), 0.35)
    mats = [plaster, concrete, trim, glass, dark, wood, tile, interior, accent, green, fabric, lightmat]
    visual = {m: [] for m in mats}
    collision_objects = []

    def box(name, loc, size, mat, coll=False):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(loc[0], loc[2], loc[1]))
        obj = bpy.context.object
        obj.name = name
        obj.dimensions = (size[0], size[2], size[1])
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        obj.data.materials.append(mat)
        if coll:
            collision_objects.append(obj)
        else:
            visual[mat].append(obj)
        return obj

    def wall_x(x1, x2, y, z, height, depth, mat, coll=True, name="Wall"):
        return box(name, ((x1+x2)/2, y, z), (x2-x1, depth, height), mat, coll)

    def wall_z(x, z1, z2, y, height, depth, mat, coll=True, name="Wall"):
        return box(name, (x, y, (z1+z2)/2), (depth, height, z2-z1), mat, coll)

    # Main dimensions: 16 x 16 m, ground lobby + four residential floors.
    W, D, FLOOR_H, FLOORS = 16.0, 16.0, 3.2, 5
    FRONT = -D/2
    box("Foundation plinth", (0, 0.0, 0), (16.7, 0.35, 16.7), concrete, True)

    for floor in range(FLOORS):
        base = floor * FLOOR_H
        # Walkable floor slab; kept as collision geometry.
        box("COLLISION_floor_%02d" % floor, (0, base + 0.05, 0), (15.6, 0.22, 15.6), tile, True)
        # Outer walls. Ground floor has a real central entrance opening.
        if floor == 0:
            wall_x(-8, -1.55, FRONT+0.12, base+1.6, 3.2, 0.24, plaster, True, "Ground front left")
            wall_x(1.55, 8, FRONT+0.12, base+1.6, 3.2, 0.24, plaster, True, "Ground front right")
            wall_x(-1.55, 1.55, FRONT+0.12, base+3.0, 0.4, 0.24, plaster, True, "Entrance lintel")
            # Glass lobby panels beside entrance.
            box("Lobby glass left", (-4.6, base+1.55, FRONT-0.025), (4.4, 2.55, 0.055), glass)
            box("Lobby glass right", (4.6, base+1.55, FRONT-0.025), (4.4, 2.55, 0.055), glass)
            for x in (-6.85, -2.35, 2.35, 6.85):
                box("Shopfront mullion", (x, base+1.55, FRONT-0.08), (0.09, 2.8, 0.13), dark)
        else:
            wall_x(-8, 8, FRONT+0.12, base+1.6, 3.2, 0.24, plaster, True, "Front facade")
            # Recessed windows and balcony door glazing.
            for x in (-5.4, -1.8, 1.8, 5.4):
                box("Front window glass", (x, base+1.95, FRONT-0.035), (2.0, 1.55, 0.06), glass)
                for dx in (-1.04, 1.04):
                    box("Window frame", (x+dx, base+1.95, FRONT-0.09), (0.07, 1.7, 0.09), trim)
                box("Window sill", (x, base+1.12, FRONT-0.11), (2.15, 0.12, 0.22), trim)
        wall_x(-8, 8, D/2-0.12, base+1.6, 3.2, 0.24, plaster, True, "Rear facade")
        wall_z(-8+0.12, -8, 8, base+1.6, 3.2, 0.24, plaster, True, "Left side")
        wall_z(8-0.12, -8, 8, base+1.6, 3.2, 0.24, plaster, True, "Right side")
        # Side windows as inset glass panels.
        for side in (-1, 1):
            for zpos in (-4.8, -1.6, 1.6, 4.8):
                box("Side window", (side*7.86, base+1.95, zpos), (0.06, 1.5, 1.85), glass)
                box("Side window sill", (side*7.78, base+1.12, zpos), (0.22, 0.12, 2.0), trim)
        # Ceiling beams and corridor wall details.
        box("Ceiling band", (0, base+3.05, 0), (16.0, 0.18, 16.0), trim)
        if floor > 0:
            # Corridor partitions leave a clear route from stairs to each apartment.
            for side_x in (-3.0, 3.0):
                cursor = -5.8
                for zpos in (-4.5, 0.0, 4.5):
                    wall_z(side_x, cursor, zpos-0.55, base+1.375, 2.75, 0.16, interior, True, "Corridor partition")
                    box("Apartment door", (side_x, base+1.05, zpos), (0.12, 2.1, 1.0), wood)
                    cursor = zpos+0.55
                wall_z(side_x, cursor, 5.8, base+1.375, 2.75, 0.16, interior, True, "Corridor partition")
        # Front balconies, one for each residential floor.
        if floor > 0:
            for x in (-5.4, -1.8, 1.8, 5.4):
                box("Balcony slab", (x, base+0.18, FRONT-0.95), (3.0, 0.22, 1.8), concrete, True)
                for dx in (-1.35, -0.9, -0.45, 0, 0.45, 0.9, 1.35):
                    box("Balcony railing", (x+dx, base+0.72, FRONT-1.78), (0.045, 1.0, 0.045), dark)
                box("Balcony top rail", (x, base+1.22, FRONT-1.78), (3.0, 0.07, 0.07), dark)
        # Hallway ceiling lights.
        for zpos in (-5.0, -1.7, 1.7, 5.0):
            box("Ceiling light", (0, base+2.94, zpos), (0.75, 0.06, 0.22), lightmat)

    # Lobby: reception, waiting seats, lift, mailboxes and planters.
    box("Reception desk base", (0, 0.75, -1.0), (3.2, 1.1, 0.85), wood)
    box("Reception desk top", (0, 1.34, -1.0), (3.35, 0.12, 0.95), trim)
    box("Lobby feature wall", (0, 1.6, 7.55), (7.0, 2.7, 0.16), accent)
    box("Lift doors", (0, 1.1, 7.38), (2.1, 2.2, 0.08), dark)
    box("Lift door seam", (0, 1.1, 7.31), (0.035, 2.0, 0.025), trim)
    for x in (-5.9, -4.8, 4.8, 5.9):
        box("Lobby waiting seat", (x, 0.48, 0.2), (1.5, 0.65, 0.72), fabric)
        box("Seat back", (x, 0.92, 0.52), (1.5, 0.8, 0.16), fabric)
    for x in (-7.1, 7.1):
        box("Lobby planter", (x, 0.48, -2.2), (1.15, 0.9, 1.15), concrete)
        for dx in (-0.25, 0, 0.25):
            box("Planter leaves", (x+dx, 1.35, -2.2), (0.18, 1.3, 0.18), green)
    for i in range(12):
        x = -2.2 + (i % 6) * 0.8
        z = 6.6 + (i // 6) * 0.38
        box("Mailbox", (x, 1.35, z), (0.62, 0.42, 0.22), dark)

    # Repeating stair flights and landings in a dedicated rear-side stairwell.
    for floor in range(FLOORS-1):
        base = floor * FLOOR_H
        box("Stair landing", (4.7, base+1.62, 3.8), (3.0, 0.18, 2.3), concrete, True)
        for i in range(12):
            # Lower flight.
            x = 3.8 - i*0.22
            y = base + 0.18 + i*0.135
            box("Stair tread lower", (x, y, 2.35), (0.95, 0.22, 0.62), concrete, True)
            # Upper flight, reversing direction.
            x2 = 1.2 + i*0.22
            y2 = base + 1.78 + i*0.135
            box("Stair tread upper", (x2, y2, 5.15), (0.95, 0.22, 0.62), concrete, True)
        box("Stair handrail lower", (2.6, base+1.0, 2.0), (0.08, 1.9, 0.08), dark)
        box("Stair handrail upper", (2.6, base+2.65, 5.5), (0.08, 1.9, 0.08), dark)

    # Basic furnished apartment rooms on each upper floor.
    for floor in range(1, FLOORS):
        base = floor * FLOOR_H
        for side in (-1, 1):
            x = side * 5.25
            box("Apartment bed base", (x, base+0.42, 2.1), (2.4, 0.42, 2.6), wood)
            box("Apartment mattress", (x, base+0.72, 2.1), (2.35, 0.22, 2.5), interior)
            box("Apartment headboard", (x, base+1.2, 3.25), (2.4, 0.95, 0.16), wood)
            box("Wardrobe", (x, base+1.25, -4.5), (1.8, 2.5, 0.75), wood)
            box("Study table", (x, base+0.8, -2.5), (1.6, 0.12, 0.8), trim)
            box("Study table leg", (x-0.65, base+0.38, -2.5), (0.08, 0.8, 0.08), dark)
            box("Study table leg", (x+0.65, base+0.38, -2.5), (0.08, 0.8, 0.08), dark)
            box("Sofa", (x, base+0.48, 0.0), (2.1, 0.65, 0.85), fabric)

    # Roof terrace, parapet, water tanks, utility room and solar panels.
    roof_y = FLOORS * FLOOR_H
    box("Roof deck", (0, roof_y+0.05, 0), (15.6, 0.22, 15.6), concrete, True)
    for x in (-7.8, 7.8):
        box("Roof parapet side", (x, roof_y+0.65, 0), (0.25, 1.2, 16.0), plaster, True)
    for z in (-7.8, 7.8):
        box("Roof parapet frontback", (0, roof_y+0.65, z), (16.0, 1.2, 0.25), plaster, True)
    box("Rooftop utility room", (-4.5, roof_y+1.45, 4.5), (5.0, 2.7, 4.0), plaster, True)
    for x, z in ((2.7, 3.4), (5.4, 3.4), (2.7, 6.0)):
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=1.0, depth=1.8, location=(x, z, roof_y+1.0))
        tank = bpy.context.object
        tank.name = "Rooftop water tank"
        tank.data.materials.append(dark)
        visual[dark].append(tank)
    for x in (-1.5, 1.0):
        box("Solar panel", (x, roof_y+0.8, -4.0), (2.0, 0.12, 3.0), glass)
    # Exterior AC condensers and vertical service pipes.
    for floor in range(1, FLOORS):
        base = floor * FLOOR_H
        for x in (-7.55, 7.55):
            for z in (-2.7, 2.7):
                box("AC outdoor unit", (x, base+0.75, z), (0.65, 0.55, 0.8), concrete)
                box("AC fan", (x*1.005, base+0.75, z-0.41), (0.36, 0.36, 0.04), dark)
    for x in (-7.25, 7.25):
        box("Rainwater pipe", (x, 8.0, -7.7), (0.12, 16.0, 0.12), dark)

    # Entrance canopy and building sign.
    box("Entrance canopy", (0, 3.0, -8.9), (5.4, 0.22, 1.8), accent)
    box("Building name board", (0, 2.7, -8.99), (4.5, 0.75, 0.12), dark)
    # Lettering as actual 3D text.
    curve = bpy.data.curves.new("Building sign lettering", type="FONT")
    curve.body = "SHIV SHAKTI HEIGHTS"
    curve.size = 0.30
    curve.extrude = 0.004
    text_obj = bpy.data.objects.new("Building sign lettering", curve)
    bpy.context.collection.objects.link(text_obj)
    text_obj.location = (-2.05, -9.07, 2.57)
    text_obj.rotation_euler[0] = 1.5708
    text_obj.data.materials.append(trim)
    bpy.context.view_layer.objects.active = text_obj
    text_obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    visual[trim].append(bpy.context.object)

    # Join visual objects by material to keep draw calls under control.
    for mat, objects in visual.items():
        objects = [o for o in objects if o and o.name in bpy.data.objects]
        if not objects:
            continue
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objects:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objects[0]
        if len(objects) > 1:
            bpy.ops.object.join()
        joined = bpy.context.object
        joined.name = "VIS_" + mat.name.replace(" ", "_")
    # Join all walkable/blocking geometry into one collision mesh. The game
    # loader recognises the COLLISION_ prefix and hides the source mesh.
    if collision_objects:
        bpy.ops.object.select_all(action="DESELECT")
        for obj in collision_objects:
            if obj.name in bpy.data.objects:
                obj.select_set(True)
        bpy.context.view_layer.objects.active = collision_objects[0]
        bpy.ops.object.join()
        bpy.context.object.name = "COLLISION_BUILDING"

    os.makedirs(os.path.dirname(os.path.abspath(args.output)), exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for obj in bpy.context.scene.objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = bpy.context.scene.objects[0]
    bpy.ops.export_scene.gltf(
        filepath=os.path.abspath(args.output),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
    )
    print("Created enterable building:", os.path.abspath(args.output))

if __name__ == "__main__":
    main()
