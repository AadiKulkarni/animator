//// The drawing Path types produced by the evaluator and rendered by the
//// animator.
////
//// The canvas maps a 1000-wide box centred on the origin onto its full size, and
//// x, y, and thickness are all in those units.

/// A point in world coordinates.
pub type Point {
  Point(x: Float, y: Float)
}

pub type Shape {
  Line(start: Point, end: Point)
  // A full circle, traced clockwise from its rightmost point.
  Circle(center: Point, radius: Float)
  // Part of a circle, from angle `from` to angle `to` in degrees: 0 points
  // right and 90 points down, since y grows downward. If to < from the pen
  // travels counterclockwise.
  Arc(center: Point, radius: Float, from: Float, to: Float)
  // Any shape drawn in a color instead of the default.
  Colored(shape: Shape, color: Color)
}

pub type Color {
  // Channels from 0 to 255.
  Rgb(r: Int, g: Int, b: Int)
  // Hue in degrees; saturation and lightness as percentages.
  Hsl(hue: Int, saturation: Int, lightness: Int)
}

pub type Path {
  // start and end are the times (in tenths of a second) between which the path is
  // drawn: the reveal runs linearly from nothing at start to the complete shape at
  // end. A path with end <= start appears complete the moment it starts.
  Path(shape: Shape, start: Float, end: Float, thickness: Float)
}
