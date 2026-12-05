///|
#derive(ToJson)
priv struct PatchConflict {
  code : String
  key : String
  patch_line : Int32
  column : String?
  base : String?
  current : String?
  proposed : String?
}

///|
priv struct PatchPlan {
  applied_cells : Int32
  already_applied_cells : Int32
  conflicts : Array[PatchConflict]
  csv : String?
}

///|
fn write_csv_row(builder : StringBuilder, cells : Array[String]) -> Unit {
  for index, cell in cells {
    if index > 0 {
      builder.write_char(',')
    }
    builder.write_char('"')
    builder.write_string(cell.replace_all(old="\"", new="\"\""))
    builder.write_char('"')
  }
  builder.write_char('\n')
}

///|
fn index_patch_columns(
  patch : KeyedCsv,
  base : KeyedCsv,
) -> Array[Int32] raise InputError {
  if patch.table.headers.length() < 2 {
    raise InputError("patch CSV must include at least one editable column")
  }
  patch.table.headers.map(column => {
    match base.table.column_index(column) {
      Some(index) => index
      None =>
        raise InputError(
          "patch CSV has an unknown column \{Json::string(column).stringify()}",
        )
    }
  })
}

///|
fn plan_patch(
  key_column : String,
  base : KeyedCsv,
  current : KeyedCsv,
  patch : KeyedCsv,
) -> PatchPlan raise InputError {
  let current_columns = align_columns(
    base.table,
    current.table,
    side="current CSV",
  )
  let patch_columns = index_patch_columns(patch, base)
  let target_columns : Map[String, Int32] = Map([])
  for index, column in patch.table.headers {
    target_columns[column] = current_columns[patch_columns[index]]
  }

  let base_projection = StringBuilder()
  let patch_projection = StringBuilder()
  write_csv_row(base_projection, patch.table.headers)
  write_csv_row(patch_projection, patch.table.headers)
  let conflicts : Array[PatchConflict] = []
  for row in patch.table.rows {
    let key = row.cells[patch.key_index]
    let base_position = base.positions.get(key)
    if base_position is Some(position) && current.positions.contains(key) {
      let values = base.table.rows[position].cells
      write_csv_row(base_projection, patch_columns.map(index => values[index]))
      write_csv_row(patch_projection, row.cells)
    } else {
      conflicts.push({
        code: if base_position is None {
          "key_not_in_base"
        } else {
          "key_missing_from_current"
        },
        key,
        patch_line: row.line,
        column: None,
        base: None,
        current: None,
        proposed: None,
      })
    }
  }

  // MoonRow compares exactly the rows and columns named by the patch. Our rules
  // then resolve those edits against the independently exported current CSV.
  let edits = @moonrow.compare_csv(
    base_projection.to_string(),
    patch_projection.to_string(),
    { keys: [key_column], ignore: [], },
  ) catch {
    MoonRowError(diagnostic) =>
      raise InputError(
        "cannot compare patch projection with MoonRow (\{diagnostic.code}): \{diagnostic.message}",
      )
  }
  let staged : Map[Int32, Array[String]] = Map([])
  let mut applied_cells = 0
  let mut already_applied_cells = 0
  for row in edits.changed {
    let key = row.key[0]
    let position = current.positions[key]
    let live = current.table.rows[position].cells
    for edit in row.changes {
      let column = target_columns[edit.column]
      let value = live[column]
      if value == edit.after {
        already_applied_cells += 1
      } else if value == edit.before {
        let updated = match staged.get(position) {
          Some(cells) => cells
          None => {
            let cells = live.copy()
            staged[position] = cells
            cells
          }
        }
        updated[column] = edit.after
        applied_cells += 1
      } else {
        conflicts.push({
          code: "concurrent_edit",
          key,
          patch_line: patch.table.rows[patch.positions[key]].line,
          column: Some(edit.column),
          base: Some(edit.before),
          current: Some(value),
          proposed: Some(edit.after),
        })
      }
    }
  }
  if !conflicts.is_empty() {
    return { applied_cells: 0, already_applied_cells, conflicts, csv: None, }
  }

  let merged = StringBuilder()
  write_csv_row(merged, current.table.headers)
  for position, row in current.table.rows {
    write_csv_row(merged, staged.get(position).unwrap_or(row.cells))
  }
  {
    applied_cells,
    already_applied_cells,
    conflicts,
    csv: Some(merged.to_string()),
  }
}

///|
fn report_patch(
  plan : PatchPlan,
  json : Bool,
  output : String?,
) -> Unit raise InputError {
  if (plan.csv, output) is (Some(csv), Some(path)) {
    save_merged_csv(path, csv)
  }
  if json {
    println(
      Json::object(
        Map([
          ("applied_cells", Json::number(plan.applied_cells.to_double())),
          (
            "already_applied_cells",
            Json::number(plan.already_applied_cells.to_double()),
          ),
          (
            "conflicts",
            Json::array(
              plan.conflicts.map(conflict => @json.ToJson::to_json(conflict)),
            ),
          ),
          ("csv", plan.csv.map(Json::string).unwrap_or(Json::null())),
        ]),
      ).stringify(),
    )
  } else if plan.csv is Some(csv) {
    match output {
      Some(path) => println("Saved CSV to \{Json::string(path).stringify()}")
      None => write_stdout(csv)
    }
  } else {
    for conflict in plan.conflicts {
      print_stderr(@json.ToJson::to_json(conflict).stringify())
    }
  }
  if plan.csv is None {
    set_exit_status(3)
  }
}

///|
extern "js" fn write_stdout(output : String) -> Unit =
  #| (output) => { process.stdout.write(output); }
