# -*- coding: utf-8 -*-
"""Normalize the four rigged character GLBs onto the reference model's bind.

Godot skins with `world = MI.global * bone_pose * IBM * P`, where `bone_pose` is
live (rest hierarchy + clips).  For that to redraw a T-posed mesh as the idle
stance, the IBMs must encode the pose the vertices were MODELLED in, which is not
the skeleton's rest pose.  The Meshy reference (assets/characters/et/rig/
et_main.glb) carries exactly that: its joint rest is the idle stance while
`rest * IBM != I` (dev ~101), so `pose * IBM` plays the clips correctly.

`rig_characters.py` re-parents the alien meshes to that armature through
Blender, which rebuilds the bind: the exported joints get a different rest pose
(call it the wonky T-pose: arms asymmetric, toes below the floor) and the IBMs
come out as `inverse(rest)`.  With `rest * IBM == I` the rest pose looks perfect
- the raw T-pose shows up unchanged - but the moment a clip plays every vertex is
transformed by `idle * inverse(wonky T-pose)`: the mesh is bent out of a pose it
was never modelled in, so the arms smear into flat fans and the legs squat.  The
previous version of this script enforced `IBM = inverse(rest)` and so cemented
the mismatch.

This script now makes every character structurally identical to the reference:

  * POSITION is scaled/centred onto the reference's RAW mesh bounds (the T-pose
    it was modelled in, origin at the hips), because the reference IBMs are
    defined in that space;
  * every joint node gets the reference joint's local TRS (translation,
    rotation, scale) - the bone offsets were already identical, only the rest
    rotations differed;
  * every IBM is copied from the reference by bone NAME (the joint order of the
    two skins may differ).

Weights, UVs and textures are untouched (tools/retarget_weights.py rebuilds the
weights afterwards, in this now shared space).  The script is idempotent.

Earlier bugs kept documented here (both were fixed by transposing / rescaling the
IBM accessors, see `_matrices` / `_write_matrices`):
  * slice-0.5: all 16 entries were multiplied by the 102.205 root scale, which
    stretched the translation column and the homogeneous row, pushing every
    vertex 100-150 m away from its bone (drawn as one giant slanted sheet).
  * slice-0.5b: glTF MAT4 accessors are COLUMN-major; storing the numpy reshape
    wrote `[R^T | 0]` instead of `[R^T | -R^T t]` and the characters skinned
    into a ~3.5 m tall smear.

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

# The rig both the baked-in model and the characters use: its joints, its bind
# pose and the T-pose space its IBMs are expressed in are the ground truth.
REFERENCE = os.path.join(ROOT, "assets/characters/et/rig/et_main.glb")
# Accepted rendered height / max horizontal extent (a smashed mesh must fail).
HEIGHT_RANGE = (1.6, 2.6)
MAX_HORIZONTAL = 3.0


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


def _quat_matrix(q):
    """Rotation matrix of a glTF quaternion (x, y, z, w)."""
    x, y, z, w = [float(v) for v in q]
    n = x * x + y * y + z * z + w * w
    if n <= 1e-12:
        return np.eye(3)
    k = 2.0 / n
    return np.array([
        [1.0 - k * (y * y + z * z), k * (x * y - w * z), k * (x * z + w * y)],
        [k * (x * y + w * z), 1.0 - k * (x * x + z * z), k * (y * z - w * x)],
        [k * (x * z - w * y), k * (y * z + w * x), 1.0 - k * (x * x + y * y)],
    ], dtype=np.float64)


def _node_local(node):
    m = np.eye(4, dtype=np.float64)
    scale = np.diag([float(v) for v in node.get("scale", [1.0, 1.0, 1.0])])
    m[:3, :3] = _quat_matrix(node.get("rotation", [0.0, 0.0, 0.0, 1.0])) @ scale
    m[:3, 3] = [float(v) for v in node.get("translation", [0.0, 0.0, 0.0])]
    return m


def _global_transforms(blob):
    """Rest transform of every node in scene space (parents resolved first)."""
    nodes = blob["nodes"]
    parent = {}
    for idx, node in enumerate(nodes):
        for child in node.get("children", []):
            parent[child] = idx
    out = {}

    def resolve(idx):
        if idx not in out:
            if idx in parent:
                out[idx] = resolve(parent[idx]) @ _node_local(nodes[idx])
            else:
                out[idx] = _node_local(nodes[idx])
        return out[idx]

    for idx in range(len(nodes)):
        resolve(idx)
    return out


def _affine(m):
    """The 3x4 part Godot really uses (Skeleton3D reads the IBM as Transform3D)."""
    out = np.eye(4, dtype=np.float64)
    out[:3, :] = m[:3, :]
    return out

def _joint_names(blob, skin):
    return [blob["nodes"][j].get("name", "") for j in skin["joints"]]


def _skeleton_inverse(blob, skin):
    """Inverse of the node the joint hierarchy hangs off (= Godot's Skeleton3D).

    Godot stores bone rest poses in the Skeleton3D node's local space, so every
    rest transform has to be measured relative to that node - the 102.205-scaled
    wrapper here - and not to the scene root: the reference carries an extra
    transform-less ET_Rig parent above the wrapper.
    """
    parent = {}
    for idx, node in enumerate(blob["nodes"]):
        for child in node.get("children", []):
            parent[child] = idx
    joints = set(skin["joints"])
    holders = sorted({parent[j] for j in joints if j in parent} - joints)
    if len(holders) != 1:
        raise ValueError("%d candidate skeleton nodes" % len(holders))
    return np.linalg.inv(_node_local(blob["nodes"][holders[0]]))


def _reference_data():
    """Everything a character has to match, keyed by bone name.

    `bind` is the reference's `rest_relative * IBM`, i.e. the skinning transform
    its rest pose applies to a vertex. Copying the TRS and the IBM makes the
    character's rest pose apply the very same transform.
    """
    blob, bindata = _read_glb(REFERENCE)
    glob = _global_transforms(blob)
    ibm = _matrices(blob, bindata, _ibm_accessors(blob)[0])
    skin = blob["skins"][0]
    into_skel = _skeleton_inverse(blob, skin)
    acc = _pos_accessors(blob)[0]
    if "min" not in acc or "max" not in acc:
        raise ValueError("reference POSITION accessor has no min/max")
    joints = {}
    for k, name in enumerate(_joint_names(blob, skin)):
        node = blob["nodes"][skin["joints"][k]]
        rest = into_skel @ glob[skin["joints"][k]]
        joints[name] = {
            "translation": [float(v) for v in node.get("translation", [0.0, 0.0, 0.0])],
            "rotation": [float(v) for v in node.get("rotation", [0.0, 0.0, 0.0, 1.0])],
            "scale": [float(v) for v in node.get("scale", [1.0, 1.0, 1.0])],
            "ibm": ibm[k],
            "rest": rest,
            "bind": rest @ _affine(ibm[k]),
        }
    return {
        "lo": np.array(acc["min"], dtype=np.float64),
        "hi": np.array(acc["max"], dtype=np.float64),
        "joints": joints,
    }


_REF_CACHE = []


def _reference():
    if not _REF_CACHE:
        _REF_CACHE.append(_reference_data())
    return _REF_CACHE[0]


def _matrices(blob, bindata, acc):
    """Read a MAT4 accessor as true (row-major) 4x4 matrices.

    glTF stores matrices column-major; reshaping the raw floats without a
    transpose would hand back the transpose of every matrix.
    """
    off, comp, dims, count = _accessor_range(blob, acc)
    flat = np.frombuffer(bindata, dtype=comp, count=count * dims, offset=off)
    return flat.reshape(count, 4, 4).transpose(0, 2, 1)


def _write_matrices(bindata, off, comp, mats):
    payload = np.transpose(mats, (0, 2, 1)).astype(comp).tobytes()
    bindata[off:off + len(payload)] = payload


def _vec3(blob, bindata, acc):
    off, comp, dims, count = _accessor_range(blob, acc)
    return np.frombuffer(bindata, dtype=comp, count=count * dims,
                         offset=off).reshape(count, dims)


def _pos_accessors(blob):
    out = []
    for mesh in blob.get("meshes", []):
        for prim in mesh.get("primitives", []):
            if "POSITION" in prim.get("attributes", {}):
                out.append(blob["accessors"][prim["attributes"]["POSITION"]])
    return out


def _ibm_accessors(blob):
    return [blob["accessors"][s["inverseBindMatrices"]]
            for s in blob.get("skins", []) if "inverseBindMatrices" in s]


def _align_positions(blob, bindata, pos_accs, ref):
    """Scale + centre every POSITION accessor onto the reference's raw bounds.

    The reference IBMs are defined in the T-pose space the mesh was modelled in
    (origin at the hips), so the vertices have to land in that very space.
    """
    arrays = []
    lo = hi = None
    for acc in pos_accs:
        off, comp, dims, count = _accessor_range(blob, acc)
        arr = np.frombuffer(bindata, dtype=comp, count=count * dims,
                            offset=off).reshape(count, dims).astype(np.float64)
        arrays.append((off, comp, acc, arr))
        a_lo, a_hi = arr.min(0), arr.max(0)
        lo = a_lo if lo is None else np.minimum(lo, a_lo)
        hi = a_hi if hi is None else np.maximum(hi, a_hi)
    if hi[1] - lo[1] <= 0.0:
        raise ValueError("degenerate mesh (zero height)")
    factor = float((ref["hi"][1] - ref["lo"][1]) / (hi[1] - lo[1]))
    own_centre = (lo + hi) * 0.5
    ref_centre = (ref["lo"] + ref["hi"]) * 0.5
    moved = False
    for off, comp, acc, arr in arrays:
        new = (arr - own_centre) * factor + ref_centre
        if np.allclose(new, arr, atol=1e-9, rtol=0.0):
            continue
        payload = new.astype(comp).tobytes()
        bindata[off:off + len(payload)] = payload
        if "min" in acc and "max" in acc:
            acc["min"] = [float(v) for v in new.min(0)]
            acc["max"] = [float(v) for v in new.max(0)]
        moved = True
    return moved


def _adopt_reference_joints(blob, ref):
    """Give every joint the reference's local TRS (same bone offsets, but the
    reference's rest pose - the idle stance - that its IBMs belong to)."""
    defaults = {"translation": [0.0, 0.0, 0.0], "rotation": [0.0, 0.0, 0.0, 1.0],
                "scale": [1.0, 1.0, 1.0]}
    changed = False
    for skin in blob.get("skins", []):
        names = _joint_names(blob, skin)
        missing = [n for n in names if n not in ref["joints"]]
        if missing:
            raise ValueError("bones missing from the reference: %s" % ", ".join(missing[:6]))
        for name, joint in zip(names, skin["joints"]):
            node = blob["nodes"][joint]
            for key in ("translation", "rotation", "scale"):
                have = [float(v) for v in node.get(key, defaults[key])]
                want = ref["joints"][name][key]
                if np.allclose(have, want, atol=1e-9, rtol=0.0):
                    continue
                node[key] = want
                changed = True
    return changed


def process(path):
    name = os.path.basename(path)
    ref = _reference()
    blob, bindata = _read_glb(path)
    pos_accs = _pos_accessors(blob)
    ibm_accs = _ibm_accessors(blob)
    if not pos_accs or not ibm_accs:
        print("  SKIP %s: no POSITION/IBM accessors" % name)
        return False

    root_idx = blob["scenes"][0]["nodes"][0]
    root_scale = float(blob["nodes"][root_idx].get("scale", [1.0, 1.0, 1.0])[0])
    changed = _align_positions(blob, bindata, pos_accs, ref)
    if _adopt_reference_joints(blob, ref):
        changed = True

    # --- inverseBindMatrices: the reference's, by bone name -------------------
    for skin, acc in zip(blob.get("skins", []), ibm_accs):
        names = _joint_names(blob, skin)
        want = np.stack([ref["joints"][n]["ibm"] for n in names])
        off, comp, dims, count = _accessor_range(blob, acc)
        if count != want.shape[0]:
            raise ValueError("%s: %d IBM entries for %d joints" % (name, count, want.shape[0]))
        if not np.allclose(_matrices(blob, bindata, acc), want, atol=1e-8, rtol=0.0):
            _write_matrices(bindata, off, comp, want)
            changed = True

    if changed:
        _write_glb(path, blob, bindata)

    # --- verify what is now on disk ------------------------------------------
    blob2, bin2 = _read_glb(path)
    glob2 = _global_transforms(blob2)
    skin2 = blob2["skins"][0]
    names2 = _joint_names(blob2, skin2)
    stored = _matrices(blob2, bin2, _ibm_accessors(blob2)[0])
    # Godot skins as `vertex = pose * IBM * vertex` with the bones in skeleton
    # space (= the armature-root space, i.e. without the root scale): the rest
    # pose must apply exactly the transform the reference's rest pose applies.
    into_root2 = _skeleton_inverse(blob2, skin2)
    rest_dev = 0.0
    bind_dev = 0.0
    for k, joint in enumerate(skin2["joints"]):
        rest_rel = into_root2 @ glob2[joint]
        want = ref["joints"][names2[k]]
        rest_dev = max(rest_dev, float(np.abs(rest_rel - want["rest"]).max()))
        bind_dev = max(bind_dev, float(np.abs(rest_rel @ _affine(stored[k]) - want["bind"]).max()))

    p2 = _vec3(blob2, bin2, _pos_accessors(blob2)[0])
    ext = (p2.max(0) - p2.min(0)) * root_scale
    ok = (rest_dev < 1e-4 and bind_dev < 1e-4
          and HEIGHT_RANGE[0] <= ext[1] <= HEIGHT_RANGE[1]
          and max(ext[0], ext[2]) <= MAX_HORIZONTAL)
    print("  %s %-15s t-pose %.2fx%.2fx%.2f m  rest dev=%.6f  rest*IBM dev=%.6f"
          % ("OK  " if ok else "FAIL", name, ext[0], ext[1], ext[2], rest_dev, bind_dev))
    return ok


def main():
    failed = 0
    for path in FILES:
        if not os.path.exists(path):
            print("MISSING: %s" % path)
            failed += 1
            continue
        if not process(path):
            failed += 1
    print("DONE" if not failed else "DONE (%d FAILED)" % failed)
    if failed:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
