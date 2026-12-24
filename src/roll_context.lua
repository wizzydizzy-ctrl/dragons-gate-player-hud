-- Keep the creator context outside the roller's per-run state.
local Context = {}
Context.__index = Context

-- Share roll_history's vocabulary. Prefer the creator's joined spelling for
-- both forms of a class, even when "runemage" is also a separate style.
local races, classes = {}, {assassin="Assassin"}
for _, entry in ipairs(require("color_styles").entries()) do
  if entry.kind == "races" then
    races[entry.name] = entry.label:gsub("%-%u", string.lower)
  elseif entry.kind == "classes" then
    local joined = entry.name:gsub(" ", "")
    if joined ~= entry.name or not classes[joined] then
      local label = entry.label:gsub(" ", "")
      classes[entry.name], classes[joined] = label, label
    end
  end
end

local function known(value, labels)
  if type(value) ~= "string" or #value > 40 or not value:match("^[A-Za-z '%-]+$") then return nil end
  local key = value:lower():gsub("^ +", ""):gsub(" +$", ""):gsub(" +", " ")
  return labels[key]
end

-- The same race has different numbers on different menus. Only the selected
-- race is echoed as "Race: description" without a number or a PVP marker.
local raceDescriptions = {
  Anthian = "A race of flying humanoids",
  Arachnian = "A giant spider-like race",
  ["Drag-al"] = "Wise-cracking, miniature dragons",
  Dragon = "A race of flying reptiles",
  ["Fir Elf"] = "Elves that live in the forest",
  ["San Elf"] = "Elves that worship the forces of chaos",
  ["Usil Elf"] = "Elves that worship knowledge",
  Frontacian = "A race of runemasters",
  Flerian = "A small, dexterous little race",
  ["Go-blin-al"] = "A small, evil little race of tricksters",
  Hithual = "A warlike race of mountain dwellers",
  Human = "What you see when you look in a mirror",
  Leuian = "An upright, feline race bred for killing",
  Monitanian = "A race of humanoid-reptiles",
  ["Oog-ra"] = "Super strong, very dumb, hairy warriors",
  Penthanian = "A crystalline race",
  Psycian = "A race with innate mental powers",
  Secian = "A small but friendly, helpful and kind race",
  Thugian = "Large, brutish & strong, but not very bright",
}
local ranks = {}
for score,label in ipairs(require("roll_rules").labels) do ranks[label] = score end
ranks.Average, ranks.Excellent, ranks.Super = ranks.Aver, ranks.Excel, ranks.Superb
local stats = {
  Strength="STR", Intelligence="INT", Wisdom="WIS", ["Manual Dexterity"]="DEX",
  Dexterity="DEX", Agility="AGI", Constitution="CON", Charisma="CHA", Will="WIL",
  Presence="PRE", Perception="PER", Luck="LUK", Voice="PRE", Appearance="LUK",
  ["Magick Power"]="MP",
}
local codes = {VOI="PRE", APP="LUK"}
for _, code in pairs(stats) do codes[code] = code end

-- Reject the entire list on an unknown or repeated stat. MP was retired,
-- so legacy output can contribute its remaining primes but never invent CON.
local function primes(text, separator, lookup)
  local result, seen = {}, {}
  for word in (text .. separator):gmatch("(.-)" .. separator) do
    local code = lookup[word]
    if not code or seen[code] then return nil end
    seen[code] = true
    if code ~= "MP" then result[#result+1] = code end
  end
  if #result > 0 then return table.concat(result, " ") end
end

function Context:reset()
  self.race, self.class, self.primes = nil, nil, ""
end

function Context.new()
  local self = setmetatable({}, Context)
  self:reset()
  return self
end

function Context:setBuild(race, class)
  race = known(race, races)
  if not race then return nil, "Unknown race. Use a race listed in the HUD." end
  class = known(class, classes)
  if not class then return nil, "Unknown class. Use a class listed in the HUD." end
  if self.class ~= class then self.primes = "" end
  self.race, self.class = race, class
  return true
end

-- Only these creator screens invalidate a selection. In particular, entering
-- Characteristics (step 7) must preserve the choices made before rr start.
local clearBuild = {
  ["Step 1 of 3 - Quick start"]=true, ["Step 2 of 3 - Sex"]=true,
  ["Step 3 of 3 - Review"]=true, ["Step 1 of 10 - Race"]=true,
  ["Step 8 of 10 - Appearance"]=true, ["Step 9 of 10 - Deity"]=true,
  ["Step 10 of 10 - Review"]=true,
}
local clearProfession = {
  ["Step 2 of 10 - Alignment"]=true, ["Step 3 of 10 - Sex"]=true,
  ["Step 4 of 10 - Profession"]=true,
}

local function creatorStep(line)
  local title = line:match("^┌─ (.-) ─.*┐$") or line
  return (title:gsub(" · ", " - "))
end

function Context:observe(line)
  if type(line) ~= "string" or #line > 512 then return end
  line = line:gsub("\27%[[%d;]*m", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if line:find("[\r\n]") then return end
  line = line:gsub("%s+", " ")

  local step = creatorStep(line)
  if clearBuild[step]
      or line == "│ Dragon's Gate Character Creator │" or line == "Dragon's Gate Character Creator"
      or line:match("^How would you like to begin %(1%-2%) %[1%] %? ?[12]?$")
      or line:match("^Race %(1%-%d+%) %? ?%d*$") then
    self:reset()
    return nil, "selection"
  end
  if clearProfession[step] or line:match("^Profession %(1%-%d+%) %? ?%d*$") then
    self.class, self.primes = nil, ""
    return nil, "selection"
  end

  -- The retired body roller's two-column header is distinct from in-game
  -- sheets with additional fields. Never capture the name or keep raw lines.
  local legacy = line:match("^Name : [%a'%- ]+ Race : ([%a%- ]+)$")
  if legacy then
    self:reset()
    self.race = known(legacy, races)
    return nil, "selection"
  end
  local race, description = line:match("^([%a%- ]+): (.+)$")
  if race and raceDescriptions[race] == description then
    self:reset()
    self.race = known(race, races)
    return nil, "selection"
  end

  local class, names = line:match("^([%a%- ]+) favors ([%a ]+, .+)%.$")
  local list, rank, potential
  if class then
    list = primes(names, ", ", stats)
  else
    -- The point-buy screen prefixes the same fit output with a potential bar.
    line, potential = line:gsub("^Potential %[[#.]+%] ", "")
    local values
    class, rank, values = line:match("^Fit for an? ([%a%- ]+): (%a+) primes: (.+)$")
    if not ranks[rank] then
      if line:match("^Fit for ") then return false, "fit" end
      return
    end
    list = primes(values, " ", codes)
  end
  class = known(class, classes)
  if class and list then
    self.class, self.primes = class, list
    -- A rank is an event for this line only. It never becomes build context.
    if not rank then return nil, "selection" end
    if potential > 0 then return nil, "assign" end
    return ranks[rank], "fit"
  end
  if rank then return false, "fit" end
end

return Context
