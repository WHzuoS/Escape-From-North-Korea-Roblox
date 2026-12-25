--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Strings = require(Shared:WaitForChild("Strings"))
local Types = require(Shared:WaitForChild("Types"))

local FinishModal = {}

local CONTAINER_NAME = "FinishModal"
local CARD_BG = Color3.fromRGB(16, 22, 34)
local CARD_STROKE = Color3.fromRGB(245, 197, 66)
local REPLAY_COLOR = Color3.fromRGB(34, 197, 94)
local SWITCH_COLOR = Color3.fromRGB(51, 65, 85)
local DISABLED_COLOR = Color3.fromRGB(71, 85, 105)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local TEXT_MUTED = Color3.fromRGB(203, 213, 225)
local ACCENT_GOLD = Color3.fromRGB(250, 204, 21)

local backdropFrame: Frame? = nil
local cardFrame: Frame? = nil
local cardScale: UIScale? = nil
local chapterLabel: TextLabel? = nil
local timeLabel: TextLabel? = nil
local replayButton: TextButton? = nil
local switchButton: TextButton? = nil

local onReplayCallback: (() -> ())? = nil
local onSwitchCallback: ((targetChapter: string) -> ())? = nil
local currentTargetChapter: string = ChapterConfig.Chapters.Mansion
local actionPending = false
local visible = false
local activeTween: Tween? = nil

local function formatClearTime(seconds: number): string
	local clamped = math.max(0, seconds)
	local totalTenths = math.floor(clamped * 10 + 0.5)
	local tenths = totalTenths % 10
	local wholeSeconds = math.floor(totalTenths / 10)
	local mins = math.floor(wholeSeconds / 60)
	local secs = wholeSeconds % 60
	return string.format("%02d:%02d.%d", mins, secs, tenths)
end

local function resetButtons()
	actionPending = false

	if replayButton ~= nil then
		replayButton.Text = Strings.UI.Replay
		replayButton.BackgroundColor3 = REPLAY_COLOR
		replayButton.AutoButtonColor = true
		replayButton.Active = true
	end

	if switchButton ~= nil then
		local switchText = if currentTargetChapter == ChapterConfig.Chapters.Mansion
			then Strings.UI.SwitchToMansion
			else Strings.UI.SwitchToChapter1
		switchButton.Text = switchText
		switchButton.BackgroundColor3 = SWITCH_COLOR
		switchButton.AutoButtonColor = true
		switchButton.Active = true
	end
end

local function lockButtonsForAction(activeButton: "Replay" | "Switch")
	actionPending = true

	if replayButton ~= nil then
		replayButton.AutoButtonColor = false
		replayButton.Active = false
		replayButton.BackgroundColor3 = DISABLED_COLOR
		if activeButton == "Replay" then
			replayButton.Text = "Restarting..."
		end
	end

	if switchButton ~= nil then
		switchButton.AutoButtonColor = false
		switchButton.Active = false
		switchButton.BackgroundColor3 = DISABLED_COLOR
		if activeButton == "Switch" then
			switchButton.Text = "Switching..."
		end
	end
end

function FinishModal.Create(
	parent: ScreenGui,
	onReplay: () -> (),
	onSwitchChapter: (targetChapter: string) -> ()
): Frame
	local existing = parent:FindFirstChild(CONTAINER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	if activeTween ~= nil then
		activeTween:Cancel()
		activeTween = nil
	end

	onReplayCallback = onReplay
	onSwitchCallback = onSwitchChapter
	actionPending = false
	visible = false

	local backdrop = Instance.new("Frame")
	backdrop.Name = CONTAINER_NAME
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(6, 10, 16)
	backdrop.BackgroundTransparency = 0.42
	backdrop.BorderSizePixel = 0
	backdrop.Active = true
	backdrop.Visible = false
	backdrop.ZIndex = 20

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromScale(0.52, 0.5)
	card.BackgroundColor3 = CARD_BG
	card.BackgroundTransparency = 0.04
	card.BorderSizePixel = 0
	card.Active = true
	card.ZIndex = 21

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(280, 248)
	sizeConstraint.MaxSize = Vector2.new(520, 380)
	sizeConstraint.Parent = card

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = CARD_STROKE
	stroke.Thickness = 2.5
	stroke.Transparency = 0.1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = card

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = card

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 20)
	padding.PaddingBottom = UDim.new(0, 20)
	padding.PaddingLeft = UDim.new(0, 22)
	padding.PaddingRight = UDim.new(0, 22)
	padding.Parent = card

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0.035, 0)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = card

	local badge = Instance.new("TextLabel")
	badge.Name = "Badge"
	badge.LayoutOrder = 1
	badge.Size = UDim2.fromScale(0.24, 0.14)
	badge.BackgroundTransparency = 1
	badge.Text = "★"
	badge.TextColor3 = ACCENT_GOLD
	badge.Font = Enum.Font.GothamBlack
	badge.TextScaled = true
	badge.ZIndex = 22
	badge.Parent = card

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.LayoutOrder = 2
	title.Size = UDim2.fromScale(1, 0.16)
	title.BackgroundTransparency = 1
	title.Text = Strings.UI.ChapterCompleteTitle
	title.TextColor3 = TEXT_WHITE
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.ZIndex = 22

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MinTextSize = 20
	titleConstraint.MaxTextSize = 40
	titleConstraint.Parent = title
	title.Parent = card

	local chapter = Instance.new("TextLabel")
	chapter.Name = "ChapterTitle"
	chapter.LayoutOrder = 3
	chapter.Size = UDim2.fromScale(1, 0.1)
	chapter.BackgroundTransparency = 1
	chapter.Text = Strings.Chapters.Chapter1
	chapter.TextColor3 = TEXT_MUTED
	chapter.Font = Enum.Font.GothamMedium
	chapter.TextScaled = true
	chapter.TextWrapped = true
	chapter.ZIndex = 22

	local chapterConstraint = Instance.new("UITextSizeConstraint")
	chapterConstraint.MinTextSize = 12
	chapterConstraint.MaxTextSize = 20
	chapterConstraint.Parent = chapter
	chapter.Parent = card

	local timePill = Instance.new("Frame")
	timePill.Name = "ClearTimePill"
	timePill.LayoutOrder = 4
	timePill.Size = UDim2.fromScale(0.76, 0.14)
	timePill.BackgroundColor3 = Color3.fromRGB(28, 36, 52)
	timePill.BorderSizePixel = 0
	timePill.ZIndex = 22

	local timeCorner = Instance.new("UICorner")
	timeCorner.CornerRadius = UDim.new(0.5, 0)
	timeCorner.Parent = timePill

	local timeText = Instance.new("TextLabel")
	timeText.Name = "TimeText"
	timeText.Size = UDim2.fromScale(1, 1)
	timeText.BackgroundTransparency = 1
	timeText.Text = `{Strings.UI.ClearTimeLabel}: 00:00.0`
	timeText.TextColor3 = ACCENT_GOLD
	timeText.Font = Enum.Font.GothamBold
	timeText.TextScaled = true
	timeText.ZIndex = 23

	local timeConstraint = Instance.new("UITextSizeConstraint")
	timeConstraint.MinTextSize = 13
	timeConstraint.MaxTextSize = 22
	timeConstraint.Parent = timeText

	local timePad = Instance.new("UIPadding")
	timePad.PaddingLeft = UDim.new(0, 12)
	timePad.PaddingRight = UDim.new(0, 12)
	timePad.Parent = timeText

	timeText.Parent = timePill
	timePill.Parent = card

	local replayBtn = Instance.new("TextButton")
	replayBtn.Name = "ReplayButton"
	replayBtn.LayoutOrder = 5
	replayBtn.Size = UDim2.fromScale(0.84, 0.16)
	replayBtn.BackgroundColor3 = REPLAY_COLOR
	replayBtn.BorderSizePixel = 0
	replayBtn.Text = Strings.UI.Replay
	replayBtn.TextColor3 = Color3.fromRGB(8, 28, 16)
	replayBtn.Font = Enum.Font.GothamBlack
	replayBtn.TextScaled = true
	replayBtn.AutoButtonColor = true
	replayBtn.ZIndex = 22

	local replayCorner = Instance.new("UICorner")
	replayCorner.CornerRadius = UDim.new(0, 12)
	replayCorner.Parent = replayBtn

	local replayConstraint = Instance.new("UITextSizeConstraint")
	replayConstraint.MinTextSize = 14
	replayConstraint.MaxTextSize = 24
	replayConstraint.Parent = replayBtn

	local replayPad = Instance.new("UIPadding")
	replayPad.PaddingLeft = UDim.new(0, 12)
	replayPad.PaddingRight = UDim.new(0, 12)
	replayPad.Parent = replayBtn

	replayBtn.Activated:Connect(function()
		if actionPending then
			return
		end
		lockButtonsForAction("Replay")
		if onReplayCallback ~= nil then
			onReplayCallback()
		end
	end)
	replayBtn.Parent = card

	local switchBtn = Instance.new("TextButton")
	switchBtn.Name = "SwitchChapterButton"
	switchBtn.LayoutOrder = 6
	switchBtn.Size = UDim2.fromScale(0.84, 0.13)
	switchBtn.BackgroundColor3 = SWITCH_COLOR
	switchBtn.BorderSizePixel = 0
	switchBtn.Text = Strings.UI.SwitchToMansion
	switchBtn.TextColor3 = TEXT_WHITE
	switchBtn.Font = Enum.Font.GothamBold
	switchBtn.TextScaled = true
	switchBtn.AutoButtonColor = true
	switchBtn.ZIndex = 22

	local switchCorner = Instance.new("UICorner")
	switchCorner.CornerRadius = UDim.new(0, 10)
	switchCorner.Parent = switchBtn

	local switchStroke = Instance.new("UIStroke")
	switchStroke.Color = Color3.fromRGB(100, 116, 139)
	switchStroke.Thickness = 1
	switchStroke.Transparency = 0.4
	switchStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	switchStroke.Parent = switchBtn

	local switchConstraint = Instance.new("UITextSizeConstraint")
	switchConstraint.MinTextSize = 12
	switchConstraint.MaxTextSize = 18
	switchConstraint.Parent = switchBtn

	local switchPad = Instance.new("UIPadding")
	switchPad.PaddingLeft = UDim.new(0, 12)
	switchPad.PaddingRight = UDim.new(0, 12)
	switchPad.Parent = switchBtn

	switchBtn.Activated:Connect(function()
		if actionPending then
			return
		end
		lockButtonsForAction("Switch")
		if onSwitchCallback ~= nil then
			onSwitchCallback(currentTargetChapter)
		end
	end)
	switchBtn.Parent = card

	card.Parent = backdrop
	backdrop.Parent = parent

	backdropFrame = backdrop
	cardFrame = card
	cardScale = scale
	chapterLabel = chapter
	timeLabel = timeText
	replayButton = replayBtn
	switchButton = switchBtn

	return backdrop
end

function FinishModal.Show(payload: Types.ChapterCompletedPayload)
	local backdrop = backdropFrame
	if backdrop == nil then
		return
	end

	local chapterId = payload.chapterId
	local chapterTitle = Strings.Chapters[chapterId] or chapterId
	if chapterLabel ~= nil then
		chapterLabel.Text = chapterTitle
	end

	if timeLabel ~= nil then
		timeLabel.Text = `{Strings.UI.ClearTimeLabel}: {formatClearTime(payload.clearTime)}`
	end

	currentTargetChapter = if chapterId == ChapterConfig.Chapters.Chapter1
		then ChapterConfig.Chapters.Mansion
		else ChapterConfig.Chapters.Chapter1

	resetButtons()

	backdrop.Visible = true
	visible = true

	if activeTween ~= nil then
		activeTween:Cancel()
		activeTween = nil
	end
	if cardScale ~= nil and cardFrame ~= nil then
		cardScale.Scale = 0.9
		local tween = TweenService:Create(
			cardScale,
			TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		activeTween = tween
		tween:Play()
	end
end

function FinishModal.Hide()
	visible = false
	resetButtons()
	if activeTween ~= nil then
		activeTween:Cancel()
		activeTween = nil
	end
	if backdropFrame ~= nil then
		backdropFrame.Visible = false
	end
end

function FinishModal.IsVisible(): boolean
	return visible
end

return FinishModal
