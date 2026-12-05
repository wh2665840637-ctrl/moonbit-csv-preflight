///|
priv struct TableDifference {
  added : Array[String]
  removed : Array[String]
  changed : Array[ChangedRow]
}

///|
priv struct ChangedRow {
  key : String
  changes : Array[FieldChange]
}

///|
priv struct FieldChange {
  column : String
  before : String
  after : String
}

///|
fn keys_missing_from(source : KeyedCsv, other : KeyedCsv) -> Array[String] {
  let keys = []
  for row in source.table.rows {
    let key = row.cells[source.key_index]
    if !other.positions.contains(key) {
      keys.push(key)
    }
  }
  keys
}

///|
fn align_columns(
  before : @csv.CsvTable,
  after : @csv.CsvTable,
  side~ : String = "proposed CSV",
) -> Array[Int32] raise InputError {
  let after_positions = []
  for column in before.headers {
    guard after.column_index(column) is Some(index) else {
      raise InputError(
        "\{side} is missing column \{Json::string(column).stringify()}",
      )
    }
    after_positions.push(index)
  }
  if before.headers.length() != after.headers.length() {
    let added = after.headers.filter(column => {
      before.column_index(column) is None
    })
    let names = added.map(column => Json::string(column).stringify()).join(", ")
    raise InputError("\{side} has extra columns: \{names}")
  }
  after_positions
}

///|
fn changed_rows(
  before : KeyedCsv,
  after : KeyedCsv,
  after_positions : Array[Int32],
) -> Array[ChangedRow] {
  let changed = []
  for old_row in before.table.rows {
    let key = old_row.cells[before.key_index]
    guard after.positions.get(key) is Some(new_position) else { continue }
    let new_row = after.table.rows[new_position]
    let changes = []
    for index, column in before.table.headers {
      let old_value = old_row.cells[index]
      let new_value = new_row.cells[after_positions[index]]
      if old_value != new_value {
        changes.push({ column, before: old_value, after: new_value, })
      }
    }
    if !changes.is_empty() {
      changed.push({ key, changes, })
    }
  }
  changed
}

///|
fn compare_tables(
  before : KeyedCsv,
  after : KeyedCsv,
) -> TableDifference raise InputError {
  let after_positions = align_columns(before.table, after.table)
  {
    added: keys_missing_from(after, before),
    removed: keys_missing_from(before, after),
    changed: changed_rows(before, after, after_positions),
  }
}
