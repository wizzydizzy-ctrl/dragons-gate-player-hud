-- One reader per grouped refresh. Only classify whole physical rows. The caller
-- owns the request, prompts, interruptions, parsing and display decisions.
local Skills = require("skill_sort")
local Parser = require("command_parser")
local Hunt = require("hunt")
local Tactical = require("tactical")
local Reports = {}
Reports.__index = Reports

local RELIGION, SPELLS, LANGUAGES, MAGICK = "info religion", "info runespells", "info languages", "info magick"
local order = {skill=1, tac=2, stat=3, inventory=4, delay=5, info=6,
               [RELIGION]=7, [SPELLS]=8, [LANGUAGES]=9, time=10, [MAGICK]=11}

function Reports.new(character, players)
  local first = type(character) == "string" and character:match("^%s*(%S+)")
  local present = {}
  for _,player in ipairs(players or {}) do
    if type(player) == "table" and type(player.name) == "string" then present[player.name] = true end
  end
  return setmetatable({player=first ~= "Unknown" and first or nil, present=present}, Reports)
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

-- A bare capitalized word in a distant rank needs independent evidence.
local commands = words([[skill skills tac stat status inv inventory delay info religion runespells magick
  look say tell attack kill cast get drop wear wield quit help please time who north south east west up down
  send watch sense go come follow move approach retreat search open close set read use train raise shop buy
  sell give take drink eat sit stand hide score contact whisper ask walk run stop wait heal assist emote
  nod wave smile exit breakd put summon teleport goto]])
local speech = words([[hello hey hi thanks sorry yes no please help i we he she you they me my your it
  is am are was were have has do does can could will would should just now here there says asks tells
  attacks hits misses swings stands arrives leaves]])
local placeholders = words("someone something somebody nobody none unknown")
local creatures = words("target guard hound statue torturer wolf rat orc ork goblin")
-- Additional full labels seen in TAC. Do not treat any phrase ending in
-- "presence" or "wight" as a creature.
local tacticalLabels = {
  ["grumpy troll"]=true, ["demonic possessed gopher"]=true,
  wight=true, ["vengeful presence"]=true,
  ["chaotic petrified tree dryad"]=true, ["enticing forest siren"]=true,
}
-- A single star marks an invisible player. Names can contain internal
-- capitals and punctuation, but all-caps command echoes are not names.
local function playerName(label)
  local name = label:match("^(%u[%a'%-]+)%*?$")
  if name and name:find("%l") and not name:find("['%-]$") then return name end
end

local function occupant(name, player, confirmed)
  if #name > 64 then return false end
  if confirmed then return true end
  if commands[(player or name):lower():match("^%S+")] or name:match("^You ") then return false end
  if player then return player == "You" or not speech[player:lower()] end
  -- Confirmed names can still be matched across interleaved prompts.
  if Hunt.isKnownCreature(name) or tacticalLabels[name] then return true end
  if creatures[name] or name:match("^An? [%l'%-]+$") then return true end
  return name:match("^[%a'%-]+ [%l '%-]+$") and creatures[name:match("(%l+)$")]
end

-- New NPCs do not need to appear in the hunting table. Only infer plain
-- labels inside one rank, never a sentence, action, or an echoed command.
local function npcLabel(name)
  if #name < 3 or #name > 64 then return false end
  local count = 0
  for word in name:gmatch("%S+") do
    if not word:match("^%l[%l'%-]*$") or word:match("['%-]$") or word:find("['%-]['%-]")
        or speech[word] or (count == 0 and (#word < 2 or commands[word])) then return false end
    count = count + 1
  end
  return count > 0 and count <= 8
end

function Reports:rankBoundary()
  if self.key ~= "tac" then return end
  self.inRank, self.quoted, self.ownRank = nil, nil, nil
  if self.wrap then self.wrap, self.part = nil, "rankEnd" end
end

function Reports:promptBoundary()
  self:rankBoundary()
  if self.key==LANGUAGES and self.hasRows then self.part="languageEnd" end
  self.itemList = nil
end

local function roster(self, s, _, padded)
  local current = self.part == "current"
  if not current and self.part ~= "roster" then return false end
  -- Keep every fragment of interleaved quoted chat visible.
  local _, quotes = s:gsub('"', '')
  if quotes % 2 == 1 then self.quoted = not self.quoted end
  if self.quoted or quotes > 0 then return false end
  local names = padded:gsub("  +", ", "):gsub(" and ", ", ")
  local list = names:find(",", 1, true)
  -- Mudlet can pass an entire crowded rank before wrapping it for display.
  -- Keep the 512-byte fallback outside an open list. Reports:line and the
  -- sidebar both cap raw rows at 2048 bytes. Still validate every occupant.
  if #s > 512 and not (self.inRank and list) then return false end
  if list then names = names:gsub("%.$", "") end
  if names:find(",[^ ]") or names:sub(1,1) == "," then return false end
  -- Only infer labels in an open rank. A current-rank list needs our
  -- character (or You). Distant ranks and wraps have their own anchor.
  local infer = self.inRank and not padded:find(".", 1, true) and not padded:find("  ", 1, true)
  local anchored, inferred = not current, false
  local tail = names:match(", ([^,]+)$")
  local wrap
  local count = 0
  for name in names:gmatch("[^,]+") do
    count = count + 1
    if count > Tactical.MAX_ENTRIES then return false end
    name = name:gsub("^ ", "")
    -- Creatures can carry the same trailing star as players. Validate
    -- the bare label only in an open rank. Keep the original for wraps
    -- and the sidebar so marked and unmarked creatures stay distinct.
    local label = self.inRank and name:match("^(.+%l)%*$") or name
    local player = playerName(name)
    local confirmed = player and (player == self.player or self.present[player])
    if player and (not self.player or player == self.player or player == "You") then anchored = true end
    -- Room.Players can omit someone who arrived after us. A completed
    -- roster containing us also anchors a lone name under a rear heading.
    local solo = self.ownRank and player and not placeholders[player:lower()]
    if self.wrap and count == 1 then
      if name ~= self.wrap then return false end
    elseif not occupant(label, (list or current or solo) and player, confirmed) and not (name == tail and wrap) then
      if not infer or not npcLabel(label) then return false end
      inferred = true
    end
    -- Only a repeated name proves that a final partial label is a wrap.
    if tail and name:sub(1,#tail+1) == tail.." " then wrap = name:sub(#tail+2) end
  end
  if count == 0 or (inferred and not anchored) then return false end
  if current then self.ownRank = self.inRank and self.player and anchored end
  self.wrap = wrap
  self.part = (wrap or names:sub(-1) == ",") and "roster" or "rankEnd"
  return true
end

local function combatRow(s)
  if s:match("^Body Armor: %d+%%%.$") then return true end
  if s:match("^OR: %d+ DR: %d+$") then return true end
  local stance = s:match("^OR: %d+ DR: %d+ Move Rate: %d+/%d+ UDs Dam Bonus: [%w+%-]+/[%w+%-]+ Stance: ?(%S*)$")
    or s:match("^Stance: (%S+)$")
  if stance == "" then return true, "stance" end
  return Parser.stanceToken(stance)
end

-- The game omits zero units, including seconds. Require a complete
-- descending interval inside STATUS, never just a mention in chat.
local units = {day=4, hr=3, hour=3, min=2, minute=2, sec=1, second=1}
local function statusInterval(s)
  local time = s:match("^It has been (.+) since your last dose of the drug%.$")
    or s:match("^You last fed (.+) ago%.$")
  if not time then return false end
  local previous = 5
  while true do
    local unit, rest = time:match("^%d+ (%a+)(.*)$")
    local order = unit and units[(unit:gsub("s$", ""))]
    if not order or order >= previous then return false end
    if rest == "" then return true end
    if rest:sub(1,2) ~= ", " then return false end
    time, previous = rest:sub(3), order
  end
end

local function status(self, s, indented, _, listRow)
  if self.part == "stance" then
    self.part = nil
    if Parser.stanceToken(s) == "Berserk" then return true end
  end
  if s == "::: Equipment Readied :::" then self.part, self.itemList = "equipment", true; return true end
  if s == "You have no equipment readied." then self.part = "statEnd"; return true end
  if self.part == "equipment" then return Parser.isReadiedEquipment(s, indented, listRow and self.itemList) end
  if self.part == "statEnd" then return false end
  if s == "Martial disciplines studied:" then self.part = "disciplines"; return true end
  return (self.part == "disciplines" and s == "brawling.")
    or s == "You are seated." or s == "You are lying down." or s == "You are standing." or s == "You are sitting."
    or s == "You are in the center of the area!"
    or s:match("^You are towards the front of the area at %d+ UDs? from center!$")
    or s:match("^You are towards the back of the area at %d+ UDs? from center!$")
    or s:match("^You are still protected by the %d+ hour novice protection%.$")
    or s:match("^Your martial art belt ranking is: [%w ]+%.$")
    or statusInterval(s)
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
  "You are disguised. (See INFO DISGUISE.)",
  "You are hidden.", "You are invisible.", "You are standing.", "You are sitting.", "You are seated.", "You are lying down.", "You are hungry.",
  "You are ravenous.", "You are starving.", "You are satiated.", "You are thirsty.",
  "You are parched.", "You are dehydrated.", "Your thirst is quenched.",
}

-- Keep only an unfinished, recognized phrase, never a biography or transcript.
local function conditionTail(s,attached)
  while s ~= "" do
    -- These are gameplay alerts unless the biography shares the line
    -- or has already supplied the beginning of the phrase.
    if attached and (s=="You are dead." or s=="You are unconscious." or s=="You are immobilized.") then return "" end
    local rest
    local altitude=s:match("^You are currently (%d+)")
    if s=="You are currently" then return s.." " end
    if altitude and #altitude<=5 then
      local phrase="You are currently "..altitude..(altitude=="1" and " foot" or " feet").." above the ground."
      if s==phrase then return "" end
      if phrase:sub(1,#s+1)==s.." " then return s.." " end
      if s:sub(1,#phrase+1)==phrase.." " then rest=s:sub(#phrase+2) end
    end
    for _,phrase in ipairs(conditions) do
      if s == phrase then return "" end
      if phrase:sub(1,#s+1) == s.." " then return s.." " end
      if s:sub(1,#phrase+1) == phrase.." " then rest = s:sub(#phrase+2); break end
    end
    if not rest then return nil end
    -- A second condition on this same row is part of the description.
    s,attached = rest,true
  end
  return ""
end

-- A narrow display can break a biography at any space in the measurements.
-- Keep just the validated fragment and require a matching continuation.
local function measurements(s)
  local tail = s:match([[^You are %d+'%d+" and weigh %d+%.?%d* lbs?%.(.*)$]])
  if tail then
    local wrap=conditionTail(tail:gsub("^ ", ""),true)
    if wrap then return "conditions",wrap end
  elseif s=="" or s=="You" or s=="You are" then
    return "height",s=="" and "" or s.." "
  else
    local rest=s:match([[^You are %d+'%d+"(.*)$]])
    if rest=="" or rest==" and" or rest==" and weigh" or rest and rest:match("^ and weigh %d+%.?%d*$") then
      return "height",s.." "
    end
  end
end

-- Allow commas only in the stage/race field, including at a line wrap.
-- Keep the original wording for INFO instead of normalizing a particular stage.
local raceLabel = "^[%w][%w '%-,]*"
local function raceAndHeight(race)
  local tail=race:match(raceLabel.."%.(.*)$")
  if tail then return measurements((tail:gsub("^ ",""))) end
  if #race<=64 and race:match(raceLabel.."$") then return "race",race.." " end
end

local function ageAndRace(age)
  local race=age:match("^%d+ year old %a+ %a+ (.+)$")
  if race then return raceAndHeight(race) end
  if #age<=48 and (age:match("^%d+ year$") or age:match("^%d+ year old$")
      or age:match("^%d+ year old %a+$") or age:match("^%d+ year old %a+ %a+$")) then
    return "age",age.." "
  end
end

local function biography(s)
  local age=s:match("^You are [%a '%-]+, [%a '%-]+ (%d+ year.*)$")
  if age then return ageAndRace(age) end
  -- Small windows can wrap just before "bodied", the age or "year".
  -- Require the full build prefix and retain only its unfinished suffix.
  local body=s:match("^You are [%a '%-]+, an? [%a '%-]+ boned and (.+)$")
  if body and #body<=48 and (body:match("^[%a' %-]+$") or body:match("^[%a' %-]+ bodied %d+$")) then
    return "body",body.." "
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
    self.infoFooter = s:sub(-1) == ")"
    self.part = s:sub(-1) == "," and "subjects" or "infoEnd"
    return true
  end
  if part == "subjects" and s == "PSIONICS)" then self.part = "infoEnd"; self.infoFooter = true; return true end
  if part=="body" then
    local age=(self.wrap..s):match("^[%a '%-]+ bodied (%d+ year.*)$")
    if not age then return false end
    local nextPart,wrap=ageAndRace(age)
    if nextPart then self.part,self.wrap=nextPart,wrap; return true end
  elseif part=="age" or part=="race" or part=="height" then
    -- A continued race ends with a proper name. A combat sentence or
    -- command after a truncated header must stay visible.
    if part~="height" and not s:find("%u[%a'%-]*%.") then
      -- Long clerical titles can take another line to reach the order name.
      if not s:match(" Cleric of the Order of the$") then return false end
    end
    local parse=part=="age" and ageAndRace or part=="race" and raceAndHeight or measurements
    local nextPart,wrap=parse(self.wrap..s)
    if nextPart then self.part,self.wrap=nextPart,wrap; return true end
  elseif part=="conditions" then
    local wrap=conditionTail(self.wrap..s,self.wrap~="")
    if wrap then self.wrap=wrap; return true end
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

-- Only consume the indented columns under this report's own list heading.
-- Never treat a lone name, another language in chat, or prose as a report.
local function languages(self, s, _, padded, listRow)
  if self.part=="currentLanguage" and s=="Known languages:" then
    self.part="languageList"
    return true
  end
  if self.part~="languageList" or not listRow then return false end
  local count=0
  for name in padded:gsub("  +","\t"):gmatch("[^\t]+") do
    if #name>32 or not name:match("^%u[%a'%-]*$") then return false end
    count=count+1
  end
  if count==0 or count>6 then return false end
  if count==1 and not self.hasRows and s~=self.language then return false end
  self.hasRows=true
  return true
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
  cloud cone curse dart disease dove drake eagle essence explosion feet fist food fury gate globe ground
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
  if self.part == "elements" then
    -- Keep explicit emptiness distinct from a missing or unreadable list.
    -- Pass contradictory rows to the validator, never silently drop them.
    if s == "None." or elemental(s) then self.sawElements = true; return true end
    if s:match("^[%a][%a %-]* %- .*weaves?") then self.badElement = true end
    return false
  end
  if self.part == "empty" then return false end
  if s == "None." then self.part = "empty"; return true end
  local labels = self.part == "modifiers" and modifiers or shapes
  if not indented and not s:find(" ", 1, true) then return false end
  for word in s:gmatch("%S+") do if not labels[word] then return false end end
  return true
end

local function timeRow(self,s)
  if self.part~="session" and Parser.timeFooter(s) then
    self.part="session"
    return true
  end
  return false
end

-- Strong starts always take precedence over a previous section's continuation.
-- No prompt, blank, or complete set of earlier commands is required.
local function start(s)
  if s == "Skill Remain Level" then return "skill" end
  if rankHeading(s) then return "tac", s:match("^Standing in this rank ") and "current" or "roster" end
  local combat, continuation = combatRow(s)
  if combat then return "stat", continuation end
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
  if s:match("^Current language:") and Parser.languageLine(s) then return LANGUAGES, "currentLanguage" end
  if s == "You have prepared the following corridors..." or s == "You have prepared the following corridors." then
    return SPELLS, "title"
  end
  if s:find("^Server local time is: ") or s:find("^Current time is: ") then
    if s:match("is: %a%a%a %a%a%a %d%d? %d%d?:%d%d:%d%d %d%d%d%d %a+%.$")
        or s:match("is: %a%a%a %a%a%a %d%d? %d%d?:%d%d:%d%d %d%d%d%d %(%a+%)%.$") then
      return "time","server"
    end
  elseif (s:find("^Today is the ") or s:find("^It is now ")) and Parser.gameTimeLine(s) then
    return "time","world"
  end
  if Parser.runeHeader(s) then return MAGICK, "elements" end
end

local function skill(_, s)
  local name = s:match("^%*? ?(%a[%a '/%-]*) %d+ %d+$")
  return name and Skills.skillId(name)
end

local rows = {
  skill=skill, tac=roster, time=timeRow,
  stat=status, inventory=inventory, info=info,
  [RELIGION]=religion, [SPELLS]=corridors, [LANGUAGES]=languages, [MAGICK]=magick,
}

-- Optional end markers for periodic groups without an INFO MAGICK footer.
-- A blank inside a roster, equipment list or corridor heading is not an end.
function Reports:ended(blank)
  return self.key == "delay" or self.part == "session" or self.part == "total" or self.part == "alignment"
    or (self.key == "info" and self.infoFooter)
    or (blank and (self.part == "empty" and self.key == SPELLS or self.hasRows))
end

function Reports:line(raw, wanted)
  if self.finished or type(raw) ~= "string" or #raw > 2048 then return nil, false end
  local plain = raw:gsub("\27%[[0-?]*[ -/]*[@-~]", ""):gsub("\7", ""):gsub("\r$", ""):gsub("\t", " ")
  if plain:find("[%z\1-\31\127]") then return nil, false end
  local padded = plain:match("^ *(.-) *$")
  if self.key==LANGUAGES and self.hasRows and padded=="" then self.part="languageEnd" end
  if padded == "" then self:rankBoundary()
  elseif padded:match("^>") or padded:match("^%[%d+%].-ftg%s*>")
      or padded:match("^%[[^%]]+%]$") then self:promptBoundary() end
  if Parser.isPrompt(padded) then return nil, false end
  if padded == "" then
    if self.foreign then return nil, false end
    return self.key, false
  end
  local s = padded:gsub(" +", " ")
  local key, part, wrap = start(s)
  if key then
    -- An omitted report owns neither a prompt nor the previous report's
    -- continuation rows. Do not advance the requested sequence past it.
    if wanted and not wanted[key] then self.foreign = true; return nil, false end
    if self.key and order[key] < order[self.key] then
      if wanted then self.foreign = true end
      return nil, false
    end
    -- One ordered group can contain only one inventory. A new list before
    -- the next heading belongs to another request, even with no prompt.
    if wanted and key=="inventory" then
      if self.inventoryHeader and (self.inventoryHeader=="Items carried:" or self.part=="total"
          or s=="Items equipped:") then
        self.foreign=true
        return nil, false
      end
      self.inventoryHeader=s
    end
    if self.ownRank and (self.part ~= "rankEnd" or not s:match("^Standing behind you ")) then self.ownRank = nil end
    self.foreign, self.hasRows = nil, nil
    if key==LANGUAGES then self.language=Parser.languageLine(s) end
    self.key, self.part, self.wrap, self.columns = key, part, wrap, nil
    self.inRank, self.quoted, self.itemList = key == "tac", nil, nil
  else
    local accept = not self.foreign and rows[self.key]
    if not accept or not accept(self, s, plain:sub(1,1) == " ", padded, plain:sub(1,2) == "  ") then return nil, false end
    if self.key == "skill" or (self.key == SPELLS and s:match("^%d")) then self.hasRows = true end
  end
  return self.key, self.finished == true
end

return Reports
