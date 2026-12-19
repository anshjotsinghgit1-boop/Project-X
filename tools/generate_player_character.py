#!/usr/bin/env python3
"""Generate a rigged, stylized Mumbai street character with game-ready actions.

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
    return m

def main():
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)
    for data in (bpy.data.meshes, bpy.data.curves, bpy.data.materials, bpy.data.armatures, bpy.data.actions):
        for block in list(data):
            if block.users == 0:
                data.remove(block)

    skin = mat("Warm medium skin", (0.48, 0.27, 0.17))
    jacket = mat("Deep navy street jacket", (0.035, 0.075, 0.12))
    jacket_trim = mat("Jacket piping", (0.18, 0.28, 0.34))
    shirt = mat("Muted rust shirt", (0.42, 0.13, 0.075))
    trousers = mat("Charcoal trousers", (0.075, 0.085, 0.10))
    shoe = mat("Off-white sneakers", (0.78, 0.76, 0.68))
    sole = mat("Rubber soles", (0.12, 0.13, 0.14))
    hair = mat("Dark hair", (0.025, 0.018, 0.014))
    eye = mat("Eyes", (0.018, 0.014, 0.012))
    accent = mat("Warm orange detail", (0.82, 0.25, 0.07), 0.48)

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
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, location=loc)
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
        mod.segments = 3
        o.modifiers.new("Weighted corner normals", "WEIGHTED_NORMAL")
        parent_to_bone(o, bone)
        return o

    def limb(name, a, b, radius, material, bone):
        mid = (Vector(a) + Vector(b)) * 0.5
        direction = Vector(b) - Vector(a)
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=radius, depth=direction.length, location=mid)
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
    bevel_box("Jacket torso", (0,0,1.38), (0.54,0.31,0.58), jacket, "Chest", 0.12)
    bevel_box("Front shirt", (0,-0.164,1.37), (0.25,0.025,0.42), shirt, "Chest", 0.035)
    bevel_box("Jacket hem", (0,-0.01,1.10), (0.57,0.33,0.10), jacket_trim, "Spine", 0.035)
    uv("Hood", (0,0.12,1.60), (0.25,0.19,0.23), jacket, "Chest")
    bevel_box("Belt", (0,-0.005,1.00), (0.42,0.30,0.075), jacket_trim, "Hips", 0.025)
    uv("Head", (0,-0.01,1.79), (0.155,0.145,0.205), skin, "Head")
    uv("Hair cap", (0,0.005,1.91), (0.16,0.15,0.105), hair, "Head")
    uv("Hair front", (0,-0.125,1.91), (0.13,0.035,0.065), hair, "Head")
    for x in (-0.062,0.062):
        uv("Eye", (x,-0.149,1.82), (0.018,0.012,0.023), eye, "Head")
    uv("Nose", (0,-0.158,1.775), (0.025,0.025,0.04), skin, "Head")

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

    # Animation keyframes are intentionally stylized, readable and non-graphic.
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.select_all(action="DESELECT")
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="POSE")
    bones = arm.pose.bones
    for bone in bones:
        bone.rotation_mode = "XYZ"

    def animate_action(name, frames, pose_fn):
        bpy.ops.object.mode_set(mode="OBJECT")
        action = bpy.data.actions.new(name)
        arm.animation_data_create()
        arm.animation_data.action = action
        bpy.ops.object.mode_set(mode="POSE")
        for frame in frames:
            bpy.context.scene.frame_set(frame)
            pose_fn(frame)
            for bone_name in ("Hips","Spine","Chest","Head","LeftUpperLeg","RightUpperLeg","LeftLowerLeg","RightLowerLeg","LeftUpperArm","RightUpperArm","LeftLowerArm","RightLowerArm"):
                pb = bones.get(bone_name)
                if pb:
                    pb.keyframe_insert(data_path="rotation_euler", frame=frame, group=bone_name)
        bpy.ops.object.mode_set(mode="OBJECT")
        return action

    def reset_pose():
        for bone in bones:
            bone.rotation_euler = (0,0,0)

    def idle(frame):
        reset_pose()
        breath = math.sin((frame-1) * math.pi) * 0.018
        bones["Chest"].rotation_euler.x = breath
        bones["Head"].rotation_euler.z = math.sin((frame-1)*math.pi) * 0.012

    def gait(frame, amount):
        reset_pose()
        phase = (frame-1) * math.pi
        swing = math.sin(phase) * amount
        bones["LeftUpperLeg"].rotation_euler.x = swing
        bones["RightUpperLeg"].rotation_euler.x = -swing
        bones["LeftLowerLeg"].rotation_euler.x = max(0.0,-swing)*0.65
        bones["RightLowerLeg"].rotation_euler.x = max(0.0,swing)*0.65
        bones["LeftUpperArm"].rotation_euler.x = -swing*0.72
        bones["RightUpperArm"].rotation_euler.x = swing*0.72
        bones["LeftLowerArm"].rotation_euler.x = -0.12
        bones["RightLowerArm"].rotation_euler.x = -0.12
        bones["Hips"].rotation_euler.z = math.sin(phase)*0.025

    def punch(frame):
        reset_pose()
        t = (frame-1)/7.0
        # Guard -> short forward extension -> return to guard.
        reach = math.sin(min(1.0,t)*math.pi) if t < 1.0 else 0.0
        bones["Chest"].rotation_euler.z = -0.06*reach
        bones["RightUpperArm"].rotation_euler.x = -1.05*reach - 0.18
        bones["RightUpperArm"].rotation_euler.z = -0.28*reach
        bones["RightLowerArm"].rotation_euler.x = -0.85*reach
        bones["LeftUpperArm"].rotation_euler.x = -0.32
        bones["LeftLowerArm"].rotation_euler.x = -0.55

    actions = {
        "Idle-loop": animate_action("Idle-loop", [1,13,25], idle),
        "Walk-loop": animate_action("Walk-loop", [1,5,9,13,17], lambda f: gait(f,0.42)),
        "Run-loop": animate_action("Run-loop", [1,4,7,10,13], lambda f: gait(f,0.72)),
        "Punch": animate_action("Punch", [1,3,5,8], punch),
    }

    bpy.ops.object.mode_set(mode="OBJECT")
    # Export each action independently. The GLB merge step combines animation
    # channels while preserving one shared character mesh and skeleton.
    bpy.ops.object.select_all(action="SELECT")
    bpy.context.view_layer.objects.active = arm
    os.makedirs("assets/characters", exist_ok=True)
    for name, action in actions.items():
        arm.animation_data.action = action
        bpy.context.scene.frame_set(1)
        slug = name.lower().replace("-", "_")
        temp_path = f"assets/characters/.mumbai_player_{slug}.glb"
        bpy.ops.export_scene.gltf(
            filepath=temp_path, export_format="GLB",
            use_selection=True, export_apply=True,
            export_animations=True, export_nla_strips=False,
            export_skins=True, export_yup=True
        )
        print("Exported animation", name, "to", temp_path)

if __name__ == "__main__":
    import os
    main()
