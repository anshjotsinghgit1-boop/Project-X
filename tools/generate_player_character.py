#!/usr/bin/env python3
"""Generate a proportioned, PBR Mumbai street character for mobile gameplay.

Run with Blender:
  blender --background --python tools/generate_player_character.py
"""
import bpy
import math
from mathutils import Vector

OUT = "assets/characters/mumbai_player.glb"

def mat(name, color, rough=0.72, metallic=0.0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1.0)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    # Subtle procedural surface variation breaks the plastic/toy appearance.
    nodes = m.node_tree.nodes
    links = m.node_tree.links
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 42.0
    noise.inputs["Detail"].default_value = 2.0
    noise.inputs["Roughness"].default_value = 0.72
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.12
    bump.inputs["Distance"].default_value = 0.018
    links.new(noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    return m

def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for data in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.armatures, bpy.data.actions):
        for block in list(data):
            if block.users == 0:
                data.remove(block)

    skin = mat("Natural warm brown skin", (0.34, 0.17, 0.105), 0.58)
    jacket = mat("Worn charcoal cotton jacket", (0.045, 0.055, 0.065), 0.91)
    jacket_trim = mat("Dark jacket seams", (0.10, 0.11, 0.12), 0.88)
    shirt = mat("Muted cotton shirt", (0.22, 0.075, 0.045), 0.94)
    trousers = mat("Charcoal woven trousers", (0.045, 0.048, 0.052), 0.96)
    shoe = mat("Dusty grey sneakers", (0.32, 0.31, 0.29), 0.86)
    sole = mat("Dark rubber soles", (0.035, 0.038, 0.04), 0.98)
    hair = mat("Dark hair", (0.025, 0.018, 0.014))
    eye = mat("Eyes", (0.018, 0.014, 0.012))
    accent = mat("Subtle fabric detail", (0.16, 0.075, 0.045), 0.92)

    # Build a compact humanoid armature. Front faces Blender -Y.
    arm_data = bpy.data.armatures.new("MumbaiPlayerRig")
    arm = bpy.data.objects.new("MumbaiPlayerRig", arm_data)
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm_data.edit_bones
    specs = {
        "Root": ( (0,0,0.02), (0,0,0.25), None ),
        "Hips": ( (0,0,0.92), (0,0,1.12), "Root" ),
        "Spine": ( (0,0,1.02), (0,0,1.34), "Hips" ),
        "Chest": ( (0,0,1.30), (0,0,1.58), "Spine" ),
        "Neck": ( (0,0,1.55), (0,0,1.70), "Chest" ),
        "Head": ( (0,0,1.68), (0,0,1.98), "Neck" ),
        "LeftUpperLeg": ( (-0.12,0,0.94), (-0.14,0,0.54), "Hips" ),
        "LeftLowerLeg": ( (-0.14,0,0.54), (-0.14,-0.015,0.16), "LeftUpperLeg" ),
        "LeftFoot": ( (-0.14,-0.015,0.16), (-0.14,-0.22,0.10), "LeftLowerLeg" ),
        "RightUpperLeg": ( (0.12,0,0.94), (0.14,0,0.54), "Hips" ),
        "RightLowerLeg": ( (0.14,0,0.54), (0.14,-0.015,0.16), "RightUpperLeg" ),
        "RightFoot": ( (0.14,-0.015,0.16), (0.14,-0.22,0.10), "RightLowerLeg" ),
        "LeftUpperArm": ( (-0.23,0,1.48), (-0.43,0,1.22), "Chest" ),
        "LeftLowerArm": ( (-0.43,0,1.22), (-0.47,-0.015,0.98), "LeftUpperArm" ),
        "LeftHand": ( (-0.47,-0.015,0.98), (-0.47,-0.06,0.86), "LeftLowerArm" ),
        "RightUpperArm": ( (0.23,0,1.48), (0.43,0,1.22), "Chest" ),
        "RightLowerArm": ( (0.43,0,1.22), (0.47,-0.015,0.98), "RightUpperArm" ),
        "RightHand": ( (0.47,-0.015,0.98), (0.47,-0.06,0.86), "RightLowerArm" ),
    }
    for name, (head, tail, parent) in specs.items():
        b = eb.new(name)
        b.head, b.tail = head, tail
        if parent:
            b.parent = eb[parent]
            b.use_connect = False
    bpy.ops.object.mode_set(mode="OBJECT")
    arm.select_set(False)

    def parent_to_bone(obj, bone):
        obj.parent = arm
        obj.parent_type = "BONE"
        obj.parent_bone = bone
        obj.matrix_world = obj.matrix_world.copy()

    def uv(name, loc, scale, material, bone):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=40, ring_count=24, location=loc)
        o = bpy.context.object
        o.name = name
        o.scale = scale
        o.data.materials.append(material)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        for poly in o.data.polygons:
            poly.use_smooth = True
        parent_to_bone(o, bone)
        return o

    def bevel_box(name, loc, dims, material, bone, bevel=0.06):
        bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
        o = bpy.context.object
        o.name = name
        o.dimensions = dims
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        o.data.materials.append(material)
        mod = o.modifiers.new("Soft manufactured edges", "BEVEL")
        mod.width = bevel
        mod.segments = 5
        o.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
        parent_to_bone(o, bone)
        return o

    def limb(name, a, b, radius, material, bone):
        mid = (Vector(a) + Vector(b)) * 0.5
        direction = Vector(b) - Vector(a)
        bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=radius, depth=direction.length, location=mid)
        o = bpy.context.object
        o.name = name
        o.rotation_mode = "QUATERNION"
        o.rotation_quaternion = direction.to_track_quat("Z", "Y")
        o.data.materials.append(material)
        for poly in o.data.polygons:
            poly.use_smooth = True
        parent_to_bone(o, bone)
        return o

    # Torso layers and hood give a recognizable streetwear silhouette.
    bevel_box("Jacket torso", (0,0,1.35), (0.48,0.27,0.54), jacket, "Chest", 0.10)
    bevel_box("Front shirt", (0,-0.142,1.35), (0.21,0.018,0.37), shirt, "Chest", 0.025)
    bevel_box("Jacket hem", (0,-0.01,1.10), (0.57,0.33,0.10), jacket_trim, "Spine", 0.035)
    uv("Collar", (0,0.105,1.58), (0.20,0.15,0.10), jacket, "Chest")
    bevel_box("Belt", (0,-0.005,1.00), (0.42,0.30,0.075), jacket_trim, "Hips", 0.025)
    uv("Head", (0,-0.01,1.77), (0.125,0.125,0.17), skin, "Head")
    uv("Hair cap", (0,0.005,1.86), (0.13,0.13,0.075), hair, "Head")
    uv("Hair front", (0,-0.115,1.86), (0.105,0.025,0.045), hair, "Head")
    for x in (-0.062,0.062):
        uv("Eye", (x,-0.132,1.79), (0.010,0.008,0.014), eye, "Head")
    uv("Nose", (0,-0.137,1.765), (0.014,0.018,0.025), skin, "Head")

    # A short neck joins the head naturally to the shoulders.
    limb("Neck", (0,0,1.48), (0,0,1.68), 0.075, skin, "Neck")

    # Arms: jacket sleeves, cuffs, hands.
    for side, sign in (("Left",-1),("Right",1)):
        shoulder = (sign*0.27,0,1.45)
        elbow = (sign*0.43,0,1.22)
        wrist = (sign*0.47,-0.015,0.98)
        limb(side+" sleeve upper", shoulder, elbow, 0.105, jacket, side+"UpperArm")
        limb(side+" sleeve lower", elbow, wrist, 0.082, jacket, side+"LowerArm")
        uv(side+" cuff", wrist, (0.085,0.085,0.055), jacket_trim, side+"LowerArm")
        uv(side+" hand", (sign*0.47,-0.06,0.91), (0.065,0.06,0.085), skin, side+"Hand")
        uv(side+" shoulder seam", shoulder, (0.12,0.12,0.12), jacket, "Chest")
        uv(side+" jacket stripe", (sign*0.39,-0.085,1.30), (0.025,0.018,0.13), accent, side+"UpperArm")

    # Legs and trainers; separate bone-parented pieces articulate at knees and ankles.
    for side, sign in (("Left",-1),("Right",1)):
        hip = (sign*0.13,0,0.91)
        knee = (sign*0.14,0,0.54)
        ankle = (sign*0.14,-0.015,0.16)
        limb(side+" trousers upper", hip, knee, 0.115, trousers, side+"UpperLeg")
        limb(side+" trousers lower", knee, ankle, 0.085, trousers, side+"LowerLeg")
        uv(side+" knee", knee, (0.09,0.09,0.10), trousers, side+"LowerLeg")
        bevel_box(side+" sneaker", (sign*0.14,-0.11,0.105), (0.19,0.34,0.15), shoe, side+"Foot", 0.055)
        bevel_box(side+" sneaker sole", (sign*0.14,-0.11,0.045), (0.195,0.35,0.045), sole, side+"Foot", 0.018)
        bevel_box(side+" sneaker detail", (sign*0.14,-0.285,0.12), (0.12,0.018,0.045), accent, side+"Foot", 0.01)

    # Smooth shading on every generated surface avoids the low-poly toy look.
    for obj in bpy.context.scene.objects:
        if obj.type == "MESH":
            for polygon in obj.data.polygons:
                polygon.use_smooth = True

    # Convert bone-parented rigid parts into proper one-bone skinned meshes.
    # This makes Blender's armature actions export as real glTF skin animations.
    for obj in list(bpy.context.scene.objects):
        if obj.type != "MESH" or obj.parent != arm or obj.parent_type != "BONE":
            continue
        bone_name = obj.parent_bone
        world_matrix = obj.matrix_world.copy()
        obj.parent = None
        obj.matrix_world = world_matrix
        obj.parent = arm
        obj.parent_type = "OBJECT"
        obj.matrix_parent_inverse = arm.matrix_world.inverted()
        obj.matrix_world = world_matrix
        group = obj.vertex_groups.new(name=bone_name)
        group.add(list(range(len(obj.data.vertices))), 1.0, "REPLACE")
        modifier = obj.modifiers.new("Character Armature", "ARMATURE")
        modifier.object = arm

    bpy.ops.object.mode_set(mode="OBJECT")
    # Export the complete skinned character. Godot drives the named skeleton
    # bones procedurally for idle, walk, run and a stylized punch.
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = arm
    os.makedirs("assets/characters", exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=OUT, export_format="GLB",
        use_selection=True, export_apply=True,
        export_animations=False, export_skins=True, export_yup=True
    )
    print("Exported skinned character", OUT)

if __name__ == "__main__":
    import os
    main()
