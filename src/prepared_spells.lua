-- Session-only observer of INFO RUNESPELLS. Elemental runes belong
-- to INFO MAGICK and never contribute to this snapshot.
local Spells={}
Spells.__index=Spells

local REPLY_SECONDS,MAX_LINES,MAX_BYTES=10,256,2048
local TITLE="You have prepared the following corridors"
local COLUMNS="Corridor Name Name Al #cast"
local ELEMENTS="You have the following elemental runes available to you..."
local VITALS="^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg ?>"

local function now(self)
  return self.adapter.epoch and self.adapter:epoch() or os.time()
end

local function row(line)
  local number,name,alias,alignment,casts=line:match(
    "^(%d+) (%a[%w '%-]*) %( ?([%w_%-]+) ?%) ?%[([A-Z])%] (%d+)$")
  if not number or #number>4 or #name>64 or #alias>32 or #casts>9 then return end
  return {number=tonumber(number),name=name,alias=alias,alignment=alignment,casts=tonumber(casts)}
end

function Spells.new(adapter,onChange)
  return setmetatable({adapter=adapter or {},onChange=onChange},Spells)
end

function Spells:status()
  local items={}
  for i,item in ipairs(self.items or {}) do
    items[i]={number=item.number,name=item.name,alias=item.alias,alignment=item.alignment,casts=item.casts}
  end
  return {items=items,known=self.items~=nil}
end

function Spells:reset()
  self.pending=nil
  if self.items then
    self.items=nil
    if self.onChange then self.onChange() end
  end
end

function Spells:tick()
  if self.pending and now(self)>=self.pending.expires then self.pending=nil end
end

function Spells:onOutgoing(command)
  if type(command)~="string" then return end
  local subject=command:lower():match("^%s*info[ \t]+(.-)%s*$")
  if not subject or subject=="" or subject=="mag" or subject=="magic" or subject=="magick" then return end
  self:tick()
  local keyword=subject:match("^(%a+)")
  if keyword and #keyword>=4 and ("runespells"):sub(1,#keyword)==keyword then
    -- Staff lookups have the same heading. Skip the whole overlapping
    -- batch if any request is targeted, without retaining names or rows.
    local p=self.pending
    local target=subject~=keyword
    local expires=now(self)+REPLY_SECONDS
    if not target and p and p.target then expires=p.expires end
    self.pending={target=target or (p and p.target),waiting=1+(p and p.waiting or 0),
      expires=expires,lines=0}
  elseif self.pending and not self.pending.target then
    self.pending=nil
  end
end

local function boundary(line)
  return line=="" or line==">" or line:match(VITALS.."$") or line==ELEMENTS
    or line=="Skill Remain Level" or line=="Standing in this rank is:"
    or line:match("^Standing in front of you at %d+ UDs?, is:$")
end

function Spells:onLine(raw)
  if not self.pending then return end
  self:tick()
  local p=self.pending
  if not p then return end
  p.lines=p.lines+1
  if p.lines>MAX_LINES or type(raw)~="string" or #raw>MAX_BYTES then
    self.pending=nil
    return
  end
  local line=raw:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("\7",""):gsub("[ \t]+"," "):match("^%s*(.-)%s*$")
  if not p.items then
    -- Earlier commands in the same burst (e.g. SKILL, TAC) can reply first.
    local title=line:gsub(VITALS.." *",""):gsub("^> *","")
    if title==TITLE.."..." or title==TITLE.."." then
      p.waiting=p.waiting-1
      if not p.target then p.items={}
      elseif p.waiting==0 then self.pending=nil end
    end
    return
  end

  if not p.columns and not p.empty then
    if line=="" then return end
    if line==COLUMNS then p.columns=true
    elseif line=="None." then p.empty=true
    else self.pending=nil end
    return
  end

  if boundary(line) then
    self.pending=p.waiting>0 and {waiting=p.waiting,expires=p.expires,lines=0} or nil
    if p.empty or p.last then
      self.items=p.items
      if self.onChange then self.onChange() end
    end
    return
  end

  local item=p.columns and row(line)
  -- Some reports begin at corridor 2. Numbers must still increase, while
  -- aliases (especially "unnamed") may be shared by different corridors.
  if not item or item.number<=(p.last or 0) then
    self.pending=nil
    return
  end
  p.last=item.number
  p.items[#p.items+1]=item
end

return Spells
