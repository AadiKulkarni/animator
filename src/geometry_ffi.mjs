// The trigonometry behind render.gleam, which gleam_stdlib doesn't provide.

export function cosDegrees(degrees) {
  return Math.cos((degrees * Math.PI) / 180);
}

export function sinDegrees(degrees) {
  return Math.sin((degrees * Math.PI) / 180);
}
