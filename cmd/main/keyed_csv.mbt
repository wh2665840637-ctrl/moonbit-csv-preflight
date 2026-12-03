///|
priv struct KeyedCsv {
  table : @csv.CsvTable
  key_index : Int32
  positions : Map[String, Int32]
}

///|
fn index_by_key(
  table : @csv.CsvTable,
  path : String,
  key : String,
) -> KeyedCsv raise InputError {
  let key_index = key_column(table, path, key)
  let positions : Map[String, Int32] = Map([])
  for index, row in table.rows {
    let value = row.cells[key_index]
    if value.trim().is_empty() {
      raise InputError(
        "'\{path}': line \{row.line} has an empty value in '\{key}'",
      )
    }
    if positions.get(value) is Some(first) {
      let first_line = table.rows[first].line
      raise InputError(
        "'\{path}': line \{row.line} duplicates '\{key}' value \{Json::string(value).stringify()} from line \{first_line}",
      )
    }
    positions[value] = index
  }
  { table, key_index, positions, }
}
