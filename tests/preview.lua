-- Renders every menu tab (plus the ESP view) to SVG: lua5.4 tests/preview.lua [outdir]
-- then: for f in tests/out/*.svg; do rsvg-convert "$f" -o "${f%.svg}.png"; done
local HERE = (arg and arg[0] or ""):match("^(.*)[/\\][^/\\]*$") or "."
local E = dofile(HERE .. "/mock.lua")
E.src = HERE .. "/../trainer/IcarusTrainer/"
local OUT = (arg and arg[1]) or (HERE .. "/out/")
os.execute('mkdir -p "' .. OUT .. '"')
E.setup()
ICT_TEST = {}
E.inHand, E.ground = E.bow, -160
E.bear.K2_GetActorLocation = function() return { X = 2500, Y = 1500, Z = 0 } end
E.load(HERE .. "/out/preview/IcarusTrainer/", "menuAnim = false\n")
E.fire.ChargePower = 1; E.camRot.Pitch = 3; E.wolf.vel = E.vec(-200, 500, 0); E.wolf.Mesh.montage = E.montage("AM_Wolf_Bite", { 1.0 }, true); E.tick(400)

local function srgb(c)
    local function f(v) v = math.max(0, math.min(1, v)); return v <= 0.0031308 and v * 12.92 or 1.055 * v ^ (1 / 2.4) - 0.055 end
    return string.format("#%02x%02x%02x", math.floor(f(c[1]) * 255 + 0.5), math.floor(f(c[2]) * 255 + 0.5), math.floor(f(c[3]) * 255 + 0.5))
end
local function esc(s) return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end

local function render(name)
    local parts = { '<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080">',
                    '<rect width="1920" height="1080" fill="#3a4a5c"/>' }
    local items = {}
    for i, w in ipairs(E.widgets) do
        if w.vis == 3 and (not w.frame or w.frame.vis == 3) and w.slotRef and w.slotRef.pos and not w.removed then items[#items + 1] = { i = i, w = w } end
    end
    table.sort(items, function(a, b)
        local za, zb = a.w.slotRef.z or 0, b.w.slotRef.z or 0
        if za ~= zb then return za < zb end
        return a.i < b.i
    end)
    local overflow = 0
    for _, it in ipairs(items) do
        local w, s = it.w, it.w.slotRef
        local col = w.col or { 1, 1, 1, 1 }
        if w.__class == "/Script/UMG.Image" and s.size then
            local x, y = s.pos.X, s.pos.Y
            if s.align then x, y = x - s.size.X * s.align.X, y - s.size.Y * s.align.Y end
            local r = w.pill and math.min(s.size.X, s.size.Y) / 2 or (w.radius or 0)
            local tr = w.angle and string.format(' transform="rotate(%.2f %.1f %.1f)"', w.angle, x + s.size.X / 2, y + s.size.Y / 2) or ""
            local fill = srgb(col)
            if w.soft then local h = 0; for c in w.soft:gmatch(".") do h = (h * 31 + c:byte()) % 360 end; fill = "hsl(" .. h .. ",45%,45%)" end      -- stands for a picture
            parts[#parts + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="%.1f" fill="%s" fill-opacity="%.3f"%s/>',
                x, y, s.size.X, s.size.Y, r, fill, col[4] or 1, tr)
        elseif w.text then
            local size = w.fontSize or 13
            local ax, ay = 0.5, 1.0
            if s.align then ax, ay = s.align.X or 0, s.align.Y or 0 end
            local tw = ICT_TEST.UI.textW(w.text, size, w.bold)
            local x, y = s.pos.X - tw * ax, s.pos.Y - size * 1.56 * ay + size * 1.24
            local bg = w.frame and w.frame.col
            if bg and bg[4] > 0 then
                local p = w.frame.pad
                parts[#parts + 1] = string.format('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="3" fill="%s" fill-opacity="%.2f"/>',
                    x - p[1], y - size - p[2], tw + p[1] + p[3], size * 1.3 + p[2] + p[4], srgb(bg), bg[4])
            end
            if x + tw > 1910 then overflow = overflow + 1 end
            parts[#parts + 1] = string.format('<text x="%.1f" y="%.1f" font-family="Roboto" font-size="%.2f" font-weight="%s" paint-order="stroke" stroke="#000" stroke-width="%d" fill="%s" fill-opacity="%.3f">%s</text>',
                x, y, size * 4 / 3, w.bold and "bold" or "normal", (w.outline or 0) * 2, srgb(col), col[4] or 1, esc(w.text))
        end
    end
    parts[#parts + 1] = "</svg>"
    local f = assert(io.open(OUT .. name .. ".svg", "w")); f:write(table.concat(parts, "\n")); f:close()
    return overflow
end

ICT_TEST.S.profile, ICT_TEST.S.profiles = "Default", "Default|Cave run|Cave run with bow 1234"
E.AUTH = os.getenv("CLIENT") ~= "1"; E.tick(5)
do local S = ICT_TEST.S; S.key_mineOn, S.mineOn, S.key_tpCross, S.key_freecam, S.key_noFog, S.kmode_noFog, S.chOn, S.chStyle, S.chCol = "F7", true, "F9", "F10", "XBUTTON_TWO", 2, true, 3, 2 end
E.tick(5)
render("esp-view")
E.press("INS"); E.tick(3)
for _, tab in ipairs({ "Visuals", "ESP Style", "Combat", "Weapons", "Info", "Player", "Item spawn", "Bonuses", "Navigation", "World", "Keybinds", "Settings" }) do
    E.clickText("^" .. tab .. "$"); E.tick(5)
    local o = render("menu-" .. tab:lower():gsub(" ", "-"))
    io.write(string.format("menu-%s.svg%s\n", tab:lower():gsub(" ", "-"), o > 0 and ("  (" .. o .. " texts past the screen edge)") or ""))
end
ICT_TEST.S.itemFav = "Iron_Pickaxe|Wood"
E.clickText("^Item spawn$"); E.tick(100); ICT_TEST.UI.ITM.sel = "Wood"; E.tick(40); render("menu-items-search"); io.write("menu-items-search.svg\n")
E.clickText("^Keybinds$"); E.tick(5)
ICT_TEST.S.kshow_freecam = false; E.tick(5)
do local w = E.find("^Fullbright$"); E.click(w.slotRef.pos.X + 230, w.slotRef.pos.Y); E.tick(5) end
render("menu-keybinds-pick"); io.write("menu-keybinds-pick.svg\n")
E.press("ESCAPE"); E.tick(2); E.clickText("^Player$"); E.tick(5); E.addFx("Food_Stew", 900); E.addFx("Bleeding", 42); E.addFx("Stackfood", 1210); E.tick(30); ICT_TEST.M.scrollTo(9999); E.tick(5); render("menu-player-end"); io.write("menu-player-end.svg\n")
