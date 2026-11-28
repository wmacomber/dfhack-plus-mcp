---
tool: set_unit_skills
tier: actuator
gated: actuator
source: src/tools/unitSkills.ts
lua: src/dfhack-queries/mcp_unitSkills.lua
tags: [dfhack-mcp/tool]
---

# set_unit_skills

> Set multiple nominal job-skill ratings on one fort citizen in one confirmed operation.

## Purpose

Replaces repeated `run_lua` calls for requests such as making one dwarf Legendary in masonry and stone carving. Execute-never-decide: caller supplies citizen, canonical skill tokens, target levels, and whether targets are exact or minimums. Tool changes no work-detail membership, profession, rust, attributes, equipment, or other unit state.

## Parameters

| Name            | Type                           | Required | Description                                                                 |
| --------------- | ------------------------------ | -------: | --------------------------------------------------------------------------- |
| `unit_id`       | integer, coerced, non-negative |      Yes | Fort citizen ID from `find_unit` or `citizen`.                              |
| `mode`          | `exact \| at_least`            |      Yes | `exact` raises or lowers to target; `at_least` preserves higher ratings.    |
| `skills`        | `{skill, level}[]`             |      Yes | Non-empty batch. Tokens must be unique canonical `df.job_skill` names.      |
| `confirm_token` | string                         |       No | Omit for preview; return token unchanged with identical arguments to apply. |

`level` accepts DF enum names: `Dabbling`, `Novice`, `Adequate`, `Competent`, `Skilled`, `Proficient`, `Talented`, `Adept`, `Expert`, `Professional`, `Accomplished`, `Great`, `Master`, `HighMaster`, `GrandMaster`, `Legendary`, and `Legendary1` through `Legendary5`.

## Returns

Dry-run returns shared actuator envelope. `preview` contains `unit_id`, `unit_name`, `mode`, and sorted `skills[]`. Each row reports:

- `skill`
- `current`: `present`, `rating`, `level`, `experience`, and optional `rusty`
- `requested`: target `rating` and `level`
- `result`: resulting `rating` and `level`
- `would_change`

Batch already satisfied returns `would_be_noop: true`. Unknown/duplicate tokens, invalid unit state, non-citizens, soul-less citizens, and unsupported current ratings return `blocked` with no token.

Apply returns changed rows, requested-skill readback, and `undo`:

```json
{
  "tool": "set_unit_skills",
  "args": {
    "unit_id": 123,
    "mode": "exact",
    "skills": [
      { "skill": "MASONRY", "level": "Skilled" },
      { "skill": "CARVE_STONE", "level": "Dabbling" }
    ]
  },
  "faithful": false,
  "note": "a formerly absent skill can return to Dabbling but its skill record remains present"
}
```

## Caveats and implementation notes

- Registered only under `DFHACK_MCP_ACTUATORS`.
- Signature covers requested tokens' record presence and rating. XP or rust drift does not void token because operation neither controls nor writes those fields.
- Lua validates whole batch before mutation, then invokes DFHack's `modtools/skill-change --mode set --granularity level` once per changed skill inside one RPC call.
- DFHack's command changes `rating` but preserves `experience` on an existing record. Missing skills get a new `df.unit_skill` record. Therefore undo restores prior ratings and XP for existing skills, but cannot restore true absence: setting back to `Dabbling` leaves a zero-rated record. `undo.faithful` reports this distinction.
- Ratings outside DF's named 0-20 range block changes. This preserves representable undo arguments instead of silently losing a nonstandard prior rating.
- Unexpected command failure reports `partial_changes` and current requested-skill `readback`. Inspect before retrying.

## Related

- [set_citizen_skills](set_citizen_skills.md) - apply shared ratings across all citizens or selected roster IDs.

- [find_unit](find_unit.md) - resolve player-facing name to citizen ID.
- [citizen](citizen.md) - read broader citizen dossier and notable skills.
- [assign_work_detail](assign_work_detail.md) - separate labor-assignment operation.
- [run_lua](run_lua.md) - developer fallback when this curated actuator is unavailable.
