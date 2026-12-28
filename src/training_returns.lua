-- One training or death timeout per character in this profile.
-- Only the game's real-world "out-of-play until" timestamp schedules a return.
local Storage=require("character_storage")
local Server=require("server_time")
local Returns={}
Returns.__index=Returns
local file,limit="training-returns.tsv",32768

local function encode(entries)
  local rows={}
  for _,row in pairs(entries) do
    rows[#rows+1]=("%s\t%s\t%.0f\n"):format(row.name,row.skill or "-",row.due)
  end
  table.sort(rows)
  local body=table.concat(rows)
  return "DGHUD-Training-1\t"..Storage.checksum(body).."\n"..body
end
local function decode(bytes)
  if bytes==false then return {} end
  if type(bytes)~="string" or #bytes>limit then return end
  local rows={}
  for name,skill,due in bytes:gmatch("\n([^\n\t]+)\t([^\n\t]+)\t(%d+)") do
    local key=Storage.key(name)
    due=tonumber(due)
    if not key or rows[key] or (skill~="-" and not Storage.skill(skill)) or due<1167609600 or due>4102473600 then return end
    rows[key]={name=name,skill=skill~="-" and skill or nil,due=due}
  end
  if encode(rows)==bytes then return rows end
end

function Returns.new(store,clock)
  local bytes=store:readData(file,limit)
  local rows=decode(bytes)
  return setmetatable({store=store,clock=clock,rows=rows or {},expected=rows and bytes,
    unsaved=not rows,retryRead=bytes==nil,removed={}},Returns)
end

function Returns:save()
  self.revision=(self.revision or 0)+1
  local bytes=encode(self.rows)
  if self.expected==bytes or (self.expected~=nil and self.store:writeData(file,self.expected,bytes,limit)) then
    self.expected,self.unsaved=bytes,false
    return true
  end
  self.unsaved=true
  return false
end

-- A missing baseline is different from a known file whose write failed.
-- Only merge after an unreadable initial check. Known files still use CAS.
function Returns:retry()
  if not self.unsaved then return end
  if self.retryRead then
    local bytes=self.store:readData(file,limit)
    local saved=decode(bytes)
    if not saved then return end
    local changed=next(self.rows) or next(self.removed)
    for key in pairs(self.removed) do saved[key]=nil end
    for key,row in pairs(self.rows) do
      if row.reconciled and saved[key] then row.skill=saved[key].skill end
      saved[key]=row
    end
    self.rows,self.expected,self.retryRead,self.removed=saved,bytes,false,{}
    if not changed then
      self.unsaved=false
      self.revision=(self.revision or 0)+1
      return true
    end
  end
  if self.expected~=nil then return self:save() end
end

function Returns:now()
  return self.clock:now() or os.time()
end

function Returns:onLine(raw,character)
  if type(raw)~="string" or #raw>512 then self.menu=nil;return end
  if not self.pending and not self.menu and not raw:find("Your active character is:",1,true) and not raw:find("given advanced",1,true) and not raw:find("your training",1,true)
      and not raw:find("Welcome to Dragon",1,true) and not raw:find("died",1,true) then return end
  local line=raw:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("\7",""):gsub("%s+"," "):gsub("^ *>? *",""):gsub(" $","")
  -- Only trust the immediately preceding menu identity and enter choice.
  -- A denial alone says nothing about the cause of the timeout.
  if not character then
    local first=line:match("^Your active character is: (%S+)")
    local menu=self.menu
    if Storage.key(first) then
      self.menu={name=first,expiry=os.time()+60}
      self.pending=nil
      return
    elseif menu and os.time()<=menu.expiry then
      if line=="" then return end
      if not menu.selected and line=="Your selection? 1" then
        menu.selected=true
        menu.expiry=os.time()+15
        return
      end
      self.menu=nil
      local stamp=menu.selected and line:match("^Sorry, but this character is out%-of%-play until (.-) %(")
      local due=stamp and Server.parseTimestamp(stamp)
      if due then
        local key=Storage.key(menu.name)
        local old=self.rows[key]
        if old and old.due==due then return end
        local row=old or {name=menu.name,skill="Timeout",reconciled=true}
        row.due=due
        self.rows[key]=row
        return self:save()
      end
    end
  end
  self.menu=nil
  local welcome=line:match("^Welcome to Dragon's Gate, ([^ !]+).*!$")
  if welcome then
    self.pending=nil
    local key=Storage.key(welcome)
    if key and self.retryRead then self.removed[key]=true end
    if self.rows[key] then self.rows[key]=nil; return self:save() end
    return
  end
  local name=type(character)=="string" and character:match("^%s*(%S+)")
  local key=Storage.key(name)
  if not key then self.pending=nil; return end
  local p=self.pending
  if p and (p.key~=key or os.time()>p.expiry or p.left<=0 or line:find("only a few moments",1,true)) then
    self.pending,p=nil,nil
  end
  -- Death alone does not mean a timeout. DEPART can come considerably
  -- later and starts a new window for the server's return notice.
  if line=="You just died!" or line=="Unfortunately, you have died and departed from the world." then
    self.pending={key=key,name=name,expiry=os.time()+15,left=24}
    return
  end
  local skill=line:match("^There you are given advanced instruction in the (.+) skill until your return%.$")
  local duration=line:match("^It will take about .- %(real%-time%) to complete your training%.%.%.$")
  if Storage.skill(skill) or duration then
    self.pending={key=key,name=name,skill=skill or (p and p.skill) or "Training",expiry=os.time()+15,left=18}
    return
  end
  if not p then return end
  p.left=p.left-1
  if p.partial then line=p.partial.." "..line; p.partial=nil end
  local stamp=line:match("^As this character is out%-of%-play until (.-),")
  if not stamp then
    if #line<90 and line:match("^As this character is out%-of%-play") then p.partial=line end
    return
  end
  self.pending=nil
  local due=Server.parseTimestamp(stamp)
  if not due then return end
  local confirmed={name=p.name,skill=p.skill,due=due}
  self.rows[key]=confirmed
  local ok,err=self:save()
  return ok,err,confirmed
end

function Returns:report()
  local now,rows=self:now(),{}
  for _,r in pairs(self.rows) do
    rows[#rows+1]={name=r.name,skill=r.skill,kind=r.skill=="Timeout" and "timeout" or r.skill and "training" or "death",seconds=math.max(0,math.ceil(r.due-now)),due=r.due,unsaved=self.unsaved,localTime=os.date("%a %b %d %Y %H:%M:%S %Z",r.due),
      minutes=math.max(0,math.ceil((r.due-now)/60))}
  end
  table.sort(rows,function(a,b)
    if (a.minutes==0)~=(b.minutes==0) then return a.minutes>0 end
    if a.due~=b.due then return a.due<b.due end
    return a.name<b.name
  end)
  return rows,self.unsaved
end
return Returns
