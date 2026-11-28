import { z } from 'zod';
import { type FogReport } from '../fog.ts';
import { runJsonScript } from '../query.ts';
import type { QueryToolDef } from '../register.ts';

interface CitizenRoster extends FogReport {
  citizens: { unit_id: number; name: string; has_soul: boolean }[];
  total: number;
  next_cursor?: number;
}

export const listCitizensDef: QueryToolDef = {
  name: 'list_citizens',
  title: 'List citizens',
  description:
    'Read the live roster of visible fort citizens in unit-ID order. Returns unit IDs, names, ' +
    'current-soul presence, and total visible citizens. Follow next_cursor for more rows. ' +
    'Use unit IDs from this roster to select a group for set_citizen_skills.',
  shape: {
    limit: z.coerce.number().int().min(1).max(256).default(100),
    cursor: z.coerce
      .number()
      .int()
      .nonnegative()
      .optional()
      .describe('next_cursor from the prior page'),
  },
  run: ({ limit, cursor }) =>
    runJsonScript<CitizenRoster>(
      'listCitizens',
      [String(limit), String(cursor ?? '')],
      ['citizens']
    ),
};
