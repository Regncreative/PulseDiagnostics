# ADR-019: Read the dump file of a blue screen

**Status:** **Proposed** (2026-12-29)

**Date:** 2026-12-29

---

## Context

After a blue screen, Pulse shows the stop code, because that is what the Event Log holds. Windows writes more into a dump file (`C:\Windows\Minidump\*.dmp` or `C:\Windows\MEMORY.DMP`): the drivers that were loaded, the four parameters of the stop code and the stack of the thread that crashed. A user with several blue screens on one PC asked to see it in Pulse.

Constraints:

- The format of a kernel dump is not documented. Microsoft's way to read one is the debugger engine (`dbgeng.dll`, `dbgeng.h`).
- `C:\Windows\Minidump` can be opened by administrators only. PulseService runs as **LocalService** and must not get more rights for this.
- Nothing leaves the PC. A debugger normally downloads symbols from Microsoft; Pulse does not.
- A dump holds parts of the memory of the PC, so also private data.
- AGENTS.md: read-only, no guesses, human language first.

## Decision

1. A one-shot command of the service binary, like `--read-evtx` ([ADR-014](ADR-014-open-exported-evtx.md)):

   ```text
   PulseService.exe --read-dump <file.dmp> --out <result>
   ```

   The **Pulse app** runs it as the signed-in user. The running service never loads the debugger engine and never sees the file.
2. The command uses the **debugger engine that is part of Windows** (`System32\dbgeng.dll`, loaded with `LOAD_LIBRARY_SEARCH_SYSTEM32`). Pulse ships no debugger. Without the engine the command says so and fails.
3. **No symbols and no network.** The symbol and image paths are empty, `_NT_SYMBOL_PATH` and its relatives are removed from the environment of the command, and the engine runs with `DEBUG_ENGOPT_DISALLOW_NETWORK_PATHS` and `DEBUG_ENGOPT_DISALLOW_SHELL_COMMANDS`. The copy in Windows also has no symbol server.
4. The result holds the stop code and its parameters, the time of the crash, how long Windows had been running, the build, and the loaded and unloaded drivers. Only this summary is written, never memory contents.
5. **Clues, not a verdict.** Without symbols the engine cannot follow the stack. Pulse looks at each value of the saved stack (16 KB at most) and notes which driver's code it points into. The first driver that is not from Microsoft is called the *first suspect*, with the words "a clue, not proof". When there is none, Pulse says that the file names no suspect.
6. The maker of a driver comes from the version resource of the file with the same name on the PC that reads the dump. For a dump from another PC it can be missing; it is then shown as unknown.
7. Names from the dump are untrusted. Only a plain file name is used to look up a file.
8. Two ways to a file:
   - **Open a dump file** (this step): the user picks a file they can read, also one copied from another PC.
   - **Read it from the blue screen on the Crashes page** (next step): the files in `C:\Windows` need administrator rights. The button asks each time through UAC and reads only that folder. Before this is built, one point must be solved: a program with administrator rights must not write its result to a path a normal program could redirect.

## Consequences

- New: `collectors/kernel_dump_reader`, `intelligence/crash_dump_explainer`, `windows/installed_driver_files`, `commands/read_dump_command`; `commands/result_file` holds what both read commands share. `Envelope.crash_dump` (52) exists only in the result file and is never sent over the pipe.
- Exit codes as for `--read-evtx`: `0` ok, `2` usage, `3` the file could not be read, `4` the result could not be written.
- Two real dumps (0.2 and 2 MB) take 0.3 to 0.8 s, most of it for the makers of the drivers.

## Checked with real files

Two dumps of one PC with different stop codes, both without a driver on the stack. The cause was the memory running at its EXPO speed; with the profile off the crashes ended. So "no suspect" plus different memory errors was the right hint, and naming a driver would have been wrong.

## Limitations and future work

- Functions are not named, and an address on the stack can be left over from an earlier call.
- Windows keeps only the first 12 characters of the name of an unloaded driver.
- Comparing several dumps of one PC (the same driver again and again, or a different error each time) is not done yet.
- Dumps of apps are refused with a clear message.

## References

- [IDebugClient::OpenDumpFile](https://learn.microsoft.com/windows-hardware/drivers/ddi/dbgeng/nf-dbgeng-idebugclient-opendumpfile), [Using clients and the engine](https://learn.microsoft.com/windows-hardware/drivers/debugger/using-clients-and-the-engine)
- [Small memory dump](https://learn.microsoft.com/windows-hardware/drivers/debugger/small-memory-dump), [Read small memory dump files](https://learn.microsoft.com/troubleshoot/windows-client/performance/read-small-memory-dump-file)
- [DbgHelp versions](https://learn.microsoft.com/windows/win32/debug/dbghelp-versions)
