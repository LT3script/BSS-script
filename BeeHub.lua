--[[
  BEE SWARM HUB  - made by bagel  (made for Matcha, also runs in normal executors)
  Custom drawn GUI (Drawing API) - Matcha can't make ScreenGuis, so the whole menu is drawn.
  Menu key: Insert (change in Settings). Drag the window by its title bar, resize it from the bottom-right corner.

  Farm     : autofarm any field (random / snake / circle), auto swing, token collecting,
             auto convert at your hive, balloon wait, session stats
  Toys     : auto free dispensers / boosters / wealth clock on their real cooldowns
  Teleport : fields, hive, NPCs, toys
  Player   : speed boost, jump boost (position based, work in Matcha), fly, anti-AFK
  Pickup   : royal jelly (also while farming), tokens near you
  Tokens   : auto TP to rare items anywhere on the map, token priority list (pick which tokens to go for)
  Quests   : auto quests (reads your quest list, farms the right field, kills the right mobs,
             talks to NPCs to hand in / take new quests), auto mob kills, auto hidden stickers
  Visuals  : mob ESP, player ESP, token ESP, stats HUD
  Settings : menu key, accent colour, cursor fix, save/load config, unload
]]

if _G.BeeHub and _G.BeeHub.unload then pcall(_G.BeeHub.unload) end

local Players = game:GetService("Players")
local UIS = nil
pcall(function() UIS = game:GetService("UserInputService") end)
local LP = Players.LocalPlayer
local Mouse = LP:GetMouse()

local running = true
local IS_MATCHA = false
pcall(function() IS_MATCHA = (identifyexecutor() == "Matcha") end)

------------------------------------------------------------------------------------------
-- compat: Matcha functions, with fallbacks so it also runs in normal executors
------------------------------------------------------------------------------------------
local VK_TO_KEYCODE = {
	[0x2D] = "Insert", [0xA1] = "RightShift", [0xA3] = "RightControl", [0x2E] = "Delete",
	[0x24] = "Home", [0x23] = "End", [0x70] = "F1", [0x71] = "F2", [0x72] = "F3", [0x73] = "F4",
	[0x57] = "W", [0x41] = "A", [0x53] = "S", [0x44] = "D", [0x20] = "Space",
	[0xA0] = "LeftShift", [0xA2] = "LeftControl", [0x45] = "E", [0x51] = "Q",
	[0x1B] = "Escape", [0x09] = "Tab", [0xC0] = "Backquote", [0x22] = "PageDown", [0x21] = "PageUp",
}
-- key names for keybinds (shown name -> VK code)
local VK_NAMES = {}
local DIGITS = { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }
for i = 0, 25 do
	local ch = string.char(65 + i)
	VK_TO_KEYCODE[0x41 + i] = ch
end
for i = 0, 9 do VK_TO_KEYCODE[0x30 + i] = DIGITS[i + 1] end
for i = 1, 12 do VK_TO_KEYCODE[0x6F + i] = "F" .. i end
for vk, kc in pairs(VK_TO_KEYCODE) do
	local shown = kc
	for i = 0, 9 do if kc == DIGITS[i + 1] then shown = tostring(i) end end
	VK_NAMES[vk] = shown
end
local NAME_TO_VK = {}
for vk, n in pairs(VK_NAMES) do NAME_TO_VK[n] = vk end
local function keyDown(vk)
	if iskeypressed then
		local ok, v = pcall(iskeypressed, vk)
		if ok then return v == true end
	end
	if UIS and VK_TO_KEYCODE[vk] then
		local ok, v = pcall(function() return UIS:IsKeyDown(Enum.KeyCode[VK_TO_KEYCODE[vk]]) end)
		return ok and v
	end
	return false
end
local function mouseDown()
	if ismouse1pressed then
		local ok, v = pcall(ismouse1pressed)
		if ok then return v == true end
	end
	if UIS then
		local ok, v = pcall(function() return UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) end)
		return ok and v
	end
	return false
end
local VIM = nil
if not IS_MATCHA then pcall(function() VIM = game:GetService("VirtualInputManager") end) end
-- Matcha's key/mouse presses go to whatever window is focused: only press when it's Roblox
local function isFocused()
	if not IS_MATCHA then return true end -- other executors send input straight to the game
	if isrbxactive then
		local ok, v = pcall(isrbxactive)
		if ok then return v end
	end
	return true
end
local function tapKey(vk)
	-- normal executors: send the key straight to the game (works even when the window isn't focused)
	if VIM and VK_TO_KEYCODE[vk] then
		local kc = Enum.KeyCode[VK_TO_KEYCODE[vk]]
		local ok = pcall(function() VIM:SendKeyEvent(true, kc, false, game) end)
		if ok then
			task.wait(0.05)
			pcall(function() VIM:SendKeyEvent(false, kc, false, game) end)
			return true
		end
	end
	if not isFocused() then return false end
	pcall(function() keypress(vk) end)
	task.wait(0.05)
	pcall(function() keyrelease(vk) end)
	return true
end
local function click()
	if not isFocused() then return false end
	pcall(function() mouse1click() end)
	return true
end

-- Drawing uses screen pixels; Mouse.Y may skip the top bar. Auto-detect, adjustable in Settings.
local autoInset = 0
if not IS_MATCHA then
	pcall(function() autoInset = game:GetService("GuiService"):GetGuiInset().Y end)
end

------------------------------------------------------------------------------------------
-- settings / flags
------------------------------------------------------------------------------------------
local CFG_FILE = "BeeHub.cfg"
local F = {
	field = "Sunflower Field", autofarm = false, pattern = "Random", fieldArea = 70,
	fieldSpeed = 32, travelSpeed = 90, autoswing = true, swingDelay = 0.12, parkMouse = false,
	tokens = true, tokenRange = 60, autoconvert = true, convertAt = 100, afterWait = 6,
	convertTimeout = 240,
	autotoys = false,
	walkspeed = false, wsValue = 30, jumppower = false, jumpH = 14, fly = false, flySpeed = 70,
	antiafk = true,
	-- pickup
	royalJelly = true, autoPickup = false,
	mobEsp = false, playerEsp = false, tokenEsp = false, espDist = 400, hud = true,
	menuKey = "Insert", accent = "Honey", menuW = 760, legit = false, cursorFix = autoInset, cursorDot = IS_MATCHA,
	-- farm extras
	bubbles = true, dodge = false, avoid = true, avoidDist = 28, rotate = false, field2 = "Dandelion Field", rotateMins = 10,
	stopAfter = 0, convertOnStop = true, arriveSlot = "None",
	-- events
	huntVicious = false, huntWindy = false, followSprout = false, followPuff = false, eventAlerts = true,
	-- items (hotbar)
	slotsFarmOnly = true,
	-- keybinds
	farmKey = "F6", flyKey = "None", unstuckKey = "F7",
	-- webhook
	webhook = false, webhookMins = 15, toasts = true,
	-- teleport picks
	tpField = "Sunflower Field", tpNpc = "", tpToy = "",
	-- rare items / token priority (lists are comma separated names)
	rareTp = false, rareRange = 1500, rareSpeed = 150,
	rareList = "Diamond Egg,Gold Egg,Mythic Egg,Star Jelly,Star Treat,Royal Jelly,Magic Bean,Ticket,Glitter,Enzymes,Oil,Glue,Tropical Drink,Cloud Vial,Field Dice,Smooth Dice,Loaded Dice,Purple Potion,Super Smoothie,Atomic Treat,Neonberry,Bitterberry,Spirit Petal,Present,Snowflake,Gumdrops,Red Extract,Blue Extract,Jelly Beans,Translator,Stinger,Sticker,Honeysuckle,Whirligig,Swirled Wax,Caustic Wax,Hard Wax,Soft Wax,Turpentine,Micro-Converter,Box-O-Frogs,Bloom Shaker,Holiday Token,Festive Bean,Marshmallow Bee,Beequip Case,Nectar Shower Vial",
	prioTokens = true,
	prioList = "Inspire,Melody,Focus,Baby Love,Pollen Mark,Honey Mark,Precise Mark,Festive Mark,Red Boost,Blue Boost,White Boost,Bomb Combo,Star,Coconut Combo",
	skipList = "", espMode = "All tokens", espList = "Royal Jelly,Star Jelly,Mythic Egg,Diamond Egg,Gold Egg,Ticket,Red Petal", espUnknown = true, catchFalling = true, catchPetals = true, dodgeDisks = true,
	-- stickers / mobs / quests
	autoStickers = false, stickerMins = 3,
	autoMobs = false, mobList = "Ladybug,Rhino Beetle,Mantis,Scorpion,Spider,Werewolf", mobRadius = 14,
	autoQuest = false, questMins = 5, questBees = 25, dlgClicks = 30, dlgDelay = 0.1, questRefresh = 45,
	hoverBoss = true, hoverHeight = 14, viciousHeight = 22, riseDelay = 3, fieldTouch = 5, closeBeeCard = true, eventsFirst = true, sproutLootSecs = 30,
	sproutList = "Sticker,Supreme,Legendary,Festive,Epic,Gummy,Moon,Rare,Common,Debug,Unknown",
	sproutDrops = "Diamond Egg,Mythic Egg,Gold Egg,Star Jelly,Glitter,Royal Jelly,Glue,Enzymes,Oil,Red Extract,Blue Extract", dlgKey = "F8", dlgSpotX = 0, dlgSpotY = 0,
	questNpcs = "Black Bear,Brown Bear,Mother Bear,Panda Bear,Science Bear,Polar Bear,Bucko Bee,Riley Bee,Honey Bee",
}
for i = 1, 7 do
	F["slot" .. i] = false
	F["slotInt" .. i] = 60
end
local TOYS = {
	{ "Honey Dispenser", true }, { "Treat Dispenser", true }, { "Blueberry Dispenser", true },
	{ "Strawberry Dispenser", true }, { "Coconut Dispenser", true }, { "Free Royal Jelly Dispenser", true },
	{ "Free Ant Pass Dispenser", true }, { "Free Robo Pass Dispenser", false }, { "Wealth Clock", true },
	{ "Blue Field Booster", true }, { "Red Field Booster", true }, { "Field Booster", true },
	{ "Glue Dispenser", false }, { "Honeystorm", false }, { "Sprout Summoner", false },
	{ "Mythic Meteor Shower", false },
}
for _, t in ipairs(TOYS) do F["toy_" .. t[1]] = t[2] end

local ACCENTS = {
	Honey = Color3.fromRGB(255, 186, 40), Mint = Color3.fromRGB(80, 220, 150), Sky = Color3.fromRGB(80, 160, 255),
	Rose = Color3.fromRGB(255, 90, 130), Violet = Color3.fromRGB(165, 110, 255), White = Color3.fromRGB(235, 235, 240),
}

local function saveConfig()
	local lines = {}
	for k, v in pairs(F) do
		local t = type(v)
		if t == "boolean" then lines[#lines + 1] = k .. "=b:" .. tostring(v)
		elseif t == "number" then lines[#lines + 1] = k .. "=n:" .. tostring(v)
		elseif t == "string" then lines[#lines + 1] = k .. "=s:" .. v end
	end
	local ok = pcall(writefile, CFG_FILE, table.concat(lines, "\n"))
	return ok
end
local function loadConfig()
	local ok, txt = pcall(readfile, CFG_FILE)
	if not ok or type(txt) ~= "string" or txt == "" then return false end
	for line in txt:gmatch("[^\r\n]+") do
		local k, t, v = line:match("^(.-)=(%a):(.*)$")
		if k and F[k] ~= nil then
			if t == "b" then F[k] = (v == "true")
			elseif t == "n" then F[k] = tonumber(v) or F[k]
			elseif t == "s" then F[k] = v end
		end
	end
	return true
end
local hadConfig = loadConfig()
F.autofarm = false -- never start farming by itself

------------------------------------------------------------------------------------------
-- small helpers
------------------------------------------------------------------------------------------
local function fmt(n)
	n = tonumber(n) or 0
	local a = math.abs(n)
	if a >= 1e15 then return string.format("%.2fQd", n / 1e15)
	elseif a >= 1e12 then return string.format("%.2fT", n / 1e12)
	elseif a >= 1e9 then return string.format("%.2fB", n / 1e9)
	elseif a >= 1e6 then return string.format("%.2fM", n / 1e6)
	elseif a >= 1e3 then return string.format("%.1fK", n / 1e3) end
	return tostring(math.floor(n))
end
local function fmtTime(s)
	s = math.max(0, math.floor(s))
	local h, m = math.floor(s / 3600), math.floor(s % 3600 / 60)
	if h > 0 then return string.format("%dh %02dm", h, m) end
	return string.format("%dm %02ds", m, s % 60)
end
local function char() return LP.Character end
local function root()
	local c = LP.Character
	return c and c:FindFirstChild("HumanoidRootPart")
end
local function hum()
	local c = LP.Character
	return c and c:FindFirstChildOfClass("Humanoid")
end
local function stat(name)
	local ok, v = pcall(function() return LP.CoreStats[name].Value end)
	return (ok and tonumber(v)) or 0
end
local function partOf(m)
	if not m then return nil end
	if m:IsA("BasePart") then return m end
	for _, n in ipairs({ "Platform", "HumanoidRootPart", "Torso", "Head" }) do
		local p = m:FindFirstChild(n)
		if p and p:IsA("BasePart") then return p end
	end
	local ok, pp = pcall(function() return m.PrimaryPart end)
	if ok and pp then return pp end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then return d end
	end
end
local ZERO = Vector3.new(0, 0, 0)
local w2s -- world -> screen, set up in the ESP section
local function zeroVel(p)
	if not pcall(function() p.AssemblyLinearVelocity = ZERO end) then pcall(function() p.Velocity = ZERO end) end
end
local function setPos(p, pos, look)
	if pos.X ~= pos.X or pos.Y ~= pos.Y or pos.Z ~= pos.Z then return end -- NaN guard
	local ok = false
	if look and (look - pos).Magnitude > 0.1 then
		local flat = Vector3.new(look.X, pos.Y, look.Z)
		if (flat - pos).Magnitude > 0.1 then
			ok = pcall(function() p.CFrame = CFrame.new(pos, flat) end)
		end
	end
	if not ok then ok = pcall(function() p.CFrame = CFrame.new(pos) * (p.CFrame - p.CFrame.Position) end) end
	if not ok then pcall(function() p.Position = pos end) end
end
local function setCollide(on)
	local c = LP.Character
	if not c then return end
	for _, n in ipairs({ "HumanoidRootPart", "UpperTorso", "LowerTorso", "Head", "Torso" }) do
		local p = c:FindFirstChild(n)
		if p then pcall(function() p.CanCollide = on end) end
	end
end

-- the game's own "E" prompt (bottom of the screen): text tells you what E will do
local function promptText()
	local ok, t = pcall(function()
		local ab = LP.PlayerGui.ScreenGui.ActivateButton
		if ab.AbsolutePosition.Y < 0 then return "" end
		return ab.TextBox.Text
	end)
	return (ok and type(t) == "string") and t or ""
end

-- press the game's E prompt: E key first, every 3rd try also click the on-screen button
local pressCount = 0
local function pressPrompt()
	pressCount = pressCount + 1
	tapKey(0x45)
	if pressCount % 3 == 0 and isFocused() then
		pcall(function()
			local ab = LP.PlayerGui.ScreenGui.ActivateButton
			local p, s = ab.AbsolutePosition, ab.AbsoluteSize
			if p.Y < 0 then return end
			local inset = 58
			pcall(function() inset = game:GetService("GuiService"):GetGuiInset().Y end)
			mousemoveabs(math.floor(p.X + s.X / 2), math.floor(p.Y + s.Y / 2 + inset))
			task.wait(0.05)
			mouse1click()
		end)
	end
end

local function ownerName(hive)
	local ok, n = pcall(function()
		local o = hive.Owner.Value
		return o and o.Name
	end)
	return ok and n or nil
end
local function myHive()
	for _, h in ipairs(workspace.Honeycombs:GetChildren()) do
		if ownerName(h) == LP.Name then return h end
	end
end
local function hivePos(h)
	local ok, p = pcall(function() return h.SpawnPos.Value.Position end)
	if ok and p and p.Y > -1000 then return p + Vector3.new(0, 1, 0) end
	ok, p = pcall(function() return h.Platform.Value.Platform.Position + Vector3.new(0, 3, 0) end)
	if ok and p then return p end
	ok, p = pcall(function() return h.Display.Position + Vector3.new(0, -2, -14) end)
	return ok and p or nil
end

local function fieldNames()
	local list = {}
	for _, z in ipairs(workspace.FlowerZones:GetChildren()) do
		local n = z.Name
		if not n:find("Brick") then list[#list + 1] = n end -- Hub Field = the trade hub field
	end
	table.sort(list)
	return list
end

-- everything added in v3 lives in Q (the main chunk is close to Luau's 200-local limit)
local Q = { tokInfo = {}, stickerDone = {}, uiBusy = false, gen = 0 } -- gen goes up on Unstuck = cancel running jobs
-- token picture id -> name (read from the game's own item tables, Dec 2026)
Q.TOK = {
	["1471850677"] = "Diamond Egg", ["1471849394"] = "Gold Egg", ["1471848094"] = "Silver Egg", ["4520739302"] = "Mythic Egg",
	["2319943273"] = "Star Jelly", ["2028603146"] = "Star Treat", ["1471882621"] = "Royal Jelly", ["2529092020"] = "Magic Bean",
	["1674871631"] = "Ticket", ["2542899798"] = "Glitter", ["2584584968"] = "Enzymes", ["2545746569"] = "Oil",
	["2504978518"] = "Glue", ["3835877932"] = "Tropical Drink", ["3030569073"] = "Cloud Vial", ["2863468407"] = "Field Dice",
	["8054996680"] = "Smooth Dice", ["8055428094"] = "Loaded Dice", ["4935580111"] = "Purple Potion", ["5144657109"] = "Super Smoothie",
	["4520736128"] = "Atomic Treat", ["4483267595"] = "Neonberry", ["4483236276"] = "Bitterberry", ["3967304192"] = "Spirit Petal",
	["2659216738"] = "Present", ["6087969886"] = "Snowflake", ["1838129169"] = "Gumdrops", ["2495935291"] = "Red Extract",
	["2495936060"] = "Blue Extract", ["2060626811"] = "Ant Pass", ["3036899811"] = "Robo Pass", ["3080740120"] = "Jelly Beans",
	["2594434716"] = "Translator", ["2314214749"] = "Stinger", ["15449227981"] = "Sticker", ["8277901755"] = "Honeysuckle",
	["8277898895"] = "Whirligig", ["8277778300"] = "Soft Wax", ["8277780065"] = "Hard Wax", ["8277781666"] = "Caustic Wax",
	["8277783113"] = "Swirled Wax", ["8310376128"] = "Turpentine", ["2863122826"] = "Micro-Converter", ["4528640710"] = "Box-O-Frogs",
	["102919124614648"] = "Bloom Shaker", ["87936907504321"] = "Holiday Token", ["3027672238"] = "Marshmallow Bee",
	["2676715441"] = "Festive Bean", ["6083456614"] = "Beequip Case", ["11804999942"] = "Cog", ["13369738621"] = "Broken Drive",
	["11782092199"] = "White Drive", ["11782094454"] = "Red Drive", ["11782096305"] = "Blue Drive", ["11782097887"] = "Glitched Drive",
	["11715984593"] = "Comforting Vial", ["11715985633"] = "Invigorating Vial", ["11715986643"] = "Satisfying Vial",
	["11715987736"] = "Motivating Vial", ["11715988800"] = "Refreshing Vial", ["131089799487446"] = "Nectar Shower Vial",
	["3081760043"] = "Plastic Egg", ["79506050397237"] = "Red Petal",
	-- common stuff
	["2028574353"] = "Treat", ["2028453802"] = "Blueberry", ["1952740625"] = "Strawberry", ["1952796032"] = "Pineapple",
	["1952682401"] = "Sunflower Seed", ["3012679515"] = "Coconut", ["8058047989"] = "Red Balloon",
	-- ability tokens / boosts
	["1442725244"] = "Bomb Combo", ["1442700745"] = "Rage", ["1442859163"] = "Red Boost", ["1442863423"] = "Blue Boost",
	["3877732821"] = "White Boost", ["1629649299"] = "Focus", ["2000457501"] = "Inspire", ["253828517"] = "Melody",
	["1472256444"] = "Baby Love", ["2499540966"] = "Pollen Mark", ["2499514197"] = "Honey Mark", ["8173559749"] = "Precise Mark",
	["6077288982"] = "Festive Mark", ["1874692303"] = "Blue Bomb Sync", ["1874704640"] = "Red Bomb Sync", ["3582501342"] = "Cloud Boost",
	["8172818074"] = "Precision", ["7052520309"] = "Tide Power", ["5144723635"] = "Bubble Bloat", ["2007771339"] = "Star",
	["4097473201"] = "Dark Heat", ["1753904608"] = "Tabby Love", ["2305425690"] = "Puppy Love", ["8243095906"] = "Gummyball",
	["17362698291"] = "Coconut Combo", ["1472108387"] = "Honey Sack", ["1472135114"] = "Honey",
	["1442764904"] = "Bomb (white burst)", ["1104415222"] = "Dotted ability",
	["2306224708"] = "Moon Charm",
}
Q.RJ_ID = "1471882621"
-- extra / corrected names from BeeHub_tokennames.txt, one "pictureId=Name" per line (wins over the table above)
pcall(function()
	local txt = readfile("BeeHub_tokennames.txt")
	if type(txt) == "string" then
		for id, n in txt:gmatch("(%d+)%s*=%s*([^\r\n]+)") do
			n = n:gsub("%s+$", "")
			if n ~= "" then Q.TOK[id] = n end
		end
	end
end)
Q.ALL_TOKENS = {}
do
	local dup = {}
	for _, n in pairs(Q.TOK) do
		if not dup[n] then dup[n] = true Q.ALL_TOKENS[#Q.ALL_TOKENS + 1] = n end
	end
end
table.sort(Q.ALL_TOKENS)
-- tokens whose picture isn't in the table are called "Unknown <id>" so they can still be picked / skipped.
-- (new event tokens like the coloured petals aren't in the game's item tables, so they show up like this)
Q.seen, Q.seenDirty, Q.seenSaved, Q.idCount, Q.idKeys = {}, false, 0, {}, {}
pcall(function()
	local txt = readfile("BeeHub_seen.txt")
	if type(txt) == "string" then for id in txt:gmatch("%d+") do Q.seen[id] = true end end
end)
function Q.nameOf(id)
	if not id then return nil end
	local n = Q.TOK[id]
	if n then return n end
	if not Q.seen[id] then Q.seen[id] = true Q.seenDirty = true end
	return "Unknown " .. id
end
function Q.saveSeen()
	if not Q.seenDirty or tick() - Q.seenSaved < 10 then return end
	Q.seenDirty, Q.seenSaved = false, tick()
	local ids = {}
	for id in pairs(Q.seen) do if not Q.TOK[id] then ids[#ids + 1] = id end end
	pcall(writefile, "BeeHub_seen.txt", table.concat(ids, "\n"))
end
-- list for the pickers: unknown tokens you've seen first (most seen on top), then every known name
function Q.tokenList()
	local unk = {}
	for id in pairs(Q.seen) do
		if not Q.TOK[id] then unk[#unk + 1] = id end
	end
	table.sort(unk, function(a, b) return (Q.idCount[a] or 0) > (Q.idCount[b] or 0) end)
	local out = {}
	for _, id in ipairs(unk) do out[#out + 1] = "Unknown " .. id end
	for _, n in ipairs(Q.ALL_TOKENS) do out[#out + 1] = n end
	return out
end
-- petals, falling stars, falling coconuts all live in workspace.Particles (checked live 2026-12-22):
--  * petals = MeshParts named "PetalPart"; the colour says which petal (ReplicatedStorage.PetalTypes).
--    they shoot up out of a flower, then drop straight down onto one spot; you catch them by being there
--  * falling stars / coconuts first put a "WarningDisk" where they land (~1.6s early).
--    green disk = friendly (catch it: coconuts build Coconut Combo), red = hostile (crab coconut, coal...)
Q.PETALS = {
	{ "Red Petal", 249, 34, 34 }, { "Scarlet Petal", 171, 19, 19 }, { "Pink Petal", 255, 130, 201 },
	{ "Blue Petal", 33, 66, 249 }, { "Cyan Petal", 29, 196, 222 }, { "Periwinkle Petal", 150, 156, 236 },
	{ "Violet Petal", 94, 38, 177 }, { "Green Petal", 35, 232, 5 }, { "Yellow Petal", 238, 204, 79 },
	{ "Merigold Petal", 218, 168, 28 }, { "White Petal", 249, 249, 249 }, { "Grey Petal", 127, 127, 127 },
	{ "Black Petal", 11, 11, 11 },
}
do
	local have = {}
	for _, n in ipairs(Q.ALL_TOKENS) do have[n] = true end
	for _, p in ipairs(Q.PETALS) do
		if not have[p[1]] then Q.ALL_TOKENS[#Q.ALL_TOKENS + 1] = p[1] end
	end
	table.sort(Q.ALL_TOKENS)
end
-- real inventory items only: what the rare item TP and sprout drop pickers offer
Q.ITEMS = {}
for n in ([[Diamond Egg,Gold Egg,Silver Egg,Mythic Egg,Plastic Egg,Star Jelly,Star Treat,Royal Jelly,Magic Bean,Ticket,Glitter,Enzymes,Oil,Glue,
Tropical Drink,Cloud Vial,Field Dice,Smooth Dice,Loaded Dice,Purple Potion,Super Smoothie,Atomic Treat,Neonberry,Bitterberry,Spirit Petal,
Present,Snowflake,Gumdrops,Red Extract,Blue Extract,Ant Pass,Robo Pass,Jelly Beans,Translator,Stinger,Sticker,Honeysuckle,Whirligig,
Moon Charm,Soft Wax,Hard Wax,Caustic Wax,Swirled Wax,Turpentine,Micro-Converter,Box-O-Frogs,Bloom Shaker,Holiday Token,Marshmallow Bee,Festive Bean,
Beequip Case,Cog,Broken Drive,White Drive,Red Drive,Blue Drive,Glitched Drive,Comforting Vial,Invigorating Vial,Satisfying Vial,
Motivating Vial,Refreshing Vial,Nectar Shower Vial,Treat,Blueberry,Strawberry,Pineapple,Sunflower Seed,Coconut]]):gsub("\n", ""):gmatch("[^,]+") do
	Q.ITEMS[n] = true
end
function Q.itemList()
	local out = {}
	for n in pairs(Q.ITEMS) do out[#out + 1] = n end
	table.sort(out)
	return out
end
-- petal labels on Token ESP use the petal's own colour (black / grey brightened so they're readable)
Q.PETAL_COL = {}
for _, p in ipairs(Q.PETALS) do
	local r, g, b = p[2], p[3], p[4]
	if r + g + b < 300 and p[1] ~= "Scarlet Petal" and p[1] ~= "Violet Petal" and p[1] ~= "Blue Petal" then r, g, b = r + 110, g + 110, b + 110 end
	Q.PETAL_COL[p[1]] = Color3.fromRGB(math.min(r, 255), math.min(g, 255), math.min(b, 255))
end
function Q.petalName(c)
	local r, g, b = c.R * 255, c.G * 255, c.B * 255
	local best, bd = "Petal", math.huge
	for _, p in ipairs(Q.PETALS) do
		local d = (r - p[2]) ^ 2 + (g - p[3]) ^ 2 + (b - p[4]) ^ 2
		if d < bd then best, bd = p[1], d end
	end
	return best
end
Q.partT, Q.petals, Q.goodDisks, Q.badDisks, Q.fallNames = 0, {}, {}, {}, {}
function Q.particles()
	if tick() - Q.partT < 0.1 then return end
	Q.partT = tick()
	local petals, good, bad = {}, {}, {}
	local ok, kids = pcall(function() return workspace.Particles:GetChildren() end)
	if ok then
		for _, c in ipairs(kids) do
			local okN, name = pcall(function() return c.Name end)
			if okN and name == "PetalPart" then
				local ok2, pos, col = pcall(function() return c.Position, c.Color end)
				if ok2 and pos and col then
					local n = Q.petalName(col)
					petals[#petals + 1] = { pos = pos, name = n }
					Q.fallNames[n] = (Q.fallNames[n] or 0) + 1
				end
			elseif okN and name == "WarningDisk" then
				local ok2, pos, col, size = pcall(function() return c.Position, c.Color, c.Size end)
				if ok2 and pos and col and size then
					local friendly = col.G > 0.7 and col.R < 0.65
					local d = { pos = pos, r = size.X / 2 }
					if friendly then good[#good + 1] = d else bad[#bad + 1] = d end
					local key = friendly and "Green disk (catch)" or "Red disk (dodge)"
					Q.fallNames[key] = (Q.fallNames[key] or 0) + 1
				end
			end
		end
	end
	Q.petals, Q.goodDisks, Q.badDisks = petals, good, bad
end
local function flatDist(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
-- where to stand next in the field: dodge a red disk you're in, catch a green one, grab a petal.
-- returns (spot, label) or nil
function Q.fieldCatch(zone, from)
	Q.particles()
	local zp, zs = zone.Position, zone.Size
	local function inF(p, pad)
		return math.abs(p.X - zp.X) < zs.X / 2 + pad and math.abs(p.Z - zp.Z) < zs.Z / 2 + pad
	end
	-- standing in a red disk: step out the near side
	if F.dodgeDisks then
		for _, d in ipairs(Q.badDisks) do
			local dist = flatDist(from, d.pos)
			if dist < d.r + 3 and math.abs(from.Y - d.pos.Y) < 20 then
				local away = Vector3.new(from.X - d.pos.X, 0, from.Z - d.pos.Z)
				if away.Magnitude < 0.1 then away = Vector3.new(1, 0, 0) end
				return d.pos + away.Unit * (d.r + 6), "Dodging falling hit"
			end
		end
	end
	if F.catchFalling then
		local best, bd = nil, math.huge
		for _, d in ipairs(Q.goodDisks) do
			if inF(d.pos, 4) then
				local dist = flatDist(from, d.pos)
				if dist < bd then best, bd = d, dist end
			end
		end
		if best then return best.pos, "Catching falling coconut / star" end
	end
	if F.catchPetals then
		local best, bd, bn = nil, math.huge, nil
		for _, p in ipairs(Q.petals) do
			if inF(p.pos, 8) and not Q.has("skipList", p.name) then
				-- picked (priority / rare) petals win over the rest
				local dist = flatDist(from, p.pos) - ((Q.has("prioList", p.name) or Q.has("rareList", p.name)) and 1000 or 0)
				if dist < bd then best, bd, bn = p, dist, p.name end
			end
		end
		if best then return best.pos, "Catching " .. bn end
	end
	return nil
end
-- what the script has seen, for fixing names: BeeHub_tokens.txt
function Q.report()
	local lines = { "-- Tokens seen (picture id = name, times seen). Copy a line into BeeHub_tokennames.txt and fix the name to rename it", "" }
	local ids = {}
	for id in pairs(Q.idCount) do ids[#ids + 1] = id end
	table.sort(ids, function(a, b) return Q.idCount[a] > Q.idCount[b] end)
	for _, id in ipairs(ids) do
		lines[#lines + 1] = id .. "=" .. (Q.TOK[id] or "UNKNOWN") .. "   (" .. Q.idCount[id] .. ")"
	end
	lines[#lines + 1] = ""
	lines[#lines + 1] = "-- Falling things seen (folder/name, times)"
	for k, n in pairs(Q.fallNames) do lines[#lines + 1] = k .. "   (" .. n .. ")" end
	return pcall(writefile, "BeeHub_tokens.txt", table.concat(lines, "\n"))
end
Q.MOB_TYPES = { "Ladybug", "Rhino Beetle", "Mantis", "Scorpion", "Spider", "Werewolf", "Cave Monster", "Tunnel Bear", "Stump Snail", "King Beetle", "Coconut Crab", "Commando Chick" }
Q.QUEST_NPCS = { "Black Bear", "Brown Bear", "Mother Bear", "Panda Bear", "Science Bear", "Polar Bear", "Bucko Bee", "Riley Bee", "Honey Bee", "Spirit Bear", "Dapper Bear", "Onett", "Stick Bug" }
-- Matcha doesn't always hand back Decal.Texture. Then read the asset string straight out of the
-- decal's memory: find the spot once, reuse it for every other token.
Q.tex = { good = 0, bad = 0, nextScan = 0, why = "no token seen yet" }
function Q.assetAt(at)
	local function good(v)
		return type(v) == "string" and (v:find("rbxasset", 1, true) or v:find("roblox.com", 1, true)) and v:match("(%d+)%s*$") or nil
	end
	local id = good(memory_read("string", at)) -- short strings sit right there
	if id then return id end
	local ptr = memory_read("uintptr_t", at) -- long ones are behind a pointer
	if type(ptr) == "number" and ptr > 0x10000 and ptr < 0x7FFFFFFFFFFF then return good(memory_read("string", ptr)) end
	return nil
end
function Q.memId(d)
	local ok, id = pcall(function()
		local base = d.Address
		if type(base) ~= "number" or base == 0 then error("decal has no Address", 0) end
		if Q.tex.off then return Q.assetAt(base + Q.tex.off) end
		if tick() < Q.tex.nextScan then return nil end
		for off = 0x80, 0x400, 8 do
			local found = Q.assetAt(base + off)
			if found then Q.tex.off = off return found end
		end
		Q.tex.nextScan = tick() + 5
		error("no picture id found in the decal's memory", 0)
	end)
	if not ok then Q.tex.why = tostring(id) return nil end
	return id
end
function Q.texId(t)
	local ok, d = pcall(function() return t:FindFirstChild("FrontDecal") or t:FindFirstChildOfClass("Decal") end)
	if not ok or not d then
		Q.tex.bad = Q.tex.bad + 1
		if Q.tex.why == "no token seen yet" then Q.tex.why = "token has no decal" end
		return nil
	end
	local ok2, tex = pcall(function() return d.Texture end)
	local id = ok2 and type(tex) == "string" and tex:match("(%d+)%s*$") or nil
	if not id then id = Q.memId(d) end
	if id then Q.tex.good = Q.tex.good + 1 else Q.tex.bad = Q.tex.bad + 1 end
	return id
end
-- one line for the menu / a report file, so a failure can be seen without the console
function Q.texStatus()
	if Q.tex.good > 0 then return "Token names: working" end
	if Q.tex.bad == 0 then return "Token names: no token seen yet" end
	return "Token names: CAN'T READ (" .. Q.tex.why .. ")"
end
-- comma separated lists stored in F (so they save in the config)
function Q.has(flag, name)
	return name ~= nil and ("," .. (F[flag] or "") .. ","):find("," .. name .. ",", 1, true) ~= nil
end
function Q.toggle(flag, name)
	local out, found = {}, false
	for item in (F[flag] or ""):gmatch("[^,]+") do
		if item == name then found = true else out[#out + 1] = item end
	end
	if not found then out[#out + 1] = name end
	F[flag] = table.concat(out, ",")
end
function Q.count(flag)
	local c = 0
	for _ in (F[flag] or ""):gmatch("[^,]+") do c = c + 1 end
	return c
end

------------------------------------------------------------------------------------------
-- DRAWING GUI LIBRARY
------------------------------------------------------------------------------------------
local ALL = {}
local cache = setmetatable({}, { __mode = "k" })
local FONT = 2
pcall(function()
	if Drawing.Fonts then FONT = Drawing.Fonts.UI or Drawing.Fonts.Monospace or Drawing.Fonts.System or FONT end
end)
local TS = 13 -- text size
local CW = 7 -- estimated px per character

local function D(kind, props)
	local ok, o = pcall(Drawing.new, kind)
	if not ok or not o then return nil end
	cache[o] = {}
	for k, v in pairs(props or {}) do
		pcall(function() o[k] = v end)
		cache[o][k] = v
	end
	ALL[#ALL + 1] = o
	return o
end
-- only writes when the value changed (Matcha writes are slow)
local function S(o, k, v)
	if not o then return end
	-- never hand the overlay a NaN spot (happens when the window is minimized and the screen size is 0)
	if (k == "Position" or k == "Size") and type(v) ~= "number" then
		local okv, x, y = pcall(function() return v.X, v.Y end)
		if okv and (x ~= x or y ~= y) then return end
	end
	local c = cache[o]
	if c and c[k] == v then return end
	if k == "Visible" and Q.hidden then
		if c then c[k] = v end -- remember it, show it again when the window comes back
		return
	end
	pcall(function() o[k] = v end)
	if c then c[k] = v end
end
-- hide every drawing while Roblox is minimized / not focused (drawing into a minimized window froze it)
function Q.setHidden(on)
	if Q.hidden == on then return end
	Q.hidden = on
	for _, o in ipairs(ALL) do
		local want = not on and cache[o] and cache[o].Visible
		pcall(function() o.Visible = want and true or false end)
	end
end
function Q.windowAway()
	for _, fn in ipairs({ isrbxactive, iswindowactive }) do
		if type(fn) == "function" then
			local ok, v = pcall(fn)
			if ok and v == false then return true end
			if ok then break end
		end
	end
	local ok, vp = pcall(function() return workspace.CurrentCamera.ViewportSize end)
	return ok and vp and (vp.X < 100 or vp.Y < 100) or false
end
local function V2(x, y) return Vector2.new(math.floor(x + 0.5), math.floor(y + 0.5)) end
local function textW(s) return #tostring(s) * CW end
local function TXT(props)
	props.Font = FONT
	props.Size = props.Size or TS
	props.FontSize = props.Size
	if props.Outline == nil then props.Outline = false end
	return D("Text", props)
end

local C = {
	bg = Color3.fromRGB(13, 13, 17), top = Color3.fromRGB(17, 17, 22), side = Color3.fromRGB(17, 17, 22),
	sec = Color3.fromRGB(20, 20, 26), box = Color3.fromRGB(29, 29, 37), line = Color3.fromRGB(35, 35, 45),
	text = Color3.fromRGB(232, 232, 238), dim = Color3.fromRGB(125, 125, 140), faint = Color3.fromRGB(80, 80, 94),
	hover = Color3.fromRGB(37, 37, 47), knobOff = Color3.fromRGB(95, 95, 110), accent = ACCENTS[F.accent] or ACCENTS.Honey,
}

local Win = { x = 270, y = 110, w = math.clamp(tonumber(F.menuW) or 760, 600, 1200), h = 400, visible = true, tabs = {}, cur = nil, dirty = true }
Win.SIDE, Win.HEAD, Win.FOOT = 156, 46, 26 -- sidebar width, header / footer height
Win.MINW, Win.MAXW = 600, 1200
local base = {}
base.shadow = D("Square", { Filled = true, Color = Color3.new(0, 0, 0), Transparency = 0.25, ZIndex = 1 })
base.shadow2 = D("Square", { Filled = true, Color = Color3.new(0, 0, 0), Transparency = 0.15, ZIndex = 1 })
base.bg = D("Square", { Filled = true, Color = C.bg, ZIndex = 2 })
base.border = D("Square", { Filled = false, Color = C.line, Thickness = 1, ZIndex = 5 })
-- left sidebar: logo + tab list
base.top = D("Square", { Filled = true, Color = C.side, ZIndex = 3 }) -- the sidebar
base.sideline = D("Square", { Filled = true, Color = C.line, ZIndex = 4 })
base.accent = D("Square", { Filled = true, Color = C.accent, ZIndex = 5 }) -- logo mark
base.title = TXT({ Text = "BEE SWARM", Color = C.text, Size = 15, ZIndex = 5 })
base.sub = TXT({ Text = "HUB  -  by bagel", Color = C.dim, ZIndex = 5 })
base.ver = TXT({ Text = "v3.2", Color = C.faint, ZIndex = 5 })
-- content header: page name + menu key hint
base.page = TXT({ Text = "", Color = C.text, Size = 17, ZIndex = 5 })
base.keyhint = TXT({ Text = "", Color = C.faint, ZIndex = 5 })
base.tabbar = D("Square", { Filled = true, Color = C.line, ZIndex = 4 }) -- line under the header
base.tabline = D("Square", { Filled = true, Color = C.line, ZIndex = 4 }) -- line over the footer
base.dot = D("Circle", { Radius = 3, Filled = true, Color = C.accent, NumSides = 12, Thickness = 1, ZIndex = 5 }) -- status light
base.footer = TXT({ Text = "", Color = C.dim, ZIndex = 5 })
-- resize grip (bottom right): three little diagonal dot rows
base.grip = {}
for i = 1, 6 do base.grip[i] = D("Square", { Filled = true, Color = C.faint, Size = Vector2.new(2, 2), ZIndex = 6 }) end
base.cursor = D("Circle", { Radius = 3, Filled = true, Color = C.accent, NumSides = 12, Thickness = 1, ZIndex = 99 })

local accentObjs = { base.accent, base.cursor }
local elementsAll = {}

-- popup (dropdown list), drawn over everything
local POP_ROWS = 16
local Pop = { open = false, el = nil, rows = {}, page = 0, x = 0, y = 0, w = 0, items = {} }
Pop.bg = D("Square", { Filled = true, Color = C.box, ZIndex = 60, Visible = false })
Pop.border = D("Square", { Filled = false, Color = C.line, Thickness = 1, ZIndex = 61, Visible = false })
for i = 1, POP_ROWS + 1 do
	Pop.rows[i] = {
		bg = D("Square", { Filled = true, Color = C.hover, ZIndex = 61, Visible = false }),
		t = TXT({ Text = "", Color = C.text, ZIndex = 62, Visible = false }),
	}
end

local function inRect(mx, my, r)
	return r and mx >= r[1] and mx <= r[1] + r[3] and my >= r[2] and my <= r[2] + r[4]
end

-- elements --------------------------------------------------------------------------------
local Section = {}
Section.__index = Section

local function newEl(sec, kind, h)
	local el = { kind = kind, h = h, objs = {}, sec = sec }
	sec.els[#sec.els + 1] = el
	elementsAll[#elementsAll + 1] = el
	return el
end
local function own(el, o) el.objs[#el.objs + 1] = o return o end

function Section:Label(textOrFn, color)
	local el = newEl(self, "label", 16)
	el.t = own(el, TXT({ Text = type(textOrFn) == "string" and textOrFn or "", Color = color or C.dim, ZIndex = 8 }))
	el.fn = type(textOrFn) == "function" and textOrFn or nil
	function el.place(x, y, w) S(el.t, "Position", V2(x, y + 1)) end
	function el.update() if el.fn then local ok, s = pcall(el.fn) S(el.t, "Text", ok and tostring(s) or "?") end end
	return el
end

function Section:Toggle(name, flag, cb, tip)
	-- a switch on the right: track lights up in the accent colour, knob slides over
	local el = newEl(self, "toggle", 20)
	el.tip = tip
	el.box = own(el, D("Square", { Filled = true, Color = C.box, ZIndex = 8 })) -- track
	el.edge = own(el, D("Square", { Filled = false, Color = C.line, Thickness = 1, ZIndex = 9 }))
	el.fill = own(el, D("Square", { Filled = true, Color = C.knobOff, ZIndex = 10 })) -- knob
	el.t = own(el, TXT({ Text = name, Color = C.text, ZIndex = 8 }))
	function el.refresh()
		local on = F[flag] == true
		S(el.box, "Color", on and C.accent or C.box)
		S(el.edge, "Color", on and C.accent or C.line)
		S(el.fill, "Color", on and C.bg or C.knobOff)
		S(el.t, "Color", on and C.text or C.dim)
		if el.rect then
			local tx = el.rect[1] + el.rect[3] - 28
			S(el.fill, "Position", V2(on and (tx + 17) or (tx + 3), el.rect[2] + 6))
		end
	end
	function el.place(x, y, w)
		el.rect = { x, y, w, 18 }
		local tx = x + w - 28
		S(el.box, "Position", V2(tx, y + 3)) S(el.box, "Size", V2(28, 14))
		S(el.edge, "Position", V2(tx, y + 3)) S(el.edge, "Size", V2(28, 14))
		S(el.fill, "Size", V2(8, 8))
		S(el.t, "Position", V2(x, y + 3))
		el.refresh()
	end
	function el.hover(on)
		if F[flag] ~= true then S(el.edge, "Color", on and C.faint or C.line) end
	end
	function el.click()
		F[flag] = not F[flag]
		el.refresh()
		if cb then task.spawn(function() cb(F[flag]) end) end
	end
	function el.set(v) F[flag] = v el.refresh() if cb then task.spawn(function() cb(v) end) end end
	el.update = function() el.refresh() end -- picks up changes made from outside the menu
	return el
end

function Section:Slider(name, flag, min, max, step, suffix, cb, tip)
	-- label + value badge on top, then a 6px track with an accent fill and a round two-tone knob
	local el = newEl(self, "slider", 36)
	el.tip = tip
	suffix = suffix or ""
	el.t = own(el, TXT({ Text = name, Color = C.text, ZIndex = 8 }))
	el.vbg = own(el, D("Square", { Filled = true, Color = C.box, ZIndex = 8 })) -- value badge
	el.v = own(el, TXT({ Text = "", Color = C.text, Center = true, ZIndex = 9 }))
	el.track = own(el, D("Square", { Filled = true, Color = C.box, ZIndex = 8 }))
	el.edge = own(el, D("Square", { Filled = false, Color = C.line, Thickness = 1, ZIndex = 9 }))
	el.fill = own(el, D("Square", { Filled = true, Color = C.accent, ZIndex = 10 }))
	el.ring = own(el, D("Circle", { Filled = true, Color = C.accent, Radius = 7, NumSides = 20, Thickness = 1, ZIndex = 11 }))
	el.knob = own(el, D("Circle", { Filled = true, Color = C.text, Radius = 4, NumSides = 16, Thickness = 1, ZIndex = 12 }))
	accentObjs[#accentObjs + 1] = el.ring
	local function show()
		local v = F[flag]
		local s = (step < 1) and string.format("%.2f", v) or tostring(math.floor(v + 0.5))
		return s .. suffix
	end
	el.hot = false
	function el.refresh()
		S(el.fill, "Color", C.accent)
		S(el.ring, "Color", C.accent)
		local s = show()
		S(el.v, "Text", s)
		if el.rect then
			local x, y, w = el.rect[1], el.rect[2], el.rect[3]
			local frac = math.clamp((F[flag] - min) / (max - min), 0, 1)
			local bw = textW(s) + 12
			S(el.vbg, "Position", V2(x + w - bw, y)) S(el.vbg, "Size", V2(bw, 16))
			S(el.v, "Position", V2(x + w - bw / 2, y + 1))
			-- knob centre stays inside the track
			local kx = x + 7 + (w - 14) * frac
			S(el.fill, "Size", V2(math.max(1, kx - x), 6))
			S(el.ring, "Position", V2(kx, y + 27))
			S(el.knob, "Position", V2(kx, y + 27))
			S(el.ring, "Radius", el.hot and 8 or 7)
		end
	end
	function el.place(x, y, w)
		el.rect = { x, y, w, 34 }
		el.trackRect = { x, y + 17, w, 20 }
		S(el.t, "Position", V2(x, y + 1))
		S(el.track, "Position", V2(x, y + 24)) S(el.track, "Size", V2(w, 6))
		S(el.edge, "Position", V2(x, y + 24)) S(el.edge, "Size", V2(w, 6))
		S(el.fill, "Position", V2(x, y + 24))
		el.refresh()
	end
	function el.hover(on)
		if on ~= el.hot then el.hot = on el.refresh() end
		S(el.vbg, "Color", on and C.hover or C.box)
	end
	function el.drag(mx)
		local x, w = el.rect[1] + 7, el.rect[3] - 14
		local frac = math.clamp((mx - x) / w, 0, 1)
		local v = min + (max - min) * frac
		v = math.floor(v / step + 0.5) * step
		v = math.clamp(v, min, max)
		if v ~= F[flag] then
			F[flag] = v
			el.refresh()
			if cb then cb(v) end
		end
	end
	el.click = function() end
	return el
end

function Section:Button(name, cb, tip)
	local el = newEl(self, "button", 24)
	el.tip = tip
	el.bg = own(el, D("Square", { Filled = true, Color = C.box, ZIndex = 8 }))
	el.edge = own(el, D("Square", { Filled = false, Color = C.line, Thickness = 1, ZIndex = 9 }))
	el.t = own(el, TXT({ Text = name, Color = C.text, Center = true, ZIndex = 10 }))
	el.flash = 0
	function el.place(x, y, w)
		el.rect = { x, y, w, 22 }
		S(el.bg, "Position", V2(x, y)) S(el.bg, "Size", V2(w, 22))
		S(el.edge, "Position", V2(x, y)) S(el.edge, "Size", V2(w, 22))
		S(el.t, "Position", V2(x + w / 2, y + 4))
	end
	function el.hover(on)
		local fl = tick() < el.flash
		S(el.bg, "Color", fl and C.accent or (on and C.hover or C.box))
		S(el.edge, "Color", (fl or on) and C.accent or C.line)
		S(el.t, "Color", fl and C.bg or C.text)
	end
	function el.click()
		el.flash = tick() + 0.15
		if cb then task.spawn(cb) end
	end
	return el
end

function Section:Dropdown(name, flag, options, cb, tip)
	local el = newEl(self, "dropdown", 40)
	el.tip = tip
	el.flag = flag
	el.options = options
	el.t = own(el, TXT({ Text = name, Color = C.dim, ZIndex = 8 }))
	el.bg = own(el, D("Square", { Filled = true, Color = C.box, ZIndex = 8 }))
	el.edge = own(el, D("Square", { Filled = false, Color = C.line, Thickness = 1, ZIndex = 9 }))
	el.v = own(el, TXT({ Text = "", Color = C.text, ZIndex = 10 }))
	el.arrow = own(el, TXT({ Text = "v", Color = C.dim, ZIndex = 10 }))
	function el.list()
		if type(el.options) == "function" then
			local ok, l = pcall(el.options)
			return ok and l or {}
		end
		return el.options
	end
	function el.refresh()
		local s = tostring(F[flag] or "-")
		if el.rect and textW(s) > el.rect[3] - 28 then s = s:sub(1, math.floor((el.rect[3] - 28) / CW) - 2) .. ".." end
		S(el.v, "Text", s)
	end
	function el.place(x, y, w)
		el.rect = { x, y + 16, w, 22 }
		S(el.t, "Position", V2(x, y))
		S(el.bg, "Position", V2(x, y + 16)) S(el.bg, "Size", V2(w, 22))
		S(el.edge, "Position", V2(x, y + 16)) S(el.edge, "Size", V2(w, 22))
		S(el.v, "Position", V2(x + 8, y + 20))
		S(el.arrow, "Position", V2(x + w - 14, y + 20))
		el.refresh()
	end
	function el.hover(on)
		local open = Pop.open and Pop.el == el
		S(el.bg, "Color", on and C.hover or C.box)
		S(el.edge, "Color", (on or open) and C.accent or C.line)
		S(el.arrow, "Color", (on or open) and C.accent or C.dim)
	end
	function el.choose(v)
		F[flag] = v
		el.refresh()
		if cb then task.spawn(function() cb(v) end) end
	end
	function el.click()
		if Pop.open and Pop.el == el then Pop.open = false return end
		Pop.open, Pop.el, Pop.page = true, el, 0
		Pop.items = el.list()
		-- start on the page holding the current value
		for i, v in ipairs(Pop.items) do
			if v == F[flag] then Pop.page = math.floor((i - 1) / (POP_ROWS - 1)) break end
		end
	end
	return el
end

-- pick several: the list stays open, each click ticks / unticks a row
function Section:MultiDrop(name, flag, options, tip)
	local el = self:Dropdown(name, flag, options, nil, tip)
	el.multi = true
	function el.refresh()
		local n = Q.count(flag)
		S(el.v, "Text", n == 0 and "None selected" or (n .. " selected"))
	end
	function el.toggle(v) Q.toggle(flag, v) el.refresh() end
	function el.click()
		if Pop.open and Pop.el == el then Pop.open = false return end
		Pop.open, Pop.el, Pop.page = true, el, 0
		Pop.items = el.list()
	end
	return el
end

-- progress bar: fn returns (fraction, text)
function Section:Bar(fn)
	local el = newEl(self, "bar", 20)
	el.bg = own(el, D("Square", { Filled = true, Color = C.box, ZIndex = 8 }))
	el.fill = own(el, D("Square", { Filled = true, Color = C.accent, ZIndex = 9 }))
	el.edge = own(el, D("Square", { Filled = false, Color = C.line, Thickness = 1, ZIndex = 10 }))
	el.t = own(el, TXT({ Text = "", Color = C.text, Center = true, Outline = true, ZIndex = 11 }))
	function el.place(x, y, w)
		el.rect = { x, y, w, 18 }
		S(el.bg, "Position", V2(x, y)) S(el.bg, "Size", V2(w, 18))
		S(el.edge, "Position", V2(x, y)) S(el.edge, "Size", V2(w, 18))
		S(el.fill, "Position", V2(x, y))
		S(el.t, "Position", V2(x + w / 2, y + 2))
		el.update()
	end
	function el.update()
		if not el.rect then return end
		local ok, f, s = pcall(fn)
		if not ok then f, s = 0, "?" end
		S(el.fill, "Color", C.accent)
		S(el.fill, "Size", V2(math.max(1, el.rect[3] * math.clamp(f or 0, 0, 1)), 18))
		S(el.t, "Text", tostring(s or ""))
	end
	return el
end

-- keybind: click it, then press a key (Escape = none)
local listening = nil
local binds = {}
function Section:Keybind(name, flag, cb, tip)
	local el = newEl(self, "keybind", 18)
	el.tip = tip or "Click, then press a key. Escape clears it."
	el.flag = flag
	el.t = own(el, TXT({ Text = name, Color = C.text, ZIndex = 8 }))
	el.bg = own(el, D("Square", { Filled = true, Color = C.box, ZIndex = 8 }))
	el.edge = own(el, D("Square", { Filled = false, Color = C.line, Thickness = 1, ZIndex = 9 }))
	el.v = own(el, TXT({ Text = "", Color = C.accent, Center = true, ZIndex = 10 }))
	local function label() return listening == el and "..." or tostring(F[flag]) end
	function el.refresh()
		S(el.v, "Text", label())
		S(el.v, "Color", C.accent)
		if el.rect then
			local bw = math.max(44, textW(label()) + 14)
			local bx = el.rect[1] + el.rect[3] - bw
			S(el.bg, "Position", V2(bx, el.rect[2])) S(el.bg, "Size", V2(bw, 16))
			S(el.edge, "Position", V2(bx, el.rect[2])) S(el.edge, "Size", V2(bw, 16))
			S(el.v, "Position", V2(bx + bw / 2, el.rect[2] + 1))
		end
	end
	function el.place(x, y, w)
		el.rect = { x, y, w, 16 }
		S(el.t, "Position", V2(x, y + 1))
		el.refresh()
	end
	function el.click()
		listening = el
		el.refresh()
	end
	el.update = el.refresh
	function el.assign(n)
		F[flag] = n
		listening = nil
		el.refresh()
		Win.dirty = true
	end
	if cb then binds[#binds + 1] = { flag = flag, cb = cb, was = false } end
	return el
end

-- toast notifications (top right) -----------------------------------------------------------
local TOASTS = {}
local toastPool = {}
for i = 1, 5 do
	toastPool[i] = {
		bg = D("Square", { Filled = true, Color = C.side, Transparency = 0.96, ZIndex = 80, Visible = false }),
		bar = D("Square", { Filled = true, Color = C.accent, ZIndex = 81, Visible = false }),
		t = TXT({ Text = "", Color = C.text, ZIndex = 82, Visible = false }),
		b = TXT({ Text = "", Color = C.dim, ZIndex = 82, Visible = false }),
	}
end
local function toast(title, body, secs)
	if F.toasts == false then return end
	table.insert(TOASTS, 1, { title = title, body = body or "", t1 = tick() + (secs or 5) })
	while #TOASTS > #toastPool do table.remove(TOASTS) end
end
local function drawToasts()
	local vw = 1280
	pcall(function() vw = workspace.CurrentCamera.ViewportSize.X end)
	local now = tick()
	for i = #TOASTS, 1, -1 do if TOASTS[i].t1 < now then table.remove(TOASTS, i) end end
	for i, p in ipairs(toastPool) do
		local d = TOASTS[i]
		if d then
			local w = math.max(textW(d.title), textW(d.body)) + 24
			local x, y = vw - w - 16, 70 + (i - 1) * 48
			S(p.bg, "Position", V2(x, y)) S(p.bg, "Size", V2(w, 40))
			S(p.bar, "Position", V2(x, y)) S(p.bar, "Size", V2(3, 40)) S(p.bar, "Color", C.accent)
			S(p.t, "Position", V2(x + 12, y + 5)) S(p.t, "Text", d.title) S(p.t, "Color", C.text)
			S(p.b, "Position", V2(x + 12, y + 21)) S(p.b, "Text", d.body)
			for _, o in pairs(p) do S(o, "Visible", true) end
		else
			for _, o in pairs(p) do S(o, "Visible", false) end
		end
	end
end

-- tabs / sections -------------------------------------------------------------------------
local function newTab(name)
	local tab = { name = name, left = {}, right = {} }
	tab.bg = D("Square", { Filled = true, Color = C.box, ZIndex = 4 })
	tab.t = TXT({ Text = name, Color = C.dim, ZIndex = 6 })
	tab.under = D("Square", { Filled = true, Color = C.accent, ZIndex = 6 }) -- active marker on the left
	Win.tabs[#Win.tabs + 1] = tab
	if not Win.cur then Win.cur = tab end
	function tab:Section(title, side)
		local sec = setmetatable({ title = title, els = {}, tab = tab }, Section)
		sec.bg = D("Square", { Filled = true, Color = C.sec, ZIndex = 6 })
		sec.edge = D("Square", { Filled = false, Color = C.line, Thickness = 1, ZIndex = 7 })
		sec.t = TXT({ Text = title:upper(), Color = C.dim, ZIndex = 8 })
		sec.line = D("Square", { Filled = true, Color = C.line, ZIndex = 7 }) -- under the title
		sec.mark = D("Square", { Filled = true, Color = C.accent, ZIndex = 8 }) -- small accent tick
		accentObjs[#accentObjs + 1] = sec.mark
		local col = (side == "Right") and tab.right or tab.left
		col[#col + 1] = sec
		return sec
	end
	return tab
end

local function secHeight(sec)
	local h = 34
	for _, el in ipairs(sec.els) do h = h + el.h + 5 end
	return h + 6
end

local function showSection(sec, on)
	S(sec.bg, "Visible", on) S(sec.edge, "Visible", on) S(sec.t, "Visible", on)
	S(sec.line, "Visible", on) S(sec.mark, "Visible", on)
	for _, el in ipairs(sec.els) do
		el.shown = on
		for _, o in ipairs(el.objs) do S(o, "Visible", on) end
		if el.refresh then el.refresh() end
	end
end

local TOP_H, TAB_H = 46, 26 -- TOP_H = draggable header height, TAB_H = sidebar row height
local function layout()
	Win.dirty = false
	local vis = Win.visible
	local x, y, w = Win.x, Win.y, Win.w
	local SW, HH, FH = Win.SIDE, Win.HEAD, Win.FOOT
	local cx0 = x + SW + 14 -- content area left
	local cw = w - SW - 28 -- content area width
	local colW = math.floor((cw - 12) / 2)
	local contentY = y + HH + 12

	-- height: tallest column of the current tab, but never shorter than the tab list
	local tallest = 0
	if Win.cur then
		for _, col in ipairs({ Win.cur.left, Win.cur.right }) do
			local hh = 0
			for _, sec in ipairs(col) do hh = hh + secHeight(sec) + 10 end
			tallest = math.max(tallest, hh)
		end
	end
	local n = #Win.tabs
	local h = math.max(HH + 12 + tallest + FH, 70 + n * TAB_H + 40)
	Win.h = h

	-- frame + soft shadow
	S(base.shadow, "Position", V2(x - 2, y - 2)) S(base.shadow, "Size", V2(w + 4, h + 4))
	S(base.shadow2, "Position", V2(x - 6, y - 6)) S(base.shadow2, "Size", V2(w + 12, h + 12))
	S(base.bg, "Position", V2(x, y)) S(base.bg, "Size", V2(w, h))
	S(base.border, "Position", V2(x, y)) S(base.border, "Size", V2(w, h))
	-- sidebar
	S(base.top, "Position", V2(x, y)) S(base.top, "Size", V2(SW, h))
	S(base.sideline, "Position", V2(x + SW, y)) S(base.sideline, "Size", V2(1, h))
	S(base.accent, "Position", V2(x + 16, y + 17)) S(base.accent, "Size", V2(4, 26))
	S(base.title, "Position", V2(x + 28, y + 14))
	S(base.sub, "Position", V2(x + 28, y + 32))
	S(base.ver, "Position", V2(x + 16, y + h - 22))
	-- header
	S(base.page, "Text", Win.cur and Win.cur.name or "")
	S(base.page, "Position", V2(cx0, y + 14))
	local hint = "[" .. F.menuKey .. "] to hide"
	S(base.keyhint, "Text", hint)
	S(base.keyhint, "Position", V2(x + w - textW(hint) - 14, y + 18))
	S(base.tabbar, "Position", V2(x + SW + 1, y + HH)) S(base.tabbar, "Size", V2(w - SW - 1, 1))
	-- footer
	S(base.tabline, "Position", V2(x + SW + 1, y + h - FH)) S(base.tabline, "Size", V2(w - SW - 1, 1))
	S(base.dot, "Position", V2(cx0 + 3, y + h - FH / 2))
	S(base.footer, "Position", V2(cx0 + 12, y + h - FH + 6))
	for _, k in ipairs({ "shadow", "shadow2", "bg", "border", "top", "sideline", "accent", "title", "sub", "ver", "page", "keyhint", "tabbar", "tabline", "dot", "footer" }) do
		S(base[k], "Visible", vis)
	end
	-- resize grip dots, and the area you grab
	local gp = { { 6, 6 }, { 10, 6 }, { 6, 10 }, { 14, 6 }, { 10, 10 }, { 6, 14 } }
	for i, g in ipairs(base.grip) do
		S(g, "Position", V2(x + w - gp[i][1] - 2, y + h - gp[i][2] - 2))
		S(g, "Color", Win.gripHot and C.accent or C.faint)
		S(g, "Visible", vis)
	end
	Win.gripRect = { x + w - 18, y + h - 18, 18, 18 }

	-- tab list
	for i, tab in ipairs(Win.tabs) do
		local ty = y + 64 + (i - 1) * TAB_H
		local active = tab == Win.cur
		tab.rect = { x + 8, ty, SW - 16, TAB_H - 2 }
		S(tab.bg, "Position", V2(x + 8, ty)) S(tab.bg, "Size", V2(SW - 16, TAB_H - 2))
		S(tab.bg, "Color", active and C.box or C.hover)
		S(tab.t, "Position", V2(x + 22, ty + 5))
		S(tab.t, "Color", active and C.text or C.dim)
		S(tab.under, "Position", V2(x + 8, ty)) S(tab.under, "Size", V2(2, TAB_H - 2))
		S(tab.under, "Color", C.accent)
		S(tab.bg, "Visible", vis and (active or tab.hot == true)) S(tab.t, "Visible", vis) S(tab.under, "Visible", vis and active)

		for ci, col in ipairs({ tab.left, tab.right }) do
			local cx = cx0 + (ci - 1) * (colW + 12)
			local cy = contentY
			for _, sec in ipairs(col) do
				local on = vis and active
				if active then
					local sh = secHeight(sec)
					S(sec.bg, "Position", V2(cx, cy)) S(sec.bg, "Size", V2(colW, sh))
					S(sec.edge, "Position", V2(cx, cy)) S(sec.edge, "Size", V2(colW, sh))
					S(sec.mark, "Position", V2(cx + 10, cy + 10)) S(sec.mark, "Size", V2(2, 10))
					S(sec.t, "Position", V2(cx + 18, cy + 8))
					S(sec.line, "Position", V2(cx + 1, cy + 27)) S(sec.line, "Size", V2(colW - 2, 1))
					local ey = cy + 36
					for _, el in ipairs(sec.els) do
						el.place(cx + 12, ey, colW - 24)
						ey = ey + el.h + 5
					end
					cy = cy + sh + 10
				end
				showSection(sec, on)
			end
		end
	end
end

local function setAccent(name)
	C.accent = ACCENTS[name] or C.accent
	for _, o in ipairs(accentObjs) do S(o, "Color", C.accent) end
	for _, tab in ipairs(Win.tabs) do S(tab.under, "Color", C.accent) end
	for _, el in ipairs(elementsAll) do if el.refresh then el.refresh() end end
	Win.dirty = true
end

local function hidePopup()
	Pop.open = false
	S(Pop.bg, "Visible", false) S(Pop.border, "Visible", false)
	for _, r in ipairs(Pop.rows) do S(r.bg, "Visible", false) S(r.t, "Visible", false) end
end

-- returns row index under mouse (or nil); draws the open dropdown list
local function drawPopup(mx, my)
	if not Pop.open or not Pop.el or not Pop.el.rect or not Win.visible then hidePopup() return nil end
	local el = Pop.el
	local items = Pop.items
	local per = POP_ROWS - 1
	local pages = math.max(1, math.ceil(#items / per))
	Pop.page = math.clamp(Pop.page, 0, pages - 1)
	local x, y, w = el.rect[1], el.rect[2] + el.rect[4] + 2, el.rect[3]
	local rowsShown = math.min(per, #items - Pop.page * per)
	local extra = pages > 1 and 1 or 0
	local total = math.max(1, rowsShown + extra)
	local rh = 18
	S(Pop.bg, "Position", V2(x, y)) S(Pop.bg, "Size", V2(w, total * rh + 4)) S(Pop.bg, "Visible", true)
	S(Pop.border, "Position", V2(x, y)) S(Pop.border, "Size", V2(w, total * rh + 4)) S(Pop.border, "Visible", true)
	S(Pop.border, "Color", C.accent)
	local hovered = nil
	for i = 1, POP_ROWS do
		local r = Pop.rows[i]
		local idx = Pop.page * per + i
		local isPager = (i == rowsShown + 1) and extra == 1
		local show = (i <= rowsShown) or isPager
		if show then
			local ry = y + 2 + (i - 1) * rh
			local hov = mx >= x and mx <= x + w and my >= ry and my < ry + rh
			if hov then hovered = isPager and "pager" or idx end
			S(r.bg, "Position", V2(x + 2, ry)) S(r.bg, "Size", V2(w - 4, rh))
			S(r.bg, "Visible", hov)
			S(r.t, "Position", V2(x + 8, ry + 2))
			if isPager then
				S(r.t, "Text", string.format("< page %d/%d >  (click for next)", Pop.page + 1, pages))
				S(r.t, "Color", C.accent)
			else
				local v = tostring(items[idx])
				if el.multi then
					local on = Q.has(el.flag, v)
					S(r.t, "Text", (on and "[x] " or "[  ] ") .. v)
					S(r.t, "Color", on and C.accent or C.dim)
				else
					S(r.t, "Text", v)
					S(r.t, "Color", (items[idx] == F[el.flag]) and C.accent or C.text)
				end
			end
			S(r.t, "Visible", true)
		else
			S(r.bg, "Visible", false) S(r.t, "Visible", false)
		end
	end
	S(Pop.rows[POP_ROWS + 1].bg, "Visible", false) S(Pop.rows[POP_ROWS + 1].t, "Visible", false)
	Pop.rect = { x, y, w, total * rh + 4 }
	return hovered
end

------------------------------------------------------------------------------------------
-- GAME FEATURES
------------------------------------------------------------------------------------------
local session = { t0 = tick(), honey0 = stat("Honey"), converts = 0, tokens = 0, deaths = 0 }
local state = "Idle"
local converting = false
local inFieldNow = false
local toyBusy = false
local toyStatus = "Off"
local lastUsed = {}
-- remember when each toy was used (saved to a file so re-running the script doesn't redo them)
local TOY_FILE = "BeeHub_toys.cfg"
local function wallNow()
	local ok, t = pcall(function() return os.time() end)
	return ok and tonumber(t) or nil
end
local function saveToyTimes()
	local now = wallNow()
	if not now then return end
	local lines = {}
	for n, t in pairs(lastUsed) do lines[#lines + 1] = n .. "=" .. math.floor(now - (tick() - t)) end
	pcall(writefile, TOY_FILE, table.concat(lines, "\n"))
end
do
	local now = wallNow()
	local ok, txt = pcall(readfile, TOY_FILE)
	if now and ok and type(txt) == "string" then
		for line in txt:gmatch("[^\r\n]+") do
			local n, t = line:match("^(.-)=(%d+)$")
			if n and tonumber(t) then lastUsed[n] = tick() - (now - tonumber(t)) end
		end
	end
end

local function stopFarm() return not running or not F.autofarm or toyBusy end

-- LEGIT MODE ----------------------------------------------------------------------------------
-- walk like a player: Humanoid:MoveTo (real walk animation, normal WalkSpeed, collisions on),
-- routes from PathfindingService, jump where the path says so or when stuck.
-- If the executor can't drive the Humanoid (MoveTo does nothing), fall back to sliding along the
-- ground at your WalkSpeed so it still looks like walking.
function Q.jump(h)
	if not pcall(function() h.Jump = true end) then tapKey(0x20) end
end
function Q.stopWalk()
	local h, hrp = hum(), root()
	if h and hrp and not Q.mtBroken then pcall(function() h:MoveTo(hrp.Position) end) end
end
-- one frame of walking toward pos (call it every frame)
function Q.walkStep(h, hrp, pos, dt)
	if not Q.mtBroken then
		local now = tick()
		if not Q.mtAt or now - Q.mtAt > 0.7 or not Q.mtGoal or (Q.mtGoal - pos).Magnitude > 1 then
			-- did the last MoveTo do anything? (no move + no MoveDirection 4 times in a row = executor can't do it)
			if Q.mtAt and now - Q.mtAt > 0.6 and Q.mtFrom then
				local md = ZERO
				pcall(function() md = h.MoveDirection end)
				if (hrp.Position - Q.mtFrom).Magnitude < 0.3 and md.Magnitude < 0.05 then
					Q.mtFails = (Q.mtFails or 0) + 1
				else
					Q.mtFails = 0
				end
				if Q.mtFails >= 4 then
					Q.mtBroken = true
					toast("Legit mode", "This executor can't walk the character - sliding at walk speed instead")
				end
			end
			Q.mtAt, Q.mtGoal, Q.mtFrom = now, pos, hrp.Position
			if not pcall(function() h:MoveTo(pos) end) then Q.mtBroken = true end
		end
		return
	end
	local p = hrp.Position
	local flat = Vector3.new(pos.X - p.X, 0, pos.Z - p.Z)
	if flat.Magnitude < 0.5 then return end
	local spd = 16
	pcall(function() spd = math.clamp(h.WalkSpeed, 8, 40) end)
	local np = p + flat.Unit * math.min(flat.Magnitude, spd * dt)
	setPos(hrp, np, Vector3.new(pos.X, np.Y, pos.Z))
end
-- route from PathfindingService ({pos, jump} list). The client can only plan ~50 studs at a time in
-- BSS (longer = NoPath), so far targets get a short leg toward them: straight ahead first, then
-- angled left / right around whatever is in the way. Straight line if nothing works.
function Q.pathTo(from, to)
	local out
	pcall(function()
		local path = game:GetService("PathfindingService"):CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 8 })
		path:ComputeAsync(from, to)
		if path.Status == Enum.PathStatus.Success then
			out = {}
			for i, w in ipairs(path:GetWaypoints()) do
				if i > 1 then out[#out + 1] = { pos = w.Position, jump = w.Action == Enum.PathWaypointAction.Jump } end
			end
		end
	end)
	return out
end
function Q.legitPath(from, to)
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local total = flat.Magnitude
	if total <= 45 then
		local r = Q.pathTo(from, to)
		if r and #r > 0 then return r end
	else
		local dir = flat.Unit
		for _, dist in ipairs({ 45, 28 }) do
			for _, deg in ipairs({ 0, 25, -25, 50, -50, 80, -80 }) do
				local a = math.rad(deg)
				local d = Vector3.new(dir.X * math.cos(a) - dir.Z * math.sin(a), 0, dir.X * math.sin(a) + dir.Z * math.cos(a))
				local y = from.Y + math.clamp(to.Y - from.Y, -dist, dist) * (dist / total)
				local r = Q.pathTo(from, Vector3.new(from.X + d.X * dist, y, from.Z + d.Z * dist))
				if r and #r > 0 then return r end
			end
		end
	end
	return { { pos = to } }
end
-- walk all the way to target; false if aborted / died / stuck for good
function Q.legitWalk(target, abort)
	local h, hrp = hum(), root()
	if not h or not hrp then return false end
	local startChar, gen = LP.Character, Q.gen
	local wps, i = Q.legitPath(hrp.Position, target), 1
	local spd = 16
	pcall(function() spd = math.max(8, h.WalkSpeed) end)
	local maxT = (target - hrp.Position).Magnitude / spd * 3 + 15
	local t0, last = tick(), tick()
	local progP, progT, stuck = hrp.Position, tick(), 0
	while running do
		if abort and abort() then Q.stopWalk() return false end
		if Q.gen ~= gen or LP.Character ~= startChar then return false end
		h, hrp = hum(), root()
		if not h or not hrp or h.Health <= 0 then return false end
		local p = hrp.Position
		local toT = Vector3.new(target.X - p.X, 0, target.Z - p.Z).Magnitude
		if toT < 3 and math.abs(target.Y - p.Y) < 10 then Q.stopWalk() return true end
		local wp = wps[i]
		if not wp then
			-- ran out of route but not there yet: walk straight at it
			wps, i = { { pos = target } }, 1
			wp = wps[1]
		end
		local now = tick()
		local close = Vector3.new(wp.pos.X - p.X, 0, wp.pos.Z - p.Z).Magnitude < 2.5
		if close and i < #wps then
			i = i + 1
			if wps[i].jump then Q.jump(h) end
		elseif close then
			-- end of this leg: plan the next one from here (a leg that ends where we stand = walk straight)
			wps, i = Q.legitPath(p, target), 1
			if Vector3.new(wps[#wps].pos.X - p.X, 0, wps[#wps].pos.Z - p.Z).Magnitude < 4 then wps = { { pos = target } } end
		else
			local dt = math.min(now - last, 0.1)
			last = now
			Q.walkStep(h, hrp, wp.pos, dt)
		end
		-- not getting anywhere: jump, every 3rd time ask for a new route, give up after a while
		if (p - progP).Magnitude > 1.5 then
			progP, progT = p, now
		elseif now - progT > 1.2 then
			progT = now
			stuck = stuck + 1
			Q.jump(h)
			if stuck % 3 == 0 then wps, i = Q.legitPath(p, target), 1 end
			if stuck > 9 then Q.stopWalk() return false end
		end
		if now - t0 > maxT then Q.stopWalk() return false end
		task.wait()
	end
	return false
end

-- move smoothly (works on any executor that can write positions)
local function travelRaw(target, speed, abort)
	if F.legit then return Q.legitWalk(target, abort) end
	local t0 = tick()
	local last = tick()
	local maxT = 60
	pcall(function() maxT = math.max(60, (target - root().Position).Magnitude / speed * 1.5 + 10) end)
	local startChar = LP.Character
	local lastP
	local gen = Q.gen
	while running do
		if abort and abort() then return false end
		if Q.gen ~= gen then return false end -- Unstuck pressed
		if LP.Character ~= startChar then return false end -- died / respawned
		local hrp = root()
		if not hrp then return false end
		local h = hum()
		if h and h.Health <= 0 then return false end
		local p = hrp.Position
		-- the server yanked us back (zone we can't enter): give up
		if lastP and (p - lastP).Magnitude > 40 + speed * 0.1 then return false end
		local d = target - p
		local dist = d.Magnitude
		if dist < 2 then break end
		local now = tick()
		local dt = math.min(now - last, 0.1)
		last = now
		local step = math.min(dist, speed * dt) -- real frame time (a 1/60 floor = too fast at high FPS)
		setCollide(false)
		lastP = p + d.Unit * step
		setPos(hrp, lastP, target)
		zeroVel(hrp)
		if now - t0 > maxT then return false end
		task.wait()
	end
	local hrp = root()
	if hrp then setPos(hrp, target) zeroVel(hrp) end
	return true
end
-- always turn collisions back on afterwards, even if the trip was cut short
local traveling = 0
local function travel(target, speed, abort)
	traveling = traveling + 1
	local ok, res = pcall(travelRaw, target, speed, abort)
	traveling = traveling - 1
	setCollide(true)
	return ok and res
end
local function tpTo(pos)
	task.spawn(function() travel(pos, F.travelSpeed) end)
end

-- tokens -----------------------------------------------------------------------------------
local tokenCache, tokenT = {}, 0
local rjCache = {}
local tried = {}
local function tokenKey(p) return math.floor(p.X) .. "," .. math.floor(p.Z) end
local function tokens()
	if tick() - tokenT > 0.25 then
		tokenT = tick()
		tokenCache, rjCache = {}, {}
		local info = {}
		local ok, list = pcall(function() return workspace.Collectibles:GetChildren() end)
		if ok then
			for _, t in ipairs(list) do
				local ok2, pos, tr = pcall(function() return t.Position, t.Transparency end)
				if ok2 and pos and tr < 0.3 then
					local id = Q.texId(t)
					local name = Q.nameOf(id)
					if id then
						local k = id .. "@" .. tokenKey(pos)
						if not Q.idKeys[k] then Q.idKeys[k] = true Q.idCount[id] = (Q.idCount[id] or 0) + 1 end
					end
					-- skipped tokens are left out of normal grabbing completely
					if not (name and Q.has("skipList", name)) then tokenCache[#tokenCache + 1] = pos end
					info[#info + 1] = { pos = pos, name = name, id = id }
					if id == Q.RJ_ID then rjCache[#rjCache + 1] = pos end -- (old picture id was the Diamond Egg)
				end
			end
		end
		Q.tokInfo = info
		Q.saveSeen()
		if not Q.tex.told and Q.tex.good == 0 and Q.tex.bad >= 40 then
			Q.tex.told = true
			pcall(writefile, "BeeHub_tokenread.txt", Q.texStatus() .. "\nfailed reads: " .. Q.tex.bad)
			toast("Can't read token names", Q.tex.why, 12)
		end
	end
	return tokenCache
end
-- is there still a token at this spot?
function Q.tokenAt(pos)
	for _, p in ipairs(tokens()) do
		if (p - pos).Magnitude < 3 then return true end
	end
	return false
end
local function royalJellies()
	tokens()
	return rjCache
end
-- nearest free token (or royal jelly) within range of a point
local function nearestOf(list, from, range)
	local best, bd = nil, range
	local now = tick()
	for _, pos in ipairs(list) do
		if (tried[tokenKey(pos)] or 0) < now then
			local d = (pos - from).Magnitude
			if d < bd then best, bd = pos, d end
		end
	end
	return best
end
-- fly onto a token; if we can't get there (death / yanked back) skip that spot for 10 min
local function grabToken(pos, abort, speed)
	local key = tokenKey(pos)
	tried[key] = tick() + 4
	-- stop flying if the token disappears on the way (someone took it / it timed out / we touched it)
	local gone = false
	local function ab()
		if abort and abort() then return true end
		if not Q.tokenAt(pos) then gone = true return true end
		return false
	end
	local ok = travel(pos + Vector3.new(0, 2, 0), speed or F.travelSpeed, ab)
	if not ok then
		if gone then
			local hrp = root()
			return hrp ~= nil and (hrp.Position - pos).Magnitude < 10 -- vanished as we reached it = we got it
		end
		if not (abort and abort()) then tried[key] = tick() + 600 end
		return false
	end
	-- still there after we stood on it = we can't take it
	task.wait(0.35)
	tokenT = 0
	for _, p in ipairs(tokens()) do
		if (p - pos).Magnitude < 3 then tried[key] = tick() + 600 return false end
	end
	return true
end
local threatNear -- defined with the monster code below
-- bubbles (pop them by walking through: bonus pollen)
local bubbleCache, bubbleT = {}, 0
local function bubbles()
	if tick() - bubbleT > 0.3 then
		bubbleT = tick()
		bubbleCache = {}
		pcall(function()
			for _, b in ipairs(workspace.Particles:GetChildren()) do
				if b.Name == "Bubble" then bubbleCache[#bubbleCache + 1] = b.Position end
			end
		end)
	end
	return bubbleCache
end
local function inZone(pos, zone, pad)
	local zp, zs = zone.Position, zone.Size
	pad = pad or 4
	return math.abs(pos.X - zp.X) < zs.X / 2 + pad and math.abs(pos.Z - zp.Z) < zs.Z / 2 + pad and math.abs(pos.Y - zp.Y) < 15
end
local function bestToken(zone, from)
	local zp, zs = zone.Position, zone.Size
	local best, bd = nil, F.tokenRange
	local now = tick()
	-- priority tokens in the field come first, wherever they are in it
	if F.prioTokens then
		tokens()
		local pd = math.huge
		for _, e in ipairs(Q.tokInfo) do
			if e.name and (Q.has("prioList", e.name) or Q.has("rareList", e.name)) and inZone(e.pos, zone)
				and (tried[tokenKey(e.pos)] or 0) < now and not (F.avoid and threatNear(e.pos, F.avoidDist * 0.6)) then
				local d = (e.pos - from).Magnitude
				if d < pd then best, pd = e.pos, d end
			end
		end
		if best then return best, true end
	end
	local list = {}
	if F.tokens then for _, p in ipairs(tokens()) do list[#list + 1] = p end end
	if F.bubbles then for _, p in ipairs(bubbles()) do list[#list + 1] = p end end
	for _, pos in ipairs(list) do
		if math.abs(pos.X - zp.X) < zs.X / 2 + 4 and math.abs(pos.Z - zp.Z) < zs.Z / 2 + 4 and math.abs(pos.Y - zp.Y) < 15 then
			local k = tokenKey(pos)
			if (tried[k] or 0) < now and not (F.avoid and threatNear(pos, F.avoidDist * 0.6)) then
				local d = (pos - from).Magnitude
				if d < bd then best, bd = pos, d end
			end
		end
	end
	return best
end
-- nearest picked token outside your field: rare list anywhere in range, priority list close by
function Q.pickedNear(from, zone)
	if not F.prioTokens then return nil end
	tokens()
	local now = tick()
	local best, bd, bname = nil, math.huge, nil
	for _, e in ipairs(Q.tokInfo) do
		if e.name and (tried[tokenKey(e.pos)] or 0) < now and not (zone and inZone(e.pos, zone)) then
			local d = (e.pos - from).Magnitude
			local want = d < (F.tokenRange * 2) and Q.has("prioList", e.name)
			if want and d < bd and not (F.avoid and threatNear(e.pos, F.avoidDist * 0.6)) then
				best, bd, bname = e.pos, d, e.name
			end
		end
	end
	return best, bname
end
function Q.got(name)
	session.rare = (session.rare or 0) + 1
	toast("Picked up " .. tostring(name), "Rare / priority token")
end

-- field movement patterns ------------------------------------------------------------------
local pat = { i = 0, a = 0 }
local function nextPoint(zone)
	local zp, zs = zone.Position, zone.Size
	local hx, hz = zs.X / 2 * F.fieldArea / 100, zs.Z / 2 * F.fieldArea / 100
	local y = zp.Y + 4
	if F.pattern == "Snake" then
		local rows = 6
		pat.i = (pat.i + 1) % (rows * 2)
		local row = math.floor(pat.i / 2)
		local side = (pat.i % 2 == 0) and -1 or 1
		if row % 2 == 1 then side = -side end
		return Vector3.new(zp.X + side * hx, y, zp.Z - hz + (2 * hz) * row / (rows - 1))
	elseif F.pattern == "Circle" then
		pat.a = pat.a + math.pi / 6
		return Vector3.new(zp.X + math.cos(pat.a) * hx * 0.8, y, zp.Z + math.sin(pat.a) * hz * 0.8)
	elseif F.pattern == "Center" then
		return Vector3.new(zp.X + (math.random() - 0.5) * 10, y, zp.Z + (math.random() - 0.5) * 10)
	end
	return Vector3.new(zp.X + (math.random() * 2 - 1) * hx, y, zp.Z + (math.random() * 2 - 1) * hz)
end

-- monsters near you (cached), used for dodging
local mobCache, mobT = {}, 0
local function mobs()
	if tick() - mobT > 0.4 then
		mobT = tick()
		mobCache = {}
		pcall(function()
			for _, m in ipairs(workspace.Monsters:GetChildren()) do
				local p = partOf(m)
				if p then mobCache[#mobCache + 1] = { name = m.Name, pos = p.Position } end
			end
		end)
	end
	return mobCache
end
-- dodge = hop up for a moment when a monster gets close (we control your height while farming)
local lastDodge, hopUntil = 0, 0
local function dodgeCheck(p)
	if not F.dodge or tick() - lastDodge < 0.9 then return end
	for _, m in ipairs(mobs()) do
		if (m.pos - p).Magnitude < 16 then
			lastDodge = tick()
			hopUntil = tick() + 0.45
			return
		end
	end
end
local function hopY() return (tick() < hopUntil) and 7 or 0 end

-- nearest monster within range (ignores the one you're hunting)
threatNear = function(p, range)
	local best, bd = nil, range
	for _, m in ipairs(mobs()) do
		local hunted = (F.huntVicious and m.name:find("^Vicious")) or (F.huntWindy and m.name:find("^Windy"))
		if not hunted then
			local d = (Vector3.new(m.pos.X, p.Y, m.pos.Z) - p).Magnitude
			if d < bd then best, bd = m, d end
		end
	end
	return best
end

-- built-in ranking, most valuable first (not shown in the menu)
Q.RANK = {}
do
	local i = 0
	for n in ([[Mythic Egg,Sticker,Diamond Egg,Star Jelly,Gold Egg,Beequip Case,Glitched Drive,Super Smoothie,Turpentine,Swirled Wax,
Caustic Wax,Loaded Dice,Star Treat,Atomic Treat,Silver Egg,Box-O-Frogs,Cog,Marshmallow Bee,Spirit Petal,Smooth Dice,Robo Pass,
Nectar Shower Vial,Purple Potion,Glitter,Moon Charm,Hard Wax,Magic Bean,Festive Bean,Present,Translator,Tropical Drink,Glue,Enzymes,Oil,
Neonberry,Bitterberry,Royal Jelly,Ticket,Ant Pass,Cloud Vial,Field Dice,Micro-Converter,Stinger,Red Extract,Blue Extract,
Soft Wax,Comforting Vial,Invigorating Vial,Satisfying Vial,Motivating Vial,Refreshing Vial,Broken Drive,White Drive,Red Drive,
Blue Drive,Bloom Shaker,Whirligig,Holiday Token,Snowflake,Plastic Egg,Jelly Beans,Gumdrops,Honeysuckle,Coconut,Pineapple,
Strawberry,Blueberry,Sunflower Seed,Treat]]):gsub("\n", ""):gmatch("[^,]+") do
		i = i + 1
		Q.RANK[n] = i
	end
end
-- two groups: items ticked in "Which items" always go first, then every other item. Lower score = first
function Q.rareScore(name)
	return (Q.RANK[name] or 999) + (Q.has("rareList", name) and 0 or 1000)
end
-- best item on the ground in range (closest if two are equal). others = true also looks at unticked items
function Q.rareTarget(from, others)
	if not F.rareTp then return nil end
	tokens()
	local now = tick()
	local best, bd, bname, bs = nil, math.huge, nil, math.huge
	for _, e in ipairs(Q.tokInfo) do
		local n = e.name
		if n and Q.ITEMS[n] and (tried[tokenKey(e.pos)] or 0) < now then
			local ticked = Q.has("rareList", n)
			if ticked or (others and not Q.has("skipList", n)) then
				local d = (e.pos - from).Magnitude
				local sc = Q.rareScore(n)
				if d < F.rareRange and (sc < bs or (sc == bs and d < bd)) then best, bd, bname, bs = e.pos, d, n, sc end
			end
		end
	end
	return best, bname
end
-- used while flying to one: give up on it only if something higher up shows up
function Q.betterRare(name)
	local hrp = root()
	if not hrp then return false end
	local _, n = Q.rareTarget(hrp.Position, true)
	return n ~= nil and Q.rareScore(n) < Q.rareScore(name)
end
-- true while one is waiting, so walking / flying / converting stop for it
function Q.rareNow()
	if not (F.rareTp and F.autofarm) then return false end
	local hrp = root()
	return hrp ~= nil and Q.rareTarget(hrp.Position) ~= nil
end
-- also drop what we're doing the moment a followed sprout pops, so we don't fly off to a field first
function Q.popped()
	if Q.loot then return false end
	Q.watchSprouts()
	return Q.loot ~= nil
end
local function farmAbort() return stopFarm() or Q.popped() or Q.rareNow() end

local function walkTo(pos, maxTime, fleeing)
	local t0 = tick()
	local last = tick()
	while running and not farmAbort() and tick() - t0 < maxTime do
		local hrp = root()
		if not hrp then return end
		local p = hrp.Position
		dodgeCheck(p)
		-- a monster came close: stop and let the farm loop move you away
		if F.avoid and not fleeing and threatNear(p, F.avoidDist * 0.7) then return end
		local flat = Vector3.new(pos.X - p.X, 0, pos.Z - p.Z)
		if flat.Magnitude < 2 then return true end
		local now = tick()
		local dt = math.min(now - last, 0.1)
		last = now
		if F.legit then
			-- really walk there (hop = a real jump)
			local h = hum()
			if h then
				if hopY() > 0 and tick() - (Q.lastHop or 0) > 0.8 then Q.lastHop = tick() Q.jump(h) end
				Q.walkStep(h, hrp, Vector3.new(pos.X, p.Y, pos.Z), dt)
			end
		else
			local step = math.min(flat.Magnitude, F.fieldSpeed * dt)
			local np = p + flat.Unit * step
			np = Vector3.new(np.X, pos.Y + hopY(), np.Z)
			setPos(hrp, np, pos)
			zeroVel(hrp)
		end
		task.wait()
	end
end

-- hive ------------------------------------------------------------------------------------
local function claimHive()
	if myHive() then state = "You already have a hive" return end
	local hrp = root()
	if not hrp then return end
	local best, bd = nil, math.huge
	for _, h in ipairs(workspace.Honeycombs:GetChildren()) do
		if not ownerName(h) then
			local p = hivePos(h)
			if p then
				local d = (p - hrp.Position).Magnitude
				if d < bd then best, bd = h, d end
			end
		end
	end
	if not best then state = "No free hive in this server" return end
	state = "Claiming " .. best.Name
	travel(hivePos(best), F.travelSpeed)
	for _ = 1, 20 do
		if myHive() then break end
		local t = promptText()
		if t:lower():find("claim") then pressPrompt() end
		task.wait(0.4)
	end
	state = myHive() and ("Claimed " .. best.Name) or "Couldn't claim (press E on a free hive)"
end

local forceConvert = false
local function convert(abort)
	abort = abort or function() return stopFarm() or Q.rareNow() end
	if converting then return end
	local hive = myHive()
	if not hive then
		state = "No hive! Claim one in the Hive tab"
		task.wait(1)
		return
	end
	local hp = hivePos(hive)
	if not hp then state = "Can't find hive spot" task.wait(1) return end
	local gen, abort0 = Q.gen, abort
	abort = function() return abort0() or Q.gen ~= gen end
	state = F.legit and "Walking to hive" or "Flying to hive"
	converting = true
	inFieldNow = false
	if not travel(hp, F.travelSpeed, abort) then converting = false return end
	task.wait(0.4)
	local t0, lastE = tick(), 0
	while running and not abort() and stat("Pollen") > 0 and tick() - t0 < F.convertTimeout do
		local hrp = root()
		if hrp and (hrp.Position - hp).Magnitude > 5 then
			if F.legit then
				local h = hum()
				if h then Q.walkStep(h, hrp, hp, 0.05) end
			else
				setPos(hrp, hp) zeroVel(hrp)
			end
		end
		local t = promptText():lower()
		if not isFocused() then
			state = "Click on Roblox - can't press E while it's not focused"
		else
			if t:find("make honey") and not t:find("stop") and tick() - lastE > 2 then
				pressPrompt()
				lastE = tick()
			elseif t == "" and tick() - lastE > 4 then
				tapKey(0x45) -- prompt not readable: press anyway every 4s
				lastE = tick()
			end
			state = "Converting... " .. fmt(stat("Pollen")) .. " pollen left"
		end
		task.wait(0.25)
	end
	if abort() then converting = false return end -- interrupted: finish converting afterwards
	session.converts = session.converts + 1
	local w0 = tick()
	while running and not abort() and tick() - w0 < F.afterWait do
		state = string.format("Waiting for balloon (%ds)", math.ceil(F.afterWait - (tick() - w0)))
		task.wait(0.25)
	end
	converting = false
end

-- events: vicious / windy bee, sprouts, puffshrooms -----------------------------------------
local function zoneAt(pos)
	if typeof(pos) ~= "Vector3" then return nil end
	for _, z in ipairs(workspace.FlowerZones:GetChildren()) do
		-- Matcha sometimes gives nil Position/Size: skip that zone instead of erroring the farm loop
		local ok, hit = pcall(function()
			local zp, zs = z.Position, z.Size
			return math.abs(pos.X - zp.X) < zs.X / 2 + 8 and math.abs(pos.Z - zp.Z) < zs.Z / 2 + 8 and math.abs(pos.Y - zp.Y) < 40
		end)
		if ok and hit then return z end
	end
end
local EV_ORDER = { vicious = 1, windy = 2, sprout = 3, puff = 4 }
local EV_NAME = { vicious = "Vicious Bee", windy = "Windy Bee", sprout = "Sprout", puff = "Puffshroom" }
local evCache, evT = {}, 0
Q.SPROUTS = { "Sticker", "Supreme", "Legendary", "Festive", "Epic", "Gummy", "Moon", "Rare", "Common", "Debug", "Unknown" } -- best first
Q.SPROUT_RANK = {}
for i, n in ipairs(Q.SPROUTS) do Q.SPROUT_RANK[n] = i end
-- guesses the rarity from the sprout's colour; the pollen number over it settles the big ones
function Q.sproutRarity(s, part)
	local biggest = 0
	pcall(function()
		for _, d in ipairs(s:GetDescendants()) do
			if d:IsA("TextLabel") then
				local n = tonumber((tostring(d.Text):gsub(",", ""):match("%d+")))
				if n and n > biggest then biggest = n end
			end
		end
	end)
	local ok, r, g, b = pcall(function() local c = part.Color return c.R, c.G, c.B end)
	if not ok or not r then return "Unknown", "?" end
	if r > 1 or g > 1 or b > 1 then r, g, b = r / 255, g / 255, b / 255 end
	local rgb = math.floor(r * 255) .. "," .. math.floor(g * 255) .. "," .. math.floor(b * 255)
	if biggest > 100000000 then return "Sticker", rgb end
	local hi, lo = math.max(r, g, b), math.min(r, g, b)
	if hi < 0.2 then return "Debug", rgb end
	if (hi - lo) / hi < 0.18 then return "Rare", rgb end
	local h
	if hi == r then h = ((g - b) / (hi - lo)) % 6 elseif hi == g then h = (b - r) / (hi - lo) + 2 else h = (r - g) / (hi - lo) + 4 end
	h = h * 60
	if h < 20 or h >= 345 then return "Festive", rgb end
	if h < 70 then return "Epic", rgb end
	if h < 160 then return ((hi > 0.9 and (hi - lo) / hi > 0.45) or biggest > 60000) and "Supreme" or "Common", rgb end
	if h < 200 then return "Legendary", rgb end
	if h < 260 then return "Moon", rgb end
	return "Gummy", rgb
end
-- the bigger number goes over the sprout while it's alive, so remember the best guess per sprout
Q.sproutSeen = {}

local function events()
	if tick() - evT < 1 then return evCache end
	evT = tick()
	local list = {}
	pcall(function()
		for _, m in ipairs(workspace.Monsters:GetChildren()) do
			local n = m.Name
			local kind = (n:find("^Vicious Bee") and "vicious") or (n:find("^Windy Bee") and "windy") or nil
			if kind then
				local p = partOf(m)
				if p then list[#list + 1] = { kind = kind, name = n, pos = p.Position } end
			end
		end
	end)
	pcall(function()
		for _, s in ipairs(workspace.Sprouts:GetChildren()) do
			local p = (s.Name ~= "Spotlight") and partOf(s) or nil
			if p then
				local key = math.floor(p.Position.X / 4) .. "," .. math.floor(p.Position.Z / 4)
				local rarity, rgb = Q.sproutRarity(s, p)
				local old = Q.sproutSeen[key]
				-- pollen left counts down, so never downgrade a sprout we've already seen
				if old and Q.SPROUT_RANK[old] < Q.SPROUT_RANK[rarity] then rarity = old end
				Q.sproutSeen[key] = rarity
				list[#list + 1] = { kind = "sprout", name = s.Name, pos = p.Position, rarity = rarity, rgb = rgb, key = key }
			end
		end
	end)
	pcall(function()
		for _, s in ipairs(workspace.Happenings.Puffshrooms:GetChildren()) do
			local p = partOf(s)
			if p then list[#list + 1] = { kind = "puff", name = s.Name, pos = p.Position } end
		end
	end)
	-- drop anything without a real position (Matcha can return nil mid-spawn)
	local good = {}
	for _, e in ipairs(list) do
		if typeof(e.pos) == "Vector3" then
			local z = zoneAt(e.pos)
			e.zone = z and z.Name or nil
			good[#good + 1] = e
		end
	end
	list = good
	table.sort(list, function(a, b)
			if EV_ORDER[a.kind] ~= EV_ORDER[b.kind] then return EV_ORDER[a.kind] < EV_ORDER[b.kind] end
			if a.kind == "sprout" then return Q.SPROUT_RANK[a.rarity] < Q.SPROUT_RANK[b.rarity] end
			return false
		end)
	evCache = list
	return list
end
local function eventSummary()
	local list = events()
	if #list == 0 then return "Nothing happening right now" end
	local parts, seen = {}, {}
	for _, e in ipairs(list) do
		local k = e.kind .. tostring(e.zone)
		if not seen[k] then
			seen[k] = true
			parts[#parts + 1] = EV_NAME[e.kind] .. (e.zone and (" @ " .. e.zone:gsub(" Field", ""):gsub(" Patch", "")) or "")
		end
	end
	return table.concat(parts, ", ")
end

local farmStart = tick()
local arrived = { field = nil, t = 0 }
local function pickZone()
	-- auto quests: go to the top ranked field (before events only if you turned "Events interrupt quests" off)
	if not F.eventsFirst and F.autoQuest and Q.questField then
		local z = workspace.FlowerZones:FindFirstChild(Q.questField)
		if z then return z, nil, "quest" end
	end
	-- if reading events ever fails, just farm the normal field instead of freezing
	local okE, evList = pcall(events)
	for _, e in ipairs(okE and evList or {}) do
		local want = (e.kind == "vicious" and F.huntVicious) or (e.kind == "windy" and F.huntWindy)
			or (e.kind == "sprout" and F.followSprout and Q.has("sproutList", e.rarity)) or (e.kind == "puff" and F.followPuff)
		if want and e.zone then
			local z = workspace.FlowerZones:FindFirstChild(e.zone)
			if z then return z, e.pos, EV_NAME[e.kind] end
		end
	end
	if F.autoQuest and Q.questField then
		local z = workspace.FlowerZones:FindFirstChild(Q.questField)
		if z then return z, nil, "quest" end
	end
	local name = F.field
	if F.rotate then
		local period = math.max(1, F.rotateMins) * 60
		if math.floor((tick() - farmStart) / period) % 2 == 1 then name = F.field2 end
	end
	return workspace.FlowerZones:FindFirstChild(name), nil, nil
end

-- hidden stickers: fly to each one and click it
local function clickPart(part)
	if fireclickdetector then
		local cd = part:FindFirstChildOfClass("ClickDetector") or part:FindFirstChild("ClickDetector")
		if cd and pcall(fireclickdetector, cd) then return true end
	end
	-- Matcha: aim the camera at it, then click it on screen
	local hrp = root()
	pcall(function()
		local cam = workspace.CurrentCamera
		local from = (hrp and hrp.Position or part.Position) + Vector3.new(0, 4, 0)
		cam:lookAt(from, part.Position)
	end)
	task.wait(0.15)
	local v, on = w2s(part.Position)
	if v and on and isFocused() then
		pcall(function() mousemoveabs(math.floor(v.X), math.floor(v.Y)) end)
		task.wait(0.05)
		click()
		return true
	end
	return false
end
local stickerStatus = "Not run yet"
local function collectStickers()
	if toyBusy then return end
	local all, list = {}, {}
	pcall(function() all = workspace.HiddenStickers:GetChildren() end)
	if #all == 0 then stickerStatus = "None in this server" return end
	-- skip the ones already clicked this session
	for _, s in ipairs(all) do
		local ok, pos = pcall(function() return s.Position end)
		if ok and pos and not Q.stickerDone[tokenKey(pos)] then list[#list + 1] = s end
	end
	if #list == 0 then stickerStatus = "All " .. #all .. " done" return end
	while converting and running do task.wait(0.5) end
	toyBusy = true
	local clicked = 0
	for i, s in ipairs(list) do
		if not running then break end
		local ok, pos = pcall(function() return s.Position end)
		if ok and pos then
			stickerStatus = string.format("Sticker %d/%d", i, #list)
			Q.beat = tick()
			if travel(pos + Vector3.new(0, 2, 5), F.travelSpeed, function() return not running end) then
				task.wait(0.3)
				if clickPart(s) then
					clicked = clicked + 1
					Q.stickerDone[tokenKey(pos)] = true
				end
				task.wait(0.6)
			end
		end
	end
	toyBusy = false
	stickerStatus = "Clicked " .. clicked .. "/" .. #list
	toast("Hidden stickers", stickerStatus)
end

-- main farm loop ---------------------------------------------------------------------------
local farmWas = false
-- hover over the Vicious / Windy Bee: out of reach of the spikes, close enough for your bees
function Q.stopHover()
	if Q.hovering then Q.hovering = false setCollide(true) end
end
function Q.bossPos(kind)
	local found
	pcall(function()
		for _, m in ipairs(workspace.Monsters:GetChildren()) do
			if m.Name:find("^" .. kind) then
				local p = partOf(m)
				if p then found = p.Position break end
			end
		end
	end)
	return found
end
-- the Vicious Bee has to be touched on the ground before the fight starts. Returns true once it has:
-- you've been on it for a moment and it either moved or the wait ran out. Never before you touch it.
function Q.fightOn(hrp, zone, boss)
	local now = tick()
	local f = Q.fight
	if not f or now - f.last > 3 then f = {} Q.fight = f end -- new bee, or you died / left
	f.last = now
	if f.on then return true end
	local stand = zone.Position.Y + zone.Size.Y / 2 + 3
	local p = hrp.Position
	if not f.touch and Vector3.new(boss.X - p.X, 0, boss.Z - p.Z).Magnitude < 6 and math.abs(p.Y - stand) < 5 then
		f.touch, f.from = now, boss
	end
	if f.touch and (now - f.touch >= F.riseDelay or (now - f.touch >= 0.5 and (boss - f.from).Magnitude > 5)) then
		f.on, f.lastDip = true, now
		return true
	end
	-- small circle right on top of it, so the game notices you
	Q.stopHover()
	local a = now * 5
	local goal = Vector3.new(boss.X + math.cos(a) * 2, stand, boss.Z + math.sin(a) * 2)
	local dt = math.min(now - (f.moved or now), 0.1)
	f.moved = now
	local to = goal - p
	local step = math.max(F.travelSpeed * dt, 0.5)
	setPos(hrp, to.Magnitude <= step and goal or (p + to.Unit * step))
	zeroVel(hrp)
	return false
end
function Q.hover(hrp, zone, boss, height, every)
	local ground = zone.Position.Y + zone.Size.Y / 2
	local goal = Vector3.new(boss.X, math.max(ground + height, boss.Y + 4), boss.Z)
	if not Q.hovering then Q.hovering = true Q.hoverT = tick() setCollide(false) end
	local now = tick()
	local dt = math.min(now - (Q.hoverT or now), 0.1)
	Q.hoverT = now
	local to = goal - hrp.Position
	local speed = F.travelSpeed
	-- every few seconds drop to the field, or the game thinks it's empty and the Vicious Bee leaves
	local f = every and Q.fight
	if f and f.on then
		if not f.dip and now - f.lastDip >= every then f.dip = { t0 = now } end
		if f.dip then
			-- land a little toward the middle of the field, not right on top of the bee
			local dx, dz = zone.Position.X - boss.X, zone.Position.Z - boss.Z
			local len = math.sqrt(dx * dx + dz * dz)
			if len < 1 then dx, dz, len = 1, 0, 1 end
			local reach = math.min(14, math.max(len, 8))
			local low = Vector3.new(boss.X + dx / len * reach, ground + 3, boss.Z + dz / len * reach)
			to = low - hrp.Position
			goal = low
			speed = math.max(speed, 200)
			if to.Magnitude < 2 then f.dip.at = f.dip.at or now end
			if (f.dip.at and now - f.dip.at >= 0.4) or now - f.dip.t0 > 2 then f.dip, f.lastDip = nil, now end
		end
	end
	local step = math.max(speed * dt, 0.5)
	setPos(hrp, to.Magnitude <= step and goal or (hrp.Position + to.Unit * step))
	zeroVel(hrp)
end

-- after a chosen sprout pops, pick up its drops: your priority list first, in order
function Q.watchSprouts()
	local alive = {}
	local ok, list = pcall(events)
	if not ok then return end
	for _, e in ipairs(list) do
		if e.kind == "sprout" then
			alive[e.key] = true
			if F.followSprout and Q.has("sproutList", e.rarity) then
				Q.tracked = Q.tracked or {}
				Q.tracked[e.key] = { pos = e.pos, rarity = e.rarity }
			end
		end
	end
	for key, t in pairs(Q.tracked or {}) do
		if not alive[key] then
			Q.tracked[key] = nil
			Q.sproutSeen[key] = nil
			if F.followSprout then
				-- only once per spot: a flickering sprout must not restart the timer
				local d = Q.lootAt and (t.pos - Q.lootAt).Magnitude
				if not Q.loot and not (d and d < 40 and tick() - Q.lootStart < 90) then
					Q.lootAt, Q.lootStart = t.pos, tick()
					Q.loot = { pos = t.pos, stop = tick() + F.sproutLootSecs, last = tick() }
					toast(t.rarity .. " sprout popped", "Collecting the drops", 4)
				end
			end
		end
	end
end
function Q.lootTarget(from)
	tokens()
	local now = tick()
	local function nearest(name)
		local best, bd, bname = nil, math.huge, nil
		for _, e in ipairs(Q.tokInfo) do
			local flat = Vector3.new(e.pos.X - Q.loot.pos.X, 0, e.pos.Z - Q.loot.pos.Z).Magnitude
			if flat < 110 and (tried[tokenKey(e.pos)] or 0) < now and (not name or e.name == name)
				and not (e.name and Q.has("skipList", e.name)) then
				local d = (e.pos - from).Magnitude
				if d < bd then best, bd, bname = e.pos, d, e.name or "no name" end
			end
		end
		return best, bname
	end
	for name in (F.sproutDrops or ""):gmatch("[^,]+") do
		local pos, n = nearest(name)
		if pos then return pos, n end
	end
	-- then: items by the hidden ranking, then tokens the hub can't name (moon charms may be one), then the rest
	local best, bd, bname, bs = nil, math.huge, nil, math.huge
	for _, e in ipairs(Q.tokInfo) do
		local flat = Vector3.new(e.pos.X - Q.loot.pos.X, 0, e.pos.Z - Q.loot.pos.Z).Magnitude
		if flat < 110 and (tried[tokenKey(e.pos)] or 0) < now and not (e.name and Q.has("skipList", e.name)) then
			local sc = 3000
			if e.name and Q.ITEMS[e.name] then sc = Q.RANK[e.name] or 999
			elseif not e.name or e.name:find("^Unknown") then sc = 2000 end
			local d = (e.pos - from).Magnitude
			if sc < bs or (sc == bs and d < bd) then best, bd, bname, bs = e.pos, d, e.name or "no name", sc end
		end
	end
	return best, bname
end

local function farmTick()
	if not F.autofarm or toyBusy then
		Q.stopHover()
		Q.loot = nil
		inFieldNow = false
		if not F.autofarm then farmWas = false end
		if not toyBusy and not converting then state = "Idle" end
		task.wait(0.2)
		return
	end
	-- autofarm just turned on: start the stop/rotate timers now
	if not farmWas then farmWas = true farmStart = tick() end
	if forceConvert then
		forceConvert = false
		convert()
		return
	end
	local hrp = root()
	if not hrp then state = "Waiting for character" inFieldNow = false task.wait(0.5) return end

	-- stop timer
	if F.stopAfter > 0 and tick() - farmStart > F.stopAfter * 60 then
		if F.convertOnStop and stat("Pollen") > 0 then convert() end
		F.autofarm = false
		inFieldNow = false
		state = "Stopped (timer)"
		toast("Autofarm stopped", "Ran for " .. F.stopAfter .. " minutes")
		return
	end

	Q.watchSprouts()
	do
		local pos, name = Q.rareTarget(hrp.Position)
		if pos then
			Q.stopHover()
			state = "Getting " .. name
			inFieldNow = false
			if grabToken(pos, function() return stopFarm() or Q.betterRare(name) end, F.rareSpeed) then Q.got(name) end
			return
		end
	end
	if Q.loot then
		local pos, name = Q.lootTarget(hrp.Position)
		if tick() >= Q.loot.stop or (not pos and tick() - Q.loot.last >= 5) then
			Q.loot = nil
		else
			inFieldNow = false
			Q.stopHover()
			if pos then
				Q.loot.last = tick()
				state = "Sprout drop: " .. name
				grabToken(pos, function() return farmAbort() or not Q.loot or tick() >= Q.loot.stop end, F.rareSpeed)
			else
				state = "Waiting for sprout drops"
				task.wait(0.2)
			end
			return
		end
	end

	local zone, focus, why = pickZone()
	if not zone then state = "Field not found: " .. tostring(F.field) task.wait(1) return end
	local pollen, cap = stat("Pollen"), stat("Capacity")
	if F.autoconvert and cap > 0 and pollen >= cap * F.convertAt / 100 then
		if myHive() then
			convert()
			return
		end
		-- no hive in this server (trade hub): keep farming, the bag just stays full
	end
	-- fighting a Vicious / Windy Bee: stay above it until it's gone
	local boss = F.hoverBoss and (why == "Vicious Bee" or why == "Windy Bee") and Q.bossPos(why)
	if boss and (Q.hovering or Vector3.new(boss.X - hrp.Position.X, 0, boss.Z - hrp.Position.Z).Magnitude < 70) then
		if why == "Vicious Bee" and not Q.fightOn(hrp, zone, boss) then
			inFieldNow = true
			state = "Starting the Vicious Bee fight"
			task.wait()
			return
		end
		Q.hover(hrp, zone, boss, why == "Vicious Bee" and F.viciousHeight or F.hoverHeight, why == "Vicious Bee" and F.fieldTouch or nil)
		inFieldNow = true
		state = "Hovering over " .. why
		return
	end
	Q.stopHover()
	-- then every other item on the ground, by the built-in ranking
	do
		local pos, name = Q.rareTarget(hrp.Position, true)
		if pos then
			state = "Getting " .. name
			inFieldNow = false
			grabToken(pos, function() return stopFarm() or Q.betterRare(name) end, F.rareSpeed)
			return
		end
	end
	-- priority tokens near the field
	do
		local pos, name = Q.pickedNear(hrp.Position, zone)
		if pos then
			state = "Getting " .. name
			inFieldNow = false
			if grabToken(pos, stopFarm, F.rareSpeed) then Q.got(name) end
			return
		end
	end
	-- royal jelly anywhere nearby: go get it, then come back
	if F.royalJelly then
		local rj = nearestOf(royalJellies(), hrp.Position, (F.tokenRange * 2.5))
		if rj and not (F.avoid and threatNear(rj, F.avoidDist * 0.6)) then
			state = "Grabbing royal jelly"
			inFieldNow = false
			if grabToken(rj, stopFarm) then
				session.rj = (session.rj or 0) + 1
				toast("Royal jelly", "Picked one up")
			end
			return
		end
	end
	local zp, zs = zone.Position, zone.Size
	local p = hrp.Position
	local inField = math.abs(p.X - zp.X) < zs.X / 2 + 2 and math.abs(p.Z - zp.Z) < zs.Z / 2 + 2 and math.abs(p.Y - zp.Y) < 25
	if not inField then
		inFieldNow = false
		state = (F.legit and "Walking to " or "Flying to ") .. zone.Name .. (why and (" (" .. why .. ")") or "")
		if travel(Vector3.new(zp.X, zp.Y + 4, zp.Z), F.travelSpeed, farmAbort) then
			Q.reachFails = 0
		elseif not farmAbort() then
			-- pulled back / died on the way: wait a bit longer each time instead of retrying nonstop
			Q.reachFails = (Q.reachFails or 0) + 1
			if Q.reachFails >= 3 then
				state = "Can't reach " .. zone.Name .. " - pick another field?"
				if Q.reachFails == 3 then toast("Can't reach " .. zone.Name, "The game keeps pulling you back") end
			end
			task.wait(math.min(2 * Q.reachFails, 15))
		end
		return
	end
	-- just arrived: use the sprinkler slot (once per field, at most every 2 min)
	if not inFieldNow and F.arriveSlot ~= "None" and (arrived.field ~= zone.Name or tick() - arrived.t > 120) then
		arrived.field, arrived.t = zone.Name, tick()
		local n = tonumber(F.arriveSlot)
		if n then task.wait(0.3) tapKey(0x30 + n) end
	end
	inFieldNow = true

	-- keep away from monsters
	if F.avoid then
		local th = threatNear(p, F.avoidDist)
		if th then
			local away = Vector3.new(p.X - th.pos.X, 0, p.Z - th.pos.Z)
			if away.Magnitude < 0.1 then away = Vector3.new(1, 0, 0) end
			local pt = p + away.Unit * F.avoidDist
			local function clampF(v)
				return Vector3.new(math.clamp(v.X, zp.X - zs.X / 2 + 3, zp.X + zs.X / 2 - 3), zp.Y + 4, math.clamp(v.Z, zp.Z - zs.Z / 2 + 3, zp.Z + zs.Z / 2 - 3))
			end
			pt = clampF(pt)
			-- cornered: cross to the other side of the field
			if (Vector3.new(pt.X, th.pos.Y, pt.Z) - th.pos).Magnitude < F.avoidDist * 0.6 then
				pt = clampF(zp + (zp - th.pos) * 0.8)
			end
			state = "Avoiding " .. th.name
			walkTo(pt, 1.5, true)
			return
		end
	end

	-- dodge red disks, catch green ones (falling coconuts / stars), catch petals
	if F.catchFalling or F.catchPetals or F.dodgeDisks then
		local spot, label = Q.fieldCatch(zone, p)
		if spot then
			state = label
			walkTo(Vector3.new(spot.X, zp.Y + 4, spot.Z), 0.6, label == "Dodging falling hit")
			task.wait()
			return
		end
	end

	local target = bestToken(zone, p)
	if target then
		state = "Grabbing token" .. (why and (" - " .. why) or "")
		tried[tokenKey(target)] = tick() + 3
		local got = walkTo(Vector3.new(target.X, zp.Y + 4, target.Z), 2.5)
		if got then session.tokens = session.tokens + 1 end
	elseif focus then
		-- circle around the thing we're hunting so your bees attack it, keep moving to dodge
		state = "Hunting: " .. why
		local a = math.random() * math.pi * 2
		local r = 12 + math.random() * 8
		local pt = Vector3.new(focus.X + math.cos(a) * r, zp.Y + 4, focus.Z + math.sin(a) * r)
		pt = Vector3.new(math.clamp(pt.X, zp.X - zs.X / 2, zp.X + zs.X / 2), pt.Y, math.clamp(pt.Z, zp.Z - zs.Z / 2, zp.Z + zs.Z / 2))
		walkTo(pt, 2)
	else
		state = "Farming " .. zone.Name
		walkTo(nextPoint(zone), 3)
	end
end

-- click one of the game's own buttons (works in Matcha: mouse move + click)
function Q.clickGui(obj)
	if not obj or not isFocused() then return false end
	return pcall(function()
		local p, size = obj.AbsolutePosition, obj.AbsoluteSize
		Q.realClick(p.X + size.X / 2, p.Y + size.Y / 2)
	end)
end

-- auto mob kills ---------------------------------------------------------------------------
-- workspace.MonsterSpawners.<name>: MonsterType, Territory (field / area part), Cooldown,
-- and a TimerLabel that only shows while the spawner is on cooldown
Q.mobStatus = "Off"
Q.mobCd = {}
Q.kills = 0
function Q.wantMob(t)
	return (F.autoMobs and Q.has("mobList", t)) or (F.autoQuest and Q.questMob == t) or false
end
function Q.spawnerReady(s)
	if (Q.mobCd[s] or 0) > tick() then return false end
	local busy = false
	pcall(function()
		for _, d in ipairs(s:GetDescendants()) do
			if d.Name == "TimerLabel" and d.Visible then
				local g = d.Parent
				if not (g and g.ClassName == "BillboardGui" and g.Enabled == false) then busy = true end
			end
		end
	end)
	return not busy
end
function Q.spawnerPos(s)
	local ok, p = pcall(function() return s.Position end)
	if ok and p then return p end
	local pp = partOf(s)
	return pp and pp.Position
end
function Q.findMob(t, near, range)
	local best, bd = nil, range
	pcall(function()
		for _, m in ipairs(workspace.Monsters:GetChildren()) do
			if m.Name:sub(1, #t) == t then
				local p = partOf(m)
				if p then
					local d = (p.Position - near).Magnitude
					if d < bd then best, bd = m, d end
				end
			end
		end
	end)
	return best
end
function Q.readySpawners()
	local list = {}
	pcall(function()
		for _, s in ipairs(workspace.MonsterSpawners:GetChildren()) do
			local ok, t = pcall(function() return s.MonsterType.Value end)
			if ok and t and Q.wantMob(t) and Q.spawnerReady(s) then list[#list + 1] = s end
		end
	end)
	return list
end
function Q.fightSpawner(s)
	local t = s.MonsterType.Value
	local sp = Q.spawnerPos(s)
	local goal = sp
	pcall(function()
		local tp = partOf(s.Territory.Value)
		if tp then goal = tp.Position end
	end)
	if not goal then Q.mobCd[s] = tick() + 300 return false end
	local gen = Q.gen
	local function abort() return not running or not (F.autoMobs or F.autoQuest) or Q.gen ~= gen end
	Q.beat = tick()
	Q.mobStatus = "Going to " .. t
	state = "Mob kill: " .. t
	if not travel(goal + Vector3.new(0, 4, 0), F.travelSpeed, abort) then Q.mobCd[s] = tick() + 30 return false end
	-- it spawns once you're in its area
	local mob
	local w0 = tick()
	while running and tick() - w0 < 8 do
		mob = Q.findMob(t, sp or goal, 220)
		if mob then break end
		task.wait(0.3)
	end
	if not mob then
		-- didn't spawn = it was still on cooldown: leave it for a full cooldown (stops bouncing between spawns)
		local cd0 = 300
		pcall(function() cd0 = s.Cooldown.Value end)
		Q.mobCd[s] = tick() + cd0
		Q.mobStatus = t .. " not ready yet"
		return false
	end
	-- circle it so your bees attack, with little hops to dodge hits
	Q.beat = tick()
	Q.mobStatus = "Fighting " .. mob.Name
	state = "Fighting " .. mob.Name
	local startChar = LP.Character
	local a, last, t0 = math.random() * 6.28, tick(), tick()
	local killed, lastPos = false, nil
	while running and not abort() and tick() - t0 < 75 do
		if LP.Character ~= startChar then break end
		local h = hum()
		if not h or h.Health <= 0 then break end
		local mp = mob.Parent and partOf(mob)
		if not mp then killed = true break end
		-- dead but not removed yet
		local mh = mob:FindFirstChildOfClass("Humanoid")
		if mh and mh.Health <= 0 then killed = true break end
		local hrp = root()
		if not hrp then break end
		local now = tick()
		local dt = math.min(now - last, 0.1)
		last = now
		a = a + dt * (F.fieldSpeed / F.mobRadius)
		local m = mp.Position
		lastPos = m
		local hop = ((now - t0) % 1.6 < 0.4) and 5 or 0
		local goalP = Vector3.new(m.X + math.cos(a) * F.mobRadius, m.Y + 2 + hop, m.Z + math.sin(a) * F.mobRadius)
		if F.legit then
			-- walk circles around it, jump on the hop beat
			local h = hum()
			if h then
				Q.walkStep(h, hrp, Vector3.new(goalP.X, hrp.Position.Y, goalP.Z), dt)
				if hop > 0 and tick() - (Q.lastHop or 0) > 1.2 then Q.lastHop = tick() Q.jump(h) end
			end
		else
			local d = goalP - hrp.Position
			if d.Magnitude > 0.05 then
				setPos(hrp, hrp.Position + d.Unit * math.min(d.Magnitude, F.fieldSpeed * 2 * dt), m)
			end
			zeroVel(hrp)
		end
		task.wait()
	end
	local cd = 300
	pcall(function() cd = s.Cooldown.Value end)
	Q.mobCd[s] = tick() + (killed and (cd + 5) or math.max(cd, 120))
	if killed then
		Q.kills = Q.kills + 1
		Q.mobStatus = "Killed " .. t
		toast("Killed " .. t, "Grabbing the loot")
		-- loot drops as tokens around where it died
		local l0 = tick()
		while running and lastPos and tick() - l0 < 6 do
			local hrp = root()
			local tk = hrp and nearestOf(tokens(), lastPos, 45)
			if not tk then break end
			grabToken(tk, abort)
		end
	else
		Q.mobStatus = "Gave up on " .. t
	end
	return killed
end
function Q.mobTick()
	if not (F.autoMobs or (F.autoQuest and Q.questMob)) then
		Q.mobStatus = "Off"
		return
	end
	if toyBusy or converting or F.fly then return end
	local h = hum()
	local hrp = root()
	if not h or h.Health <= 0 or not hrp then return end
	local list = Q.readySpawners()
	if #list == 0 then Q.mobStatus = "Waiting for spawns" return end
	table.sort(list, function(x, y)
		local px, py = Q.spawnerPos(x), Q.spawnerPos(y)
		if not px or not py then return px ~= nil end
		return (px - hrp.Position).Magnitude < (py - hrp.Position).Magnitude
	end)
	toyBusy = true
	local ok, e = pcall(Q.fightSpawner, list[1])
	if not ok then Q.mobStatus = "Error: " .. tostring(e) Q.mobCd[list[1]] = tick() + 60 end
	toyBusy = false
	setCollide(true)
end

-- auto quests ------------------------------------------------------------------------------
-- reads the game's own Quests menu (opens it for a second), then farms the field / kills the
-- mobs the first unfinished task asks for, and talks to NPCs to hand in and pick up quests
Q.questStatus = "Off"
Q.questTasks = {}
Q.questReady = {}
Q.npcCd = {}
Q.lastScan, Q.lastRound = 0, 0
Q.COLOR_FIELD = { blue = "Blue Flower Field", red = "Mushroom Field", white = "Sunflower Field" }
Q.MOB_WORDS = { { "ladybug", "Ladybug" }, { "rhino", "Rhino Beetle" }, { "spider", "Spider" }, { "mantis", "Mantis" }, { "scorpion", "Scorpion" }, { "werewolf", "Werewolf" } }
-- move the mouse off game buttons afterwards so auto swing clicks the world again
function Q.restMouse()
	if not isFocused() then return end
	pcall(function()
		local vw, vh = Q.screen()
		for _, at in ipairs({ { 0.5, 0.45 }, { 0.65, 0.45 }, { 0.38, 0.45 }, { 0.5, 0.25 }, { 0.85, 0.45 }, { 0.25, 0.45 }, { 0.5, 0.13 } }) do
			local x, y = vw * at[1], vh * at[2]
			-- skip spots covered by the hub menu
			if not (Win.visible and inRect(x, y, { Win.x - 6, Win.y - 6, Win.w + 12, Win.h + 12 })) then
				Q.swingUntil = tick() + 0.5
				Q.aim(x, y)
				return
			end
		end
	end)
end

-- a stray swing can click a bee and open its stats card: find it and press its red X
Q.bee = { wait = 1, tries = 0, pause = 0 }
function Q.guiText(o)
	local ok, t = pcall(function()
		if o.ClassName == "TextLabel" or o.ClassName == "TextButton" then return o.Text end
	end)
	if not ok or type(t) ~= "string" then return nil end
	return (t:gsub("<[^<>]*>", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end
function Q.shown(o) -- it and everything it sits in is visible, and it's on the screen
	local ok, yes = pcall(function()
		local g = o
		while g and g.ClassName ~= "PlayerGui" do
			if g.ClassName == "ScreenGui" then return g.Enabled ~= false end
			if g.Visible == false then return false end
			g = g.Parent
		end
		return g ~= nil
	end)
	if not ok or not yes then return false end
	local okp, p = pcall(function() return o.AbsolutePosition end)
	if not okp or not p then return false end
	local vw, vh = Q.screen()
	return p.X > -5 and p.Y > -60 and p.X < vw and p.Y < vh
end
-- returns the card's "Gathers:" line and its X
function Q.findBeeCard()
	local gui = LP:FindFirstChild("PlayerGui")
	if not gui then return nil end
	for _, d in ipairs(gui:GetDescendants()) do
		if Q.guiText(d) == "Gathers:" and Q.shown(d) then
			local up = d.Parent
			for _ = 1, 5 do
				if not up or up.ClassName == "ScreenGui" or up.ClassName == "PlayerGui" then break end
				for _, c in ipairs(up:GetDescendants()) do
					if Q.guiText(c) == "X" and Q.shown(c) then return d, c end
				end
				up = up.Parent
			end
		end
	end
	return nil
end
function Q.beeTick()
	local b = Q.bee
	b.wait = 1
	-- only while the hub is the one clicking, so you can still open a bee yourself
	if not F.closeBeeCard or not (F.autofarm or toyBusy) or Q.uiBusy or tick() < b.pause or not isFocused() then return end
	local label, x = b.label, b.x
	if not (label and x and Q.shown(label) and Q.shown(x)) then
		local t0 = tick()
		label, x = Q.findBeeCard()
		b.label, b.x = label, x
		b.wait = math.max(1, (tick() - t0) * 10) -- slow executor = look less often
		if not x then b.tries = 0 return end
	end
	if Q.uiBusy then return end
	Q.uiBusy = true
	pcall(Q.clickGui, x)
	task.wait(0.2)
	pcall(Q.restMouse)
	Q.uiBusy = false
	b.wait = 0.3
	if Q.shown(label) then
		b.tries = b.tries + 1
		if b.tries >= 3 then
			b.tries, b.pause = 0, tick() + 20
			toast("Can't close the bee card", "Click its X yourself", 6)
		end
	else
		b.tries = 0
	end
end

function Q.readQuests()
	local sg = LP.PlayerGui.ScreenGui
	local qf = sg.Menus.Children.Quests
	local tab = sg.Menus.ChildTabs:FindFirstChild("Quests Tab")
	local function isOpen()
		local ok, x = pcall(function() return qf.AbsolutePosition.X end)
		return ok and x >= 0 -- closed menus slide off the left of the screen
	end
	-- the game only refreshes the list when the menu is opened, so close it first if it's already open
	if not tab or not isFocused() then return nil end
	local wasOpen = isOpen()
	local function setOpen(want)
		for _ = 1, 3 do
			if isOpen() == want then return true end
			Q.clickGui(tab)
			for _ = 1, 10 do
				task.wait(0.15)
				if isOpen() == want then return true end
			end
		end
		return false
	end
	Q.uiBusy = true
	task.wait(0.15)
	if wasOpen and not setOpen(false) then Q.restMouse() Q.uiBusy = false return nil end -- never hand back a stale list
	task.wait(0.2)
	if not setOpen(true) then Q.restMouse() Q.uiBusy = false return nil end
	task.wait(0.8) -- let it fill in
	local list = {}
	if isOpen() then
		for _, d in ipairs(qf:GetDescendants()) do
			if d.Name == "Description" and d.Parent and d.Parent.Name == "TaskBar" then
				local title = ""
				pcall(function() title = d.Parent.Parent.TitleBarBG.TitleBar.Text end)
				list[#list + 1] = { text = d.Text, quest = title }
			end
		end
	else
		list = nil
	end
	if not wasOpen then -- put it back how you had it
		task.wait(0.2)
		setOpen(false)
	end
	Q.restMouse()
	Q.uiBusy = false
	return list
end
-- flower colour mix { white, red, blue } and bees needed to get in, per field
Q.FIELD_DATA = {
	["Sunflower Field"] = { 0.70, 0.15, 0.15, 0 }, ["Dandelion Field"] = { 0.85, 0.05, 0.10, 0 },
	["Mushroom Field"] = { 0.30, 0.70, 0, 0 }, ["Blue Flower Field"] = { 0.30, 0, 0.70, 0 },
	["Clover Field"] = { 0.33, 0.33, 0.33, 0 }, ["Spider Field"] = { 1, 0, 0, 5 },
	["Bamboo Field"] = { 0.25, 0, 0.75, 5 }, ["Strawberry Field"] = { 0.25, 0.75, 0, 5 },
	["Pineapple Patch"] = { 0.90, 0.05, 0.05, 10 }, ["Stump Field"] = { 0.18, 0.07, 0.75, 10 },
	["Cactus Field"] = { 0.07, 0.465, 0.465, 15 }, ["Pumpkin Patch"] = { 0.60, 0.20, 0.20, 15 },
	["Pine Tree Forest"] = { 0.15, 0, 0.85, 15 }, ["Rose Field"] = { 0.15, 0.85, 0, 15 },
	["Mountain Top Field"] = { 0, 0.50, 0.50, 25 }, ["Coconut Field"] = { 0.88, 0.08, 0.04, 35 },
	["Pepper Patch"] = { 0.15, 0.85, 0, 35 },
}
Q.COLOR_INDEX = { white = 1, red = 2, blue = 3 }
Q.questRank = {}

-- scores every field you can enter by how many unfinished tasks it moves forward at once
function Q.rankFields(tasks)
	local exists = {}
	for _, f in ipairs(fieldNames()) do exists[f] = true end
	local wanted, specific = {}, false
	for _, tk in ipairs(tasks) do
		local t = tostring(tk.text):lower()
		if t:find("pollen", 1, true) and not t:find("complete!", 1, true) and not t:find("goo", 1, true) then
			local w = {}
			for f in pairs(Q.FIELD_DATA) do
				if t:find(f:lower(), 1, true) then w.field = f break end
			end
			for c, i in pairs(Q.COLOR_INDEX) do
				if t:find(c .. " pollen", 1, true) then w.color = i break end
			end
			if w.field or w.color then specific = true end
			wanted[#wanted + 1] = w
		end
	end
	local rank = {}
	if not specific then return rank end -- only "any pollen" tasks: your normal field is fine
	for f, d in pairs(Q.FIELD_DATA) do
		if exists[f] and d[4] <= F.questBees then
			local count, weight = 0, 0
			for _, w in ipairs(wanted) do
				local v = 1
				if w.field and w.field ~= f then v = 0
				elseif w.color then v = d[w.color] end
				weight = weight + v
				if v >= 0.2 then count = count + 1 end -- a tiny share of a colour doesn't count
			end
			if weight > 0 then rank[#rank + 1] = { name = f, count = count, weight = weight, bees = d[4] } end
		end
	end
	table.sort(rank, function(a, b)
		if a.count ~= b.count then return a.count > b.count end
		if math.abs(a.weight - b.weight) > 0.001 then return a.weight > b.weight end
		-- tie: stay where we are, otherwise the easier field
		if (a.name == Q.questField) ~= (b.name == Q.questField) then return a.name == Q.questField end
		if a.bees ~= b.bees then return a.bees < b.bees end
		return a.name < b.name
	end)
	return rank
end

-- pollen quests only: "defeat" tasks are ignored (second value stays nil so no mob is ever hunted for a quest)
function Q.planQuests(list)
	local ready = {}
	for _, tk in ipairs(list) do
		local npc = tostring(tk.text):match("Talk to ([^%.\n]+)%.")
		if npc then ready[npc] = true end
	end
	Q.questRank = Q.rankFields(list)
	local best = Q.questRank[1]
	return best and best.name or nil, nil, ready
end
-- NPC dialog. The game's blue box always sits bottom-middle, and "Talk to ..." comes back when it closes,
-- so neither step depends on reading the dialog's own GUI.
-- x, y are in Mouse.X / Mouse.Y coordinates: move, look where the mouse really is, correct.
function Q.aim(x, y)
	local inset = 58
	pcall(function() inset = game:GetService("GuiService"):GetGuiInset().Y end)
	local okm, cmx, cmy = pcall(function() return Mouse.X, Mouse.Y end)
	if okm and cmx and math.abs(x - cmx) <= 4 and math.abs(y - cmy) <= 4 then
		if mousemoverel then mousemoverel(1, 0) mousemoverel(-1, 0) end
		return true
	end
	local ax, ay = x, y + inset
	mousemoveabs(math.floor(ax), math.floor(ay))
	for _ = 1, 12 do
		task.wait(0.05)
		local ok, mx, my = pcall(function() return Mouse.X, Mouse.Y end)
		if not ok or not mx then return false end
		local dx, dy = x - mx, y - my
		if math.abs(dx) <= 4 and math.abs(dy) <= 4 then
			if mousemoverel then mousemoverel(1, 0) mousemoverel(-1, 0) end -- so the game registers the hover
			return true
		end
		if mousemoverel then -- works even when absolute moves don't
			mousemoverel(math.floor(math.clamp(dx * 0.7, -600, 600)), math.floor(math.clamp(dy * 0.7, -600, 600)))
		else
			ax, ay = ax + dx, ay + dy
			mousemoveabs(math.floor(ax), math.floor(ay))
		end
	end
	return false
end
function Q.realClick(x, y)
	Q.swingUntil = tick() + 1.5 -- so the hub menu doesn't treat this as your click
	Q.aim(x, y)
	task.wait(0.03)
	if mouse1press and mouse1release then
		mouse1press()
		task.wait(0.03)
		mouse1release()
	else
		mouse1click()
	end
	Q.swingUntil = tick() + 0.4
end
-- where to click: your saved spot, else where the blue box sits
function Q.dlgPoint()
	if F.dlgSpotX > 0 then return F.dlgSpotX, F.dlgSpotY end
	local vw, vh = Q.screen()
	return vw * 0.5, vh * 0.78
end
function Q.saveDlgSpot()
	local ok, mx, my = pcall(function() return Mouse.X, Mouse.Y end)
	if not ok or not mx then return end
	if Win.visible and inRect(mx, my, { Win.x, Win.y, Win.w, Win.h }) then
		toast("Not saved", "Your mouse is on the hub menu, not the blue box", 5)
		return
	end
	F.dlgSpotX, F.dlgSpotY = mx, my
	saveConfig()
	toast("Dialog spot saved", math.floor(mx) .. ", " .. math.floor(my), 4)
end
function Q.testDlgSpot()
	toast("Test click in 2 seconds", "Watch where the mouse goes")
	task.wait(2)
	if isFocused() then pcall(Q.realClick, Q.dlgPoint()) end
end

-- the words currently on the dialog ("" if this executor can't read them)
function Q.dlgText()
	local parts = {}
	pcall(function()
		for _, d in ipairs(LP.PlayerGui.ScreenGui.NPC:GetDescendants()) do
			if d:IsA("TextLabel") then parts[#parts + 1] = tostring(d.Text) end
		end
	end)
	return table.concat(parts, "|")
end

function Q.talkTo(name)
	local m = workspace.NPCs:FindFirstChild(name)
	local p = partOf(m)
	if not p then return false end
	Q.beat = tick()
	Q.questStatus = "Talking to " .. name
	state = "Quest: talking to " .. name
	local function abort() return not running or not F.autoQuest end
	if not travel(p.Position + Vector3.new(0, 3, 0), F.travelSpeed, abort) then return false end
	task.wait(0.6)
	-- open the conversation (a second E does nothing if it's already open)
	if promptText() ~= "" then pressPrompt() else tapKey(0x45) end
	task.wait(1)
	tapKey(0x45)
	task.wait(0.8)
	-- keep clicking the box. Done when the words stop changing for 6 clicks;
	-- if the words never change (unreadable), do the full number of clicks
	Q.uiBusy = true
	local gen, done = Q.gen, false
	local last, changed, same = Q.dlgText(), false, 0
	local n = 0
	while n < F.dlgClicks do
		if not running or not F.autoQuest or Q.gen ~= gen then break end
		Q.beat = tick()
		if not isFocused() then
			Q.questStatus = "Click on Roblox to continue the dialog"
			task.wait(1)
		else
			n = n + 1
			Q.questStatus = "Clicking dialog (" .. n .. ")"
			local ok, err = pcall(Q.realClick, Q.dlgPoint())
			if not ok then
				toast("Dialog click failed", tostring(err):sub(-60), 10)
				break
			end
			task.wait(F.dlgDelay)
			local now = Q.dlgText()
			if now ~= last then
				last, changed, same = now, true, 0
			else
				same = same + 1
				if changed and same >= 10 then done = true break end
			end
		end
	end
	if n >= F.dlgClicks then done = true end
	Q.restMouse()
	Q.uiBusy = false
	return done
end
function Q.questTick()
	if not F.autoQuest then
		Q.questField, Q.questMob = nil, nil
		Q.questStatus = "Off"
		return
	end
	if toyBusy or converting or F.fly then return end
	if tick() - Q.lastScan > F.questRefresh then
		Q.lastScan = tick()
		local list = Q.readQuests()
		if list then
			Q.questTasks = list
			local field, mob, ready = Q.planQuests(list)
			if field and field ~= Q.questField then toast("Quest field", "Now farming " .. field, 4) end
			Q.questField, Q.questMob, Q.questReady = field, mob, ready
			if #list == 0 then Q.lastRound = 0 end
			if #list == 0 then Q.questStatus = "No quests yet - visiting NPCs"
			elseif field or mob then Q.questStatus = "Doing: " .. (field or "") .. ((field and mob) and " + " or "") .. (mob or "")
			else Q.questStatus = "Nothing farmable - normal field" end
		elseif not isFocused() then
			Q.questStatus = "Click on Roblox (can't read quests unfocused)"
		end
	end
	-- hand in finished quests now; visit the picked NPCs every few minutes for new ones
	local visit, seen = {}, {}
	local now = tick()
	for n in pairs(Q.questReady) do
		if workspace.NPCs:FindFirstChild(n) and (Q.npcCd[n] or 0) < now then visit[#visit + 1] = n seen[n] = true end
	end
	local round = now - Q.lastRound > F.questMins * 60
	if round then
		Q.lastRound = now
		for n in (F.questNpcs or ""):gmatch("[^,]+") do
			if not seen[n] and (Q.npcCd[n] or 0) < now then visit[#visit + 1] = n end
		end
	end
	if #visit == 0 then return end
	toyBusy = true
	for _, n in ipairs(visit) do
		if not running or not F.autoQuest then break end
		Q.npcCd[n] = tick() + 90
		local ok = pcall(Q.talkTo, n)
		Q.uiBusy = false
		-- that was a hand-in: talk to them a second time to pick up the next quest
		if ok and seen[n] and running and F.autoQuest then
			task.wait(1.5)
			pcall(Q.talkTo, n)
			Q.uiBusy = false
		end
		task.wait(0.4)
	end
	toyBusy = false
	setCollide(true)
	Q.questReady = {}
	Q.lastScan = 0 -- re-read the list right away
end
-- reset everything that can leave the farm paused, and lift you out of whatever you're stuck in
function Q.unstuck(why)
	Q.gen = Q.gen + 1
	toyBusy = false
	converting = false
	forceConvert = false
	Q.uiBusy = false
	Q.reachFails = 0
	Q.questReady = {}
	pcall(setCollide, true)
	local hrp = root()
	if hrp and F.legit then
		Q.stopWalk()
		local h = hum()
		if h then Q.jump(h) end
	elseif hrp then
		setPos(hrp, hrp.Position + Vector3.new(0, 6, 0))
		zeroVel(hrp)
	end
	state = "Unstuck" .. (why and (" (" .. why .. ")") or "")
	toast("Got unstuck", why or "Reset the hub")
end
function Q.undoneStickers()
	local c = 0
	pcall(function()
		for _, s in ipairs(workspace.HiddenStickers:GetChildren()) do
			if not Q.stickerDone[tokenKey(s.Position)] then c = c + 1 end
		end
	end)
	return c
end

-- toys -------------------------------------------------------------------------------------
local function toyCooldown(t)
	local ok, v = pcall(function() return t.Cooldown.Value end)
	return (ok and tonumber(v)) or 3600
end
local function useToy(name)
	local t = workspace.Toys:FindFirstChild(name)
	if not t then return false end
	local pl = partOf(t)
	if not pl then return false end
	Q.beat = tick()
	toyStatus = "Going to " .. name
	if not travel(pl.Position + Vector3.new(0, 3.5, 0), F.travelSpeed, function() return not running end) then return false end
	task.wait(0.7)
	local pressed = false
	for _ = 1, 3 do
		local txt = promptText()
		if txt ~= "" then
			pressPrompt()
			pressed = true
			break
		end
		task.wait(0.4)
	end
	if not pressed then tapKey(0x45) end
	task.wait(1.2)
	lastUsed[name] = tick()
	saveToyTimes()
	toyStatus = "Used " .. name
	return true
end
local function dueToys()
	local due = {}
	for _, e in ipairs(TOYS) do
		local name = e[1]
		if F["toy_" .. name] then
			local t = workspace.Toys:FindFirstChild(name)
			if t and (not lastUsed[name] or tick() - lastUsed[name] > toyCooldown(t) + 20) then due[#due + 1] = name end
		end
	end
	return due
end
local function runToys(force)
	if toyBusy then return end
	local list = force and {} or dueToys()
	if force then
		for _, e in ipairs(TOYS) do if F["toy_" .. e[1]] then list[#list + 1] = e[1] end end
	end
	if #list == 0 then return end
	-- don't interrupt a convert
	while converting and running do toyStatus = "Waiting for convert" task.wait(0.5) end
	toyBusy = true
	state = "Running toys"
	for _, name in ipairs(list) do
		if not running then break end
		pcall(useToy, name)
	end
	toyBusy = false
	toyStatus = "Done (" .. #list .. " toys)"
end

-- player mods ------------------------------------------------------------------------------
local function camLook()
	local ok, lv = pcall(function() return workspace.CurrentCamera.CFrame.LookVector end)
	if ok and lv then return lv end
	local hrp = root()
	-- Matcha: no camera CFrame, but it has Camera.Position - look from the camera to you
	local ok2, cp = pcall(function() return workspace.CurrentCamera.Position end)
	if ok2 and typeof(cp) == "Vector3" and hrp then
		local d = hrp.Position - cp
		if d.Magnitude > 0.5 then return d.Unit end
	end
	return hrp and hrp.CFrame.LookVector or Vector3.new(0, 0, -1)
end
local function camAxes()
	local look = camLook()
	local fwd = Vector3.new(look.X, 0, look.Z)
	if fwd.Magnitude < 0.01 then fwd = Vector3.new(0, 0, -1) end
	fwd = fwd.Unit
	return fwd, Vector3.new(-fwd.Z, 0, fwd.X)
end
local function wasd(fwd, right)
	local dir = ZERO
	if keyDown(0x57) then dir = dir + fwd end
	if keyDown(0x53) then dir = dir - fwd end
	if keyDown(0x44) then dir = dir + right end
	if keyDown(0x41) then dir = dir - right end
	return dir
end
-- flat direction you're walking (camera-relative WASD), nil when standing still
local function moveDir()
	local dir = wasd(camAxes())
	if dir.Magnitude < 0.01 then return nil end
	return dir.Unit
end
-- typing in chat (only detectable outside Matcha)
local function typing()
	if not UIS then return false end
	local ok, tb = pcall(function() return UIS:GetFocusedTextBox() end)
	return ok and tb ~= nil
end
local spaceWas, jumpT, jumpLeft = false, 0, 0
local function flyStep(dt)
	local hrp = root()
	if not hrp then return end
	local fwd, right = camAxes()
	local dir = wasd(fwd, right)
	if keyDown(0x20) then dir = dir + Vector3.new(0, 1, 0) end
	if keyDown(0xA2) or keyDown(0xA0) then dir = dir - Vector3.new(0, 1, 0) end
	local p = hrp.Position
	if dir.Magnitude > 0 then p = p + dir.Unit * F.flySpeed * dt end
	setPos(hrp, p, p + fwd)
	zeroVel(hrp)
end

-- ESP --------------------------------------------------------------------------------------
local ESP_N = 60
local espPool = {}
for i = 1, ESP_N do
	espPool[i] = {
		t = TXT({ Text = "", Color = C.text, Center = true, Outline = true, ZIndex = 20, Visible = false }),
		dot = D("Circle", { Radius = 3, Filled = true, NumSides = 10, Thickness = 1, Color = C.accent, ZIndex = 20, Visible = false }),
	}
end
w2s = function(pos)
	if IS_MATCHA and WorldToScreen then
		local ok, v, on = pcall(WorldToScreen, pos)
		if ok and v then return v, on end
	end
	local ok, v, on = pcall(function()
		local s, vis = workspace.CurrentCamera:WorldToViewportPoint(pos)
		return Vector2.new(s.X, s.Y), vis and s.Z > 0
	end)
	if ok then return v, on end
	if WorldToScreen then
		local ok2, v2, on2 = pcall(WorldToScreen, pos)
		if ok2 then return v2, on2 end
	end
	return nil, false
end

local espTargets, espT = {}, 0
local function gatherEsp()
	espTargets = {}
	local hrp = root()
	if not hrp then return end
	local me = hrp.Position
	-- part = live part to follow every frame (mobs/players move), pos = fixed spot
	local function add(pos, label, color, dotOnly, part, off)
		local d = (pos - me).Magnitude
		if d <= F.espDist then
			espTargets[#espTargets + 1] = { pos = pos, part = part, off = off, name = label, dist = not dotOnly, color = color, dot = dotOnly }
		end
	end
	if F.mobEsp then
		for _, m in ipairs(workspace.Monsters:GetChildren()) do
			local p = partOf(m)
			if p then
				local special = m.Name:find("Vicious") or m.Name:find("Windy")
				local off = Vector3.new(0, 3, 0)
				add(p.Position + off, m.Name, special and Color3.fromRGB(255, 60, 255) or Color3.fromRGB(255, 80, 80), false, p, off)
			end
		end
		for _, e in ipairs(events()) do
			if e.kind == "sprout" or e.kind == "puff" then add(e.pos + Vector3.new(0, 4, 0), EV_NAME[e.kind], Color3.fromRGB(120, 255, 140)) end
		end
	end
	if F.playerEsp then
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl.Name ~= LP.Name and pl.Character then
				local r = pl.Character:FindFirstChild("HumanoidRootPart")
				if r then
					local off = Vector3.new(0, 3.5, 0)
					add(r.Position + off, pl.Name, Color3.fromRGB(120, 200, 255), false, r, off)
				end
			end
		end
	end
	if F.tokenEsp then
		-- every token gets its name; which ones depends on "Token ESP shows"; nearest first
		tokens()
		Q.particles()
		local list = {}
		for _, e in ipairs(Q.tokInfo) do list[#list + 1] = { pos = e.pos, name = e.name or "Token", id = e.id } end
		for _, pt in ipairs(Q.petals) do list[#list + 1] = { pos = pt.pos, name = pt.name, petal = true } end
		for _, it in ipairs(list) do it.d = (it.pos - me).Magnitude end
		table.sort(list, function(a, b) return a.d < b.d end)
		local mode = F.espMode
		for _, it in ipairs(list) do
			if #espTargets >= ESP_N then break end
			local rare, prio = Q.has("rareList", it.name), Q.has("prioList", it.name)
			local unknown = it.id ~= nil and not Q.TOK[it.id]
			local want
			if mode == "Selected only" then want = Q.has("espList", it.name)
			elseif mode == "Rare + priority" then want = rare or prio or it.petal
			else want = not unknown or F.espUnknown end
			if want then
				local col = (it.petal and Q.PETAL_COL[it.name]) or (rare and Color3.fromRGB(255, 110, 230))
					or (prio and C.accent) or (unknown and Color3.fromRGB(255, 220, 80)) or Color3.fromRGB(235, 235, 240)
				add(it.pos + Vector3.new(0, 2, 0), it.name, col, false)
			end
		end
	end
end
local function drawEsp()
	local hrp = root()
	local me = hrp and hrp.Position
	for i = 1, ESP_N do
		local e, tg = espPool[i], espTargets[i]
		local shown = false
		if tg then
			local pos = tg.pos
			if tg.part then
				local ok, p = pcall(function() return tg.part.Position end)
				if ok and p then pos = p + tg.off end
			end
			local v, on = w2s(pos)
			if v and on then
				shown = true
				if tg.dot then
					S(e.dot, "Position", v) S(e.dot, "Color", tg.color) S(e.dot, "Visible", true) S(e.t, "Visible", false)
				else
					local label = tg.name
					if tg.dist and me then label = label .. " [" .. math.floor((pos - me).Magnitude) .. "]" end
					S(e.t, "Position", v) S(e.t, "Text", label) S(e.t, "Color", tg.color) S(e.t, "Visible", true) S(e.dot, "Visible", false)
				end
			end
		end
		if not shown then S(e.t, "Visible", false) S(e.dot, "Visible", false) end
	end
end

-- discord webhook ------------------------------------------------------------------------------
-- paste the link into Matcha's own menu (BeeHub tab). It's remembered in BeeHub_webhook.txt
local webhookStatus = "Not sent yet"
local function findHook(t)
	return type(t) == "string" and t:match("https://[%w%.%-]*discord[%w%.]*/api/webhooks/%d+/[%w%-_]+") or nil
end
local function webhookUrl()
	local ok, t = pcall(readfile, "BeeHub_webhook.txt")
	return ok and findHook(t) or nil
end
function Q.setHook(text)
	local url = findHook(text)
	if not url then return false end
	if url == webhookUrl() then return true end
	if not pcall(writefile, "BeeHub_webhook.txt", url) then webhookStatus = "Couldn't save the link" return false end
	webhookStatus = "Link saved"
	toast("Webhook saved", "Press Send test webhook to check it", 5)
	return true
end

-- items farmed: counted from the game's own "+1 Treat (from Sprout)" pop-ups
Q.mats = { items = {}, last = {}, first = true, box = nil, nextFull = 0, seenAt = 0, wait = 0.5 }
function Q.matName(n)
	if Q.ITEMS[n] then return n end
	for _, c in ipairs({ (n:gsub("ies$", "y")), (n:gsub("s$", "")), (n:gsub("es$", "")) }) do
		if Q.ITEMS[c] then return c end
	end
	return n
end
function Q.matLine(text)
	local t = tostring(text):gsub("<[^<>]*>", "")
	local n, item, src = t:match("^%s*%+([%d,]+) (.-) %(from (.-)%)%s*$")
	if not n then return nil end
	return tonumber((n:gsub(",", ""))), Q.matName(item), src
end
function Q.matScan()
	local m = Q.mats
	local from = m.box
	if not from then
		if tick() < m.nextFull then return end
		m.nextFull = tick() + 5
		from = LP:FindFirstChild("PlayerGui")
	end
	if not from then return end
	local t0, seen = tick(), {}
	local ok = pcall(function()
		for _, d in ipairs(from:GetDescendants()) do
			local ok2, text = pcall(function()
				if d.ClassName == "TextLabel" or d.ClassName == "TextButton" then return d.Text end
			end)
			if ok2 and type(text) == "string" and text:find("(from ", 1, true) then
				local n, item, src = Q.matLine(text)
				if n then
					local oka, addr = pcall(function() return d.Address end)
					local key = tostring(oka and addr or d) .. "|" .. item .. "|" .. src
					if not seen[key] then
						seen[key] = n
						local before = m.last[key] or 0 -- the same pop-up counts up: only add the difference
						if not m.first and item ~= "Honey" then
							local add = n >= before and n - before or n
							if add > 0 then m.items[item] = (m.items[item] or 0) + add end
						end
						m.seenAt = tick()
						if not m.box then pcall(function() m.box = d.Parent.Parent end) end
					end
				end
			end
		end
	end)
	if ok then m.last, m.first = seen, false end
	if m.box and tick() - m.seenAt > 60 then m.box = nil end -- the screen was rebuilt (respawn): look again
	m.wait = math.max(0.5, (tick() - t0) * 10) -- slow executor = look less often
end
-- "Royal Jelly x3" lines, most valuable first
function Q.matList()
	local names = {}
	for n in pairs(Q.mats.items) do names[#names + 1] = n end
	table.sort(names, function(a, b)
		local ra, rb = Q.RANK[a] or 999, Q.RANK[b] or 999
		if ra ~= rb then return ra < rb end
		return a < b
	end)
	local out = {}
	for _, n in ipairs(names) do out[#out + 1] = n .. " x" .. fmt(Q.mats.items[n]) end
	return out
end

-- vicious / windy / sprouts finished this session: one you were standing at that then disappeared
Q.done = { vicious = 0, windy = 0, sprout = 0, rarity = {} }
Q.watching = {}
function Q.countEvents()
	local ok, list = pcall(events)
	if not ok then return end
	local me
	pcall(function() me = root().Position end)
	local now, alive = tick(), {}
	for _, e in ipairs(list) do
		if Q.done[e.kind] then
			local key = e.kind .. "|" .. tostring(e.key or e.name)
			alive[key] = true
			local w = Q.watching[key] or { kind = e.kind, near = 0 }
			Q.watching[key] = w
			w.seen, w.rarity = now, e.rarity
			if me and Vector3.new(me.X - e.pos.X, 0, me.Z - e.pos.Z).Magnitude < 70 then w.near = now end
		end
	end
	for key, w in pairs(Q.watching) do
		-- gone for 5s (not just a flicker) and you were there right before it went
		if not alive[key] and now - w.seen > 5 then
			if w.seen - w.near < 4 then
				Q.done[w.kind] = Q.done[w.kind] + 1
				if w.rarity then Q.done.rarity[w.rarity] = (Q.done.rarity[w.rarity] or 0) + 1 end
			end
			Q.watching[key] = nil
		end
	end
end

-- "Epic x1, Rare x2" in the same order as the rarity filter
function Q.sproutKinds()
	local out = {}
	for _, r in ipairs(Q.SPROUTS) do
		if Q.done.rarity[r] then out[#out + 1] = r .. " x" .. Q.done.rarity[r] end
	end
	return table.concat(out, ", ")
end

local function jstr(s)
	s = tostring(s):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("%c", " ")
	return '"' .. s .. '"'
end
local function clip(s, n) return #s > n and (s:sub(1, n - 3) .. "...") or s end
function Q.hookFields()
	local dt = tick() - session.t0
	local standing = "Not in a field"
	pcall(function()
		local z = zoneAt(root().Position)
		if z then standing = z.Name end
	end)
	local target = (F.autoQuest and Q.questField) or F.field
	local fields = {
		{ "Doing", tostring(state), false },
		{ "Autofarm", F.autofarm and "On" or "Off", true },
		{ "Biome I'm in", standing, true },
		{ (F.autoQuest and Q.questField) and "Farming (for quests)" or "Set to farm", tostring(target), true },
	}
	-- quests, grouped by quest
	local quest = {}
	if not F.autoQuest then quest[#quest + 1] = "Auto quest is OFF" else quest[#quest + 1] = "Auto quest is ON - " .. tostring(Q.questStatus) end
	local last
	for _, tk in ipairs(Q.questTasks or {}) do
		local title = tostring(tk.quest or ""):gsub("<[^<>]*>", "")
		if title ~= last then quest[#quest + 1] = "**" .. (title ~= "" and title or "Quest") .. "**" last = title end
		quest[#quest + 1] = "- " .. tostring(tk.text):gsub("<[^<>]*>", ""):gsub("%s+", " ")
	end
	if not Q.questTasks then quest[#quest + 1] = "Quest list not read yet" end
	fields[#fields + 1] = { "Quests", clip(table.concat(quest, "\n"), 1000), false }
	local rest = {
		{ "Honey", fmt(stat("Honey")) }, { "Gained", "+" .. fmt(stat("Honey") - session.honey0) },
		{ "Honey / hour", fmt(dt > 5 and (stat("Honey") - session.honey0) / dt * 3600 or 0) },
		{ "Bag", fmt(stat("Pollen")) .. " / " .. fmt(stat("Capacity")) },
		{ "Converts", tostring(session.converts) }, { "Tokens", tostring(session.tokens) },
		{ "Royal jelly grabbed", tostring(session.rj or 0) }, { "Rare items grabbed", tostring(session.rare or 0) },
		{ "Deaths", tostring(session.deaths) }, { "Kills", tostring(Q.kills) }, { "Running for", fmtTime(dt) },
	}
	rest[#rest + 1] = { "Vicious Bees", tostring(Q.done.vicious) }
	rest[#rest + 1] = { "Windy Bees", tostring(Q.done.windy) }
	rest[#rest + 1] = { "Sprouts", Q.done.sprout .. (Q.done.sprout > 0 and (" (" .. Q.sproutKinds() .. ")") or "") }
	for _, f in ipairs(rest) do fields[#fields + 1] = { f[1], f[2], true } end
	local mats = Q.matList()
	local text = #mats > 0 and table.concat(mats, "\n") or "Nothing counted yet"
	fields[#fields + 1] = { "Items farmed this session", clip(text, 1000), false }
	return fields
end
local function sendWebhook(title)
	local url = webhookUrl()
	if not url then webhookStatus = "No link yet - paste it first" return false end
	-- the quest list is only read by auto quest; read it once so the report isn't empty
	if not Q.questTasks and not toyBusy and not Q.uiBusy then
		local ok, list = pcall(Q.readQuests)
		Q.uiBusy = false
		if ok and list then Q.questTasks = list end
	end
	local fj = {}
	for _, f in ipairs(Q.hookFields()) do
		fj[#fj + 1] = '{"name":' .. jstr(f[1]) .. ',"value":' .. jstr(f[2]) .. ',"inline":' .. tostring(f[3]) .. '}'
	end
	local body = '{"embeds":[{"title":' .. jstr(title or "Bee Swarm Hub stats") .. ',"color":16759336,"fields":[' .. table.concat(fj, ",") .. ']}]}'
	url = url .. "?wait=true" -- makes Discord answer, so a failure can be shown
	local ok, res = false, nil
	if httppost then
		ok, res = pcall(httppost, url, body, "application/json")
	else
		local req = request or http_request or (syn and syn.request)
		if req then
			ok, res = pcall(req, { Url = url, Method = "POST", Headers = { ["Content-Type"] = "application/json" }, Body = body })
			if ok and type(res) == "table" then res = res.Body end
		end
	end
	local sent = ok and type(res) == "string" and res:find('"id"', 1, true) ~= nil
	local okd, tm = pcall(function() return os.date("%H:%M") end)
	if sent then webhookStatus = "Sent" .. (okd and (" at " .. tm) or "")
	else
		local why = type(res) == "string" and res:match('"message"%s*:%s*"([^"]*)"')
		webhookStatus = why and ("Discord said: " .. why) or "No answer from Discord"
	end
	return sent
end
function Q.testHook()
	task.spawn(function()
		local ok, sent = pcall(sendWebhook, "TEST - Bee Swarm Hub")
		if not ok then webhookStatus = "Error: " .. tostring(sent):sub(-50) end
		toast(ok and sent and "Test webhook sent" or "Test webhook failed", webhookStatus, 6)
	end)
end

-- the paste box lives in Matcha's own menu, because drawn menus can't take a paste
function Q.matchaTab()
	if not (UI and UI.AddTab) then return false end
	pcall(UI.RemoveTab, "BeeHub")
	return (pcall(UI.AddTab, "BeeHub", function(tab)
		local sec = tab:Section("Discord webhook", "Left")
		sec:InputText("beehub_hook", "Paste webhook link", "")
		sec:Button("Send test webhook", function() Q.testHook() end)
		sec:Text(webhookStatus)
	end))
end

-- stats HUD (small box, top left) ------------------------------------------------------------
local hud = {
	bg = D("Square", { Filled = true, Color = C.bg, Transparency = 0.85, ZIndex = 30, Visible = false }),
	bar = D("Square", { Filled = true, Color = C.accent, ZIndex = 31, Visible = false }),
	t = TXT({ Text = "", Color = C.text, ZIndex = 32, Visible = false }),
}
accentObjs[#accentObjs + 1] = hud.bar
local function honeyRate()
	local dt = tick() - session.t0
	if dt < 5 then return 0 end
	return (stat("Honey") - session.honey0) / dt * 3600
end
local function updateHud()
	local on = F.hud
	S(hud.bg, "Visible", on) S(hud.bar, "Visible", on) S(hud.t, "Visible", on)
	if not on then return end
	local lines = {
		"BEE SWARM HUB by bagel  " .. (F.autofarm and "[FARMING]" or "[idle]"),
		"Honey  " .. fmt(stat("Honey")) .. "   +" .. fmt(stat("Honey") - session.honey0),
		"Pollen " .. fmt(stat("Pollen")) .. " / " .. fmt(stat("Capacity")),
		"Rate   " .. fmt(honeyRate()) .. "/h",
		state,
	}
	local text = table.concat(lines, "\n")
	local w = 0
	for _, l in ipairs(lines) do w = math.max(w, textW(l)) end
	S(hud.bg, "Position", V2(10, 60)) S(hud.bg, "Size", V2(w + 16, #lines * 14 + 10))
	S(hud.bar, "Position", V2(10, 60)) S(hud.bar, "Size", V2(w + 16, 2))
	S(hud.t, "Position", V2(18, 66)) S(hud.t, "Text", text)
end

------------------------------------------------------------------------------------------
-- BUILD THE MENU
------------------------------------------------------------------------------------------
local tipText = ""

-- FARM
local farm = newTab("Farm")
do
	local s = farm:Section("Autofarm", "Left")
	s:Toggle("Autofarm", "autofarm", function(on)
		if not on then setCollide(true) end
	end, "Flies to the field, farms, converts at your hive, repeats")
	s:Toggle("Legit mode", "legit", function(on)
		Q.mtBroken, Q.mtFails = nil, 0
		if on then setCollide(true) end
	end, "Walks everywhere like a player: pathfinding, real walking + jumping, normal speed, no flying. Speed sliders are ignored")
	s:Dropdown("Field", "field", fieldNames, nil, "Field to farm in (Hub Field = the trade hub field)")
	s:Dropdown("Pattern", "pattern", { "Random", "Snake", "Circle", "Center" }, nil, "How you move around the field")
	s:Slider("Field area", "fieldArea", 20, 100, 5, "%", nil, "How much of the field to use")
	s:Slider("Walk speed in field", "fieldSpeed", 10, 80, 1, "", nil, "Studs per second while farming")
	s:Slider("Travel speed", "travelSpeed", 30, 300, 5, "", nil, "Studs per second flying between places")

	local w = farm:Section("Swing & tokens", "Right")
	w:Toggle("Auto swing", "autoswing", nil, "Clicks for you while farming (keep the mouse over the 3D world)")
	w:Slider("Swing delay", "swingDelay", 0.05, 0.5, 0.01, "s")
	w:Toggle("Close bee cards", "closeBeeCard", nil, "If a swing clicks a bee and opens its stats, press its X")
	w:Toggle("Park mouse in center", "parkMouse", nil, "Moves the mouse to the screen center before each swing so it never clicks game buttons")
	w:Toggle("Collect tokens", "tokens", nil, "Walks onto tokens that drop in your field")

	local c = farm:Section("Converting", "Right")
	c:Toggle("Auto convert", "autoconvert", nil, "Goes to your hive and makes honey when your bag is full")
	c:Slider("Convert at", "convertAt", 10, 100, 5, "%", nil, "Bag fullness that triggers converting")
	c:Slider("Wait after convert", "afterWait", 0, 30, 1, "s", nil, "Stay at hive so your bees can drop off the honey balloon")
	c:Button("Convert now", function()
		if converting then return end
		if F.autofarm then
			forceConvert = true -- the farm loop does it, then carries on farming
		else
			task.spawn(function()
				convert(function() return not running or toyBusy end)
				state = "Idle"
			end)
		end
	end)

	local st = farm:Section("Session", "Left")
	st:Bar(function()
		local p, c2 = stat("Pollen"), stat("Capacity")
		return (c2 > 0 and p / c2 or 0), "Bag " .. fmt(p) .. " / " .. fmt(c2)
	end)
	st:Label(function() return "Status: " .. state end, C.text)
	st:Label(function() return "Honey: " .. fmt(stat("Honey")) end)
	st:Label(function() return "Gained: +" .. fmt(stat("Honey") - session.honey0) .. "  (" .. fmt(honeyRate()) .. "/h)" end)
	st:Label(function() return "Converts: " .. session.converts .. "   Tokens: " .. session.tokens .. "   Deaths: " .. session.deaths end)
	st:Label(function() return "Royal jelly: " .. (session.rj or 0) .. "   Rare items: " .. (session.rare or 0) .. "   Kills: " .. Q.kills end)
	st:Label(function() return "Session: " .. fmtTime(tick() - session.t0) end)
	st:Button("Unstuck (F7)", function() Q.unstuck("button") end)
	st:Button("Reset stats", function()
		session.t0, session.honey0, session.converts, session.tokens, session.deaths, session.rj = tick(), stat("Honey"), 0, 0, 0, 0
		session.rare, Q.mats.items = 0, {}
		Q.done = { vicious = 0, windy = 0, sprout = 0, rarity = {} }
	end)

	local x = farm:Section("Extras", "Right")
	x:Toggle("Pop bubbles", "bubbles", nil, "Walks through bubbles in your field (bonus pollen)")
	x:Toggle("Avoid mobs", "avoid", nil, "Keeps away from monsters while farming (stops you dying and losing your bag)")
	x:Slider("Avoid distance", "avoidDist", 10, 60, 1, "")
	x:Toggle("Hop when mobs close", "dodge", nil, "Hops when a monster gets close")
	x:Toggle("Rotate fields", "rotate", nil, "Swaps between Field and Field 2 every few minutes")
	x:Dropdown("Field 2", "field2", fieldNames)
	x:Slider("Rotate every", "rotateMins", 1, 60, 1, "m")
	x:Slider("Stop after (0 = never)", "stopAfter", 0, 480, 5, "m", nil, "Turns autofarm off after this long")
	x:Toggle("Convert before stopping", "convertOnStop")
end

-- EVENTS
do
	local tab = newTab("Webhook")
	local w = tab:Section("Discord webhook", "Left")
	w:Label(function() return webhookUrl() and "Link: saved" or "Link: none yet" end)
	w:Label("Paste it in Matcha's menu, BeeHub tab")
	w:Button("Send test webhook", function() Q.testHook() end, "Sends everything once, so you can check it")
	w:Toggle("Send updates on a timer", "webhook")
	w:Slider("Send every", "webhookMins", 1, 120, 1, "m")
	w:Label(function() return webhookStatus end)
	local d = tab:Section("Completed this session", "Left")
	d:Label(function() return "Vicious Bees: " .. Q.done.vicious end)
	d:Label(function() return "Windy Bees: " .. Q.done.windy end)
	d:Label(function() return "Sprouts: " .. Q.done.sprout end)
	for i = 1, 6 do
		d:Label(function()
			local n = 0
			for part in Q.sproutKinds():gmatch("[^,]+") do
				n = n + 1
				if n == i then return "  " .. (part:gsub("^%s+", "")) end
			end
			return ""
		end)
	end
	local m = tab:Section("Items farmed this session", "Right")
	m:Label(function()
		if not Q.mats.box and not next(Q.mats.items) then return "Waiting for an item pop-up" end
		return next(Q.mats.items) and "Counted from the game's pop-ups" or "Pop-ups found, nothing new yet"
	end)
	for i = 1, 14 do
		m:Label(function()
			local l = Q.matList()
			if i == 14 and #l > 14 then return "+ " .. (#l - 13) .. " more (all go to Discord)" end
			return l[i] or ""
		end)
	end
end

local evTab = newTab("Events")
do
	local h = evTab:Section("Hunting", "Left")
	h:Toggle("Hunt Vicious Bee", "huntVicious", nil, "When one spawns, autofarm goes to its field and circles it so your bees fight it")
	h:Toggle("Hunt Windy Bee", "huntWindy")
	h:Toggle("Follow sprouts", "followSprout", nil, "Farms the field a sprout landed in until it's gone")
	h:Toggle("Follow puffshrooms", "followPuff")
	h:Toggle("Events interrupt quests", "eventsFirst", nil, "On = hunting / sprouts come before your quest field")
	h:Label("These only work while Autofarm is on")

	local n = evTab:Section("Right now", "Left")
	n:Label(function()
		local s = eventSummary()
		if #s > 38 then s = s:sub(1, 36) .. ".." end
		return s
	end, C.text)
	n:Label(function()
		local c = 0
		for _, m in ipairs(mobs()) do c = c + 1 end
		return "Monsters alive: " .. c
	end)
	n:Toggle("Alert me (pop-ups)", "eventAlerts")
	n:Button("Teleport to Vicious / Windy", function()
		for _, e in ipairs(events()) do
			if e.kind == "vicious" or e.kind == "windy" then tpTo(e.pos + Vector3.new(0, 6, 14)) return end
		end
		toast("Nothing to teleport to", "No Vicious or Windy Bee right now")
	end)
	n:Button("Teleport to sprout / puffshroom", function()
		for _, e in ipairs(events()) do
			if e.kind == "sprout" or e.kind == "puff" then tpTo(e.pos + Vector3.new(0, 6, 12)) return end
		end
		toast("Nothing to teleport to", "No sprout or puffshroom right now")
	end)

	local b = evTab:Section("Boss hover", "Right")
	b:Toggle("Hover above Vicious / Windy", "hoverBoss", nil, "Float over the bee during the fight")
	b:Slider("Vicious: rise after", "riseDelay", 1, 10, 1, "s", nil, "How long to stand on the Vicious Bee before floating up. Raise it if the fight doesn't start")
	b:Slider("Vicious: touch field every", "fieldTouch", 2, 15, 1, "s", nil, "Drops to the field for a moment so the bee doesn't despawn. Lower it if it still leaves")
	b:Slider("Vicious height", "viciousHeight", 6, 45, 1, "", nil, "Raise it if spikes still hit you, lower it if your bees stop attacking")
	b:Slider("Windy height", "hoverHeight", 6, 35, 1, "", nil, "Lower it if your bees stop attacking")

	local sp = evTab:Section("Sprouts", "Right")
	sp:Label(function() return Q.texStatus() end)
	sp:MultiDrop("Sprouts to go after", "sproutList", Q.SPROUTS, "Only ticked rarities are followed (needs Follow sprouts)")
	sp:MultiDrop("Drop priority", "sproutDrops", Q.itemList, "Picked up in the order you tick them. Untick and tick again to move one to the end")
	sp:Slider("Stop collecting after", "sproutLootSecs", 10, 60, 5, "s", nil, "Hard limit after a sprout pops. It also stops after 5s with nothing to pick up")
	for i = 1, 4 do
		sp:Label(function()
			local n = 0
			for item in (F.sproutDrops or ""):gmatch("[^,]+") do
				n = n + 1
				if n == i then return i .. ". " .. item end
			end
			return ""
		end)
	end
	sp:Label(function()
		for _, e in ipairs(events()) do
			if e.kind == "sprout" then return "Now: " .. e.rarity .. " (" .. tostring(e.rgb) .. ")" end
		end
		return "No sprout right now"
	end, C.text)

	local s = evTab:Section("Hidden stickers", "Right")
	s:Label("Flies to every hidden sticker and clicks it")
	s:Button("Collect hidden stickers", function() task.spawn(collectStickers) end)
	s:Label(function() return "Stickers: " .. stickerStatus end)
	s:Label(function()
		local c = 0
		pcall(function() c = #workspace.HiddenStickers:GetChildren() end)
		return c .. " in this server"
	end)
end

-- TOKENS (rare items + priority)
do
	local tk = newTab("Tokens")
	local rg = tk:Section("Range", "Left")
	rg:Slider("Grab range", "tokenRange", 10, 120, 5, "", nil, "Nearby tokens: in your field and with Autofarm off. Priority tokens reach 2x this, royal jelly 2.5x")
	rg:Slider("Rare item range", "rareRange", 100, 5000, 50, "", nil, "How far away a ticked or rare item is fetched from")

	local r = tk:Section("Rare items", "Left")
	r:Toggle("Auto TP to rare items", "rareTp", nil, "Flies to items in range: your ticked ones first (they interrupt anything), then all other items")
	r:Slider("TP speed", "rareSpeed", 50, 300, 5, "", nil, "Studs per second flying to rare / priority tokens")
	r:MultiDrop("Which items", "rareList", Q.itemList, "Click rows to tick / untick. These are fetched before anything else")
	r:Label(function()
		if not F.rareTp then return "Off - turn it on above" end
		local hrp = root()
		if not hrp then return "" end
		tokens()
		local c = 0
		for _, e in ipairs(Q.tokInfo) do
			if e.name and Q.has("rareList", e.name) and (e.pos - hrp.Position).Magnitude < F.rareRange then c = c + 1 end
		end
		return c .. " picked rare items in range"
	end)
	r:Button("Untick all", function() F.rareList = "" Win.dirty = true end)

	local n = tk:Section("Picked tokens near you", "Left")
	for i = 1, 4 do
		n:Label(function()
			local hrp = root()
			if not hrp then return "" end
			tokens()
			local list = {}
			for _, e in ipairs(Q.tokInfo) do
				if e.name and (Q.has("rareList", e.name) or Q.has("prioList", e.name)) then
					list[#list + 1] = { e.name, (e.pos - hrp.Position).Magnitude }
				end
			end
			table.sort(list, function(a, b) return a[2] < b[2] end)
			local e = list[i]
			if not e then return i == 1 and "None right now" or "" end
			return e[1] .. "  [" .. math.floor(e[2]) .. " studs]"
		end, i == 1 and C.text or C.dim)
	end

	local p = tk:Section("Token priority", "Right")
	p:Toggle("Token priority", "prioTokens", nil, "Picked tokens are grabbed first in your field, and fetched from nearby")
	p:MultiDrop("Priority tokens", "prioList", Q.tokenList, "Click rows to tick / untick. Unknown ones (new petals etc) are at the top")
	p:Button("Untick all", function() F.prioList = "" Win.dirty = true end)

	local sk = tk:Section("Skip tokens / falling", "Right")
	sk:MultiDrop("Don't grab these", "skipList", Q.tokenList, "The farm won't go for these tokens (it can still walk over one by accident)")
	sk:Button("Untick all", function() F.skipList = "" Win.dirty = true end)
	sk:Toggle("Catch petals", "catchPetals", nil, "Runs under petals dropping in your field. Ticked (priority) petals first, skipped ones never")
	sk:Toggle("Catch falling coconuts / stars", "catchFalling", nil, "Stands in green landing circles while farming. Coconuts build Coconut Combo")
	sk:Toggle("Dodge red landing circles", "dodgeDisks", nil, "Steps out of red circles (crab coconuts, coal...) before they hit")

	local u = tk:Section("Unknown tokens", "Left")
	u:Toggle("Show unknown on Token ESP", "espUnknown", nil, "Yellow 'Unknown 123..' labels on Token ESP (Visuals) for tokens the hub has no name for. Petals are named pink labels")
	u:Label(function()
		local hrp = root()
		if not hrp then return "" end
		tokens()
		local best, bd = nil, math.huge
		for _, e in ipairs(Q.tokInfo) do
			if e.id and not Q.TOK[e.id] then
				local d = (e.pos - hrp.Position).Magnitude
				if d < bd then best, bd = e, d end
			end
		end
		return best and ("Nearest: " .. best.name .. " [" .. math.floor(bd) .. "]") or "No unknown tokens near you"
	end, C.text)
	u:Button("Save token report", function()
		local ok = Q.report()
		toast(ok and "Saved BeeHub_tokens.txt" or "Couldn't save the report", "Send it to bagel to get real names")
	end)
end

-- QUESTS (auto quests, mob kills, stickers)
do
	local qt = newTab("Quests")
	local a = qt:Section("Auto quests", "Left")
	a:Toggle("Auto quests", "autoQuest", function(on)
		if not on then return end
		if F.fly then Q.setFly(false) end
		Q.lastScan, Q.lastRound = 0, tick() -- read now, farm first, NPC rounds come later
		F.autofarm = true
	end, "Reads your pollen quests, flies to the best field, farms and hands them in. Turns Autofarm on. Mob quests are ignored")
	a:MultiDrop("NPCs to visit", "questNpcs", Q.QUEST_NPCS, "Who it talks to for new quests")
	a:Slider("Visit NPCs every", "questMins", 1, 30, 1, "m")
	a:Slider("Your bee count", "questBees", 0, 50, 1, "", function() Q.lastScan = 0 end, "Only picks fields your hive can get into. SET THIS to your real number")
	a:Slider("Refresh quests every", "questRefresh", 15, 180, 5, "s", nil, "Closes and reopens the quest menu so the progress is up to date")
	a:Button("Read my quests now", function() Q.lastScan = 0 end)
	a:Label(function() return Q.questStatus end, C.text)
	for i = 1, 4 do
		a:Label(function()
			local left = {}
			for _, tk in ipairs(Q.questTasks) do
				local t = tostring(tk.text):lower()
				if t:find("pollen", 1, true) and not t:find("complete!", 1, true) then left[#left + 1] = tk end
			end
			local tk = left[i]
			if not tk then return (i == 1 and #Q.questTasks > 0) and "No pollen tasks left" or "" end
			local s = tostring(tk.text):gsub("\n", "  ")
			if #s > 44 then s = s:sub(1, 42) .. ".." end
			return s
		end)
	end

	local d = qt:Section("NPC dialog click", "Right")
	d:Keybind("Save mouse spot", "dlgKey", function() Q.saveDlgSpot() end, "Talk to an NPC yourself, rest the mouse on the blue box, then press this key")
	d:Slider("Max clicks per talk", "dlgClicks", 5, 80, 1, "", nil, "Raise this if a long conversation gets cut off")
	d:Slider("Delay between clicks", "dlgDelay", 0.05, 0.7, 0.05, "s", nil, "Lower = faster. Raise it if clicks get missed")
	d:Button("Test the saved spot", function() Q.testDlgSpot() end)
	d:Button("Forget saved spot", function() F.dlgSpotX, F.dlgSpotY = 0, 0 end)
	d:Label(function() return F.dlgSpotX > 0 and ("Saved: " .. math.floor(F.dlgSpotX) .. ", " .. math.floor(F.dlgSpotY)) or "Using the blue box position" end)

	local r = qt:Section("Best fields for your quests", "Left")
	for i = 1, 3 do
		r:Label(function()
			local e = Q.questRank[i]
			if not e then return (i == 1) and "Read your quests to see a ranking" or "" end
			return i .. ". " .. e.name:gsub(" Field", "") .. " - " .. e.count .. (e.count == 1 and " task" or " tasks")
		end)
	end

	local m = qt:Section("Auto mob kills", "Right")
	m:Toggle("Auto kill mobs", "autoMobs", nil, "Goes to each mob spawn when it's ready and circles the mob so your bees kill it, then grabs the loot")
	m:MultiDrop("Which mobs", "mobList", Q.MOB_TYPES, "Strong ones (Tunnel Bear, King Beetle, Snail, Crab, Commando) can kill weak hives")
	m:Slider("Circle distance", "mobRadius", 8, 30, 1, "", nil, "How far from the mob you circle")
	m:Label(function() return "Mobs: " .. Q.mobStatus end, C.text)
	m:Label(function()
		local c = 0
		pcall(function()
			for _, s in ipairs(workspace.MonsterSpawners:GetChildren()) do
				local ok, t = pcall(function() return s.MonsterType.Value end)
				if ok and Q.has("mobList", t) and Q.spawnerReady(s) then c = c + 1 end
			end
		end)
		return c .. " picked spawns ready   Kills: " .. Q.kills
	end)

	local s = qt:Section("Auto hidden stickers", "Right")
	s:Toggle("Auto find stickers", "autoStickers", nil, "Collects hidden stickers by itself whenever there are ones you haven't clicked")
	s:Slider("Check every", "stickerMins", 1, 30, 1, "m")
	s:Label(function() return "Stickers: " .. stickerStatus end)
	s:Label(function() return Q.undoneStickers() .. " not clicked yet" end)
end

-- ITEMS (hotbar)
local itemTab = newTab("Items")
do
	local a = itemTab:Section("Auto use hotbar", "Left")
	a:Toggle("Only while autofarming", "slotsFarmOnly")
	for i = 1, 4 do
		a:Toggle("Slot " .. i, "slot" .. i, nil, "Presses " .. i .. " on a timer")
		a:Slider("Slot " .. i .. " every", "slotInt" .. i, 5, 900, 5, "s")
	end
	local b = itemTab:Section("More slots", "Right")
	for i = 5, 7 do
		b:Toggle("Slot " .. i, "slot" .. i, nil, "Presses " .. i .. " on a timer")
		b:Slider("Slot " .. i .. " every", "slotInt" .. i, 5, 900, 5, "s")
	end
	local c = itemTab:Section("Sprinkler", "Right")
	c:Dropdown("Use slot on arriving at field", "arriveSlot", { "None", "1", "2", "3", "4", "5", "6", "7" }, nil,
		"Put your sprinkler in this slot - it's placed when autofarm reaches a field")
end

-- HIVE & TOYS
local toysTab = newTab("Toys")
do
	local h = toysTab:Section("Hive", "Left")
	h:Label(function()
		local hv = myHive()
		return hv and ("Your hive: " .. hv.Name) or "You don't have a hive yet"
	end, C.text)
	h:Button("Claim nearest free hive", function() claimHive() end)
	h:Button("Go to hive", function()
		local hv = myHive()
		if hv then tpTo(hivePos(hv)) else state = "No hive" end
	end)

	local a = toysTab:Section("Auto toys", "Left")
	a:Toggle("Auto use toys", "autotoys", nil, "Only while Autofarm is on: visits the ticked toys whenever their cooldown is over (pauses farming briefly)")
	a:Button("Run ticked toys now", function() task.spawn(function() runToys(true) end) end)
	a:Label(function() return "Toys: " .. toyStatus end)
	a:Label(function()
		local due = #dueToys()
		return due > 0 and (due .. " toy(s) ready") or "Nothing ready"
	end)

	local l = toysTab:Section("Which toys", "Right")
	for _, e in ipairs(TOYS) do
		l:Toggle(e[1], "toy_" .. e[1])
	end
end

-- TELEPORT
local tpTab = newTab("Teleport")
do
	local s = tpTab:Section("Fields", "Left")
	s:Dropdown("Field", "tpField", fieldNames)
	s:Button("Teleport to field", function()
		local z = workspace.FlowerZones:FindFirstChild(F.tpField)
		if z then tpTo(z.Position + Vector3.new(0, 4, 0)) end
	end)
	s:Button("Teleport to hive", function()
		local hv = myHive()
		if hv then tpTo(hivePos(hv)) end
	end)

	local n = tpTab:Section("NPCs", "Left")
	n:Dropdown("NPC", "tpNpc", function()
		local l = {}
		for _, c in ipairs(workspace.NPCs:GetChildren()) do l[#l + 1] = c.Name end
		table.sort(l)
		return l
	end)
	n:Button("Teleport to NPC", function()
		local m = workspace.NPCs:FindFirstChild(F.tpNpc)
		local p = partOf(m)
		if p then tpTo(p.Position + Vector3.new(0, 2, 6)) end
	end)

	local t = tpTab:Section("Toys / machines", "Right")
	t:Dropdown("Toy", "tpToy", function()
		local l = {}
		for _, c in ipairs(workspace.Toys:GetChildren()) do
			if not c.Name:find("Leaderb") and c:IsA("Model") then l[#l + 1] = c.Name end
		end
		table.sort(l)
		return l
	end)
	t:Button("Teleport to toy", function()
		local m = workspace.Toys:FindFirstChild(F.tpToy)
		local p = partOf(m)
		if p then tpTo(p.Position + Vector3.new(0, 3.5, 0)) end
	end)
	local sp = tpTab:Section("Speed", "Right")
	sp:Slider("Travel speed", "travelSpeed", 30, 300, 5, "", nil, "Teleports fly you there at this speed")
end


-- PLAYER
local playerTab = newTab("Player")
do
	local m = playerTab:Section("Movement", "Left")
	m:Toggle("Speed boost", "walkspeed", nil, "Moves you a little extra every frame (works in Matcha). Paused while autofarm / teleports are running")
	m:Slider("Walk speed", "wsValue", 16, 120, 1, "", nil, "Studs per second while the speed boost is on")
	m:Toggle("Jump boost", "jumppower", nil, "Adds extra height to every jump")
	m:Slider("Extra jump height", "jumpH", 2, 60, 1, "", nil, "Studs added on top of a normal jump")

	local f = playerTab:Section("Fly", "Right")
	f:Toggle("Fly", "fly", function(on) Q.setFly(on) end, "W A S D = move (camera direction), Space = up, Shift / Ctrl = down. Turns autofarm off")
	f:Slider("Fly speed", "flySpeed", 20, 250, 5)
	f:Label("Set a fly key in Settings > Keybinds")

	local a = playerTab:Section("Anti-AFK", "Left")
	a:Toggle("Anti-AFK", "antiafk", nil, "Nudges the game about once a minute so you don't get kicked for idling")
end

-- PICKUP
local pickTab = newTab("Pickup")
do
	local r = pickTab:Section("Royal jelly", "Left")
	r:Toggle("Grab royal jelly", "royalJelly", nil, "While farming it is fetched automatically. When idle it also needs 'Pick up tokens near you'")
	r:Label(function()
		local hrp = root()
		if not hrp then return "" end
		local c = 0
		for _, p in ipairs(royalJellies()) do
			if (p - hrp.Position).Magnitude <= (F.tokenRange * 2.5) then c = c + 1 end
		end
		return "In range: " .. c .. "   Picked up: " .. (session.rj or 0)
	end)

	local k = pickTab:Section("Tokens near you", "Right")
	k:Toggle("Pick up tokens near you", "autoPickup", nil, "Walks onto tokens close to you while Autofarm is OFF (royal jelly too, if ticked). Autofarm does its own grabbing")
	k:Label(function()
		local hrp = root()
		if not hrp then return "" end
		local c = 0
		for _, p in ipairs(tokens()) do
			if (p - hrp.Position).Magnitude <= F.tokenRange then c = c + 1 end
		end
		return c .. " tokens in range"
	end)
	k:Label(function() return "Status: " .. (Q.pickStatus or "Off") end)
end

-- VISUALS
local visTab = newTab("Visuals")
do
	local e = visTab:Section("ESP", "Left")
	e:Toggle("Mob ESP", "mobEsp", nil, "Names + distance over monsters, sprouts and puffshrooms")
	e:Toggle("Player ESP", "playerEsp", nil, "Names + distance over other players")
	e:Toggle("Token ESP", "tokenEsp", nil, "Names over tokens and falling petals. Pink = rare, accent colour = priority, yellow = unknown")
	e:Slider("ESP distance", "espDist", 50, 2000, 25, "", nil, "Only draw things this close to you (max 60 labels at once)")

	local h = visTab:Section("HUD", "Left")
	h:Toggle("Stats HUD", "hud", nil, "Small box in the top left: honey, bag, honey per hour, status")

	local k = visTab:Section("Token ESP shows", "Right")
	k:Dropdown("Show", "espMode", { "All tokens", "Rare + priority", "Selected only" }, nil, "Which tokens get a label")
	k:MultiDrop("Selected tokens", "espList", Q.tokenList, "Used when Show = Selected only")
	k:Toggle("Show unknown tokens", "espUnknown", nil, "Yellow 'Unknown 123..' labels for tokens the hub has no name for")
end

-- SETTINGS
local setTab = newTab("Settings")
do
	local m = setTab:Section("Menu", "Left")
	m:Dropdown("Menu key", "menuKey", { "Insert", "RightShift", "RightControl", "Delete", "Home", "End", "F1", "F2", "F3", "F4", "F5", "F8", "F9", "F10", "F11", "F12" },
		function() Win.dirty = true end, "Key that shows / hides this window")
	m:Dropdown("Accent colour", "accent", { "Honey", "Mint", "Sky", "Rose", "Violet", "White" }, function(v) setAccent(v) end)
	m:Slider("Menu width", "menuW", 600, 1200, 10, "", function(v) Win.w = v Win.dirty = true end, "You can also drag the bottom right corner")
	m:Toggle("Pop-up notifications", "toasts")

	local c = setTab:Section("Cursor", "Left")
	c:Slider("Cursor fix (Y offset)", "cursorFix", -80, 80, 1, "px", nil, "If clicks land above / below where the dot is, adjust this until they match")
	c:Toggle("Draw cursor dot", "cursorDot", nil, "A dot where the menu thinks your mouse is. Handy for lining up the fix above")

	local k = setTab:Section("Keybinds", "Right")
	k:Keybind("Autofarm on / off", "farmKey", function() Q.toggleFarm() end)
	k:Keybind("Fly on / off", "flyKey", function() Q.setFly(not F.fly) end)
	k:Keybind("Unstuck", "unstuckKey", function() Q.unstuck("key") end)

	local cf = setTab:Section("Config", "Right")
	cf:Button("Save config", function()
		local ok = saveConfig()
		toast(ok and "Config saved" or "Couldn't save the config", CFG_FILE)
	end)
	cf:Button("Load config", function() Q.reloadCfg() end)
	cf:Button("Unload hub", function() Q.unloadHub() end, "Removes the menu and stops everything")

end

------------------------------------------------------------------------------------------
-- MENU HELPERS (fly / farm toggles, config reload, unload)
------------------------------------------------------------------------------------------
function Q.setFly(on)
	F.fly = on and true or false
	if F.fly then
		if F.autofarm then
			F.autofarm = false
			toast("Autofarm turned off", "Fly and autofarm can't run together")
		end
		Q.flyCol = 0
	else
		setCollide(true)
	end
end
function Q.toggleFarm()
	F.autofarm = not F.autofarm
	if not F.autofarm then setCollide(true) end
	toast("Autofarm", F.autofarm and "ON" or "OFF", 2)
end
function Q.reloadCfg()
	local ok = loadConfig()
	F.autofarm = false
	if ok then
		setAccent(F.accent)
		Win.w = math.clamp(tonumber(F.menuW) or 760, Win.MINW, Win.MAXW)
		Win.dirty = true
	end
	toast(ok and "Config loaded" or "No saved config found", CFG_FILE)
end

------------------------------------------------------------------------------------------
-- MENU INPUT + DRAWING (one frame)
------------------------------------------------------------------------------------------
Q.ui = { dragging = false, dx = 0, dy = 0, resizing = false, rw = 0, mx0 = 0, slider = nil, wasDown = false,
	menuWas = false, hover = nil, upd = 0, espT = 0, hudT = 0, kw = {}, lAct = false, espOn = false }
Q.slotT = {}
Q.toyChk, Q.lastSticker, Q.lastHook, Q.lastAfk, Q.lastSave = 0, 0, tick(), tick(), tick()

function Q.screen()
	local ok, vp = pcall(function() return workspace.CurrentCamera.ViewportSize end)
	if ok and vp and vp.X > 100 and vp.Y > 100 then return vp.X, vp.Y end
	return 1920, 1080
end
function Q.mouse()
	local ok, mx, my = pcall(function() return Mouse.X, Mouse.Y end)
	if not ok or not mx or not my then return 0, 0 end
	return mx, my + (tonumber(F.cursorFix) or 0)
end
-- calls fn(el) for every element of the open tab until fn returns true
function Q.eachEl(fn)
	local tab = Win.cur
	if not tab then return end
	for _, col in ipairs({ tab.left, tab.right }) do
		for _, sec in ipairs(col) do
			for _, el in ipairs(sec.els) do
				if fn(el) then return end
			end
		end
	end
end
function Q.switchTab(tab)
	local U = Q.ui
	if U.hover and U.hover.hover then pcall(U.hover.hover, false) end
	U.hover = nil
	hidePopup()
	Win.cur = tab
	Win.dirty = true
end

function Q.onPress(mx, my, hovRow)
	local U = Q.ui
	-- a keybind is waiting for a key: clicking cancels it
	if listening then
		local l = listening
		listening = nil
		l.refresh()
		if l.rect and inRect(mx, my, l.rect) then return end
	end
	-- open dropdown list
	if Pop.open then
		local pel = Pop.el
		if hovRow == "pager" then
			local per = POP_ROWS - 1
			local pages = math.max(1, math.ceil(#Pop.items / per))
			Pop.page = (Pop.page + 1) % pages
			return
		elseif hovRow then
			local item = Pop.items[hovRow]
			if item ~= nil and pel then
				if pel.multi then
					pel.toggle(item)
				else
					pel.choose(item)
					hidePopup()
				end
			end
			return
		elseif Pop.rect and inRect(mx, my, Pop.rect) then
			return
		end
		hidePopup()
		if pel and pel.rect and inRect(mx, my, pel.rect) then return end -- clicking its own box = just close
	end
	-- resize grip
	if Win.gripRect and inRect(mx, my, Win.gripRect) then
		U.resizing, U.rw, U.mx0 = true, Win.w, mx
		return
	end
	-- tabs
	for _, tab in ipairs(Win.tabs) do
		if tab.rect and inRect(mx, my, tab.rect) then
			if tab ~= Win.cur then Q.switchTab(tab) end
			return
		end
	end
	-- header = drag the window
	if inRect(mx, my, { Win.x, Win.y, Win.w, Win.HEAD }) then
		U.dragging, U.dx, U.dy = true, mx - Win.x, my - Win.y
		return
	end
	-- elements of the open tab
	local hit
	Q.eachEl(function(el)
		local r = (el.kind == "slider") and el.trackRect or el.rect
		if r and el.click and inRect(mx, my, r) then hit = el return true end
	end)
	if hit then
		if hit.kind == "slider" then
			U.slider = hit
			hit.drag(mx)
		else
			hit.click()
		end
	end
end

function Q.uiStep()
	local U = Q.ui
	local now = tick()

	-- show / hide the menu
	local mk = keyDown(NAME_TO_VK[F.menuKey] or 0x2D)
	if mk and not U.menuWas and not listening and not typing() then
		Win.visible = not Win.visible
		if not Win.visible then
			hidePopup()
			U.dragging, U.resizing, U.slider = false, false, nil
		end
		Win.dirty = true
	end
	U.menuWas = mk

	-- waiting for a key for a keybind (Escape = clear)
	if listening then
		if not U.lAct then
			U.lAct = true
			U.kw = {}
			for vk in pairs(VK_NAMES) do U.kw[vk] = keyDown(vk) end
		else
			local picked
			for vk, name in pairs(VK_NAMES) do
				local d = keyDown(vk)
				if d and not U.kw[vk] and not picked then picked = name end
				U.kw[vk] = d
			end
			if picked then
				if picked == "Escape" then picked = "None" end
				listening.assign(picked)
			end
		end
	else
		U.lAct = false
	end

	local mx, my = Q.mouse()
	local down = mouseDown()
	local pressed = down and not U.wasDown
	U.wasDown = down
	if now < (Q.swingUntil or 0) then pressed = false end -- that click was the auto swing, not you

	if Win.visible then
		local hovRow = drawPopup(mx, my)
		if not down then U.dragging, U.resizing, U.slider = false, false, nil end

		if down then
			if U.dragging then
				local vw, vh = Q.screen()
				Win.x = math.clamp(mx - U.dx, 0, math.max(0, vw - 140))
				Win.y = math.clamp(my - U.dy, 0, math.max(0, vh - 60))
				Win.dirty = true
			elseif U.resizing then
				Win.w = math.clamp(U.rw + (mx - U.mx0), Win.MINW, Win.MAXW)
				F.menuW = Win.w
				Win.dirty = true
			elseif U.slider then
				U.slider.drag(mx)
			end
		end

		if pressed then Q.onPress(mx, my, hovRow) end

		-- hover: grip, tabs, elements
		local gh = (Win.gripRect ~= nil) and (inRect(mx, my, Win.gripRect) == true) or false
		if gh ~= (Win.gripHot == true) then Win.gripHot = gh Win.dirty = true end
		for _, tab in ipairs(Win.tabs) do
			local hot = (tab.rect ~= nil) and (inRect(mx, my, tab.rect) == true) or false
			if hot ~= (tab.hot == true) then tab.hot = hot Win.dirty = true end
		end
		local newHover
		local overPop = Pop.open and Pop.rect and inRect(mx, my, Pop.rect)
		if U.slider then
			newHover = U.slider
		elseif not overPop and not U.dragging and not U.resizing then
			Q.eachEl(function(el)
				if el.rect and el.hover and inRect(mx, my, el.rect) then newHover = el return true end
			end)
		end
		if newHover ~= U.hover then
			if U.hover and U.hover.hover then pcall(U.hover.hover, false) end
			if newHover and newHover.hover then pcall(newHover.hover, true) end
			U.hover = newHover
		end
		tipText = (newHover and newHover.tip) or ""

		-- keep labels / bars / toggles fresh
		if now - U.upd > 0.2 then
			U.upd = now
			Q.eachEl(function(el)
				if el.update then pcall(el.update) elseif el.kind == "dropdown" and el.refresh then pcall(el.refresh) end
			end)
		end
	else
		hidePopup()
	end

	if Win.dirty then layout() end

	-- footer: tooltip, or the farm status
	local ft = (tipText ~= "") and tipText or ("Status: " .. tostring(state))
	local maxc = math.max(10, math.floor((Win.w - Win.SIDE - 70) / CW))
	if #ft > maxc then ft = ft:sub(1, maxc - 2) .. ".." end
	S(base.footer, "Text", ft)
	S(base.dot, "Color", F.autofarm and Color3.fromRGB(80, 220, 150) or C.faint)

	-- cursor dot
	if F.cursorDot and Win.visible then
		S(base.cursor, "Position", V2(mx, my))
		S(base.cursor, "Visible", true)
	else
		S(base.cursor, "Visible", false)
	end
end

function Q.frame()
	Q.setHidden(Q.windowAway())
	if Q.hidden then return end
	local U = Q.ui
	local now = tick()
	local ok, e = pcall(Q.uiStep)
	if not ok and Q.lastErr ~= tostring(e) then Q.lastErr = tostring(e) print("[BeeHub] menu error:", e) end

	if F.mobEsp or F.playerEsp or F.tokenEsp then
		if now - U.espT > 0.2 then U.espT = now pcall(gatherEsp) end
		pcall(drawEsp)
		U.espOn = true
	elseif U.espOn then
		espTargets = {}
		pcall(drawEsp)
		U.espOn = false
	end
	if now - U.hudT > 0.25 then U.hudT = now pcall(updateHud) end
	pcall(drawToasts)
end

------------------------------------------------------------------------------------------
-- BACKGROUND JOBS
------------------------------------------------------------------------------------------
-- one auto swing (middle of the screen when parked, otherwise where the mouse is)
function Q.swing()
	if VIM then
		local vx, vy = Q.screen()
		vx, vy = vx / 2, vy / 2
		pcall(function() VIM:SendMouseButtonEvent(vx, vy, 0, true, game, 1) end)
		pcall(function() VIM:SendMouseButtonEvent(vx, vy, 0, false, game, 1) end)
		return
	end
	if not isFocused() then return end
	if F.parkMouse then
		local vx, vy = Q.screen()
		pcall(function() mousemoveabs(math.floor(vx / 2), math.floor(vy / 2)) end)
	elseif Win.visible then
		-- never click through your own menu
		local mx, my = Q.mouse()
		if inRect(mx, my, { Win.x - 6, Win.y - 6, Win.w + 12, Win.h + 12 }) then return end
	end
	Q.swingUntil = tick() + 0.25
	click()
end

-- anti afk: VirtualUser where it exists, else a 1px mouse wiggle, else a hop
function Q.antiAfk()
	local ok = pcall(function()
		local vu = game:GetService("VirtualUser")
		vu:CaptureController()
		vu:ClickButton2(Vector2.new(0, 0))
	end)
	if ok then return end
	if mousemoverel and isFocused() and not Win.visible then
		pcall(mousemoverel, 1, 0)
		task.wait(0.05)
		pcall(mousemoverel, -1, 0)
		return
	end
	if not F.autofarm then
		local h = hum()
		if h then Q.jump(h) end
	end
end

-- walk speed / jump / fly (position based, so it works in Matcha)
function Q.playerStep(dt)
	local hrp = root()
	if not hrp then return end
	local now = tick()

	if F.fly then
		if not Q.flying or now - (Q.flyCol or 0) > 2 then
			Q.flying, Q.flyCol = true, now
			setCollide(false)
		end
		if typing() then zeroVel(hrp) else flyStep(dt) end
		spaceWas = keyDown(0x20)
		return
	elseif Q.flying then
		Q.flying = false
		setCollide(true)
	end

	-- speed boost: add the missing distance on top of the normal walking
	if F.walkspeed and traveling == 0 and not F.autofarm and not toyBusy and not converting and not typing() then
		local dir = moveDir()
		if dir then
			local bs = 16
			pcall(function() bs = hum().WalkSpeed end)
			local extra = math.max(0, F.wsValue - bs)
			if extra > 0 then setPos(hrp, hrp.Position + dir * extra * dt) end
		end
	end

	-- jump boost: a burst of extra height when you press space on the ground
	if F.jumppower and not typing() then
		local sp = keyDown(0x20)
		if sp and not spaceWas and now - jumpT > 0.5 then
			local grounded = true
			pcall(function() grounded = hum().FloorMaterial ~= Enum.Material.Air end)
			if grounded then
				jumpT = now
				jumpLeft = F.jumpH
			end
		end
		spaceWas = sp
		if jumpLeft > 0 then
			local up = math.min(jumpLeft, 55 * dt)
			jumpLeft = jumpLeft - up
			setPos(hrp, hrp.Position + Vector3.new(0, up, 0))
		end
	else
		spaceWas = false
		jumpLeft = 0
	end
end

-- grabs royal jelly / tokens near you while autofarm is off
function Q.pickupTick()
	if not F.autoPickup then Q.pickStatus = "Off" return end
	if F.autofarm or toyBusy or converting or F.fly or Q.uiBusy then Q.pickStatus = "Paused" return end
	local hrp, h = root(), hum()
	if not hrp or not h or h.Health <= 0 then return end
	local pos, label
	if F.royalJelly then
		pos = nearestOf(royalJellies(), hrp.Position, (F.tokenRange * 2.5))
		if pos then label = "Royal jelly" end
	end
	if not pos then
		pos = nearestOf(tokens(), hrp.Position, F.tokenRange)
		if pos then label = "Token" end
	end
	if not pos then Q.pickStatus = "Nothing in range" return end
	toyBusy = true
	Q.beat = tick()
	state = "Pickup: " .. label
	Q.pickStatus = "Getting " .. label
	local gen = Q.gen
	local ok, got = pcall(grabToken, pos, function()
		return not running or F.autofarm or Q.gen ~= gen or not F.autoPickup
	end)
	toyBusy = false
	setCollide(true)
	if ok and got and label == "Royal jelly" then
		session.rj = (session.rj or 0) + 1
		toast("Royal jelly", "Picked one up")
	end
	if tostring(state):find("^Pickup") then state = "Idle" end
	Q.pickStatus = "Idle"
end

-- pop-up when a vicious / windy bee, sprout or puffshroom shows up
function Q.eventAlerts()
	local cur = {}
	for _, e in ipairs(events()) do
		local k = e.kind .. "|" .. tostring(e.zone) .. "|" .. tostring(e.name)
		cur[k] = true
		if F.eventAlerts and Q.evSeen and not Q.evSeen[k] then
			toast(EV_NAME[e.kind] .. " spawned", e.zone and ("in " .. e.zone) or "", 6)
		end
	end
	Q.evSeen = cur
end

function Q.miscTick(now)
	-- deaths
	pcall(function()
		local h = hum()
		if h then
			local dead = h.Health <= 0
			if dead and not Q.deadFlag then
				Q.deadFlag = true
				session.deaths = session.deaths + 1
			elseif not dead then
				Q.deadFlag = false
			end
		end
	end)
	-- hotbar slots
	for i = 1, 7 do
		if F["slot" .. i] and (not F.slotsFarmOnly or F.autofarm) and not toyBusy and not Q.uiBusy then
			if now - (Q.slotT[i] or 0) >= F["slotInt" .. i] then
				if tapKey(0x30 + i) then Q.slotT[i] = now end
			end
		end
	end
	-- auto toys
	pcall(function()
		if F.autotoys and F.autofarm and not toyBusy and not converting and not Q.uiBusy and now - Q.toyChk > 5 then
			Q.toyChk = now
			if #dueToys() > 0 then task.spawn(runToys) end
		end
	end)
	-- auto hidden stickers
	pcall(function()
		if F.autoStickers and not toyBusy and not converting and not Q.uiBusy and now - Q.lastSticker > F.stickerMins * 60 then
			Q.lastSticker = now
			if Q.undoneStickers() > 0 then task.spawn(collectStickers) end
		end
	end)
	-- event alerts
	pcall(Q.eventAlerts)
	-- webhook
	if F.webhook and now - Q.lastHook > F.webhookMins * 60 then
		Q.lastHook = now
		task.spawn(function() pcall(sendWebhook, "Bee Swarm Hub update") end)
	end
	-- anti afk
	if F.antiafk and now - Q.lastAfk > 55 then
		Q.lastAfk = now
		pcall(Q.antiAfk)
	end
	-- something left the hub paused for too long: reset it
	if toyBusy and not converting and not Q.uiBusy and now - (Q.beat or now) > 150 then
		Q.beat = now
		Q.unstuck("watchdog")
	end
	-- quiet autosave
	if now - Q.lastSave > 90 then
		Q.lastSave = now
		pcall(saveConfig)
	end
end

------------------------------------------------------------------------------------------
-- UNLOAD
------------------------------------------------------------------------------------------
function Q.unloadHub()
	running = false
	F.autofarm = false
	F.fly = false
	pcall(setCollide, true)
	pcall(Q.stopWalk)
	pcall(saveConfig)
	for _, o in ipairs(ALL) do
		if not pcall(function() o:Remove() end) then pcall(function() o.Visible = false end) end
	end
	if UI and UI.RemoveTab then pcall(UI.RemoveTab, "BeeHub") end
	_G.BeeHub = nil
end
_G.BeeHub = { unload = Q.unloadHub }

------------------------------------------------------------------------------------------
-- START
------------------------------------------------------------------------------------------
setAccent(F.accent)
Win.dirty = true
Q.beat = tick()

-- menu + ESP + HUD
task.spawn(function()
	while running do
		local ok, e = pcall(Q.frame)
		if not ok and Q.lastErr ~= tostring(e) then Q.lastErr = tostring(e) print("[BeeHub] frame error:", e) end
		task.wait()
	end
end)

-- keybinds (autofarm / fly / unstuck)
task.spawn(function()
	while running do
		if not listening and not typing() then
			for _, b in ipairs(binds) do
				local vk = NAME_TO_VK[F[b.flag]]
				local d = vk ~= nil and keyDown(vk) or false
				if d and not b.was then pcall(b.cb) end
				b.was = d
			end
		end
		task.wait(0.03)
	end
end)

-- autofarm
task.spawn(function()
	while running do
		local ok, e = pcall(farmTick)
		if not ok then
			state = "Error: " .. tostring(e)
			print("[BeeHub] farm error:", e)
			task.wait(1)
		end
		task.wait()
	end
end)

-- auto swing
task.spawn(function()
	while running do
		if F.autofarm and F.autoswing and inFieldNow and not converting and not toyBusy and not Q.uiBusy then
			pcall(Q.swing)
			task.wait(math.max(0.03, F.swingDelay))
		else
			task.wait(0.2)
		end
	end
end)

-- player mods
task.spawn(function()
	local last = tick()
	while running do
		local now = tick()
		local dt = math.min(now - last, 0.1)
		last = now
		pcall(Q.playerStep, dt)
		task.wait()
	end
end)

-- pickup
task.spawn(function()
	while running do
		pcall(Q.pickupTick)
		task.wait(0.25)
	end
end)

-- quests + mob kills
task.spawn(function()
	while running do
		pcall(Q.questTick)
		pcall(Q.mobTick)
		task.wait(1)
	end
end)

-- webhook paste box + counting farmed items
Q.matchaTab()
task.spawn(function()
	while running do
		pcall(Q.matScan)
		pcall(function() if UI and UI.GetValue then Q.setHook(UI.GetValue("beehub_hook")) end end)
		task.wait(Q.mats.wait)
	end
end)

-- close bee stat cards opened by accident
task.spawn(function()
	while running do
		pcall(Q.beeTick)
		task.wait(Q.bee.wait)
	end
end)

-- everything else (slots, toys, stickers, alerts, webhook, anti-afk, watchdog, autosave)
task.spawn(function()
	while running do
		pcall(Q.miscTick, tick())
		pcall(Q.countEvents)
		task.wait(0.25)
	end
end)

if not hadConfig then
	toast("Bee Swarm Hub loaded", "Press " .. F.menuKey .. " to open / close the menu", 8)
else
	toast("Bee Swarm Hub loaded", "Config restored. " .. F.menuKey .. " = menu", 5)
end
print("[BeeHub] loaded - press " .. F.menuKey .. " for the menu")
