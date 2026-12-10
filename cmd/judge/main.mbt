///|
/// Thin CLI demo entry point. Not a game — just verifies the package graph wires up.
/// Step 4 will make it read a chart JSON file and print judgement results.
fn main {
  println("MoonBeat Core scaffold OK")
  println(@core.chart_placeholder() && @parse.parse_placeholder() && @time.beat_placeholder())
}
