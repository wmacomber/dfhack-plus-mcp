---
tool: list_citizens
tier: sensor
gated: none
source: src/tools/listCitizens.ts
lua: src/dfhack-queries/mcp_listCitizens.lua
---

# list_citizens

Read the live, visible fortress roster in ascending unit-ID order. Use the returned IDs to select citizens for [set_citizen_skills](set_citizen_skills.md).

Pass optional `limit` (default 100, range 1–256) and `cursor` (the preceding page's `next_cursor`). Returns `citizens[]` with `unit_id`, `name`, and boolean `has_soul`, plus `total` visible citizens and `fog_of_war: "applied"`. If more rows remain, `next_cursor` is the last returned ID. Each page reads the live fort, so membership can change between pages. Citizens on hidden or unmapped tiles are omitted. A missing fortress returns `NO_FORT`.

The Lua query uses `dfhack.units.getCitizens(true)` and the shared unit visibility gate. Names pass through the shared DF text encoder.
