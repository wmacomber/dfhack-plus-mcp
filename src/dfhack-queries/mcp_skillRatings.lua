--@ module = true

function level_name(rating)
  if rating < 0 or rating > 20 then return nil end
  return df.skill_rating[rating]
end

local function skill_record(soul, skill_id)
  for _, record in ipairs(soul.skills) do
    if record.id == skill_id then return record end
  end
  return nil
end

function skill_facts(soul, target)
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

function parse_targets(decoded, blocked)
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

  return targets
end

function validate_current(soul, targets, mode, blocked)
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

function rows_for(soul, targets, mode)
  local rows, changed = {}, false
  for _, target in ipairs(targets) do
    local current = skill_facts(soul, target)
    local result_rating = target.rating
    if mode == 'at_least' then result_rating = math.max(current.rating, target.rating) end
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

function write_rating(unit_id, row)
  local command = {
    'modtools/skill-change',
    '--unit', tostring(unit_id),
    '--skill', row.skill,
    '--mode', 'set',
    '--granularity', 'level',
    '--value', tostring(row.result.rating),
  }
  local ok, output, result = pcall(dfhack.run_command_silent, command)
  return ok and result == 0, output
end

if dfhack_flags and dfhack_flags.module then
  return
end
