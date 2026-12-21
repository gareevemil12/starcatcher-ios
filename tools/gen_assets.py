#!/usr/bin/env python3
"""Рисует иконку приложения (1024x1024) и короткие звуки без внешних библиотек."""
import math, os, random, struct, wave, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ICON = os.path.join(ROOT, "StarCatcher", "Assets.xcassets", "AppIcon.appiconset", "icon-1024.png")
RES = os.path.join(ROOT, "Resources")

SIZE = 1024


def lerp(a, b, t):
    return a + (b - a) * t


def lerp_rgb(c1, c2, t):
    return tuple(int(round(lerp(c1[i], c2[i], t))) for i in range(3))


def clip(v):
    return 0 if v < 0 else (255 if v > 255 else int(v))


def star_points(cx, cy, R, r, n=5, rot=-math.pi / 2):
    pts = []
    for i in range(n * 2):
        rad = R if i % 2 == 0 else r
        a = rot + i * math.pi / n
        pts.append((cx + rad * math.cos(a), cy + rad * math.sin(a)))
    return pts


def scanline_polygon(pts, w, h):
    """Возвращает список (y, x0, x1) заливки многоугольника по строкам."""
    spans = []
    ys = [p[1] for p in pts]
    y_min = max(0, int(math.ceil(min(ys))))
    y_max = min(h - 1, int(math.floor(max(ys))))
    n = len(pts)
    for y in range(y_min, y_max + 1):
        yc = y + 0.5
        xs = []
        for i in range(n):
            x1, y1 = pts[i]
            x2, y2 = pts[(i + 1) % n]
            if (y1 <= yc < y2) or (y2 <= yc < y1):
                t = (yc - y1) / (y2 - y1)
                xs.append(x1 + t * (x2 - x1))
        xs.sort()
        for i in range(0, len(xs) - 1, 2):
            x0 = max(0, int(math.ceil(xs[i] - 0.5)))
            x1 = min(w - 1, int(math.floor(xs[i + 1] - 0.5)))
            if x1 >= x0:
                spans.append((y, x0, x1))
    return spans


def blend(buf, idx, rgb, alpha):
    if alpha <= 0:
        return
    if alpha >= 1:
        buf[idx] = clip(rgb[0]); buf[idx + 1] = clip(rgb[1]); buf[idx + 2] = clip(rgb[2]); buf[idx + 3] = 255
        return
    for k in range(3):
        buf[idx + k] = clip(rgb[k] * alpha + buf[idx + k] * (1 - alpha))


def make_icon():
    W = H = SIZE
    buf = bytearray(W * H * 4)
    top = (14, 11, 46)
    mid = (47, 18, 92)
    bot = (118, 34, 120)

    # фон — вертикальный градиент в три цвета
    for y in range(H):
        t = y / (H - 1)
        if t < 0.55:
            c = lerp_rgb(top, mid, t / 0.55)
        else:
            c = lerp_rgb(mid, bot, (t - 0.55) / 0.45)
        row = y * W * 4
        for x in range(W):
            i = row + x * 4
            buf[i] = c[0]; buf[i + 1] = c[1]; buf[i + 2] = c[2]; buf[i + 3] = 255

    rng = random.Random(7)
    # маленькие звёздочки на фоне
    for _ in range(95):
        cx = rng.randint(0, W); cy = rng.randint(0, H)
        r = rng.choice([2, 2, 3, 4, 5, 6])
        a = rng.uniform(0.35, 0.95)
        col = (255, 255, 255) if rng.random() < 0.7 else (255, 232, 150)
        for y in range(max(0, cy - r), min(H, cy + r + 1)):
            for x in range(max(0, cx - r), min(W, cx + r + 1)):
                d = math.hypot(x - cx, y - cy)
                if d <= r:
                    al = a * (1 - d / (r + 0.2))
                    blend(buf, (y * W + x) * 4, col, al)

    cx, cy = 512, 520
    R, r = 345, 160

    # мягкое свечение вокруг звезды
    for scale, alpha in ((1.42, 0.055), (1.30, 0.07), (1.18, 0.09), (1.08, 0.12)):
        pts = star_points(cx, cy, R * scale, r * scale)
        for (y, x0, x1) in scanline_polygon(pts, W, H):
            base = (y * W) * 4
            for x in range(x0, x1 + 1):
                blend(buf, base + x * 4, (255, 205, 70), alpha)

    # сама звезда с градиентом (сверху светло-жёлтая, снизу оранжевая)
    gold_top = (255, 243, 150)
    gold_bot = (255, 168, 26)
    pts = star_points(cx, cy, R, r)
    for (y, x0, x1) in scanline_polygon(pts, W, H):
        t = (y - (cy - R)) / (2 * R)
        t = max(0.0, min(1.0, t))
        c = lerp_rgb(gold_top, gold_bot, t)
        base = (y * W) * 4
        for x in range(x0, x1 + 1):
            i = base + x * 4
            buf[i] = c[0]; buf[i + 1] = c[1]; buf[i + 2] = c[2]; buf[i + 3] = 255

    # блик-звёздочка внутри (чуть светлее)
    inner = star_points(cx - 14, cy - 16, R * 0.72, r * 0.68)
    for (y, x0, x1) in scanline_polygon(inner, W, H):
        base = (y * W) * 4
        for x in range(x0, x1 + 1):
            blend(buf, base + x * 4, (255, 250, 200), 0.22)

    # щёчки
    for chx, chy in ((cx - 128, cy + 62), (cx + 128, cy + 62)):
        rr = 30
        for y in range(chy - rr, chy + rr + 1):
            for x in range(chx - rr, chx + rr + 1):
                d = math.hypot(x - chx, y - chy)
                if d <= rr:
                    blend(buf, (y * W + x) * 4, (255, 120, 120), 0.42 * (1 - d / (rr + 1)))

    # глаза
    eye_col = (78, 46, 10)
    for ex, ey in ((cx - 92, cy - 22), (cx + 92, cy - 22)):
        rr = 34
        for y in range(ey - rr, ey + rr + 1):
            for x in range(ex - rr, ex + rr + 1):
                d = math.hypot(x - ex, y - ey)
                if d <= rr:
                    blend(buf, (y * W + x) * 4, eye_col, 1)
        # блик в глазу
        hx, hy, hr = ex - 10, ey - 11, 11
        for y in range(hy - hr, hy + hr + 1):
            for x in range(hx - hr, hx + hr + 1):
                d = math.hypot(x - hx, y - hy)
                if d <= hr:
                    blend(buf, (y * W + x) * 4, (255, 255, 255), 0.95 * (1 - d / (hr + 0.5)) + 0.05)

    # улыбка
    scx, scy, sr, sw = cx, cy + 36, 108, 15
    for y in range(scy, scy + sr + sw + 2):
        for x in range(scx - sr - sw - 2, scx + sr + sw + 3):
            dx, dy = x - scx, y - scy
            if dy < 0:
                continue
            ang = math.atan2(dy, dx)
            if not (math.radians(28) <= ang <= math.radians(152)):
                continue
            d = math.hypot(dx, dy)
            if abs(d - sr) <= sw:
                blend(buf, (y * W + x) * 4, eye_col, 1)

    # PNG
    os.makedirs(os.path.dirname(ICON), exist_ok=True)
    raw = bytearray()
    for y in range(H):
        raw.append(0)
        raw.extend(buf[y * W * 4:(y + 1) * W * 4])

    def chunk(tag, data):
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xffffffff)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    png += chunk(b"IEND", b"")
    with open(ICON, "wb") as f:
        f.write(png)
    print("иконка:", ICON, len(png), "байт")


def write_wav(path, samples, rate=44100):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        frames = bytearray()
        for s in samples:
            v = int(max(-1.0, min(1.0, s)) * 32767)
            frames.extend(struct.pack("<h", v))
        w.writeframes(bytes(frames))


def tone(freq_start, freq_end, dur, rate=44100, vol=0.55):
    n = int(dur * rate)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / n
        f = lerp(freq_start, freq_end, t)
        phase += 2 * math.pi * f / rate
        env = min(1.0, i / (rate * 0.005)) * (1 - t) ** 1.7
        out.append(math.sin(phase) * env * vol)
    return out


def mix(parts):
    n = max(off + len(p) for off, p in parts)
    out = [0.0] * n
    for off, p in parts:
        for i, s in enumerate(p):
            if off + i < n:
                out[off + i] += s
    return out


def make_sounds():
    rate = 44100
    # «поп» — короткий восходящий звук
    pop = tone(660, 1100, 0.11, rate, 0.5)
    write_wav(os.path.join(RES, "pop.wav"), pop, rate)
    # золотая звёздочка — весёлое арпеджио из трёх нот
    a = tone(880, 880, 0.13, rate, 0.42)
    b = tone(1175, 1175, 0.13, rate, 0.42)
    c = tone(1568, 1568, 0.2, rate, 0.42)
    gold = mix([(0, [s * 0.6 for s in a]), (int(0.09 * rate), b), (int(0.18 * rate), c)])
    write_wav(os.path.join(RES, "gold.wav"), gold, rate)
    print("звуки готовы")


if __name__ == "__main__":
    make_icon()
    make_sounds()
