# -*- coding: utf-8 -*-
"""Retarget the four unrigged Meshy alien meshes onto the main ET's Mixamo
armature (Blender Data Transfer, nearest-face interpolated vertex weights).

Run: blender.exe --background --python tools/rig_characters.py
"""
import bpy
import os
import sys
from mathutils import Vector
from mathutils import kdtree

ROOT = "C:/Users/Nordil/Desktop/varginnha_survivor"
MAIN = ROOT + "/assets/characters/et/rig/et_main.glb"
TARGETS = [
    (ROOT + "/Alien_Beige_3D.glb",  ROOT + "/assets/characters/et/characters/et_classic.glb"),
    (ROOT + "/Alien_Blue_3D.glb",   ROOT + "/assets/characters/et/characters/et_ash.glb"),
    (ROOT + "/Alien_Green_3D.glb",  ROOT + "/assets/characters/et/characters/et_toxic.glb"),
    (ROOT + "/Alien_Orange_3D.glb", ROOT + "/assets/characters/et/characters/et_ember.glb"),
]
TARGET_VERTS = 12000
TEX_MAX = 1024


def bbox(obj):
    ws = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    xs = [v.x for v in ws]
    ys = [v.y for v in ws]
    zs = [v.z for v in ws]
    return (min(xs), max(xs), min(ys), max(ys), min(zs), max(zs))


def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def find_armature():
    for o in bpy.context.scene.objects:
        if o.type == 'ARMATURE':
            return o
    return None


def import_glb(path):
    bpy.ops.import_scene.gltf(filepath=path)
    return list(bpy.context.scene.objects)


def main():
    clean_scene()
    os.makedirs(ROOT + "/assets/characters/et/characters", exist_ok=True)

    import_glb(MAIN)
    arm = find_armature()
    if arm is None:
        print("ERROR: no armature in main GLB")
        sys.exit(1)
    src_mesh = None
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            src_mesh = o
            break
    if src_mesh is None:
        print("ERROR: no source mesh in main GLB")
        sys.exit(1)
    arm.name = "Skeleton3D"
    print("MAIN: armature=%s bones=%d src_mesh=%s verts=%d" %
          (arm.name, len(arm.data.bones), src_mesh.name, len(src_mesh.data.vertices)))
    print("MAIN vertex groups (%d): %s" %
          (len(src_mesh.vertex_groups), ", ".join(g.name for g in src_mesh.vertex_groups[:8])))

    for src_path, out_path in TARGETS:
        if not os.path.exists(src_path):
            print("SKIP missing: %s" % src_path)
            continue
        name = os.path.splitext(os.path.basename(out_path))[0]
        print("\n=== %s ===" % name)
        _process_one(arm, src_mesh, src_path, out_path, name)

    print("\nDONE")


def _process_one(arm, src_mesh, src_path, out_path, name):
    before = set(bpy.context.scene.objects)
    import_glb(src_path)
    new_objs = list(set(bpy.context.scene.objects) - before)
    tgt = next((o for o in new_objs if o.type == 'MESH'), None)
    if tgt is None:
        print("  ERROR: target has no mesh")
        return
    for o in new_objs:
        if o is not tgt:
            bpy.data.objects.remove(o, do_unlink=True)

    sb = bbox(src_mesh)
    tb = bbox(tgt)
    src_h = sb[3] - sb[2]
    tgt_h = tb[3] - tb[2]
    if tgt_h <= 0:
        print("  ERROR: target bbox height 0")
        bpy.data.objects.remove(tgt, do_unlink=True)
        return
    scale = src_h / tgt_h
    tgt.scale *= scale
    bpy.context.view_layer.update()
    tb = bbox(tgt)
    dx = (sb[0] + sb[1]) / 2 - (tb[0] + tb[1]) / 2
    dy = (sb[2] + sb[3]) / 2 - (tb[2] + tb[3]) / 2
    dz = (sb[4] + sb[5]) / 2 - (tb[4] + tb[5]) / 2
    tgt.location += Vector((dx, dy, dz))
    bpy.context.view_layer.update()
    print("  verts=%d scale=%.4f align=(%.3f, %.3f, %.3f)" %
          (len(tgt.data.vertices), scale, dx, dy, dz))

    bpy.context.view_layer.objects.active = tgt
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)

    nv = len(tgt.data.vertices)
    ratio = min(0.15, max(0.02, TARGET_VERTS / nv))
    dec = tgt.modifiers.new("Decimate", 'DECIMATE')
    dec.ratio = ratio
    bpy.context.view_layer.objects.active = tgt
    bpy.ops.object.modifier_apply(modifier="Decimate")
    print("  decimated to %d verts (ratio=%.4f)" % (len(tgt.data.vertices), ratio))

    bpy.ops.object.select_all(action='DESELECT')
    src_mesh.select_set(True)
    tgt.select_set(True)
    bpy.context.view_layer.objects.active = tgt
    _transfer_weights_kd(src_mesh, tgt)
    unweighted = sum(1 for v in tgt.data.vertices if not v.groups)
    print("  transferred weights: groups=%d unweighted_verts=%d" %
          (len(tgt.vertex_groups), unweighted))

    bpy.ops.object.select_all(action='DESELECT')
    tgt.select_set(True)
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.parent_set(type='ARMATURE', keep_transform=True)
    tgt.parent = arm
    amod = next((m for m in tgt.modifiers if m.type == 'ARMATURE'), None)
    if amod is None:
        amod = tgt.modifiers.new("Armature", 'ARMATURE')
    amod.object = arm
    print("  armature=%s modifier=%s" % (arm.name, amod.name))

    for img in bpy.data.images:
        w, h = img.size
        if max(w, h) > TEX_MAX:
            s = TEX_MAX / max(w, h)
            img.scale(int(w * s), int(h * s))
            print("  texture %s -> %dx%d" % (img.name, img.size[0], img.size[1]))

    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    tgt.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format='GLB', use_selection=True)
    print("  WROTE %s (%d bytes)" % (out_path, os.path.getsize(out_path)))

    bpy.data.objects.remove(tgt, do_unlink=True)


def _transfer_weights_kd(src, tgt):
    """Copy Mixamo vertex weights from src to tgt by nearest source vertex.
    Both meshes are already aligned in world space, so nearest-vertex is
    effectively nearest-surface for these same-proportion ET meshes."""
    dg = bpy.context.evaluated_depsgraph_get()
    src_ev = src.evaluated_get(dg)
    tgt_ev = tgt.evaluated_get(dg)
    src_ws = [src_ev.matrix_world @ v.co for v in src_ev.data.vertices]
    tgt_ws = [tgt_ev.matrix_world @ v.co for v in tgt_ev.data.vertices]

    kd = kdtree.KDTree(len(src_ws))
    for i, c in enumerate(src_ws):
        kd.insert(c, i)
    kd.balance()

    for g in src.vertex_groups:
        if g.name not in tgt.vertex_groups:
            tgt.vertex_groups.new(name=g.name)

    name_to_idx = {vg.name: vg.index for vg in tgt.vertex_groups}
    src_groups = src.vertex_groups
    for v in tgt.data.vertices:
        _co, idx, _dist = kd.find(tgt_ws[v.index])
        for g in src.data.vertices[idx].groups:
            vg = tgt.vertex_groups[name_to_idx[src_groups[g.group].name]]
            vg.add([v.index], g.weight, 'REPLACE')


if __name__ == "__main__":
    main()
