local FS, CW = 20, 12
local RIGHT, LEFT = "><(((('>", "<'))))><"
local x, y = 100.0, 200.0
local vx, vy, tvx, tvy = 60.0, 0.0, 60.0, 0.0
local AMP, SPEED, PHASE = 4, 1.0, 0.7
local STEP, MARGIN = 1 / 30, 120
local facing = true
local nextPick, phase, acc = 0.0, 0.0, 0.0

layer.setNeedsFrameTick(true)
math.randomseed(noctalia.nowMs())

local font = noctalia.loadFont("")

local function outSize()
	local name = layer.outputName()
	for _, o in ipairs(noctalia.outputs()) do
		if o.name == name then return o.width, o.height end
	end
	return 1920, 1080
end

local W, H = outSize()
local FW, FH = 8 * CW, FS + 2 * AMP

local function fishRow(facingRight: boolean, time: number)
	local s = facingRight and RIGHT or LEFT
	local n = #s
	local cols: { any } = {}
	for i = 1, n do
		local tail = facingRight and (n - i) / (n - 1) or (i - 1) / (n - 1)
		local d = (1 - tail) * (n - 1)
		local off = AMP * (0.3 + 0.7 * tail) * math.sin(time * SPEED - d * -PHASE)
		cols[i] = ui.column({ key = "c" .. i, width = CW, align = "start" }, {
			ui.spacer({ height = AMP + off }),
			ui.label({ text = s:sub(i, i), fontSize = FS, fontFamily = font }),
		})
	end
	return ui.row({ align = "start" }, cols)
end

local function rnd(a: number, b: number): number
	return a + math.random() * (b - a)
end

local function pickTarget()
	local dir = tvx >= 0 and 1 or -1
	if math.random() < 0.15 then dir = -dir end
	tvx = dir * rnd(30, 90)
	tvy = rnd(-25, 25)
	nextPick = rnd(2, 6)
end

function onFrameTick(deltaMs)
	acc = acc + (tonumber(deltaMs) or 0) / 1000
	if acc < STEP then return end
	local dt = acc
	acc = 0

	nextPick = nextPick - dt
	if nextPick <= 0 then pickTarget() end

	if x < MARGIN then tvx = math.abs(tvx)
	elseif x > W - FW - MARGIN then tvx = -math.abs(tvx) end
	if y < MARGIN then tvy = math.abs(tvy)
	elseif y > H - FH - MARGIN then tvy = -math.abs(tvy) end

	local k = math.min(1, dt * 2)
	vx = vx + (tvx - vx) * k
	vy = vy + (tvy - vy) * k
	x = math.clamp(x + vx * dt, 0, W - FW)
	y = math.clamp(y + vy * dt, 0, H - FH)

	if vx > 10 then facing = true elseif vx < -10 then facing = false end
	phase = phase + dt * (3 + 0.06 * math.sqrt(vx * vx + vy * vy))

	layer.render(ui.column({ flexGrow = 1, align = "start" }, {
		ui.spacer({ height = math.floor(y + 0.5), flexGrow = 0 }),
		ui.row({ align = "start" }, {
			ui.spacer({ width = math.floor(x + 0.5), flexGrow = 0 }),
			fishRow(facing, phase),
		}),
	}))
end