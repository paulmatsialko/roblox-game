# Handoff — continuing on a fresh machine

Snapshot as of **2026-08-27** (last commit on this line of work: step 1 of
DESIGN.md). Read this first, then DESIGN.md, then README.md as needed.

## Where the project stands

- **v1 round loop: works, playtested** (2-client Studio test, 08-27). Answers,
  voting, reveal, no-bot rounds — all functioning. Gameplay feel approved.
- **DESIGN.md is the approved milestone-2 plan** (matches, scoring, the Decoy
  role). Don't re-litigate it — it was decided deliberately on 08-27.
- **Step 1 of the build order (scoring + 8-round match arc + podium) is
  IMPLEMENTED but NOT YET PLAYTESTED.** It compiled/built cleanly but nobody
  has run it. Do not build step 2 on top of it until it's been validated.

## First task: playtest step 1

Two clients via **Test → Clients and Servers → Players: 2 → Start**, then check:

1. HUD chip (top right) shows **"round 1/8 · 0 pts"** and the counter climbs
   each round.
2. Vote the actual bot → **+3** at the result screen (a "+points: name" line
   appears, HUD updates). Vote wrong → nothing.
3. A **no-bot round awards nobody anything** — this is EXPECTED until step 2
   adds the "no bot" vote option, not a bug.
4. After round 8's result: **PODIUM** screen (standings, ~12s), then a fresh
   match at round 1/8 with 0 pts.
5. If a playtest was already running when code synced: stop and re-Start it —
   live sync only updates the edit place.

Any red errors: server window → View → Output.

Then continue the DESIGN.md build order: **step 2 = the "no bot" vote option**
(UI + server tally + its +3), then the Decoy, then spectator-voters.

## Machine setup (from zero)

1. Clone this repo.
2. Install **Rokit** (toolchain manager): grab the release from
   https://github.com/rojo-rbx/rokit (or its install script), run
   `rokit self-install`, open a fresh shell (it adds `~/.rokit/bin` to PATH).
3. In the repo: `rokit install` — installs the **pinned Rojo 7.7.0** from
   `rokit.toml`. (Don't install a different Rojo version; plugin and CLI must
   match majors.)
4. Studio plugin, either way works:
   - `rojo plugin install` (CLI-managed, drops an .rbxm in the local plugins
     folder), or
   - Creator Store asset **13916111004** ("Rojo", the official Rojo 7 plugin)
     — install from create.roblox.com.
5. `rojo serve` in the repo, open **any place in Studio** (a Baseplate is
   fine — the start screen has no plugin UI; the toolbar only exists inside
   an open place), Rojo button → **Connect** (localhost:34872).
6. `src/` syncs into the place. Sanity check in Explorer:
   ServerScriptService → Server, ReplicatedStorage → Shared,
   StarterPlayerScripts → Client.

Gotchas already learned the hard way:
- "Manage Plugins" NEVER lists file-based plugins — that screen is Creator
  Store installs only. The Rojo button lives in the toolbar of an open place.
- The Studio place file is disposable; the repo is the only source of truth.
  Never edit scripts inside Studio while Rojo is connected.
- The answer-generation toolchain (`tools/`) is Python and offline-only; it
  never runs at play time. See README for the pipeline.

## Standing constraints (do not drop these)

- **Text filtering is NOT implemented and is REQUIRED before publishing**
  (`TextService:FilterStringAsync`, fail-closed to `(said nothing)`, in
  `SubmitAnswer`). Deliberately deferred, tracked in DESIGN.md. Note: Studio
  doesn't visibly censor even once implemented — only a published game does.
- No runtime AI, ever — the bot answers come from the reviewed bank
  (README explains why). No API keys near the game.
- ~37 prompts in the bank ≈ 4–5 matches before repeats; the content pipeline
  is the eventual retention ceiling (future work, not now).

## Multi-machine / multi-session etiquette

More than one machine and more than one Claude session touch this repo
(game side and tools/ side). **Pull before starting, push when pausing** —
non-fast-forward rejects here are normal; rebase over the other line's
commits (they're usually in tools/ and won't conflict).
