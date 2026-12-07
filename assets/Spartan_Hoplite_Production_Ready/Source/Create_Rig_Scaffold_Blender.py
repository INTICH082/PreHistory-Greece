# Run inside Blender 4.x after opening/importing Hoplite_Modular_UV.glb
# This creates a basic humanoid armature scaffold. It intentionally does not auto-weight
# detailed armor/cape/shield; assign parts to bones and refine weights before animation.
import bpy
from mathutils import Vector
bpy.ops.import_scene.gltf(filepath="//Hoplite_Modular_UV.glb")
arm_data = bpy.data.armatures.new("Hoplite_Rig")
arm = bpy.data.objects.new("Hoplite_Rig", arm_data)
bpy.context.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
arm.select_set(True)
bpy.ops.object.mode_set(mode='EDIT')
bones = [
 ("Root",(0,0,0),(0,0,0.2),None),
 ("Pelvis",(0,0,0.82),(0,0,1.0),"Root"),
 ("Spine",(0,0,1.0),(0,0,1.35),"Pelvis"),
 ("Chest",(0,0,1.35),(0,0,1.52),"Spine"),
 ("Neck",(0,0,1.52),(0,0,1.60),"Chest"),
 ("Head",(0,0,1.60),(0,0,1.85),"Neck"),
 ("UpperArm.L",(-.28,0,1.40),(-.36,0,1.15),"Chest"),
 ("Forearm.L",(-.36,0,1.15),(-.36,0,.92),"UpperArm.L"),
 ("UpperArm.R",(.28,0,1.40),(.36,0,1.15),"Chest"),
 ("Forearm.R",(.36,0,1.15),(.36,0,.92),"UpperArm.R"),
 ("Thigh.L",(-.17,0,.88),(-.17,0,.52),"Pelvis"),
 ("Shin.L",(-.17,0,.52),(-.17,0,.15),"Thigh.L"),
 ("Thigh.R",(.17,0,.88),(.17,0,.52),"Pelvis"),
 ("Shin.R",(.17,0,.52),(.17,0,.15),"Thigh.R"),
]
created={}
for name,head,tail,parent in bones:
 b=arm_data.edit_bones.new(name); b.head=head; b.tail=tail
 if parent: b.parent=created[parent]
 created[name]=b
bpy.ops.object.mode_set(mode='OBJECT')
print("Rig scaffold created. Parent mesh parts and refine weights before animation.")
