# Handoff — continuing on a fresh machine

Snapshot as of **2026-09-01** (last commit on this line of work: step 3 of
DESIGN.md, the Decoy). Read this first, then DESIGN.md, then README.md as
needed.

## Where the project stands

- **v1 round loop: works, playtested** (2-client Studio test, 08-27).
- **Step 1 (scoring + 8-round match arc + podium): playtested and approved**
  (Pavlo, ~08-29).
- **DESIGN.md now carries the 2026-08-31 GHOST SEAT amendment** — read it.
  Every round shows humans+1 answers; the extra seat is the bot OR a "ghost"
  (a real human answer from GhostBank). Kills the count-the-players leak.
- **Step 2 + the ghost seat are IMPLEMENTED but NOT YET PLAYTESTED**
  (08-31): no-bot vote option, one-pool-of-two extra seat, shared plurality
  tally, new reveal copy, 60-char answer cap, Studio matches run 3 rounds.
- **Step 3, the Decoy, is IMPLEMENTED but NOT YET PLAYTESTED** (09-01):
  with 4+ seated humans, 50% of rounds secretly pick one as the Decoy
  (private line in their ANSWER status, countdown ticks included). Wins +7
  by being the SOLE top-voted seat; the twist is revealed ONLY on a win —
  a quiet Decoy round is indistinguishable from a roleless one, on
  purpose. Rolls independently of the bot; a departed Decoy takes the role
  with them. Dials: `DecoyChance` / `DecoyMinHumans` / `PointsDecoyWin`.
- **`GhostBank` is scaffolded EMPTY** — 37 prompt buckets awaiting
  HUMAN-written answers (Pavlo + friends; not AI-written — see the file
  header for why). Until filled, ghost rounds fall back to the generated
  bank with a one-time warn: playable, but the no-bot read is a coin flip.

## First tasks: fill the GhostBank + playtest steps 2 AND 3

1. **Write ghost answers** — open `src/ServerStorage/GhostBank.luau`, answer
   prompts genuinely as yourself, 6-8 each, under 60 chars. Partial filling
   is fine: prompts are drawn randomly, and an unfilled prompt just warns
   and falls back to the generated bank for that round.
2. **Playtest** (2 clients; Studio matches are 3 rounds now so you reach the
   podium fast):
   - Board always shows one MORE answer than there are humans, every round.
   - VOTE phase has the green "no bot this round" row under the seats.
   - Vote no-bot in a ghost round -> +3 at the result; the reveal labels the
     extra seat "a human, from another lobby".
   - Vote no-bot in a bot round -> nothing; if no-bot takes the plurality,
     the result reads "the lobby called no-bot — the bot escaped".
   - Ties still convict nobody.
3. **Playtest step 3** (Test -> Clients and Servers -> Players: **4** — the
   Decoy needs 4+ humans, so 2 clients never roll it):
   - Across a few rounds (~50% roll), exactly ONE client's status reads
     "…and the DECOY. get voted out as the bot." — the other three see the
     normal line, and nothing anywhere else hints a Decoy exists.
   - Everyone votes the Decoy's seat -> the result line reads
     "<Seat> was the DECOY — fooled you all (+7)", the reveal row is
     tagged "— THE DECOY", and their score jumps +7.
   - A round where the Decoy is NOT sole-top-voted (or ties) reveals
     nothing Decoy-related at all — the important negative check.
   - With only 2-3 clients seated, the Decoy line must never appear.
4. Any red errors: server window -> View -> Output.

Then continue the DESIGN.md build order: **step 4 = spectator-voters**
(9th+ human votes without a seat).

Two facts the 08-29 session surfaced, still true:

- **The Decoy needs 4+ humans**, so step 3 is the first step that cannot be
  2-client playtested — use Test -> Clients and Servers -> Players: 4.
- **The BUILT AnswerBank still holds only 2 prompts** (of 37 in
  tools/prompts.json), so prompts repeat ~4x per match and distort any read
  on difficulty. Generating + reviewing the remaining 35 buckets is content
  work that should land before judging whether step 2/3 are fun. The
  GhostBank has all 37 buckets scaffolded and shares the same constraint.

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
