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
