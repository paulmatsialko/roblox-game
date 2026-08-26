--!strict
-- Tuning dials for the round loop. MinPlayers is set low on purpose so you can
-- test alone in Studio with a couple of fake clients.

return {
	MinPlayers = 2,

	-- Chance a round contains a bot at all. Deliberately not 1.0 — if every
	-- round has a bot, players solve it by elimination instead of by reading.
	BotChance = 0.75,

	AnswerSeconds = 45,
	VoteSeconds = 30,
	RevealSeconds = 10,
	IntermissionSeconds = 8,

	-- Anonymous per-round identities. Real usernames are never shown until the
	-- result phase; this is what kills profile-sniping and friend collusion.
	SeatNames = {
		"Red", "Blue", "Green", "Yellow",
		"Purple", "Orange", "Pink", "Cyan",
	},

	NoAnswerText = "(said nothing)",
}
