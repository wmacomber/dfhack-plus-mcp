import { z } from 'zod';
import { defineActuator, type ApplyResult, type PlanResult } from '../actuator.ts';
import { runJsonScript } from '../query.ts';

export const SKILL_LEVELS = [
  'Dabbling',
  'Novice',
  'Adequate',
  'Competent',
  'Skilled',
  'Proficient',
  'Talented',
  'Adept',
  'Expert',
  'Professional',
  'Accomplished',
  'Great',
  'Master',
  'HighMaster',
  'GrandMaster',
  'Legendary',
  'Legendary1',
  'Legendary2',
  'Legendary3',
  'Legendary4',
  'Legendary5',
] as const;

export const skillTargetSchema = z.object({
  skill: z
    .string()
    .regex(/^[A-Z][A-Z0-9_]*$/)
    .describe('canonical uppercase df.job_skill token, e.g. MASONRY or CARVE_STONE'),
  level: z.enum(SKILL_LEVELS).describe('target df.skill_rating enum name'),
});

export const skillModeSchema = z
  .enum(['exact', 'at_least'])
  .describe('exact may raise or lower; at_least only raises below-target ratings');

export interface SkillTarget {
  skill: string;
  level: (typeof SKILL_LEVELS)[number];
}

interface SetUnitSkillsArgs {
  unit_id: number;
  mode: 'exact' | 'at_least';
  skills: SkillTarget[];
  confirm_token?: string;
}

function argv(kind: 'plan' | 'apply', args: SetUnitSkillsArgs): string[] {
  return [kind, String(args.unit_id), args.mode, JSON.stringify(args.skills)];
}

export const setUnitSkillsDef = defineActuator<SetUnitSkillsArgs>({
  name: 'set_unit_skills',
  title: 'Set unit skills',
  description:
    "Set one fort citizen's nominal ratings for one or more job skills in one " +
    'confirmed operation. EXECUTE-NEVER-DECIDE: you supply the citizen unit_id, ' +
    'canonical DF skill tokens, target DF rating names, and mode. exact sets every ' +
    'rating even when that lowers it; at_least only raises ratings below their ' +
    'targets. Dry-run previews current and resulting ratings; pass its single-use ' +
    'confirm_token back with identical arguments to apply. An already-satisfied ' +
    'batch is a no-op. Reversal uses undo.args from the apply response; faithful is ' +
    'false when a changed skill was absent beforehand because restoring Dabbling ' +
    'cannot remove the skill record. Changes nominal skill only: not work details, ' +
    'profession, rust, attributes, or equipment. Verify with apply readback.',
  tokenPrefix: 'us',
  shape: {
    unit_id: z.coerce
      .number()
      .int()
      .nonnegative()
      .describe('fort citizen unit id from find_unit or citizen'),
    mode: skillModeSchema,
    skills: z
      .array(skillTargetSchema)
      .min(1)
      .describe('non-empty batch of unique canonical skill tokens and target levels'),
  },
  plan: async (args): Promise<PlanResult | { error: string }> => {
    const result = await runJsonScript<PlanResult>('unitSkills', argv('plan', args));
    return result as PlanResult | { error: string };
  },
  apply: async (args): Promise<ApplyResult | { error: string }> => {
    const result = await runJsonScript<ApplyResult>('unitSkills', argv('apply', args));
    return result as ApplyResult | { error: string };
  },
});
