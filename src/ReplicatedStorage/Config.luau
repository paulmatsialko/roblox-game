--!strict
-- Tuning dials for the round loop. MinPlayers is set low on purpose so you can
-- test alone in Studio with a couple of fake clients.

return {
	MinPlayers = 2,

	-- Chance a round contains a bot at all. Deliberately not 1.0 — if every
	-- round has a bot, players solve it by elimination instead of by reading.
	BotChance = 0.75,

	-- Chance the bot answers with nothing at all, like a human who ran out of
	-- time. Small on purpose: its only job is to break the tell that a
	-- "(said nothing)" seat is guaranteed to be human.
	BotSilenceChance = 0.12,

	AnswerSeconds = 45,
	VoteSeconds = 30,
	RevealSeconds = 10,
	IntermissionSeconds = 8,

	-- Match arc (DESIGN.md, step 1). A match is a fixed number of rounds, then
	-- a podium and a points reset — the "one more game" hook.
	RoundsPerMatch = 8,
	PointsCorrectVote = 3,
	PodiumSeconds = 12,

	-- Anonymous per-round identities. Real usernames are never shown until the
	-- result phase; this is what kills profile-sniping and friend collusion.
	SeatNames = {
		"Red", "Blue", "Green", "Yellow",
		"Purple", "Orange", "Pink", "Cyan",
	},

	NoAnswerText = "(said nothing)",
}
