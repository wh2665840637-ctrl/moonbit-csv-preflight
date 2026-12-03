///|
priv struct TableDifference {
  added : Array[String]
  removed : Array[String]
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
fn compare_tables(before : KeyedCsv, after : KeyedCsv) -> TableDifference {
  {
    added: keys_missing_from(after, before),
    removed: keys_missing_from(before, after),
  }
}
