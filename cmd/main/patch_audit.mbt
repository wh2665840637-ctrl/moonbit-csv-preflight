///|
#derive(ToJson)
priv struct PatchAuditEntry {
  key : String
  column : String
  baseline_line : Int32
  current_line : Int32
  patch_line : Int32
  base : String
  current : String
  proposed : String
  decision : String
}

///|
fn report_patch_audit(plan : PatchPlan) -> Unit {
  let blocked = !plan.conflicts.is_empty()
  // Compatible edits in a blocked batch are included for review only.
  let would_apply_cells = if blocked { 0 } else { plan.compatible_cells }
  println(
    Json::object(
      Map([
        ("status", Json::string(if blocked { "blocked" } else { "ready" })),
        ("compatible_cells", Json::number(plan.compatible_cells.to_double())),
        ("would_apply_cells", Json::number(would_apply_cells.to_double())),
        (
          "already_applied_cells",
          Json::number(plan.already_applied_cells.to_double()),
        ),
        ("conflicts", @json.ToJson::to_json(plan.conflicts)),
        ("edits", @json.ToJson::to_json(plan.audit_entries)),
      ]),
    ).stringify(),
  )
  if blocked {
    set_exit_status(3)
  }
}
