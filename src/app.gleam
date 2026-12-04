//// Animator -- an application for program-generated drawings.

import builtins
import data
import drawing
import editor
import errors
import examples
import gleam/dynamic/decode
import gleam/float
import gleam/int
import gleam/json
import gleam/list
import gleam/option.{type Option, None, Some}
import gleam/result
import lustre
import lustre/attribute as attr
import lustre/effect.{type Effect}
import lustre/element.{type Element}
import lustre/element/html
import lustre/element/keyed
import lustre/event
import parser
import render
import shape.{type Path}

/// Your app's public address, once you've deployed it in Problem 13, such as
/// "https://your-username.github.io/animator/".
pub const public_url = "https://aadikulkarni.github.io/animator/"

/// Set to True if you would like your app's URL included in the course gallery.
pub const include_app_in_gallery = False

/// A link to your video from Problem 14, which anyone with the link can watch.
pub const video_url = "https://drive.google.com/file/d/1FPK2dtALPjpvF_DEh9V6D-gjQfOTX7rH/view"

/// Set to True if you would like your video included in the course gallery.
pub const include_video_in_gallery = False

const default_code = "fn draw(shape_slider: Int) -> List(Path) {\n  [Path(Line(Point(0, 0), Point(100, 100)), 0, 10, 2)]\n}\n"

/// The colour of every path whose shape doesn't choose its own.
const path_color = "#e8d8b0"

const default_shape_slider = 50

/// Speeds are kept in tenths, so 10 is normal speed.
const default_speed = 10

const min_speed = -30

const max_speed = 30

// localStorage keys. The library is a JSON array of {name, source} objects and
// the current drawing is its name.
const library_key = "animator-library"

const current_key = "animator-current"

/// The drawing select's value for its "new drawing" option, which no saved
/// drawing may use as its name.
const new_drawing_value = "+ new drawing"

// ── Model ──────────────────────────────────────────────────────────────────────

pub type Model {
  Model(
    // The code in the editor.
    source: String,
    // Whether the code editor is shown.
    code_open: Bool,
    // Why the current code draws nothing, if it's broken.
    error: Option(String),
    shape_slider: Int,
    // In tenths of normal speed; negative plays backward.
    speed: Int,
    playing: Bool,
    // Every saved drawing's name and source, in the order the select shows them.
    drawings: List(#(String, String)),
    // The name of the drawing in the editor.
    current: String,
    // Bumped to rebuild the drawing select, so it shows `current` again after
    // the user picks "new drawing" and then cancels.
    select_version: Int,
  )
}

pub type Msg {
  SetCode(String)
  SetShapeSlider(String)
  SetSpeed(String)
  TogglePlay
  Reset
  SelectDrawing(String)

  // Layout controls
  ToggleCode
}

// ── Init ───────────────────────────────────────────────────────────────────────

pub fn init(_flags: Nil) -> #(Model, Effect(Msg)) {
  let drawings = load_library()
  let current = load_current(drawings)
  let source = drawing_source(drawings, current)
  let model =
    Model(
      source: source,
      code_open: True,
      error: None,
      shape_slider: default_shape_slider,
      speed: default_speed,
      playing: True,
      drawings: drawings,
      current: current,
      select_version: 0,
    )
  let #(model, draw) = evaluate(model, source)
  #(model, effect.batch([editor.mount(source, SetCode), draw]))
}

// Parse and evaluate a draw function at the given shape-slider value, returning
// the rendered paths on success, or a human-readable message on failure.
fn run_source(shape_slider: Int, source: String) -> Result(List(Path), String) {
  case parser.parse_program(source, builtins.global_frame()) {
    Error(msg) -> Error(msg)
    Ok(program) ->
      drawing.try_draw(shape_slider, program)
      // Convert Error(EvalError) to Error(String) with a useful error message.
      |> result.map_error(errors.error_message)
  }
}

// Run text as the current code and animate its drawing, or record its error
// and animate nothing.
fn evaluate(model: Model, text: String) -> #(Model, Effect(Msg)) {
  case run_source(model.shape_slider, text) {
    Ok(paths) -> #(Model(..model, source: text, error: None), show(paths))
    Error(msg) -> #(Model(..model, source: text, error: Some(msg)), show([]))
  }
}

fn show(paths: List(Path)) -> Effect(Msg) {
  let render_paths = list.map(paths, render.render_path(_, path_color))
  effect.from(fn(_) { render.set_drawing(render_paths) })
}

// ── Saved drawings ─────────────────────────────────────────────────────────────

// The saved library, or the examples if there isn't a usable one.
fn load_library() -> List(#(String, String)) {
  let entry = {
    use name <- decode.field("name", decode.string)
    use source <- decode.field("source", decode.string)
    decode.success(#(name, source))
  }
  case data.storage_get(library_key) {
    Ok(text) ->
      case json.parse(text, decode.list(entry)) {
        Ok([_, ..] as drawings) -> drawings
        _ -> examples.all
      }
    Error(Nil) -> examples.all
  }
}

fn load_current(drawings: List(#(String, String))) -> String {
  case data.storage_get(current_key) {
    Ok(name) ->
      case list.key_find(drawings, name) {
        Ok(_) -> name
        Error(Nil) -> first_name(drawings)
      }
    Error(Nil) -> first_name(drawings)
  }
}

fn first_name(drawings: List(#(String, String))) -> String {
  case drawings {
    [#(name, _), ..] -> name
    [] -> ""
  }
}

fn drawing_source(drawings: List(#(String, String)), name: String) -> String {
  list.key_find(drawings, name) |> result.unwrap(default_code)
}

fn save_library(drawings: List(#(String, String))) -> Nil {
  json.array(drawings, fn(d) {
    json.object([#("name", json.string(d.0)), #("source", json.string(d.1))])
  })
  |> json.to_string
  |> data.storage_set(library_key, _)
}

// A name for a new drawing that no saved drawing has, based on requested.
fn unique_name(drawings: List(#(String, String)), requested: String) -> String {
  unique_name_from(drawings, requested, 1)
}

fn unique_name_from(
  drawings: List(#(String, String)),
  requested: String,
  n: Int,
) -> String {
  let name = case n {
    1 -> requested
    _ -> requested <> " (" <> int.to_string(n) <> ")"
  }
  case list.key_find(drawings, name) {
    Ok(_) -> unique_name_from(drawings, requested, n + 1)
    Error(Nil) -> name
  }
}

// ── Update ─────────────────────────────────────────────────────────────────────

pub fn update(model: Model, msg: Msg) -> #(Model, Effect(Msg)) {
  case msg {
    ToggleCode -> #(Model(..model, code_open: !model.code_open), effect.none())

    // After each keystroke in the editor, save the code, evaluate it, and
    // animate the result or report its error.
    SetCode(text) -> {
      let drawings = list.key_set(model.drawings, model.current, text)
      save_library(drawings)
      evaluate(Model(..model, drawings: drawings), text)
    }

    SetShapeSlider(value) ->
      case int.parse(value) {
        Ok(n) ->
          evaluate(
            Model(..model, shape_slider: int.clamp(n, 0, 100)),
            model.source,
          )
        Error(Nil) -> #(model, effect.none())
      }

    SetSpeed(value) ->
      case int.parse(value) {
        Ok(n) -> {
          let model = Model(..model, speed: int.clamp(n, min_speed, max_speed))
          #(model, apply_speed(model))
        }
        Error(Nil) -> #(model, effect.none())
      }

    TogglePlay -> {
      let model = Model(..model, playing: !model.playing)
      #(model, apply_speed(model))
    }

    Reset -> #(model, effect.from(fn(_) { render.reset_clock() }))

    SelectDrawing(name) if name == new_drawing_value ->
      case data.prompt_drawing_name() {
        "" -> #(
          Model(..model, select_version: model.select_version + 1),
          effect.none(),
        )
        requested -> {
          let name = case requested == new_drawing_value {
            True -> unique_name_from(model.drawings, requested, 2)
            False -> unique_name(model.drawings, requested)
          }
          let drawings = list.append(model.drawings, [#(name, default_code)])
          save_library(drawings)
          open_drawing(Model(..model, drawings: drawings), name)
        }
      }

    SelectDrawing(name) ->
      case list.key_find(model.drawings, name) {
        Ok(_) -> open_drawing(model, name)
        Error(Nil) -> #(model, effect.none())
      }
  }
}

// Show the named drawing's code in the editor and animate it from the start.
fn open_drawing(model: Model, name: String) -> #(Model, Effect(Msg)) {
  data.storage_set(current_key, name)
  let source = drawing_source(model.drawings, name)
  let #(model, draw) =
    evaluate(
      Model(..model, current: name, select_version: model.select_version + 1),
      source,
    )
  #(
    model,
    effect.batch([
      editor.mount(source, SetCode),
      effect.from(fn(_) { render.reset_clock() }),
      draw,
    ]),
  )
}

fn apply_speed(model: Model) -> Effect(Msg) {
  let rate = case model.playing {
    True -> int.to_float(model.speed) /. 10.0
    False -> 0.0
  }
  effect.from(fn(_) { render.set_speed(rate) })
}

// ── View ──────────────────────────────────────────────────────────────────
//
// Two side-by-side panes: the code editor on the left and its animation on
// the right. The code column can be hidden to expand the right pane.

pub fn view(model: Model) -> Element(Msg) {
  let app_class = case model.code_open {
    True -> "app"
    False -> "app code-hidden"
  }
  // The code column still exists even when hidden (CSS collapses it) so the
  // mounted CodeMirror editor keeps its state across show/hide.
  html.div([attr.class(app_class)], [
    html.div([attr.class("code-col")], [
      editor.view_panel(ToggleCode),
    ]),
    view_anim(model),
  ])
}

fn view_anim(model: Model) -> Element(Msg) {
  html.div([attr.class("canvas-area")], [
    view_reveal_code(model),
    view_controls(model),
    html.div([attr.class("stage")], [
      html.canvas([attr.id("animation-canvas"), attr.class("canvas")]),
    ]),
    view_error(model),
  ])
}

fn view_controls(model: Model) -> Element(Msg) {
  html.div([attr.class("controls")], [
    view_drawing_select(model),
    html.div([attr.class("control-group")], [
      html.button(
        [
          attr.class("icon-btn"),
          attr.attribute("data-test-id", "play-button"),
          attr.title(case model.playing {
            True -> "Pause"
            False -> "Play"
          }),
          event.on_click(TogglePlay),
        ],
        [
          html.text(case model.playing {
            True -> "⏸"
            False -> "▶"
          }),
        ],
      ),
      html.button(
        [
          attr.class("icon-btn"),
          attr.attribute("data-test-id", "reset-button"),
          attr.title("Restart the animation"),
          event.on_click(Reset),
        ],
        [html.text("⏮")],
      ),
    ]),
    view_slider(
      "shape",
      "shape-slider",
      model.shape_slider,
      0,
      100,
      int.to_string(model.shape_slider),
      SetShapeSlider,
    ),
    view_slider(
      "speed",
      "speed-slider",
      model.speed,
      min_speed,
      max_speed,
      float.to_string(int.to_float(model.speed) /. 10.0) <> "×",
      SetSpeed,
    ),
  ])
}

fn view_slider(
  label: String,
  test_id: String,
  value: Int,
  min: Int,
  max: Int,
  shown: String,
  on_change: fn(String) -> Msg,
) -> Element(Msg) {
  html.label([attr.class("control-group slider")], [
    html.span([attr.class("control-label")], [html.text(label)]),
    html.input([
      attr.type_("range"),
      attr.attribute("data-test-id", test_id),
      attr.min(int.to_string(min)),
      attr.max(int.to_string(max)),
      attr.step("1"),
      attr.value(int.to_string(value)),
      event.on_input(on_change),
      event.on_change(on_change),
    ]),
    html.span([attr.class("control-value")], [html.text(shown)]),
  ])
}

// Keyed by select_version so that a new version replaces the element, which
// is how a cancelled "new drawing" choice goes back to showing current.
fn view_drawing_select(model: Model) -> Element(Msg) {
  let options =
    list.map(model.drawings, fn(d) {
      html.option([attr.value(d.0), attr.selected(d.0 == model.current)], d.0)
    })
  let select =
    html.select(
      [
        attr.class("drawing-select"),
        attr.attribute("data-test-id", "drawing-select"),
        event.on_change(SelectDrawing),
      ],
      list.append(options, [
        html.option([attr.value(new_drawing_value)], "new drawing"),
      ]),
    )
  keyed.div([attr.class("control-group")], [
    #(int.to_string(model.select_version), select),
  ])
}

fn view_error(model: Model) -> Element(Msg) {
  case model.error {
    None -> element.none()
    Some(msg) ->
      html.pre([attr.class("error"), attr.attribute("data-test-id", "error")], [
        html.text(msg),
      ])
  }
}

// The button that brings the code column back, overlaid on the top-left of the
// right pane. Nothing is rendered while the column is already showing (its own
// header holds the button that hides it).
fn view_reveal_code(model: Model) -> Element(Msg) {
  case model.code_open {
    True -> element.none()
    False ->
      html.button(
        [
          attr.class("icon-btn reveal-code"),
          attr.attribute("title", "Show code"),
          event.on_click(ToggleCode),
        ],
        [html.text("⟩")],
      )
  }
}

// ── Main ───────────────────────────────────────────────────────────────────────

pub fn main() -> Nil {
  let app = lustre.application(init, update, view)
  let assert Ok(_) = lustre.start(app, "#app", Nil)
  Nil
}
