# Copyright 2026 The scrawl contributors
# SPDX-License-Identifier: Apache-2.0
"""Writes the cases of conformance/ from their sources, with nothing but Python's own library.

    python3 -I tools/cases.py areas > conformance/areas.txt
    python3 -I tools/cases.py canvas FOLDER > conformance/canvas.txt
    python3 -I tools/cases.py pictures FOLDER > conformance/pictures.txt

FOLDER is a clone of web-platform-tests or of tiny-skia, at the commit that conformance/README.md names. What cannot be said in the
cases' few words is left out, and named on standard error with why. conformance/README.md says what the lines mean.
"""

import math
import random
import re
import struct
import sys
import zlib
from fractions import Fraction
from pathlib import Path


class Unknown(Exception):
    pass


def number(value):
    text = repr(float(value))
    return text[:-2] if text.endswith(".0") else text


def words(*values):
    return " ".join(v if isinstance(v, str) else number(v) for v in values)


# Areas, worked out with fractions.


def covered(polygons, rule, width, height):
    """The exact area of each pixel that is inside of closed polygons."""
    edges = []
    for polygon in polygons:
        for (x0, y0), (x1, y1) in zip(polygon, polygon[1:] + polygon[:1]):
            if y0 != y1:
                edges.append((x0, y0, x1, y1, 1) if y0 < y1 else (x1, y1, x0, y0, -1))
    slopes = [(x1 - x0) / (y1 - y0) for x0, y0, x1, y1, _ in edges]
    at = lambda k, y: edges[k][0] + (y - edges[k][1]) * slopes[k]
    # Between two of these heights no line begins, ends, meets another or goes from one column to the next.
    heights = {Fraction(y) for y in range(height + 1)}
    for k, (x0, y0, x1, y1, _) in enumerate(edges):
        heights |= {y0, y1}
        if slopes[k]:
            for x in range(math.ceil(min(x0, x1)), math.floor(max(x0, x1)) + 1):
                heights.add(y0 + (x - x0) / slopes[k])
        for j in range(k):
            if slopes[j] != slopes[k]:
                y = (at(j, Fraction(0)) - at(k, Fraction(0))) / (slopes[k] - slopes[j])
                if max(y0, edges[j][1]) < y < min(y1, edges[j][3]):
                    heights.add(y)
    out = [[Fraction(0)] * width for _ in range(height)]
    heights = sorted(y for y in heights if 0 <= y <= height)
    for top, bottom in zip(heights, heights[1:]):
        row = out[math.floor(top)]
        middle = (top + bottom) / 2
        sides = sorted((at(k, middle), at(k, top), at(k, bottom), e[4]) for k, e in enumerate(edges) if e[1] <= top and e[3] >= bottom)
        turns = 0
        for left, right in zip(sides, sides[1:]):
            turns += left[3]
            if turns % 2 if rule == "evenodd" else turns:
                for column in range(max(0, math.floor(left[0])), min(width, math.ceil(right[0]))):
                    held = lambda x: min(max(x, column), column + 1)
                    row[column] += (bottom - top) * (held(right[1]) - held(left[1]) + held(right[2]) - held(left[2])) / 2
    return out


def areas():
    dice = random.Random(20261225)
    kinds = [("few", 150, 1, 6, 8, 8), ("several", 60, 3, 5, 10, 8), ("star", 40, 1, 11, 9, 9), ("beyond", 40, 2, 5, 6, 6), ("crowded", 12, 4, 25, 12, 3), ("fine", 12, 1, 6, 8, 8)]
    for kind, count, polygons, points, width, height in kinds:
        for k in range(count):
            margin = 6 if kind == "beyond" else 0
            # Places are 256ths of a pixel, which the can holds as they are, but for the fine ones, which it rounds.
            grid = 99991 if kind == "fine" else 256
            place = lambda size: Fraction(dice.randint(-margin * grid, (size + margin) * grid), grid)
            shape = [[(place(width), place(height)) for _ in range(points)] for _ in range(polygons)]
            rule = dice.choice(["nonzero", "evenodd"])
            print(f"name {kind}-{k}\nsize {width} {height}")
            print("path", "".join("M" + "L".join(words(x, y) for x, y in polygon) + "Z" for polygon in shape))
            print("cover", rule, " ".join(f"{float(area) * 255:.3f}" for row in covered(shape, rule, width, height) for area in row))


# The canvas tests of web-platform-tests: their drawing calls, one by one.

NAMES = {"white": (255, 255, 255, 1), "black": (0, 0, 0, 1), "red": (255, 0, 0, 1), "lime": (0, 255, 0, 1), "green": (0, 128, 0, 1),
         "blue": (0, 0, 255, 1), "yellow": (255, 255, 0, 1), "transparent": (0, 0, 0, 0), "gray": (128, 128, 128, 1)}
IDENTITY = (1.0, 0.0, 0.0, 1.0, 0.0, 0.0)


def css_color(text):
    text = text.strip().lower()
    if text in NAMES:
        return NAMES[text]
    if re.fullmatch("#[0-9a-f]{3}", text):
        return tuple(int(c * 2, 16) for c in text[1:]) + (1,)
    if re.fullmatch("#[0-9a-f]{6}", text):
        return tuple(int(text[k:k + 2], 16) for k in (1, 3, 5)) + (1,)
    if m := re.fullmatch(r"rgba?\(([-\d., ]*)\)", text):
        parts = [float(v) for v in m[1].split(",")]
        if len(parts) in (3, 4):
            return tuple(parts[:3]) + (parts[3] if len(parts) == 4 else 1,)
    raise Unknown(f"the color {text}")


def after(m, n):
    """The matrix that does n first, and then m."""
    a, b, c, d, e, f = m
    g, h, i, j, k, l = n
    return (a * g + c * h, b * g + d * h, a * i + c * j, b * i + d * j, a * k + c * l + e, b * k + d * l + f)


def through(m, x, y):
    return (m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5])


def undone(m):
    a, b, c, d, e, f = m
    area = a * d - b * c
    if area == 0:
        return None
    return (d / area, -b / area, -c / area, a / area, (c * f - d * e) / area, (b * e - a * f) / area)


class Canvas:
    def __init__(self):
        self.out = ["size 100 50"]
        self.pixels = 0
        self.state = {"matrix": IDENTITY, "fillStyle": (0, 0, 0, 1), "strokeStyle": (0, 0, 0, 1), "lineWidth": 1.0, "lineCap": "butt",
                      "lineJoin": "miter", "miterLimit": 10.0, "globalAlpha": 1.0, "dash": [], "lineDashOffset": 0.0}
        self.saved = []
        self.clips = 0
        self.steps = []
        self.at = None
        self.start = None
        self.names = {}

    def value(self, text):
        text = text.strip().replace("Math.PI", "PI")
        if not re.fullmatch(r"[-+*/(). \w]*", text):
            raise Unknown(f"the value {text}")
        try:
            return float(eval(text, {"__builtins__": {}}, {"PI": math.pi, **{k: v for k, v in self.names.items() if isinstance(v, float)}}))
        except Exception:
            raise Unknown(f"the value {text}")

    # Steps are kept in the picture's space, as a canvas has them.

    def add(self, data, end=None):
        self.steps.append("add " + words(*self.state["matrix"]) + " " + data)
        if end is not None:
            self.at = through(self.state["matrix"], *end)

    def moveTo(self, x, y):
        self.add("M" + words(x, y), (x, y))
        self.start = self.at

    def lineTo(self, x, y):
        if self.at is None:
            return self.moveTo(x, y)
        self.add_from_here("L" + words(x, y), (x, y))

    def add_from_here(self, data, end):
        """Data of a path begins with a move: the runner leaves out the one before `|`."""
        self.add("M0 0|" + data, end)

    def closePath(self):
        if self.at is not None:
            self.add_from_here("Z", (0, 0))
            self.at = self.start

    def quadraticCurveTo(self, a, b, x, y):
        if self.at is None:
            self.moveTo(a, b)
        self.add_from_here("Q" + words(a, b, x, y), (x, y))

    def bezierCurveTo(self, a, b, c, d, x, y):
        if self.at is None:
            self.moveTo(a, b)
        self.add_from_here("C" + words(a, b, c, d, x, y), (x, y))

    def rect(self, x, y, w, h):
        self.moveTo(x, y)
        self.lineTo(x + w, y)
        self.lineTo(x + w, y + h)
        self.lineTo(x, y + h)
        self.closePath()
        self.moveTo(x, y)

    def ellipse(self, x, y, rx, ry, turn, start, end, back=False):
        if rx < 0 or ry < 0:
            raise Unknown("a negative radius")
        # As browsers have it: a whole turn at most, and the way round that `back` says.
        full = 2 * math.pi
        sweep = end - start
        if back:
            sweep = -full if sweep <= -full else sweep if sweep <= 0 else math.fmod(sweep, full) - full
        else:
            sweep = full if sweep >= full else sweep if sweep >= 0 else full - math.fmod(-sweep, full)
        start = math.fmod(start, full)

        def on(angle):
            u, v = rx * math.cos(angle), ry * math.sin(angle)
            return (x + u * math.cos(turn) - v * math.sin(turn), y + u * math.sin(turn) + v * math.cos(turn))

        self.lineTo(*on(start))
        pieces = max(1, math.ceil(abs(sweep) / (full / 3) - 1e-9))
        for k in range(1, pieces + 1):
            to = on(start + sweep * k / pieces)
            self.add_from_here("A" + words(rx, ry, math.degrees(turn), "0", "0" if back else "1", *to), to)

    def arc(self, x, y, r, start, end, back=False):
        self.ellipse(x, y, r, r, 0, start, end, back)

    def arcTo(self, x1, y1, x2, y2, r):
        if r < 0:
            raise Unknown("a negative radius")
        if self.at is None:
            return self.moveTo(x1, y1)
        back = undone(self.state["matrix"])
        if back is None:
            raise Unknown("a flat matrix")
        x0, y0 = through(back, *self.at)
        ux, uy, vx, vy = x0 - x1, y0 - y1, x2 - x1, y2 - y1
        u, v = math.hypot(ux, uy), math.hypot(vx, vy)
        if u < 1e-9 or v < 1e-9 or r == 0:
            return self.lineTo(x1, y1)
        ux, uy, vx, vy = ux / u, uy / u, vx / v, vy / v
        cross, dot = ux * vy - uy * vx, ux * vx + uy * vy
        if abs(cross) < 1e-9:
            return self.lineTo(x1, y1)
        along = r * (1 + dot) / abs(cross)
        self.lineTo(x1 + ux * along, y1 + uy * along)
        end = (x1 + vx * along, y1 + vy * along)
        self.add_from_here("A" + words(r, r, 0, "0", "1" if cross < 0 else "0", *end), end)

    def roundRect(self, x, y, w, h, radii):
        if w < 0 or h < 0 or any(r < 0 for r in radii):
            raise Unknown("roundRect with a negative number")
        a, b, c, d = {1: lambda r: (r, r, r, r), 2: lambda r, s: (r, s, r, s), 3: lambda r, s, t: (r, s, t, s), 4: lambda *r: r}[len(radii)](*radii)
        self.steps.append("round " + words(*self.state["matrix"], x, y, w, h, a, a, b, b, c, c, d, d))
        self.start = self.at = through(self.state["matrix"], x, y)
        self.moveTo(x, y)

    # Drawing.

    def paint(self, style):
        """A gradient lies in the space that is there when it is used."""
        style = self.state[style]
        if isinstance(style, tuple):
            return ["paint color " + words(*style)]
        kind, stops = style
        ordered = sorted(stops, key=lambda stop: stop[0])
        return [f"paint {kind} pad"] + ["stop " + words(at, *color) for at, color in ordered] + ["gmatrix " + words(*self.state["matrix"])]

    def draw(self, steps, style, last):
        self.out += ["matrix " + words(*IDENTITY), "path", *steps, *self.paint(style), "opacity " + words(self.state["globalAlpha"]), *last]

    def fill(self, rule="nonzero"):
        self.draw(self.steps, "fillStyle", ["fill " + rule])

    def stroke(self):
        back = undone(self.state["matrix"])
        if back is None:
            return
        s = self.state
        pen = ["pen " + words(s["lineWidth"], s["lineCap"], s["lineJoin"], s["miterLimit"])]
        if s["dash"]:
            pen.append("dash " + words(s["lineDashOffset"], *s["dash"]))
        self.draw(self.steps, "strokeStyle", ["pull " + words(*back), "matrix " + words(*s["matrix"]), *pen, "draw"])
        if any(line.startswith("gmatrix") for line in self.out[-8:]) and s["matrix"] != IDENTITY:
            raise Unknown("a gradient along a stroke through a matrix")

    def clip(self, rule="nonzero"):
        self.out += ["matrix " + words(*IDENTITY), "path", *self.steps, "clip " + rule]
        self.clips += 1

    def apart(self, make, draw):
        kept = (self.steps, self.at, self.start)
        self.steps, self.at, self.start = [], None, None
        make()
        draw()
        self.steps, self.at, self.start = kept

    def fillRect(self, x, y, w, h):
        self.apart(lambda: self.rect(x, y, w, h), self.fill)

    def strokeRect(self, x, y, w, h):
        if w == 0 and h == 0:
            return
        self.apart(lambda: (self.moveTo(x, y), self.lineTo(x + w, y), self.lineTo(x + w, y + h), self.lineTo(x, y + h), self.closePath()), self.stroke)

    def clearRect(self, x, y, w, h):
        kept = self.state
        self.state = {**kept, "fillStyle": (0, 0, 0, 1), "globalAlpha": 1.0}
        self.out.append("blend erase")
        self.fillRect(x, y, w, h)
        self.out.append("blend over")
        self.state = kept

    def beginPath(self):
        self.steps, self.at, self.start = [], None, None

    def save(self):
        self.saved.append((dict(self.state), self.clips))

    def restore(self):
        if self.saved:
            self.state, clips = self.saved.pop()
            if clips != self.clips:
                raise Unknown("a clip that is taken back")

    def transform(self, *m):
        self.state["matrix"] = after(self.state["matrix"], m)

    def setTransform(self, *m):
        self.state["matrix"] = m

    def resetTransform(self):
        self.state["matrix"] = IDENTITY

    def translate(self, x, y):
        self.transform(1, 0, 0, 1, x, y)

    def scale(self, x, y):
        self.transform(x, 0, 0, y, 0, 0)

    def rotate(self, angle):
        self.transform(math.cos(angle), math.sin(angle), -math.sin(angle), math.cos(angle), 0, 0)

    CALLS = {"moveTo": 2, "lineTo": 2, "closePath": 0, "quadraticCurveTo": 4, "bezierCurveTo": 6, "rect": 4, "ellipse": (7, 8), "arc": (5, 6),
             "arcTo": 5, "stroke": 0, "fillRect": 4, "strokeRect": 4, "clearRect": 4, "beginPath": 0, "save": 0, "restore": 0, "transform": 6,
             "setTransform": 6, "resetTransform": 0, "translate": 2, "scale": 2, "rotate": 1}

    def set(self, name, text):
        if name in ("fillStyle", "strokeStyle"):
            if m := re.fullmatch(r"(['\"])(.*)\1", text):
                self.state[name] = css_color(m[2])
            elif isinstance(self.names.get(text), list):
                self.state[name] = self.names[text]
            else:
                raise Unknown(f"the style {text}")
        elif name in ("lineCap", "lineJoin"):
            word = text.strip("'\"")
            if word in (("butt", "round", "square") if name == "lineCap" else ("miter", "round", "bevel")):
                self.state[name] = word
        elif name in ("lineWidth", "miterLimit", "globalAlpha", "lineDashOffset"):
            value = self.value(text)
            if name == "lineDashOffset" or (0 <= value <= 1 if name == "globalAlpha" else value > 0):
                self.state[name] = value
        else:
            raise Unknown(f"ctx.{name}")

    def do(self, line):
        line = line.removeprefix("@moz-todo").strip()
        if not line:
            return
        if m := re.fullmatch(r"@assert pixel (\d+),(\d+) ==(~?) ([\d,]+)(?: \+/- (\d+))?", line):
            self.out.append("pixel " + " ".join([m[1], m[2], *m[4].split(","), m[5] or ("2" if m[3] else "0")]))
            self.pixels += 1
        elif line.startswith("@assert ctx.") or line.startswith("@assert g") and "===" in line:
            pass
        elif m := re.fullmatch(r"ctx\.(\w+) = (.*)", line):
            self.set(m[1], m[2])
        elif m := re.fullmatch(r"ctx\.setLineDash\(\[(.*)\]\)", line):
            self.state["dash"] = [self.value(v) for v in m[1].split(",") if v.strip()]
        elif m := re.fullmatch(r"ctx\.(fill|clip)\((?:['\"](\w+)['\"])?\)", line):
            getattr(self, m[1])(m[2] or "nonzero")
        elif m := re.fullmatch(r"ctx\.roundRect\(([^\[]*), \[([^\[{]*)\]\)", line):
            self.roundRect(*(self.value(v) for v in m[1].split(",")), [self.value(v) for v in m[2].split(",")])
        elif m := re.fullmatch(r"ctx\.roundRect\(([^\[{]*)\)", line):
            values = [self.value(v) for v in m[1].split(",")]
            self.roundRect(*values[:4], values[4:] or [0.0])
        elif (m := re.fullmatch(r"ctx\.(\w+)\((.*)\)", line)) and m[1] in self.CALLS:
            values = [v.strip() for v in m[2].split(",") if v.strip()]
            wanted = self.CALLS[m[1]]
            if len(values) not in (wanted if isinstance(wanted, tuple) else (wanted,)):
                raise Unknown(f"{m[1]} with {len(values)} values")
            flag = values.pop() == "true" if values and values[-1] in ("true", "false") else None
            getattr(self, m[1])(*map(self.value, values), *([] if flag is None else [flag]))
        elif m := re.fullmatch(r"(?:var|const|let) (\w+) = ctx\.create(Linear|Radial)Gradient\((.*)\)", line):
            v = [self.value(v) for v in m[3].split(",")]
            if m[2] == "Linear":
                if v[:2] == v[2:]:
                    raise Unknown("a gradient without a length, which a canvas does not draw")
                kind = "linear " + words(*v)
            else:
                x0, y0, r0, x1, y1, r1 = v
                if r0 != 0 or math.hypot(x1 - x0, y1 - y0) >= r1:
                    raise Unknown("a gradient between two circles")
                kind = "radial " + words(x1, y1, r1, x0, y0)
            self.names[m[1]] = [kind, []]
        elif (m := re.fullmatch(r"(\w+)\.addColorStop\((.*?), (['\"])(.*)\3\)", line)) and isinstance(self.names.get(m[1]), list):
            self.names[m[1]][1].append((self.value(m[2]), css_color(m[4])))
        elif m := re.fullmatch(r"(?:var|const|let) (\w+) = ([-\d.+*/ ()]+|.*Math\.PI.*)", line):
            self.names[m[1]] = self.value(m[2])
        else:
            raise Unknown(line)


# Cases that ask for something else than the can does, and why.
LEFT_OUT = {
    "2d.gradient.interpolate.coloralpha": "a canvas mixes colors before they are multiplied by alpha, and CSS and the can after",
    **{f"2d.path.stroke.prune.{what}": "a canvas draws nothing for a subpath without a length, and SVG and the can a dot"
       for what in ("line", "closed", "curve", "arc", "rect")},
    "dash/complex": "tiny-skia measures curves coarsely, so its dashes end up to a pixel off",
    "dash/multi_subpaths": "the same",
    "dash/closed": "the same",
    "gradients/focal_on_circle_radial": "tiny-skia leaves half of the plane empty, and the can takes the focus inside, as SVG has it",
}

FILES = ["compositing", "drawing-rectangles-to-the-canvas", "fill-and-stroke-styles", "line-styles", "path-objects", "the-canvas-state", "transformations"]


def canvas(folder):
    for file in FILES:
        text = (Path(folder) / "html/canvas/tools/yaml" / f"{file}.yaml").read_text()
        for block in re.split(r"(?m)^- name: ", text)[1:]:
            name = block.split("\n", 1)[0].strip()
            m = re.search(r"(?m)^  code: \|\n((?:    .*\n|\s*\n)*)", block)
            code = m[1] if m else ""
            asserts = code.count("@assert pixel")
            if not asserts:
                continue
            drawing = Canvas()
            try:
                if name in LEFT_OUT:
                    raise Unknown(LEFT_OUT[name])
                if "{{" in block or re.search(r"(?m)^  (variants|variants_layout|size|images)\b", block):
                    raise Unknown("variants or a size of its own")
                code = re.sub(r"/\*.*?\*/", "", re.sub(r"(?m)//.*$", "", code), flags=re.S)
                for line in " ".join(code.split()).split(";"):
                    if line.strip():
                        drawing.do(line.strip())
            except Unknown as why:
                print(f"{file} {name}: {asserts} pixels: {str(why)[:120]}", file=sys.stderr)
                continue
            print("\n".join([f"name {name}", *drawing.out]))


# The tests of tiny-skia: their drawings, statement by statement, and their pictures.


def png(path):
    """The pixels of a PNG, four bytes each, not multiplied by alpha."""
    data = path.read_bytes()
    at, packed, colors, alphas = 8, b"", b"", b""
    while at < len(data):
        size, kind = struct.unpack(">I4s", data[at:at + 8])
        body = data[at + 8:at + 8 + size]
        if kind == b"IHDR":
            width, height, depth, color, _, _, interlaced = struct.unpack(">IIBBBBB", body)
        elif kind == b"PLTE":
            colors = body
        elif kind == b"tRNS":
            alphas = body
        elif kind == b"IDAT":
            packed += body
        at += size + 12
    if interlaced or depth == 16 or color not in (3, 6):
        raise Unknown(f"a PNG of the kind {color} with {depth} bits")
    bits = depth * (4 if color == 6 else 1)
    length, step = (width * bits + 7) // 8, max(1, bits // 8)
    raw, out, before = zlib.decompress(packed), bytearray(), bytes(length)
    for y in range(height):
        start = y * (length + 1)
        kind, line = raw[start], bytearray(raw[start + 1:start + 1 + length])
        for k in range(length):
            a, b, c = line[k - step] if k >= step else 0, before[k], before[k - step] if k >= step else 0
            p = a + b - c
            near = min((abs(p - a), 0, a), (abs(p - b), 1, b), (abs(p - c), 2, c))[2]
            line[k] = (line[k] + (0, a, b, (a + b) // 2, near)[kind]) & 255
        before = line
        if color == 6:
            out += line
            continue
        for x in range(width):
            k = line[x * depth // 8] >> (8 - depth - x * depth % 8) & ((1 << depth) - 1)
            out += colors[3 * k:3 * k + 3] + bytes([alphas[k] if k < len(alphas) else 255])
    return width, height, bytes(out)


def runs(pixels):
    """Pixels as counts and colors."""
    out, k = [], 0
    while k < len(pixels):
        n = 1
        while pixels[k + 4 * n:k + 4 * n + 4] == pixels[k:k + 4]:
            n += 1
        out.append(f"{n}:{pixels[k:k + 4].hex()}")
        k += 4 * n
    return " ".join(out)


def plain(text):
    text = re.sub(r"\s+", " ", text).strip()
    if not re.fullmatch(r"[-+*/(). \d]*", text):
        raise Unknown(text)
    return float(eval(text, {"__builtins__": {}}, {}))


def list_of(text):
    return [plain(v) for v in text.split(",") if v.strip()]


def rust_path(text):
    if m := re.search(r"PathBuilder::from_rect\( ?Rect::from_(ltrb|xywh)\((.*?)\)", text):
        a, b, c, d = list_of(m[2])
        right, bottom = (c, d) if m[1] == "ltrb" else (a + c, b + d)
        return f"M{words(a, b)}H{words(right)}V{words(bottom)}H{words(a)}Z"
    if m := re.search(r"PathBuilder::from_circle\((.*?)\)", text):
        x, y, r = list_of(m[1])
        return f"M{words(x + r, y)}A{words(r, r, 0, '0', '1', x - r, y)}A{words(r, r, 0, '0', '1', x + r, y)}Z"
    if "PathBuilder::from" in text or "pb.push" in text:
        raise Unknown("another way to build a path")
    letters = {"move_to": "M", "line_to": "L", "quad_to": "Q", "cubic_to": "C", "close": "Z"}
    data = "".join(letters[name] + (words(*list_of(values)) if values.strip() else "") for name, values in re.findall(r"pb\.(move_to|line_to|quad_to|cubic_to|close)\((.*?)\)", text))
    if not data:
        raise Unknown("no path")
    return data


def rust_matrix(text):
    if re.fullmatch(r"Transform::(identity|default)\(\)", text):
        return IDENTITY
    if m := re.fullmatch(r"Transform::from_(row|scale|translate)\((.*)\)", text):
        v = list_of(m[2])
        return tuple(v) if m[1] == "row" else (v[0], 0, 0, v[1], 0, 0) if m[1] == "scale" else (1, 0, 0, 1, *v)
    raise Unknown(text)


def drawing(code):
    code = re.sub(r"\s+", " ", re.sub(r"//.*", "", code))
    m = re.search(r'Pixmap::new\((\d+), (\d+)\)', code)
    pictures = re.findall(r'load_png\("(.*?)"\)', code)
    if not m or len(pictures) != 1 or code.count("Pixmap::new") != 1:
        raise Unknown("other than one picture")
    if "Mask::" in code or "Pattern::" in code or "blend_mode" in code or "apply_mask" in code:
        raise Unknown("a mask, a pattern or a blend mode")
    out = [f"size {m[1]} {m[2]}"]
    if g := re.search(r"paint\.shader = (Linear|Radial|Sweep)Gradient::new\((.*?), vec!\[(.*?)\], SpreadMode::(\w+), (Transform::\w+\(.*?\)),? \)", code):
        points = [list_of(v) for v in re.findall(r"Point::from_xy\((.*?)\)", g[2])]
        rest = list_of(re.sub(r"Point::from_xy\(.*?\),?", "", g[2]))
        if g[1] == "Linear":
            shape = "linear " + words(*points[0], *points[1])
        elif g[1] == "Radial":
            if rest[0] != 0 or math.dist(*points) >= rest[1]:
                raise Unknown("a gradient between two circles")
            shape = "radial " + words(*points[1], rest[1], *points[0])
        else:
            if rest != [0, 360]:
                raise Unknown("a part of a turn")
            shape = "conic " + words(*points[0], 0)
        out.append(f"paint {shape} {g[4].lower()}")
        for at, color in re.findall(r"GradientStop::new\( ?(.*?), Color::from_rgba8\((.*?)\)", g[3]):
            r, gr, b, a = list_of(color)
            out.append("stop " + words(plain(at), r, gr, b, a / 255))
        out.append("gmatrix " + words(*rust_matrix(g[5])))
    elif "shader" in code:
        raise Unknown("another shader")
    elif c := re.search(r"set_color_rgba8\((.*?)\)", code):
        r, gr, b, a = list_of(c[1])
        out.append("paint color " + words(r, gr, b, a / 255))
    if m := re.search(r"apply_opacity\((.*?)\)", code):
        out.append("opacity " + words(plain(m[1])))
    if m := re.search(r"pixmap\.fill_rect\( ?rect, &paint, (Transform::.*?\)), None\)", code):
        out += ["matrix " + words(*rust_matrix(m[1])), "path " + rust_path("PathBuilder::from_rect(" + re.search(r"Rect::from_\w+\(.*?\)", code)[0] + ")"), "fill nonzero"]
    elif m := re.search(r"pixmap\.fill_path\( ?&path, &paint, FillRule::(\w+), (Transform::.*?\)), None\)", code):
        out += ["matrix " + words(*rust_matrix(m[2])), "path " + rust_path(code), "fill " + {"Winding": "nonzero", "EvenOdd": "evenodd"}[m[1]]]
    elif m := re.search(r"pixmap\.stroke_path\( ?&path, &paint, &stroke, (transform|Transform::.*?\)), None\)", code):
        matrix = re.search(r"let transform = (.*?);", code)[1] if m[1] == "transform" else m[1]
        find = lambda what, other: (re.search(what, code) or [0, other])[1]
        width = plain(find(r"stroke\.width = (.*?);", "1.0"))
        out += ["matrix " + words(*rust_matrix(matrix)), "path " + rust_path(code)]
        out.append("pen " + words(width, find(r"line_cap = LineCap::(\w+)", "butt").lower(), find(r"line_join = LineJoin::(\w+)", "miter").lower(), 4))
        if m := re.search(r"StrokeDash::new\(vec!\[(.*?)\], (.*?)\)", code):
            out.append("dash " + words(plain(m[2]), *list_of(m[1])))
        out.append("draw")
    else:
        raise Unknown("another drawing")
    return out, pictures[0]


def pictures(folder):
    folder = Path(folder)
    for file in ["fill", "stroke", "dash", "gradients", "mask", "pattern"]:
        for part in (folder / f"tests/integration/{file}.rs").read_text().split("#[test]")[1:]:
            name = re.search(r"fn (\w+)", part)[1]
            if "load_png" not in part:
                continue
            try:
                if name.endswith("_lq"):
                    raise Unknown("the quick way to the same picture as the one with hq")
                if f"{file}/{name}" in LEFT_OUT:
                    raise Unknown(LEFT_OUT[f"{file}/{name}"])
                lines, picture = drawing(part)
                width, height, pixels = png(folder / picture)
            except Unknown as why:
                print(f"{file} {name}: {str(why)[:120]}", file=sys.stderr)
                continue
            # Gradients have a color of their own almost everywhere, so of them only each eighth row is kept.
            step = 8 if file == "gradients" else 1
            edge = "hard" if "anti_alias = false" in part else "soft"
            rows = [pixels[y * width * 4:(y + 1) * width * 4] for y in range(0, height, step)]
            print("\n".join([f"name {file}/{name}", *lines, f"picture {step} {edge} " + runs(b"".join(rows))]))


if __name__ == "__main__":
    {"areas": areas, "canvas": canvas, "pictures": pictures}[sys.argv[1]](*sys.argv[2:])
