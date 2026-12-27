///|
fn command() -> @argparse.Command {
  @argparse.Command(
    "moonbit-csv-preflight",
    about="Compare CSV snapshots or merge a partial update against its baseline.",
    version="0.6.0",
    arg_required_else_help=true,
    flags=[
      @argparse.FlagArg(
        "forbid-delete",
        about="Exit with status 3 when records would be removed.",
      ),
      @argparse.FlagArg("json", about="Write the result as one JSON document."),
      @argparse.FlagArg(
        "audit",
        about="Report per-field merge decisions as JSON without generating CSV (requires --base).",
      ),
    ],
    options=[
      @argparse.OptionArg(
        "key",
        about="Name of the column used to match records (default: id).",
        default_values=["id"],
      ),
      @argparse.OptionArg(
        "base",
        about="Original CSV before editing. With this option, the two positional files are the current CSV and the patch CSV.",
      ),
      @argparse.OptionArg(
        "co-patch",
        about="Second partial patch against the same baseline. Reject competing edits atomically (requires --base).",
      ),
      @argparse.OptionArg(
        "output",
        about="Write the merged UTF-8 CSV to a new file (requires --base).",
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
        about="Path to the proposed CSV snapshot or partial patch.",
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
        return report_error(
          "Error: provide both a current CSV and a proposed CSV.",
        )
      }
      try {
        let forbid_delete = matches.flags.get("forbid-delete").unwrap_or(false)
        let json = matches.flags.get("json").unwrap_or(false)
        let audit = matches.flags.get("audit").unwrap_or(false)
        let base = match matches.values.get("base") {
          Some([path]) => Some(path)
          _ => None
        }
        let output = match matches.values.get("output") {
          Some([path]) => Some(path)
          _ => None
        }
        if audit && base is None {
          raise InputError("--audit requires --base")
        }
        if output is Some(_) && base is None {
          raise InputError("--output requires --base")
        }
        if audit && output is Some(_) {
          raise InputError("--audit cannot be used with --output")
        }
        let extra = match matches.values.get("co-patch") {
          Some([path]) => Some(path)
          None => None
          _ => raise InputError("provide exactly one --co-patch path")
        }
        if extra is Some(_) && base is None {
          raise InputError("--co-patch requires --base")
        }
        let before = index_by_key(read_csv(before_path), before_path, key)
        let after = index_by_key(read_csv(after_path), after_path, key)
        if base is Some(base_path) {
          if forbid_delete {
            raise InputError(
              "--forbid-delete applies to snapshot comparison only",
            )
          }
          let base = index_by_key(read_csv(base_path), base_path, key)
          if extra is Some(other_path) {
            let other = index_by_key(read_csv(other_path), other_path, key)
            let joint = joint_plan(key, base, before, after, other)
            return report_joint(before, joint, audit, json, output)
          }
          let plan = plan_patch(key, base, before, after, audit~)
          if audit {
            report_patch_audit(plan)
          } else {
            report_patch(plan, json, output)
          }
        } else {
          report_snapshot(
            key,
            compare_tables(before, after),
            forbid_delete,
            json,
          )
        }
      } catch {
        InputError(message) => report_error("Error: \{message}")
      }
    }
    Help(message) | Version(message) => println(message)
    Failed(error) => report_error(error.to_string())
  }
}

///|
fn report_error(message : String) -> Unit {
  print_stderr(message)
  set_exit_status(2)
}

///|
extern "js" fn print_stderr(message : String) -> Unit =
  #| (message) => { console.error(message); }

///|
// Let Node flush redirected output before it exits with the requested status.
extern "js" fn set_exit_status(status : Int32) -> Unit =
  #| (status) => { process.exitCode = status; }
