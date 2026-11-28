local args = {...}
local sub = args[1] or ''
local json = require('json')
local ratings = reqscript('mcp_skillRatings')
local emit = reqscript('mcp_jsonOut').emit

if df.global.gamemode ~= df.game_mode.DWARF then
  emit({ error = 'no fort loaded' })
  return
end

local function decode_targets(raw, blocked)
  local ok, targets = pcall(json.decode, raw or '')
  if not ok or type(targets) ~= 'table' then
    blocked[#blocked + 1] = 'skills must be a JSON array'
    return {}
  end
  if #targets == 0 then blocked[#blocked + 1] = 'skills must contain at least one target' end
  return targets
end

local function parse()
  local blocked = {}
  local unit_id = tonumber(args[2])
  local mode = args[3]
  if not unit_id or unit_id ~= math.floor(unit_id) or unit_id < 0 then
    blocked[#blocked + 1] = 'unit_id must be a non-negative integer'
  end
  if mode ~= 'exact' and mode ~= 'at_least' then
    blocked[#blocked + 1] = 'mode must be exact or at_least'
  end

  local unit = unit_id and df.unit.find(unit_id) or nil
  if unit_id and not unit then
    blocked[#blocked + 1] = 'no unit with id ' .. tostring(unit_id)
  elseif unit and not dfhack.units.isCitizen(unit) then
    blocked[#blocked + 1] = 'unit ' .. tostring(unit_id) .. ' is not a fort citizen'
  end
  local soul = unit and unit.status.current_soul or nil
  if unit and not soul then blocked[#blocked + 1] = 'unit ' .. tostring(unit_id) .. ' has no current soul' end

  local targets = ratings.parse_targets(decode_targets(args[4], blocked), blocked)
  if soul then ratings.validate_current(soul, targets, mode, blocked) end

  return {
    blocked = blocked,
    unit_id = unit_id,
    unit = unit,
    soul = soul,
    mode = mode,
    targets = targets,
  }
end

local function signature(parsed)
  local parts = { 'unit=' .. tostring(parsed.unit_id) }
  for _, target in ipairs(parsed.targets) do
    local current = ratings.skill_facts(parsed.soul, target)
    parts[#parts + 1] = string.format('%s:%s:%d', target.skill, tostring(current.present), current.rating)
  end
  return table.concat(parts, '/')
end

local parsed = parse()
if #parsed.blocked > 0 then emit({ blocked = parsed.blocked }) return end

if sub == 'plan' then
  local rows, changed = ratings.rows_for(parsed.soul, parsed.targets, parsed.mode)
  emit({
    preview = {
      unit_id = parsed.unit_id,
      unit_name = dfhack.units.getReadableName(parsed.unit),
      mode = parsed.mode,
      skills = rows,
    },
    signature = signature(parsed),
    noop = not changed or nil,
  })
  return
end

if sub == 'apply' then
  local rows = ratings.rows_for(parsed.soul, parsed.targets, parsed.mode)
  local changes, undo_skills = {}, {}
  local faithful = true
  for _, row in ipairs(rows) do
    if row.would_change then
      undo_skills[#undo_skills + 1] = { skill = row.skill, level = row.current.level }
      if not row.current.present then faithful = false end
      local ok, output = ratings.write_rating(parsed.unit_id, row)
      if not ok then
        local readback = {}
        for _, target in ipairs(parsed.targets) do readback[#readback + 1] = ratings.skill_facts(parsed.soul, target) end
        emit({
          error = 'skill change failed for ' .. row.skill .. ': ' .. tostring(output),
          code = 'SCRIPT_ERROR',
          partial_changes = changes,
          readback = { unit_id = parsed.unit_id, skills = readback },
        })
        return
      end
      local after = ratings.skill_facts(parsed.soul, { skill = row.skill, skill_id = df.job_skill[row.skill] })
      changes[#changes + 1] = {
        skill = row.skill,
        from = { present = row.current.present, level = row.current.level, rating = row.current.rating },
        to = { level = after.level, rating = after.rating },
      }
    end
  end

  local readback = {}
  for _, target in ipairs(parsed.targets) do readback[#readback + 1] = ratings.skill_facts(parsed.soul, target) end
  emit({
    changes = { unit_id = parsed.unit_id, skills = changes },
    undo = {
      tool = 'set_unit_skills',
      args = { unit_id = parsed.unit_id, mode = 'exact', skills = undo_skills },
      faithful = faithful,
      note = faithful and nil or 'a formerly absent skill can return to Dabbling but its skill record remains present',
    },
    readback = {
      unit_id = parsed.unit_id,
      unit_name = dfhack.units.getReadableName(parsed.unit),
      skills = readback,
    },
  })
  return
end

emit({ error = 'unknown subcommand: ' .. tostring(sub), code = 'INVALID_ARGUMENT' })
