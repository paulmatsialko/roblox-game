--!strict
-- The round loop. Everything the players experience happens here.
--
--   INTERMISSION -> ANSWER -> REVEAL -> VOTE -> RESULT -> (repeat)
--
-- The "bot" is not an AI at runtime. It is a seat that draws from a bank of
-- pre-generated, human-reviewed answers (see tools/generate_answers.py). From
-- the players' side that is indistinguishable, because in a prompt round the
-- bot is not reacting to anything — it just answers the prompt like everyone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local AnswerBank = require(ServerStorage.AnswerBank)

local rng = Random.new()

-- Round state, rebuilt every round.
local prompt: string = ""
local seatOf: { [Player]: string } = {}
local answerOf: { [string]: string } = {} -- seat -> answer text
local voteOf: { [Player]: string } = {}   -- voter -> seat they accused
local botSeat: string? = nil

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

local function pickBotAnswer(taken: { [string]: boolean }): string
	local options = shuffled(AnswerBank[prompt])
	for _, candidate in options do
		if not taken[string.lower(candidate)] then
			return candidate
		end
	end
	return options[1] -- everything collided; vanishingly unlikely
end

local function runRound()
	local players = activePlayers()
	if #players < Config.MinPlayers then
		broadcast("INTERMISSION", {
			message = `waiting for players ({#players}/{Config.MinPlayers})`,
		})
		task.wait(2)
		return
	end

	-- Reset.
	seatOf, answerOf, voteOf, botSeat = {}, {}, {}, nil
	prompt = promptList[rng:NextInteger(1, #promptList)]

	-- Assign anonymous seats. Shuffling both lists means seat colour carries no
	-- information across rounds — "Red" is a different person every time.
	local seats = shuffled(Config.SeatNames)
	local order = shuffled(players)
	for index, player in order do
		seatOf[player] = seats[index]
	end

	-- Does this round even have a bot? Sometimes not, so process of
	-- elimination can't solve it.
	local seatCount = #order
	if rng:NextNumber() < Config.BotChance and seatCount < #seats then
		botSeat = seats[seatCount + 1]
	end

	-- ANSWER -------------------------------------------------------------
	for player, seat in seatOf do
		Remotes.RoundState:FireClient(player, {
			phase = "ANSWER",
			prompt = prompt,
			seat = seat,
			seconds = Config.AnswerSeconds,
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

	if botSeat then
		-- Once in a while the bot just says nothing, like a human who timed out,
		-- so a "(said nothing)" seat can't be read as guaranteed-human.
		if rng:NextNumber() < Config.BotSilenceChance then
			answerOf[botSeat] = Config.NoAnswerText
		else
			local taken = {}
			for _, text in answerOf do
				taken[string.lower(text)] = true
			end
			answerOf[botSeat] = pickBotAnswer(taken)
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
	local tally: { [string]: number } = {}
	for _, seat in voteOf do
		tally[seat] = (tally[seat] or 0) + 1
	end

	-- Most-accused seat. `tally` iteration order is undefined, so the top score
	-- is found first, then the seats holding it — a tie for the top is a SPLIT
	-- lobby: nobody is voted out and the detectives get no lucky win off it.
	-- (The old `count > best` pass silently resolved a tie to whichever seat
	-- iteration happened to reach first.)
	local top = 0
	for _, count in tally do
		if count > top then
			top = count
		end
	end
	local leaders = {}
	for seat, count in tally do
		if count == top then
			table.insert(leaders, seat)
		end
	end
	local accused = if #leaders == 1 then leaders[1] else nil
	local tied = #leaders > 1

	local reveal = {}
	for player, seat in seatOf do
		table.insert(reveal, { seat = seat, name = player.DisplayName })
	end

	broadcast("RESULT", {
		botSeat = botSeat,
		accused = accused,
		tied = tied,
		tally = tally,
		reveal = reveal,
		-- Detectives only win by naming the bot. Voting someone out on a
		-- bot-free round is a loss, and a split vote (no clear accusation) is
		-- not a win either — accused is nil there, so this stays false.
		detectivesWin = (botSeat ~= nil and accused == botSeat),
		seconds = Config.IntermissionSeconds,
	})
	task.wait(Config.IntermissionSeconds)
end

Remotes.SubmitAnswer.OnServerEvent:Connect(function(player, text)
	local seat = seatOf[player]
	if not seat or typeof(text) ~= "string" then
		return
	end
	if answerOf[seat] then
		return -- already answered; no take-backs
	end
	text = string.sub(text, 1, 120)
	if #text == 0 then
		return
	end
	answerOf[seat] = text
end)

Remotes.SubmitVote.OnServerEvent:Connect(function(player, seat)
	if not seatOf[player] or typeof(seat) ~= "string" then
		return
	end
	if seat == seatOf[player] then
		return -- can't vote for yourself
	end
	voteOf[player] = seat
end)

Players.PlayerRemoving:Connect(function(player)
	seatOf[player] = nil
	voteOf[player] = nil
end)

while true do
	local ok, err = pcall(runRound)
	if not ok then
		warn(`[RoundService] round failed: {err}`)
		task.wait(2)
	end
end
