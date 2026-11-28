---
tool: restore_citizen_skills
tier: actuator
gated: actuator
source: src/tools/citizenSkills.ts
lua: src/dfhack-queries/mcp_citizenSkills.lua
---

# restore_citizen_skills

Restore different nominal skill ratings across multiple citizens in a single confirmed operation. Requires `DFHACK_MCP_ACTUATORS=1`.

Copy `fort_key` and `units` verbatim from `undo.args` returned by [set_citizen_skills](set_citizen_skills.md) or a previous restore. Each unit has a unique `unit_id` and a nonempty `skills` list of unique `{skill, level}` entries. Preview first. Then pass the same arguments with the returned `confirm_token`.

The restore payload is bound to the original save folder, site, and civilization. The preview checks current eligibility for every unit and uses exact ratings. If any citizen is blocked or the fort differs, the batch is blocked. Apply uses the bulk tool's readback and partial-failure contract. A successful restore can return another undo payload for its observed changes.

Restore sets ratings. A skill absent before the original write remains present at Dabbling after restore. The original apply reports that limit as `undo.faithful: false`.
