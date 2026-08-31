# Spot the Bot — game design (milestone 2)

The v1 round loop works: anonymous seats, prompt → answers → vote → reveal,
sometimes no bot. This doc pins down the game *around* that loop before any
more gameplay code gets written. Decisions here were made 2026-08-27.

## The three pillars

1. **It's a reading game.** Every mechanic must reward reading answers
   carefully. Anything that lets players win without reading is a bug.
2. **Nothing is ever guaranteed.** No guaranteed bot, no guaranteed Decoy.
   The moment a round composition is certain, it's solvable by elimination.
3. **One performer, many readers.** Exactly one human per round may have an
   incentive to look bot-like. If everyone has that incentive, reads drown in
   noise (this is why Fibbage-style "everyone scores for fooling" was
   rejected).

## Match shape

- A **match is 8 rounds**, then a **podium** (top 3 by points), then a fresh
  match. Discrete matches give a win moment and a "one more game" hook.
- Points reset every match. Seats, roles, and prompts reshuffle every round
  (unchanged from v1).
- Late joiners spectate until the next **round**; they join the match
  mid-stream with 0 points. Fine — matches are short.

## The Decoy (the three-way mind game)

A secret per-round role, structurally the Town of Salem Jester: the Jester
wins by getting lynched, the **Decoy wins by getting voted out as the bot**.

- At round start, with `DecoyChance` (start: 0.5) and **only when ≥4 humans**
  are seated, one human seat is privately told: *"You are the Decoy. Get
  voted out."* No one else learns the role exists this round.
- The Decoy does **not** know whether the round has a real bot. Bot and Decoy
  roll independently; all four combos are legal:

  | | Bot | No bot |
  |---|---|---|
  | **Decoy** | full three-way read | Decoy at max power: the lobby can "catch" a bot that never existed |
  | **No decoy** | v1 classic round | the round that keeps "no bot" votes honest |

- The Decoy votes like everyone else (their vote is misdirection fuel) and
  can score for a correct bot read like everyone else.
- Voters must now separate three things: *actual bot*, *human performing
  bot*, *human being naturally weird*. That's the game.

## Voting change: the "no bot" option

Individual scoring needs a way to express the no-bot read, so the vote UI
gains an explicit **"no bot this round"** choice alongside the seats.
(v1 had no way to say it — the lobby could only convict or time out.)

## Scoring (per round, per player)

| Event | Points |
|---|---|
| You voted the seat that was the **actual bot** | **+3** |
| You voted **"no bot"** and there was no bot | **+3** |
| You are the **Decoy** and you are the (sole) top-voted seat | **+7** |
| Anything else (wrong seat, missed no-bot call, no vote) | 0 |

- No negative points. Losing the round *is* the penalty; going negative
  feels bad in a party game and invites griefing-by-tilt.
- No points for drawing votes as a regular human (pillar 3).
- The Decoy payout is deliberately large: it's rare (needs the role, needs
  the top vote), it's hard, and its EV must beat quietly farming +3s or
  nobody performs.
- **Top-voted** = strict plurality. A tie for first = no conviction: bot
  escapes, Decoy doesn't score. Ties are the lobby failing to agree, and
  that should feel like a collective whiff.

## Player count rules

- **2–3 players**: casual mode — v1 behavior, no Decoy, scores still count.
  It's the warm-up while a lobby fills.
- **4–8 players**: full game.
- **9+ players**: seats cap at 8 (the colour list). Extras become
  **spectator-voters**: they see the board, vote, and score like anyone
  else, but hold no seat, write no answer, and can't be the Decoy or be
  voted. Rotation into seats between rounds, longest-waiting first.
- **Mid-round leaver**: their seat stays with whatever it had (answer stays
  on the board; unanswered becomes `(said nothing)`). Their vote, if
  uncast, is simply missing. A leaving Decoy fizzles the role — no reroll
  mid-round.

## New Config dials

```
RoundsPerMatch   = 8
DecoyChance      = 0.5
DecoyMinPlayers  = 4
PointsCorrectVote = 3
PointsNoBotCall   = 3
PointsDecoyWin    = 7
MaxSeats          = 8   -- already implicit in SeatNames
```

## Explicitly deferred (do not build yet)

- **Text filtering** (`TextService:FilterStringAsync`, fail-closed to
  `(said nothing)`) — **required before the game is ever published**, but
  invisible in Studio testing, so it lands with the pre-publish pass.
- Physical world / scene (table, board, vote pads). UI-first until the
  loop-with-scoring is fun. The loop must carry the game on a baseplate.
- Persistence (DataStore lifetime stats, leaderboards), cosmetics, ranks.
- More prompt/answer-bank content beyond the 37 prompts.

## Build order for this milestone

1. Scoring state + podium: points, 8-round match arc, end screen.
2. "No bot" vote option (UI + server tally).
3. Decoy role: assignment, private notify, payout, tie rules.
4. Spectator-voters + seat rotation (only matters at 9+, can trail).

Each step is playtestable on its own; ship them in that order.

---

# Amendment — the ghost seat (decided 2026-08-31)

Playtesting thinking exposed a structural leak in round composition: the bot
was an EXTRA seat appended after the humans, so anyone who counts the player
list solves "is there a bot?" by arithmetic (N answers = no bot, N+1 = bot),
and a full 8-human lobby could never receive a bot at all — two round-type
certainties, both violations of pillar 2. Fix decided the same day:

## The rule

**Every round shows exactly humans + 1 answers.** The extra seat is anonymous
and shuffled like any other. Its author is one of two pools:

- **Bot round:** the machine pool — the generated `AnswerBank` (unchanged).
- **No-bot round:** the **ghost pool** — an answer genuinely written by a
  human being, for this exact prompt, at some earlier time. Never by anyone
  in the current lobby.

"No bot this round" therefore keeps a crisp, honest meaning: *every answer on
this board was written by a human.* The read becomes a true machine-vs-human
judgment on one planted answer, and counting tells you nothing, ever.

Rejected alternatives, for the record: accepting the count leak (dies the
moment someone posts the trick in chat); having the bot replace a human's
answer (the replaced player notices and becomes an informed voter); filling
the ghost seat from the same generated bank as the bot (bot rounds and no-bot
rounds become identically distributed — the no-bot call collapses to a coin
flip *by construction*).

## The ghost pool, two phases

- **Phase 1 (ships with step 2):** `GhostBank` — a second per-prompt bank
  whose answers are hand-written by actual humans (Pavlo + friends) genuinely
  answering the prompts. NOT AI-authored, not persona-imitation — the pool's
  entire value is that it is the real thing. ~6–8 answers per prompt suffices.
- **Phase 2 (rides the pre-publish DataStore + filtering work):** harvest
  real player answers as a side effect of play. Per-prompt buckets only — an
  answer replays exclusively on the prompt it was written for, so fit is
  structural. Gates at store time: Roblox text filter, non-empty, not
  `(said nothing)`, length within the typing cap, not a duplicate of the
  bucket. Serve rules: never to a lobby containing the answer's author
  (store authorUserId; exclude), dedup against the live board, uniform
  random pick — deliberately NO fooled-people-based promotion, because that
  feedback loop selects for bot-looking human answers and erodes the very
  distinction the mechanic depends on.

## Consequences

- **Seat cap:** humans cap at 7 seats; the 8th colour belongs to the extra
  seat. The 8th+ human becomes the first spectator-voter when step 4 lands.
- **Voting plurality:** "no bot" competes in the SAME plurality pool as the
  seats (a ninth candidate, in effect). If it takes the strict plurality,
  nobody is convicted — bot escapes, Decoy cannot score. One tally rule,
  and a Decoy must out-perform the no-bot consensus, which is the intended
  three-way game.
- **Reveal copy** gains the new outcomes: bot round + no-bot plurality →
  "the bot escaped"; no-bot round + no-bot plurality → "called it — all
  human"; no-bot round + a seat convicted → the lobby whiffed on a human.

## New/changed Config dials

```
MaxAnswerLength  = 60    -- typing cap; harvest gate mirrors it
GhostPoolCap     = 150   -- phase 2, per prompt, evict oldest
MaxSeats         = 8     -- unchanged, but now = 7 humans + the extra seat
RoundsPerMatch   = 8     -- Studio override: 3, so playtests reach the podium
```

## Build-order impact

Step 2 grows from "no-bot vote option" to: ghost-seat composition + GhostBank
(phase 1) + no-bot vote option + tally/plurality rule + reveal copy + the
Studio round-count override. Steps 3–4 unchanged. Phase 2 harvesting is NOT
part of this milestone; it lands with the pre-publish pass.
