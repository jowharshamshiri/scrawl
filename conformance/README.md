# Conformance

`run.sh` draws the cases of the three files and fails if a pixel is not as they say. It needs an installed Rattle toolchain 0.27.376. `SHA256SUMS` pins the files, and `tools/cases.py` writes them.

| File | Drawings | What the pixels are compared with | How near |
|---|---|---|---|
| `areas.txt` | 314: random polygons, stars, and shapes that reach beyond the picture, by both rules; 12 of them with places that the can has to round | The area of each pixel that is inside, worked out by `tools/cases.py` with fractions | Rounded to the nearest of 255; 4 of 255 for the 12 crowded ones |
| `canvas.txt` | 211 with 608 pixels | The assertions of [web-platform-tests](https://github.com/web-platform-tests/wpt) at `6b199f22bf686136202e5c769181b37d5eff4fea`, `html/canvas/tools/yaml/`: compositing, rectangles, fill and stroke styles, line styles, paths, state, transformations | As each says: mostly equal |
| `pictures.txt` | 43 | The pictures of [tiny-skia](https://github.com/linebender/tiny-skia)'s own tests at `3f723f61b2553fef01a515086a013369c5e2661b`: fills, strokes, dashes, gradients | 3 of 255 away from edges, 5 in gradients, and at an edge a quarter of a pixel, since tiny-skia takes edges at four heights. Its pictures without smooth edges are compared away from edges |

The canvas tests are scripts for a browser. `tools/cases.py` turns their drawing calls into a few words, one a line, and works out what a canvas does itself: its state, its current path, `arcTo` and angles in radians. **So this tests the drawing, and is no claim to pass web-platform-tests.**

**Left out,** each named with its reason by `tools/cases.py` as it runs:

- **Of the canvas tests** those about something else, such as reading styles, wrong numbers, `DOMPoint`, `Path2D`, shadows and pictures; and what the can does not have: gradients between two circles, other blends, a clip that is taken back.
- **Where the can differs:** `2d.gradient.interpolate.coloralpha`, since a canvas mixes colors before they are multiplied by alpha, and CSS and the can after; and five tests by which a subpath without a length is not drawn, for which SVG and the can draw a dot.
- **Of tiny-skia** masks, patterns and blend modes, whose pictures its tests make in several steps; lines of one pixel at any scale; the second of two ways to the same gradient; `dash/complex`, `dash/multi_subpaths` and `dash/closed`, since it measures curves coarsely and its dashes end up to a pixel off;
  and `gradients/focal_on_circle_radial`, which leaves half of the plane empty where SVG brings the focus inside.

| From | Licence |
|---|---|
| web-platform-tests | 3-Clause BSD, in `LICENSE-wpt.md` |
| tiny-skia | 3-Clause BSD, in `LICENSE-tiny-skia` |

None of this folder is part of the can.
