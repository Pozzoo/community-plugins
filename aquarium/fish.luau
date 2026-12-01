local FS, CW = 20, 12
local RIGHT, LEFT = "><(((('>", "<'))))><"
local x, y, vx, vy, t = 100.0, 200.0, 70.0, 12.0, 0.0
local AMP, SPEED, PHASE = 4, 6.0, 0.7

layer.setNeedsFrameTick(true)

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

function onFrameTick(deltaMs)
	local dt = (tonumber(deltaMs) or 0) / 1000
	t = t + dt
	x = x + vx * dt
	y = y + vy * dt

	if x < 0 then x = 0; vx = math.abs(vx)
	elseif x > W - FW then x = W - FW; vx = -math.abs(vx) end
	if y < 0 then y = 0; vy = math.abs(vy)
	elseif y > H - FH then y = H - FH; vy = -math.abs(vy) end

	layer.render(ui.column({ flexGrow = 1, align = "start" }, {
		ui.spacer({ height = y, flexGrow = 0 }),
		ui.row({ align = "start" }, {
			ui.spacer({ width = x, flexGrow = 0 }),
			fishRow(vx > 0, t),
		}),
	}))
end