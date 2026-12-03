///|
fn command() -> @argparse.Command {
  @argparse.Command(
    "moonbit-csv-preflight",
    about="Preview changes before importing a new CSV file.",
    version="0.1.0-dev",
  )
}

///|
fn main {
  let program = command()
  match program.parse_outcome(argv=@env.args()[1:]) {
    Parsed(_) => println(program.render_help())
    Help(message) | Version(message) => println(message)
    Failed(error) => {
      println(error.to_string())
      @env.exit(2)
    }
  }
}
