#!/usr/bin/env python3
"""Render OpenROAD 6_final.gds (or 6_final.def) layouts to crisp PNG/SVG die maps using stdlib + PIL."""
import math
import struct
import sys
from collections import defaultdict
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

# GDSII record types
BGNSTR = 0x0502
ENDSTR = 0x0700
STRNAME = 0x0606
BOUNDARY = 0x0800
PATH = 0x0900
SREF = 0x0A00
AREF = 0x0B00
ENDEL = 0x1100
LAYER = 0x0D02
XY = 0x1003
SNAME = 0x1206
STRANS = 0x1A01
ANGLE = 0x1C05
UNITS = 0x0305
COLROW = 0x1302


def ieee_from_gds_real8(b: bytes) -> float:
    if b == b"\x00" * 8:
        return 0.0
    sign = -1.0 if (b[0] & 0x80) else 1.0
    exp = (b[0] & 0x7F) - 64
    mant = int.from_bytes(b[1:], "big") / float(1 << 56)
    return sign * mant * (16.0 ** exp)


def parse_gds(path: Path):
    data = path.read_bytes()
    pos = 0
    n = len(data)
    dbu_in_um = 1e-3  # default 1 nm = 0.001 um
    structs = {}
    cur_name = None
    cur_elems = None
    elem = None

    while pos + 4 <= n:
        rec_len, rec_type = struct.unpack(">HH", data[pos:pos + 4])
        if rec_len < 4:
            break
        payload = data[pos + 4:pos + rec_len]
        pos += rec_len

        if rec_type == UNITS and len(payload) == 16:
            user_unit = ieee_from_gds_real8(payload[:8])
            meters_per_dbu = ieee_from_gds_real8(payload[8:16])
            if meters_per_dbu > 0:
                dbu_in_um = meters_per_dbu * 1e6
        elif rec_type == BGNSTR:
            cur_name = None
            cur_elems = []
        elif rec_type == STRNAME:
            cur_name = payload.rstrip(b"\x00").decode("ascii", errors="replace")
        elif rec_type == ENDSTR:
            if cur_name is not None:
                structs[cur_name] = cur_elems
            cur_name = None
            cur_elems = None
        elif rec_type in (BOUNDARY, PATH, SREF, AREF):
            elem = {"type": rec_type, "layer": 0, "xy": [], "sname": None, "strans": 0, "angle": 0.0, "colrow": (1, 1)}
        elif rec_type == ENDEL:
            if elem is not None and cur_elems is not None:
                cur_elems.append(elem)
            elem = None
        elif elem is not None:
            if rec_type == LAYER and len(payload) >= 2:
                elem["layer"] = struct.unpack(">h", payload[:2])[0]
            elif rec_type == SNAME:
                elem["sname"] = payload.rstrip(b"\x00").decode("ascii", errors="replace")
            elif rec_type == STRANS and len(payload) >= 2:
                elem["strans"] = struct.unpack(">H", payload[:2])[0]
            elif rec_type == ANGLE and len(payload) == 8:
                elem["angle"] = ieee_from_gds_real8(payload)
            elif rec_type == COLROW and len(payload) >= 4:
                elem["colrow"] = struct.unpack(">hh", payload[:4])
            elif rec_type == XY:
                cnt = len(payload) // 8
                pts = struct.unpack(f">{cnt * 2}i", payload[:cnt * 8])
                elem["xy"] = [(pts[i], pts[i + 1]) for i in range(0, len(pts), 2)]

    return structs, dbu_in_um


def transform_pt(x, y, tx, ty, mirror_x, angle_deg):
    if mirror_x:
        y = -y
    if angle_deg:
        rad = math.radians(angle_deg)
        c, s = math.cos(rad), math.sin(rad)
        nx = x * c - y * s
        ny = x * s + y * c
        x, y = nx, ny
    return x + tx, y + ty


def flatten_boxes(structs, top_name, max_boxes=500000):
    """Collect axis-aligned bounding boxes (layer, x0, y0, x1, y1) recursively."""
    boxes = []
    layer_counts = defaultdict(int)

    def walk(name, tx, ty, mx, ang, depth):
        if depth > 10 or len(boxes) >= max_boxes:
            return
        for el in structs.get(name, []):
            if len(boxes) >= max_boxes:
                return
            t = el["type"]
            if t in (BOUNDARY, PATH) and el["xy"]:
                pts = [transform_pt(px, py, tx, ty, mx, ang) for px, py in el["xy"]]
                xs = [p[0] for p in pts]
                ys = [p[1] for p in pts]
                lay = el["layer"]
                boxes.append((lay, min(xs), min(ys), max(xs), max(ys)))
                layer_counts[lay] += 1
            elif t == SREF and el["sname"] and el["xy"]:
                rx, ry = el["xy"][0]
                ntx, nty = transform_pt(rx, ry, tx, ty, mx, ang)
                nmx = bool(el["strans"] & 0x8000)
                nang = el["angle"]
                if mx:
                    nang = -nang
                walk(el["sname"], ntx, nty, mx ^ nmx, (ang + nang) % 360.0, depth + 1)

    walk(top_name, 0.0, 0.0, False, 0.0, 0)
    return boxes, layer_counts


PALETTE = [
    (34, 211, 238, 120),   # cyan
    (52, 211, 153, 130),   # emerald
    (251, 191, 36, 145),   # amber
    (244, 114, 182, 150),  # pink
    (167, 139, 250, 150),  # violet
    (248, 113, 113, 160),  # coral
    (96, 165, 250, 145),   # blue
    (163, 230, 53, 135),   # lime
    (251, 146, 60, 160),   # orange
    (45, 212, 191, 145),   # teal
]


def render(gds_path: Path, out_png: Path, title: str, subtitle: str):
    structs, dbu_um = parse_gds(gds_path)
    if not structs:
        raise RuntimeError(f"No structures parsed in {gds_path}")

    # Pick top cell (not referenced by any other cell)
    referenced = set()
    for elems in structs.values():
        for el in elems:
            if el["sname"]:
                referenced.add(el["sname"])
    roots = [k for k in structs if k not in referenced]
    top_name = roots[0] if roots else list(structs.keys())[-1]

    boxes, layer_counts = flatten_boxes(structs, top_name)
    if not boxes:
        raise RuntimeError(f"No geometry found in top cell {top_name}")

    min_x = min(b[1] for b in boxes)
    min_y = min(b[2] for b in boxes)
    max_x = max(b[3] for b in boxes)
    max_y = max(b[4] for b in boxes)
    w_dbu = max(max_x - min_x, 1.0)
    h_dbu = max(max_y - min_y, 1.0)
    w_um = w_dbu * dbu_um
    h_um = h_dbu * dbu_um

    W, H = 1400, 1580
    PAD = 70
    TOP_H = 145
    BOT_H = 90
    plot_w = W - 2 * PAD
    plot_h = H - TOP_H - BOT_H - PAD
    scale = min(plot_w / w_dbu, plot_h / h_dbu)
    ox = PAD + (plot_w - w_dbu * scale) / 2.0
    oy = TOP_H + (plot_h - h_dbu * scale) / 2.0

    img = Image.new("RGBA", (W, H), (8, 12, 22, 255))

    # Sort layers: denser lower layers first, sparse upper routing layers on top
    sorted_layers = [lay for lay, _ in sorted(layer_counts.items(), key=lambda kv: (-kv[1], kv[0]))]
    color_map = {lay: PALETTE[idx % len(PALETTE)] for idx, lay in enumerate(sorted_layers)}

    by_layer = defaultdict(list)
    for b in boxes:
        by_layer[b[0]].append(b)

    # Composite each layer with true alpha blending; skip full-die opaque prBoundary/well blankets
    for lay in sorted_layers:
        layer_img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ldraw = ImageDraw.Draw(layer_img)
        col = color_map[lay]
        drew_any = False
        for _, x0, y0, x1, y1 in by_layer[lay]:
            bw = x1 - x0
            bh = y1 - y0
            if bw >= 0.90 * w_dbu and bh >= 0.90 * h_dbu:
                # Draw die boundary / full-chip well as subtle wireframe only
                px0 = ox + (x0 - min_x) * scale
                px1 = ox + (x1 - min_x) * scale
                py0 = oy + (max_y - y1) * scale
                py1 = oy + (max_y - y0) * scale
                ldraw.rectangle([px0, py0, px1, py1], outline=(col[0], col[1], col[2], 90), width=1)
                drew_any = True
                continue
            px0 = ox + (x0 - min_x) * scale
            px1 = ox + (x1 - min_x) * scale
            py0 = oy + (max_y - y1) * scale
            py1 = oy + (max_y - y0) * scale
            if px1 - px0 < 1.0:
                px1 = px0 + 1.0
            if py1 - py0 < 1.0:
                py1 = py0 + 1.0
            ldraw.rectangle([px0, py0, px1, py1], fill=col)
            drew_any = True
        if drew_any:
            img = Image.alpha_composite(img, layer_img)

    img = img.convert("RGB")
    draw = ImageDraw.Draw(img)

    # Die frame
    draw.rectangle(
        [ox - 2, oy - 2, ox + w_dbu * scale + 2, oy + h_dbu * scale + 2],
        outline=(148, 163, 184),
        width=2,
    )

    try:
        font_title = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 30)
        font_sub = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 19)
        font_sm = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf", 17)
    except Exception:
        font_title = font_sub = font_sm = ImageFont.load_default()

    draw.text((PAD, 24), title, fill=(241, 245, 249), font=font_title)
    draw.text((PAD, 66), subtitle, fill=(148, 163, 184), font=font_sub)
    draw.text(
        (PAD, 96),
        f"Top cell: {top_name}  |  Die bbox: {w_um:.2f} x {h_um:.2f} um  |  {len(boxes):,} shapes across {len(sorted_layers)} GDS layers",
        fill=(100, 116, 139),
        font=font_sm,
    )

    # Scale bar
    bar_um = 5.0 if w_um >= 12 else (2.0 if w_um >= 5 else 1.0)
    bar_px = (bar_um / dbu_um) * scale
    bx0 = PAD
    by0 = H - 55
    draw.line([(bx0, by0), (bx0 + bar_px, by0)], fill=(248, 250, 252), width=4)
    draw.line([(bx0, by0 - 8), (bx0, by0 + 8)], fill=(248, 250, 252), width=3)
    draw.line([(bx0 + bar_px, by0 - 8), (bx0 + bar_px, by0 + 8)], fill=(248, 250, 252), width=3)
    draw.text((bx0 + bar_px + 14, by0 - 11), f"{bar_um:.1f} um  |  Radhika Chain / Hello OS v2 (BSL 1.1)", fill=(203, 213, 225), font=font_sm)

    out_png.parent.mkdir(parents=True, exist_ok=True)
    img.save(out_png, "PNG")
    print(f"RENDER_OK: {out_png} | top={top_name} | bbox={w_um:.2f}x{h_um:.2f}um | shapes={len(boxes)} | layers={len(sorted_layers)}")


if __name__ == "__main__":
    if len(sys.argv) < 5:
        print("Usage: render_gds_preview.py <in.gds> <out.png> <title> <subtitle>")
        sys.exit(1)
    render(Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], sys.argv[4])
