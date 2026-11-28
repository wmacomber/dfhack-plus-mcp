---
name: dfhack-unit-skills
description: Identify and discuss Dwarf Fortress skills and their tokens. Inspect, compare, rank, or change citizen skill ratings and experience. Use for Game Master requests such as making all dwarves Legendary miners or raising every citizen to at least Proficient swimming.
---

# Citizen skill management

Use nominal ratings for permanent skill comparisons and changes. Use effective ratings for current condition-adjusted ability. Skill rating and work assignment are separate.

## Change ratings

Requires `DFHACK_MCP_ACTUATORS=1`. The `skills` array can contain several distinct skills. Use one preview and one confirmation for the requested scope.

1. For a named dwarf, use `find_unit` with the name as `query` and `source: "live"` if supported. Check the match and call `set_unit_skills` with its `unit_id`. Ask if multiple plausible matches remain.
2. For multiple citizens, call `set_citizen_skills`. For the whole fort, pass `target: {kind: "all_citizens"}`. For a selected group, resolve live IDs and pass `target: {kind: "unit_ids", unit_ids: [...]}`.
3. Use `exact` for ?make Legendary? or ?set to Proficient?. Exact can lower a higher rating. Use `at_least` for ?at least Proficient? or ?raise to Proficient?. It preserves higher ratings. Ask when intent is ambiguous.
4. Preview by omitting `confirm_token`. Check targets, changes, and blocked counts. If `would_be_noop: true`, report the satisfied request and skip apply. If citizens block the batch, report why. Set `skip_blocked: true` only when the player authorizes skipping.
5. Replay identical arguments plus the single-use `confirm_token` when the preview matches the authorized request. Respect client approval prompts. If target drift invalidates the token, review a fresh preview.
6. For bulk apply, check `readback.verified`, `readback.unverified`, and `readback.skipped`. For a named unit, verify `readback.skills`. On partial failure, inspect `partial_changes` and `readback`. After a timeout, inspect live ratings before another write.

Whole-fort preview arguments for `set_citizen_skills`.

| Request                                       | Preview arguments                                                                                           |
| --------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| Make all dwarves Legendary miners             | `{"target":{"kind":"all_citizens"},"mode":"exact","skills":[{"skill":"MINING","level":"Legendary"}]}`       |
| Make all dwarves at least Proficient swimmers | `{"target":{"kind":"all_citizens"},"mode":"at_least","skills":[{"skill":"SWIMMING","level":"Proficient"}]}` |

Report changed, already satisfied, skipped, and unverified counts. The bulk tool checks every eligible citizen even when it returns only examples.

To undo at the player's request, call `undo.tool` with the complete `undo.args`, then confirm and verify. Bulk writes return `restore_citizen_skills`. When `undo.faithful` is false, restoring Dabbling leaves a formerly absent skill record present.

## Skill names and levels

Read [the skill token reference](references/skill_tokens.md) when discussing which skills exist or mapping a player’s wording to a skill for a read or write. Match against both the skill name and description. For example, Cooking uses `COOK`, and Engraving uses `ENGRAVE_STONE`.

Use uppercase `df.job_skill` tokens in tool calls. If a token is missing from the reference or DFHack rejects it, use the live enum lookup in `dfhack-lua-fundamentals` when available. The live enum takes precedence. If multiple skills still match the player’s wording, ask which they mean. If a token remains unverified, say so.

| Ratings | Actuator level strings in ascending order                                         |
| ------- | --------------------------------------------------------------------------------- |
| 0–4     | `Dabbling`, `Novice`, `Adequate`, `Competent`, `Skilled`                          |
| 5–9     | `Proficient`, `Talented`, `Adept`, `Expert`, `Professional`                       |
| 10–14   | `Accomplished`, `Great`, `Master`, `HighMaster`, `GrandMaster`                    |
| 15–20   | `Legendary`, `Legendary1`, `Legendary2`, `Legendary3`, `Legendary4`, `Legendary5` |

## Read skills

- Use `citizen(unit_id)` for notable skills. Its capped list omits some skills.
- For specified nominal ratings on one citizen, preview `set_unit_skills` with `mode: "at_least"` and `level: "Dabbling"` for each skill. Read `preview.skills[].current`. Omit the token throughout a read-only request. If the actuator is unavailable, read the ratings with Lua.
- For a complete skill list, effective proficiency, or population-wide comparisons, use read-only Lua. Iterate `u.status.current_soul.skills` for actual skill records and resolve tokens with `df.job_skill[s.id]`. A missing record and a present Dabbling record can both have nominal rating zero. Include untrained citizens as zero in all-citizen averages.
- `dfhack.units.getNominalSkill(u, skill)` gives nominal rating. `dfhack.units.getEffectiveSkill(u, skill)` gives effective rating. `dfhack.units.getExperience(u, skill)` gives level-local XP. Pass `true` as the third argument for cumulative XP.

## Legacy Lua writes

On older servers that lack `set_unit_skills`, use this path only with player authorization for raw Lua writes and an available `run_lua` tool. On the current server, use the actuator gate for skill writes. Honor blocked previews and rejected confirmations.

Read the target rating first, verify the unit is an eligible citizen with a current soul, and skip satisfied targets. For `at_least`, skip ratings at or above target. For a change, call `modtools/skill-change` with the skill token string and numeric level. Example for Expert Mining on a resolved unit object `u`:

```lua
local output, result = dfhack.run_command_silent({'modtools/skill-change', '--unit', tostring(u.id), '--skill', 'MINING', '--mode', 'set', '--granularity', 'level', '--value', '8', '--loud'}); print(output); print('Result:', result)
```

Read back the nominal rating after execution, including after errors. Raw Lua has no built-in preview or undo.
