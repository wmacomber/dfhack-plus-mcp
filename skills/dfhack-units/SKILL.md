---
name: dfhack-units
description: Inspect and enumerate Dwarf Fortress citizens using dfhack-plus-mcp and DFHack Lua. Use for finding dwarves, listing citizens, comparing or ranking workers by skill or attributes, counting citizens, or calculating fortress population statistics.
---

# Citizen queries

Use the actual MCP schemas. For a named citizen, use `find_unit(query)` with `source: "live"` if supported, then `citizen(unit_id)` if detail is needed. If names are ambiguous, ask which unit. `find_unit` searches names and professions and can truncate results.

### Citizen names

Always use the following expression when printing a citizen's name through `run_lua`:

```lua
dfhack.df2utf(dfhack.units.getReadableName(u))
```

- `u` must be a unit object, not a numeric unit ID.
- Do not print `u.name` directly; it is a structured object.
- Do not use `dfhack.df2console()` for MCP output.
- Convert DFHack strings to UTF-8 using `dfhack.df2utf()` before printing human-readable names.

## API reference

| Lua expression                                | Meaning                                                             |
| --------------------------------------------- | ------------------------------------------------------------------- |
| `dfhack.isMapLoaded()`                        | Whether map state is available                                      |
| `dfhack.units.getCitizens(true)`              | Living, sane citizens on map, excluding residents in current DFHack |
| `dfhack.units.isCitizen(u)`                   | Citizen predicate                                                   |
| `df.unit.find(id)`                            | Resolve unit ID                                                     |
| `u.id`                                        | Unit identifier, not historical figure ID                           |
| `dfhack.units.getReadableName(u)`             | Display name with descriptive information                           |
| `dfhack.units.getProfessionName(u)`           | Display profession                                                  |
| `dfhack.units.getAge(u)`                      | Age in years                                                        |
| `dfhack.units.getPosition(u)`                 | x, y, z (may be nil)                                                |
| `u.status.current_soul`                       | Current soul, may be absent                                         |
| `dfhack.units.getNominalSkill(u, skill)`      | Nominal skill rating                                                |
| `dfhack.units.getEffectiveSkill(u, skill)`    | Condition-adjusted rating                                           |
| `dfhack.units.getExperience(u, skill, total)` | Level-local XP by default; cumulative if total=true                 |
| `dfhack.units.getPhysicalAttrValue(u, attr)`  | Effective physical attribute                                        |
| `dfhack.units.getMentalAttrValue(u, attr)`    | Effective mental attribute                                          |

Skill enum: `df.job_skill`; physical enum: `df.physical_attribute_type` (e.g. STRENGTH); mental enum: `df.mental_attribute_type` (e.g. FOCUS). Verify unknown enum tokens by inspecting the enum. For mental attributes and skills, check that the soul exists before accessing it. For older DFHack releases getCitizens arguments differ; check version if population behavior is unexpected. Do not assume this function enumerates every historical, dead, visiting or off-map unit.

## Population semantics

- “Best miners” means citizens ranked by MINING proficiency, not profession or labor. Use nominal rating unless the user asks for current effective ability. Tie-break by level-local XP, then unit ID.
- For a list of skilled workers, include rating > 0 OR XP > 0 (or explicitly present zero-rated skill when appropriate). Artificially assigned skills can have zero level-local XP.
- For average proficiency of all citizens, include zero-rated/untrained citizens in the denominator. Report the count, sum and mean. If soul-less units are excluded, say so; do not silently alter the population. If no eligible units exist, report no average rather than dividing by zero.
- For comparing professions, work details or labor assignment, use the corresponding actual properties or curated tools. Skill does not imply assignment.
- Rank before limiting the result count. If fewer than N match, say how many matched and how many were examined. Never fabricate additional results.

## Live citizen roster

Use `list_citizens` for the visible live roster. Pass each returned `next_cursor` as `cursor` until no cursor remains. For whole-fort skill changes, `set_citizen_skills` resolves its own roster. For a selected group, use the IDs from `list_citizens`.

For custom read-only population queries, adapt this `run_lua` call. It requires the developer gate.

```json
{
  "snippet": "assert(dfhack.isMapLoaded() and df.global.gamemode == df.game_mode.DWARF, 'No fortress loaded'); local units = dfhack.units.getCitizens(true); print('citizens', #units); for _, u in ipairs(units) do print(u.id, u.status.current_soul ~= nil, dfhack.df2utf(dfhack.units.getReadableName(u))) end"
}
```

Each row contains the unit ID, whether a current soul exists, and the name. Check that the number of rows matches the reported count. If complete enumeration is unavailable, report that limitation.

## Example of composing a read-only query

Adapt the skill enum, conditions and result limit to the request. This example ranks skilled miners, not people with a Miner profession.

```lua
assert(dfhack.isMapLoaded(), 'No map loaded')
local units = dfhack.units.getCitizens(true)
local skill = assert(df.job_skill.MINING)
local rows = {}
local skipped = 0
for _, u in ipairs(units) do
    if u.status.current_soul then
        local rating = dfhack.units.getNominalSkill(u, skill)
        local xp = dfhack.units.getExperience(u, skill)
        if rating > 0 or xp > 0 then
            table.insert(rows, {id=u.id, rating=rating, xp=xp,
                name=dfhack.units.getReadableName(u)})
        end
    else skipped = skipped + 1 end
end
table.sort(rows, function(a,b)
    if a.rating ~= b.rating then return a.rating > b.rating end
    if a.xp ~= b.xp then return a.xp > b.xp end
    return a.id < b.id
end)
print('examined', #units, 'matched', #rows, 'no_soul', skipped)
for i=1,math.min(3,#rows) do
    local r=rows[i]
    print(i,r.id,dfhack.df2utf(r.name),r.rating,r.xp)
end
```

For other queries compose these primitives: iterate citizens, read relevant fields, apply requested filters, compare or aggregate, then print compact results. For skill-specific writes use dfhack-unit-skills. This skill does not authorize changes to attributes, professions, work details or other game state.

Reference: https://docs.dfhack.org/en/stable/docs/dev/Lua%20API.html (Units module).
