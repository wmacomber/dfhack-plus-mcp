---
tool: set_citizen_skills
tier: actuator
gated: actuator
source: src/tools/citizenSkills.ts
lua: src/dfhack-queries/mcp_citizenSkills.lua
---

# set_citizen_skills

Apply one list of nominal skill ratings across the live fortress or a chosen group. Requires `DFHACK_MCP_ACTUATORS=1`.

| Parameter       | Meaning                                                                                                                                                      |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `target`        | `{kind: "all_citizens"}` resolves the live fortress roster. `{kind: "unit_ids", unit_ids: [...]}` targets unique live citizen IDs.                           |
| `mode`          | `exact` can raise or lower. `at_least` preserves ratings above the target.                                                                                   |
| `skills`        | Nonempty array of unique canonical `{skill, level}` targets. See [set_unit_skills](set_unit_skills.md) for valid level names.                                |
| `skip_blocked`  | Optional boolean, default `false`. When enabled, skip ineligible citizens if at least one remains eligible. Invalid request arguments still block the batch. |
| `confirm_token` | Omit for preview. Replay identical arguments with the single-use token to apply.                                                                             |

```json
{
  "target": { "kind": "all_citizens" },
  "mode": "at_least",
  "skills": [{ "skill": "SWIMMING", "level": "Proficient" }]
}
```

Preview reports counts for targeted, eligible, already satisfied, blocked, skipped, and would-change citizens, with up to 20 change examples and 20 blocked examples. Citizens outside the live roster, behind fog of war, without a current soul, or requiring a change from a rating that cannot be restored are blocked. Hidden citizen IDs are omitted from samples. A fully satisfied batch returns `would_be_noop: true`.

Confirmation checks the fort, resolved target IDs, eligibility, and requested ratings and record presence. The writing RPC repeats this check immediately before writes. Whole-fort roster drift invalidates its token. XP, rust, and unrelated skills do not invalidate it. It uses the same DFHack skill command as the single-citizen actuator.

Apply processes units and skills in sorted order. `changes` reports affected unit and skill counts. `readback` verifies every eligible citizen and reports totals and examples, including mismatches. Each example list is capped at 20. Complete `undo.args` go to [restore_citizen_skills](restore_citizen_skills.md). Restore preserves ratings and XP on existing records. Previously absent skills can be returned to Dabbling with their record still present, reported as `undo.faithful: false`.

A command failure stops subsequent writes. The tool reports `SCRIPT_ERROR`, `partial_changes`, readback, and restore arguments for observed changes. On timeout, inspect live ratings before issuing another write.
