# Spot the Bot

A Roblox party game. Everyone answers a silly prompt anonymously, the answers go
up on a board, and the lobby votes on which one was written by a bot. Sometimes
there's no bot at all — and voting an innocent seat out on a bot-free round is a
loss, which is what makes those rounds tense.

## How a round plays

```
INTERMISSION → ANSWER → REVEAL → VOTE → RESULT → (repeat)
```

- **ANSWER** — each player gets an anonymous colour seat (Red, Blue, …) and types
  an answer to the prompt. Seat colours are reshuffled every round, so "Red" is a
  different person each time — no profile-sniping, no cross-round collusion.
- **REVEAL** — every answer appears on the board, shuffled, labelled only by seat.
- **VOTE** — players click the seat they think is the bot.
- **RESULT** — the bot (if any) is unmasked, real names are shown, and the lobby
  wins only if its top-voted seat *was* the bot.

Not every round has a bot (`BotChance`, default 0.75) — so you can't solve it by
process of elimination, only by reading.

## The one design decision that shapes everything: no AI at runtime

The "bot" is **not** a live model. It's a seat that draws from a bank of
**pre-generated, human-reviewed** answers (`src/ServerStorage/AnswerBank.luau`).
The game ships that bank and calls no external service while people are playing.

This is deliberate, and it's why the project is split into a game and a toolchain:

- **Roblox holds the experience owner responsible** for AI-generated content shown
  to players. Pre-generating and reviewing every line keeps a human in the loop.
- **An API key can't live safely in a Roblox client.** With offline generation, no
  key ever touches the game — it lives only on your laptop, during generation.
- No runtime latency, cost, or rate-limits on the play path.

So the model spend happens once, offline, on your machine (see *The answer
pipeline* below), and the game itself is self-contained.

## Repo layout

```
default.project.json          Rojo project (maps src/ into a Roblox DataModel)
src/
  ReplicatedStorage/
    Config.luau               Round-loop tuning dials (timings, bot chance, seats)
    Remotes.luau              The three RemoteEvents, created server-side
  ServerScriptService/
    RoundService.server.luau  The whole round loop
  ServerStorage/
    AnswerBank.luau           GENERATED — the bot's answers, keyed by prompt
  StarterPlayerScripts/
    RoundUI.client.luau       Gray-box UI (deliberately ugly — see its header)
tools/
  generate_answers.py         Offline answer-bank generator (Claude → review → build)
  persona.md                  The generation brief (how real players type)
  prompts.json                The prompt list
  answers_raw.json            Generator output, pre-review (edit this by hand)
.githooks/pre-commit          Blocks committing an API key or a real .env
```

## Prerequisites

- **[Rojo](https://rojo.space)** — syncs `src/` into Roblox Studio. Install via a
  toolchain manager ([Rokit](https://github.com/rojo-rbx/rokit) or
  [Aftman](https://github.com/LPGhatguy/aftman)), the Rojo plugin from the Studio
  marketplace, or `cargo install rojo`. You also need the **Rojo Studio plugin** to
  connect Studio to the local server.
- **Roblox Studio.**
- **Python 3.10+** — only for the answer-generation tools, never for gameplay.

## Getting started

### 1. Clone and turn on the secret guard

The pre-commit hook is checked in but **not active until you point git at it** — do
this right after cloning, before you ever create a `.env`:

```sh
git config core.hooksPath .githooks
```

It blocks any commit that stages a `.env` file or contains an `sk-ant-…` key.

### 2. Serve the game into Studio

```sh
rojo serve
```

Then open your place in Studio, open the Rojo plugin, and **Connect**. `src/` now
live-syncs into the DataModel. (To produce a standalone place file instead:
`rojo build -o SpotTheBot.rbxl`.)

### 3. Test with more than one player

`Config.MinPlayers` is 2 so you can test locally. In Studio: **Test → Clients and
Servers**, set the client count to 2 (or more), and **Start**. Each window is a
player; the round loop begins once enough have joined.

## The answer pipeline

Run on your laptop, not in the game. Three steps: generate → **review** → build.

```sh
cd tools
pip install -r requirements.txt
cp .env.example .env          # then paste your key into .env

# 1. Generate. Start with a cheap smoke test, then do a full run.
python generate_answers.py generate --limit 2     # first 2 prompts only
python generate_answers.py generate               # all prompts

# 2. REVIEW answers_raw.json by hand and delete anything you would not ship.
#    This step is not optional — it is what makes the "human-reviewed" claim true.

# 3. Build the reviewed answers into the Luau module the game ships.
python generate_answers.py build
```

- Generation defaults to **`claude-haiku-4-5`** — the cheapest current model, which
  is the right call here: the task is short and high-volume, `persona.md` does the
  steering, and you review every line anyway. Override with `--model` if a prompt
  ever needs more range.
- `generate` is resumable — a crash keeps whatever landed in `answers_raw.json`.
  Use `--fresh` to start that prompt's answers over, `--count N` to set how many per
  prompt (default 50).
- The game only serves prompts that have a bank, so a prompt in `prompts.json`
  without generated answers simply never appears — safe, but low variety. The bank
  currently covers 2 of the 10 prompts.

## Configuration

All in `src/ReplicatedStorage/Config.luau`:

| Key | What it does |
| --- | --- |
| `MinPlayers` | Players needed before a round starts (2 for local testing). |
| `BotChance` | Probability a round contains a bot at all. Below 1.0 on purpose. |
| `AnswerSeconds` / `VoteSeconds` / `RevealSeconds` / `IntermissionSeconds` | Phase lengths. |
| `SeatNames` | The anonymous per-round seat colours. |
| `NoAnswerText` | Shown for a seat that didn't answer in time. |

## Secrets

The Anthropic key lives only in `tools/.env`, which is gitignored and blocked by
the pre-commit hook. `.env.example` is the checked-in template. Never paste a key
into any Luau file — the game never needs one.

## Status & what isn't done yet

The round loop and the generation pipeline work. Before this goes in front of
players you don't control, note:

- **Human answers aren't text-filtered yet.** Roblox requires user-typed text shown
  to other players to pass through `TextService:FilterStringAsync`. Fine for solo
  Studio testing; required before any multi-account test or publish.
- **Bot presence is countable.** The bot occupies an extra seat, so a bot round
  shows one more answer than a bot-free round — deducible from the lobby size. A
  design fix is pending.
- **No scoring or persistence.** A round announces a winner but nothing accrues
  across rounds yet.
