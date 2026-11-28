local args = {...}
local sub = args[1] or ''
local json = require('json')
local emit = reqscript('mcp_jsonOut').emit

if df.global.gamemode ~= df.game_mode.DWARF then
  emit({ error = 'no fort loaded' })
  return
end

local function level_name(rating)
  if rating < 0 or rating > 20 then return nil end
  return df.skill_rating[rating]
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

local function skill_record(soul, skill_id)
  for _, record in ipairs(soul.skills) do
    if record.id == skill_id then return record end
  end
  return nil
end

local function skill_facts(soul, target)
  local record = skill_record(soul, target.skill_id)
  local rating = record and record.rating or 0
  return {
    skill = target.skill,
    present = record ~= nil,
    rating = rating,
    level = level_name(rating) or tostring(rating),
    experience = record and record.experience or 0,
    rusty = record and record.rusty > 0 or nil,
  }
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

  local decoded = decode_targets(args[4], blocked)
  local targets, seen = {}, {}
  for index, raw in ipairs(decoded) do
    local skill = type(raw) == 'table' and raw.skill or nil
    local level = type(raw) == 'table' and raw.level or nil
    local skill_id = type(skill) == 'string' and df.job_skill[skill] or nil
    local rating = type(level) == 'string' and df.skill_rating[level] or nil
    if type(skill) ~= 'string' or skill == '' then
      blocked[#blocked + 1] = 'skills[' .. index .. '].skill is required'
    elseif seen[skill] then
      blocked[#blocked + 1] = 'duplicate skill token ' .. skill
    elseif skill_id == nil or skill_id < 0 then
      blocked[#blocked + 1] = 'unknown skill token ' .. skill
    end
    if type(level) ~= 'string' or rating == nil or rating < 0 or rating > 20 then
      blocked[#blocked + 1] = 'unknown level ' .. tostring(level) .. ' for skill ' .. tostring(skill)
    end
    if type(skill) == 'string' then seen[skill] = true end
    if skill_id ~= nil and skill_id >= 0 and rating ~= nil then
      targets[#targets + 1] = { skill = skill, level = level, skill_id = skill_id, rating = rating }
    end
  end
  table.sort(targets, function(a, b) return a.skill < b.skill end)

  if soul then
    for _, target in ipairs(targets) do
      local record = skill_record(soul, target.skill_id)
      local would_change = record and (
        mode == 'exact' and record.rating ~= target.rating or
        mode == 'at_least' and record.rating < target.rating)
      if would_change and level_name(record.rating) == nil then
        blocked[#blocked + 1] = target.skill .. ' has unsupported current rating ' .. tostring(record.rating)
      end
    end
  end

  return {
    blocked = blocked,
    unit_id = unit_id,
    unit = unit,
    soul = soul,
    mode = mode,
    targets = targets,
  }
end

local function rows_for(parsed)
  local rows, changed = {}, false
  for _, target in ipairs(parsed.targets) do
    local current = skill_facts(parsed.soul, target)
    local result_rating = target.rating
    if parsed.mode == 'at_least' then result_rating = math.max(current.rating, target.rating) end
    local would_change = result_rating ~= current.rating
    if would_change then changed = true end
    rows[#rows + 1] = {
      skill = target.skill,
      current = current,
      requested = { level = target.level, rating = target.rating },
      result = { level = level_name(result_rating), rating = result_rating },
      would_change = would_change,
    }
  end
  return rows, changed
end

local function signature(parsed)
  local parts = { 'unit=' .. tostring(parsed.unit_id) }
  for _, target in ipairs(parsed.targets) do
    local current = skill_facts(parsed.soul, target)
    parts[#parts + 1] = string.format('%s:%s:%d', target.skill, tostring(current.present), current.rating)
  end
  return table.concat(parts, '/')
end

local parsed = parse()
if #parsed.blocked > 0 then emit({ blocked = parsed.blocked }) return end

if sub == 'plan' then
  local rows, changed = rows_for(parsed)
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
  local rows = rows_for(parsed)
  local changes, undo_skills = {}, {}
  local faithful = true
  for _, row in ipairs(rows) do
    if row.would_change then
      undo_skills[#undo_skills + 1] = { skill = row.skill, level = row.current.level }
      if not row.current.present then faithful = false end
      local command = {
        'modtools/skill-change',
        '--unit', tostring(parsed.unit_id),
        '--skill', row.skill,
        '--mode', 'set',
        '--granularity', 'level',
        '--value', tostring(row.result.rating),
      }
      local ok, output, result = pcall(dfhack.run_command_silent, command)
      if not ok or result ~= 0 then
        local readback = {}
        for _, target in ipairs(parsed.targets) do readback[#readback + 1] = skill_facts(parsed.soul, target) end
        emit({
          error = 'skill change failed for ' .. row.skill .. ': ' .. tostring(output),
          code = 'SCRIPT_ERROR',
          partial_changes = changes,
          readback = { unit_id = parsed.unit_id, skills = readback },
        })
        return
      end
      local after = skill_facts(parsed.soul, { skill = row.skill, skill_id = df.job_skill[row.skill] })
      changes[#changes + 1] = {
        skill = row.skill,
        from = { present = row.current.present, level = row.current.level, rating = row.current.rating },
        to = { level = after.level, rating = after.rating },
      }
    end
  end

  local readback = {}
  for _, target in ipairs(parsed.targets) do readback[#readback + 1] = skill_facts(parsed.soul, target) end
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
