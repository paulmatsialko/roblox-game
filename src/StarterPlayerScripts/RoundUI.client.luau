--!strict
-- Deliberately ugly. This is a gray-box UI whose only job is to let you find
-- out whether the round loop is fun. Do not spend time on it yet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local player = Players.LocalPlayer
local mySeat: string? = nil
local voted = false
local amDecoy = false -- the private tell (DESIGN.md step 3); only MY payload ever carries it

local gui = Instance.new("ScreenGui")
gui.Name = "RoundUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function label(name: string, size: UDim2, pos: UDim2, textSize: number): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = name
	t.Size = size
	t.Position = pos
	t.BackgroundTransparency = 0.35
	t.BackgroundColor3 = Color3.fromRGB(15, 15, 20)
	t.TextColor3 = Color3.fromRGB(240, 240, 240)
	t.TextSize = textSize
	t.Font = Enum.Font.GothamMedium
	t.TextWrapped = true
	t.Text = ""
	t.Parent = gui
	return t
end

local status = label("Status", UDim2.new(1, -240, 0, 40), UDim2.new(0, 20, 0, 20), 18)
local hud = label("Hud", UDim2.new(0, 180, 0, 40), UDim2.new(1, -200, 0, 20), 18)
local promptLabel = label("Prompt", UDim2.new(1, -40, 0, 60), UDim2.new(0, 20, 0, 70), 24)

local myPoints = 0
local function updateHud(round: number?, roundsPerMatch: number?)
	local roundPart = if round then `round {round}/{roundsPerMatch}  ·  ` else ""
	hud.Text = `{roundPart}{myPoints} pts`
end
updateHud(nil, nil)

-- Pull my own score out of a server standings list (matched by UserId, since
-- display names are not unique).
local function readMyPoints(scores: { any })
	for _, row in scores do
		if row.userId == player.UserId then
			myPoints = row.points
			return
		end
	end
end

local board = Instance.new("ScrollingFrame")
board.Size = UDim2.new(1, -40, 1, -260)
board.Position = UDim2.new(0, 20, 0, 145)
board.BackgroundTransparency = 1
board.ScrollBarThickness = 6
board.CanvasSize = UDim2.new()
board.AutomaticCanvasSize = Enum.AutomaticSize.Y
board.Parent = gui

local listLayout = Instance.new("UIListLayout")
listLayout.Padding = UDim.new(0, 6)
listLayout.Parent = board

local answerBox = Instance.new("TextBox")
answerBox.Size = UDim2.new(1, -140, 0, 44)
answerBox.Position = UDim2.new(0, 20, 1, -80)
answerBox.PlaceholderText = "type your answer..."
answerBox.Text = ""
answerBox.TextSize = 20
answerBox.Font = Enum.Font.Gotham
answerBox.ClearTextOnFocus = false
answerBox.Visible = false
answerBox.Parent = gui

-- Mirror the server's cap live so nobody types past what will be kept.
answerBox:GetPropertyChangedSignal("Text"):Connect(function()
	if #answerBox.Text > Config.MaxAnswerLength then
		answerBox.Text = string.sub(answerBox.Text, 1, Config.MaxAnswerLength)
	end
end)

local sendButton = Instance.new("TextButton")
sendButton.Size = UDim2.new(0, 100, 0, 44)
sendButton.Position = UDim2.new(1, -120, 1, -80)
sendButton.Text = "send"
sendButton.TextSize = 20
sendButton.Font = Enum.Font.GothamBold
sendButton.Visible = false
sendButton.Parent = gui

local function clearBoard()
	for _, child in board:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function submitAnswer()
	local text = answerBox.Text
	if #text == 0 then
		return
	end
	Remotes.SubmitAnswer:FireServer(text)
	answerBox.Visible = false
	sendButton.Visible = false
	status.Text = "answer locked in. waiting for everyone else..."
end

sendButton.Activated:Connect(submitAnswer)
answerBox.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		submitAnswer()
	end
end)

local function showBoard(entries: { any }, clickable: boolean)
	clearBoard()
	for index, entry in entries do
		local row = Instance.new("TextButton")
		row.Size = UDim2.new(1, 0, 0, 46)
		row.LayoutOrder = index
		row.BackgroundColor3 = Color3.fromRGB(28, 28, 36)
		row.TextColor3 = Color3.fromRGB(240, 240, 240)
		row.Font = Enum.Font.Gotham
		row.TextSize = 18
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Text = `  {entry.seat}:  {entry.text}`
		row.AutoButtonColor = clickable
		row.Parent = board

		if clickable then
			row.Activated:Connect(function()
				if voted or entry.seat == mySeat then
					return
				end
				voted = true
				Remotes.SubmitVote:FireServer(entry.seat)
				status.Text = `you accused {entry.seat}. waiting on the others...`
			end)
		end
	end

	-- The "no bot" call (DESIGN.md step 2) — one more choice under the seats,
	-- visually distinct so it never reads as a ninth player.
	if clickable then
		local row = Instance.new("TextButton")
		row.Size = UDim2.new(1, 0, 0, 46)
		row.LayoutOrder = #entries + 1
		row.BackgroundColor3 = Color3.fromRGB(20, 36, 28)
		row.TextColor3 = Color3.fromRGB(200, 240, 210)
		row.Font = Enum.Font.GothamBold
		row.TextSize = 18
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Text = "  no bot this round — every answer is human"
		row.AutoButtonColor = true
		row.Parent = board
		row.Activated:Connect(function()
			if voted then
				return
			end
			voted = true
			Remotes.SubmitVote:FireServer(Config.NoBotVote)
			status.Text = "you called no bot. waiting on the others..."
		end)
	end
end

Remotes.RoundState.OnClientEvent:Connect(function(data)
	-- Countdown pings carry only a tick.
	if data.tick and not data.phase then
		return
	end

	if data.phase == "INTERMISSION" then
		clearBoard()
		promptLabel.Text = ""
		status.Text = data.message or "next round starting..."

	elseif data.phase == "ANSWER" then
		if data.prompt then
			clearBoard()
			voted = false
			mySeat = data.seat
			amDecoy = data.isDecoy == true
			if data.round == 1 then
				myPoints = 0 -- fresh match; the server reset its table at podium
			end
			updateHud(data.round, data.roundsPerMatch)
			promptLabel.Text = data.prompt
			answerBox.Text = ""
			answerBox.Visible = true
			sendButton.Visible = true
			status.Text = if amDecoy
				then `you are {data.seat} — and the DECOY. get voted out as the bot. answer the prompt.`
				else `you are {data.seat}. answer the prompt.`
		elseif data.tick and answerBox.Visible then
			status.Text = if amDecoy
				then `you are {mySeat} — the DECOY. {data.tick}s left.`
				else `you are {mySeat}. {data.tick}s left.`
		end

	elseif data.phase == "REVEAL" then
		answerBox.Visible = false
		sendButton.Visible = false
		status.Text = "here's what everyone said. one of them might be the bot."
		showBoard(data.board, false)

	elseif data.phase == "VOTE" then
		if data.board then
			status.Text = "click the bot's answer — or call no bot"
			showBoard(data.board, true)
		elseif data.tick and not voted then
			status.Text = `vote the bot, or call no bot. {data.tick}s left.`
		end

	elseif data.phase == "RESULT" then
		clearBoard()
		if data.scores then
			readMyPoints(data.scores)
			updateHud(data.round, data.roundsPerMatch)
		end
		local lines = {}
		if data.botSeat then
			table.insert(lines, `the bot was {data.botSeat}`)
			if data.lobbyCalledNoBot then
				table.insert(lines, "the lobby called no-bot — the bot escaped")
			elseif data.detectivesWin then
				table.insert(lines, "detectives win")
			else
				table.insert(lines, "the bot got away")
			end
		else
			table.insert(lines, "no bot — every answer was human")
			if data.lobbyCalledNoBot then
				table.insert(lines, "the lobby called it")
			elseif data.accused == data.ghostSeat and data.accused ~= nil then
				table.insert(lines, `{data.accused} was a real answer from another lobby`)
			elseif data.accused and not data.decoyWinSeat then
				table.insert(lines, `the lobby voted out a human`)
			end
		end
		if data.accused and data.botSeat then
			table.insert(lines, `the lobby voted out {data.accused}`)
		elseif data.tied then
			table.insert(lines, "the vote was split — no one was voted out")
		end
		-- The Jester twist (DESIGN.md step 3) — only ever present on a Decoy
		-- WIN; a quiet Decoy round reveals nothing, by design.
		if data.decoyWinSeat then
			table.insert(lines, `{data.decoyWinSeat} was the DECOY — fooled you all (+{Config.PointsDecoyWin})`)
		end
		if data.scorers and #data.scorers > 0 then
			table.insert(lines, `+points: {table.concat(data.scorers, ", ")}`)
		end
		status.Text = table.concat(lines, "  ·  ")

		local reveal = {}
		for _, entry in data.reveal do
			table.insert(reveal, {
				seat = entry.seat,
				text = if entry.seat == data.decoyWinSeat
					then `{entry.name} — THE DECOY`
					else entry.name,
			})
		end
		if data.botSeat then
			table.insert(reveal, { seat = data.botSeat, text = "THE BOT" })
		elseif data.ghostSeat then
			table.insert(reveal, { seat = data.ghostSeat, text = "a human, from another lobby" })
		end
		showBoard(reveal, false)

	elseif data.phase == "PODIUM" then
		clearBoard()
		answerBox.Visible = false
		sendButton.Visible = false
		promptLabel.Text = "match over!"
		local winner = data.scores[1]
		status.Text = if winner and winner.points > 0
			then `{winner.name} wins the match with {winner.points} pts`
			else "nobody scored — the bots are among us"
		local rows = {}
		for rank, row in data.scores do
			table.insert(rows, { seat = `#{rank}`, text = `{row.name} — {row.points} pts` })
		end
		showBoard(rows, false)
	end
end)
