# Repository Agent Instructions

## Project and authority

- This repository is a Node/TypeScript MCP server for live Dwarf Fortress state through DFHack Remote RPC. Sensors report facts; gated actuators execute caller-specified changes.
- Read [CONTRIBUTING.md](CONTRIBUTING.md) before changing tool behavior. It owns tool construction, shared contracts, and live-verification procedure.
- Read [docs/VERIFY.md](docs/VERIFY.md) before changing the harness, invariants, fixtures, or goldens. Read [docs/tools/README.md](docs/tools/README.md) for the current tool surface.
- Preserve unrelated work. Check `git status --short` before editing; never discard or reformat user changes to simplify your task.
- Treat `.github/copilot-instructions.md` as reviewer-specific guidance, not universal implementation policy.

## Repository map

- `src/tools/`: thin TypeScript wrappers, Zod schemas, response types, and `ToolDef` contracts.
- `src/dfhack-queries/`: version-fragile Lua executed inside DFHack. Put DF structure access here, not in TypeScript.
- `src/tools/registry.ts`: sole registration list. Keep entries alphabetical by MCP tool name.
- `src/actuator.ts`: shared preview/confirm/apply/no-op/token protocol for curated writes.
- `src/fog.ts`, `src/readSource.ts`, `src/errors.ts`, `src/dfclient.ts`: shared cross-tool contracts. Extend them; do not fork local variants.
- `test/`: pure TypeScript contract tests, relational invariants, parity specs, and fixture goldens.
- `scripts/verify.mjs`: T0/T1/T2 harness and reversible live actuator checks.
- `docs/tools/<name>.md`: canonical behavior and implementation notes for one MCP tool.
- `dist/` and `node_modules/`: generated. Never edit them.
- `.local/`: ignored operator/model skills, not shipped package content. Edit only when task explicitly includes local skill behavior.

## Working approach

1. Trace behavior end to end before editing: tool descriptor/schema -> TypeScript wrapper -> Lua query -> registry -> docs -> verifier/tests.
2. Reuse an adjacent tool with the same sensor/actuator/read-source/fog shape. Do not infer a new architecture from one file.
3. Keep judgment in client. Payloads report observable facts, identifiers, counts, state, and labeled limits; they do not recommend actions or select thresholds.
4. Keep responses bounded and deterministic. Sort unordered Lua output before emit; expose totals/truncation/cursors when lists are capped.
5. Make the smallest coherent change. Do not opportunistically reformat legacy files. `npm run format` rewrites the whole tree; prefer Prettier on named changed files.

## Tool implementation contract

- Name Lua scripts `src/dfhack-queries/mcp_<name>.lua`. Read native argv from `local args = {...}` and emit exactly one JSON object.
- Keep TypeScript wrappers thin: serialize arguments, call `runJsonScript`, normalize Lua empty-table/list ambiguity, and type the result.
- Use explicit `.ts` extensions on local imports. Keep schemas coercive where MCP callers commonly send numeric strings; preserve integer/range constraints.
- Define description and input schema in the tool module, not `src/index.ts`.
- Add one import and one alphabetical entry in `ALL_TOOLS`. `test/toolsurface.test.mjs` enforces uniqueness and ordering.
- Add/update `docs/tools/<name>.md`. Put confirmed DF field paths, version quirks, rationale, and reversal limits there.
- Give every tool-specific `{error}` a code from `ERROR_CODES`. Shared `no fort loaded` / `no game loaded` guards are coded centrally.
- Add live harness args in `scripts/verify.mjs`. Add a golden for deterministic sensors; add an invariant for properties true of every fort. Random-token actuators belong in `NO_GOLDEN` plus focused preview/apply/undo coverage.

## Mutation and security boundaries

- Sensors remain read-only. New writes must be explicit actuators behind `DFHACK_MCP_ACTUATORS` and use `defineActuator`; never hide writes in a sensor or raw query path.
- Preserve preview -> single-use confirmation -> apply -> readback -> documented reversal. Sign only operation targets; unrelated fort changes must not void tokens.
- `dfhack_command_run` stays separately gated by `DFHACK_MCP_COMMANDS`. `run_lua` stays dev-gated. One gate must not implicitly enable another.
- Never enable DFHack `allow_remote`. Remote/container access must preserve a loopback origin as documented in [docker/README.md](docker/README.md).
- Never retry `RpcError` or timeout after DFHack may have executed a call. Mutation could be partial; inspect live state before retrying.
- Fog of war applies to reads and named write targets. Terrain readers use `mcp_readTerrain`; unit enumerators use `mcp_unitVisibility`. Do not reproduce hidden-tile logic.
- Dual-path tools use `readSourceParam`, `liveSource`/`snapshotSource`, `READ_SOURCE_NOTE`, and a parity spec. Never serve snapshot data when caller explicitly requested live.
- Escalate before changing gate semantics, network exposure, retry policy, fog/read-source rules, actuator confirmation semantics, or another public tool's schema/output meaning unless task explicitly authorizes it.

## Code and documentation hygiene

- Do not add a derived field/helper that merely paraphrases facts already present one hop away. A second curated copy becomes drift.
- Remove or avoid orphaned code. Every script/module must be reachable from registry, package script, documentation, or another live module.
- Target zero comment blocks. Express mechanics through names and small functions; move durable behavior/rationale into nearest canonical document.
- One short inline comment is acceptable when code alone cannot preserve a critical constraint without disproportionate indirection.
- Use JSDoc only at exported service boundaries. Keep summary plus `@param`, `@returns`, and `@throws`; do not document private helpers.
- Do not hand-edit goldens. Generate them from frozen fixture with `npm run verify:update`, then review diff.
- Release/version work keeps `package.json`, `server.json`, changelog, and tag expectations synchronized.

## Build and verification

- Development uses Node 24 (`.nvmrc`). Published bundle supports Node 20+, but source execution relies on Node 24 type stripping.
- Initial setup: `npm run bootstrap`. CI-equivalent local baseline:

```sh
npm run typecheck
npm run lint
npm run build
npm run test:unit
npm run verify:t0
```

- Run `npm run lint:lua` after Lua edits. It skips when `luac` is absent; report that as not run, not pass.
- Run `npm run verify:t1` for tool changes against a live fort. T1 exercises real RPC/query paths without applying confirmation tokens.
- Run `npm run verify:invariants` and `npm run verify:t2` only against an authorized disposable/fixture fort. These paths include reversible actuator mutations and must restore prior state.
- Run `DFHACK_MCP_SNAPSHOT=1 npm run verify:t1` after changing snapshot-backed or dual-path tools.
- Never run `npm run verify:update` against a personal/non-fixture fort.
- Live DFHack caches scripts by name. When comparing worktrees, restart DFHack or use exact-file `dofile` method documented in CONTRIBUTING; do not trust suspiciously identical live results.
- Pure TypeScript protocol logic may use unit tests. Mocks never replace required live DFHack verification for Lua/tool behavior.

## Completion report

- Run `git diff --check` and inspect final diff for unrelated churn, duplicated facts, stale comments, missing docs, and unreachable files.
- Report commands actually run, their results, live fixture used, and every skipped/unavailable check.
- If behavior changed but live verification unavailable, say exactly what remains unverified. Never claim success from static checks alone.
