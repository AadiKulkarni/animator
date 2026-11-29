//// Convert each shape into a list of points called a RenderPath.

import gleam/float
import gleam/int
import gleam/list
import shape.{
  type Color, type Path, type Point, type Shape, Arc, Circle, Colored, Hsl, Line,
  Point, Rgb,
}

/// One path as canvas.mjs setDrawing consumes it (field by field): the
/// polyline, stroke colour/width, and the start and end times (in tenths of a second)
/// between which the reveal runs — so the renderer's clock needs no shape
/// knowledge.
pub type RenderPath {
  RenderPath(
    points: List(Point),
    thickness: Float,
    color: String,
    start: Float,
    end: Float,
  )
}

// ── The canvas (canvas.mjs) ───────────────────────────────────────────────────

/// Replace the drawing being animated in the page's
/// `<canvas id="animation-canvas">` element. If that element doesn't appear within
/// about 10 seconds, this logs an error to the browser console. This keeps the
/// current time, so a drawing that replaces a finished one appears complete. To
/// animate it from the start, also call reset_clock.
@external(javascript, "./canvas.mjs", "setDrawing")
pub fn set_drawing(paths: List(RenderPath)) -> Nil

/// Set the animation's speed, as a multiple of its normal speed: 1.0 is normal and
/// is where it starts, 0.0 pauses, and a negative rate plays it backward.
/// Time stops at the start of the drawing and when its last path finishes, so
/// playing a finished drawing again takes a call to reset_clock.
@external(javascript, "./canvas.mjs", "setSpeed")
pub fn set_speed(rate: Float) -> Nil

/// Jump the animation back to its start, where the canvas is empty.
@external(javascript, "./canvas.mjs", "resetClock")
pub fn reset_clock() -> Nil

/// The RenderPath for path, stroked in color unless its shape is Colored.
pub fn render_path(path: Path, color: String) -> RenderPath {
  let #(points, color) = shape_points(path.shape, color)
  RenderPath(points, path.thickness, color, path.start, path.end)
}

// The polyline that traces a shape, and the colour to stroke it in. When
// Colored shapes are nested, the outermost colour wins.
fn shape_points(shape: Shape, color: String) -> #(List(Point), String) {
  case shape {
    Line(a, b) -> #([a, b], color)
    Circle(center, radius) -> #(arc_points(center, radius, 0.0, 360.0), color)
    Arc(center, radius, from, to) -> #(
      arc_points(center, radius, from, to),
      color,
    )
    Colored(inner, c) -> #(shape_points(inner, color).0, css_color(c))
  }
}

// Points along a circular arc. Bigger and longer arcs get more segments so
// they stay smooth, up to a cap that keeps large drawings fast to render.
fn arc_points(
  center: Point,
  radius: Float,
  from: Float,
  to: Float,
) -> List(Point) {
  let sweep = to -. from
  let per_turn = float.clamp(radius /. 3.0, 24.0, 180.0)
  let segments =
    int.max(
      4,
      float.round(float.ceiling(
        float.absolute_value(sweep) /. 360.0 *. per_turn,
      )),
    )
  int.range(from: 0, to: segments + 1, with: [], run: fn(acc, i) {
    let angle = from +. sweep *. int.to_float(i) /. int.to_float(segments)
    [
      Point(
        center.x +. radius *. cos_degrees(angle),
        center.y +. radius *. sin_degrees(angle),
      ),
      ..acc
    ]
  })
  |> list.reverse
}

fn css_color(color: Color) -> String {
  case color {
    Rgb(r, g, b) ->
      "rgb("
      <> channel(r, 255)
      <> ", "
      <> channel(g, 255)
      <> ", "
      <> channel(b, 255)
      <> ")"
    Hsl(h, s, l) ->
      "hsl("
      <> int.to_string({ h % 360 + 360 } % 360)
      <> ", "
      <> channel(s, 100)
      <> "%, "
      <> channel(l, 100)
      <> "%)"
  }
}

fn channel(value: Int, max: Int) -> String {
  int.to_string(int.clamp(value, 0, max))
}

@external(javascript, "./geometry_ffi.mjs", "cosDegrees")
fn cos_degrees(degrees: Float) -> Float

@external(javascript, "./geometry_ffi.mjs", "sinDegrees")
fn sin_degrees(degrees: Float) -> Float
