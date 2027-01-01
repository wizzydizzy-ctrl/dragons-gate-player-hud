-- Session-only observations. The controller owns the one explicit tac request.
local Parser=require("command_parser")
local Combat=require("combat_events")
local Tactical={}; Tactical.__index=Tactical
local MAX_RANKS,MAX_LINES=32,96
Tactical.MAX_ENTRIES=128
local REPLY_SECONDS,HINT_SECONDS,FRESH_SECONDS=10,12,30

local approach="You must move closer to your opponent's rank to engage in combat."
local advance="You must advance to that target."
local retreat="You must retreat to that target."
local failures={
  [approach]="Approach the target",
  [advance]="Advance to the target",
  [retreat]="Retreat to the target",
  ["You try, but find you don't have enough energy to do that!"]="No energy · recover fatigue",
  ["You cannot use your claws when both your hands are full."]="Hands full · free a hand",
  ["You can't use your claws when both your hands are full."]="Hands full · free a hand",
  ["You must stand up first!"]="Stand up first",
}
local movement={advance=true,approach=true,retreat=true,move=true,n=true,s=true,e=true,w=true,
  ne=true,nw=true,se=true,sw=true,u=true,d=true,north=true,south=true,east=true,west=true,
  northeast=true,northwest=true,southeast=true,southwest=true,up=true,down=true}
local engage={attack=true,kill=true,fight=true}
local function now(self)
  return (self.adapter.epoch and self.adapter:epoch()) or os.time()
end
local function trim(s) return s:match("^%s*(.-)%s*$") end
local function rankOffset(s)
  if s=="Standing in this rank is:" or s=="Standing in this rank are:" then return 0 end
  local direction,distance,verb=s:match("^Standing (.-) at (%d+) UDs?,%s+(%a+):$")
  distance=tonumber(distance)
  if not distance or distance<1 or distance>999 or (verb~="is" and verb~="are") then return end
  if direction=="in front of you" then return distance end
  if direction=="behind you" then return -distance end
end

-- One line may contain a comma-separated roster or several aligned columns.
-- Keep only bounded labels and their counts, never a transcript or chat text.
local function addOccupants(p,line)
  local rank=p.ranks[#p.ranks]
  if not rank or line:find('[%c<>"=:!?]') then return false end
  local count=0
  for name in line:gsub("  +",","):gsub("%s+and%s+",","):gmatch("[^,;]+") do
    name=trim(name):gsub("%.$",""):gsub("^and%s+","")
    if #name>96 or not name:find("%a") or name:find("[^%w%s%-%.'/()%*]") then return false end
    if name:lower()=="you" then name="You" end
    local key=name:lower()
    local group=p.byName[key]
    if not group then
      group={name=name,count=0}
      p.byName[key]=group
      rank.groups[#rank.groups+1]=group
    end
    group.count=group.count+1
    count=count+1; p.entries=p.entries+1
    if p.entries>Tactical.MAX_ENTRIES then return false end
  end
  return count>0
end

-- A rank is one roster. The game may wrap it after a comma or inside a
-- name. A second independent sentence before the prompt is not another row.
local function rosterLine(p,line)
  if line:lower():match("^i don't see what you are referr?ing too?%.?$")
      or line:match("^%*%*") then return end
  local last=p.lastFragment
  if last then
    if line:find('[%c<>"=:!?]') or line:match("%.$") then return end
    if not last:match("[,;]$") and not (last:find("[,;]") and line:find("[,;]")) then
      -- A final wrapped word can complete a repeated multi-word name.
      local tail=last:match("[,;]%s*([^,;]+)$")
      if not tail or not last:find(tail.." "..line..",",1,true) then return end
    end
  end
  p.fragments[#p.fragments+1]=line
  p.lastFragment=line
  return true
end

local function finishRank(p)
  if not p.lastFragment or p.lastFragment:match("[,;]$") then return false end
  local line=table.concat(p.fragments," ")
  p.fragments=nil; p.lastFragment=nil
  return addOccupants(p,line)
end

-- In combat a tac report can end without a prompt. Keep the current rank
-- open for wrapping and rear ranks until a boundary or a quiet clock tick.
local function ready(p,clock)
  return p and p.seen[0] and p.lastFragment and not p.lastFragment:match("[,;]$") and clock<p.expires
end

-- Compare only complete same-room readings. Separate practice targets
-- from spectators. Other rooms report everyone listed, never guessed enemies.
local function totals(ranks,practice,me)
  local total,nearest=0,nil
  for _,rank in ipairs(ranks) do
    for _,g in ipairs(rank.groups) do
      local label=g.name:lower():gsub("%*$","")
      if (practice and label=="practice target") or (not practice and label~="you" and label~=me) then
        local distance=math.abs(rank.offset)
        total=total+g.count
        if not nearest or distance<nearest then nearest=distance end
      end
    end
  end
  return total,nearest
end
function Tactical:accept(ranks,clock)
  self.late=nil
  local practice=totals(ranks,true)>0 or (self.summary and self.summary.practice) or false
  local me=self.identity and self.identity()
  me=type(me)=="string" and me:lower():match("^%s*(%S+)") or nil
  local total,nearest=totals(ranks,practice,me)
  local previous=self.ranks and totals(self.ranks,practice,me)
  self.summary={total=total,nearest=nearest,practice=practice,delta=previous and total-previous}
  self.ranks,self.recorded,self.stale,self.pending,self.failure=ranks,clock,nil,nil,nil
end

local function saveReport(self,clock)
  local p=self.pending
  if not ready(p,clock) or not finishRank(p) then return false end
  self:accept(p.ranks,clock)
  return true
end

function Tactical.new(adapter,onChange)
  return setmetatable({adapter=adapter or {},onChange=onChange},Tactical)
end
function Tactical:publish()
  if self.onChange then self.onChange(self:status()) end
  return true
end
local function clearRoom(self)
  self.late=nil
  self.summary=nil
  self.ranks=nil; self.recorded=nil; self.stale=nil; self.pending=nil
  self.hint=nil; self.hintUntil=nil; self.failure=nil
end
function Tactical:reset()
  self.room=nil; self.focus=nil
  clearRoom(self)
  return self:publish()
end
function Tactical:onRoom(room)
  local id=tonumber(type(room)=="table" and room.num or room)
  if not id or id<=0 or id>=math.huge or id%1~=0 or id==self.room then return false end
  if self.onActivity then self.onActivity("Movement",self.room==nil and id or nil) end
  self.room=id
  self.late=nil
  -- A reload may have missed the first room event. Never carry a snapshot
  -- of an unknown room into the first confirmed room after such a reload.
  if not (self.ranks or self.pending or self.failure or self.hint) then return false end
  clearRoom(self)
  return self:publish()
end
function Tactical:invalidate(reason)
  self.late=nil
  if self.onActivity and (reason=="Movement" or reason=="Combat") then self.onActivity(reason) end
  if not self.pending and (not self.ranks or self.stale) then return false end
  -- A combat or movement event can make the newest roster stale immediately.
  if self.pending and reason~="Interrupted" then saveReport(self,now(self)) end
  self.pending=nil
  if self.ranks then self.stale=reason end
  return self:publish()
end
function Tactical:onOutgoing(command)
  if type(command)~="string" then return false end
  command=trim(command):lower()
  if command~="" then self.late=nil end
  if command=="tac" or command=="tactical" or command=="tactics" then
    local clock=now(self)
    saveReport(self,clock)
    self.pending={expires=clock+REPLY_SECONDS,ranks={},seen={},lines=0,entries=0}
    self.failure=nil
    return self:publish()
  end
  local verb=command:match("^(%a+)%f[%A]")
  if movement[verb] then return self:invalidate("Movement") end
  if engage[verb] then return self:invalidate("Combat") end
  if self.onActivity and (verb=="swim" or verb=="in" or verb=="out") then self.onActivity("Movement") end
  -- Follow-up read-only reports can be sent before the first TAC row.
  -- They do not move the character or take ownership of the rank list.
  if self.pending and #self.pending.ranks==0 and (command=="info rune" or command=="info runespells"
      or command=="info mag" or command=="info magic" or command=="info magick") then return false end
  if self.pending and command~="" then
    if saveReport(self,now(self)) then return self:publish() end
    return self:invalidate("Interrupted")
  end
  return false
end
function Tactical:incomplete(reason)
  self.pending=nil; self.failure=reason or "Incomplete tac"
  if self.ranks then self.stale="Incomplete" end
  return self:publish()
end
function Tactical:finish(clock)
  if not saveReport(self,clock) then return self:incomplete() end
  return self:publish()
end
function Tactical:tick()
  local clock=now(self)
  local changed=false
  if self.hintUntil and clock>=self.hintUntil then self.hint=nil; self.hintUntil=nil; changed=true end
  local p=self.pending
  if self.late and clock>=self.late.expires then self.late=nil end
  if p and clock>=p.expires then return self:incomplete() end
  if ready(p,clock) and clock>p.lastRow then return self:finish(clock) end
  if self.recorded and not self.stale and clock-self.recorded>=FRESH_SECONDS then self.stale="Age"; changed=true end
  if changed then return self:publish() end
  return false
end

-- These are observations, not enough evidence to alter an exact count.
local function rosterChanged(line)
  local subject=line:gsub("^The %d+%a%a practice target ","The practice target ")
  if subject=="The practice target falls into several pieces."
      or subject=="The practice target is knocked back!" then return true end
  local where=line:match("^A practice target just wandered in (.+)!$")
    or line:match("^%d+ practice targets just wandered in (.+)!$")
  return where and (where=="right next to you" or where:match("^in front of you at %d+ UDs?$")
    or where:match("^behind you at %d+ UDs?$"))
end
function Tactical:onLine(raw)
  if type(raw)~="string" then return false end
  if #raw>2048 then
    if self.pending then return self:incomplete() end
    return false
  end
  local line=trim(raw:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("\7",""))
  local prompt=self.pending and Parser.isPrompt(line)
  line=line:gsub("^%[%d+%]%s+%d+/%d+%s+hp,%s+%d+/%d+%s+ftg%s*>%s*",""):gsub("^>%s*","")
  -- Aimed attacks and damage also indicate activity when there is no
  -- roster or character history. They need not invalidate the roster.
  if self.onActivity and (Combat.isAttack(line) or line:match("^Your [%a ]+ takes %d+ points? of ")) then
    self.onActivity("Combat")
  end
  if self.ranks and rosterChanged(line) then
    if self.onActivity then self.onActivity("Roster") end
    if self.stale=="Targets changed" then return false end
    self.stale="Targets changed"
    return self:publish()
  end
  local hint=failures[line]
  if hint then
    self.hint=hint; self.hintUntil=now(self)+HINT_SECONDS
    if self.ranks and (line==approach or line==advance or line==retreat) then self.stale="Range" end
    return self:publish()
  end
  if self.hint and (self.hint==failures[advance] or self.hint==failures[approach] or self.hint==failures[retreat])
      and (line:match("^You advance%f[%A]") or line:match("^You retreat%f[%A]") or Combat.cue(line)=="IN RANGE") then
    self.hint,self.hintUntil=nil,nil
    self:publish()
  end
  if line=="You begin concentrating on all your attacks!" or line=="You no longer concentrate on all your attacks!" then
    self.focus=line:find("^You begin")~=nil
    return self:publish()
  end
  if line:find("^You stand up%f[%A]") or line=="You are already standing!" then
    if self.hint then self.hint=nil; self.hintUntil=nil; return self:publish() end
    return false
  end
  if line:match("^You are knocked back") or line:match("^You have been knocked back") or line:match("^You are sent reeling back")
      or line:match("^You advance%f[%A]") or line:match("^You retreat%f[%A]")
      or line:match("^You move closer%f[%A]") or line:match("^You move forward%f[%A]") then
    return self:invalidate("Movement")
  end
  if line:match("^You attack%f[%A]") or line:match("^You swing at ") or line:match("^You engage ")
      or line:match("^The [^\"%c]+ attacks you[!.]$") or line:match("^The [^\"%c]+ swings at you[!.]$") then
    return self:invalidate("Combat")
  end

  -- A queued command may have supplied the prompt before TAC actually
  -- arrived. Only a real heading can reopen that read, within its original
  -- deadline and before any other command, combat or room change.
  if self.late then
    if now(self)>=self.late.expires then self.late=nil
    elseif rankOffset(line) then
      self.pending,self.late,self.failure=self.late,nil,nil
      self:publish()
    end
  end
  local p=self.pending
  if not p then return false end
  local clock=now(self)
  if clock>=p.expires then return self:incomplete() end
  p.lines=p.lines+1
  if p.lines>MAX_LINES then return self:incomplete() end
  local current=p.ranks[#p.ranks]
  -- A queued command can supply a prompt before the first rank arrives.
  if Parser.runeHeader(line) or line:match("^You have prepared the following corridors%.+$") then
    if current then return self:finish(clock) end
    return false
  end
  if prompt then
    if current then return self:finish(clock) end
    -- Release the UI immediately. A prompt alone is not a roster.
    self.late=p
    return self:incomplete("No ranks returned")
  end
  if line=="" and ready(p,clock) then return self:finish(clock) end
  if line=="" or line:match("^%-+$") then return false end
  local offset=rankOffset(line)
  if offset then
    if p.seen[offset] or #p.ranks>=MAX_RANKS or (current and not finishRank(p)) then return self:incomplete() end
    p.seen[offset]=true; p.byName={}; p.fragments={}
    p.ranks[#p.ranks+1]={offset=offset,groups={}}
  elseif line:match("^Standing .-rank") or line:match("^Standing .-you at ") then
    return self:incomplete()
  elseif current and rosterLine(p,line) then p.lastRow=clock end
  return false
end

function Tactical:status()
  local clock=now(self)
  local age=self.recorded and math.max(0,clock-self.recorded)
  local reason=self.stale or (age and age>=FRESH_SECONDS and "Age" or nil)
  local snapshot={ranks={},age=age,stale=reason~=nil,reason=reason,focus=self.focus,
    hint=self.hintUntil and clock<self.hintUntil and self.hint or nil,
    pending=self.pending~=nil,failure=self.failure}
  local s=self.summary
  if s then snapshot.summary={total=s.total,delta=s.delta,practice=s.practice,nearest=s.nearest} end
  for i,rank in ipairs(self.ranks or {}) do
    local groups={}
    for j,group in ipairs(rank.groups) do groups[j]={name=group.name,count=group.count} end
    snapshot.ranks[i]={offset=rank.offset,groups=groups}
  end
  return snapshot
end
return Tactical
