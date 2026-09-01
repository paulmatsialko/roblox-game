--!strict
-- Tuning dials for the round loop. MinPlayers is set low on purpose so you can
-- test alone in Studio with a couple of fake clients.

return {
	MinPlayers = 2,

	-- Chance the round's EXTRA seat is the bot. When the roll fails the extra
	-- seat is the ghost instead (a real human answer from GhostBank), so the
	-- board always shows humans+1 answers and counting reveals nothing
	-- (DESIGN.md amendment, 2026-08-31). Deliberately not 1.0 — if every round
	-- has a bot, players solve it by elimination instead of by reading.
	BotChance = 0.75,

	-- Chance the EXTRA seat (bot or ghost alike) answers with nothing, like a
	-- human who ran out of time. Applied identically to both pools on purpose:
	-- if only the bot could fall silent, a silent extra seat would be a tell.
	BotSilenceChance = 0.12,

	AnswerSeconds = 45,
	VoteSeconds = 30,
	RevealSeconds = 10,
	IntermissionSeconds = 8,

	-- Match arc (DESIGN.md, step 1). A match is a fixed number of rounds, then
	-- a podium and a points reset — the "one more game" hook.
	RoundsPerMatch = 8,
	-- Studio playtests get short matches so every session reaches the podium
	-- without ceremony. Live servers ignore this.
	StudioRoundsPerMatch = 3,

	PointsCorrectVote = 3,
	PointsNoBotCall = 3,
	PodiumSeconds = 12,

	-- The Decoy (DESIGN.md step 3) — the Jester: a secret per-round role that
	-- WINS by being voted out as the bot. Rolls independently of the bot (all
	-- four combos are legal), only with enough humans that the role can hide.
	-- The payout is deliberately large: it's rare, it's hard, and its EV must
	-- beat quietly farming +3s or nobody performs.
	DecoyChance = 0.5,
	DecoyMinHumans = 4,
	PointsDecoyWin = 7,

	-- Typing cap, and the phase-2 harvest gate mirrors it: answers are short
	-- by design — an unlimited box turns essay-length into an "obviously
	-- human" flex that trivializes the read (DESIGN.md amendment).
	MaxAnswerLength = 60,

	-- The vote token for "no bot this round". Competes in the SAME plurality
	-- pool as the seats: if it takes the strict plurality, nobody is convicted.
	NoBotVote = "NO_BOT",

	-- Anonymous per-round identities. Real usernames are never shown until the
	-- result phase; this is what kills profile-sniping and friend collusion.
	-- Eight colours = up to SEVEN humans + the always-present extra seat
	-- (bot or ghost). The 8th+ human waits out the round (spectator-voters
	-- are step 4).
	SeatNames = {
		"Red", "Blue", "Green", "Yellow",
		"Purple", "Orange", "Pink", "Cyan",
	},

	NoAnswerText = "(said nothing)",
}
