#!/usr/bin/env python3
"""Generates the original clock artwork and the App/Assets.xcassets tree (stdlib only).

Writes layered tvOS brand assets:
  AppIcon.brandassets/App Icon.imagestack        400x240 @1x and 800x480 @2x
  AppIcon.brandassets/App Icon - App Store.imagestack  1280x768 @1x
  AppIcon.brandassets/Top Shelf Image.imageset   1920x720 @1x
  AppIcon.brandassets/Top Shelf Image Wide.imageset 2320x720 @1x

Usage: make_app_artwork.py <path/to/App/Assets.xcassets>
Run once and commit the output. The build does not regenerate artwork.
"""
import json
import math
import os
import struct
import sys
import zlib

INFO = {"author": "xcode", "version": 1}


def png_bytes(width, height, rgba):
    """rgba: bytes of length width*height*4."""
    raw = bytearray()
    stride = width * 4
    for y in range(height):
        raw.append(0)  # filter type: none
        raw += rgba[y * stride:(y + 1) * stride]

    def chunk(tag, data):
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)  # 8-bit RGBA
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b"")


def seg_dist(px, py, ax, ay, bx, by):
    vx, vy = bx - ax, by - ay
    wx, wy = px - ax, py - ay
    L = vx * vx + vy * vy
    t = 0.0 if L == 0 else max(0.0, min(1.0, (wx * vx + wy * vy) / L))
    dx, dy = px - (ax + t * vx), py - (ay + t * vy)
    return math.hypot(dx, dy)


def coverage(d, half, soft=1.0):
    """Anti-aliased coverage for a stroke of half-width `half`."""
    return max(0.0, min(1.0, (half - d) / soft + 0.5))


def blend(dst, src_rgb, alpha):
    """Source-over blend of one pixel. dst is a list [r,g,b,a] of 0..255 values."""
    a = alpha
    if a <= 0:
        return
    da = dst[3] / 255.0
    oa = a + da * (1 - a)
    if oa <= 0:
        return
    for i in range(3):
        dst[i] = (src_rgb[i] * a + dst[i] * da * (1 - a)) / oa
    dst[3] = oa * 255.0


def render(width, height, layer, scale=1.0):
    out = bytearray(width * height * 4)
    cx, cy = width / 2.0, height / 2.0
    R = min(width, height) * 0.36 * scale
    stroke = min(width, height) * 0.035 * scale
    tick_len = R * 0.14
    hour_len = R * 0.55
    min_len = R * 0.82
    for y in range(height):
        for x in range(width):
            px, py = x + 0.5, y + 0.5
            p = [0.0, 0.0, 0.0, 0.0]
            if layer == "back":
                t = y / max(1, height - 1)
                p = [22 + (6 - 22) * t, 34 + (10 - 34) * t, 74 + (26 - 74) * t, 255.0]
            elif layer == "middle":
                d = math.hypot(px - cx, py - cy)
                ring = coverage(abs(d - R * 1.35), stroke * 0.6)
                blend(p, (120, 170, 255), ring * 0.35)
            elif layer == "front":
                d = math.hypot(px - cx, py - cy)
                face = coverage(abs(d - R), stroke)
                blend(p, (255, 255, 255), face)
                for k in range(12):
                    ang = k * math.pi / 6
                    x1 = cx + math.sin(ang) * (R - stroke * 2)
                    y1 = cy - math.cos(ang) * (R - stroke * 2)
                    x2 = cx + math.sin(ang) * (R - stroke * 2 - tick_len)
                    y2 = cy - math.cos(ang) * (R - stroke * 2 - tick_len)
                    blend(p, (255, 255, 255), coverage(seg_dist(px, py, x1, y1, x2, y2), stroke * 0.45))
                # hands at 10:10
                hx = cx + math.sin(math.radians(300)) * hour_len
                hy = cy - math.cos(math.radians(300)) * hour_len
                mx = cx + math.sin(math.radians(60)) * min_len
                my = cy - math.cos(math.radians(60)) * min_len
                blend(p, (255, 255, 255), coverage(seg_dist(px, py, cx, cy, hx, hy), stroke * 0.7))
                blend(p, (255, 150, 60), coverage(seg_dist(px, py, cx, cy, mx, my), stroke * 0.45))
                blend(p, (255, 150, 60), coverage(d, stroke * 0.9))
            i = (y * width + x) * 4
            out[i:i + 4] = bytes(int(max(0, min(255, round(c)))) for c in p)
    return bytes(out)


def top_shelf(width, height):
    out = bytearray(width * height * 4)
    for y in range(height):
        t = y / max(1, height - 1)
        r, g, b = 22 + (6 - 22) * t, 34 + (10 - 34) * t, 74 + (26 - 74) * t
        for x in range(width):
            i = (y * width + x) * 4
            out[i:i + 4] = bytes((int(r), int(g), int(b), 255))
    return bytes(out)


def flat_icon(width, height, scale=1.0):
    """Back, middle and front layers composited into one RGBA image (fallback icon)."""
    dst = [0.0] * (width * height * 4)
    for kind in ("back", "middle", "front"):
        src = render(width, height, kind, scale)
        for i in range(0, len(src), 4):
            sa = src[i + 3] / 255.0
            if sa <= 0:
                continue
            da = dst[i + 3] / 255.0
            oa = sa + da * (1 - sa)
            if oa <= 0:
                continue
            for c in range(3):
                dst[i + c] = (src[i + c] * sa + dst[i + c] * da * (1 - sa)) / oa
            dst[i + 3] = oa * 255.0
    return bytes(int(max(0, min(255, round(v)))) for v in dst)


def square_icon(size):
    """True square package icon: gradient fills the whole square, clock centred with a margin."""
    return png_bytes(size, size, flat_icon(size, size, scale=0.78))


def write_square_icons(repo_icon, docs_dir):
    data = png_bytes(512, 512, flat_icon(512, 512, scale=0.78))
    write(repo_icon, data)
    write(os.path.join(docs_dir, "CydiaIcon.png"), data)
    write(os.path.join(docs_dir, "RepoIcon.png"), data)
    print(f"square icons: {repo_icon}, {docs_dir}/CydiaIcon.png, {docs_dir}/RepoIcon.png")


def write(path, data):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "wb") as f:
        f.write(data)


def write_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(obj, f, indent=2)
        f.write("\n")


def imagestack(root, name, sizes):
    """sizes: list of (scale, w, h). One imageset per layer with those scales."""
    stack = os.path.join(root, name + ".imagestack")
    layers = [("Front", "front"), ("Middle", "middle"), ("Back", "back")]
    write_json(os.path.join(stack, "Contents.json"), {
        "layers": [{"filename": lname + ".imagestacklayer"} for lname, _ in layers], "info": INFO})
    for lname, kind in layers:
        layer_dir = os.path.join(stack, lname + ".imagestacklayer")
        write_json(os.path.join(layer_dir, "Contents.json"), {"info": INFO})
        imageset = os.path.join(layer_dir, "Content.imageset")
        images = []
        for scale, w, h in sizes:
            fname = "%s-%dx%d@%dx.png" % (kind, w, h, scale)
            write(os.path.join(imageset, fname), png_bytes(w, h, render(w, h, kind)))
            images.append({"filename": fname, "idiom": "tv", "scale": "%dx" % scale})
        write_json(os.path.join(imageset, "Contents.json"), {"images": images, "info": INFO})
        print("  wrote layer", lname, [s for s in sizes])


def imageset(root, name, sizes):
    d = os.path.join(root, name + ".imageset")
    images = []
    for scale, w, h in sizes:
        fname = "top-%dx%d@%dx.png" % (w, h, scale)
        write(os.path.join(d, fname), png_bytes(w, h, top_shelf(w, h)))
        images.append({"filename": fname, "idiom": "tv", "scale": "%dx" % scale})
    write_json(os.path.join(d, "Contents.json"), {"images": images, "info": INFO})


def main():
    if len(sys.argv) == 4 and sys.argv[1] == "--square-icons":
        write_square_icons(sys.argv[2], sys.argv[3])
        return 0
    if len(sys.argv) != 2:
        print(__doc__, file=sys.stderr)
        return 2
    assets = sys.argv[1]
    brand = os.path.join(assets, "AppIcon.brandassets")
    write_json(os.path.join(assets, "Contents.json"), {"info": INFO})
    write_json(os.path.join(brand, "Contents.json"), {
        "assets": [
            {"filename": "App Icon - App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"},
            {"filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"},
            {"filename": "Top Shelf Image.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"},
            {"filename": "Top Shelf Image Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"},
        ],
        "info": INFO})
    print("small icon")
    imagestack(brand, "App Icon", [(1, 400, 240), (2, 800, 480)])
    print("large icon")
    imagestack(brand, "App Icon - App Store", [(1, 1280, 768)])
    print("top shelf")
    imageset(brand, "Top Shelf Image", [(1, 1920, 720)])
    imageset(brand, "Top Shelf Image Wide", [(1, 2320, 720)])
    # Flat fallback icons for builds where actool cannot compile for appletvos (no tvOS
    # simulator runtime on the build Mac). Used only when Assets.car is unavailable.
    fallback = os.path.join(os.path.dirname(os.path.abspath(assets)), "Fallback")
    print("flat fallback icons")
    write(os.path.join(fallback, "AppIcon.png"), png_bytes(400, 240, flat_icon(400, 240)))
    write(os.path.join(fallback, "AppIcon@2x.png"), png_bytes(800, 480, flat_icon(800, 480)))
    print("done:", assets)
    return 0


if __name__ == "__main__":
    sys.exit(main())
