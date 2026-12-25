# -*- coding: utf-8 -*-
"""Normalize the four rigged character GLBs so they match the reference layout
of `assets/characters/et/rig/et_main.glb` (the model that renders correctly).

Blender's glTF exporter writes the armature root scale (102.205) *into* the
skinned mesh's inverseBindMatrices and keeps the mesh POSITIONs in world units,
which makes the characters render ~170x too big in Godot. Godot's skinning is
`MI.global x pose x IBM x P`, so the reference layout is:

  * POSITION height ~0.01998 (mesh local, feet near -0.01 .. head +0.01)
  * inverseBindMatrices basis scale = 1.0 (skeleton-space bind)
  * root node scale = 102.205

This script rescales POSITION and the inverseBindMatrices in place (no Blender
needed) so each character renders at the same 2.042 m height as the reference,
while leaving the skeleton, bones, weights, UVs and textures untouched.

Run: python tools/normalize_character_glb.py
"""

import json
import os
import struct

import numpy as np

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = [
    os.path.join(ROOT, "assets/characters/et/characters/et_classic.glb"),
    os.path.join(ROOT, "assets/characters/et/characters/et_ash.glb"),
    os.path.join(ROOT, "assets/characters/et/characters/et_toxic.glb"),
    os.path.join(ROOT, "assets/characters/et/characters/et_ember.glb"),
]

# Reference mesh local height, taken from et_main.glb (POSITION y in [-0.00999, 0.00999]).
TARGET_P_HEIGHT = 0.01998242


def _read_glb(path):
    with open(path, "rb") as f:
        data = f.read()
    json_len, _json_type = struct.unpack("<II", data[12:20])
    json_blob = json.loads(data[20:20 + json_len])
    bin_len, _bin_type = struct.unpack("<II", data[20 + json_len:28 + json_len])
    bindata = bytearray(data[28 + json_len:28 + json_len + bin_len])
    if len(bindata) != json_blob["buffers"][0]["byteLength"]:
        raise ValueError("BIN chunk length mismatch in %s" % path)
    return json_blob, bindata


def _write_glb(path, json_blob, bindata):
    json_raw = json.dumps(json_blob, separators=(",", ":")).encode("utf-8")
    pad = b" " * ((4 - (len(json_raw) % 4)) % 4)  # JSON chunks are space-padded
    bin_pad = b"\x00" * ((4 - (len(bindata) % 4)) % 4)  # BIN chunks zero-padded

    total = 12 + 8 + len(json_raw) + len(pad) + 8 + len(bindata) + len(bin_pad)
    out = bytearray()
    out += struct.pack("<III", 0x46546C67, 2, total)          # 'glTF', version 2
    out += struct.pack("<II", len(json_raw) + len(pad), 0x4E4F534A)  # 'JSON'
    out += json_raw + pad
    out += struct.pack("<II", len(bindata) + len(bin_pad), 0x004E4942)  # 'BIN'
    out += bindata + bin_pad
    with open(path, "wb") as f:
        f.write(out)


def _accessor_range(blob, acc):
    view = blob["bufferViews"][acc["bufferView"]]
    if "byteStride" in view or "byteStride" in acc:
        raise ValueError("byteStride not supported")
    offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    component = {"5126": "<f4", "5125": "<u4", "5123": "<u2", "5121": "<u1"}[
        str(acc["componentType"])]
    dims = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[acc["type"]]
    count = acc["count"]
    return offset, component, dims, count


def _mat_basis_scale(m):
    return float(np.cbrt(abs(np.linalg.det(m[:3, :3]))))



def process(path):
    blob, bindata = _read_glb(path)

    # Root node uniform scale (the wrapper that Godot turns into e.g. "Skeleton3D2").
    root_idx = blob["scenes"][0]["nodes"][0]
    root_node = blob["nodes"][root_idx]
    root_scale = float(root_node.get("scale", [1.0, 1.0, 1.0])[0])

    # --- POSITION accessor(s) -------------------------------------------------
    pos_accessors = []
    for mesh in blob.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if "POSITION" in prim.get("attributes", {}):
                pos_accessors.append(blob["accessors"][prim["attributes"]["POSITION"]])

    # --- inverseBindMatrices accessor(s) --------------------------------------
    ibm_accessors = [blob["accessors"][s["inverseBindMatrices"]] for s in blob.get("skins", [])]

    if not pos_accessors or not ibm_accessors:
        print("  SKIP %s: no POSITION/IBM accessors" % os.path.basename(path))
        return

    # Measure the first skin's bind scale to decide the (idempotent) factors.
    off, comp, dims, count = _accessor_range(blob, ibm_accessors[0])
    ibm0 = np.frombuffer(bindata, dtype=comp, count=count * dims, offset=off).reshape(count, 4, 4)
    ibm_scale = _mat_basis_scale(ibm0[0])

    # Determine height from the first POSITION accessor.
    off, comp, dims, count = _accessor_range(blob, pos_accessors[0])
    p = np.frombuffer(bindata, dtype=comp, count=count * dims, offset=off).reshape(count, dims)
    p_height = float(p[:, 1].max() - p[:, 1].min())

    s = TARGET_P_HEIGHT / p_height
    ibm_factor = root_scale  # == 1 / ibm_scale, undoes the baked root scale

    if abs(ibm_scale - 1.0) < 1e-4 and abs(p_height - TARGET_P_HEIGHT) < 1e-4:
        print("  OK   %s (already normalized)" % os.path.basename(path))
        return

    # --- rescale POSITION in place -------------------------------------------
    for acc in pos_accessors:
        off, comp, dims, count = _accessor_range(blob, acc)
        arr = np.frombuffer(bindata, dtype=comp, count=count * dims, offset=off).reshape(count, dims)
        arr = (arr * s).astype(comp)
        bindata[off:off + arr.nbytes] = arr.tobytes()
        if "min" in acc:
            acc["min"] = [float(v) for v in (np.array(acc["min"], dtype=np.float64) * s)]
        if "max" in acc:
            acc["max"] = [float(v) for v in (np.array(acc["max"], dtype=np.float64) * s)]

    # --- rescale inverseBindMatrices in place --------------------------------
    for acc in ibm_accessors:
        off, comp, dims, count = _accessor_range(blob, acc)
        arr = np.frombuffer(bindata, dtype=comp, count=count * dims, offset=off).reshape(count, 4, 4)
        arr = (arr * ibm_factor).astype(comp)
        bindata[off:off + arr.nbytes] = arr.tobytes()

    _write_glb(path, blob, bindata)

    # Re-read and verify.
    blob2, bin2 = _read_glb(path)
    off, comp, dims, count = _accessor_range(blob2, pos_accessors[0])
    p2 = np.frombuffer(bin2, dtype=comp, count=count * dims, offset=off).reshape(count, dims)
    off, comp, dims, count = _accessor_range(blob2, ibm_accessors[0])
    ibm2 = np.frombuffer(bin2, dtype=comp, count=count * dims, offset=off).reshape(count, 4, 4)
    rendered_h = root_scale * (p2[:, 1].max() - p2[:, 1].min())
    print("  FIX  %-14s P_height=%.6f  IBM_scale=%.6f  rendered=%.3f m"
          % (os.path.basename(path), float(p2[:, 1].max() - p2[:, 1].min()),
             _mat_basis_scale(ibm2[0]), float(rendered_h)))


def main():
    for path in FILES:
        if not os.path.exists(path):
            print("MISSING: %s" % path)
            continue
        process(path)
    print("DONE")


if __name__ == "__main__":
    main()
