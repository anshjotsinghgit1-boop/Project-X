import bpy, math, random, os
from mathutils import Vector

random.seed(240619)
OUT=os.path.abspath(os.path.join(os.path.dirname(__file__),"..","assets"))
os.makedirs(OUT,exist_ok=True)
bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.delete(use_global=False)

def mat(name,color,rough=0.86):
 m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
 p=m.node_tree.nodes.get("Principled BSDF"); p.inputs["Base Color"].default_value=(*color,1); p.inputs["Roughness"].default_value=rough
 return m
soil=mat("Procedural grassland ground",(.055,.16,.035))
# Layered noise gives the entire 10 km terrain a grass-like green ground texture.
nt=soil.node_tree
bs=nt.nodes.get("Principled BSDF")
noise=nt.nodes.new("ShaderNodeTexNoise"); noise.inputs["Scale"].default_value=48.0; noise.inputs["Detail"].default_value=4.0; noise.inputs["Roughness"].default_value=.78
ramp=nt.nodes.new("ShaderNodeValToRGB")
ramp.color_ramp.elements[0].position=.22; ramp.color_ramp.elements[0].color=(.018,.065,.012,1)
ramp.color_ramp.elements[1].position=.78; ramp.color_ramp.elements[1].color=(.12,.25,.035,1)
mid=ramp.color_ramp.elements.new(.5); mid.color=(.045,.14,.022,1)
nt.links.new(noise.outputs["Fac"],ramp.inputs["Fac"]); nt.links.new(ramp.outputs["Color"],bs.inputs["Base Color"])
bs.inputs["Roughness"].default_value=.96
grass=[mat("Grass deep",(.025,.12,.025)),mat("Grass meadow",(.07,.22,.035)),mat("Grass sunlit",(.18,.31,.055))]
bark=mat("Tree bark",(.13,.07,.035))
leaves=[mat("Foliage dark",(.025,.13,.035)),mat("Foliage green",(.06,.23,.05)),mat("Foliage light",(.14,.31,.07))]
stone=mat("Mountain stone",(.24,.27,.25))
skin=mat("Character skin",(.58,.36,.23)); shirt=mat("Character shirt",(.10,.19,.29)); pants=mat("Character trousers",(.07,.08,.10)); shoes=mat("Character shoes",(.02,.02,.02))

def height(x,y):
 return 18.0*math.sin(x*.00055)*math.cos(y*.00047)+9.0*math.sin(y*.0010+x*.0003)+4.0*math.cos(x*.0013-y*.0008)

# Rolling terrain surface.
N=301; S=10000; v=[]; f=[]
for j in range(N):
 y=-S/2+S*j/(N-1)
 for i in range(N):
  x=-S/2+S*i/(N-1); v.append((x,y,height(x,y)))
for j in range(N-1):
 for i in range(N-1):
  a=j*N+i; f.append((a,a+1,a+N+1,a+N))
me=bpy.data.meshes.new("Rolling terrain"); me.from_pydata(v,[],f); me.materials.append(soil)
terrain=bpy.data.objects.new("Terrain | rolling meadow",me); bpy.context.collection.objects.link(terrain)
for p in me.polygons:p.use_smooth=True

# Dense mobile meadow: 125,000 crossed grass clumps (250,000 blades).
gv=[]; gf=[]; mi=[]
for _ in range(125000):
 x=random.uniform(-150,150); y=random.uniform(-150,150); z=height(x,y)+.015
 for plane in range(2):
  a=random.random()*math.tau if plane==0 else a+math.pi*.5
  h=random.uniform(.38,.86); w=random.uniform(.025,.055)
  dx=math.cos(a)*w; dy=math.sin(a)*w
  lx=random.uniform(-.11,.11); ly=random.uniform(-.11,.11); k=len(gv)
  gv += [(x-dx,y-dy,z),(x+dx,y+dy,z),(x+lx,y+ly,z+h*.72),(x+lx*1.25,y+ly*1.25,z+h)]
  gf += [(k,k+1,k+2),(k+2,k+1,k+3)]
  mi += [random.randrange(3),random.randrange(3)]
gm=bpy.data.meshes.new("Dense crossed grass blades"); gm.from_pydata(gv,[],gf)
for m in grass:gm.materials.append(m)
for p,i in zip(gm.polygons,mi):p.material_index=i
go=bpy.data.objects.new("Grass | thick crossed meadow",gm); bpy.context.collection.objects.link(go)

# Distant irregular mountain ridge.
mv=[]; mf=[]; rings=18; seg=96
for r in range(rings):
 t=r/(rings-1); rad=80+420*t
 for i in range(seg):
  a=math.tau*i/seg; peak=1+.12*math.sin(a*5)+.07*math.sin(a*11)
  x=rad*math.cos(a); y=rad*math.sin(a)+4500
  mv.append((x,y,height(x,y)+t*260*peak))
for r in range(rings-1):
 for i in range(seg):
  a=r*seg+i; b=r*seg+(i+1)%seg; mf.append((a,b,b+seg,a+seg))
mm=bpy.data.meshes.new("Mountain ridge"); mm.from_pydata(mv,[],mf); mm.materials.append(stone)
mount=bpy.data.objects.new("Mountain | distant ridge",mm); bpy.context.collection.objects.link(mount)

def tapered_branch(name, start, end, r1, r2, material):
    a=Vector(start); b=Vector(end); d=b-a
    bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=r1, radius2=r2, depth=d.length, location=(a+b)*.5)
    o=bpy.context.object; o.name=name; o.data.materials.append(material)
    o.rotation_mode='QUATERNION'; o.rotation_quaternion=d.to_track_quat('Z','Y')
    for p in o.data.polygons:p.use_smooth=True
    return o

def tree(x,y,s):
    z=height(x,y)
    # Slightly irregular tapered trunk with a gentle bend.
    p0=Vector((x,y,z)); p1=Vector((x+.07*s,y-.03*s,z+1.35*s)); p2=Vector((x-.04*s,y+.04*s,z+2.8*s))
    tapered_branch("Tree | tapered trunk",p0,p1,.27*s,.19*s,bark)
    tapered_branch("Tree | upper trunk",p1,p2,.19*s,.075*s,bark)
    # Several outward-growing branches.
    for k in range(6):
        a=math.tau*k/6+random.uniform(-.2,.2)
        h=random.uniform(1.35,2.45)*s
        base=Vector((x+random.uniform(-.04,.04)*s,y+random.uniform(-.04,.04)*s,z+h))
        tip=Vector((x+math.cos(a)*random.uniform(.75,1.2)*s,y+math.sin(a)*random.uniform(.75,1.2)*s,z+h+random.uniform(.55,.95)*s))
        tapered_branch("Tree | branch",base,tip,.105*s,.025*s,bark)
    # Irregular canopy made from overlapping foliage clusters, not stacked spheres.
    for k in range(19):
        a=random.uniform(0,math.tau); radial=random.uniform(0,.95)*s
        loc=(x+math.cos(a)*radial,y+math.sin(a)*radial,z+random.uniform(2.25,4.0)*s)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2 if k%3 else 3,radius=1,location=loc)
        o=bpy.context.object; o.name="Tree | leaf canopy"; o.scale=(random.uniform(.42,.78)*s,random.uniform(.42,.76)*s,random.uniform(.45,.82)*s)
        o.data.materials.append(random.choice(leaves))
        for face in o.data.polygons:face.use_smooth=True

# Fewer, much taller trees with broad crowns, placed across the playable landscape.
for _ in range(24):
    x=random.uniform(-1800,1800); y=random.uniform(-1800,1800)
    if abs(x)>220 or abs(y)>220: tree(x,y,random.uniform(3.0,5.0))

# Merge tree parts by material group to keep mobile draw calls manageable.
for prefixes, merged_name in [
    (("Tree | tapered trunk", "Tree | upper trunk", "Tree | branch"), "Trees | combined bark"),
    (("Tree | leaf canopy",), "Trees | combined foliage")
]:
    parts=[o for o in bpy.context.scene.objects if any(o.name.startswith(prefix) for prefix in prefixes)]
    if parts:
        bpy.ops.object.select_all(action="DESELECT")
        for obj in parts: obj.select_set(True)
        bpy.context.view_layer.objects.active=parts[0]
        bpy.ops.object.join()
        bpy.context.object.name=merged_name

def ball(name,loc,scale,material):
 bpy.ops.mesh.primitive_uv_sphere_add(segments=20,ring_count=12,radius=1,location=loc)
 o=bpy.context.object; o.name=name; o.scale=scale; o.data.materials.append(material)
 for p in o.data.polygons:p.use_smooth=True
 return o
ball("Character torso",(0,0,1.35),(.34,.22,.48),shirt)
ball("Character head",(0,0,2.05),(.19,.18,.23),skin)
for x,side in [(-.16,"left"),(.16,"right")]:
 ball("Character "+side+" leg",(x,0,.55),(.14,.16,.48),pants)
 ball("Character "+side+" shoe",(x,.09,.12),(.15,.25,.10),shoes)
 ball("Character "+side+" arm",(x*2.7,0,1.37),(.13,.15,.42),shirt)

chars=[o for o in bpy.context.scene.objects if o.name.startswith("Character")]
bpy.ops.object.select_all(action="DESELECT")
for o in chars:o.select_set(True)
bpy.context.view_layer.objects.active=chars[0]
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT,"character.glb"),export_format="GLB",use_selection=True)
bpy.ops.object.select_all(action="DESELECT")
for o in bpy.context.scene.objects:
 if not o.name.startswith("Character"):o.select_set(True)
bpy.context.view_layer.objects.active=terrain
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT,"environment.glb"),export_format="GLB",use_selection=True)
print("Generated 10 km x 10 km grassland, 125,000 near-field grass clumps, and 24 large trees.")
