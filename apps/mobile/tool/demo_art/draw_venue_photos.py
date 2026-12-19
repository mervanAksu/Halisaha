"""Illustrated demo "photos" of a halı saha venue (no stock photos: no licence questions).

Usage: python3 draw_venue_photos.py OUT_DIR
Writes 1200x800 PNGs: exterior, pitch_indoor, pitch_night, locker_room, shower, cafe.
"""
import math
import os
import random
import sys

import cairocffi as cairo

W, H = 1200, 800
INK = (0.055, 0.059, 0.047)
VOLT = (0.83, 1.0, 0.23)
WHITE = (0.97, 0.97, 0.95)


def rgb(hexstr):
    h = hexstr.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def new():
    s = cairo.ImageSurface(cairo.FORMAT_RGB24, W, H)
    c = cairo.Context(s)
    c.set_antialias(cairo.ANTIALIAS_BEST)
    return s, c


def vgrad(c, x, y, w, h, stops):
    g = cairo.LinearGradient(x, y, x, y + h)
    for off, col in stops:
        g.add_color_stop_rgb(off, *col)
    c.set_source(g)
    c.rectangle(x, y, w, h)
    c.fill()


def poly(c, pts, col, alpha=1.0):
    c.move_to(*pts[0])
    for p in pts[1:]:
        c.line_to(*p)
    c.close_path()
    c.set_source_rgba(*col, alpha)
    c.fill()


def rrect(c, x, y, w, h, r):
    c.new_sub_path()
    c.arc(x + w - r, y + r, r, -math.pi / 2, 0)
    c.arc(x + w - r, y + h - r, r, 0, math.pi / 2)
    c.arc(x + r, y + h - r, r, math.pi / 2, math.pi)
    c.arc(x + r, y + r, r, math.pi, 1.5 * math.pi)
    c.close_path()


def glow(c, x, y, r, col, a):
    g = cairo.RadialGradient(x, y, 0, x, y, r)
    g.add_color_stop_rgba(0, *col, a)
    g.add_color_stop_rgba(1, *col, 0)
    c.set_source(g)
    c.arc(x, y, r, 0, 2 * math.pi)
    c.fill()


class Persp:
    """Maps pitch coordinates (u across 0..1, v depth 0 near .. 1 far) onto a screen trapezoid."""

    def __init__(self, near_l, near_r, far_l, far_r):
        self.nl, self.nr, self.fl, self.fr = near_l, near_r, far_l, far_r

    def p(self, u, v):
        # Depth is foreshortened: equal steps in v get closer together far away.
        t = 1 - (1 - v) ** 1.0
        t = v / (v + (1 - v) * 2.2) if v < 1 else 1
        lx = self.nl[0] + (self.fl[0] - self.nl[0]) * t
        ly = self.nl[1] + (self.fl[1] - self.nl[1]) * t
        rx = self.nr[0] + (self.fr[0] - self.nr[0]) * t
        ry = self.nr[1] + (self.fr[1] - self.nr[1]) * t
        return (lx + (rx - lx) * u, ly + (ry - ly) * u)


def pitch(c, P, grass_a, grass_b, line_col=WHITE, stripes=12):
    for i in range(stripes):
        v0, v1 = i / stripes, (i + 1) / stripes
        poly(c, [P.p(0, v0), P.p(1, v0), P.p(1, v1), P.p(0, v1)], grass_a if i % 2 == 0 else grass_b)
    c.set_source_rgb(*line_col)

    def line(pts, width):
        c.set_line_width(width)
        c.move_to(*pts[0])
        for q in pts[1:]:
            c.line_to(*q)
        c.stroke()

    inset = 0.04
    line([P.p(inset, 0.02), P.p(1 - inset, 0.02), P.p(1 - inset, 0.98), P.p(inset, 0.98), P.p(inset, 0.02)], 4)
    line([P.p(inset, 0.5), P.p(1 - inset, 0.5)], 3.5)
    circ = [P.p(0.5 + 0.13 * math.cos(a), 0.5 + 0.1 * math.sin(a)) for a in [i * math.pi / 30 for i in range(61)]]
    line(circ, 3)
    for v0, v1 in ((0.98, 0.84), (0.02, 0.16)):
        line([P.p(0.3, v0), P.p(0.3, v1), P.p(0.7, v1), P.p(0.7, v0)], 3)


def goal(c, x, y, w, h, depth=18, post=6):
    c.set_source_rgba(1, 1, 1, 0.35)
    c.set_line_width(1.2)
    for i in range(1, 14):
        xx = x + w * i / 14
        c.move_to(xx, y)
        c.line_to(xx + (depth if xx > x + w / 2 else -depth) * 0.3, y + h)
        c.stroke()
    for j in range(1, 7):
        yy = y + h * j / 7
        c.move_to(x, yy)
        c.line_to(x + w, yy)
        c.stroke()
    c.set_source_rgb(*WHITE)
    c.rectangle(x - post / 2, y - post / 2, post, h + post / 2)
    c.rectangle(x + w - post / 2, y - post / 2, post, h + post / 2)
    c.rectangle(x - post / 2, y - post / 2, w + post, post)
    c.fill()


def save(s, out, name):
    s.write_to_png(os.path.join(out, name + '.png'))


# ------------------------------------------------------------------------------------------------
def exterior(out):
    s, c = new()
    vgrad(c, 0, 0, W, 520, [(0, rgb('#2B3A55')), (0.55, rgb('#E59A6B')), (1, rgb('#F6D2A2'))])
    glow(c, 860, 470, 260, rgb('#FFE2A8'), 0.55)
    # distant hills
    poly(c, [(0, 470), (180, 420), (360, 450), (560, 400), (760, 445), (980, 410), (1200, 440), (1200, 520), (0, 520)], rgb('#6B5A6E'), 0.7)
    # ground
    vgrad(c, 0, 500, W, 300, [(0, rgb('#4A4D46')), (1, rgb('#2E302B'))])
    # parking lines
    c.set_source_rgba(1, 1, 1, 0.55)
    c.set_line_width(4)
    for i in range(9):
        x = 90 + i * 130
        c.move_to(x, 800)
        c.line_to(x + 40 + (x - 600) * 0.08, 690)
        c.stroke()
    # building: hangar with curved roof
    bx, by, bw, bh = 180, 300, 840, 250
    c.move_to(bx, by + 60)
    c.curve_to(bx + 120, by - 70, bx + bw - 120, by - 70, bx + bw, by + 60)
    c.line_to(bx + bw, by + bh)
    c.line_to(bx, by + bh)
    c.close_path()
    c.set_source_rgb(*rgb('#3C4A43'))
    c.fill()
    # roof ribs
    c.set_source_rgba(1, 1, 1, 0.08)
    c.set_line_width(3)
    for i in range(1, 12):
        x = bx + bw * i / 12
        top = by + 60 - 130 * math.sin(math.pi * i / 12) * 0.82
        c.move_to(x, top)
        c.line_to(x, by + bh)
        c.stroke()
    # green band
    c.set_source_rgb(*rgb('#1E5A37'))
    c.rectangle(bx, by + 92, bw, 34)
    c.fill()
    # sign
    rrect(c, 430, by + 6, 340, 64, 10)
    c.set_source_rgb(*INK)
    c.fill()
    c.select_font_face('DejaVu Sans', cairo.FONT_SLANT_ITALIC, cairo.FONT_WEIGHT_BOLD)
    c.set_font_size(38)
    c.set_source_rgb(*VOLT)
    txt = 'HALI SAHA'
    xb, _, ew, _, _, _ = c.text_extents(txt)
    c.move_to(600 - ew / 2 - xb, by + 52)
    c.show_text(txt)
    # glass entrance + windows lit
    for i in range(6):
        x = bx + 40 + i * 132
        if i in (2, 3):
            continue
        vgrad(c, x, by + 150, 96, 60, [(0, rgb('#FFE7B0')), (1, rgb('#F2B66B'))])
    vgrad(c, 470, by + 140, 260, 110, [(0, rgb('#FFF1C9')), (1, rgb('#F0B060'))])
    c.set_source_rgb(*rgb('#2A2F2B'))
    for x in (470, 535, 600, 665, 730):
        c.rectangle(x - 3, by + 140, 6, 110)
    c.rectangle(470, by + 138, 260, 6)
    c.fill()
    glow(c, 600, by + 250, 220, rgb('#FFD58A'), 0.35)
    # canopy
    poly(c, [(450, by + 128), (750, by + 128), (770, by + 140), (430, by + 140)], INK)
    # trees
    for tx, ts in ((110, 1.0), (1090, 1.15), (60, 0.8)):
        c.set_source_rgb(*rgb('#3B2A1E'))
        c.rectangle(tx - 6 * ts, 470, 12 * ts, 90 * ts)
        c.fill()
        for dx, dy, r in ((0, -10, 62), (-38, 20, 46), (38, 22, 48)):
            c.set_source_rgb(*rgb('#24452F'))
            c.arc(tx + dx * ts, 450 + dy * ts, r * ts, 0, 2 * math.pi)
            c.fill()
    # street lamp
    c.set_source_rgb(*INK)
    c.rectangle(1010, 360, 8, 260)
    c.rectangle(1010, 360, 50, 7)
    c.fill()
    glow(c, 1055, 372, 70, rgb('#FFE9B5'), 0.8)
    # cars
    for cx, col in ((300, '#B8413A'), (560, '#D9D6CC'), (950, '#2F5C8A')):
        rrect(c, cx, 640, 170, 52, 16)
        c.set_source_rgb(*rgb(col))
        c.fill()
        rrect(c, cx + 34, 612, 104, 40, 14)
        c.fill()
        c.set_source_rgba(0.75, 0.85, 0.95, 0.85)
        rrect(c, cx + 44, 620, 40, 26, 6)
        c.fill()
        rrect(c, cx + 90, 620, 40, 26, 6)
        c.fill()
        c.set_source_rgb(*INK)
        for wx in (cx + 36, cx + 134):
            c.arc(wx, 694, 17, 0, 2 * math.pi)
            c.fill()
    save(s, out, 'exterior')


def pitch_indoor(out):
    s, c = new()
    vgrad(c, 0, 0, W, 330, [(0, rgb('#1C2321')), (1, rgb('#2E3A35'))])
    # roof trusses
    c.set_source_rgba(1, 1, 1, 0.12)
    c.set_line_width(5)
    for i in range(-6, 7):
        c.move_to(600 + i * 60, 210)
        c.line_to(600 + i * 190, 0)
        c.stroke()
    for y in (60, 120, 175):
        c.move_to(0, y)
        c.line_to(W, y)
        c.stroke()
    # lights
    for row, (y, n, w) in enumerate(((40, 5, 120), (110, 5, 80), (165, 5, 50))):
        for i in range(n):
            x = 600 + (i - 2) * (w * 2.1)
            rrect(c, x - w / 2, y, w, 10, 4)
            c.set_source_rgb(*WHITE)
            c.fill()
            glow(c, x, y + 5, w, (1, 1, 1), 0.25)
    # back wall with net
    vgrad(c, 0, 210, W, 130, [(0, rgb('#26403A')), (1, rgb('#1E3530'))])
    c.set_source_rgba(1, 1, 1, 0.12)
    c.set_line_width(1)
    for i in range(0, W, 18):
        c.move_to(i, 210)
        c.line_to(i, 340)
        c.stroke()
    for j in range(210, 340, 18):
        c.move_to(0, j)
        c.line_to(W, j)
        c.stroke()
    # side walls
    poly(c, [(0, 210), (250, 335), (0, 800)], rgb('#22312C'))
    poly(c, [(W, 210), (950, 335), (W, 800)], rgb('#22312C'))
    P = Persp((-260, 820), (1460, 820), (250, 335), (950, 335))
    pitch(c, P, rgb('#2F8A4C'), rgb('#287A43'), stripes=14)
    # goal at the far end
    goal(c, 540, 270, 120, 66)
    # boards
    poly(c, [(250, 335), (950, 335), (950, 345), (250, 345)], VOLT)
    # ball
    bx, by = 600, 640
    c.set_source_rgba(0, 0, 0, 0.25)
    c.save()
    c.translate(bx + 8, by + 26)
    c.scale(1, 0.3)
    c.arc(0, 0, 30, 0, 2 * math.pi)
    c.restore()
    c.fill()
    c.set_source_rgb(*WHITE)
    c.arc(bx, by, 26, 0, 2 * math.pi)
    c.fill()
    c.set_source_rgb(*INK)
    for a in range(5):
        ang = a * 2 * math.pi / 5 - math.pi / 2
        c.arc(bx + 15 * math.cos(ang), by + 15 * math.sin(ang), 6, 0, 2 * math.pi)
        c.fill()
    c.arc(bx, by, 8, 0, 2 * math.pi)
    c.fill()
    save(s, out, 'pitch_indoor')


def pitch_night(out):
    s, c = new()
    vgrad(c, 0, 0, W, 420, [(0, rgb('#0B1022')), (1, rgb('#22304F'))])
    rnd = random.Random(7)
    for _ in range(120):
        c.set_source_rgba(1, 1, 1, rnd.uniform(0.2, 0.8))
        c.arc(rnd.uniform(0, W), rnd.uniform(0, 300), rnd.uniform(0.6, 1.6), 0, 2 * math.pi)
        c.fill()
    c.set_source_rgb(*rgb('#F4F1E1'))
    c.arc(780, 190, 24, 0, 2 * math.pi)
    c.fill()
    # city silhouette
    rnd = random.Random(3)
    x = 0
    while x < W:
        w = rnd.randint(40, 110)
        h = rnd.randint(30, 120)
        c.set_source_rgb(*rgb('#141A2C'))
        c.rectangle(x, 400 - h, w, h + 20)
        c.fill()
        for wy in range(400 - h + 10, 400, 16):
            for wx in range(x + 8, x + w - 8, 14):
                if rnd.random() < 0.25:
                    c.set_source_rgba(1, 0.85, 0.5, 0.7)
                    c.rectangle(wx, wy, 5, 7)
                    c.fill()
        x += w + rnd.randint(0, 10)
    vgrad(c, 0, 400, W, 400, [(0, rgb('#1B2A22')), (1, rgb('#0F1712'))])
    P = Persp((-300, 820), (1500, 820), (230, 410), (970, 410))
    # light pool
    pitch(c, P, rgb('#2E8C4B'), rgb('#27793F'), stripes=12)
    glow(c, 600, 600, 700, rgb('#FFFBEA'), 0.18)
    # fence
    c.set_source_rgba(1, 1, 1, 0.18)
    c.set_line_width(1)
    for i in range(0, W, 16):
        c.move_to(i, 330)
        c.line_to(i, 410)
        c.stroke()
    for j in range(330, 412, 16):
        c.move_to(0, j)
        c.line_to(W, j)
        c.stroke()
    c.set_source_rgb(*rgb('#2A2F33'))
    c.set_line_width(4)
    c.move_to(0, 330)
    c.line_to(W, 330)
    c.stroke()
    goal(c, 548, 360, 104, 50, post=5)
    # floodlight poles
    for px, ph in ((110, 350), (1090, 350), (330, 170), (870, 170)):
        top = 410 - ph
        c.set_source_rgb(*rgb('#3A3F45'))
        c.rectangle(px - 5, top, 10, 410 - top + (380 if ph > 200 else 0))
        c.fill()
        c.rectangle(px - 34, top - 22, 68, 26)
        c.fill()
        for k in range(4):
            c.set_source_rgb(1, 1, 0.92)
            c.rectangle(px - 30 + k * 16, top - 18, 12, 18)
            c.fill()
        glow(c, px, top - 10, 150 if ph > 200 else 90, (1, 1, 0.9), 0.55)
    save(s, out, 'pitch_night')


def locker_room(out):
    s, c = new()
    vgrad(c, 0, 0, W, 560, [(0, rgb('#E9E6DD')), (1, rgb('#D9D4C7'))])
    # ceiling light
    rrect(c, 380, 26, 440, 18, 6)
    c.set_source_rgb(1, 1, 1)
    c.fill()
    glow(c, 600, 40, 420, (1, 1, 0.95), 0.4)
    # lockers
    lx, ly, lw, lh, n = 70, 110, 1060, 430, 10
    cw = lw / n
    for i in range(n):
        x = lx + i * cw
        col = rgb('#1E5A37') if i % 2 == 0 else rgb('#24683F')
        c.set_source_rgb(*col)
        c.rectangle(x + 2, ly, cw - 4, lh)
        c.fill()
        c.set_source_rgba(0, 0, 0, 0.18)
        c.rectangle(x + 2, ly + lh / 2 - 2, cw - 4, 4)
        c.fill()
        for half in (0, 1):
            yy = ly + half * lh / 2
            c.set_source_rgba(0, 0, 0, 0.25)
            for k in range(4):
                c.rectangle(x + 22, yy + 22 + k * 9, cw - 44, 3)
            c.fill()
            c.set_source_rgb(*rgb('#C9C3B3'))
            c.rectangle(x + cw - 24, yy + lh / 4 - 14, 6, 28)
            c.fill()
            c.set_source_rgb(*WHITE)
            rrect(c, x + cw / 2 - 16, yy + lh / 2 - 46, 32, 20, 4)
            c.fill()
            c.set_source_rgb(*INK)
            c.select_font_face('DejaVu Sans', cairo.FONT_SLANT_NORMAL, cairo.FONT_WEIGHT_BOLD)
            c.set_font_size(13)
            num = str(i * 2 + half + 1)
            exb, _, ew2, _, _, _ = c.text_extents(num)
            c.move_to(x + cw / 2 - ew2 / 2 - exb, yy + lh / 2 - 31)
            c.show_text(num)
    # floor tiles
    vgrad(c, 0, 540, W, 260, [(0, rgb('#BFB8A8')), (1, rgb('#A69F90'))])
    c.set_source_rgba(1, 1, 1, 0.35)
    c.set_line_width(2)
    for i in range(-10, 30):
        c.move_to(600 + (i - 10) * 30, 540)
        c.line_to(600 + (i - 10) * 120, 800)
        c.stroke()
    for y in (575, 625, 695, 790):
        c.move_to(0, y)
        c.line_to(W, y)
        c.stroke()
    # bench
    poly(c, [(110, 600), (1090, 600), (1150, 650), (50, 650)], rgb('#B9874F'))
    poly(c, [(50, 650), (1150, 650), (1150, 668), (50, 668)], rgb('#8E6539'))
    c.set_source_rgba(0, 0, 0, 0.15)
    c.set_line_width(2)
    for t in (0.33, 0.66):
        c.move_to(110 + (50 - 110) * t, 600 + 50 * t)
        c.line_to(1090 + 60 * t, 600 + 50 * t)
        c.stroke()
    c.set_source_rgb(*rgb('#55575B'))
    for x in (150, 600, 1050):
        c.rectangle(x - 8, 668, 16, 80)
    c.fill()
    # bag + towel + shoes
    rrect(c, 760, 548, 190, 70, 18)
    c.set_source_rgb(*INK)
    c.fill()
    c.set_source_rgb(*VOLT)
    c.rectangle(780, 575, 150, 8)
    c.fill()
    poly(c, [(250, 598), (410, 598), (430, 620), (230, 620)], WHITE)
    poly(c, [(230, 620), (430, 620), (425, 660), (236, 660)], rgb('#E8E6DE'))
    for sx in (520, 585):
        c.set_source_rgb(*INK)
        rrect(c, sx, 715, 58, 24, 10)
        c.fill()
        c.set_source_rgb(*VOLT)
        c.rectangle(sx + 6, 734, 46, 5)
        c.fill()
    save(s, out, 'locker_room')


def shower(out):
    s, c = new()
    vgrad(c, 0, 0, W, H, [(0, rgb('#EEF3F2')), (1, rgb('#D5DFDD'))])
    # tiles
    c.set_source_rgba(0.6, 0.7, 0.7, 0.35)
    c.set_line_width(2)
    for x in range(0, W, 60):
        c.move_to(x, 0)
        c.line_to(x, 600)
        c.stroke()
    for y in range(0, 600, 60):
        c.move_to(0, y)
        c.line_to(W, y)
        c.stroke()
    c.set_source_rgb(*rgb('#1E5A37'))
    c.rectangle(0, 300, W, 24)
    c.fill()
    # floor
    vgrad(c, 0, 600, W, 200, [(0, rgb('#9DAAA7')), (1, rgb('#83908D'))])
    c.set_source_rgb(*rgb('#6F7A77'))
    for x in (240, 600, 960):
        c.arc(x, 700, 16, 0, 2 * math.pi)
        c.fill()
    # partitions
    for x in (420, 780):
        poly(c, [(x - 10, 140), (x + 10, 140), (x + 40, 640), (x + 20, 640)], rgb('#F7F7F4'))
        poly(c, [(x + 10, 140), (x + 22, 140), (x + 52, 640), (x + 40, 640)], rgb('#C7CFCD'))
    # showers
    rnd = random.Random(11)
    for x in (240, 600, 960):
        c.set_source_rgb(*rgb('#8C9693'))
        c.rectangle(x - 5, 60, 10, 120)
        c.rectangle(x - 5, 60, 70, 10)
        c.fill()
        c.save()
        c.translate(x + 60, 80)
        c.set_source_rgb(*rgb('#9EA8A5'))
        c.arc(0, 0, 26, 0, math.pi)
        c.fill()
        c.restore()
        for _ in range(60):
            dx = rnd.uniform(-24, 24)
            dy = rnd.uniform(0, 420)
            c.set_source_rgba(0.45, 0.65, 0.85, 0.35)
            c.set_line_width(2)
            c.move_to(x + 60 + dx * (1 + dy / 300), 110 + dy)
            c.line_to(x + 60 + dx * (1 + (dy + 18) / 300), 128 + dy)
            c.stroke()
        c.set_source_rgb(*rgb('#8C9693'))
        c.arc(x, 360, 16, 0, 2 * math.pi)
        c.fill()
        c.set_source_rgb(*WHITE)
        c.rectangle(x - 3, 352, 6, 16)
        c.fill()
    # towel hooks
    for x in (110, 1090):
        c.set_source_rgb(*rgb('#8C9693'))
        c.rectangle(x - 4, 200, 8, 26)
        c.fill()
        poly(c, [(x - 40, 226), (x + 40, 226), (x + 46, 420), (x - 46, 420)], WHITE)
        c.set_source_rgb(*VOLT)
        c.rectangle(x - 44, 380, 88, 10)
        c.fill()
    save(s, out, 'shower')


def cafe(out):
    s, c = new()
    vgrad(c, 0, 0, W, 540, [(0, rgb('#3A2C22')), (1, rgb('#4E3B2C'))])
    # pendant lights
    for x in (240, 600, 960):
        c.set_source_rgb(*INK)
        c.rectangle(x - 1, 0, 2, 90)
        c.fill()
        poly(c, [(x - 40, 120), (x + 40, 120), (x + 20, 90), (x - 20, 90)], INK)
        glow(c, x, 125, 220, rgb('#FFD38A'), 0.45)
    # TV with match
    rrect(c, 420, 150, 360, 210, 10)
    c.set_source_rgb(*INK)
    c.fill()
    c.save()
    c.rectangle(432, 162, 336, 186)
    c.clip()
    vgrad(c, 432, 162, 336, 186, [(0, rgb('#2F8A4C')), (1, rgb('#256F3D'))])
    c.set_source_rgba(1, 1, 1, 0.8)
    c.set_line_width(2)
    c.move_to(600, 162)
    c.line_to(600, 348)
    c.stroke()
    c.arc(600, 255, 34, 0, 2 * math.pi)
    c.stroke()
    c.restore()
    # menu board (no words: chalk lines)
    rrect(c, 90, 150, 250, 300, 8)
    c.set_source_rgb(*rgb('#1F2420'))
    c.fill()
    c.set_source_rgba(1, 1, 1, 0.75)
    c.set_line_width(3)
    for k in range(7):
        y = 195 + k * 36
        c.move_to(118, y)
        c.line_to(118 + 110 + (k * 37) % 50, y)
        c.stroke()
        c.move_to(280, y)
        c.line_to(310, y)
        c.stroke()
    # counter
    vgrad(c, 0, 470, W, 330, [(0, rgb('#2A2018')), (1, rgb('#1E1712'))])
    poly(c, [(560, 440), (1200, 440), (1200, 640), (560, 640)], rgb('#8A5A34'))
    poly(c, [(540, 420), (1200, 420), (1200, 445), (540, 445)], rgb('#C28E5C'))
    c.set_source_rgba(0, 0, 0, 0.2)
    for x in range(600, 1200, 70):
        c.rectangle(x, 460, 4, 180)
    c.fill()
    # samovar-style tea urn
    c.set_source_rgb(*rgb('#B9BDBE'))
    rrect(c, 1030, 300, 90, 120, 26)
    c.fill()
    c.set_source_rgb(*rgb('#8D9193'))
    c.rectangle(1040, 280, 70, 22)
    c.fill()
    # tea glasses (tulip shape) with saucers
    for gx in (700, 790, 880):
        c.set_source_rgb(*rgb('#E9E3D6'))
        c.save()
        c.translate(gx, 418)
        c.scale(1, 0.28)
        c.arc(0, 0, 30, 0, 2 * math.pi)
        c.restore()
        c.fill()
        c.move_to(gx - 14, 360)
        c.curve_to(gx - 22, 380, gx - 8, 392, gx - 11, 412)
        c.line_to(gx + 11, 412)
        c.curve_to(gx + 8, 392, gx + 22, 380, gx + 14, 360)
        c.close_path()
        c.set_source_rgba(0.95, 0.95, 0.95, 0.35)
        c.fill_preserve()
        c.set_source_rgba(0.7, 0.2, 0.05, 0.85)
        c.fill()
    # stools
    for sx in (640, 820, 1000):
        c.set_source_rgb(*rgb('#55575B'))
        c.rectangle(sx - 5, 560, 10, 170)
        c.rectangle(sx - 40, 726, 80, 8)
        c.fill()
        rrect(c, sx - 48, 540, 96, 26, 12)
        c.set_source_rgb(*rgb('#1E5A37'))
        c.fill()
    # table in front left
    c.set_source_rgb(*rgb('#C28E5C'))
    c.save()
    c.translate(260, 610)
    c.scale(1, 0.35)
    c.arc(0, 0, 150, 0, 2 * math.pi)
    c.restore()
    c.fill()
    c.set_source_rgb(*rgb('#55575B'))
    c.rectangle(252, 630, 16, 140)
    c.fill()
    for gx in (220, 300):
        c.move_to(gx - 10, 570)
        c.curve_to(gx - 16, 584, gx - 6, 592, gx - 8, 604)
        c.line_to(gx + 8, 604)
        c.curve_to(gx + 6, 592, gx + 16, 584, gx + 10, 570)
        c.close_path()
        c.set_source_rgba(0.7, 0.2, 0.05, 0.85)
        c.fill()
    save(s, out, 'cafe')


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for fn in (exterior, pitch_indoor, pitch_night, locker_room, shower, cafe):
        fn(out)
    print('done')
