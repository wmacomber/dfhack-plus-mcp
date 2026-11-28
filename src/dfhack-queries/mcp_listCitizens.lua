local args = {...}
local emit = reqscript('mcp_jsonOut').emit

if not dfhack.isMapLoaded() or df.global.gamemode ~= df.game_mode.DWARF then
  emit({ error = 'no fort loaded' })
  return
end

local fog = reqscript('mcp_unitVisibility').fog_gate({})
local limit = tonumber(args[1])
local cursor = tonumber(args[2]) or -1
local citizens = {}
for _, unit in ipairs(dfhack.units.getCitizens(true)) do
  if not fog.unit_hidden(unit) then citizens[#citizens + 1] = unit end
end
table.sort(citizens, function(a, b) return a.id < b.id end)

local rows, next_cursor = {}, nil
for _, unit in ipairs(citizens) do
  if unit.id > cursor then
    if #rows == limit then
      next_cursor = rows[#rows].unit_id
      break
    end
    rows[#rows + 1] = {
      unit_id = unit.id,
      name = dfhack.units.getReadableName(unit),
      has_soul = unit.status.current_soul ~= nil,
    }
  end
end

emit({ citizens = rows, total = #citizens, next_cursor = next_cursor, fog_of_war = fog.mode })
