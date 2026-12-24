-- Passive Step 7 observer. All evidence belongs to this visit to the creator.
-- There is deliberately no adapter, outgoing input, history or timer here.
local Context = require("roll_context")
local Assign = {}
Assign.__index = Assign

local first = {"STR","INT","WIS","DEX","AGI","CON"}
local second = {"CHA","WIL","PRE","PER","LUK"}
local firstHeader, secondHeader = table.concat(first," "), table.concat(second," ")
local names = {Strength="STR", Intelligence="INT", Wisdom="WIS", ["Manual Dexterity"]="DEX",
  Dexterity="DEX", Agility="AGI", Constitution="CON", Charisma="CHA", Will="WIL",
  Presence="PRE", Perception="PER", Luck="LUK"}
local order, labels, ranks = {}, {"Awful","Poor","Low","Aver","Fair","Good","Great","Excel","Superb"}, {}
for _,row in ipairs({first,second}) do for _,stat in ipairs(row) do order[#order+1] = stat end end
for i,label in ipairs(labels) do ranks[label] = i end
ranks.Average, ranks.Excellent, ranks.Super = 4, 8, 9
local kinds = {"assign","pool","stats"}
local titles = {assign="Assign",pool="Roll and arrange",stats="Roll in place"}
local descriptions = {
  assign="(default) Build your characteristics from the ground up.",
  pool="Roll eleven values, place each one",
  stats="The classic way -- what the dice give, you keep",
}
local assignPrompt = "raise <stat> lower <stat> reset done ? help"
local rolling = {
  ["reroll done ? help"]="stats",
  ["<stat> <label> auto reset reroll done ? help"]="pool",
  ["<stat> <label> auto clear reroll done ? help"]="pool",
}

local function clean(line)
  if type(line) ~= "string" or #line > 512 then return end
  line = line:gsub("\27%[[%d;]*m",""):gsub("\r?\n?$",""):gsub("[ \t]+"," ")
  if line:find("[%z\1-\31\127]") then return end
  return (line:gsub("^ ",""):gsub(" $",""))
end

local steps = {"Race","Alignment","Sex","Profession","Player versus player","Body",
  "Characteristics","Appearance","Deity","Review"}
local quick = {"Quick start","Sex","Review"}
local function step(line)
  local title, border = line:match("^┌─ (.-) (─.-)┐$")
  if title and border:gsub("─","") ~= "" then return end
  title = (title or line):gsub(" · "," - ")
  local n, count, name = title:match("^Step (%d+) of (%d+) %- ([%a ]+)$")
  n = tonumber(n)
  if count == "10" and steps[n] == name then return n end
  if (count == "3" and quick[n] == name) or title == "Dragon's Gate Character Creator"
    or title == "│ Dragon's Gate Character Creator │" then return 0 end
end

local function menuRow(line)
  local n, text = line:match("^([123])%. (.+)$")
  if not n then return end
  local kind = kinds[tonumber(n)]
  local name = titles[kind]
  if text:sub(1,#name) ~= name then return end
  local rest = text:sub(#name+1)
  local reason = rest:match("^ %(([%a ]+)%)$")
  if reason == "under review" or reason == "unavailable" or reason == "not open to you" then
    return kind, false, reason
  end
  if rest == "" or rest == " "..descriptions[kind] or rest == " "..descriptions[kind].." (staff)"
    or (kind == "assign" and rest == " (default)") then return kind, true end
end

local function grades(line, row, values)
  local i = 0
  for word in line:gmatch("%S+") do
    i = i+1
    if not row[i] or not ranks[word] then return false end
    values[row[i]] = labels[ranks[word]]
  end
  return i == #row
end

local function potential(line)
  local bar, fit, primes = line:match("^Potential %[(#*%.*)%] Fit for an? [%a %-]+: (%a+) primes: ([A-Z ]+)$")
  if not bar or #bar ~= 16 or not ranks[fit] then return end
  local ctx = Context.new()
  ctx:observe(line)
  if not ctx.class or ctx.primes ~= primes then return end
  return {bar=bar,marks=#bar:match("^#*"),class=ctx.class,primes=primes,fit=labels[ranks[fit]]}
end

local function fresh()
  return {phase="idle",methods={},reasons={},stats={},lowest={},caps={},unspent=false}
end

function Assign.new()
  return setmetatable({state=fresh()}, Assign)
end

function Assign:reset()
  self.state, self.board, self.pending, self.choice = fresh(), nil, nil, nil
end

function Assign:isAssign()
  return self.state.phase == "assign" or self.state.phase == "confirm"
end

function Assign:availability(kind)
  return self.state.methods[kind], self.state.reasons[kind]
end

local function method(s, kind, available, reason)
  if s.methods[kind] == available and s.reasons[kind] == reason then return false end
  s.methods[kind], s.reasons[kind] = available, reason
  return true
end

local function clearGrades(s)
  s.stats, s.lowest, s.caps = {}, {}, {}
  s.last, s.capped, s.unaffordable = nil, nil, nil
  s.bar, s.marks, s.fit = nil, nil, nil
end

local function grade(s, code, label)
  s.stats[code] = label
  s.lowest[code] = math.min(s.lowest[code] or 9, ranks[label])
  if s.caps[code] and ranks[label] > ranks[s.caps[code]] then s.caps[code] = nil end
end

local function updateScreen(s, screen, values)
  local changed = s.phase ~= "assign" or s.bar ~= screen.bar or s.fit ~= screen.fit
    or s.class ~= screen.class or s.primes ~= screen.primes
  if s.class and (s.class ~= screen.class or s.primes ~= screen.primes) then
    clearGrades(s)
  end
  if s.bar ~= screen.bar then s.unaffordable = nil end
  if values then
    for code,label in pairs(values) do
      if s.stats[code] ~= label then
        changed, s.capped, s.unaffordable = true, nil, nil
        grade(s,code,label)
      end
    end
  end
  s.phase, s.unspent = "assign", false
  for key,value in pairs(screen) do s[key] = value end
  method(s,"assign",true)
  return changed
end

local function feedback(s, line)
  if line == "You still have potential unspent; it is lost once you move on." then
    s.unspent, s.phase = true, "confirm"
    return true
  end
  if line == "Everything is back at its floor." then
    clearGrades(s)
    return true
  end
  local code = names[line:match("^([%a ]+) is as high as it goes%.$")]
  if code and s.stats[code] then
    if s.capped == code and s.caps[code] == s.stats[code] then return false end
    s.caps[code], s.capped, s.unaffordable = s.stats[code], code, nil
    return true
  end
  code = names[line:match("^You can't stretch ([%a ]+) any further with what you have left%.$")]
  if code and s.stats[code] and s.unaffordable ~= code then
    s.unaffordable, s.capped = code, nil
    return true
  end
  local stat, before, after = line:match("^([A-Z][A-Z][A-Z]): (%a+) to (%a+)%.$")
  local a, b = ranks[before], ranks[after]
  if a and b and math.abs(a-b) == 1 and s.stats[stat] == labels[a] then
    s.last = {stat=stat,from=labels[a],to=labels[b]}
    s.capped, s.unaffordable = nil, nil
    grade(s,stat,labels[b])
    return true
  end
  return false
end

function Assign:observe(raw)
  if self.state.phase == "idle" and (type(raw) ~= "string" or #raw > 512 or not raw:find("Step",1,true)) then
    return false
  end
  local line = clean(raw)
  if not line then self.board, self.pending, self.choice = nil, nil, nil; return false end
  if line == "" then return false end
  local s, screenStep = self.state, step(line)
  if screenStep then
    self:reset()
    if screenStep == 7 then self.state.phase = "menu" end
    return screenStep == 7 or s.phase ~= "idle"
  end
  if s.phase == "idle" then return false end

  -- Only bind a denial to the immediately preceding, explicit menu choice.
  -- The displayed default on a bare prompt is not evidence of a selection.
  local choice, board, pending = self.choice, self.board, self.pending
  self.choice, self.board, self.pending = nil, nil, nil
  local kind, available, reason = menuRow(line)
  local selected = line:match("^Method %(1%-3%) %[1%] %? ?([123]?)$")
  if kind or selected then
    local reopened = s.phase ~= "menu"
    if reopened then
      -- Returning to the prompt within this step can omit the menu rows.
      local previous = s
      s = fresh()
      s.phase, s.methods, s.reasons = "menu", previous.methods, previous.reasons
      self.state = s
    end
    if kind then return method(s,kind,available,reason) or reopened end
    self.choice = kinds[tonumber(selected)] or "prompt"
    return reopened
  end
  if s.phase == "menu" then
    if choice == "prompt" then
      self.choice = kinds[tonumber(line:match("^> ?([123])$"))]
    elseif choice and line == "That method is not open to you!" then
      return method(s,choice,false,s.reasons[choice] or "not open to you")
    end
    local protocol = rolling[line]
    if protocol then
      s.phase = protocol
      method(s,protocol,true)
      return true
    end
  end
  if s.phase ~= "menu" and s.phase ~= "assign" then return false end

  -- Require the exact two rows followed by the Assign bar. A redraw after
  -- a refusal has just the bar and prompt. Never take grades from a pool.
  if line == firstHeader then
    self.board = {stage=1,values={}}
  elseif board and board.stage == 1 and grades(line,first,board.values) then
    board.stage, self.board = 2, board
  elseif board and board.stage == 2 and line == secondHeader then
    board.stage, self.board = 3, board
  elseif board and board.stage == 3 and grades(line,second,board.values) then
    board.stage, self.board = 4, board
  elseif line:match("^Potential %[%S+%] ") then
    local screen = potential(line)
    if not screen then return false end
    if board and board.stage == 4 then return updateScreen(s,screen,board.values) end
    if s.phase == "assign" then return updateScreen(s,screen) end
    self.pending = screen
  elseif pending and line == assignPrompt then
    return updateScreen(s,pending)
  elseif s.phase == "assign" then
    return feedback(s,line)
  end
  return false
end

local function suggestion(s)
  if s.phase ~= "assign" or not s.primes or not next(s.stats) then return end
  local primary, weakest, trade = {}
  for code in s.primes:gmatch("%u+") do
    primary[code] = true
    local grade = s.stats[code]
    if grade and grade ~= s.caps[code] and code ~= s.unaffordable and ranks[grade] < 9
      and (not weakest or ranks[grade] < ranks[s.stats[weakest]]) then weakest = code end
  end
  if s.unaffordable then
    -- A starting grade can be above Awful. Only suggest a trade when we
    -- have actually seen that non-prime lower on this build.
    for _,code in ipairs(order) do
      local grade = s.stats[code]
      if grade and not primary[code] and code ~= s.unaffordable and ranks[grade] > s.lowest[code]
        and (not trade or ranks[grade] > ranks[s.stats[trade]]) then trade = code end
    end
    if trade then return "Consider lowering "..trade.." to free potential." end
    return "Review non-prime grades before trading."
  end
  if weakest then return "Consider "..weakest.." ("..s.stats[weakest]..") first." end
  return "Review non-prime grades."
end

local function menuText(s)
  local offered, blocked = {}, {}
  for _,kind in ipairs(kinds) do
    if s.methods[kind] then offered[#offered+1] = titles[kind]
    elseif s.methods[kind] == false then blocked[#blocked+1] = titles[kind].." unavailable ("..s.reasons[kind]..")" end
  end
  if #offered > 0 then blocked[#blocked+1] = table.concat(offered," / ") end
  if #blocked > 0 then return table.concat(blocked," · ") end
end

local function changeText(s)
  local last = s.last
  if last then return last.stat.." "..last.from.." → "..last.to end
end

function Assign:notice()
  local s = self.state
  if s.phase == "menu" then return menuText(s) end
  if s.unspent then return "Assign · Unspent potential is lost when you move on." end
  if s.phase ~= "assign" then return nil end
  if not s.bar then return "Assign · Reset to starting grades." end
  local text = "Assign "..s.marks.."/16 marks · "
  if s.unaffordable then return text..s.unaffordable.." unaffordable · "..suggestion(s) end
  if s.capped and s.caps[s.capped] then text = text..s.capped.." cap "..s.caps[s.capped]
  else text = text..(changeText(s) or s.primes) end
  local hint = suggestion(s)
  return hint and text.." · "..hint or text
end

function Assign:lines()
  local s = self.state
  if s.phase == "menu" then return {menuText(s)} end
  if not self:isAssign() then return {} end
  if not s.bar then return {self:notice()} end
  local out = {"Assign ["..s.bar.."] "..s.marks.."/16 marks · "..s.class.." fit "..s.fit}
  local primes, caps = {}, {}
  for code in s.primes:gmatch("%u+") do
    primes[#primes+1] = code..(s.stats[code] and " "..s.stats[code] or "")
  end
  out[#out+1] = "Primes  "..table.concat(primes," · ")
  if s.last then out[#out+1] = "Last change  "..changeText(s) end
  for _,code in ipairs(order) do
    if s.caps[code] then caps[#caps+1] = code.." "..s.caps[code] end
  end
  if #caps > 0 then out[#out+1] = "Confirmed Assign caps  "..table.concat(caps," · ") end
  if s.unspent then out[#out+1] = self:notice()
  elseif s.unaffordable then out[#out+1] = s.unaffordable.." unaffordable at this budget. "..suggestion(s)
  else out[#out+1] = suggestion(s) end
  return out
end

local function copy(value)
  if type(value) ~= "table" then return value end
  local result = {}
  for key,item in pairs(value) do result[key] = copy(item) end
  return result
end

function Assign:summary()
  local result = copy(self.state)
  result.active = self:notice() ~= nil
  result.suggestion = suggestion(result)
  return result
end

return Assign
