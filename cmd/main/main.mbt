///|
fn command() -> @argparse.Command {
  @argparse.Command(
    "moonbit-csv-preflight",
    about="Preview changes before importing a new CSV file.",
    version="0.1.0-dev",
    arg_required_else_help=true,
    positionals=[
      @argparse.PositionArg(
        "before",
        about="Path to the current CSV file.",
        num_args=@argparse.ValueRange::single(),
      ),
      @argparse.PositionArg(
        "after",
        about="Path to the proposed CSV file.",
        num_args=@argparse.ValueRange::single(),
      ),
    ],
  )
}

///|
fn main {
  let program = command()
  // Node argv begins with the Node executable and the generated script path.
  match program.parse_outcome(argv=@env.args()[2:]) {
    Parsed(matches) => {
      guard matches.values
        is { "before": [before_path], "after": [after_path], .. } else {
        println("Error: provide both a current CSV and a proposed CSV.")
        @env.exit(2)
      }
      try {
        let before = read_csv(before_path)
        let after = read_csv(after_path)
        println(
          "Before: \{before_path} (\{before.rows.length()} rows, \{before.headers.length()} columns)",
        )
        println(
          "After:  \{after_path} (\{after.rows.length()} rows, \{after.headers.length()} columns)",
        )
      } catch {
        InputError(message) => {
          println("Error: \{message}")
          @env.exit(2)
        }
      }
    }
    Help(message) | Version(message) => println(message)
    Failed(error) => {
      println(error.to_string())
      @env.exit(2)
    }
  }
}
