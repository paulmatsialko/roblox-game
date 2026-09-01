--!strict
-- The round loop. Everything the players experience happens here.
--
--   INTERMISSION -> ANSWER -> REVEAL -> VOTE -> RESULT -> (repeat)
--   ...and every RoundsPerMatch rounds: -> PODIUM -> points reset -> new match
--
-- The "bot" is not an AI at runtime. It is a seat that draws from a bank of
-- pre-generated, human-reviewed answers (see tools/generate_answers.py). From
-- the players' side that is indistinguishable, because in a prompt round the
-- bot is not reacting to anything — it just answers the prompt like everyone.
--
-- THE GHOST SEAT (DESIGN.md amendment, 2026-08-31): every round shows exactly
-- humans+1 answers. The extra seat is the bot OR a "ghost" — a real human
-- answer from GhostBank — so counting the board against the player list
-- reveals nothing, and "no bot" means "every answer here was written by a
-- person".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AnswerBank = require(ServerStorage.AnswerBank)
local GhostBank = require(ServerStorage.GhostBank)

local rng = Random.new()

-- Short matches in Studio so every playtest reaches the podium; live servers
-- use the real arc.
local ROUNDS_PER_MATCH = if RunService:IsStudio()
	then Config.StudioRoundsPerMatch
	else Config.RoundsPerMatch

-- Round state, rebuilt every round.
local prompt: string = ""
local seatOf: { [Player]: string } = {}
local answerOf: { [string]: string } = {} -- seat -> answer text
local voteOf: { [Player]: string } = {}   -- voter -> seat OR Config.NoBotVote
local botSeat: string? = nil
local ghostSeat: string? = nil
local decoyPlayer: Player? = nil -- the Jester seat (DESIGN.md step 3); nil most rounds

-- Match state. Unlike seats, points follow the PLAYER across the round
-- reshuffles; a match is RoundsPerMatch rounds, then a podium and a reset.
local matchRound = 0
local pointsOf: { [Player]: number } = {}

local promptList: { string } = {}
for key in AnswerBank do
	table.insert(promptList, key)
end
table.sort(promptList) -- stable order so shuffling is the only randomness

local function shuffled<T>(list: { T }): { T }
	local copy = table.clone(list)
	for i = #copy, 2, -1 do
		local j = rng:NextInteger(1, i)
		copy[i], copy[j] = copy[j], copy[i]
	end
	return copy
end

local function broadcast(phase: string, payload: { [string]: any })
	payload.phase = phase
	Remotes.RoundState:FireAllClients(payload)
end

-- Wait `seconds`, pushing a countdown to clients once a second. Returns early
-- if `done()` says everyone has already acted.
local function countdown(seconds: number, phase: string, done: (() -> boolean)?)
	for remaining = seconds, 1, -1 do
		if done and done() then
			return
		end
		Remotes.RoundState:FireAllClients({ phase = phase, tick = remaining })
		task.wait(1)
	end
end

local function activePlayers(): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		table.insert(list, player)
	end
	return list
end

-- Standings sorted best-first, safe to send to clients. UserId lets each
-- client find its own row without trusting display names to be unique.
local function standings(): { { name: string, userId: number, points: number } }
	local rows = {}
	for player, points in pointsOf do
		table.insert(rows, { name = player.DisplayName, userId = player.UserId, points = points })
	end
	table.sort(rows, function(a, b)
		if a.points ~= b.points then
			return a.points > b.points
		end
		return a.name < b.name -- stable display order among ties
	end)
	return rows
end

local function pickFromPool(pool: { string }, taken: { [string]: boolean }): string
	local options = shuffled(pool)
	for _, candidate in options do
		if not taken[string.lower(candidate)] then
			return candidate
		end
	end
	return options[1] -- everything collided; vanishingly unlikely
end

local warnedEmptyGhost: { [string]: boolean } = {}

-- The ghost pool for a prompt. Falls back to the generated bank while the
-- hand-written GhostBank bucket is still empty — playable, but the no-bot
-- read is a coin flip there (see GhostBank header), so it warns once.
local function ghostPool(): { string }
	local bucket = GhostBank[prompt]
	if bucket and #bucket > 0 then
		return bucket
	end
	if not warnedEmptyGhost[prompt] then
		warnedEmptyGhost[prompt] = true
		warn(`[RoundService] GhostBank has no answers for "{prompt}" — falling back to AnswerBank`)
	end
	return AnswerBank[prompt]
end

local function runRound()
	local players = activePlayers()
	if #players < Config.MinPlayers then
		if #players == 0 then
			-- Lobby emptied out: a fresh crowd should not inherit round 6/8 of a
			-- match nobody here played.
			matchRound = 0
			pointsOf = {}
		end
		broadcast("INTERMISSION", {
			message = `waiting for players ({#players}/{Config.MinPlayers})`,
		})
		task.wait(2)
		return
	end

	-- Reset.
	seatOf, answerOf, voteOf, botSeat, ghostSeat, decoyPlayer = {}, {}, {}, nil, nil, nil
	prompt = promptList[rng:NextInteger(1, #promptList)]
	matchRound += 1

	-- Late joiners enter the match mid-stream at zero.
	for _, player in players do
		pointsOf[player] = pointsOf[player] or 0
	end

	-- Assign anonymous seats. Shuffling both lists means seat colour carries no
	-- information across rounds — "Red" is a different person every time.
	-- Humans cap at #seats - 1: the last colour ALWAYS belongs to the extra
	-- seat, so the board is humans+1 every round and counting reveals nothing.
	-- An 8th+ human sits this round out (spectator-voters are step 4).
	local seats = shuffled(Config.SeatNames)
	local order = shuffled(players)
	local maxHumans = #seats - 1
	while #order > maxHumans do
		table.remove(order)
	end
	for index, player in order do
		seatOf[player] = seats[index]
	end

	-- THE DECOY (DESIGN.md step 3). Rolls INDEPENDENTLY of the bot — all four
	-- bot×decoy combos are legal, and the Decoy never learns whether a real
	-- bot is in play. Only with enough humans that a performance can hide in
	-- the crowd; below that, casual mode (no role, scores still count).
	if #order >= Config.DecoyMinHumans and rng:NextNumber() < Config.DecoyChance then
		decoyPlayer = order[rng:NextInteger(1, #order)]
	end

	-- The always-present extra seat. The only question is which pool fills it:
	-- the bot (machine pool) or the ghost (human pool). Voters can't tell
	-- which seat is the extra — that's the whole point.
	local seatCount = #order
	local extraSeat = seats[seatCount + 1]
	if rng:NextNumber() < Config.BotChance then
		botSeat = extraSeat
	else
		ghostSeat = extraSeat
	end

	-- ANSWER -------------------------------------------------------------
	for player, seat in seatOf do
		Remotes.RoundState:FireClient(player, {
			phase = "ANSWER",
			prompt = prompt,
			seat = seat,
			seconds = Config.AnswerSeconds,
			round = matchRound,
			roundsPerMatch = ROUNDS_PER_MATCH,
			-- The private tell. Only the Decoy's own payload carries it; nobody
			-- else learns the role exists this round (nil is omitted on the wire).
			isDecoy = if player == decoyPlayer then true else nil,
		})
	end
	countdown(Config.AnswerSeconds, "ANSWER", function()
		local answered = 0
		for _, seat in seatOf do
			if answerOf[seat] then
				answered += 1
			end
		end
		return answered >= seatCount
	end)

	for _, seat in seatOf do
		if not answerOf[seat] then
			answerOf[seat] = Config.NoAnswerText
		end
	end

	-- Fill the extra seat from its pool. The silence roll applies identically
	-- to bot and ghost — if only the bot could time out, a silent extra seat
	-- would be a tell.
	local fillSeat = botSeat or ghostSeat
	if fillSeat then
		if rng:NextNumber() < Config.BotSilenceChance then
			answerOf[fillSeat] = Config.NoAnswerText
		else
			local taken = {}
			for _, text in answerOf do
				taken[string.lower(text)] = true
			end
			local pool = if botSeat then AnswerBank[prompt] else ghostPool()
			answerOf[fillSeat] = pickFromPool(pool, taken)
		end
	end

	-- REVEAL -------------------------------------------------------------
	local board = {}
	for seat, text in answerOf do
		table.insert(board, { seat = seat, text = text })
	end
	board = shuffled(board)

	broadcast("REVEAL", { prompt = prompt, board = board, seconds = Config.RevealSeconds })
	task.wait(Config.RevealSeconds)

	-- VOTE ---------------------------------------------------------------
	broadcast("VOTE", { prompt = prompt, board = board, seconds = Config.VoteSeconds })
	countdown(Config.VoteSeconds, "VOTE", function()
		local cast = 0
		for _ in voteOf do
			cast += 1
		end
		return cast >= seatCount
	end)

	-- RESULT -------------------------------------------------------------
	-- "No bot" votes land in the SAME tally as the seats (a ninth candidate,
	-- in effect — DESIGN.md amendment): one plurality rule decides everything.
	local tally: { [string]: number } = {}
	for _, choice in voteOf do
		tally[choice] = (tally[choice] or 0) + 1
	end

	-- Strict plurality. `tally` iteration order is undefined, so the top score
	-- is found first, then the choices holding it — a tie for the top is a
	-- SPLIT lobby: nobody is voted out, no-bot isn't "called", and nobody gets
	-- a lucky win off it.
	local top = 0
	for _, count in tally do
		if count > top then
			top = count
		end
	end
	local leaders = {}
	for choice, count in tally do
		if count == top then
			table.insert(leaders, choice)
		end
	end
	local soleLeader = if #leaders == 1 then leaders[1] else nil
	local lobbyCalledNoBot = soleLeader == Config.NoBotVote
	local accused = if soleLeader ~= nil and not lobbyCalledNoBot then soleLeader else nil
	local tied = #leaders > 1

	local reveal = {}
	for player, seat in seatOf do
		table.insert(reveal, { seat = seat, name = player.DisplayName })
	end

	-- Scoring (DESIGN.md step 2): +PointsCorrectVote for voting the actual
	-- bot; +PointsNoBotCall for voting "no bot" in a ghost round. Individual
	-- calls score regardless of what the lobby's plurality decided.
	local scorers = {}
	for player, choice in voteOf do
		if not pointsOf[player] then
			continue
		end
		if botSeat and choice == botSeat then
			pointsOf[player] += Config.PointsCorrectVote
			table.insert(scorers, player.DisplayName)
		elseif not botSeat and choice == Config.NoBotVote then
			pointsOf[player] += Config.PointsNoBotCall
			table.insert(scorers, player.DisplayName)
		end
	end
	-- Decoy payout (DESIGN.md step 3): the Decoy wins by being the SOLE
	-- top-voted seat — `accused` already encodes strict plurality, so a tie or
	-- a no-bot call pays nothing. A departed Decoy can't win (their seat left
	-- `seatOf` with them). The role stays secret on a loss: the reveal flag is
	-- only ever set on a win, so a quiet Decoy round is indistinguishable from
	-- a roleless one — which is what keeps every conviction a three-way read.
	local jester = decoyPlayer -- local snapshot so strict-mode narrowing holds
	local decoySeat = if jester then seatOf[jester] else nil
	local decoyWinSeat: string? = nil
	if jester and decoySeat and accused == decoySeat and pointsOf[jester] then
		decoyWinSeat = decoySeat
		pointsOf[jester] += Config.PointsDecoyWin
		table.insert(scorers, jester.DisplayName)
	end
	table.sort(scorers)

	broadcast("RESULT", {
		botSeat = botSeat,
		ghostSeat = ghostSeat,
		decoyWinSeat = decoyWinSeat,
		accused = accused,
		lobbyCalledNoBot = lobbyCalledNoBot,
		tied = tied,
		tally = tally,
		reveal = reveal,
		-- Detectives only win by naming the bot. Voting someone out on a
		-- bot-free round is a loss, and a split vote (no clear accusation) is
		-- not a win either — accused is nil there, so this stays false.
		detectivesWin = (botSeat ~= nil and accused == botSeat),
		scorers = scorers,
		scores = standings(),
		round = matchRound,
		roundsPerMatch = ROUNDS_PER_MATCH,
		seconds = Config.IntermissionSeconds,
	})
	task.wait(Config.IntermissionSeconds)

	-- PODIUM -------------------------------------------------------------
	if matchRound >= ROUNDS_PER_MATCH then
		broadcast("PODIUM", {
			scores = standings(),
			seconds = Config.PodiumSeconds,
		})
		task.wait(Config.PodiumSeconds)
		matchRound = 0
		pointsOf = {}
	end
end

Remotes.SubmitAnswer.OnServerEvent:Connect(function(player, text)
	local seat = seatOf[player]
	if not seat or typeof(text) ~= "string" then
		return
	end
	if answerOf[seat] then
		return -- already answered; no take-backs
	end
	text = string.sub(text, 1, Config.MaxAnswerLength)
	if #text == 0 then
		return
	end
	answerOf[seat] = text
end)

Remotes.SubmitVote.OnServerEvent:Connect(function(player, choice)
	if not seatOf[player] or typeof(choice) ~= "string" then
		return
	end
	if choice == seatOf[player] then
		return -- can't vote for yourself
	end
	-- A vote is a seat on this round's board, or the "no bot" call.
	if choice ~= Config.NoBotVote and not answerOf[choice] then
		return
	end
	voteOf[player] = choice
end)

Players.PlayerRemoving:Connect(function(player)
	seatOf[player] = nil
	voteOf[player] = nil
	pointsOf[player] = nil
	if player == decoyPlayer then
		decoyPlayer = nil -- a departed Decoy takes the role with them; no payout
	end
end)

while true do
	local ok, err = pcall(runRound)
	if not ok then
		warn(`[RoundService] round failed: {err}`)
		task.wait(2)
	end
end
