# -*- coding: utf-8 -*-
"""Re-transfer the Mixamo skin weights of the reference ET onto the four rigged
character GLBs.

`rig_characters.py` did the weight transfer in Blender with a KD-tree, but the
weights that ended up on disk are scrambled: the characters' chests came out
weighted to `mixamorig_Head`, the pelvis to `mixamorig_RightForeArm`, the arm
surface to `mixamorig_RightArm` + `mixamorig_Head`.  The rest pose hides it (the
bind matrices are correct, so the T-pose renders perfectly) but the moment a
clip plays every mismatched vertex is dragged between two far apart bones and
the arms stretch into flat fans.

Only JOINTS_0 / WEIGHTS_0 are rebuilt here: skeleton, bind matrices, UVs and
textures are already right (see normalize_character_glb.py).

How the weights are rebuilt:
  * both meshes are brought into one space (same height, centred bounding
    boxes - the two models are both 2.042 m tall so the scale is ~1),
  * every character vertex takes the inverse-distance weighted average of the
    K nearest reference vertices,
  * the head is snapped to the reference's head/neck cluster (the aliens' heads
    are wider than the reference's, so a plain nearest neighbour hands the sides
    of their jaw to the arm),
  * the dominant bone of every vertex is cleaned by majority vote over the
    character's own surface graph and the relabelled islands are re-filled
    harmonically from their neighbours,
  * the Spine<->Arm (armpit) and thigh (crotch) seams are softened with a few
    Laplacian iterations restricted to bone-boundary vertices,
  * reference influences are matched to the character's joints by bone NAME
    (so a different joint order in the skin is fine),
  * the result is trimmed to the 4 strongest influences and normalised.

Run: python tools/retarget_weights.py
"""

import os

import numpy as np

from normalize_character_glb import FILES, ROOT, _global_transforms, _read_glb, _write_glb

SRC = os.path.join(ROOT, "assets/characters/et/rig/et_main.glb")
K_NEAREST = 6
MAX_INFLUENCES = 4
MIN_WEIGHT = 0.02
# A neighbour only counts when it is not much farther than the closest one, so
# the arm surface cannot pick up torso weights (or the other way round).
NEIGHBOUR_SLACK = 2.5
NEIGHBOUR_SLACK_M = 0.02
FAR_WARN = 0.25

# --- topology / body-part cleanup tuning --------------------------------------
# The reference head is narrower than the alien heads, so the sides of an alien's
# jaw sit level with the reference's deltoid and the plain nearest neighbour hands
# them to the arm. Anything above the reference's shoulder line can only be head.
HEAD_TOP = 1.54
RELABEL_ITERS = 8
FILL_ITERS = 200
SEAM_ITERS = 6
SEAM_LAM = 0.5
WELD = 1e-5
COMPONENT = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "<u1"}
DIMS = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def _accessor(blob, bindata, acc):
    """Read any accessor as a (count, dims) array; tolerates tight strides."""
    view = blob["bufferViews"][acc["bufferView"]]
    component = COMPONENT[acc["componentType"]]
    dims = DIMS[acc["type"]]
    count = acc["count"]
    size = np.dtype(component).itemsize * dims
    stride = view.get("byteStride", size)
    offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    if stride == size:
        raw = np.frombuffer(bindata, dtype=component, count=count * dims, offset=offset)
        return raw.reshape(count, dims)
    rows = [np.frombuffer(bindata, dtype=component, count=dims, offset=offset + i * stride)
            for i in range(count)]
    return np.stack(rows)


def _write_accessor(blob, bindata, acc, values):
    view = blob["bufferViews"][acc["bufferView"]]
    component = COMPONENT[acc["componentType"]]
    dims = DIMS[acc["type"]]
    size = np.dtype(component).itemsize * dims
    if view.get("byteStride", size) != size:
        raise ValueError("cannot write a strided accessor")
    offset = view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    bindata[offset:offset + values.size * np.dtype(component).itemsize] = \
        values.astype(component).tobytes()


def _mesh_scale(blob):
    """Metres per mesh-local unit: the world scale of the node holding the mesh."""
    glob = _global_transforms(blob)
    for idx, node in enumerate(blob["nodes"]):
        if "mesh" in node:
            return float(np.linalg.norm(glob[idx][:3, 0]))
    return 1.0


class Rigged(object):
    """One skinned GLB: positions in metres plus its skin bindings."""

    def __init__(self, path):
        self.path = path
        self.blob, self.bindata = _read_glb(path)
        self.attrs = self.blob["meshes"][0]["primitives"][0]["attributes"]
        scale = _mesh_scale(self.blob)
        self.pos = _accessor(self.blob, self.bindata, self.blob["accessors"][
            self.attrs["POSITION"]]).astype(np.float64) * scale
        skin = self.blob["skins"][0]
        self.joint_names = [self.blob["nodes"][j].get("name", "") for j in skin["joints"]]

    def influences(self):
        """All influences as (joint slots, weights), shape (n, 4 * sets)."""
        sets = 0
        while ("JOINTS_%d" % sets) in self.attrs:
            sets += 1
        joints = np.concatenate([
            _accessor(self.blob, self.bindata, self.blob["accessors"][self.attrs["JOINTS_%d" % s]])
            for s in range(sets)], axis=1).astype(np.int64)
        weights = np.concatenate([
            _accessor(self.blob, self.bindata, self.blob["accessors"][self.attrs["WEIGHTS_%d" % s]])
            for s in range(sets)], axis=1).astype(np.float64)
        return joints, weights


def _reference_weights(ref):
    """Dense (n_vertices, n_joints) weight matrix of the reference mesh."""
    joints, weights = ref.influences()
    dense = np.zeros((ref.pos.shape[0], len(ref.joint_names)), dtype=np.float64)
    rows = np.arange(joints.shape[0])
    for slot in range(joints.shape[1]):
        np.add.at(dense, (rows, joints[:, slot]), weights[:, slot])
    total = dense.sum(1, keepdims=True)
    total[total <= 0.0] = 1.0
    return dense / total


def _read_tris(blob, bindata):
    """Triangle index buffer of the (first, skinned) primitive."""
    prim = blob["meshes"][0]["primitives"][0]
    return _accessor(blob, bindata, blob["accessors"][prim["indices"]]).astype(np.int64).ravel()


def _graph(pos, tris, weld=WELD):
    """Edge list of the mesh, welded so UV seams do not cut the surface graph."""
    key = np.round(pos / weld).astype(np.int64)
    _, weld_id = np.unique(key, axis=0, return_inverse=True)
    n = int(weld_id.max()) + 1
    t = tris.reshape(-1, 3)
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    a, b = weld_id[e[:, 0]], weld_id[e[:, 1]]
    keep = a != b
    return weld_id, n, a[keep], b[keep]


def _scatter(weld_id, w, n):
    """Average the per-vertex rows of `w` onto the welded slots."""
    out = np.zeros((n, w.shape[1]))
    cnt = np.bincount(weld_id, minlength=n).astype(np.float64)
    for c in range(w.shape[1]):
        out[:, c] = np.bincount(weld_id, weights=w[:, c], minlength=n)
    out /= np.maximum(cnt, 1.0)[:, None]
    return out


def _neighbour_sum(a, b, x, n):
    """acc[i] = sum of x[j] over every neighbour j of i (undirected edges)."""
    acc = np.zeros_like(x)
    for c in range(x.shape[1]):
        acc[:, c] = np.bincount(a, weights=x[b, c], minlength=n) + \
                    np.bincount(b, weights=x[a, c], minlength=n)
    return acc


def _relabel(pos, tris, labels, iters=RELABEL_ITERS):
    """Majority-vote dominant-bone filter over the surface graph; drops leaked
    islands of one bone inside another bone's region."""
    weld_id, n, a, b = _graph(pos, tris)
    lab = np.zeros(n, dtype=np.int64)
    lab[weld_id] = labels
    n_lab = int(lab.max()) + 1
    for _ in range(iters):
        votes = np.zeros((n, n_lab))
        for L in range(n_lab):
            m = lab[b] == L
            if m.any():
                votes[:, L] += np.bincount(a[m], minlength=n)
            m = lab[a] == L
            if m.any():
                votes[:, L] += np.bincount(b[m], minlength=n)
        votes[np.arange(n), lab] += 0.01  # keep the current label on ties
        lab = votes.argmax(1)
    return lab[weld_id]


def _fill(pos, tris, dense, free, iters=FILL_ITERS):
    """Harmonic re-fill: `free` vertices take the average of their neighbours,
    fixed vertices keep their weights. Relabelled islands get weights consistent
    with the surface around them."""
    weld_id, n, a, b = _graph(pos, tris)
    free_w = np.zeros(n, dtype=bool)
    free_w[weld_id[free]] = True
    w = _scatter(weld_id, dense, n)
    cnt = np.bincount(a, minlength=n) + np.bincount(b, minlength=n)
    cnt = cnt.astype(np.float64)
    cnt[cnt == 0] = 1.0
    for _ in range(iters):
        avg = _neighbour_sum(a, b, w, n) / cnt[:, None]
        w[free_w] = avg[free_w]
    return w[weld_id]


def _head_fix(ref, ref_dense, aligned, dense, k=K_NEAREST, head_top=HEAD_TOP):
    """Re-derive the target's head from the reference's head/neck cluster only."""
    floor = ref.pos[:, 1].min()
    th = aligned[:, 1] - floor
    head_slots = {i for i, n in enumerate(ref.joint_names) if "Head" in n or "Neck" in n}
    src = np.array([i for i in range(ref_dense.shape[0])
                    if int(ref_dense[i].argmax()) in head_slots])
    out = dense.copy()
    dst = np.where(th >= head_top)[0]
    idx, dist = _nearest(aligned[dst], ref.pos[src], k)
    coef = 1.0 / (dist + 1e-4)
    coef = np.where(dist <= dist[:, :1] * NEIGHBOUR_SLACK + NEIGHBOUR_SLACK_M, coef, 0.0)
    coef /= coef.sum(1, keepdims=True)
    acc = np.zeros((dst.size, ref_dense.shape[1]))
    for j in range(k):
        acc += ref_dense[src[idx[:, j]]] * coef[:, j:j + 1]
    out[dst] = acc
    return out


def _seam_smooth(pos, tris, dense, iters=SEAM_ITERS, lam=SEAM_LAM):
    """Laplacian diffusion restricted to bone-boundary vertices: softens the sharp
    Spine<->Arm (armpit) and LeftUpLeg<->RightUpLeg (crotch) seams."""
    weld_id, n, a, b = _graph(pos, tris)
    lab = dense.argmax(1)
    weld_lab = np.zeros(n, dtype=np.int64)
    weld_lab[weld_id] = lab
    cross = weld_lab[a] != weld_lab[b]
    boundary = np.zeros(n, dtype=bool)
    boundary[a[cross]] = True
    boundary[b[cross]] = True
    w = _scatter(weld_id, dense, n)
    cnt = np.bincount(a, minlength=n) + np.bincount(b, minlength=n)
    cnt = cnt.astype(np.float64)
    cnt[cnt == 0] = 1.0
    for _ in range(iters):
        avg = _neighbour_sum(a, b, w, n) / cnt[:, None]
        w[boundary] = (1.0 - lam) * w[boundary] + lam * avg[boundary]
    total = w.sum(1, keepdims=True)
    total[total <= 0.0] = 1.0
    w /= total
    return w[weld_id]


def _nearest(target_pos, ref_pos, k):
    """Indices + distances of the k nearest reference vertices of every vertex."""
    out_idx = np.zeros((target_pos.shape[0], k), dtype=np.int64)
    out_dist = np.zeros((target_pos.shape[0], k), dtype=np.float64)
    chunk = 512
    for start in range(0, target_pos.shape[0], chunk):
        block = target_pos[start:start + chunk]
        d2 = ((block[:, None, :] - ref_pos[None, :, :]) ** 2).sum(axis=2)
        idx = np.argpartition(d2, k - 1, axis=1)[:, :k]
        out_idx[start:start + chunk] = idx
        out_dist[start:start + chunk] = np.sqrt(np.take_along_axis(d2, idx, axis=1))
    return out_idx, out_dist


def process(path, ref, ref_dense):
    name = os.path.basename(path)
    tgt = Rigged(path)
    if "JOINTS_1" in tgt.attrs:
        print("  SKIP %s: already carries 8 influences (JOINTS_1)" % name)
        return False

    # --- common space: equal height, centred bounding boxes -------------------
    c_ref = (ref.pos.min(0) + ref.pos.max(0)) / 2.0
    c_tgt = (tgt.pos.min(0) + tgt.pos.max(0)) / 2.0
    scale = (ref.pos[:, 1].max() - ref.pos[:, 1].min()) / \
        (tgt.pos[:, 1].max() - tgt.pos[:, 1].min())
    aligned = (tgt.pos - c_tgt) * scale + c_ref

    idx, dist = _nearest(aligned, ref.pos, K_NEAREST)
    coef = 1.0 / (dist + 1e-4)
    coef = np.where(dist <= dist[:, :1] * NEIGHBOUR_SLACK + NEIGHBOUR_SLACK_M, coef, 0.0)
    coef /= coef.sum(1, keepdims=True)

    slot_of = {n: i for i, n in enumerate(tgt.joint_names)}
    # reference joint slot -> character joint slot (-1 when the bone is gone)
    remap = np.array([slot_of.get(n, -1) for n in ref.joint_names], dtype=np.int64)

    dense = np.zeros((tgt.pos.shape[0], len(tgt.joint_names)), dtype=np.float64)
    for k in range(K_NEAREST):
        dense += ref_dense[idx[:, k]] * coef[:, k:k + 1]
    # --- body-part cleanup -----------------------------------------------------
    # The nearest-neighbour field crosses the head/shoulder gap (the aliens' heads
    # are wider than the reference's), so snap the head first, then relabel leaked
    # islands over the target's own surface graph, re-fill them harmonically and
    # soften the Spine<->Arm / thigh seams.
    dense = _head_fix(ref, ref_dense, aligned, dense)
    mapped = np.zeros_like(dense)
    for ref_slot, tgt_slot in enumerate(remap):
        if tgt_slot >= 0:
            mapped[:, tgt_slot] = dense[:, ref_slot]
    tris = _read_tris(tgt.blob, tgt.bindata)
    lab = mapped.argmax(1)
    new_lab = _relabel(tgt.pos, tris, lab)
    free = new_lab != lab
    mapped = _fill(tgt.pos, tris, mapped, free)
    mapped = _seam_smooth(tgt.pos, tris, mapped)

    # --- keep the strongest 4 influences and normalise ------------------------
    keep = np.argsort(-mapped, axis=1)[:, :MAX_INFLUENCES]
    top = np.take_along_axis(mapped, keep, axis=1)
    top[top < MIN_WEIGHT] = 0.0
    orphans = int((top.sum(1) <= 0.0).sum())
    if orphans:
        # never leave a vertex unweighted: fall back to its single best match
        bad = np.where(top.sum(1) <= 0.0)[0]
        keep[bad] = 0
        top[bad] = 0.0
        keep[bad, 0] = remap[np.argmax(ref_dense[idx[bad, 0]], axis=1)]
        top[bad, 0] = 1.0
    top /= top.sum(1, keepdims=True)
    order = np.argsort(keep, axis=1)  # ascending joint slot, like the old data
    keep = np.take_along_axis(keep, order, axis=1)
    top = np.take_along_axis(top, order, axis=1)

    _write_accessor(tgt.blob, tgt.bindata, tgt.blob["accessors"][tgt.attrs["JOINTS_0"]], keep)
    _write_accessor(tgt.blob, tgt.bindata, tgt.blob["accessors"][tgt.attrs["WEIGHTS_0"]], top)
    _write_glb(path, tgt.blob, tgt.bindata)

    # --- report ---------------------------------------------------------------
    check = Rigged(path)
    joints, weights = check.influences()
    joint_sum = weights.sum(1)
    far = int((dist[:, 0] > FAR_WARN).sum())
    strongest = np.argmax(weights, axis=1)
    dominant_joint = np.take_along_axis(joints, strongest[:, None], axis=1)[:, 0]
    counts = {}
    for slot in np.unique(dominant_joint):
        bone = check.joint_names[int(slot)]
        counts[bone.replace("mixamorig_", "")] = int((dominant_joint == slot).sum())
    top_bones = sorted(counts.items(), key=lambda e: -e[1])[:6]
    print("  %-15s verts=%d  weight_sum=[%.4f, %.4f]  far_matches=%d  orphans=%d"
          % (name, check.pos.shape[0], joint_sum.min(), joint_sum.max(), far, orphans))
    print("      dominant: %s" % "  ".join("%s=%d" % e for e in top_bones))
    return True


def main():
    ref = Rigged(SRC)
    ref_dense = _reference_weights(ref)
    print("reference %s: verts=%d joints=%d height=%.3f m"
          % (os.path.basename(SRC), ref.pos.shape[0], len(ref.joint_names),
             ref.pos[:, 1].max() - ref.pos[:, 1].min()))
    failed = 0
    for path in FILES:
        if not os.path.exists(path):
            print("MISSING: %s" % path)
            failed += 1
            continue
        if not process(path, ref, ref_dense):
            failed += 1
    print("DONE" if not failed else "DONE (%d FAILED)" % failed)
    if failed:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
