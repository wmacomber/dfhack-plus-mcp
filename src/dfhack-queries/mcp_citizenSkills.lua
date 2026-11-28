local args = {...}
local json = require('json')
local emit = reqscript('mcp_jsonOut').emit
local ratings = reqscript('mcp_skillRatings')
local MAX_EXAMPLES = 20

if not dfhack.isMapLoaded() or df.global.gamemode ~= df.game_mode.DWARF then
  emit({ error = 'no fort loaded' })
  return
end

local operation, request = args[1], json.decode(args[2])
local identity = reqscript('mcp_identity').read(true)
local save_key = identity.save_folder:gsub('.', function(byte) return string.format('%02x', byte:byte()) end)
local fort_key = string.format('%s:%d:%d', save_key, identity.site_id, identity.civ_id)
local fog = reqscript('mcp_unitVisibility').fog_gate({})
local mode = request.mode or 'exact'

local function example(examples, row)
  if #examples < MAX_EXAMPLES then examples[#examples + 1] = row end
end

local function resolve_requests(roster, problems)
  local targets = {}
  if request.units then
    if request.fort_key ~= fort_key then problems[#problems + 1] = 'restore payload belongs to a different fort' end
    for _, unit in ipairs(request.units) do
      targets[#targets + 1] = {
        unit_id = unit.unit_id,
        skills = ratings.parse_targets(unit.skills, problems),
      }
    end
  else
    local skills = ratings.parse_targets(request.skills, problems)
    if request.target.kind == 'all_citizens' then
      for id in pairs(roster) do targets[#targets + 1] = { unit_id = id, skills = skills } end
    else
      for _, id in ipairs(request.target.unit_ids) do targets[#targets + 1] = { unit_id = id, skills = skills } end
    end
  end
  table.sort(targets, function(a, b) return a.unit_id < b.unit_id end)
  return targets
end

local function plan()
  local roster = {}
  for _, unit in ipairs(dfhack.units.getCitizens(true)) do roster[unit.id] = unit end
  local problems = {}
  local candidates = resolve_requests(roster, problems)
  local preview = {
    mode = mode, targeted = #candidates, eligible = 0, would_change = 0, already_satisfied = 0,
    fort_key = fort_key, blocked_count = 0, skipped = 0, blocked_examples = {}, examples = {},
    fog_of_war = fog.mode,
  }
  if #problems > 0 then return preview, problems end

  local eligible, signature = {}, { fort_key }
  for _, candidate in ipairs(candidates) do
    local id = candidate.unit_id
    local unit = roster[id]
    local soul = unit and unit.status.current_soul
    local blocked, hidden = {}, unit and fog.unit_hidden(unit)
    if not unit then
      blocked[1] = 'not in the live citizen roster'
    elseif hidden then
      blocked[1] = 'not visible under fog of war'
    elseif not soul then
      blocked[1] = 'has no current soul'
    else
      ratings.validate_current(soul, candidate.skills, mode, blocked)
    end

    local state = { id, blocked }
    signature[#signature + 1] = state
    if #blocked > 0 then
      preview.blocked_count = preview.blocked_count + 1
      example(preview.blocked_examples, { unit_id = not hidden and id or nil, reasons = blocked })
    else
      local rows, changed = ratings.rows_for(soul, candidate.skills, mode)
      eligible[#eligible + 1] = { unit_id = id, soul = soul, targets = candidate.skills, rows = rows }
      preview.eligible = preview.eligible + 1
      if changed then
        preview.would_change = preview.would_change + 1
      else
        preview.already_satisfied = preview.already_satisfied + 1
      end
      for _, row in ipairs(rows) do
        state[#state + 1] = { row.skill, row.current.present, row.current.rating }
        if row.would_change and #preview.examples < MAX_EXAMPLES then
          example(preview.examples, {
            unit_id = id, unit_name = dfhack.units.getReadableName(unit), skill = row.skill,
            current = row.current, result = row.result,
          })
        end
      end
    end
  end

  if preview.blocked_count > 0 then
    if not request.skip_blocked or preview.eligible == 0 then
      problems[1] = string.format('%d of %d targeted citizens are blocked', preview.blocked_count, preview.targeted)
    else
      preview.skipped = preview.blocked_count
    end
  end
  return preview, problems, json.encode(signature), eligible
end

local function apply_changes(eligible)
  for _, unit in ipairs(eligible) do
    for _, row in ipairs(unit.rows) do
      if row.would_change then
        local ok, output = ratings.write_rating(unit.unit_id, row)
        if not ok then
          return string.format('skill change failed for unit %d, %s: %s', unit.unit_id, row.skill, tostring(output))
        end
      end
    end
  end
end

local function read_result(preview, eligible)
  local changed = { units = 0, skills = 0, examples = {} }
  local readback = {
    targeted = preview.targeted, eligible = preview.eligible, already_satisfied = preview.already_satisfied,
    skipped = preview.skipped, blocked_examples = preview.blocked_examples, verified = 0, unverified = 0,
    examples = {}, mismatch_examples = {}, fog_of_war = fog.mode,
  }
  local restore_units, faithful = {}, true
  for _, unit in ipairs(eligible) do
    local restore_skills, verified = {}, true
    for i, row in ipairs(unit.rows) do
      local after = ratings.skill_facts(unit.soul, unit.targets[i])
      local satisfied = after.rating == row.requested.rating or
        (mode == 'at_least' and after.rating >= row.requested.rating)
      local fact = { unit_id = unit.unit_id, skill = row.skill, current = after, satisfied = satisfied }
      example(readback.examples, fact)
      if not satisfied then
        verified = false
        example(readback.mismatch_examples, fact)
      end
      if row.current.rating ~= after.rating or row.current.present ~= after.present then
        changed.skills = changed.skills + 1
        example(changed.examples, { unit_id = unit.unit_id, skill = row.skill, from = row.current, to = after })
        restore_skills[#restore_skills + 1] = { skill = row.skill, level = row.current.level }
        if not row.current.present then faithful = false end
      end
    end
    if verified then
      readback.verified = readback.verified + 1
    else
      readback.unverified = readback.unverified + 1
    end
    if #restore_skills > 0 then
      restore_units[#restore_units + 1] = { unit_id = unit.unit_id, skills = restore_skills }
    end
  end
  changed.units = #restore_units
  local undo
  if #restore_units > 0 then
    undo = { tool = 'restore_citizen_skills', args = { fort_key = fort_key, units = restore_units }, faithful = faithful }
    if not faithful then undo.note = 'restoring Dabbling leaves a formerly absent skill record present' end
  end
  return changed, readback, undo
end

local preview, blocked, signature, eligible = plan()
if operation == 'plan' then
  emit({
    preview = preview, blocked = #blocked > 0 and blocked or nil, signature = signature,
    noop = #blocked == 0 and preview.would_change == 0 or nil,
  })
elseif operation == 'apply' then
  if #blocked > 0 or not signature or signature ~= args[3] then
    emit({ error = 'citizen skill targets changed before apply; run a fresh preview', code = 'INVALID_ARGUMENT' })
    return
  end
  local failure = apply_changes(eligible)
  local changes, readback, undo = read_result(preview, eligible)
  if failure or readback.unverified > 0 then
    emit({
      error = failure or 'citizen skill readback did not satisfy all targets', code = 'SCRIPT_ERROR',
      partial_changes = changes, readback = readback, undo = undo,
    })
  else
    emit({ changes = changes, readback = readback, undo = undo })
  end
else
  emit({ error = 'unknown citizen skill operation', code = 'INVALID_ARGUMENT' })
end
