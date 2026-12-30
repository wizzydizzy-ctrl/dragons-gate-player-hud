-- Live equipment is scoped to one character session. Inventory owns the slot
-- names. No item description or player-supplied command is sent to the game.
local Equipment={}
Equipment.__index=Equipment
local lights={lantern=true,lamp=true,torch=true,candle=true,sconce=true,branch=true}
Equipment.commands={}
for kind in pairs(lights) do Equipment.commands["look at "..kind]=true end

local function clean(s)
  return s:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("\7",""):gsub("%s+"," "):match("^ *(.-) *$")
end
local function base(name)
  local s=clean(name or ""):lower():gsub("^an? ","")
  for _=1,4 do
    local word,rest=s:match("^(%a+) (.+)$")
    if word~="spent" and word~="damaged" and word~="broken" and word~="glowing"
        and word~="flaming" and word~="burning" and word~="lit" then break end
    s=rest
  end
  return s
end
local function kind(name)
  local s=base(name)
  return (s:match("^(.-) of ") or s):match("(%a+)$")
end
local function slot(items,location,name)
  if location=="right hand" or location=="both hands" then items.right=name end
  if location=="left hand" or location=="both hands" then items.left=name end
  if location=="shield arm" then items.shield=name end
  if location=="body armor" or location=="body armour" then items.armor=name end
end

function Equipment.new()
  return setmetatable({items={}},Equipment)
end
function Equipment:setLeft(name)
  self.items.left=name
  local noun=kind(name)
  local id=base(name)
  if self.light and self.light.id==id then return end
  self.light,self.request=nil,nil
  if lights[noun] and not name:lower():find("%f[%a]spent ") and not name:lower():find("%f[%a]unlit ") then
    self.light={id=id,command="look at "..noun,queued=true}
  end
end
function Equipment:replace(items)
  self.items=items
  self:setLeft(items.left)
end
function Equipment:inventory(report)
  if not report or report.incomplete or not report.total_weight or not report.items then return end
  -- A refresh is published at the end of the whole group. A personal
  -- equipment change can arrive after the inventory rows but before then.
  if self.changedDuringRead then return end
  local items={}
  for _,item in ipairs(report.items) do
    if item.section~="carried" and item.location then
      slot(items,item.location:lower(),item.name)
    end
  end
  self:replace(items)
end

-- Looking at other players and creatures produces the same equipment table.
-- A self-look is recognizable by the reflection line before the table.
function Equipment:onLine(raw)
  if type(raw)~="string" or #raw>2048 then return end
  if not (self.mirror or self.visible or raw:find("You ",1,true) or raw:find("Your ",1,true)
      or raw:find(" is now your ready weapon.",1,true)) then return end
  local s=clean(raw)
  if s=="You find something suitably reflective and gaze into it..." then
    self.mirror=20; self.visible=nil
    return
  end
  local prompt=s==">" or s:match("^%[%d+%].-ftg *>")
  if self.visible then
    local name,location=s:match("^(.-) (%b())$")
    if location and name:match("^%a+ ") then
      slot(self.visible,location:sub(2,-2):lower(),name)
      return
    end
    local items=self.visible
    self.visible=nil
    if (s=="" or prompt) and next(items) then self:replace(items); return true end
  elseif self.mirror then
    self.mirror=self.mirror-1
    if self.mirror<=0 or prompt or s:match("^%[") or s:match("^She looks like ") or s:match("^He looks like ") then
      self.mirror=nil
    elseif s=="Visible Equipment" then
      self.mirror=nil; self.visible={}
      return
    end
  end
  local items=self.items
  local name=s:match("^The (.+) is now your ready weapon%.$")
  if name then items.right=name; return true end
  name=s:match("^You strap the (.+) to your left arm%.$")
  if name then self:setLeft(nil); items.shield=name; return true end
  name=s:match("^You put on the (.+)%.$")
  if name then
    local noun=kind(name)
    if noun=="armor" or noun=="armour" or noun=="mail" or noun=="pelt" or noun=="robes" then
      items.armor=name; return true
    end
  end
  name=s:match("^You light the (.+)%.$")
  if name and lights[kind(name)] then
    items.shield=nil
    self:setLeft(name)
    return true
  end
  name=s:match("^You extinguish your (.+)%.$") or s:match("^Your (.+) winks out%.$")
  if name and self.light and self.light.id==base(name) then self:setLeft(nil); return true end
  name=s:match("^You remove your (.+)%.$") or s:match("^You unready your (.+)%.$")
    or s:match("^You return your (.+)%.$") or s:match("^You sling your (.+)%.$")
  if name then
    local id=base(name)
    for _,key in ipairs({"right","left","shield","armor"}) do
      if items[key] and base(items[key])==id then
        if key=="left" then self:setLeft(nil) else items[key]=nil end
        return true
      end
    end
  end
end

function Equipment:expire(clock)
  if self.request and clock>=self.request.expires then self.request=nil end
end
function Equipment:begin(clock)
  local light=self.light
  if not light or not light.queued then return end
  light.queued=nil
  self.request={expires=clock+5,command=light.command}
  return light.command
end
function Equipment:manual(command)
  local verb=command:match("^(%a+)")
  if verb=="l" or verb=="look" or verb=="exam" or verb=="examine" or verb=="gmlook" or verb=="shop" then
    -- Ambiguous replies must stay visible and cannot set another item's time.
    self.request=nil
    self.mirror,self.visible=nil,nil
  end
end
function Equipment:reply(value,clock)
  self:expire(clock)
  local r=self.request
  if not r or not self.light or #value>512 then return false end
  local s=clean(value)
  if not r.echo and s:lower()=="[sent] "..r.command then r.echo=true; return true end
  local name=s:match("^It looks like an? (.+)%.$")
  if name then
    if r.matched or base(name)~=self.light.id then self.request=nil; return false end
    r.matched=true
    return true
  end
  if r.matched then
    local n=s:match("^It appears to have (%d+) minute%(s%) worth of light left%.$")
      or s:match("^It appears to have (%d+) minutes? worth of light left%.$")
    if n and #n<=6 then
      self.light.untilTime=clock+tonumber(n)*60
      self.request=nil
      return true,true
    end
    if s==">" or s:match("^%[%d+%].-ftg *>") then self.request=nil end
  end
  return false
end
function Equipment:remaining(clock)
  local deadline=self.light and self.light.untilTime
  if deadline then return math.max(0,math.ceil(deadline-clock)) end
end
function Equipment:display(clock)
  local items=self.items
  return {right=items.right,left=items.left or items.shield,armor=items.armor,seconds=self:remaining(clock)}
end
return Equipment
