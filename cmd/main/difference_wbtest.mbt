///|
fn test_input(source : String) -> @csv.CsvTable {
  match @csv.parse_csv(source) {
    Ok(table) => table
    Err(error) => abort(describe_csv_error(error))
  }
}

///|
test "field comparison aligns headers by name and rows by key" {
  let before = index_by_key(
    test_input("id,name,stock\n001,Blue,7\n002,Red,12\n"),
    "before.csv",
    "id",
  )
  let after = index_by_key(
    test_input("stock,id,name\n9,002,Red\n7,001,Blue\n"),
    "after.csv",
    "id",
  )
  let result = compare_tables(before, after)
  assert_true(result.added.is_empty())
  assert_true(result.removed.is_empty())
  assert_eq(result.changed.length(), 1)
  assert_eq(result.changed[0].key, "002")
  assert_eq(result.changed[0].changes.length(), 1)
  assert_eq(result.changed[0].changes[0].column, "stock")
  assert_eq(result.changed[0].changes[0].before, "12")
  assert_eq(result.changed[0].changes[0].after, "9")
}

///|
test "identifiers retain their exact spelling including leading zeros" {
  let before = index_by_key(test_input("id\n001\n"), "before.csv", "id")
  let after = index_by_key(test_input("id\n1\n"), "after.csv", "id")
  let result = compare_tables(before, after)
  assert_eq(result.added, ["1"])
  assert_eq(result.removed, ["001"])
  assert_true(result.changed.is_empty())
}

///|
test "quoted multiline records retain physical file lines in duplicate diagnostics" {
  let table = test_input("id,note\n1,\"first\nsecond\"\n1,duplicate\n")
  let result = Ok(index_by_key(table, "example.csv", "id")) catch {
    error => Err(error)
  }
  guard result is Err(InputError(message)) else {
    fail("duplicate identifier should be rejected")
  }
  assert_eq(
    message, "'example.csv': line 4 duplicates 'id' value \"1\" from line 2",
  )
}

///|
test "rejects a proposed CSV with a different header set" {
  let before = index_by_key(test_input("id,name\n1,Blue\n"), "before.csv", "id")
  let after = index_by_key(test_input("id,stock\n1,9\n"), "after.csv", "id")
  let result = Ok(compare_tables(before, after)) catch { error => Err(error) }
  guard result is Err(InputError(message)) else {
    fail("different header sets should be rejected")
  }
  assert_eq(message, "proposed CSV is missing column \"name\"")
}
