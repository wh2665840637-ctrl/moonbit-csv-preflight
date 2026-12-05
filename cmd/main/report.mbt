///|
fn render_report(key : String, difference : TableDifference) -> String {
  let lines = [
    "Key: \{Json::string(key).stringify()}",
    "Summary: \{difference.added.length()} added, \{difference.removed.length()} removed, \{difference.changed.length()} modified",
  ]
  for value in difference.added {
    lines.push("ADDED \{Json::string(value).stringify()}")
  }
  for value in difference.removed {
    lines.push("REMOVED \{Json::string(value).stringify()}")
  }
  for row in difference.changed {
    lines.push("MODIFIED \{Json::string(row.key).stringify()}")
    for change in row.changes {
      let column = Json::string(change.column).stringify()
      let before = Json::string(change.before).stringify()
      let after = Json::string(change.after).stringify()
      lines.push("  \{column}: \{before} -> \{after}")
    }
  }
  lines.join("\n")
}

///|
fn render_json_report(
  key : String,
  difference : TableDifference,
  blocked : Bool,
) -> String {
  let summary = Json::object(
    Map([
      ("added", Json::number(difference.added.length().to_double())),
      ("removed", Json::number(difference.removed.length().to_double())),
      ("modified", Json::number(difference.changed.length().to_double())),
    ]),
  )
  let modified = difference.changed.map(row => {
    let changes = row.changes.map(change => {
      Json::object(
        Map([
          ("column", Json::string(change.column)),
          ("before", Json::string(change.before)),
          ("after", Json::string(change.after)),
        ]),
      )
    })
    Json::object(
      Map([("key", Json::string(row.key)), ("changes", Json::array(changes))]),
    )
  })
  Json::object(
    Map([
      ("key", Json::string(key)),
      ("status", Json::string(if blocked { "blocked" } else { "ok" })),
      (
        "blocking_rule",
        if blocked {
          Json::string("forbid-delete")
        } else {
          Json::null()
        },
      ),
      ("summary", summary),
      ("added", Json::array(difference.added.map(Json::string))),
      ("removed", Json::array(difference.removed.map(Json::string))),
      ("modified", Json::array(modified)),
    ]),
  ).stringify()
}

///|
fn report_snapshot(
  key : String,
  difference : TableDifference,
  forbid_delete : Bool,
  json : Bool,
) -> Unit {
  let blocked = forbid_delete && !difference.removed.is_empty()
  if json {
    println(render_json_report(key, difference, blocked))
  } else {
    println(render_report(key, difference))
    if blocked {
      println(
        "BLOCKED: --forbid-delete prevents removing \{difference.removed.length()} record(s).",
      )
    }
  }
  if blocked {
    set_exit_status(3)
  }
}
