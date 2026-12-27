# TerrariaTurbo 1.4.6.2 Handover

## Goal

Get the community **TerrariaTurbo** Harmony runtime patcher working on **Terraria 1.4.6.2** (the user's installed version) so it can be used as a performance booster on a weak Intel UHD laptop.

TerrariaTurbo (original: https://github.com/ZxcMooreZxc/TerrariaTurbo) is a zero-modification launcher that:
- Loads the user's Steam `Terraria.exe` at runtime
- Applies Harmony patches to three CPU/GC hot paths (FastParallel, lighting pipeline, crafting/chests)
- Then calls `Terraria.Program.LaunchGame`

It was written and tested only against **1.4.6.1**. The user is on **1.4.6.2**.

## What was done

1. Created a fork: https://github.com/zadirion/TerrariaTurbo
2. Built a self-contained PowerShell setup script (`terraturbosetup.ps1` in this `public-links` repo) that:
   - Installs Git + .NET 8 SDK if missing (winget or portable fallback)
   - Clones the fork
   - Extracts `ReLogic.dll` from the embedded resource inside `Terraria.exe`
   - Builds the project against the user's local `Terraria.exe` + XNA references
3. Applied the following fixes in the fork so it builds and gets further on 1.4.6.2:
   - **ReLogic preload** in `Program.cs` so `AccessTools.TypeByName("ReLogic.Threading.FastParallel")` succeeds
   - Removed the broken MSBuild `ExtractReLogic` target (the setup script now extracts it instead)
   - Added the full `CraftingAndChestsPatch.cs` (it was missing from the initial fork copy)
   - Re-added the `ReLogic` assembly reference so the crafting patch can see `Vector2D`
   - Added path-forcing + diagnostic prints before launch

## Current state (where we left off)

**Build succeeds.** All three Harmony patches apply successfully at runtime.

The process then crashes inside Terraria's own code:

```
System.TypeInitializationException: The type initializer for 'Terraria.Main' threw an exception.
---> System.ArgumentNullException: Value cannot be null.
Parameter name: path1
   at System.IO.Path.Combine(String path1, String path2)
   at Terraria.Main..cctor()
```

This happens even when:
- Current directory is set to the Terraria folder
- AppDomain base / config paths are forced
- My Documents / save folders are created
- The exe is run from inside the Terraria directory with all dependency DLLs present

The null path is coming from inside `Terraria.Main`'s static constructor. It is most likely looking up a path (save path, content path, or path derived from the host executable / Steam) that is null because the process was not started the way Terraria expects (i.e. not launched by Steam, or the host executable is `TerrariaTurbo.exe` instead of `Terraria.exe`).

## Key files

- Fork: https://github.com/zadirion/TerrariaTurbo
  - `src/TerrariaTurbo/Program.cs` — launcher + ReLogic preload + path setup + diagnostics
  - `src/TerrariaTurbo/Patches/*.cs` — the three Harmony patches
  - `src/TerrariaTurbo/TerrariaTurbo.csproj` — references Terraria.exe + extracted ReLogic.dll + XNA
- Setup script: `terraturbosetup.ps1` (this repo)

## What still needs to be done

1. Determine exactly which path is null inside `Terraria.Main..cctor` on 1.4.6.2.
2. Either:
   - Supply the missing path (environment variable, AppDomain data, registry, etc.), or
   - Change the launch method so Terraria sees the correct host executable / base directory, or
   - Patch / avoid the code path that does the null `Path.Combine`.
3. Confirm the three Harmony patches still match method signatures on 1.4.6.2 (so far they apply without error).
4. Verify the resulting launcher actually improves FPS on the weak laptop.

## Suggested next steps for Claude

- Pull the latest from both repos.
- Run the built `TerrariaTurbo.exe` with `--verbose` and capture the diagnostic path lines that were added.
- If the null path is still not obvious, decompile / inspect `Terraria.Main..cctor` (or the relevant portion of 1.4.6.2) to see the exact `Path.Combine` call.
- Propose and implement a minimal fix in `Program.cs` (or a small Harmony prefix if needed) so the static constructor succeeds.
- Rebuild with the existing `terraturbosetup.ps1` and retest.

The user prefers not to manually copy files around; changes should go into the fork + the setup script so a clean `git pull` + re-run of the script is sufficient.
