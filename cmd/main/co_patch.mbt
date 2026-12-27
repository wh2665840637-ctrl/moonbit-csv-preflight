///|
#derive(ToJson)
priv struct JointCell {
  key : String
  column : String
  base : String
  current : String
  first : String?
  second : String?
  first_line : Int32?
  second_line : Int32?
  decision : String
}

///|
#derive(ToJson)
priv struct JointReport {
  status : String
  would_apply_cells : Int32
  already_applied_cells : Int32
  cells : Array[JointCell]
  first_conflicts : Array[PatchConflict]
  second_conflicts : Array[PatchConflict]
}

///|
// Both patches see the same live snapshot. Never roll one into the other's input.
fn joint_plan(
  key : String,
  base : KeyedCsv,
  current : KeyedCsv,
  first : KeyedCsv,
  second : KeyedCsv,
) -> JointReport raise InputError {
  let left = plan_patch(key, base, current, first, audit=true)
  let right = plan_patch(key, base, current, second, audit=true)
  let cells : Array[JointCell] = []
  let positions : Map[String, Map[String, Int32]] = Map([])
  for side, plan in [left, right] {
    for edit in plan.audit_entries {
      let columns = match positions.get(edit.key) {
        Some(found) => found
        None => {
          let fresh = Map([])
          positions[edit.key] = fresh
          fresh
        }
      }
      if columns.get(edit.column) is Some(i) {
        let prior = cells[i]
        cells[i] = {
          ..prior,
          second: Some(edit.proposed),
          second_line: Some(edit.patch_line),
          decision: if prior.first == Some(edit.proposed) {
            prior.decision
          } else {
            "patch_disagreement"
          },
        }
      } else {
        columns[edit.column] = cells.length()
        cells.push({
          key: edit.key,
          column: edit.column,
          base: edit.base,
          current: edit.current,
          first: if side == 0 {
            Some(edit.proposed)
          } else {
            None
          },
          second: if side == 1 {
            Some(edit.proposed)
          } else {
            None
          },
          first_line: if side == 0 {
            Some(edit.patch_line)
          } else {
            None
          },
          second_line: if side == 1 {
            Some(edit.patch_line)
          } else {
            None
          },
          decision: edit.decision,
        })
      }
    }
  }
  let mut blocked = !left.conflicts.is_empty() || !right.conflicts.is_empty()
  let mut pending = 0
  let mut applied = 0
  for cell in cells {
    match cell.decision {
      "compatible" => pending += 1
      "already_applied" => applied += 1
      _ => blocked = true
    }
  }
  {
    status: if blocked {
      "blocked"
    } else {
      "ready"
    },
    would_apply_cells: if blocked {
      0
    } else {
      pending
    },
    already_applied_cells: applied,
    cells,
    first_conflicts: left.conflicts,
    second_conflicts: right.conflicts,
  }
}

///|
fn report_joint(
  current : KeyedCsv,
  report : JointReport,
  audit : Bool,
  json : Bool,
  output : String?,
) -> Unit raise InputError {
  let blocked = report.status == "blocked"
  if audit {
    println(@json.ToJson::to_json(report).stringify())
  } else if blocked {
    if json {
      println(
        Json::object(
          Map([
            ("audit", @json.ToJson::to_json(report)),
            ("applied_cells", Json::number(0)),
            ("csv", Json::null()),
          ]),
        ).stringify(),
      )
    } else {
      print_stderr(@json.ToJson::to_json(report).stringify())
    }
  } else {
    let staged : Map[Int32, Array[String]] = Map([])
    for cell in report.cells {
      if cell.decision == "compatible" {
        let i = current.positions[cell.key]
        if !staged.contains(i) {
          staged[i] = current.table.rows[i].cells.copy()
        }
        let proposal = match (cell.first, cell.second) {
          (Some(value), _) | (_, Some(value)) => value
          _ => raise InputError("joint edit has no proposed value")
        }
        guard current.table.column_index(cell.column) is Some(col) else {
          raise InputError("joint edit has an unknown column")
        }
        staged[i][col] = proposal
      }
    }
    report_patch(
      {
        compatible_cells: report.would_apply_cells,
        already_applied_cells: report.already_applied_cells,
        conflicts: [],
        audit_entries: [],
        csv: Some(render_merged(current, staged)),
      },
      json,
      output,
    )
  }
  if blocked {
    set_exit_status(3)
  }
}
