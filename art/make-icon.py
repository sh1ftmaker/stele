"""Models and renders the Stele icon: an emerald tablet with carved scribbles.
Blender -b --factory-startup -P make-icon.py -- <out.png> <pixels> <samples> <grid> <full|small>"""
import bpy, sys, math, os, glob
import numpy as np

out, px, samples, NX, kind = (lambda a: (a[0], int(a[1]), int(a[2]), int(a[3]), a[4]))(sys.argv[sys.argv.index("--") + 1:])
small = kind == "small"
W, H, T = 1.0, 2.52, 0.34            # half width, height at the middle, thickness
NY = int(NX * 1.28)
rng = np.random.default_rng(11)

def noise(ny, nx, cells, seed, octaves=4, fall=0.5):
    r, total, amp = np.random.default_rng(seed), np.zeros((ny, nx)), 1.0
    for o in range(octaves):
        cy, cx = max(2, int(cells * ny / nx) * 2 ** o), cells * 2 ** o
        g = r.uniform(-1, 1, (cy + 2, cx + 2))
        y, x = np.linspace(0, cy, ny), np.linspace(0, cx, nx)
        iy, ix = np.minimum(y.astype(int), cy), np.minimum(x.astype(int), cx)
        fy, fx = y - iy, x - ix
        fy, fx = (fy * fy * (3 - 2 * fy))[:, None], (fx * fx * (3 - 2 * fx))[None, :]
        a, b = g[iy][:, ix], g[iy][:, ix + 1]
        c, d = g[iy + 1][:, ix], g[iy + 1][:, ix + 1]
        total += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        amp *= fall
    return total

# ---- outline: a rounded top with one corner broken off, like the Rosetta Stone
u = np.linspace(-1, 1, NX)
jag = noise(2, NX, 7, 5, 4, 0.5)[0]
top = H - 0.26 * np.abs(u) ** 2.6
cut = np.clip(u - 0.50, 0, None)
top = top - cut * 0.80 - np.where(cut > 0, 0.040 * jag * np.minimum(cut * 12, 1), 0.006 * jag)
v = np.linspace(0, 1, NY)
X = np.repeat(u[None, :] * W, NY, 0)
Y = v[:, None] * top[None, :]
for side, seed in ((-1, 8), (1, 9)):                                  # slightly uneven long sides
    X = X + 0.016 * noise(2, NY, 7, seed, 4, .5)[0][:, None] * np.clip(side * u, 0, 1)[None, :] ** 6

# ---- scribbles: strokes in a unit box, an invented script
def curve(p, n=9):
    p = np.array(p, float); q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); o = []
    for i in range(1, len(q) - 2):
        for t in np.linspace(0, 1, n, endpoint=i == len(q) - 3):
            o.append(0.5 * (2 * q[i] + (q[i + 1] - q[i - 1]) * t + (2 * q[i - 1] - 5 * q[i] + 4 * q[i + 1] - q[i + 2]) * t ** 2
                            + (3 * q[i] - q[i - 1] - 3 * q[i + 1] + q[i + 2]) * t ** 3))
    return np.array(o)
def ring(cx, cy, rx, ry, a=0, b=360, n=14):
    t = np.radians(np.linspace(a, b, n)); return np.c_[cx + rx * np.cos(t), cy + ry * np.sin(t)]
# Pieces of handwriting: each starts and ends on the line, so they join into words. (points, width)
bits = [
    ([(.14, .50), (.28, .06)], .42), ([(.14, .62), (.30, .04)], .46),                            # small teeth
    ([(.10, .55), (.24, .08), (.38, .62), (.52, .05), (.66, .50)], .80),                         # a row of teeth
    ([(.45, -.06), (1.0, .02)], 1.35),                                                           # long sweep
    ([(.06, 1.35), (.02, 2.05), (.16, 1.2), (.22, .1)], .46),                                    # tall stroke
    ([(.02, 1.5), (.62, 1.85), (.80, 1.45), (.30, 1.05), (.34, .15)], .74),                      # flag
    ([(.22, -.55), (.80, -.95), (1.36, -.55), (1.44, .05)], 1.62),                               # bowl below the line
    ([(.20, .62), (.56, .70), (.62, .28), (.30, .10)], .86),                                     # knot
    ([(.44, .35), (.98, .92), (.40, 1.12), (.26, .62), (.86, .16)], 1.22),                       # folded hook
]
ends = [([(.50, -.30), (.62, -1.05), (-.10, -1.30), (-.85, -.95)], .75), ([(.5, -.35), (1.25, -.62), (1.72, .02), (1.55, .52)], 1.85),
        ([(.55, .02), (1.1, .10), (1.42, .62), (1.12, .98), (.92, .62)], 1.6)]
alone = [
    [ring(.5, .75, .52, .52), ring(.5, .75, .05, .05, n=5)], [ring(.55, .75, .55, .62, 50, 310)],
    [np.array([[.5 + .62 * (1 - t) * math.cos(10.5 * t + 1), .72 + .66 * (1 - t) * math.sin(10.5 * t + 1)] for t in np.linspace(0, .9, 36)])],
    [curve([(.05, .1), (.5, 1.4), (.98, .1), (.05, .1)], 6)], [curve([(.05, .2), (.5, .02), (.95, .3)]), curve([(.1, .8), (.5, .62), (.9, .9)]), curve([(.2, 1.35), (.5, 1.2), (.85, 1.42)])],
]
flip = lambda p: p * [-1, 1]                                             # it runs from right to left
def strokes():
    if small:
        rows = [[alone[2], [curve([(0, 1.2), (.5, 1.35), (1.0, 1.1), (.9, .4), (.35, .1)], 8)], [curve([(.1, 1.4), (.2, .3), (.6, .05), (1.0, .4)], 8)]],
                [[curve([(0, .4), (.35, 1.1), (.7, .4), (1.05, 1.1), (1.4, .45)], 8)], [curve([(.05, 1.3), (.55, 1.45), (.95, 1.15), (.5, .85), (.55, -.05)], 8)], alone[1]],
                [[curve([(1.0, 1.3), (.2, 1.1), (.4, .65), (.9, .5), (.6, 0), (.05, .15)], 8)], [curve([(0, .9), (.6, 1.1), (1.2, .8), (1.7, 1.0)], 8), curve([(.3, .35), (.9, .25), (1.35, .4)], 8)]]]
        for y, row in zip((1.62, .98, .34), rows):
            for i, sign in enumerate(row):
                for p in sign: yield flip(np.c_[-.70 + (.14 if y > 1.5 else 0) + i * .50 + .30 * p[:, 0], y + .29 * p[:, 1]])
        return
    lines = 4 if small else 7
    first, last = (1.80, .40) if small else (2.02, .30)
    step = (first - last) / (lines - 1); h = step * (.30 if small else .31)
    for row in range(lines):
        base = first - row * step - h * .55; x = -.80 + rng.uniform(0, .05)
        stop = .80 - (rng.uniform(.3, .7) if row == lines - 1 else rng.uniform(0, .05)); drift = rng.normal(0, .012)
        if row == 0: x += .20                                                                    # the broken corner
        while x < stop - h * 1.2:
            put = lambda p: np.c_[x + h * p[:, 0] + h * .16 * p[:, 1], base + drift * (x + .8) + h * (1.1 - p[:, 1])]
            if rng.random() < .22:
                for s in alone[rng.integers(len(alone))]: yield flip(put(s + rng.normal(0, .012, s.shape)))
                x += h * 1.55; continue
            pts, w, last_bit = [(0, rng.uniform(0, .5))], 0.0, -1
            for i in range(rng.integers(2, 4 if small else 7)):
                k = int(rng.choice([j for j in range(len(bits)) if j != last_bit])); p, bw = bits[k]
                if x + h * (w + bw) > stop: break
                sx, sy = rng.uniform(.9, 1.15), rng.uniform(.86, 1.12); last_bit = k
                pts += [(w + a * sx + rng.normal(0, .02), b * sy + rng.normal(0, .02)) for a, b in p]; w += bw * sx; pts.append((w, rng.uniform(-.04, .10)))
            if len(pts) == 1: break
            if rng.random() < .75:
                p, bw = ends[rng.integers(len(ends))]
                if x + h * (w + bw) < stop: pts += [(w + a, b) for a, b in p]; w += bw * .85
            yield flip(put(curve(pts, 7)))
            for _ in range(rng.integers(0, 2)):                                                  # dots and dashes above and below
                dx, dy = rng.uniform(.2, max(.3, w - .2)), rng.choice([1.25, 1.55, -.62]); long = rng.choice([.06, .06, .36])
                yield flip(put(np.array([(dx, dy), (dx + long, dy + long * .35)])))
            x += h * (w + rng.uniform(.42, .72))
groove = np.zeros((NY, NX)); radius = 0.074 if small else 0.0265
for path in strokes():
    n = len(path); way = np.gradient(path, axis=0) if n > 2 else np.repeat(path[1:] - path[:1], n, 0); t = (np.arange(n) + .5) / n
    # a reed pen: broad along the line, thin on upstrokes, tapered at both ends
    pen = 0.78 + 0.40 * np.abs(np.sin(np.arctan2(way[:, 1], way[:, 0]) - 2.25)) if not small else np.full(n, 1.0)
    width = radius * pen * (0.62 + 0.38 * np.minimum(1, np.minimum(5 * t + .2, 4 * (1 - t) + .25)))
    if n > 6: width = np.convolve(np.pad(width, 2, "edge"), np.ones(5) / 5, "valid")
    for i in range(n - 1):
        a, b = path[i], path[i + 1]; r = max(width[i], width[i + 1])
        lo, hi = np.minimum(a, b) - r * 1.6, np.maximum(a, b) + r * 1.6
        i0, i1 = np.searchsorted(u, [lo[0], hi[0]]); j0, j1 = int(max(0, lo[1] / H * NY - 2)), int(min(NY, hi[1] / (H - .75) * NY + 2))
        if i1 <= i0 or j1 <= j0: continue
        gx, gy = X[j0:j1, i0:i1], Y[j0:j1, i0:i1]; d = b - a; L = max(d @ d, 1e-9)
        s = np.clip(((gx - a[0]) * d[0] + (gy - a[1]) * d[1]) / L, 0, 1)
        q = np.clip(1 - np.hypot(gx - a[0] - s * d[0], gy - a[1] - s * d[1]) / (width[i] + s * (width[i + 1] - width[i])), 0, 1)
        groove[j0:j1, i0:i1] = np.maximum(groove[j0:j1, i0:i1], q)
wear = noise(NY, NX, 7, 21, 5)
depth = np.clip(groove * 1.25, 0, 1)
depth *= np.clip(0.92 + 0.22 * wear, .45, 1)                      # some strokes are worn shallower

# ---- front face: worn edge, chips, gentle waves
edge = np.minimum(np.minimum((1 - np.abs(X)), Y), (top[None, :] - Y)); edge = np.clip(edge, 0, None)
bev = 0.075 + 0.030 * noise(NY, NX, 6, 31, 4)
round_ = np.clip(1 - edge / bev, 0, 1)
chips = np.clip(noise(NY, NX, 11, 41, 3, .55) - 0.42, 0, None) * np.clip(1 - edge / 0.21, 0, 1)
Z = T / 2 - 0.085 * round_ ** 2.2 - 0.30 * chips - (0.075 if small else 0.055) * depth
Z += 0.010 * noise(NY, NX, 3, 51, 3) + 0.0022 * noise(NY, NX, 60, 61, 3)

Z = np.maximum(Z, -T / 2 + 0.11)                                  # chips never go all the way through

# ---- closed mesh: front, back, sides
R = 26; per = [(0, i) for i in range(NX)] + [(j, NX - 1) for j in range(1, NY)] + [(NY - 1, i) for i in range(NX - 2, -1, -1)] + [(j, 0) for j in range(NY - 2, 0, -1)]
per = np.array(per); M = len(per); fi = np.arange(NX * NY).reshape(NY, NX)
front = np.c_[X.ravel(), Y.ravel(), Z.ravel()]
back = np.c_[X.ravel(), Y.ravel(), (-T / 2 + 0.05 * round_ ** 2.2 + 0.006 * wear).ravel()]
pf, pb = front[fi[per[:, 0], per[:, 1]]], back[fi[per[:, 0], per[:, 1]]]
nxt, prv = np.roll(pf[:, :2], -8, 0), np.roll(pf[:, :2], 8, 0); tan = nxt - prv; nor = np.c_[tan[:, 1], -tan[:, 0]]; nor /= np.linalg.norm(nor, axis=1)[:, None] + 1e-9
sn = noise(R, M, 40, 71, 3); mid = []
for k in range(1, R - 1):
    t = k / (R - 1); p = pf * (1 - t) + pb * t; p[:, :2] += nor * ((0.030 * math.sin(math.pi * t) + 0.012 * sn[k] * math.sin(math.pi * t))[:, None]); mid.append(p)
verts = np.vstack([front, back] + mid); N = NX * NY
q = np.stack([fi[:-1, :-1], fi[:-1, 1:], fi[1:, 1:], fi[1:, :-1]], -1).reshape(-1, 4)
faces = [q, q[:, ::-1] + N]
ring_ids = [fi[per[:, 0], per[:, 1]]] + [2 * N + k * M + np.arange(M) for k in range(R - 2)] + [fi[per[:, 0], per[:, 1]] + N]
for a, b in zip(ring_ids[:-1], ring_ids[1:]):
    faces.append(np.stack([a, b, np.roll(b, -1), np.roll(a, -1)], -1))
faces = np.vstack(faces)

bpy.ops.wm.read_factory_settings(use_empty=True)
me = bpy.data.meshes.new("tablet"); me.vertices.add(len(verts)); me.vertices.foreach_set("co", verts.astype(np.float32).ravel())
me.loops.add(faces.size); me.loops.foreach_set("vertex_index", faces.astype(np.int32).ravel())
me.polygons.add(len(faces)); me.polygons.foreach_set("loop_start", np.arange(0, faces.size, 4, dtype=np.int32))
me.update(calc_edges=True); me.validate()
me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool))
at = me.attributes.new("carved", "FLOAT", "POINT"); vals = np.zeros(len(verts), np.float32); vals[:N] = depth.ravel(); at.data.foreach_set("value", vals)
tab = bpy.data.objects.new("tablet", me); scene = bpy.context.scene; scene.collection.objects.link(tab)

# ---- materials
def nodes(mat):
    if hasattr(mat, "use_nodes"): mat.use_nodes = True
    t = mat.node_tree; t.nodes.clear(); return t, t.nodes.new, t.links.new
def ramp(new, stops):
    r = new("ShaderNodeValToRGB"); e = r.color_ramp.elements
    while len(e) < len(stops): e.new(.5)
    for el, (p, c) in zip(e, stops): el.position = p; el.color = (*c, 1)
    return r
em = bpy.data.materials.new("emerald"); t, new, link = nodes(em)
co = new("ShaderNodeTexCoord"); o = new("ShaderNodeOutputMaterial")
big = new("ShaderNodeTexNoise"); big.inputs["Scale"].default_value = 1.7; big.inputs["Detail"].default_value = 9; big.inputs["Distortion"].default_value = 1.6
link(co.outputs["Object"], big.inputs["Vector"])
tint = ramp(new, [(.30, (.0008, .040, .018)), (.52, (.0025, .155, .066)), (.74, (.022, .400, .185))]); link(big.outputs["Fac"], tint.inputs["Fac"])
vein = new("ShaderNodeTexNoise"); vein.inputs["Scale"].default_value = 3.1; vein.inputs["Detail"].default_value = 12; vein.inputs["Distortion"].default_value = 2.4; link(co.outputs["Object"], vein.inputs["Vector"])
vr = ramp(new, [(.485, (0, 0, 0)), (.50, (1, 1, 1)), (.515, (0, 0, 0))]); link(vein.outputs["Fac"], vr.inputs["Fac"])
mx = new("ShaderNodeMix"); mx.data_type = "RGBA"; link(vr.outputs["Color"], mx.inputs[0]); link(tint.outputs["Color"], mx.inputs[6]); mx.inputs[7].default_value = (.20, .72, .44, 1)
half = new("ShaderNodeMath"); half.operation = "MULTIPLY"; half.inputs[1].default_value = .30; link(vr.outputs["Color"], half.inputs[0]); link(half.outputs[0], mx.inputs[0])
p = new("ShaderNodeBsdfPrincipled"); link(mx.outputs[2], p.inputs["Base Color"])
rg = new("ShaderNodeTexNoise"); rg.inputs["Scale"].default_value = 9; rg.inputs["Detail"].default_value = 8; link(co.outputs["Object"], rg.inputs["Vector"])
rr = new("ShaderNodeMapRange"); rr.inputs[1].default_value = .35; rr.inputs[2].default_value = .7; rr.inputs[3].default_value = .10; rr.inputs[4].default_value = .34; link(rg.outputs["Fac"], rr.inputs[0]); link(rr.outputs[0], p.inputs["Roughness"])
p.inputs["IOR"].default_value = 1.58; p.inputs["Transmission Weight"].default_value = .38
p.inputs["Subsurface Weight"].default_value = .85; p.inputs["Subsurface Radius"].default_value = (.06, .55, .22); p.inputs["Subsurface Scale"].default_value = .30
p.inputs["Coat Weight"].default_value = .55; p.inputs["Coat Roughness"].default_value = .07
at_ = new("ShaderNodeAttribute"); at_.attribute_name = "carved"
gold = new("ShaderNodeBsdfPrincipled"); gold.inputs["Base Color"].default_value = (1.0, .77, .40, 1); gold.inputs["Metallic"].default_value = .92; gold.inputs["Roughness"].default_value = .36
flake = new("ShaderNodeTexNoise"); flake.inputs["Scale"].default_value = 26; flake.inputs["Detail"].default_value = 6; link(co.outputs["Object"], flake.inputs["Vector"])
fr = new("ShaderNodeMapRange"); fr.inputs[1].default_value = .37; fr.inputs[2].default_value = .45; link(flake.outputs["Fac"], fr.inputs[0])
cr = new("ShaderNodeMapRange"); cr.inputs[1].default_value = .30; cr.inputs[2].default_value = .55; link(at_.outputs["Fac"], cr.inputs[0])
gm = new("ShaderNodeMath"); gm.operation = "MULTIPLY"; link(cr.outputs[0], gm.inputs[0]); link(fr.outputs[0], gm.inputs[1])
ms = new("ShaderNodeMixShader"); link(gm.outputs[0], ms.inputs[0]); link(p.outputs[0], ms.inputs[1]); link(gold.outputs[0], ms.inputs[2]); link(ms.outputs[0], o.inputs["Surface"])
tab.data.materials.append(em)

wall = bpy.data.materials.new("slate"); t, new, link = nodes(wall); co = new("ShaderNodeTexCoord"); o = new("ShaderNodeOutputMaterial"); p = new("ShaderNodeBsdfPrincipled")
n1 = new("ShaderNodeTexNoise"); n1.inputs["Scale"].default_value = .9; n1.inputs["Detail"].default_value = 12; n1.inputs["Roughness"].default_value = .62; link(co.outputs["Object"], n1.inputs["Vector"])
r1 = ramp(new, [(.3, (.0045, .0110, .0095)), (.7, (.020, .036, .031))]); link(n1.outputs["Fac"], r1.inputs["Fac"]); link(r1.outputs["Color"], p.inputs["Base Color"]); p.inputs["Roughness"].default_value = .62
bp = new("ShaderNodeBump"); bp.inputs["Strength"].default_value = .55; bp.inputs["Distance"].default_value = .12; link(n1.outputs["Fac"], bp.inputs["Height"]); link(bp.outputs[0], p.inputs["Normal"]); link(p.outputs[0], o.inputs["Surface"])
for loc, rot in (((0, 0, -1.25), (0, 0, 0)), ((0, -.20, 2), (math.radians(-90), 0, 0))):
    bpy.ops.mesh.primitive_plane_add(size=16, location=loc, rotation=rot); bpy.context.object.data.materials.append(wall)

tab.rotation_euler = (math.radians(-9), math.radians(18), math.radians(1.2)); tab.location = (0.02, 0, -.05)
bpy.context.view_layer.update()
m = np.array(tab.matrix_world); tab.location.y = -.20 - float((verts @ m[1, :3]).min() + m[1, 3]) - .012

# ---- light and camera (Y is up, the camera looks along -Z)
from mathutils import Vector
def look(ob, loc, at):
    z = (Vector(loc) - Vector(at)).normalized(); x = Vector((0, 1, 0)).cross(z).normalized(); y = z.cross(x)
    from mathutils import Matrix
    ob.matrix_world = Matrix.Translation(loc) @ Matrix((x, y, z)).transposed().to_4x4()
def area(loc, at, size, power, color, seen=True):
    l = bpy.data.lights.new("l", "AREA"); l.shape = "RECTANGLE"; l.size, l.size_y = size; l.energy = power; l.color = color
    ob = bpy.data.objects.new("l", l); look(ob, loc, at); scene.collection.objects.link(ob); ob.visible_camera = False; ob.visible_transmission = False; ob.visible_glossy = seen; return ob
mid_ = (0, 1.25, 0)
area((-3.4, 4.6, 3.6), mid_, (1.6, 2.6), 330, (1, .95, .86))      # key, raking across the carving
area((3.6, 2.2, .7), mid_, (.7, 3.2), 150, (.72, 1, .88))          # edge light on the broken side
area((-.5, 1.9, -1.15), (.0, 1.3, 0), (2.4, 2.4), 46, (.62, 1, .74), False)  # glow from behind
area((0, .9, 6), mid_, (4, 3), 34, (.9, 1, .96), False)
w = bpy.data.worlds.new("w"); scene.world = w; t, new, link = nodes(w); o = new("ShaderNodeOutputWorld"); b = new("ShaderNodeBackground"); b.inputs["Strength"].default_value = .22
h = [f for f in glob.glob(os.path.join(bpy.utils.resource_path("LOCAL"), "datafiles/studiolights/world/*.exr")) if "studio" in f.lower() or "interior" in f.lower()]
if h:
    e = new("ShaderNodeTexEnvironment"); e.image = bpy.data.images.load(sorted(h)[-1]); link(e.outputs[0], b.inputs[0])
link(b.outputs[0], o.inputs["Surface"])
cam = bpy.data.cameras.new("c"); cam.lens = 85; co_ = bpy.data.objects.new("c", cam); look(co_, (-.10, 1.62, 7.55 if not small else 6.75), (-0.10, 1.02, 0)); scene.collection.objects.link(co_); scene.camera = co_

scene.render.engine = "CYCLES"; c = scene.cycles; c.samples = samples; c.use_denoising = True; c.max_bounces = 14; c.transmission_bounces = 10
try:
    pr = bpy.context.preferences.addons["cycles"].preferences; pr.compute_device_type = "METAL"; pr.get_devices()
    for d in pr.devices: d.use = d.type == "METAL"
    c.device = "GPU"
except Exception as x: print("no GPU:", x)
scene.render.resolution_x = scene.render.resolution_y = px; scene.render.resolution_percentage = 100
scene.view_settings.view_transform = "AgX"; scene.view_settings.look = "AgX - Medium High Contrast"; scene.view_settings.exposure = .35
scene.render.image_settings.file_format = "PNG"; scene.render.filepath = out
bpy.ops.render.render(write_still=True)
print("RENDERED", out)
