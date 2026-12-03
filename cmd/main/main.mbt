///|
fn command() -> @argparse.Command {
  @argparse.Command(
    "moonbit-csv-preflight",
    about="Preview changes before importing a new CSV file.",
    version="0.1.0-dev",
    arg_required_else_help=true,
    flags=[
      @argparse.FlagArg(
        "forbid-delete",
        about="Exit with status 3 when records would be removed.",
      ),
    ],
    options=[
      @argparse.OptionArg(
        "key",
        about="Name of the column used to match records (default: id).",
        default_values=["id"],
      ),
    ],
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
        is { "before": [before_path], "after": [after_path], "key": [key], .. } else {
        println("Error: provide both a current CSV and a proposed CSV.")
        @env.exit(2)
      }
      try {
        let before = index_by_key(read_csv(before_path), before_path, key)
        let after = index_by_key(read_csv(after_path), after_path, key)
        let difference = compare_tables(before, after)
        println(render_report(key, difference))
        if matches.flags.get("forbid-delete").unwrap_or(false) &&
          !difference.removed.is_empty() {
          println(
            "BLOCKED: --forbid-delete prevents removing \{difference.removed.length()} record(s).",
          )
          @env.exit(3)
        }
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
