#!/usr/bin/env python3
"""Makes characters/rivet.glb: Rivet, a small street-sweeping robot of our own, with a simple skeleton of our own.
   python3 tools/make-character.py   (needs numpy; the same file every time)"""
import json, struct
import numpy as np

COLOURS = {"shell": (.93, .32, .16), "cream": (.95, .88, .72), "navy": (.05, .09, .22), "visor": (.02, .03, .05),
           "light": (.25, .9, .95), "rubber": (.09, .09, .1), "yellow": (1., .72, .05)}
# name: parent, place (m, y up, facing +z, arms out)
BONES = {"Hips": (None, (0, .46, 0)), "Spine": ("Hips", (0, .56, 0)), "Neck": ("Spine", (0, .80, 0)), "Head": ("Neck", (0, .85, 0))}
for side, s in (("Left", 1), ("Right", -1)):
    BONES |= {side + "Shoulder": ("Spine", (s*.09, .75, 0)), side + "Arm": (side + "Shoulder", (s*.20, .75, 0)),
              side + "ForeArm": (side + "Arm", (s*.35, .75, 0)), side + "Hand": (side + "ForeArm", (s*.50, .75, 0)),
              side + "UpLeg": ("Hips", (s*.095, .43, 0)), side + "Leg": (side + "UpLeg", (s*.095, .25, 0)),
              side + "Foot": (side + "Leg", (s*.095, .08, 0)), side + "ToeBase": (side + "Foot", (s*.095, .03, .09))}
NAMES = list(BONES)
parts = {c: [] for c in COLOURS}   # (points, normals, triangles, bone)

def blob(colour, bone, at, half, power=4., n=20):
    """A superellipsoid: power 2 is an egg, higher is a box with round edges."""
    u, v = np.meshgrid(np.linspace(-np.pi, np.pi, n + 1), np.linspace(-np.pi/2, np.pi/2, n//2 + 1))
    p = lambda x, e: np.sign(x) * np.abs(x) ** e
    e = 2 / power
    q = np.stack([p(np.cos(v), e)*p(np.sin(u), e), p(np.sin(v), e), p(np.cos(v), e)*p(np.cos(u), e)], -1).reshape(-1, 3)
    normal = p(q, power - 1) / np.array(half)
    normal /= np.maximum(np.linalg.norm(normal, axis=1, keepdims=True), 1e-9)
    w = n + 1
    tri = [t for r in range(n//2) for c in range(n) for a in [r*w + c]
           for t in ([a, a + 1, a + w + 1], [a, a + w + 1, a + w])]
    tri = [t for t in tri if np.linalg.norm(np.cross(q[t[1]] - q[t[0]], q[t[2]] - q[t[0]])) > 1e-9]   # none without area
    parts[colour].append((q*half + at, normal, np.array(tri), NAMES.index(bone)))

blob("navy", "Hips", (0, .46, 0), (.13, .06, .10))
blob("shell", "Spine", (0, .64, 0), (.17, .14, .13), 5)
blob("cream", "Spine", (0, .63, .115), (.10, .08, .03), 5)           # dustpan door
blob("yellow", "Spine", (0, .565, .14), (.07, .012, .02), 6)         # its handle
blob("navy", "Spine", (0, .64, -.16), (.11, .11, .06), 5)            # bin on the back
blob("rubber", "Neck", (0, .80, 0), (.05, .04, .05), 2)
blob("shell", "Head", (0, .95, 0), (.15, .115, .13), 3.2)
blob("visor", "Head", (0, .955, .09), (.12, .06, .055), 4)
for x in (-.05, .05): blob("light", "Head", (x, .955, .142), (.02, .028, .008), 2, 12)
blob("cream", "Head", (0, 1.065, 0), (.06, .02, .06), 3)             # lamp and its socket
blob("yellow", "Head", (0, 1.10, 0), (.038, .035, .038), 2.4, 14)
for side, s in (("Left", 1), ("Right", -1)):
    blob("cream", side + "Arm", (s*.20, .75, 0), (.05, .055, .055), 2.4)
    blob("navy", side + "Arm", (s*.275, .75, 0), (.08, .03, .03), 3)
    blob("shell", side + "ForeArm", (s*.42, .75, 0), (.08, .042, .042), 4)
    blob("rubber", side + "Hand", (s*.54, .75, 0), (.05, .035, .045), 3)
    blob("navy", side + "UpLeg", (s*.095, .34, 0), (.045, .10, .045), 3)
    blob("shell", side + "Leg", (s*.095, .17, 0), (.055, .085, .055), 4)
    blob("rubber", side + "Foot", (s*.095, .045, .03), (.065, .045, .11), 4)
    blob("yellow", side + "ToeBase", (s*.095, .04, .125), (.055, .025, .02), 4)

blob_bytes, views, accessors = b"", [], []
def put(a, kind, number, target=None, box=False):
    global blob_bytes
    data = a.tobytes()
    views.append({"buffer": 0, "byteOffset": len(blob_bytes), "byteLength": len(data)} | ({"target": target} if target else {}))
    accessors.append({"bufferView": len(views) - 1, "componentType": number, "count": len(a), "type": kind}
                     | ({"min": a.min(0).tolist(), "max": a.max(0).tolist()} if box else {}))
    blob_bytes += data + b"\0" * (-len(data) % 4)
    return len(accessors) - 1

nodes = []
for name, (parent, at) in BONES.items():
    nodes.append({"name": name, "translation": (np.array(at) - (BONES[parent][1] if parent else 0)).round(5).tolist()})
    if parent: nodes[NAMES.index(parent)].setdefault("children", []).append(len(nodes) - 1)
back = np.tile(np.eye(4, dtype="<f4"), (len(NAMES), 1, 1))
back[:, 3, :3] = [-np.array(at) for _, at in BONES.values()]          # glTF matrices go column by column
skin = {"joints": list(range(len(NAMES))), "skeleton": 0, "inverseBindMatrices": put(back.reshape(-1, 16), "MAT4", 5126)}
meshes = []
for colour, blobs in parts.items():
    start, tris = 0, []
    for q, _, t, _ in blobs:
        tris.append(t + start); start += len(q)
    joints = np.zeros((start, 4), "<u2"); joints[:, 0] = np.concatenate([[b]*len(q) for q, _, _, b in blobs])
    weights = np.zeros((start, 4), "<f4"); weights[:, 0] = 1
    meshes.append({"name": colour, "primitives": [{"material": len(meshes), "attributes": {
        "POSITION": put(np.concatenate([b[0] for b in blobs]).astype("<f4"), "VEC3", 5126, 34962, True),
        "NORMAL": put(np.concatenate([b[1] for b in blobs]).astype("<f4"), "VEC3", 5126, 34962),
        "JOINTS_0": put(joints, "VEC4", 5123, 34962), "WEIGHTS_0": put(weights, "VEC4", 5126, 34962)},
        "indices": put(np.concatenate(tris).astype("<u4").reshape(-1), "SCALAR", 5125, 34963)}]})
    nodes.append({"name": "rivet_" + colour, "mesh": len(meshes) - 1, "skin": 0})
doc = {"asset": {"version": "2.0", "generator": "GTAmari tools/make-character.py"}, "scene": 0,
       "scenes": [{"nodes": [0] + list(range(len(NAMES), len(nodes)))}], "nodes": nodes, "skins": [skin], "meshes": meshes,
       "materials": [{"name": c, "pbrMetallicRoughness": {"baseColorFactor": [*rgb, 1], "metallicFactor": 0,
                      "roughnessFactor": .6}} for c, rgb in COLOURS.items()],
       "accessors": accessors, "bufferViews": views, "buffers": [{"byteLength": len(blob_bytes)}]}
text = json.dumps(doc, separators=(",", ":")).encode(); text += b" " * (-len(text) % 4)
with open("characters/rivet.glb", "wb") as f:
    f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(blob_bytes)) + struct.pack("<I4s", len(text), b"JSON") + text
            + struct.pack("<I4s", len(blob_bytes), b"BIN\0") + blob_bytes)
print("characters/rivet.glb", sum(len(t) for b in parts.values() for _, _, t, _ in b), "triangles")
