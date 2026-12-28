# scrawl

Draws into pictures in memory: paths, filled or stroked, with smooth edges, in colors, gradients or other pictures. For Rattle programs that make icons, charts, maps or thumbnails, or draw what others describe. scrawl writes no image files and draws no text.

```rattle
use coral::Color;
use scrawl::{DrawError, Gradient, Join, Paint, Path, Picture, Rule, Stroke};
use squiggle::{Matrix, Point};

/// A star in a circle, with an edge.
pub fn badge() -> Result<Picture, DrawError> {
    let mut picture = Picture::new(200, 200)?;
    let mut star = Path::new();
    for k in 0..5u8 {
        let angle = -90.0 + 144.0 * f64::from(k);
        let [cos, sin, _, _, _, _] = Matrix::rotate(angle).parts();
        star.line_to(Point::new(cos, sin));
    }
    star.close();
    let mut circle = Path::new();
    circle.ellipse(Point::new(0.0, 0.0), Point::new(1.2, 1.2));
    let night = Gradient::linear(Point::new(0.0, -1.2), Point::new(0.0, 1.2)).stop(0.0, Color::rgb8(20, 30, 90)).stop(1.0, Color::rgb8(90, 60, 160));
    let place = Matrix::scale(80.0, 80.0).then(&Matrix::translate(100.0, 100.0));
    picture.fill(&circle, Rule::NonZero, &Paint::gradient(&night), &place, None)?;
    picture.fill(&star, Rule::NonZero, &Paint::color(Color::rgb8(255, 210, 60)), &place, None)?;
    picture.stroke(&star, &Stroke::new(0.05).join(Join::Round), &Paint::color(Color::rgb8(255, 255, 255)), &place, None)?;
    Ok(picture)
}

// badge()?.data() has 200 rows of 200 pixels: red, green, blue and alpha, a byte each.
```

- **What cannot be drawn is an error, and then nothing of it is drawn.** Drawings that would take very long are refused by [named limits](#limits).
- **Proved:** every function ends, does not panic and stays in bounds, whatever it is given, so nothing is written outside of a picture. **Only tested:** that the pixels are right. See [What is proved](#what-is-proved).
- Colors are those of the can `coral`; points, matrices and the steps of paths those of `squiggle`. Your program needs both: `rack add scrawl coral squiggle`.

SVG path data is drawn like this, with squiggle's `Steps`:

```rattle
use squiggle::Steps;

let mut path = Path::new();
for step in Steps::new("M10 10 h20 a5 5 0 0 1 5 5 z") {
    let Ok(step) = step else { break };                          // SVG draws what comes before a mistake
    path.push(&step);
}
```

## Interface

```rattle
pub const MAX_SIDE: usize = 16_384;     pub const MAX_PIXELS: usize = 67_108_864;
pub const MAX_LINES: usize = 1_048_576; pub const MAX_CROSSED: u64 = 16_777_216;

pub struct Path;                       // Clone, Debug, PartialEq
impl Path {
    pub fn new() -> Path;
    pub fn push(&mut self, step: &Step);
    pub fn move_to(&mut self, to: Point);
    pub fn line_to(&mut self, to: Point);
    pub fn quad_to(&mut self, control: Point, to: Point);
    pub fn cubic_to(&mut self, first: Point, second: Point, to: Point);
    pub fn close(&mut self);
    pub fn rect(&mut self, x: f64, y: f64, width: f64, height: f64);
    pub fn rounded_rect(&mut self, x: f64, y: f64, width: f64, height: f64, radii: [Point; 4]);
    pub fn ellipse(&mut self, center: Point, radii: Point);
    pub fn arc(&mut self, center: Point, radii: Point, rotation: f64, start: f64, sweep: f64);
    pub fn append(&mut self, other: &Path);
    pub fn mapped(&self, matrix: &Matrix) -> Path;
    pub fn stroked(&self, stroke: &Stroke, matrix: &Matrix) -> Result<Path, DrawError>;
    pub fn steps(&self) -> &[Step];
    pub fn bounds(&self) -> Option<(Point, Point)>;
    pub fn contains(&self, point: Point, rule: Rule) -> bool;
}
pub enum Rule { NonZero, EvenOdd }

pub struct Stroke;                     // Clone, Debug, PartialEq
impl Stroke {
    pub fn new(width: f64) -> Stroke;  // Cap::Butt, Join::Miter, a miter limit of 4, no dashes
    pub fn cap(self, cap: Cap) -> Stroke;
    pub fn join(self, join: Join) -> Stroke;
    pub fn miter_limit(self, limit: f64) -> Stroke;
    pub fn dashes(self, lengths: &[f64], offset: f64) -> Stroke;
}
pub enum Cap { Butt, Round, Square }
pub enum Join { Miter, Round, Bevel }

pub struct Paint<'a>;                  // Copy
impl<'a> Paint<'a> {
    pub fn color(color: Color) -> Paint<'a>;
    pub fn pixel(pixel: Pixel) -> Paint<'a>;
    pub fn gradient(gradient: &'a Gradient) -> Paint<'a>;
    pub fn picture(picture: &'a Picture, matrix: &Matrix, spread: Spread) -> Paint<'a>;
    pub fn opacity(self, opacity: f64) -> Paint<'a>;
    pub fn blend(self, blend: Blend) -> Paint<'a>;
}
#[non_exhaustive]
pub enum Blend { Over, Replace, Erase }

pub struct Gradient;                   // Clone, Debug, PartialEq
impl Gradient {
    pub fn linear(from: Point, to: Point) -> Gradient;
    pub fn radial(center: Point, radius: f64, focus: Point) -> Gradient;
    pub fn conic(center: Point, start: f64) -> Gradient;
    pub fn stop(self, at: f64, color: Color) -> Gradient;
    pub fn stop_after(self, middle: f64, at: f64, color: Color) -> Gradient;
    pub fn mixed_in(self, space: Space, hue: Hue) -> Gradient;
    pub fn spread(self, spread: Spread) -> Gradient;
    pub fn mapped(self, matrix: &Matrix) -> Gradient;
    pub fn at(&self, point: Point) -> Pixel;
}
pub enum Spread { Pad, Repeat, Reflect }

pub struct Picture;                    // Clone, PartialEq
impl Picture {
    pub fn new(width: usize, height: usize) -> Result<Picture, DrawError>;
    pub fn from_data(width: usize, height: usize, data: Vec<u8>) -> Result<Picture, DrawError>;
    pub fn fill(&mut self, path: &Path, rule: Rule, paint: &Paint, matrix: &Matrix, mask: Option<&Mask>) -> Result<Drawn, DrawError>;
    pub fn stroke(&mut self, path: &Path, stroke: &Stroke, paint: &Paint, matrix: &Matrix, mask: Option<&Mask>) -> Result<Drawn, DrawError>;
    pub fn draw(&mut self, picture: &Picture, x: i32, y: i32, opacity: u8, mask: Option<&Mask>);
    pub fn lay(&mut self, shape: &Mask, x: i32, y: i32, paint: &Paint, mask: Option<&Mask>);
    pub fn part(&mut self, x: i32, y: i32, width: usize, height: usize) -> Part;
    pub fn clear(&mut self, pixel: Pixel);
    pub fn set_pixel(&mut self, x: usize, y: usize, pixel: Pixel);
    pub fn pixel(&self, x: usize, y: usize) -> Pixel;
    pub fn sample(&self, point: Point, spread: Spread) -> Pixel;
    pub fn data(&self) -> &[u8];       // and into_data(self) -> Vec<u8>, width(), height()
}

pub struct Part<'a>;                   // a rectangle of a picture, with fill, stroke, draw and lay as above
impl<'a> Part<'a> {
    pub fn with_max_work(self, work: u64) -> Part<'a>;
}
pub struct Drawn;                      // Copy, Debug, PartialEq, Eq
impl Drawn {
    pub fn work(self) -> u64;          // what it took, as with_max_work counts it; and lines(), crossed()
    pub fn place(self) -> (usize, usize);        // and width(), height(): what may have changed
}

pub struct Mask;                       // Clone, Debug, PartialEq
impl Mask {
    pub fn new(x: i32, y: i32, width: usize, height: usize, path: &Path, rule: Rule, matrix: &Matrix) -> Result<Mask, DrawError>;
    pub fn measured(x: i32, y: i32, width: usize, height: usize, path: &Path, rule: Rule, matrix: &Matrix, work: u64) -> Result<(Mask, Drawn), DrawError>;
    pub fn from_data(x: i32, y: i32, width: usize, height: usize, data: Vec<u8>) -> Result<Mask, DrawError>;
    pub fn within(&self, other: &Mask) -> Mask;
    pub fn get(&self, x: i32, y: i32) -> u8;
    pub fn data(&self) -> &[u8];       // and place() -> (i32, i32), width(), height()
}

pub struct Pixel;                      // Copy, Debug, PartialEq, Eq
impl Pixel {
    pub fn new(red: u8, green: u8, blue: u8, alpha: u8) -> Pixel;
    pub fn premultiplied(red: u8, green: u8, blue: u8, alpha: u8) -> Pixel;
    pub fn of(color: Color) -> Pixel;  // and transparent()
    pub fn channels(self) -> [u8; 4];  // and alpha()
    pub fn straight(self) -> [u8; 4];
    pub fn scaled(self, share: u8) -> Pixel;
    pub fn over(self, under: Pixel) -> Pixel;
}

pub enum DrawError { Size, Data, TooLong, TooMuch }      // Copy, Debug, PartialEq, Eq, Display, std::error::Error
```

## Paths

A path is a list of squiggle's steps, and curves stay curves until they are drawn. y points down, and angles go from the x axis towards the y axis, in degrees.

- **The first step is a move.** Another first step gets one: a line only sets the place where the next step begins, a curve begins at its first control point, and an arc or a close leaves nothing. After a close, the path goes on where the subpath began.
- **`arc`** leads a line to the arc's beginning. A sweep beyond a whole turn is one. **`rounded_rect`** takes the radii of the top left, top right, bottom right and bottom left corner, across and down; if they do not fit, all shrink in proportion.
- **`bounds` and `contains`** go by the curves themselves, not by control points or lines in their place. Nothing is kept from call to call. A point on the path itself may be in or out.
- **`mapped`** makes lines of arcs if the matrix flattens the plane. `fill` and `stroke` take the matrix as it is.

## Filling

- **A pixel gets the paint by the part of its area that is inside of the path,** to the nearest of 255. Where shapes overlap they count once. Two things come before that: places are rounded to 1/16,384 of a pixel, and curves are taken as lines that stray by 1/1024 of a pixel at most. "Exact" below is the area of what these leave.
- **Where very many lines meet in one place, the area is near and not exact.** The lines in a row of pixels fall into groups with room between them. A group is exact as long as that takes no more than 64 steps for each of its lines. Beyond that it is taken at 64 heights, and a pixel can be off by about 1/128 of its area
  for each end of a line in it. In the drawings of `conformance/` the farthest was 2 of 255. It depends on the path, the matrix and the picture's size alone, so the same drawing always gives the same pixels.
- **What meets what is there** is `Blend`'s to say. With the paint `p`, the pixel `u` under it and the coverage `k`, times the mask if there is one, all from 0 to 1 and colors multiplied by their alpha:

| `Blend` | The pixel becomes | |
|---|---|---|
| `Over` | p·k + u·(1 - p's alpha·k) | The paint is laid over it. This is what a `Paint` does unless told otherwise |
| `Replace` | p·k + u·(1 - k) | The paint takes its place, and its alpha too |
| `Erase` | u·(1 - p's alpha·k) | The paint's alpha is taken away |

Each product is rounded to a byte. Other modes, such as `multiply`, `screen` or `xor`, are not there; they may come, so a `match` on `Blend` needs an arm for the rest.

- **Everything is mixed in sRGB as it stands, not in linear light.** So do browsers, unless told otherwise. It makes smooth edges between bright colors a little darker than light itself would.

## Parts, letters and layers

- **`part` clips along the axes.** Nothing outside of the rectangle is changed or looked at, so it also saves the time. Places are still those of the picture, and the rectangle may reach beyond it. For a clip of any other shape, hand a `Mask` to the call. Both work together.
- **`lay` draws a paint through a shape that something else made,** such as the letters of a font: `Mask::from_data` takes their bytes without a copy, and one mask can be laid in many places. The paint does not move with it.
- **`draw` lays a picture over another,** such as a layer.
- **`Drawn` says what a drawing took and where it drew.** The rectangle holds every pixel that has changed.

## Strokes

- **The pen goes through the matrix with the path:** if that stretches one way, lines across are wider. `stroked` gives the outline as lines in the picture, for `Rule::NonZero`. A stroke covers what it crosses once, however often it crosses itself.
- **A join is where two steps of the path meet.** Inside of a curve the pen turns, so that a wide pen on a tight curve or at a cusp has round edges, whatever the join.
- **Dashes** are drawn and left out in turn, by an odd number of lengths twice over. Each subpath begins them anew. If a closed subpath is drawn on both sides of the point where it begins, the two dashes are one piece, with a join there, while SVG 2 cuts there. A dash that ends right where the subpath does has no join: the pattern's gap begins there. "Right" allows for what curves lose by being taken as lines. An offset and the same offset plus the whole pattern look alike. A dash of 0 is a dot if the caps are round or square. So is a subpath without a length, if the pattern begins with a dash there. If a length is below 0, or all are 0, the line is whole.
- Lengths are measured along the curves.

## Gradients and pictures as paint

- **The paint goes through the matrix of the drawing too,** as the path does.
- **A radial gradient** goes from the focus to the circle. A focus that is not inside is brought just inside. For an ellipse, use `mapped`.
- **Stops** stand in their order: a place before the last one's is taken to there, and two at one place make an edge. `stop_after` has a place where the color is half way, as the hints of CSS.
- **`mixed_in`** says in which of coral's spaces colors are mixed. They are multiplied by alpha while they are mixed, as in CSS; the canvas of browsers does it the other way.
- **A color half way between two bytes** becomes the higher one, however it was reached.
- **A gradient without a length or radius** is its last color, and one without stops is transparent.
- **A picture** is taken between the centers of its pixels, to 1/256 of a pixel. Made much smaller, it leaves pixels out: draw it in steps of a half.

## Errors

| `DrawError` | When |
|---|---|
| `Size` | A side of a picture or mask is 0 or above `MAX_SIDE`, or it has more than `MAX_PIXELS` pixels. Those `from_data` may be [longer](#limits) |
| `Data` | The bytes are not four for each pixel, or a color is above its alpha. `Pixel::new` multiplies colors that are not yet |
| `TooLong` | The drawing has more than `MAX_LINES` lines, counted once curves, dashes and strokes are lines. A line of a stroke has 6, one inside of a curve mostly 3, and joins and caps have more. Or its dashes pass more lengths of their pattern than that |
| `TooMuch` | Its lines cross more than `MAX_CROSSED` pixels: for each line the rows and the columns that it goes through in the picture. Or the drawing would take more than `with_max_work` or `Mask::measured` allows |

A NaN counts as 0, and an infinite number as the largest `f64`. A stroke that is 0 wide or less draws nothing.

## Limits

- **Time** grows as the number of lines, the pixels that they cross and the pixels of the picture: no path makes it grow with the square of its length. Both limits are looked at before anything is drawn. On one core of a laptop of 2021:

| Into 1000 by 1000 pixels | |
|---|---|
| A rectangle, a circle | 1.1 ms, 4 ms |
| The rectangle in a gradient down or across; mixed in Oklab | 2 ms; 2 ms |
| In a slanted one; mixed in Oklab | 38 ms; 130 ms |
| In a picture as it is; in one of half the size | 8 ms; 41 ms |
| 100,000 triangles of 3 by 4 pixels | 0.30 s |
| 1,000 lines anywhere, crossing each other | 0.07 s |
| 6,000 lines from top to bottom and back, almost `MAX_CROSSED`: the slowest found | 9 s |
| A letter of 8 by 12 with `lay`, a picture of 8 by 8 with `draw` | 0.6 µs, 0.1 µs |
| `contains` for one curve | 0.9 µs |

- **If strangers say what is drawn, say how much it may take:** `picture.part(..).with_max_work(work)` refuses a drawing that would take more, before anything of it is drawn. `Drawn::work` counts so that one takes about as long whatever is drawn:

| One of work is | |
|---|---|
| A line, once curves, dashes and strokes are lines | |
| A line in a row of pixels | It counts up to 10 where many lines share the row: more, the more of them end or may cross there |
| 32 columns that lines cross | |
| 32 steps of the path, moves and closes too, or lengths of a pattern of dashes | |
| 32 pixels of the rectangle | If the color is one, or known from the row or the column |
| 3 pixels of it | In a picture that is not turned |
| 1 pixel of it | If its color has to be worked out for itself |

- **On that laptop one takes 190 ns at most,** as far as is known, and in a circle 80 to 110. The dearest were looked for among 15,000 drawings made at random to be hard. **Where many lines share a row it can take far less,** down to 6 ns: which of them cross is not known before they are drawn, so lines side by side are taken for lines that may.
- **To refuse a drawing takes time for its lines and rows of pixels,** not for the pixels that it would cross: 5 ms for 200,000 lines.

- **Long pictures:** `from_data` takes sides beyond `MAX_SIDE`, such as a strip of 200 by 40,000 pixels.

| With such a picture | |
|---|---|
| As a `Paint`, as what `draw` lays, `sample`, `pixel`, `set_pixel`, `clear`, `data` | works |
| `draw` and `lay` into it | works |
| `fill` and `stroke` in it | `Size`, but a `part` of it whose sides are not beyond `MAX_SIDE` works |

- **Memory:** a picture takes 4 bytes for a pixel, so 256 MiB at most, and a mask 1. `draw` and `fill` make no copy of it. A path takes 56 bytes for a step, and a line of a drawing about 60 while it is drawn. Lists double when they are full: a drawing of a million lines took 300 MB, its path included.

- **Sizes:** what is said of pixels holds as long as the numbers of paths, matrices and pens are 0 or between 10⁻⁷⁰ and 10⁷⁰ in size. Beyond that, products can overflow or vanish, and what is drawn may be wrong, but nothing else happens.

## What is proved

`rack build` checks these claims, with Rattle toolchain 0.27.376.

- **Total:** every function, `Display` of the error among them, ends, does not panic and stays in bounds, whatever it is given, and does nothing beside its result but allocate (`specs/Allows.antt`). Allocation can still fail when memory runs out. What the compiler derives, such as `Debug`, is not part of this.

**Only tested:**

- That the pixels are right. `conformance/` compares 20,280 pixels of 314 drawings with areas that another program works out in fractions; 608 pixels of 211 drawings of [web-platform-tests](https://github.com/web-platform-tests/wpt) for the canvas, by its own tolerances; and 43 drawings with the pictures of
  [tiny-skia](https://github.com/linebender/tiny-skia), whose edges are coarser. Its README says what is left out.
- The three blends, on all pairs of an alpha and a coverage.
- That time is bounded, by counting steps on paths that are made to be slow, and that each error leaves the picture as it was.

`tools/mutants.sh` breaks scrawl in 184 places, one at a time, and a test fails for each.

Rattle is experimental research software: a proof is checked by that toolchain, under the assumptions that the toolchain's proof report states. A program built with proofs off has only the tests.

## Standard

There is none for all of it. Paths, strokes, dashes and gradients are drawn as [SVG 2](https://www.w3.org/TR/SVG2/) and the [canvas of HTML](https://html.spec.whatwg.org/multipage/canvas.html) describe them, and `Over`, `Replace` and `Erase` are source-over, copy and destination-out of
[Compositing 1](https://www.w3.org/TR/compositing-1/), but that `Replace` leaves alone what the path does not cover. A canvas draws no dot for a subpath without a length, and SVG and scrawl do.

## What it does not do

- **Text, and image files.** `data` is what a program needs to write a PNG, but for the alpha: use `Pixel::straight`.
- Shadows, blur and filters; gradients between two circles, or over a mesh.
- Lines that stay one pixel thin at any scale, and edges without smoothing.
- Joining or cutting the shapes of paths. Drawing goes through a mask instead.

## Licence

Apache-2.0. In the repository, `conformance/canvas.txt` is made from web-platform-tests and `conformance/pictures.txt` from tiny-skia, both under the 3-Clause BSD License; the licences are beside them. They are no part of the can.
