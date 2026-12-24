-- One reader per grouped refresh. Only classify whole physical rows. The caller
-- owns the request, prompts, interruptions, parsing and display decisions.
local Skills = require("skill_sort")
local Parser = require("command_parser")
local Hunt = require("hunt")
local Reports = {}
Reports.__index = Reports

local RELIGION, SPELLS, MAGICK = "info religion", "info runespells", "info magick"
local order = {skill=1, tac=2, stat=3, inventory=4, delay=5, info=6,
               [RELIGION]=7, [SPELLS]=8, [MAGICK]=9}

function Reports.new()
  return setmetatable({}, Reports)
end

local function words(list)
  local set = {}
  for word in list:gmatch("%S+") do set[word] = true end
  return set
end

local function rankHeading(s)
  if s == "Standing in this rank is:" or s == "Standing in this rank are:" then return true end
  local where, distance, verb = s:match("^Standing (.-) at (%d+) UDs?, (%a+):$")
  return (where == "in front of you" or where == "behind you")
    and tonumber(distance) >= 1 and tonumber(distance) <= 999 and (verb == "is" or verb == "are")
end

-- A single character name is ambiguous. Only accept it in the first
-- roster slot under the current-rank heading. Distant NPCs
-- and wrapped lists need independent evidence beyond a capital letter.
local commands = words([[skill skills tac stat status inv inventory delay info religion runespells magick
  look say tell attack cast get drop wear wield quit help time who north south east west up down]])
local creatures = words("target guard hound statue torturer wolf rat orc ork goblin")
local function occupant(name, allowName)
  -- Invisible characters have one trailing asterisk in a TAC roster.
  if allowName then name = name:gsub("^(%u[%l'%-]+)%*$", "%1") end
  if #name > 64 or commands[name:lower():match("^%S+")] or name:match("^You ") then return false end
  if allowName and name:match("^%u[%l'%-]+$") then return true end
  -- A single unknown occupant leaves the whole row visible. Match exact
  -- hunting labels and TAC-only sightings, never arbitrary lowercase phrases.
  if Hunt.isKnownCreature(name) or name == "grumpy troll" or name == "demonic possessed gopher" then return true end
  if creatures[name] or name:match("^An? [%l'%-]+$") then return true end
  return name:match("^[%a'%-]+ [%l '%-]+$") and creatures[name:match("(%l+)$")]
end

local function roster(self, s, _, padded)
  local current = self.part == "current"
  if (not current and self.part ~= "roster") or #s > 512 then return false end
  local names = padded:gsub("  +", ", "):gsub(" and ", ", ")
  local list = names:find(",", 1, true)
  if list then names = names:gsub("%.$", "") end
  if names:find(",[^ ]") or names:sub(1,1) == "," then return false end
  local tail = names:match(", ([^,]+)$")
  local wrap
  local first = true
  for name in names:gmatch("[^,]+") do
    name = name:gsub("^ ", "")
    if self.wrap and first then
      if name ~= self.wrap then return false end
    elseif not occupant(name, list or current) then
      -- Only a repeated name proves that a final partial label is a wrap.
      if name ~= tail or not wrap then return false end
    end
    if tail and name:sub(1,#tail+1) == tail.." " then wrap = name:sub(#tail+2) end
    first = false
  end
  if first then return false end
  self.wrap = wrap
  self.part = (wrap or names:sub(-1) == ",") and "roster" or "rankEnd"
  return true
end

local function combatRow(s)
  if s:match("^Body Armor: %d+%%%.$") then return true end
  local tail = s:match("^OR: %d+ DR: %d+(.*)$")
  if not tail then return false end
  if tail == "" then return true end
  return tail:match("^ Move Rate: %d+/%d+ UDs Dam Bonus: [%w+%-]+/[%w+%-]+ Stance: %a+$")
end

-- STAT has no weights. Require an indented equipment noun phrase so
-- incidental sentences such as NPC actions do not become equipment.
local gear = words([[armor armour mail helm helmet shield sash robes robe dress pants shirt cloak boots shoes
  sandals tabard belt gloves gauntlets pack backpack bag pouch sack sheath ring necklace amulet bracers
  torch lantern boomerang blade sword axe club spear mace dagger dart staff cudgel hammer lance bow
  crossbow blowgun arrow whip pan wand buckler tunic trousers cap hat slippers quiver knife]])
local function equipment(s)
  local item = s:match("^An? (.+)%.$") or s:match("^Some (.+)%.$")
  if not item or not item:match("^[%a][%w '%-]*$") then return false end
  item = item:gsub(" of [%u][%a'%- ]*$", "")
  return gear[item:match("(%a+)$")] and not item:match(" %a+s an? ")
    and not item:match(" %a+s the ") and not item:match(" %a+s its ")
end

local function status(self, s, indented)
  if s == "::: Equipment Readied :::" then self.part = "equipment"; return true end
  if s == "You have no equipment readied." then self.part = "statEnd"; return true end
  if self.part == "equipment" then return indented and equipment(s) end
  if self.part == "statEnd" then return false end
  if s == "Martial disciplines studied:" then self.part = "disciplines"; return true end
  return (self.part == "disciplines" and s == "brawling.")
    or s == "You are seated." or s == "You are lying down." or s == "You are standing." or s == "You are sitting."
    or s == "You are in the center of the area!"
    or s:match("^You are towards the front of the area at %d+ UDs? from center!$")
    or s:match("^You are towards the back of the area at %d+ UDs? from center!$")
    or s:match("^You are still protected by the %d+ hour novice protection%.$")
    or s:match("^Your martial art belt ranking is: [%w ]+%.$")
    or s:match("^It has been %d+ [%d%a, ]-secs? since your last dose of the drug%.$")
end

local function inventory(self, s, indented)
  if self.part == "total" then return false end
  if s:match("^Your inventory totals %d+%.?%d* lbs?%.$") then self.part = "total"; return true end
  if s:match("^You have %d+ silver pieces? and %d+ gold pieces?%.$")
      or s:match("^You are carrying a total net worth of %d+ silver%.$")
      or s:match("^This gives you a total net worth of %d+ silver%.$") then
    self.part = "money"
    return true
  end
  if self.part == "money" then return false end
  if s == "None." then return true end
  local item, location = s:match("^(.-) %[%d+%.?%d* lbs?%](.*)$")
  if not item then return false end
  if location ~= "" and location ~= "." then
    if #location > 83 or not location:match("^ %b()$") or not location:find("%a") then return false end
  end
  if item:sub(1,1) == "[" then
    return item:match('^%[ ?%d+%] "[^"]+"$') or item:match('^%[ ?%d+%] "[^"]+" %b()$')
  end
  return indented and item:match("^[%a][%w '%-,/]+$")
end

local function delay(s)
  if s == "You may act at any time!" then return true end
  local n = s:match("^You have (%d+) second%(s%) remaining!$") or s:match("^You have (%d+) seconds? remaining!$")
  return n and tonumber(n) <= 86400
end

local conditions = {
  "You are hidden.", "You are invisible.", "You are standing.", "You are sitting.", "You are seated.", "You are lying down.", "You are hungry.",
  "You are ravenous.", "You are starving.", "You are satiated.", "You are thirsty.",
  "You are parched.", "You are dehydrated.", "Your thirst is quenched.",
}

-- Keep only an unfinished, recognized phrase, never a biography or transcript.
local function conditionTail(s)
  while s ~= "" do
    local rest
    for _,phrase in ipairs(conditions) do
      if s == phrase then return "" end
      if phrase:sub(1,#s+1) == s.." " then return s.." " end
      if s:sub(1,#phrase+1) == phrase.." " then rest = s:sub(#phrase+2); break end
    end
    if not rest then return nil end
    s = rest
  end
  return ""
end

local function measurements(s)
  local tail = s:match([[^You are %d+'%d+" and weigh %d+%.?%d* lbs?%.(.*)$]])
  if tail then return conditionTail(tail:gsub("^ ", "")) end
end

local function biography(s)
  local race = s:match("^You are [%a '%-]+, [%a '%-]+ %d+ year old %a+ %a+ (.+)$")
  if not race then return end
  if race:match("^%d+%a+ stage$") then return "race" end
  local tail = race:match("^[%w '%-]+%.(.*)$")
  if tail == "" then return "height" end
  if tail then
    local wrap = measurements(tail:sub(2))
    if wrap then return "conditions", wrap end
  end
end

local number = "%d+%.?%d*"
local pair = number.." of "..number
local function vitals(s)
  local rest = s:match("^HP: "..pair.." Ftg: "..pair.."(.*)$")
  if not rest then return false end
  rest = rest:gsub("^ Psi: "..pair, ""):gsub("^ Web: "..pair, "")
  return rest == "" or rest:match("^ Carry: "..pair.." lbs?%.$")
end

local headers = {"str int wis dex agi con cha wil pre per luk", "str int wis dex agi con cha wil voi per app"}
local ranks = words("awful poor low aver fair good great excel super superb godly")
local function attributes(s)
  for _,header in ipairs(headers) do
    if s == header.." mp" then return "ranks", 12 end
    if s == header then return "ranks", 11 end
    if header:sub(1,#s+1) == s.." " then return "attributes", s.." " end
  end
end

local function info(self, s)
  local part = self.part
  if s == "Use: INFO <subject> for more info." then self.part = "help"; return true end
  if part == "help" and s:match("^%(Valid subjects: RELIGION, [A-Z, ]+%)?$") then
    self.part = s:sub(-1) == "," and "subjects" or "infoEnd"
    return true
  end
  if part == "subjects" and s == "PSIONICS)" then self.part = "infoEnd"; return true end
  if part == "race" and s:match("^%a+%. You are ") then s = s:gsub("^%a+%. ", ""); part = "height" end
  if part == "height" or part == "conditions" then
    local wrap
    if part == "height" then wrap = measurements(s) else wrap = conditionTail(self.wrap..s) end
    if wrap then self.part, self.wrap = "conditions", wrap; return true end
  end
  if part == "attributes" then
    local nextPart, wrap = attributes(self.wrap..s:lower())
    if nextPart then self.part, self.wrap = nextPart, wrap; return true end
  elseif part == "ranks" or part == "numbers" then
    if part == "ranks" and not self.columns and self.wrap == 11 and s:lower() == "mp" then
      self.wrap = 12
      return true
    end
    local count = 0
    for token in s:gmatch("%S+") do
      if part == "ranks" and not ranks[token:lower()] then return false end
      if part == "numbers" and (#token > 6 or not token:match("^%d+$")) then return false end
      count = count + 1
    end
    if count > self.wrap then return false end
    self.columns = self.columns or self.wrap
    -- A lone number does not establish a staff numeric row.
    if part == "numbers" and self.wrap == self.columns and count == 1 then return false end
    self.wrap = self.wrap - count
    if self.wrap == 0 then
      self.part = part == "ranks" and "numbers" or "infoEnd"
      self.wrap = self.columns
    end
    return true
  end
end

local function religion(self, s)
  if self.part == "alignment" then return false end
  if s:match("^You are [%a %-]+ within your %a+ alignment%.$") then self.part = "alignment"; return true end
  return s:match("^You have earned %d+ favors?%.$")
end

local function corridors(self, s)
  if self.part == "title" then
    if s == "None." then self.part = "empty"; return true end
    if s == "Corridor Name Name Al #cast" then self.part = "columns"; return true end
  elseif self.part == "columns" then
    local n, name, alias, casts = s:match("^(%d+) (%a[%w '%-]*) %( ?([%w_%-]+) ?%) ?%[%u%] (%d+)$")
    return n and #n <= 4 and tonumber(n) > 0 and #name <= 64 and #alias <= 32 and #casts <= 9
  end
end

-- The expanded lists appear on characters with more runes. Only match
-- complete vocabulary rows under their corresponding INFO MAGICK header.
local modifiers = words("small average large mighty heroic fast slow")
local shapes = words([[armor arrow aura ball bear being blast body bolt burst call carpet chant chi
  cloud cone curse dart disease dove drake eagle explosion feet fist food fury gate globe ground
  hand hands image jackal mace melody mist net paint pathway pillar protection rabbit ring shield
  sight skin song sphere spike spirit spray storm strike swarm sword tiger touch trap vulture wall
  weapon web whip word]])

local function elemental(s)
  s = s:gsub("life force %- ", "life-force - ")
  local column = "[%a][%a%-]* %- %d+ weaves? remain"
  return s:match("^"..column.."$") or s:match("^"..column.." "..column.."$")
end

local function magick(self, s, indented)
  local boundary = Parser.runeSectionBoundary(s)
  if boundary == "footer" then self.finished = true; return true end
  if boundary then self.part = boundary; return true end
  if self.part == "empty" then return false end
  if s == "None." then self.part = "empty"; return true end
  if self.part == "elements" then return elemental(s) end
  local labels = self.part == "modifiers" and modifiers or shapes
  if not indented and not s:find(" ", 1, true) then return false end
  for word in s:gmatch("%S+") do if not labels[word] then return false end end
  return true
end

-- Strong starts always take precedence over a previous section's continuation.
-- No prompt, blank, or complete set of earlier commands is required.
local function start(s)
  if s == "Skill Remain Level" then return "skill" end
  if rankHeading(s) then return "tac", s:match("^Standing in this rank ") and "current" or "roster" end
  if combatRow(s) then return "stat" end
  if s == "Items equipped:" or s == "Items carried:" then return "inventory" end
  if delay(s) then return "delay" end
  if vitals(s) then return "info", "vitals" end
  if s:lower():match("^str int ") then
    local part, wrap = attributes(s:lower())
    if part then return "info", part, wrap end
  end
  local part, wrap = biography(s)
  if part then return "info", part, wrap end
  if s == "You have not yet dedicated to a deity." or s:match("^You are an? [%a %-]+ follower of [%a '%-]+%.$") then
    return RELIGION
  end
  if s == "You have prepared the following corridors..." or s == "You have prepared the following corridors." then
    return SPELLS, "title"
  end
  if Parser.runeHeader(s) then return MAGICK, "elements" end
end

local function skill(_, s)
  local name = s:match("^%*? ?(%a[%a '/%-]*) %d+ %d+$")
  return name and Skills.skillId(name)
end

local rows = {
  skill=skill, tac=roster,
  stat=status, inventory=inventory, info=info,
  [RELIGION]=religion, [SPELLS]=corridors, [MAGICK]=magick,
}

function Reports:line(raw)
  if self.finished or type(raw) ~= "string" or #raw > 2048 then return nil, false end
  local plain = raw:gsub("\27%[[0-?]*[ -/]*[@-~]", ""):gsub("\7", ""):gsub("\r$", ""):gsub("\t", " ")
  if plain:find("[%z\1-\31\127]") then return nil, false end
  local padded = plain:match("^ *(.-) *$")
  if Parser.isPrompt(padded) then return nil, false end
  if padded == "" then return self.key, false end
  local s = padded:gsub(" +", " ")
  local key, part, wrap = start(s)
  if key then
    if self.key and order[key] < order[self.key] then return nil, false end
    self.key, self.part, self.wrap, self.columns = key, part, wrap, nil
  else
    local accept = rows[self.key]
    if not accept or not accept(self, s, plain:sub(1,1) == " ", padded) then return nil, false end
  end
  return self.key, self.finished == true
end

return Reports
