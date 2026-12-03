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
