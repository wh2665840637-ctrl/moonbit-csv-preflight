///|
fn plan_from_text(
  baseline : String,
  live : String,
  patch : String,
  audit~ : Bool,
) -> PatchPlan raise InputError {
  plan_patch(
    "id",
    index_by_key(test_input(baseline), "baseline.csv", "id"),
    index_by_key(test_input(live), "live.csv", "id"),
    index_by_key(test_input(patch), "patch.csv", "id"),
    audit~,
  )
}

///|
test "merge preserves a concurrent edit and live column order on the same row" {
  let plan = plan_from_text(
    "id,price,stock,note\n001,10,9,old\n",
    "stock,id,note,price\n8,001,old,10\n",
    "note,price,id,stock\n,12,001,9\n",
    audit=false,
  )
  assert_eq(plan.compatible_cells, 2)
  assert_true(plan.conflicts.is_empty())
  assert_eq(
    plan.csv,
    Some("\"stock\",\"id\",\"note\",\"price\"\n\"8\",\"001\",\"\",\"12\"\n"),
  )
}

///|
test "one conflicting row cancels staged edits without changing live input" {
  let base = index_by_key(test_input("id,x\n1,a\n2,b\n"), "base", "id")
  let live = index_by_key(test_input("id,x\n1,a\n2,d\n"), "live", "id")
  let patch = index_by_key(test_input("id,x\n1,z\n2,c\n"), "patch", "id")
  let plan = plan_patch("id", base, live, patch, audit=false)
  assert_eq(plan.compatible_cells, 1)
  assert_eq(plan.conflicts.length(), 1)
  assert_eq(plan.conflicts[0].key, "2")
  assert_eq(plan.conflicts[0].code, "concurrent_edit")
  assert_eq(plan.csv, None)
  assert_eq(live.table.rows[0].cells[1], "a")
}

///|
test "audit separates already applied edits from missing and unknown keys" {
  let plan = plan_from_text(
    "id,x\n1,a\n2,b\n",
    "id,x\n1,c\n",
    "id,x\n1,c\n2,d\n3,e\n",
    audit=true,
  )
  assert_eq(plan.csv, None)
  assert_eq(plan.compatible_cells, 0)
  assert_eq(plan.already_applied_cells, 1)
  assert_eq(plan.audit_entries.length(), 1)
  assert_eq(plan.audit_entries[0].decision, "already_applied")
  assert_eq(plan.conflicts.length(), 2)
  assert_eq(plan.conflicts[0].code, "key_missing_from_current")
  assert_eq(plan.conflicts[1].code, "key_not_in_base")
}

///|
test "joint import matches a set of independent proposals for all 81 single-field inputs" {
  fn sheet(v : String) -> KeyedCsv raise InputError {
    index_by_key(test_input("id,x\n1,\{v}\n"), "input", "id")
  }
  let values = ["a", "b", "c"]
  let mut cases = 0
  for base in values {
    for live in values {
      for a in values {
        for b in values {
          let proposals : Set[String] = Set([])
          for v in [a, b] {
            if v != base {
              proposals.insert(v)
            }
          }
          let result = joint_plan(
            "id",
            sheet(base),
            sheet(live),
            sheet(a),
            sheet(b),
          )
          let blocked = proposals.length() > 1 ||
            (
              proposals.length() == 1 &&
              live != base &&
              !proposals.contains(live)
            )
          assert_eq(result.status, if blocked { "blocked" } else { "ready" })
          assert_eq(
            result.cells.length(),
            if proposals.is_empty() {
              0
            } else {
              1
            },
          )
          assert_eq(
            result.would_apply_cells,
            if !blocked && proposals.length() == 1 && live == base {
              1
            } else {
              0
            },
          )
          assert_eq(
            result.already_applied_cells,
            if proposals.length() == 1 && proposals.contains(live) {
              1
            } else {
              0
            },
          )
          cases += 1
        }
      }
    }
  }
  assert_eq(cases, 81)
}
