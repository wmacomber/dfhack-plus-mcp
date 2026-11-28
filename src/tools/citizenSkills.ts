import { z } from 'zod';
import { defineActuator, type ApplyResult, type PlanResult } from '../actuator.ts';
import { runJsonScript } from '../query.ts';
import { skillModeSchema, skillTargetSchema } from './unitSkills.ts';

const unitIdSchema = z
  .union([z.number(), z.string().regex(/^\d+$/).transform(Number)])
  .pipe(z.number().int().nonnegative());
const unitIdsSchema = z
  .array(unitIdSchema)
  .min(1)
  .refine((ids) => new Set(ids).size === ids.length, 'unit_ids must be unique');
const skillsSchema = z
  .array(skillTargetSchema)
  .min(1)
  .refine(
    (skills) => new Set(skills.map(({ skill }) => skill)).size === skills.length,
    'skill tokens must be unique'
  );

const setShape = {
  target: z.discriminatedUnion('kind', [
    z.strictObject({ kind: z.literal('all_citizens') }),
    z.strictObject({ kind: z.literal('unit_ids'), unit_ids: unitIdsSchema }),
  ]),
  mode: skillModeSchema,
  skills: skillsSchema,
  skip_blocked: z
    .boolean()
    .default(false)
    .describe('Explicitly skip citizens who cannot be targeted'),
};
const restoreShape = {
  fort_key: z.string().min(1).describe('Copy from undo.args'),
  units: z
    .array(z.object({ unit_id: unitIdSchema, skills: skillsSchema }))
    .min(1)
    .refine(
      (units) => new Set(units.map(({ unit_id }) => unit_id)).size === units.length,
      'restore unit IDs must be unique'
    )
    .describe('Copy the complete per-citizen rating list from undo.args'),
};

type SetArgs = z.infer<z.ZodObject<typeof setShape>>;
type RestoreArgs = z.infer<z.ZodObject<typeof restoreShape>>;
type Confirmable = { confirm_token?: string };

function argv(
  operation: 'plan' | 'apply',
  args: (SetArgs | RestoreArgs) & Confirmable,
  signature = ''
): string[] {
  const request = { ...args };
  delete request.confirm_token;
  return [operation, JSON.stringify(request), signature];
}

function normalizeLists(value: unknown, fields: string[]): void {
  if (!value || typeof value !== 'object') return;
  const record = value as Record<string, unknown>;
  for (const field of fields) {
    if (!Array.isArray(record[field])) record[field] = [];
  }
}

async function plan(args: (SetArgs | RestoreArgs) & Confirmable) {
  const result = await runJsonScript<PlanResult>('citizenSkills', argv('plan', args));
  if ('preview' in result) normalizeLists(result.preview, ['examples', 'blocked_examples']);
  return result;
}

async function apply(args: (SetArgs | RestoreArgs) & Confirmable, planResult: PlanResult) {
  const result = await runJsonScript<ApplyResult>(
    'citizenSkills',
    argv('apply', args, planResult.signature)
  );
  if ('changes' in result) normalizeLists(result.changes, ['examples']);
  if ('partial_changes' in result) normalizeLists(result.partial_changes, ['examples']);
  if ('readback' in result)
    normalizeLists(result.readback, ['examples', 'mismatch_examples', 'blocked_examples']);
  return result;
}

export const setCitizenSkillsDef = defineActuator<SetArgs & Confirmable>({
  name: 'set_citizen_skills',
  title: 'Set citizen skills in bulk',
  description:
    'Set one or more nominal skill ratings for all live fort citizens or selected roster IDs. ' +
    'Supply canonical skill tokens, level names, and exact or at_least mode. ' +
    'Preview first, then replay identical arguments with its single-use confirm_token. ' +
    'Blocked citizens prevent the entire batch unless skip_blocked is explicitly enabled. ' +
    'Apply verifies all eligible targets and returns undo.args for restore_citizen_skills.',
  tokenPrefix: 'cs',
  shape: setShape,
  plan,
  apply,
});

export const restoreCitizenSkillsDef = defineActuator<RestoreArgs & Confirmable>({
  name: 'restore_citizen_skills',
  title: 'Restore citizen skills in bulk',
  description:
    'Restore prior nominal ratings across multiple citizens. Copy fort_key and units from the ' +
    'bulk apply response undo.args. Preview first, then replay identical arguments with its ' +
    'single-use confirm_token. Requires the original fort and all listed citizens to be eligible.',
  tokenPrefix: 'cr',
  shape: restoreShape,
  plan,
  apply,
});
