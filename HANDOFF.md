# Handoff — continuing on a fresh machine

Snapshot as of **2026-08-29** (step 1 of DESIGN.md playtested and validated).
Read this first, then DESIGN.md, then README.md as needed.

## Where the project stands

- **v1 round loop: works, playtested** (2-client Studio test, 08-27). Answers,
  voting, reveal, no-bot rounds — all functioning. Gameplay feel approved.
- **DESIGN.md is the approved milestone-2 plan** (matches, scoring, the Decoy
  role). Don't re-litigate it — it was decided deliberately on 08-27.
- **Step 1 (scoring + 8-round match arc + podium): PLAYTESTED AND WORKING**
  (2-client Studio test, 08-29). Scoring, HUD chip, and the match arc all
  behaved. Step 1 is validated; the build order can move on.

## First task: fix the bot-count leak (BEFORE step 2)

This was parked as build-order step 4 ("spectator-voters, only matters at 9+,
can trail"). That assessment was wrong — it matters at 5+ and it blocks the
next two steps. Move it to the front.

**The leak.** `RoundService` seats the bot in an EXTRA seat:

    botSeat = seats[seatCount + 1]

So with N players a bot round shows N+1 answers and a bot-free round shows N.
Anyone comparing the board against the player list knows, with certainty,
every round. In v1 that was survivable (knowing a bot exists ≠ knowing which
seat). It is not survivable now:

- **Step 2** pays +3 for correctly calling "no bot". If bot presence is
  countable, that is free points for arithmetic rather than reading — the
  exact inversion of pillar 1.
- **Step 3's** best round is the one DESIGN.md calls the Decoy at max power:
  no bot, and the lobby convicts the Decoy anyway. That round *cannot happen*
  if players can count. The leak specifically deletes the Decoy's best case.

It also contradicts pillar 2 head-on ("the moment a round composition is
certain, it's solvable by elimination").

**The fix is step 4 brought forward.** Make the seat count FIXED per round
instead of equal to the player count; extras spectate. With 6 seats and 7
players: no-bot round seats 6 humans, bot round seats 5 humans + bot, one
person spectates either way, and the board always shows 6. Nothing to count.
Caveat: needs at least one spare human, so small lobbies can't disguise it —
simply don't roll a bot when the lobby is too small (DESIGN.md already calls
2–3 casual mode).

Revised order: **seating fix → step 2 (no bot vote) → step 3 (Decoy) →
step 4 remainder (seat rotation at 9+)**.

## Known constraint: the Decoy cannot be solo-playtested

The Decoy needs ≥4 humans by design (`DecoyMinPlayers`). Every playtest so far
has been 2-client Studio. Steps 1 and 2 are solo-testable; **step 3 is the
first thing that fundamentally is not.** Line up the friend before building
it, not after.

Also build the real answer bank before any 4-person session — see below.

## Playtest checklist (kept for re-runs after changes)

Two clients via **Test → Clients and Servers → Players: 2 → Start**:

1. HUD chip (top right) shows **"round 1/8 · 0 pts"**, counter climbs.
2. Vote the actual bot → **+3** ("+points: name" line, HUD updates).
3. A **no-bot round awards nobody** — expected until step 2 exists.
4. After round 8: **PODIUM** (~12s), then a fresh match at 1/8, 0 pts.
5. If a playtest was already running when code synced: stop and re-Start —
   live sync only updates the edit place.

Any red errors: server window → View → Output.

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

**Rokit is optional.** It only pins the Rojo version from `rokit.toml`; it is
convenience, not a dependency. Installing Rojo 7.7.0 directly works the same
(this is what the Desktop machine does). Grab the RELEASE asset
`rojo-7.7.0-windows-x86_64.zip` from the repo's *Releases* page — NOT the
green "Code → Download ZIP" button, which gives Rust source with no .exe in
it. Then either put `rojo.exe` on PATH, or skip PATH and serve by full path,
passing the project explicitly so the working directory doesn't matter:

    C:\Users\Pavelko\bin\rojo.exe serve "C:\...\rblox\default.project.json"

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
- **The BUILT bank is still only 2 prompts / 50 answers.** The 820 generated
  answers sit in `tools/answers_raw.json` behind the human review gate and
  have never been built into `AnswerBank.luau`. That was tolerable for v1, but
  a match is now 8 rounds — with 2 prompts each one repeats ~4x per match,
  drawing from the same 25-answer pool, so answers become recognisable by
  round 3 and the bot reads as far more catchable than it is. Fine for
  checking mechanics; it will corrupt any real read on difficulty. Review and
  build before the 4-person session:

      python tools/check_bank.py --raw --write-review   # regenerates the review file
      # read it, delete anything not shippable, then:
      python tools/generate_answers.py build
      python tools/check_bank.py

## Multi-machine / multi-session etiquette

More than one machine and more than one Claude session touch this repo
(game side and tools/ side). **Pull before starting, push when pausing** —
non-fast-forward rejects here are normal; rebase over the other line's
commits (they're usually in tools/ and won't conflict).
