type Action = {
	name: string,
	weight: number, -- 0 = never picked randomly
	dur: { number }, -- { min, max } seconds (also a timeout)
	enter: (arg: any?) -> (),
	update: ((dt: number) -> boolean)?, -- true = finished, pick the next action
	exit: (() -> ())?,
}

type Sprite = { key: string, x: number, y: number, text: string, size: number?, opacity: number? }
type Effect = { update: (dt: number) -> (), collect: (out: { Sprite }) -> () }
type Bubble = { id: number, x: number, y0: number, y: number, age: number, sway: number }

-- Config
local FS, CW = 20, 12
local RIGHT, LEFT = "><(((('>", "<'))))><"
local AMP, SPEED, PHASE = 4, 1.0, 0.7 -- wave: px, rad/s, rad per char
local STEP, MARGIN = 1 / 30, 120 -- sim/render period, edge-steer margin
local LIFE, RISE = 2.0, 70 -- bubble: seconds alive, px risen

-- State (everything the functions below capture must be declared first)
local fih = { x = 100.0, y = 200.0, vx = 60.0, vy = 0.0, tvx = 60.0, tvy = 0.0,
	k = 1.5, amp = 1.0, wave = 1.0, facing = true, phase = 0.0, free = false }
local cur: Action? = nil
local acc, timeLeft = 0.0, 0.0
local target = { x = 0.0, y = 0.0 }
local bubbles: { Bubble } = {}
local bubTimer = 0.0
local nextId = 0

layer.setNeedsFrameTick(true)
math.randomseed(noctalia.nowMs())
-- TODO: custom font setting (noctalia.loadFont(path) + fontFamily on the label)

-- Helpers
local function dir(): number
	return fih.facing and 1 or -1
end

local function rnd(a: number, b: number): number
	return a + math.random() * (b - a)
end

local function newId(): number
	nextId += 1
	return nextId
end

local function outSize()
	local name = layer.outputName()
	for _, o in ipairs(noctalia.outputs()) do
		if o.name == name then return o.width, o.height end
	end
	return 1920, 1080
end

local W, H = outSize()
local FW, FH = 8 * CW, FS + 2 * AMP
local SLOT = 1

local function spriteNode(s: Sprite, idx: number)
	return ui.column({ key = s.key, width = 1, height = SLOT }, {
		ui.label(({
			text = s.text,
			fontSize = s.size or FS,
			opacity = s.opacity,
			translateX = s.x,
			translateY = s.y - (idx - 1) * SLOT,
		} :: any)),
	})
end

-- steer toward a point; returns the distance left
local function seek(tx: number, ty: number): number
	local dx, dy = tx - fih.x, ty - fih.y
	local dist = math.sqrt(dx * dx + dy * dy)
	if dist > 1 then
		local sp = math.min(120, dist * 1.5)     -- slows down on arrival
		fih.tvx, fih.tvy = dx / dist * sp, dy / dist * sp
	end
	return dist
end

local function spawnBubble()
	local mouthX = fih.x + (fih.facing and FW or 0)
	table.insert(bubbles, {
		id = newId(), x = mouthX + rnd(-4, 4),
		y0 = fih.y, y = fih.y, age = 0, sway = rnd(0, 6.28),
	})
end

--  Actions (behaviours) 
local actions: { Action } = {
	{ name = "cruise", weight = 5, dur = { 3, 7 }, enter = function()
		local d = math.random() < 0.15 and -dir() or dir()
		fih.tvx, fih.tvy = d * rnd(30, 90), rnd(-25, 25)
		fih.k, fih.amp, fih.wave = 1.5, 1.0, 1.0
	end },
	{ name = "hover", weight = 2, dur = { 2, 5 }, enter = function()
		fih.tvx, fih.tvy = 0, 0
		fih.k, fih.amp, fih.wave = 1.0, 0.4, 0.5
	end },
	{ name = "dart", weight = 1, dur = { 0.6, 1.2 }, enter = function()
		fih.tvx, fih.tvy = dir() * rnd(180, 260), rnd(-40, 40)
		fih.k, fih.amp, fih.wave = 5.0, 1.4, 2.5
	end },
	{ name = "bubbles", weight = 2, dur = { 3, 5 },
		enter = function()
			fih.tvx, fih.tvy = 0, 0
			fih.k, fih.amp, fih.wave = 1.0, 0.4, 0.5
			bubTimer = 0
		end,
		update = function(dt)
			bubTimer -= dt
			if bubTimer <= 0 then
				spawnBubble()
				bubTimer = rnd(0.4, 1.0)
			end
			return false
		end },
	{ name = "goto", weight = 1, dur = { 10, 10 },
		enter = function(arg)
			local p = arg :: { x: number, y: number }?
			target.x = p and p.x or rnd(0, W - FW)
			target.y = p and p.y or rnd(0, H - FH)
			fih.free = true -- ignore edge steering
			fih.k, fih.amp, fih.wave = 2.0, 1.2, 1.5
		end,
		update = function(dt)
			return seek(target.x, target.y) < 15
		end },
}

local byName: { [string]: Action } = {}
for _, a in ipairs(actions) do byName[a.name] = a end

local function start(a: Action, arg: any?)
	if cur and cur.exit then cur.exit() end
	cur = a
	fih.free = false
	a.enter(arg)
	timeLeft = rnd(a.dur[1], a.dur[2])
end

local function pick(): Action
	local total = 0.0
	for _, a in ipairs(actions) do total += a.weight end
	local r = math.random() * total
	for _, a in ipairs(actions) do
		if a.weight > 0 then
			r -= a.weight
			if r <= 0 then return a end
		end
	end
	return actions[1]
end

-- manual trigger: event = action name, payload = optional "x,y"
function onIpc(event, payload)
	local a = byName[tostring(event)]
	if not a then
		noctalia.log("unknown action: " .. tostring(event))
		return
	end
	local px, py = tostring(payload or ""):match("^(%-?%d+),(%-?%d+)$")
	start(a, px and { x = tonumber(px) or 0, y = tonumber(py) or 0 } or nil)
end

--  Effects
local function stepFish(dt: number)
	if not fih.free then
		if fih.tvx ~= 0 then
			if fih.x < MARGIN then fih.tvx = math.abs(fih.tvx)
			elseif fih.x > W - FW - MARGIN then fih.tvx = -math.abs(fih.tvx) end
		end
		if fih.y < MARGIN then fih.tvy = math.abs(fih.tvy)
		elseif fih.y > H - FH - MARGIN then fih.tvy = -math.abs(fih.tvy) end
	end

	local k = math.min(1, dt * fih.k)
	fih.vx += (fih.tvx - fih.vx) * k
	fih.vy += (fih.tvy - fih.vy) * k
	fih.x = math.clamp(fih.x + fih.vx * dt, 0, W - FW)
	fih.y = math.clamp(fih.y + fih.vy * dt, 0, H - FH)
	if fih.vx > 10 then fih.facing = true elseif fih.vx < -10 then fih.facing = false end
	fih.phase += dt * (3 + 0.06 * math.sqrt(fih.vx ^ 2 + fih.vy ^ 2)) * fih.wave
end

local fishEffect: Effect = {
	update = stepFish,
	collect = function(out)
		local s = fih.facing and RIGHT or LEFT
		local n = #s
		local a = AMP * fih.amp
		for i = 1, n do
			local tail = fih.facing and (n - i) / (n - 1) or (i - 1) / (n - 1)  -- 0 head - 1 tail
			local d = (1 - tail) * (n - 1)
			local off = a * (0.3 + 0.7 * tail) * math.sin(fih.phase * SPEED + d * PHASE)
			table.insert(out, {
				key = "f" .. i, x = fih.x + (i - 1) * CW, y = fih.y + off, text = s:sub(i, i),
			})
		end
	end,
}

local bubbleEffect: Effect = {
	update = function(dt)
		for i = #bubbles, 1, -1 do
			local b = bubbles[i]
			b.age += dt
			if b.age >= LIFE then
				table.remove(bubbles, i)
			else
				b.y = b.y0 - RISE * (b.age / LIFE)
				b.x += math.sin(b.age * 4 + b.sway) * 10 * dt -- sideways sway
			end
		end
	end,
	collect = function(out)
		for _, b in ipairs(bubbles) do
			local p = b.age / LIFE
			table.insert(out, {
				key = "b" .. b.id, x = b.x, y = b.y,
				text = p < 0.15 and "." or (p < 0.7 and "o" or "O"), -- grows as it rises
				opacity = 1 - p * p, -- fades near the end
			})
		end
	end,
}

-- array order = draw order (later = on top), so the fish is drawn over the bubbles
local effects: { Effect } = { bubbleEffect, fishEffect }

--  Frame loop 
function onFrameTick(deltaMs)
	acc += (tonumber(deltaMs) or 0) / 1000
	if acc < STEP then return end
	local dt = acc
	acc = 0

	-- 1. behaviour: advance the current action, pick a new one when it ends
	timeLeft -= dt
	local done = false
	if cur and cur.update then done = cur.update(dt) end
	if timeLeft <= 0 or done then start(pick()) end

	-- 2. simulate every effect
	for _, e in ipairs(effects) do e.update(dt) end

	-- 3. gather sprites and render them in one pass
	local items: { Sprite } = {}
	for _, e in ipairs(effects) do e.collect(items) end
	local nodes: { any } = {}
	for i, s in ipairs(items) do table.insert(nodes, spriteNode(s, i)) end
	layer.render(ui.column({ flexGrow = 1, align = "start" }, nodes))
end