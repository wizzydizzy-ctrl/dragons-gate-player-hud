-- One plain log, one character. Only validated game labels and numbers survive
-- a call to line(). File handling and merging histories belong to the caller.
local Storage = require("character_storage")
local SkillSort = require("skill_sort")
local M = {}
M.__index = M

local fatigue = "Due to your diligent training, you have gained additional fatigue!"
local vitals = "^%[%d+%] +%d+/%d+ +hp, +%d+/%d+ +ftg *> *"
local vitalsEcho = vitals.."(.*)$"
local maxBlanks = 4

function M.new(key)
  local valid = type(key) == "string" and Storage.key(key) == key and not key:find(" ",1,true)
  return setmetatable({key=valid and key or false, rows={}, levels={}, pending={}}, M)
end

local function changeOwner(self,own)
  self.own = own
  self.training, self.request, self.sheet = nil,nil,nil
  self.lookup, self.targetInfo = nil,nil
  self.levels = {}
  -- Training can force a logout. An already recorded raise can still be
  -- confirmed by the next report for this key, even across another login.
end

local function biography(line)
  local full,tail = line:match("^You are ([%a' %-]+), an? [%a' %-]*%d+ year old %w[%w' %-,]*%.(.*)$")
  if not full or not Storage.key(full) then return end
  -- The game wraps INFO. Require the whole first sentence, and if present
  -- the height/weight sentence, before accepting the character's first name.
  if tail ~= "" and not tail:match("^ +You are %d+'%d+\" and weigh %d+%.?%d* lbs%.") then return end
  return Storage.key(full:match("^([^ ]+)"))
end

local function addSkill(sheet,line)
  local name,remain,level = line:match("^%s*%*?%s*([%a][%a' /%-]-)%s+(%d+)%s+(%d+)$")
  if not name or #remain > 9 or #level > 9 or not Storage.skill(name) then return false end
  local skill = SkillSort.canonicalName(name)
  if not skill or sheet[skill] then return false end
  sheet[skill] = {level=tonumber(level), remain=tonumber(remain)}
  return true
end

local function completeSheet(self)
  -- The first observation after training is the only candidate. A later
  -- increase must not repair a conflicting or still-ready observation.
  for skill,item in pairs(self.sheet) do
    local training = self.pending[skill]
    if training then
      if item.remain > 0 and (not training.from or item.level == training.from+1) then
        for _,row in pairs(training.stats) do row.to = item.level end
      end
      self.pending[skill] = nil
    end
  end
  self.levels, self.sheet = self.sheet,nil
end

local function startTraining(self,line)
  local name = line:match("^There you are given advanced instruction in the ([%a' /%-]+) skill until your return%.$")
  if not Storage.skill(name) then return end
  local skill = SkillSort.canonicalName(name)
  if not skill then return end
  local before = self.levels[skill]
  -- Every accepted training consumes evidence, even without a stat raise.
  self.levels[skill], self.pending[skill] = nil,nil
  self.training = {skill=skill, from=before and before.level, blanks=0, stats={}}
end

local function continueTraining(self,line)
  local training = self.training
  if line == "" and training.blanks < maxBlanks then
    training.blanks = training.blanks+1
    return true
  end
  if line == fatigue and not training.fatigue then
    training.fatigue = true
    return true
  end
  local label = line:match("^Your ([a-z ]+) has increased!$")
  if not label then return false end
  local stat = label:gsub("%f[%a]%a",string.upper)
  if not Storage.attribute(stat) then return false end
  -- A recap can repeat a notice. Distinct stats in the same training share
  -- the level evidence, but a new trainer starts a fresh set of notices.
  if training.stats[stat] then return true end
  if #self.rows >= Storage.maxRaises then
    self.overflow = true
    return true
  end
  local row = {stat=stat, skill=training.skill, from=training.from}
  self.rows[#self.rows+1] = row
  training.stats[stat] = row
  training.blanks = 0
  self.pending[row.skill] = training
  return true
end

-- A staff lookup and a personal command can both be waiting for replies.
-- Consume each outstanding lookup before trusting another personal report.
local function consume(n)
  if n and n>1 then return n-1 end
end

local infoSubjects = {religion=true,magick=true,languages=true,martialarts=true,
  money=true,runespells=true,titles=true,disguise=true,psionics=true}

function M:line(raw)
  if self.overflow then return end
  if type(raw) ~= "string" or #raw > 512 then
    self.training, self.request, self.sheet = nil,nil,nil
    return
  end
  -- A wrapped chat quotation may contain exact copies of game messages.
  -- End the quotation at its closing quote or the next game prompt.
  if self.quoted then
    if raw:sub(1,1)==">" or raw:match(vitals) then
      self.quoted=nil
    else
      if raw:find('"',1,true) then self.quoted=nil end
      return
    end
  end
  if raw:find(', "',1,true) and raw:match(', "[^"]*$') then
    self.training,self.request,self.sheet=nil,nil,nil
    self.quoted=true
    return
  end
  -- Most lines are unrelated. Only inspect other prefixes while parsing
  -- a command response, where even an unrelated line ends the sequence.
  if not (self.training or self.request or self.sheet or self.targetInfo) then
    if not self.own and not self.targetInfo then
      if not raw:find("^[WY>%[iI]") then return end
    elseif not raw:find("^[WYTRAD%[ *>sSiIeElLqQ\7]") then return end
  end
  local line = raw
  if line:find("[ \t\r]$") then line = line:gsub("[ \t\r]+$","") end
  if line == "\7" then line = "" end
  if self.training then
    if continueTraining(self,line) then return end
    self.training = nil
  end

  -- Prompts frame command echoes only. A typed or quoted trainer message
  -- (or login or raise) is never treated as server output.
  local command = line:match("^> *(.*)$") or line:match(vitalsEcho)
  if self.sheet then
    if line == "" or command ~= nil then
      completeSheet(self)
    elseif addSkill(self.sheet,line) then
      return
    else
      self.sheet = nil
    end
  end
  if self.request and line == "" and self.request < maxBlanks then
    self.request = self.request+1
    return
  end
  local requested = self.request
  self.request = nil

  if line:find("^Welcome to Dragon's Gate,") then
    local name = line:match("^Welcome to Dragon's Gate, ([%a'%-]+)!$")
    changeOwner(self,Storage.key(name) == self.key)
    return
  end
  if line:find("^You are ") and line:find(" year old",1,true) then
    if self.targetInfo then
      self.targetInfo = consume(self.targetInfo)
    else
      local identity = biography(line)
      -- Wrapping a known character's INFO must not discard a confirmed
      -- login. A partial biography can never establish ownership.
      if not identity and self.own and Storage.key(line:match("^You are ([%a'%-]+)[, ]"))==self.key then return end
      if (identity==self.key) ~= self.own then changeOwner(self,identity==self.key) end
    end
    return
  end
  if line:find("^ *Dragon's Gate Menu$") or line:find("^ *Dragon's Gate Character Creator")
      or line == "Returning to menu..." or line:find("^As this character is out%-of%-play ")
      or line:find("^%[ ALERT %] %- Socket got disconnected")
      or line:find("^\7?%s*%*%*%* Disconnecting due to inactivity%.") or line == "You have logged out." then
    changeOwner(self,false)
    return
  end

  if command == "" then
    self.lookup, self.targetInfo = nil,nil
    return
  end
  if self.own and line:find("^Skill%s+Remain%s+Level$") then
    if requested and not self.lookup then self.sheet = {} end
    self.lookup = consume(self.lookup)
    return
  end
  if self.own and line:find("^There ") then
    startTraining(self,line)
    return
  end

  local echo = command or line
  if not echo:find("^[sSiIeElLqQ]") then return end
  echo = echo:lower()
  if echo == "logout" or echo == "exit" or echo == "quit" then
    changeOwner(self,false)
  elseif echo:find("^info%s+%S") then
    if not infoSubjects[echo:match("^info%s+(%S+)$")] then
      self.targetInfo = (self.targetInfo or 0)+1
    end
  elseif self.own and (echo == "skill" or echo == "skills") then
    self.request = 0
  elseif self.own and echo:find("^skills?%s+%S") then
    -- Targeted staff lookups have identical headers and rows. A second
    -- command echoed before the response cannot make it personal.
    self.lookup = (self.lookup or 0)+1
  end
end

function M:finish()
  changeOwner(self,false)
  self.pending = {}
  if self.overflow then return nil,"limit" end
  return self.rows
end

return M
