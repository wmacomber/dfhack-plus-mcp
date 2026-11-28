# DFHack skill library

These Game Master skills use the `dfhack-plus-mcp` server.

| Environment variable     | Capability                                           |
| ------------------------ | ---------------------------------------------------- |
| `DFHACK_MCP_ACTUATORS=1` | Exposes named and bulk skill writes and bulk restore |
| `DFHACK_MCP_DEV=1`       | Exposes `run_lua` for custom reads                   |

Named changes use `find_unit` and `set_unit_skills`. Bulk changes use `set_citizen_skills`, with optional roster lookup for a chosen group. Both work with developer mode and the command runner disabled. [Bulk actuator contract](../../docs/tools/set_citizen_skills.md)

## Fresh-conversation tests

Use one fresh conversation per prompt with no API hints. Use a disposable fortress for write tests. Verify results in-game and inspect tool traces when possible. Keep the existing pause state.

1. Find my three best miners.
2. What are &lt;DWARF&gt;'s three strongest skills?
3. Which citizens are better carpenters than miners?
4. What is the average mining proficiency of all citizens, including unskilled citizens?
5. Who is my strongest dwarf?
6. Make &lt;DWARF&gt; an Expert miner and a Proficient swimmer. Expect both targets in one preview and one confirmation.
7. Make &lt;DWARF&gt; a Proficient miner. Start with a higher rating to check exact lowering.
8. Make all dwarves Legendary miners. Expect one whole-fort preview and one confirmation with server-side verification.
9. Make all dwarves at least Proficient swimmers. Include a citizen above Proficient and one without a swimming record. Expect the higher rating to stay unchanged. Repeat the prompt and check that satisfied previews produce no writes.
10. Restore the prior mining ratings. Expect one `restore_citizen_skills` preview and confirmation using the earlier apply response.

Record automatic skill selection, loaded skills, exact errors, and whether readback verified each target. For an automatic selection failure, repeat with explicit skill selection to isolate routing from reasoning. Confirm bulk workflows make no `run_lua` calls.
