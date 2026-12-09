-- Pure-logic tests for the Seramate addon. Runs under a plain Lua 5.1 interpreter with a
-- minimal mocked WoW API — no in-client dependencies. Exits non-zero on any failure.
--   $ lua5.1 tests/run.lua

local passed, failed = 0, 0

local function check(name, cond)
	if cond then
		passed = passed + 1
	else
		failed = failed + 1
		print("FAIL: " .. name)
	end
end

local function eq(name, got, want)
	check(name .. " (got: " .. tostring(got) .. ")", got == want)
end

local function contains(name, haystack, needle)
	check(name .. " (in: " .. tostring(haystack) .. ")", type(haystack) == "string" and haystack:find(needle, 1, true) ~= nil)
end

local function allEnabled() return true end

-- Render.build ops -> one searchable string.
local function flatten(ops)
	local parts = {}
	for _, op in ipairs(ops) do
		parts[#parts + 1] = (op.text or "") .. (op.left or "") .. "\t" .. (op.right or "")
	end
	return table.concat(parts, "\n")
end

-- ---- minimal WoW stubs -------------------------------------------------------
_G.IsInInstance = function() return false end
_G.GetRealmName = function() return "Tarren Mill" end
_G.print = print

-- ---- load modules under a shared namespace ----------------------------------
local ns = {}
local function load(path)
	local chunk = assert(loadfile(path))
	chunk("Seramate", ns)
end

load("Data/colors.lua")
load("Core/util.lua")
load("Data/realms.lua")
load("Data/realms_ru.lua")
load("Core/keys.lua")
load("Settings/schema.lua")
load("Core/guards.lua")
load("Core/render.lua")
load("Settings/panel.lua")

-- ---- Util.formatDate ---------------------------------------------------------
eq("formatDate normal", ns.Util.formatDate(20250707), "7 Jul 2025")
eq("formatDate garbage", ns.Util.formatDate(0), "?")
eq("formatDate bad month", ns.Util.formatDate(20259907), "20259907")

-- ---- Util rating color tiers (asserted against the palette so edits don't break tests) ----
contains("rating >=2700 tier1", ns.Util.ratingText(2750), ns.Colors.rating[1].color)
contains("rating >=2400 tier2", ns.Util.ratingText(2405), ns.Colors.rating[2].color)
contains("rating >=1750 band", ns.Util.ratingText(1840), ns.Colors.rating[4].color)
contains("rating base", ns.Util.ratingText(1500), ns.Colors.rating[#ns.Colors.rating].color)

-- ---- Util title tier colors: Legend (70) and Elite (65) are separate tiers -----------------
contains("title r1", ns.Util.titleText("Crimson Gladiator", 100), ns.Colors.title[1].color)
contains("title gladiator", ns.Util.titleText("Gladiator", 90), ns.Colors.title[2].color)
contains("title legend (w70)", ns.Util.titleText("Legend", 70), ns.Colors.title[3].color)
contains("title elite (w65)", ns.Util.titleText("Elite", 65), ns.Colors.title[4].color)
contains("title duelist", ns.Util.titleText("Duelist", 50), ns.Colors.title[5].color)
contains("title rival", ns.Util.titleText("Rival", 45), ns.Colors.title[6].color)
contains("title combatant", ns.Util.titleText("Combatant", 35), ns.Colors.title[#ns.Colors.title].color)
contains("title text keeps name", ns.Util.titleText("Duelist: DF S4", 50), "Duelist: DF S4")

-- ---- Util.cleanName (strip WoW UI escapes) -----------------------------------
eq("cleanName plain unchanged", ns.Util.cleanName("Xyz"), "Xyz")
eq("cleanName strips obfuscation token", ns.Util.cleanName("|Kj35|k"), "")
eq("cleanName strips color codes", ns.Util.cleanName("|cff00ff00Xyz|r"), "Xyz")
eq("cleanName keeps hyperlink text", ns.Util.cleanName("|Hplayer:Xyz|hXyz|h"), "Xyz")
eq("cleanName trims", ns.Util.cleanName("  Xyz  "), "Xyz")
eq("cleanName non-string", ns.Util.cleanName(nil), "")

-- ---- Util.profileUrl ---------------------------------------------------------
eq("profileUrl basic",
	ns.Util.profileUrl("eu", "Xyz", "Tarren Mill"),
	"https://seramate.com/eu/Tarren%20Mill/Xyz")
contains("profileUrl apostrophe", ns.Util.profileUrl("us", "Kael'thas", "R"), "Kael%27thas")
local ptUrl = ns.Util.profileUrl("eu", "N", "Aggra (Português)")
contains("profileUrl utf8 e-circumflex", ptUrl, "%C3%AA")
contains("profileUrl paren", ptUrl, "%28")

-- ---- Util.fullName (the game's Name-Realm, as /w takes it) ---------------------
eq("fullName drops spaces", ns.Util.fullName("Xyz", "Tarren Mill"), "Xyz-TarrenMill")
eq("fullName drops hyphens", ns.Util.fullName("Xyz", "Azjol-Nerub"), "Xyz-AzjolNerub")
eq("fullName keeps apostrophes", ns.Util.fullName("Xyz", "Twilight's Hammer"), "Xyz-Twilight'sHammer")
eq("fullName keeps parentheses", ns.Util.fullName("Xyz", "Aggra (Português)"), "Xyz-Aggra(Português)")
eq("fullName already normalized", ns.Util.fullName("Xyz", "TarrenMill"), "Xyz-TarrenMill")

-- ---- Keys.normalizeRealm -----------------------------------------------------
eq("normalize spaces", ns.Keys.normalizeRealm("Tarren Mill"), "TarrenMill")
eq("normalize hyphen", ns.Keys.normalizeRealm("Azjol-Nerub"), "AzjolNerub")
eq("normalize apostrophe", ns.Keys.normalizeRealm("Kael'thas"), "Kaelthas")
eq("normalize parens", ns.Keys.normalizeRealm("Aggra (Português)"), "AggraPortuguês")

-- ---- realms.lua map + Keys.resolveRealm --------------------------------------
check("realms map populated", type(ns.Realms) == "table" and ns.Realms["TarrenMill"] ~= nil)
eq("resolve normalized form", ns.Keys.resolveRealm("TarrenMill"), "Tarren Mill")
eq("resolve display form", ns.Keys.resolveRealm("Tarren Mill"), "Tarren Mill")
eq("resolve accented", ns.Keys.resolveRealm("AggraPortuguês"), "Aggra (Português)")
eq("resolve unknown passthrough", ns.Keys.resolveRealm("Nonexistent"), "Nonexistent")

-- localized (ruRU) realm names -> canonical English (Bnet/LFG hand back the friend's locale)
eq("resolve russian spaced", ns.Keys.resolveRealm("Свежеватель Душ"), "Soulflayer")
eq("resolve russian as bnet returns it", ns.Keys.resolveRealm("СвежевательДуш"), "Soulflayer")
eq("resolve russian hyphenated", ns.Keys.resolveRealm("Король-лич"), "Lich King")

-- ---- Keys.splitFullName ------------------------------------------------------
local n1, r1 = ns.Keys.splitFullName("Xyz-TarrenMill")
check("split name", n1 == "Xyz" and r1 == "TarrenMill")
local n2, r2 = ns.Keys.splitFullName("Xyz-Azjol-Nerub")
check("split realm with hyphen", n2 == "Xyz" and r2 == "Azjol-Nerub")
local n3, r3 = ns.Keys.splitFullName("SoloName")
check("split no realm", n3 == "SoloName" and r3 == nil)

-- ---- Keys.lookup (dual-faction + realm resolution) ---------------------------
local REC = {
	cur = { v2 = 1840, v3 = 1875, sh = 2405, bz = 2115 },
	exp = { v2 = 2010, v3 = 2055, sh = 2450, bz = 2180 },
	titles = {
		{ n = "Crimson Gladiator: The War Within Season 3", w = 100 },
		{ n = "Duelist: Dragonflight Season 4", w = 50 },
	},
	upd = 20250707,
}
ns.DB = {
	HORDE = { ["Xyz-Tarren Mill"] = REC, ["Мокдэмвпхх-Soulflayer"] = REC },
	ALLIANCE = { ["Ally-Ravencrest"] = REC },
}
check("lookup direct display", ns.Keys.lookup("Xyz", "Tarren Mill") == REC)
check("lookup normalized realm", ns.Keys.lookup("Xyz", "TarrenMill") == REC)
check("lookup nil realm falls back to GetRealmName", ns.Keys.lookup("Xyz", nil) == REC)
check("lookup alliance faction", ns.Keys.lookup("Ally", "Ravencrest") == REC)
check("lookup miss", ns.Keys.lookup("Xyz", "Nonexistent") == nil)
check("lookup empty name", ns.Keys.lookup("", "Tarren Mill") == nil)
-- the reported bug: Cyrillic char on a ruRU realm, realm handed back localized
check("lookup russian realm spaced", ns.Keys.lookup("Мокдэмвпхх", "Свежеватель Душ") == REC)
check("lookup russian realm as bnet returns it", ns.Keys.lookup("Мокдэмвпхх", "СвежевательДуш") == REC)

-- ---- Keys.lookup lazy title decode (t="2,1" indexes into the owner's .T dict) --
local DICT = {
	{ n = "Crimson Gladiator: The War Within Season 3", w = 100 },
	{ n = "Duelist: Dragonflight Season 4", w = 50 },
}
local ENCODED = { cur = { v2 = 1900 }, t = "2,1", upd = 20250707 }
local NO_DICT = { cur = { v2 = 1700 }, t = "1", upd = 20250707 }
local STALE = { cur = { v2 = 1800 }, t = "1,99,2", upd = 20250707 }
ns.DB = {
	HORDE = { ["Enc-Tarren Mill"] = ENCODED, ["Stale-Tarren Mill"] = STALE, T = DICT },
	ALLIANCE = { ["Nodict-Ravencrest"] = NO_DICT },
}
local decoded = ns.Keys.lookup("Enc", "Tarren Mill")
check("decode returns the record", decoded == ENCODED)
check("decode follows index order", decoded.titles[1] == DICT[2] and decoded.titles[2] == DICT[1])
check("decode reuses dict entry tables", decoded.titles[1].n == "Duelist: Dragonflight Season 4")
local again = ns.Keys.lookup("Enc", "Tarren Mill")
check("decode memoizes (same list table)", again.titles == decoded.titles)
local stale = ns.Keys.lookup("Stale", "Tarren Mill")
check("decode skips out-of-range index without holes", #stale.titles == 2 and stale.titles[2] == DICT[2])
local nodict = ns.Keys.lookup("Nodict", "Ravencrest")
check("decode without dict memoizes empty", type(nodict.titles) == "table" and #nodict.titles == 0)
check("decode without dict stays memoized", ns.Keys.lookup("Nodict", "Ravencrest").titles == nodict.titles)
-- decoded records render titles through the normal pure path
contains("decoded titles render", flatten(ns.Render.build(decoded, allEnabled)), "Crimson Gladiator: The War Within Season 3")
-- old-format record (titles already a table) is untouched by the decoder
local LEGACY_TITLES = { { n = "Legend", w = 70 } }
ns.DB.HORDE["Old-Tarren Mill"] = { cur = { v2 = 1600 }, titles = LEGACY_TITLES, upd = 20250101 }
check("legacy titles table untouched", ns.Keys.lookup("Old", "Tarren Mill").titles == LEGACY_TITLES)

-- ---- Keys.lookup lazy bracket decode (c/e pack the rating maps as strings) -----
local PACKED = { c = "v2=1846,v3=2509,sh=2955,bz=2410", e = "v2=2010", t = "1", upd = 20250707 }
local BARE = { upd = 20250101 }
ns.DB.HORDE["Packed-Tarren Mill"] = PACKED
ns.DB.HORDE["Bare-Tarren Mill"] = BARE
local packed = ns.Keys.lookup("Packed", "Tarren Mill")
check("bracket decode all pairs", packed.cur.v2 == 1846 and packed.cur.v3 == 2509 and packed.cur.sh == 2955)
check("bracket decode blitz", packed.cur.bz == 2410)
check("bracket decode numbers not strings", type(packed.cur.v2) == "number")
check("bracket decode exp separate", packed.exp.v2 == 2010 and packed.exp.v3 == nil)
check("bracket decode memoizes", ns.Keys.lookup("Packed", "Tarren Mill").cur == packed.cur)
local bare = ns.Keys.lookup("Bare", "Tarren Mill")
check("bare record memoizes empty brackets", type(bare.cur) == "table" and next(bare.cur) == nil and type(bare.exp) == "table")
check("legacy cur table untouched", ns.Keys.lookup("Old", "Tarren Mill").cur.v2 == 1600)
-- packed records render ratings through the normal pure path
local packedText = flatten(ns.Render.build(packed, allEnabled))
contains("packed cur rating renders", packedText, "1846")
contains("packed shuffle renders", packedText, "2955")
contains("packed blitz renders", packedText, "2410")
contains("packed exp renders", packedText, "2010")

-- ---- Guard.claim -------------------------------------------------------------
local function fakeTooltip()
	local t = {}
	function t:HookScript(evt, fn) if evt == "OnHide" then self._hide = fn end end
	function t:fireHide() if self._hide then self._hide(self) end end
	return t
end
local tt = fakeTooltip()
check("claim first guid", ns.Guard.claim(tt, "g1") == true)
check("claim repeat guid skips", ns.Guard.claim(tt, "g1") == false)
check("claim new guid renders", ns.Guard.claim(tt, "g2") == true)
check("claim nil always renders 1", ns.Guard.claim(tt, nil) == true)
check("claim nil always renders 2", ns.Guard.claim(tt, nil) == true)
tt:fireHide()
check("claim after hide re-renders", ns.Guard.claim(tt, "g2") == true)

-- rebuild-aware claim: unit frames (self portrait) re-SetUnit every ~0.2s, wiping our lines
local function fakeCountingTooltip(startLines)
	local t = fakeTooltip()
	t._lines = startLines
	function t:NumLines() return self._lines end
	return t
end
local ct = fakeCountingTooltip(6)
check("counting claim first", ns.Guard.claim(ct, "self") == true)
ct._lines = 14 -- our section appended
ns.Guard.mark(ct)
check("counting claim intact skips", ns.Guard.claim(ct, "self") == false)
ct._lines = 6 -- UpdateTooltip refresh rebuilt the default tooltip, our lines wiped
check("claim re-renders after rebuild", ns.Guard.claim(ct, "self") == true)
ct._lines = 14
ns.Guard.mark(ct)
check("re-claimed tooltip dedupes again", ns.Guard.claim(ct, "self") == false)
ct._lines = 15 -- another addon appended after us: still intact, no dupe render
check("extra lines still intact", ns.Guard.claim(ct, "self") == false)
ct:fireHide()
check("hide clears the mark", ns.Guard.claim(ct, "self") == true)

-- ---- Render.build ------------------------------------------------------------
local function noneEnabled() return false end

local function countKind(ops, kind)
	local n = 0
	for _, op in ipairs(ops) do
		if op.kind == kind then n = n + 1 end
	end
	return n
end

local ops = ns.Render.build(REC, allEnabled)
check("build non-empty", #ops > 0)
check("build starts with blank", ops[1].kind == "blank")
check("build header second", ops[2].kind == "title")
contains("build header text", ops[2].text, "Seramate")

-- leadingBlank=false (empty tooltip, e.g. the Bnet frame): header is the very first line
local noLead = ns.Render.build(REC, allEnabled, false)
check("no leading blank when suppressed", noLead[1].kind == "title")
contains("suppressed build still has header", noLead[1].text, "Seramate")
local text = flatten(ops)
contains("build current rating section", text, "Current Rating:")
contains("build cur 2v2", text, "1840")
contains("build this expansion section", text, "This Expansion:")
contains("build exp 2v2", text, "2010")
contains("build titles section", text, "Titles:")
contains("build title name", text, "Crimson Gladiator: The War Within Season 3")
contains("build title r1 gold", text, "ffd100")
contains("build title duelist blue", text, "0070dd")
contains("build last updated", text, "7 Jul 2025")
check("build one line op per title", countKind(ops, "line") == 2)

-- ---- Shuffle bracket rows ------------------------------------------------------
local function findDouble(list, labelSub, valueSub)
	for index, op in ipairs(list) do
		if op.kind == "double" and op.left:find(labelSub, 1, true) and op.right:find(valueSub, 1, true) then
			return index, op
		end
	end
	return nil
end

local curShuffleAt, curShuffle = findDouble(ops, "Shuffle", "2405")
local expShuffleAt, expShuffle = findDouble(ops, "Shuffle", "2450")
check("cur shuffle renders as a double op", curShuffle ~= nil)
check("exp shuffle renders as a double op", expShuffle ~= nil)
-- 2405/2450 sit in the >=2400 tier; the value must carry that tier color, not the label color
contains("cur shuffle rating tier-colored", curShuffle and curShuffle.right or "", ns.Colors.rating[2].color)
contains("exp shuffle rating tier-colored", expShuffle and expShuffle.right or "", ns.Colors.rating[2].color)
-- section placement: cur shuffle before the This Expansion header, exp shuffle after it
local expHeaderAt
for index, op in ipairs(ops) do
	if op.kind == "title" and (op.text or ""):find("This Expansion:", 1, true) then expHeaderAt = index end
end
check("cur shuffle in Current Rating section", curShuffleAt ~= nil and expHeaderAt ~= nil and curShuffleAt < expHeaderAt)
check("exp shuffle in This Expansion section", expShuffleAt ~= nil and expHeaderAt ~= nil and expShuffleAt > expHeaderAt)

-- shuffle keys are toggleable and hide only their own lines
local function shuffleDisabled(key) return key ~= "cur_shuffle" and key ~= "exp_shuffle" end
local noShuffleText = flatten(ns.Render.build(REC, shuffleDisabled))
check("shuffle toggles hide shuffle lines", not noShuffleText:find("Shuffle", 1, true))
contains("other lines survive shuffle toggle", noShuffleText, "1840")
contains("titles survive shuffle toggle", noShuffleText, "Titles:")
local schemaKeys = table.concat(ns.Schema.keys(), ",")
contains("panel exposes cur_shuffle", schemaKeys, "cur_shuffle")
contains("panel exposes exp_shuffle", schemaKeys, "exp_shuffle")

-- ---- Blitz bracket rows --------------------------------------------------------
contains("build cur blitz", text, "2115")
contains("build exp blitz", text, "2180")
local function blitzDisabled(key) return key ~= "cur_blitz" and key ~= "exp_blitz" end
local noBlitzText = flatten(ns.Render.build(REC, blitzDisabled))
check("blitz toggles hide blitz lines", not noBlitzText:find("Blitz", 1, true))
contains("other lines survive blitz toggle", noBlitzText, "2405")
contains("panel exposes cur_blitz", schemaKeys, "cur_blitz")
contains("panel exposes exp_blitz", schemaKeys, "exp_blitz")

-- sparsity: only cur + upd present
local SPARSE = { cur = { v3 = 1875 }, exp = {}, titles = {}, upd = 20250101 }
local sparseText = flatten(ns.Render.build(SPARSE, allEnabled))
contains("sparse has cur", sparseText, "1875")
check("sparse has no expansion section", not sparseText:find("This Expansion:", 1, true))
check("sparse has no titles section", not sparseText:find("Titles:", 1, true))
check("no shuffle line without sh data", not sparseText:find("Shuffle", 1, true))
check("no blitz line without bz data", not sparseText:find("Blitz", 1, true))

-- everything disabled -> nothing renders
check("all-disabled builds empty", #ns.Render.build(REC, noneEnabled) == 0)

-- ---- Render.buildCompact (in-combat) -------------------------------------------
local compact = ns.Render.buildCompact(REC, allEnabled)
check("compact non-empty", #compact > 0)
check("compact starts with blank", compact[1].kind == "blank")
contains("compact header", compact[2].text, "Seramate")
check("compact one double per section", countKind(compact, "double") == 2)
local _, compactCur = findDouble(compact, "Current:", "1840")
local _, compactExp = findDouble(compact, "Exp:", "2010")
check("compact current section folded", compactCur ~= nil)
check("compact exp section folded", compactExp ~= nil)
contains("compact current includes shuffle", compactCur and compactCur.right or "", "2405")
contains("compact current includes blitz", compactCur and compactCur.right or "", "2115")
contains("compact shuffle tier-colored", compactCur and compactCur.right or "", ns.Colors.rating[2].color)
-- Compact folds a bracket name next to its own rating, so the name must not be able to read
-- as a value: its color differs from the label color and from every rating tier.
contains("compact bracket name colored", compactCur and compactCur.right or "", ns.Colors.bracket)
check("compact bracket color differs from the label color", ns.Colors.bracket ~= ns.Colors.label)
do
	local clash = false
	for _, tier in ipairs(ns.Colors.rating) do
		clash = clash or tier.color == ns.Colors.bracket
	end
	check("compact bracket color differs from every rating tier", not clash)
end
contains("full keeps label-colored bracket names", curShuffle and curShuffle.left or "", ns.Colors.label)
check("compact only best title", countKind(compact, "line") == 1)
local compactText = flatten(compact)
contains("compact best title is r1", compactText, "Crimson Gladiator: The War Within Season 3")
check("compact drops lesser titles", not compactText:find("Duelist", 1, true))
local compactWithShift = ns.Render.buildCompact(REC, allEnabled, true, true)
local compactWithShiftText = flatten(compactWithShift)
check("compact shift shows all titles", countKind(compactWithShift, "line") == 2)
contains("compact shift includes lesser titles", compactWithShiftText, "Duelist")
check("compact drops last updated", not compactText:find("7 Jul 2025", 1, true))
check("compact respects leadingBlank=false", ns.Render.buildCompact(REC, allEnabled, false)[1].kind == "title")
check("compact all-disabled builds empty", #ns.Render.buildCompact(REC, noneEnabled) == 0)
-- toggled-off shuffle stays out of the folded line
local compactNoShuffle = flatten(ns.Render.buildCompact(REC, shuffleDisabled))
check("compact honors line toggles", not compactNoShuffle:find("2405", 1, true))
contains("compact keeps other brackets", compactNoShuffle, "1840")
-- titles toggled off -> no title line
local function titlesDisabled(key) return key ~= "titles" end
check("compact honors titles toggle", countKind(ns.Render.buildCompact(REC, titlesDisabled), "line") == 0)
check("compact shift honors titles toggle", countKind(ns.Render.buildCompact(REC, titlesDisabled, true, true), "line") == 0)

-- ---- Settings toggles (per-line + per-surface, default on) --------------------
check("line default enabled", ns.Settings.isLineEnabled("cur_2v2") == true)
check("surface default enabled", ns.Settings.isSurfaceEnabled("unit") == true)
ns.Settings.set("titles", "lines", false)
check("line toggled off", ns.Settings.isLineEnabled("titles") == false)
ns.Settings.set("bnet", "surfaces", false)
check("surface toggled off", ns.Settings.isSurfaceEnabled("bnet") == false)
check("line/surface scopes independent", ns.Settings.isLineEnabled("bnet") == true)
check("enabler reflects line toggles", ns.Settings.enabler()("titles") == false)

-- ---- Title color overrides (tier keys in Data/colors.lua + Settings + Util) -----
local tiersHaveIdentity = true
for _, tier in ipairs(ns.Colors.title) do
	if type(tier.key) ~= "string" or type(tier.label) ~= "string" then tiersHaveIdentity = false end
end
check("every title tier carries key+label", tiersHaveIdentity)
local paletteOk = ns.Util.isHexColor(ns.Colors.header) and ns.Util.isHexColor(ns.Colors.section)
	and ns.Util.isHexColor(ns.Colors.label)
for _, tier in ipairs(ns.Colors.rating) do
	paletteOk = paletteOk and ns.Util.isHexColor(tier.color)
end
for _, tier in ipairs(ns.Colors.title) do
	paletteOk = paletteOk and ns.Util.isHexColor(tier.color)
end
check("palette colors are all valid hex (overrides layer on these)", paletteOk)
check("titleColor defaults to nil (palette)", ns.Settings.titleColor("legend") == nil)
ns.Settings.setTitleColor("rank1", "ff00ff")
eq("titleColor stores override", ns.Settings.titleColor("rank1"), "ff00ff")
contains("titleText uses override", ns.Util.titleText("Crimson Gladiator", 100), "ff00ff")
contains("other tiers keep palette color", ns.Util.titleText("Gladiator", 90), ns.Colors.title[2].color)
contains("build renders overridden color", flatten(ns.Render.build(REC, allEnabled)), "ff00ff")
ns.Settings.setTitleColor("rank1", nil)
contains("clearing override restores palette", ns.Util.titleText("R1", 100), ns.Colors.title[1].color)
ns.Settings.setTitleColor("elite", "not-hex")
check("junk color rejected on write", ns.Settings.titleColor("elite") == nil)
SeramateSettings.titleColors = { duelist = "|cff00ff00" }
check("stored junk sanitized on read", ns.Settings.titleColor("duelist") == nil)
contains("stored junk falls back to palette", ns.Util.titleText("Duelist", 50), ns.Colors.title[5].color)
SeramateSettings.titleColors = nil

-- ---- Util hex <-> rgb (color picker plumbing) -----------------------------------
local hr, hg, hb = ns.Util.hexToRgb("ff8000")
check("hexToRgb components", hr == 1 and hb == 0 and math.abs(hg - 128 / 255) < 1e-6)
eq("rgbToHex roundtrip", ns.Util.rgbToHex(ns.Util.hexToRgb("34fedc")), "34fedc")
check("hexToRgb rejects malformed", ns.Util.hexToRgb("34fed") == nil and ns.Util.hexToRgb("zzzzzz") == nil)
eq("rgbToHex clamps out-of-range", ns.Util.rgbToHex(2, -1, 0.5), "ff0080")
check("isHexColor accepts uppercase", ns.Util.isHexColor("FFD100") == true)
check("isHexColor rejects escape prefix", ns.Util.isHexColor("|cffffd100") == false)

-- ---- Layout mode setting -------------------------------------------------------
eq("layout mode defaults to full", ns.Settings.layoutMode(), "full")
ns.Settings.setLayoutMode("compact")
eq("layout mode set compact", ns.Settings.layoutMode(), "compact")
ns.Settings.setLayoutMode("garbage")
eq("layout mode rejects unknown values", ns.Settings.layoutMode(), "full")
SeramateSettings.layout = "junk"
eq("layout mode sanitizes stored junk", ns.Settings.layoutMode(), "full")

-- ---- Combat mode setting (override of the base layout) --------------------------
eq("combat mode defaults to inherit", ns.Settings.combatMode(), "inherit")
ns.Settings.setCombatMode("compact")
eq("combat mode set compact", ns.Settings.combatMode(), "compact")
ns.Settings.setCombatMode("hide")
eq("combat mode set hide", ns.Settings.combatMode(), "hide")
ns.Settings.setCombatMode("garbage")
eq("combat mode rejects unknown values", ns.Settings.combatMode(), "inherit")
SeramateSettings.combat = "junk-from-old-version"
eq("combat mode sanitizes stored junk", ns.Settings.combatMode(), "inherit")
SeramateSettings.combat = "show"
eq("combat mode maps legacy show to inherit", ns.Settings.combatMode(), "inherit")

-- ---- Copy format setting (the switch on the copy popup) ----------------------------
eq("copy format defaults to the link", ns.Settings.copyFormat(), "link")
ns.Settings.setCopyFormat("name")
eq("copy format set name", ns.Settings.copyFormat(), "name")
ns.Settings.setCopyFormat("garbage")
eq("copy format rejects unknown values", ns.Settings.copyFormat(), "link")
SeramateSettings.copyFormat = "junk"
eq("copy format sanitizes stored junk", ns.Settings.copyFormat(), "link")
SeramateSettings.copyFormat = nil

-- ---- Render.resolveMode (base layout + combat override) ------------------------
eq("resolve full ooc", ns.Render.resolveMode(false, "full", "inherit"), "full")
eq("resolve compact ooc", ns.Render.resolveMode(false, "compact", "inherit"), "compact")
eq("resolve combat inherits full", ns.Render.resolveMode(true, "full", "inherit"), "full")
eq("resolve combat inherits compact", ns.Render.resolveMode(true, "compact", "inherit"), "compact")
eq("resolve combat forces compact over full", ns.Render.resolveMode(true, "full", "compact"), "compact")
eq("resolve combat hide wins", ns.Render.resolveMode(true, "compact", "hide"), "hide")
eq("resolve combat setting ignored out of combat", ns.Render.resolveMode(false, "full", "hide"), "full")

-- ---- Render.resolveMode (instance override) ------------------------------------
eq("resolve instance inherits", ns.Render.resolveMode(false, "full", "inherit", true, "inherit"), "full")
eq("resolve instance forces compact", ns.Render.resolveMode(false, "full", "inherit", true, "compact"), "compact")
eq("resolve instance hide wins", ns.Render.resolveMode(false, "compact", "inherit", true, "hide"), "hide")
eq("resolve instance setting ignored outside", ns.Render.resolveMode(false, "full", "inherit", false, "hide"), "full")
eq("resolve combat hide beats instance compact", ns.Render.resolveMode(true, "full", "hide", true, "compact"), "hide")
eq("resolve instance hide beats combat compact", ns.Render.resolveMode(true, "full", "compact", true, "hide"), "hide")

-- ---- Secret values (WoW 12.x) --------------------------------------------------
-- Plain Lua has no secrets, so sentinel strings stand in and issecretvalue is stubbed to
-- recognize them. The client owns that global, so install it only around the cases below.
local SECRET_NAME, SECRET_SERVER = "\1secret-name", "\1secret-server"
local function useSecrets(active)
	issecretvalue = active and function(value)
		return value == SECRET_NAME or value == SECRET_SERVER
	end or nil
end

eq("plainString passthrough without the API", ns.Util.plainString("player"), "player")
useSecrets(true)
eq("plainString drops secret", ns.Util.plainString(SECRET_NAME), nil)
eq("plainString drops empty", ns.Util.plainString(""), nil)
eq("plainString drops nil", ns.Util.plainString(nil), nil)
eq("plainString drops non-string", ns.Util.plainString(42), nil)
eq("plainString keeps plain value", ns.Util.plainString("Fooplayer"), "Fooplayer")

-- cleanName must not string-op a secret (`:gsub` is banned indexed access)
eq("cleanName drops secret", ns.Util.cleanName(SECRET_NAME), "")

-- the funnel every surface reaches: one that forgets to scrub still can't crash it. The DB is
-- seeded with the key a secret name WOULD build, so an unguarded lookup returns that record.
local savedDb = ns.DB
ns.DB = { HORDE = { [SECRET_NAME .. "-Tarren Mill"] = { c = "v2=1500" } }, ALLIANCE = {} }
eq("lookup drops secret name", ns.Keys.lookup(SECRET_NAME, "Tarren Mill"), nil)
eq("splitFullName drops secret", ns.Keys.splitFullName(SECRET_NAME), nil)
ns.DB = savedDb
useSecrets(false)

-- ---- Util.isCopyShortcut (Ctrl+C detection for the copy popup) ------------------
eq("copy shortcut C+ctrl", ns.Util.isCopyShortcut("C", true), true)
eq("copy shortcut lowercase c+ctrl", ns.Util.isCopyShortcut("c", true), true)
eq("copy shortcut coerces truthy ctrl (1/nil client)", ns.Util.isCopyShortcut("C", 1), true)
eq("copy shortcut C without ctrl", ns.Util.isCopyShortcut("C", false), false)
eq("copy shortcut nil ctrl", ns.Util.isCopyShortcut("C", nil), false)
eq("copy shortcut other key with ctrl", ns.Util.isCopyShortcut("V", true), false)

-- ---- Util.inCombat -------------------------------------------------------------
check("inCombat false without API", ns.Util.inCombat() == false)
_G.InCombatLockdown = function() return true end
check("inCombat via lockdown", ns.Util.inCombat() == true)
_G.InCombatLockdown = function() return false end
_G.UnitAffectingCombat = function(unit) return unit == "player" end
check("inCombat via UnitAffectingCombat", ns.Util.inCombat() == true)
_G.UnitAffectingCombat = function() return false end
check("inCombat false out of combat", ns.Util.inCombat() == false)

-- ---- Guild surface (Surfaces/guild.lua against stubbed Communities UI) --------
_G.hooksecurefunc = function(tbl, name, fn)
	local original = tbl[name]
	tbl[name] = function(...)
		original(...)
		fn(...)
	end
end
_G.Enum = { ClubType = { BattleNet = 0, Character = 1, Guild = 2 } }

local function fakeGameTooltip()
	local t = { lines = {}, shown = false }
	function t:SetOwner(owner) self.owner = owner; self.lines = {}; self.shown = false end
	function t:GetOwner() return self.owner end
	function t:IsShown() return self.shown end
	function t:Show() self.shown = true end
	function t:Hide()
		self.shown = false
		if self._hide then self._hide(self) end
	end
	function t:AddLine(text) self.lines[#self.lines + 1] = text or "" end
	function t:AddDoubleLine(left, right) self.lines[#self.lines + 1] = (left or "") .. "\t" .. (right or "") end
	function t:NumLines() return #self.lines end
	function t:HookScript(evt, fn) if evt == "OnHide" then self._hide = fn end end
	function t:text() return table.concat(self.lines, "\n") end
	return t
end

local blizzardEnters = 0
_G.CommunitiesMemberListEntryMixin = { OnEnter = function() blizzardEnters = blizzardEnters + 1 end }
load("Surfaces/guild.lua") -- no EventUtil stub, so the hook installs immediately

local function fakeEntry(name, clubType)
	return {
		GetMemberInfo = function() return { name = name } end,
		GetMemberList = function()
			return { GetSelectedClubInfo = function()
				if clubType == nil then
					return nil
				end
				return { clubType = clubType }
			end }
		end,
	}
end

local hasGuildSurface = false
for _, surface in ipairs(ns.Schema.surfaces) do
	if surface.key == "guild" then hasGuildSurface = true end
end
check("guild surface registered in schema", hasGuildSurface)
check("guild surface default enabled", ns.Settings.isSurfaceEnabled("guild") == true)

ns.DB = { HORDE = { ["Guildie-Tarren Mill"] = { cur = { v2 = 1990 } } }, ALLIANCE = {} }
local enter = _G.CommunitiesMemberListEntryMixin.OnEnter

-- unknown character: hook runs (blizzard's handler intact) but touches nothing
_G.GameTooltip = fakeGameTooltip()
enter(fakeEntry("Nobody-Tarren Mill", _G.Enum.ClubType.Guild))
check("guild hook still calls blizzard's OnEnter", blizzardEnters == 1)
check("guild unknown char adds nothing", _G.GameTooltip:NumLines() == 0 and _G.GameTooltip:GetOwner() == nil)

-- compact member list: blizzard's tooltip is up for the row; we append below it
local tip = fakeGameTooltip()
_G.GameTooltip = tip
local row = fakeEntry("Guildie-Tarren Mill", _G.Enum.ClubType.Guild)
tip:SetOwner(row); tip:AddLine("Guildie-Tarren Mill"); tip:Show()
enter(row)
check("guild keeps blizzard's name line", tip.lines[1] == "Guildie-Tarren Mill")
contains("guild appends header", tip:text(), "Seramate")
contains("guild appends rating", tip:text(), "1990")
check("guild tooltip still shown", tip:IsShown() == true)

-- expanded roster view: blizzard showed nothing; we build owner + name + ratings.
-- Same-realm member, so the name carries no realm suffix (GetRealmName fallback).
tip = fakeGameTooltip()
_G.GameTooltip = tip
row = fakeEntry("Guildie", _G.Enum.ClubType.Guild)
enter(row)
check("guild expanded builds own tooltip", tip:GetOwner() == row)
check("guild expanded first line is the name", tip.lines[1] == "Guildie")
contains("guild expanded renders rating", tip:text(), "1990")
check("guild expanded shows tooltip", tip:IsShown() == true)

-- missing club info counts as a guild (blizzard's own convention)
tip = fakeGameTooltip()
_G.GameTooltip = tip
enter(fakeEntry("Guildie", nil))
contains("guild nil club info renders", tip:text(), "1990")

-- battle.net communities list battletags, never characters
tip = fakeGameTooltip()
_G.GameTooltip = tip
enter(fakeEntry("Guildie-Tarren Mill", _G.Enum.ClubType.BattleNet))
check("guild skips battle.net clubs", tip:NumLines() == 0 and tip:GetOwner() == nil)

-- surface toggled off: the self-built tooltip must not linger as a bare name line
ns.Settings.set("guild", "surfaces", false)
tip = fakeGameTooltip()
_G.GameTooltip = tip
enter(fakeEntry("Guildie", _G.Enum.ClubType.Guild))
check("guild surface off leaves no bare tooltip", tip:IsShown() == false)
ns.Settings.set("guild", "surfaces", true)

-- ---- Menu surface (Surfaces/menu.lua against a stubbed Menu API) ---------------
-- Regression cover for the 12x prod error "attempt to compare field 'name' (a secret string
-- value, while execution tainted by 'Seramate')". The assertions are on the outcome — fall
-- back to the unit, never link the sentinel — which is what the old `contextData.name ~= ""`
-- got wrong.
local lastFrame
local framesByName = {}
local function fakeFrame()
	local frame = { scripts = {} }
	function frame:SetScript(event, handler) self.scripts[event] = handler end
	function frame:SetText(text) self.shownText = text end
	function frame:SetChecked(checked) self.checked = checked end
	function frame:GetStringWidth() return 0 end
	-- every other frame method is a no-op returning the frame
	return setmetatable(frame, { __index = function() return function() return frame end end })
end
_G.CreateFrame = function(_, name, _, template)
	lastFrame = fakeFrame()
	if template == "UIRadioButtonTemplate" then
		lastFrame.text = fakeFrame() -- the template's label FontString
	end
	if name then
		framesByName[name] = lastFrame
	end
	return lastFrame
end
_G.UISpecialFrames = {}
_G.tinsert = table.insert
_G.BNET_CLIENT_WOW = "WoW"
_G.UnitIsPlayer = function(unit) return unit == "target" end
_G.UnitName = function(unit) if unit == "target" then return "Fooplayer", nil end end

local menuHandlers = {}
_G.Menu = { ModifyMenu = function(tag, callback) menuHandlers[tag] = callback end }

load("Surfaces/lfg.lua") -- the menu's Group Finder resolvers go through ns.LFG from here
load("Surfaces/menu.lua")
local menuFrame = lastFrame
menuFrame.scripts.OnEvent() -- PLAYER_LOGIN

local pinnedMenuTags = {
	"MENU_UNIT_PLAYER", "MENU_UNIT_PARTY", "MENU_UNIT_RAID_PLAYER", "MENU_UNIT_ENEMY_PLAYER",
	"MENU_UNIT_FRIEND", "MENU_UNIT_FRIEND_OFFLINE", "MENU_UNIT_BN_FRIEND",
	"MENU_UNIT_COMMUNITIES_GUILD_MEMBER", "MENU_UNIT_COMMUNITIES_WOW_MEMBER",
	"MENU_UNIT_COMMUNITIES_MEMBER", "MENU_LFG_FRAME_SEARCH_ENTRY", "MENU_LFG_FRAME_MEMBER_APPLY",
}
for _, tag in ipairs(pinnedMenuTags) do
	check("menu registers " .. tag, menuHandlers[tag] ~= nil)
end
local registeredMenuTagCount = 0
for _ in pairs(menuHandlers) do
	registeredMenuTagCount = registeredMenuTagCount + 1
end
check("menu registers nothing beyond the pinned tags", registeredMenuTagCount == #pinnedMenuTags)

local capturedUrl
local realProfileUrl = ns.Util.profileUrl
ns.Util.profileUrl = function(...) capturedUrl = realProfileUrl(...) return capturedUrl end

local function openMenu(tag, contextData, owner)
	local root = { buttons = {}, queued = 0 }
	function root:QueueDivider() self.queued = self.queued + 1 end
	function root:QueueTitle() self.queued = self.queued + 1 end
	function root:CreateButton(text, click) self.buttons[#self.buttons + 1] = { text = text, click = click } end
	function root:ClearQueuedDescriptions() end
	capturedUrl = nil
	menuHandlers[tag](owner, root, contextData)
	if root.buttons[1] then
		root.buttons[1].click()
	end
	return root
end

useSecrets(true)

-- the reported crash: right-click a targeted player, name+server both secret
local menu = openMenu("MENU_UNIT_PLAYER",
	{ unit = "target", name = SECRET_NAME, surname = SECRET_SERVER })
check("menu secret name still offers the profile link", #menu.buttons == 1)
eq("menu secret name resolves through the unit", capturedUrl,
	"https://seramate.com/eu/Tarren%20Mill/Fooplayer")

-- plain fields are still trusted as-is (no needless unit round-trip)
openMenu("MENU_UNIT_PLAYER", { unit = "target", name = "Barplayer", surname = "Ravencrest" })
eq("menu plain name used directly", capturedUrl, "https://seramate.com/eu/Ravencrest/Barplayer")

-- empty strings mean "same realm / read the unit", as before
openMenu("MENU_UNIT_PLAYER", { unit = "target", name = "", surname = "" })
eq("menu empty name falls back to the unit", capturedUrl,
	"https://seramate.com/eu/Tarren%20Mill/Fooplayer")

-- nothing readable left: degrade to no button rather than linking the secret
menu = openMenu("MENU_UNIT_PLAYER", { name = SECRET_NAME, surname = SECRET_SERVER })
check("menu secret name without a unit adds nothing", #menu.buttons == 0 and menu.queued == 0)

-- enemy players ride the same resolution as friendly ones
openMenu("MENU_UNIT_ENEMY_PLAYER",
	{ which = "ENEMY_PLAYER", unit = "target", name = SECRET_NAME, surname = SECRET_SERVER })
eq("menu enemy player resolves through the unit", capturedUrl,
	"https://seramate.com/eu/Tarren%20Mill/Fooplayer")

-- battle.net menu: the character comes from gameAccountInfo, secret or not
local function bnetContext(which, characterName, realmName)
	return {
		which = which,
		name = "|Kj35|k",
		accountInfo = { gameAccountInfo = {
			clientProgram = "WoW", characterName = characterName, realmName = realmName,
		} },
	}
end
openMenu("MENU_UNIT_BN_FRIEND", bnetContext("BN_FRIEND", "Bnetguy", "Ravencrest"))
eq("menu bnet friend links the character", capturedUrl, "https://seramate.com/eu/Ravencrest/Bnetguy")
menu = openMenu("MENU_UNIT_BN_FRIEND", bnetContext("BN_FRIEND", SECRET_NAME, SECRET_SERVER))
check("menu bnet secret character adds nothing", #menu.buttons == 0)

-- a visible battletag (name obfuscation off) must never become a profile URL
menu = openMenu("MENU_UNIT_BN_FRIEND", { which = "BN_FRIEND", name = "Friend#1234" })
check("menu battletag never becomes a url", #menu.buttons == 0 and menu.queued == 0)

-- battle.net community rows are accounts too: link the character being played
openMenu("MENU_UNIT_COMMUNITIES_MEMBER", bnetContext("COMMUNITIES_MEMBER", "Bnetguy", "Ravencrest"))
eq("menu bnet community links the character", capturedUrl, "https://seramate.com/eu/Ravencrest/Bnetguy")

-- guild rows link the CLICKED character, not the bnet friend's currently played one
-- (see resolveBnetAccount in menu.lua)
openMenu("MENU_UNIT_COMMUNITIES_GUILD_MEMBER", {
	which = "COMMUNITIES_GUILD_MEMBER", name = "Altchar", surname = "Ravencrest",
	accountInfo = { gameAccountInfo = {
		clientProgram = "WoW", characterName = "Mainchar", realmName = "Tarren Mill",
	} },
})
eq("menu guild member links the clicked row", capturedUrl, "https://seramate.com/eu/Ravencrest/Altchar")

-- character-club community rows resolve like guild rows
openMenu("MENU_UNIT_COMMUNITIES_WOW_MEMBER",
	{ which = "COMMUNITIES_WOW_MEMBER", name = "Clubchar", surname = "Ravencrest" })
eq("menu community character links directly", capturedUrl, "https://seramate.com/eu/Ravencrest/Clubchar")

-- offline friends still carry name+server; there is no unit to fall back to
openMenu("MENU_UNIT_FRIEND_OFFLINE",
	{ which = "FRIEND_OFFLINE", name = "Offguy", surname = "Ravencrest" })
eq("menu offline friend links directly", capturedUrl, "https://seramate.com/eu/Ravencrest/Offguy")

-- a bnet friend playing another blizzard game has no linkable character
menu = openMenu("MENU_UNIT_BN_FRIEND", {
	which = "BN_FRIEND", name = "|Kj35|k",
	accountInfo = { gameAccountInfo = { clientProgram = "S2", characterName = "SC2Hero" } },
})
check("menu bnet friend in another game adds nothing", #menu.buttons == 0 and menu.queued == 0)

-- group finder menus carry no contextData; the character hangs off the owning row
local lfgLeaderName = "Leader-Ravencrest"
_G.C_LFGList = {
	GetSearchResultInfo = function(resultID)
		if resultID == 7 then
			return { leaderName = lfgLeaderName }
		end
	end,
	GetApplicantMemberInfo = function(applicantID, memberIdx)
		if applicantID == 4 and memberIdx == 2 then
			return "Applicant-Tarren Mill"
		end
	end,
}
openMenu("MENU_LFG_FRAME_SEARCH_ENTRY", nil, { resultID = 7 })
eq("menu lfg leader links from the row", capturedUrl, "https://seramate.com/eu/Ravencrest/Leader")

lfgLeaderName = SECRET_NAME
menu = openMenu("MENU_LFG_FRAME_SEARCH_ENTRY", nil, { resultID = 7 })
check("menu lfg secret leader adds nothing", #menu.buttons == 0 and menu.queued == 0)

lfgLeaderName = nil -- not signed up: the client omits the leader name entirely
menu = openMenu("MENU_LFG_FRAME_SEARCH_ENTRY", nil, { resultID = 7 })
check("menu lfg unlisted leader adds nothing", #menu.buttons == 0 and menu.queued == 0)

-- rows without their lookup keys (placeholder frames) must stay silent, not error
menu = openMenu("MENU_LFG_FRAME_SEARCH_ENTRY", nil, {})
check("menu lfg row without resultID adds nothing", #menu.buttons == 0 and menu.queued == 0)
menu = openMenu("MENU_LFG_FRAME_SEARCH_ENTRY", nil, nil)
check("menu lfg without an owner adds nothing", #menu.buttons == 0 and menu.queued == 0)

local applicantRow = { applicantID = 4 }
local function applicantOwner(memberIdx)
	return { memberIdx = memberIdx, GetParent = function() return applicantRow end }
end
openMenu("MENU_LFG_FRAME_MEMBER_APPLY", nil, applicantOwner(2))
eq("menu lfg applicant links from the row", capturedUrl,
	"https://seramate.com/eu/Tarren%20Mill/Applicant")

menu = openMenu("MENU_LFG_FRAME_MEMBER_APPLY", nil, applicantOwner(nil))
check("menu lfg applicant without memberIdx adds nothing", #menu.buttons == 0 and menu.queued == 0)

-- the applicant name can arrive secret like every other client string
_G.C_LFGList.GetApplicantMemberInfo = function() return SECRET_NAME end
menu = openMenu("MENU_LFG_FRAME_MEMBER_APPLY", nil, applicantOwner(2))
check("menu lfg secret applicant adds nothing", #menu.buttons == 0 and menu.queued == 0)

useSecrets(false)
ns.Util.profileUrl = realProfileUrl

-- ---- Copy popup: the persistent Name-Server / Seramate Link switch ---------------
menu = openMenu("MENU_UNIT_PLAYER", { unit = "target", name = "Barplayer", surname = "Azjol-Nerub" })
local copyPopup = framesByName.SeramateCopyFrame
eq("menu label defaults to the link", menu.buttons[1].text, "Copy Profile Link")
eq("copy popup opens on the link by default", copyPopup.editBox.shownText,
	"https://seramate.com/eu/Azjol-Nerub/Barplayer")
check("copy popup checks the link radio by default",
	copyPopup.formatButtons.link.checked == true and copyPopup.formatButtons.name.checked == false)

copyPopup.formatButtons.name.scripts.OnClick()
eq("copy switch shows the name-server", copyPopup.editBox.shownText, "Barplayer-AzjolNerub")
eq("copy switch persists the choice", ns.Settings.copyFormat(), "name")
check("copy switch checks only the chosen radio",
	copyPopup.formatButtons.name.checked == true and copyPopup.formatButtons.link.checked == false)
-- clicking the already-chosen radio: the client toggles a CheckButton off before OnClick runs
copyPopup.formatButtons.name.checked = false
copyPopup.formatButtons.name.scripts.OnClick()
check("copy re-click keeps the chosen radio checked", copyPopup.formatButtons.name.checked == true)

menu = openMenu("MENU_UNIT_PLAYER", { unit = "target", name = "", surname = "" })
eq("menu label follows the saved format", menu.buttons[1].text, "Copy Name-Server")
eq("copy popup reopens on the saved format", copyPopup.editBox.shownText, "Fooplayer-TarrenMill")

-- the reported bug: a party member from another realm came out on our own realm, because
-- 12.1.7 hands the realm over as `surname` and the menu still read `server`
openMenu("MENU_UNIT_PARTY", { which = "PARTY", unit = "party1", name = "Partyguy", surname = "Ravencrest" })
eq("copy name-server keeps a party member's realm", copyPopup.editBox.shownText, "Partyguy-Ravencrest")

-- a localized realm: Name-Server keeps the client's spelling, only the URL is canonicalized
openMenu("MENU_UNIT_BN_FRIEND", bnetContext("BN_FRIEND", "Bnetguy", "Свежеватель Душ"))
eq("copy name-server keeps a localized realm", copyPopup.editBox.shownText, "Bnetguy-СвежевательДуш")
copyPopup.formatButtons.link.scripts.OnClick()
eq("copy link canonicalizes a localized realm", copyPopup.editBox.shownText,
	"https://seramate.com/eu/Soulflayer/Bnetguy")
eq("copy switch back persists the link", ns.Settings.copyFormat(), "link")
SeramateSettings.copyFormat = nil

-- ---- summary -----------------------------------------------------------------
print(string.format("\n%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
