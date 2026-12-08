#!/usr/bin/env python3
"""
Bake per-vehicle sprite flipbooks (one per vehicle type) for the train consist.

Each vehicle on screen picks the frame for the rail bearing under its own
position, so the train bends round curves. Coaches look the same from both
ends and need 180 deg of yaw; the locomotive needs 360.

The camera tilt must match TiltView.tiltRad in lib/src/map/tilt_view.dart:

    screen right = x (east)
    screen up    = y*cos(t) + z*sin(t)
    depth        = -y*sin(t) + z*cos(t)

Frame i = heading i * degPerFrame clockwise from north. The vehicle's ground
centre sits at the frame centre at a fixed pxPerUnit.

Run:  python3 tools/gen_consist_atlas.py [out_dir]   (numpy + pillow)
Writes train_{loco,power,coach}.png/.json to assets/train by default.
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

TILT = 0.92                 # radians from straight down; == TiltView.tiltRad
FRAME = 384                 # output frame size (square), px
SS = 4                      # supersampling
COLS = 8                    # keeps the 72-frame loco atlas under 4096 px a side
PX_PER_UNIT = 80.0          # output px per model unit (ground scale)

VEHICLE_LEN = 4.0               # model units; spacing in the app = VEHICLE_LEN + GAP
GAP = 0.18
VEHICLE_W = 0.82
LIGHT = np.array([-0.45, -0.55, 0.70])
LIGHT /= np.linalg.norm(LIGHT)
VIEW = np.array([0.0, -math.sin(TILT), math.cos(TILT)])
HALF = (LIGHT + VIEW) / np.linalg.norm(LIGHT + VIEW)
AMBIENT = 0.55

BLUE = (42, 98, 178)
BLUE_DARK = (25, 57, 117)
BLUE_LIGHT = (103, 157, 216)
GREEN = (38, 91, 158)          # Indian LHB sleeper/coach blue
GREEN_DARK = (25, 57, 105)
WHITE = (240, 240, 236)
ROOF = (206, 208, 206)
RED = (200, 34, 44)
GLASS = (34, 44, 56)
GLINT = (92, 116, 138)
BOGIE = (52, 52, 55)
WHEEL = (24, 24, 24)
UNDER = (44, 44, 47)
YELLOW = (240, 196, 40)
LAMP = (255, 246, 210)


class Mesh:
    def __init__(self):
        self.faces = []

    def poly(self, pts, normal, rgb, layer=0, outlined=True, alpha=1.0):
        self.faces.append((np.array(pts, float), np.array(normal, float), rgb, layer, outlined, alpha))

    def box(self, x0, x1, y0, y1, z0, z1, rgb, top=None, ends=None, skip=(), layer=0, top_alpha=1.0):
        self.extrude(x0, x1, [(y0, z0), (y0, z1), (y1, z1), (y1, z0)], rgb, top, ends, skip,
                     layer=layer, top_alpha=top_alpha)

    def extrude(self, x0, x1, profile, rgb, top=None, ends=None, skip=(), smooth=False, layer=0,
                top_alpha=1.0):
        """Sweeps a cross-section (y, z points, clockwise seen from +x, bottom edge open) along x.

        Faces whose normal points mostly up take [top]; [smooth] drops the outline between
        them so a curved roof shades as one surface. Roof-top parts use [layer] 1 so they are
        drawn after the whole body: depth-sorting them against the long roof faces hides them.
        """
        top = top or rgb
        ends = ends or rgb
        for (ya, za), (yb, zb) in zip(profile, profile[1:]):
            n = np.array([0.0, -(zb - za), yb - ya])
            n /= np.linalg.norm(n)
            up = n[2] > 0.5
            if ('top' if up else 'side') in skip:
                continue
            self.poly([(x0, ya, za), (x1, ya, za), (x1, yb, zb), (x0, yb, zb)], n,
                      top if up else rgb, layer, not (smooth and up), top_alpha if up else 1.0)
        if 'east' not in skip:
            self.poly([(x1, y, z) for y, z in reversed(profile)], (1, 0, 0), ends, layer)
        if 'west' not in skip:
            self.poly([(x0, y, z) for y, z in profile], (-1, 0, 0), ends, layer)

    def side(self, x0, x1, z0, z1, rgb, layer=1, inset=0.0):
        """Decal on both long sides, slightly proud of the body."""
        hw = VEHICLE_W / 2 - inset + 0.004
        self.poly([(x0, -hw, z0), (x1, -hw, z0), (x1, -hw, z1), (x0, -hw, z1)], (0, -1, 0), rgb, layer, False)
        self.poly([(x1, hw, z0), (x0, hw, z0), (x0, hw, z1), (x1, hw, z1)], (0, 1, 0), rgb, layer, False)

    def end(self, x, y0, y1, z0, z1, rgb, sign, layer=1):
        x += 0.004 * sign
        pts = [(x, y0, z0), (x, y1, z0), (x, y1, z1), (x, y0, z1)]
        self.poly(pts if sign > 0 else pts[::-1], (sign, 0, 0), rgb, layer, False)

    def disc(self, centre, axis, r, rgb, layer=1, n=12):
        """Flat n-gon decal; [axis] is its normal: 'y-', 'y+' or 'z+'."""
        cx, cy, cz = centre
        pts = []
        for i in range(n):
            a = 2 * math.pi * i / n
            u, v = r * math.cos(a), r * math.sin(a)
            pts.append({'y-': (cx + u, cy, cz + v), 'y+': (cx - u, cy, cz + v), 'z+': (cx + u, cy + v, cz)}[axis])
        normal = {'y-': (0, -1, 0), 'y+': (0, 1, 0), 'z+': (0, 0, 1)}[axis]
        self.poly(pts, normal, rgb, layer, False)


def arch(hw, z_eave, z_crown, z_bottom, n=8):
    """Body cross-section: vertical walls up to the eave, then an elliptical roof."""
    pts = [(-hw, z_bottom), (-hw, z_eave)]
    for i in range(1, n):
        a = math.pi * i / n
        pts.append((-hw * math.cos(a), z_eave + (z_crown - z_eave) * math.sin(a)))
    return pts + [(hw, z_eave), (hw, z_bottom)]


def chamfer(hw, z_bottom, z_top, c):
    return [(-hw, z_bottom), (-hw, z_top - c), (-hw + c, z_top), (hw - c, z_top), (hw, z_top - c), (hw, z_bottom)]


def running_gear(m, half, under=True):
    hw = VEHICLE_W / 2 - 0.07
    if under:
        m.box(-half + 0.25, half - 0.25, -hw + 0.03, hw - 0.03, 0.10, 0.18, UNDER, skip=('top',))
    for cx in (-half + 0.7, half - 0.7):
        # Its top face sorts over the body side near the vehicle ends; drawn half-transparent on purpose.
        m.box(cx - 0.45, cx + 0.45, -hw, hw, 0.03, 0.17, BOGIE, top_alpha=0.15)
        for wx in (cx - 0.25, cx + 0.25):
            for s, axis in ((-1, 'y-'), (1, 'y+')):
                m.disc((wx, s * (hw + 0.004), 0.095), axis, 0.085, WHEEL)
                m.disc((wx, s * (hw + 0.006), 0.095), axis, 0.03, (90, 90, 92), layer=2, n=8)


def coach():
    """Indian LHB passenger coach: steel blue body, end doors and barred windows."""
    m = Mesh()
    h, hw = VEHICLE_LEN / 2, VEHICLE_W / 2
    running_gear(m, h)
    z_low, z_mid, z_eave, z_crown = 0.18, 0.50, 0.84, 0.98
    m.box(-h, h, -hw, hw, z_low, z_mid, GREEN, ends=GREEN_DARK, skip=('top',))
    m.extrude(-h, h, arch(hw, z_eave, z_crown, z_mid), WHITE, top=ROOF, ends=(222, 222, 218), smooth=True)
    m.side(-h, h, z_mid - 0.035, z_mid + 0.02, (205, 211, 218))            # LHB waist band
    win0, win1, n = -h + 0.52, h - 0.52, 8
    step = (win1 - win0) / n
    for i in range(n):
        x = win0 + i * step
        m.side(x + 0.05, x + step - 0.05, z_mid + 0.09, z_mid + 0.27, GLASS, 2)
        m.side(x + 0.05, x + step - 0.05, z_mid + 0.22, z_mid + 0.27, GLINT, 3)
        # Thin window bars are a defining visible detail on Indian sleeper stock.
        for bar in (-0.025, 0.025):
            m.side(x + step / 2 - 0.012, x + step / 2 + 0.012,
                   z_mid + 0.08, z_mid + 0.28, (165, 181, 198), 4)
    for s in (-1, 1):
        d0, d1 = sorted((s * (h - 0.40), s * (h - 0.14)))
        m.side(d0, d1, z_low + 0.03, z_mid, (24, 62, 112), 2)                  # end doors
        m.side(d0, d1, z_mid + 0.02, z_eave - 0.03, (214, 214, 208), 2)
        m.side(d0 + 0.05, d1 - 0.05, z_mid + 0.09, z_mid + 0.25, GLASS, 3)
        m.end(s * h, -0.17, 0.17, z_low + 0.04, z_eave - 0.04, (60, 64, 70), s)  # gangway
    for x in (-1.2, 0.0, 1.2):                                             # roof vents
        m.box(x - 0.12, x + 0.12, -0.07, 0.07, z_crown - 0.01, z_crown + 0.05, (170, 172, 170), layer=1)
    return m


def power_vehicle():
    m = Mesh()
    h, hw = VEHICLE_LEN / 2, VEHICLE_W / 2
    running_gear(m, h)
    m.extrude(-h, h, arch(hw, 0.84, 0.97, 0.18), GREEN, top=(76, 126, 90), ends=GREEN_DARK, smooth=True)
    m.side(-h, h, 0.465, 0.52, RED)
    for s in (-1, 1):                                                      # radiator grilles
        g0, g1 = sorted((s * (h - 0.25), s * (h - 0.95)))
        m.side(g0, g1, 0.30, 0.78, (186, 196, 190), 2)
        for k in range(7):
            z = 0.33 + k * 0.064
            m.side(g0 + 0.03, g1 - 0.03, z, z + 0.022, (96, 108, 102), 3)
        m.end(s * h, -0.17, 0.17, 0.22, 0.80, (60, 64, 70), s)
    m.side(-0.40, 0.40, 0.58, 0.76, WHITE, 2)                             # logo plate
    m.side(-0.30, 0.30, 0.64, 0.70, RED, 3)
    for x in (-0.9, 0.9):                                                  # exhausts
        m.box(x - 0.18, x + 0.18, -0.12, 0.12, 0.95, 1.03, (54, 70, 60), layer=1)
    return m


def loco():
    """Indian WAP-7 electric locomotive with two cabs and blue-white livery."""
    m = Mesh()
    h, hw = VEHICLE_LEN / 2 - 0.15, VEHICLE_W / 2
    w = hw - 0.05
    running_gear(m, h)
    m.extrude(-h, h - 1.0, chamfer(w, 0.18, 0.88, 0.09), BLUE, top=BLUE_DARK, ends=BLUE_DARK)       # hood
    m.extrude(h - 1.0, h - 0.45, chamfer(hw, 0.18, 1.02, 0.08), BLUE, top=BLUE_DARK, ends=BLUE)    # front cab
    m.extrude(h - 0.45, h, chamfer(w, 0.18, 0.62, 0.06), BLUE_LIGHT, top=BLUE, ends=BLUE)          # front nose
    # The WAP-7 has a driving cab at each end; mirror the cab/nose geometry.
    m.extrude(-h, -h + 0.45, chamfer(w, 0.18, 0.62, 0.06), BLUE_LIGHT, top=BLUE, ends=BLUE)
    m.extrude(-h + 0.45, -h + 1.0, chamfer(hw, 0.18, 1.02, 0.08), BLUE, top=BLUE_DARK, ends=BLUE)

    for direction in (-1, 1):
        cab = direction * (h - 0.75)
        nose = direction * h
        m.side(cab - 0.20, cab + 0.20, 0.70, 0.92, GLASS, 2)              # cab side windows
        m.side(cab - 0.20, cab + 0.20, 0.86, 0.92, GLINT, 3)
        for y0, y1 in ((-hw + 0.1, -0.03), (0.03, hw - 0.1)):
            m.end(direction * (h - 0.45), y0, y1, 0.70, 0.95, GLASS, direction, layer=2)
            m.end(direction * (h - 0.45), y0, y1, 0.89, 0.95, GLINT, direction, layer=3)
        m.end(nose, -w, w, 0.28, 0.36, YELLOW, direction)                 # safety stripe
        for y in (-0.24, 0.24):
            m.end(nose, y - 0.06, y + 0.06, 0.44, 0.52, LAMP, direction, layer=2)
        m.end(direction * (h - 0.45), -0.07, 0.07, 0.97, 1.00, LAMP, direction, layer=2)
    m.side(-h, h, 0.38, 0.48, WHITE, inset=0.05)                         # white side band
    for i in range(5):                                                     # hood louvres
        x = -h + 0.3 + i * 0.5
        m.side(x, x + 0.3, 0.52, 0.76, BLUE_DARK, 2, inset=0.05)
        for k in range(4):
            z = 0.55 + k * 0.055
            m.side(x + 0.02, x + 0.28, z, z + 0.02, (16, 34, 92), 3, inset=0.05)
    for x in (-h + 0.45, -h + 1.05):                                       # radiator fans
        m.disc((x, 0, 0.885), 'z+', 0.16, (28, 36, 64))
        m.disc((x, 0, 0.887), 'z+', 0.05, (90, 96, 110), layer=2, n=8)
    m.box(h - 1.45, h - 1.25, -0.06, 0.06, 0.88, 0.98, (30, 30, 34), layer=1)       # exhaust stack
    return m


def shade(rgb, n):
    lum = AMBIENT + (1 - AMBIENT) * max(0.0, float(n @ LIGHT))
    spec = 0.22 * max(0.0, float(n @ HALF)) ** 24
    return tuple(int(min(255, ch * lum + 255 * spec)) for ch in rgb)


def draw_translucent(img, poly, col, outlined, edge, alpha):
    pad = edge + 1
    x0 = max(0, int(min(x for x, _ in poly)) - pad)
    y0 = max(0, int(min(y for _, y in poly)) - pad)
    x1 = min(img.width, int(max(x for x, _ in poly)) + pad + 1)
    y1 = min(img.height, int(max(y for _, y in poly)) + pad + 1)
    if x1 <= x0 or y1 <= y0:
        return
    patch = Image.new('RGBA', (x1 - x0, y1 - y0), (0, 0, 0, 0))
    local = [(x - x0, y - y0) for x, y in poly]
    pd = ImageDraw.Draw(patch)
    pd.polygon(local, fill=col + (255,))
    if outlined:
        dark = tuple(int(ch * 0.62) for ch in col)
        pd.line(local + [local[0]], fill=dark + (255,), width=edge, joint='curve')
    patch.putalpha(patch.getchannel('A').point(lambda v: round(v * alpha)))
    img.alpha_composite(patch, (x0, y0))


def render(mesh, frames, span, out):
    t = TILT
    ct, st = math.cos(t), math.sin(t)
    rows = math.ceil(frames / COLS)
    atlas = Image.new('RGBA', (COLS * FRAME, rows * FRAME), (0, 0, 0, 0))
    k = PX_PER_UNIT * SS
    c = FRAME * SS / 2
    big = FRAME * SS

    def to_px(p):
        return (c + p[0] * k, c - (p[1] * ct + p[2] * st) * k)

    for i in range(frames):
        bearing = i * span / frames
        phi = math.radians(90.0 - bearing)  # model +x -> heading `bearing`
        cp, sp = math.cos(phi), math.sin(phi)
        R = np.array([[cp, -sp, 0], [sp, cp, 0], [0, 0, 1]])

        shadow = Image.new('L', (big, big), 0)
        foot = np.array([[-VEHICLE_LEN / 2, -VEHICLE_W / 2 - 0.08, 0], [VEHICLE_LEN / 2, -VEHICLE_W / 2 - 0.08, 0],
                         [VEHICLE_LEN / 2, VEHICLE_W / 2 + 0.08, 0], [-VEHICLE_LEN / 2, VEHICLE_W / 2 + 0.08, 0]]) @ R.T
        ImageDraw.Draw(shadow).polygon(
            [(c + p[0] * k + 0.22 * k, c - p[1] * ct * k + 0.10 * k) for p in foot], fill=80)
        shadow = shadow.filter(ImageFilter.GaussianBlur(0.09 * k))
        img = Image.new('RGBA', (big, big), (0, 0, 0, 0))
        img.putalpha(shadow)
        d = ImageDraw.Draw(img)

        drawn = []
        for pts, n, rgb, layer, outlined, alpha in mesh.faces:
            w = pts @ R.T
            nw = R @ n
            if -nw[1] * st + nw[2] * ct <= 1e-6:      # back-face cull
                continue
            depth = (-w[:, 1] * st + w[:, 2] * ct).mean()
            drawn.append((depth, layer, w, nw, rgb, outlined, alpha))
        # Body faces far-to-near, then decals by layer (sorting decals by depth buries them).
        drawn.sort(key=lambda q: (q[1] > 0, q[1], q[0]))
        edge = max(1, round(SS * 0.9))
        for depth, layer, w, nw, rgb, outlined, alpha in drawn:
            col = shade(rgb, nw)
            poly = [to_px(p) for p in w]
            if alpha < 1:
                draw_translucent(img, poly, col, outlined, edge, alpha)
                continue
            d.polygon(poly, fill=col + (255,))
            if outlined:
                dark = tuple(int(ch * 0.62) for ch in col)
                d.line(poly + [poly[0]], fill=dark + (255,), width=edge, joint='curve')

        frame = img.resize((FRAME, FRAME), Image.LANCZOS)
        atlas.alpha_composite(frame, ((i % COLS) * FRAME, (i // COLS) * FRAME))

    atlas.save(out + '.png', optimize=True)
    meta = {
        'frames': frames, 'cols': COLS, 'rows': rows,
        'frameW': FRAME, 'frameH': FRAME,
        'degPerFrame': span / frames,
        'spanDeg': span,
        'headingOffsetDeg': 0.0,
        # Anchor at mid body height: a ground anchor makes the tilted vehicle look lifted off the track.
        'anchorX': 0.5, 'anchorY': round(0.5 - 0.5 * 0.95 * st * PX_PER_UNIT / FRAME, 4),
        'pxPerUnit': PX_PER_UNIT,
        'vehicleLength': VEHICLE_LEN,
        'vehicleGap': GAP,
    }
    with open(out + '.json', 'w') as fp:
        json.dump(meta, fp)
    print('wrote', out + '.png', atlas.size)


if __name__ == '__main__':
    out_dir = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        os.path.dirname(os.path.abspath(__file__)), '..', 'assets', 'train')
    render(loco(), 72, 360.0, os.path.join(out_dir, 'train_loco'))
    render(power_vehicle(), 36, 180.0, os.path.join(out_dir, 'train_power'))
    render(coach(), 36, 180.0, os.path.join(out_dir, 'train_coach'))
