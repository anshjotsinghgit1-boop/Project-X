import bpy, math, random, os
from mathutils import Vector

# Deterministic generator: assets are built only when this workflow is run.
random.seed(240619)
OUT=os.path.abspath(os.path.join(os.path.dirname(__file__),"..","assets"))
os.makedirs(OUT,exist_ok=True)
bpy.ops.object.select_all(action="SELECT"); bpy.ops.object.delete(use_global=False)

def mat(name,color,rough=0.86):
 m=bpy.data.materials.new(name); m.diffuse_color=(*color,1); m.use_nodes=True
 p=m.node_tree.nodes.get("Principled BSDF"); p.inputs["Base Color"].default_value=(*color,1); p.inputs["Roughness"].default_value=rough
 return m
soil=mat("Rich meadow soil",(0.16,.105,.055))
grass=[mat("Grass deep",(.035,.15,.035)),mat("Grass meadow",(.09,.25,.045)),mat("Grass sunlit",(.22,.34,.075))]
bark=mat("Tree bark",(.13,.07,.035))
leaves=[mat("Foliage dark",(.025,.13,.035)),mat("Foliage green",(.06,.23,.05)),mat("Foliage light",(.14,.31,.07))]
stone=mat("Mountain stone",(.24,.27,.25))
skin=mat("Character skin",(.58,.36,.23)); shirt=mat("Character shirt",(.10,.19,.29)); pants=mat("Character trousers",(.07,.08,.10)); shoes=mat("Character shoes",(.02,.02,.02))

def height(x,y):
 return .72*math.sin(x*.055)*math.cos(y*.047)+.38*math.sin(y*.10+x*.03)+.18*math.cos(x*.13-y*.08)

# 100m rolling terrain.
N=121; S=100; v=[]; f=[]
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

# 38,000 individually modelled grass tufts, combined into one mesh.
gv=[]; gf=[]; mi=[]
for _ in range(38000):
 x=random.uniform(-49,49); y=random.uniform(-49,49); z=height(x,y)+.02
 h=random.uniform(.22,.62); w=random.uniform(.015,.04); a=random.random()*math.tau
 dx=math.cos(a)*w; dy=math.sin(a)*w; lx=random.uniform(-.13,.13); ly=random.uniform(-.13,.13); k=len(gv)
 gv += [(x-dx,y-dy,z),(x+dx,y+dy,z),(x+lx,y+ly,z+h*.72),(x+lx*1.3,y+ly*1.3,z+h)]
 gf += [(k,k+1,k+2),(k+2,k+1,k+3)]; mi += [random.randrange(3),random.randrange(3)]
gm=bpy.data.meshes.new("Grass blades mesh"); gm.from_pydata(gv,[],gf)
for m in grass:gm.materials.append(m)
for p,i in zip(gm.polygons,mi):p.material_index=i
go=bpy.data.objects.new("Grass | dense varied meadow",gm); bpy.context.collection.objects.link(go)

# Irregular distant mountain ridge.
mv=[]; mf=[]; rings=18; seg=96
for r in range(rings):
 t=r/(rings-1); rad=5+22*t
 for i in range(seg):
  a=math.tau*i/seg; peak=1+.12*math.sin(a*5)+.07*math.sin(a*11)
  x=rad*math.cos(a); y=rad*math.sin(a)+57
  mv.append((x,y,height(x,y)+t*13*peak))
for r in range(rings-1):
 for i in range(seg):
  a=r*seg+i; b=r*seg+(i+1)%seg; mf.append((a,b,b+seg,a+seg))
mm=bpy.data.meshes.new("Mountain ridge"); mm.from_pydata(mv,[],mf); mm.materials.append(stone)
mount=bpy.data.objects.new("Mountain | distant ridge",mm); bpy.context.collection.objects.link(mount)

# Layered tree crowns and tapered trunks.
def tree(x,y,s):
 z=height(x,y)
 bpy.ops.mesh.primitive_cone_add(vertices=10,radius1=.22*s,radius2=.11*s,depth=2.5*s,location=(x,y,z+1.25*s))
 bpy.context.object.name="Tree trunk"; bpy.context.object.data.materials.append(bark)
 for layer in range(3):
  bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,radius=1,location=(x+random.uniform(-.2,.2)*s,y+random.uniform(-.2,.2)*s,z+(2.0+layer*.52)*s))
  o=bpy.context.object; o.name="Tree foliage"; o.scale=(1.1*s,1.0*s,.95*s); o.data.materials.append(random.choice(leaves))
for _ in range(42):
 x=random.uniform(-46,46); y=random.uniform(-43,43)
 if abs(x)>8 or abs(y)>8: tree(x,y,random.uniform(.8,1.5))

# Simple human character model.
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

# Export character and environment separately; the APK workflow never invokes Blender.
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
print("Blender assets generated.")

# Asset generator revision: first environment prototype.
