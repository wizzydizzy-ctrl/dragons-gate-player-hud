-- Learn from complete TRAIN LIST replies. Saved knowledge can suggest a
-- destination, but only a current visit can restrict the automatic queue.
local Storage=require("character_storage")
local Skills=require("skill_sort")
local Trainer={}
Trainer.__index=Trainer
local LIMIT,MAX=65536,256
local function room(self)
  local data=self.adapter.getGMCP and self.adapter:getGMCP()
  local r=data and data.Room and data.Room.Info
  local id=type(r)=="table" and tonumber(r.num)
  if id and id>=1 and id<=2147483647 and id%1==0 then return id end
end
local function sorted(t)
  local out={}
  for n in pairs(t) do out[#out+1]=n end
  table.sort(out)
  return out
end
local function encode(self)
  local lines={}
  for _,id in ipairs(sorted(self.rooms)) do
    local r=self.rooms[id]
    lines[#lines+1]=id.."\t"..r.cap.."\t"..table.concat(sorted(r.skills),",").."\n"
  end
  local body=table.concat(lines)
  return "DGHUD-Trainers-1\t"..Storage.checksum(self.leaf.."\n"..body).."\n"..body
end
function Trainer.new(adapter,store)
  return setmetatable({adapter=adapter,store=store or Storage.new(),rooms={}},Trainer)
end
function Trainer:leave()
  self.pending,self.fresh=nil,nil
end
function Trainer:start(name)
  local leaf=Storage.filename(Storage.key(name),"trainers-")
  if leaf==self.leaf then return end
  self:leave()
  self.leaf,self.rooms,self.expected=leaf,{},nil
  if not leaf then return end
  local bytes=self.store:readData(leaf,LIMIT)
  if bytes==false then self.expected=false; return end
  if type(bytes)~="string" then return end
  local n=0
  for id,cap,values in bytes:gmatch("\n(%d+)\t(%d+)\t([%d,]*)") do
    n=n+1
    if n>MAX or #id>10 or #cap>4 then self.rooms={}; return end
    local skills={}
    for v in values:gmatch("%d+") do
      if #v>3 or not Skills.nameById(tonumber(v)) then self.rooms={}; return end
      skills[tonumber(v)]=true
    end
    self.rooms[tonumber(id)]={cap=tonumber(cap),skills=skills}
  end
  if bytes==encode(self) then self.expected=bytes else self.rooms={} end
end
function Trainer:onOutgoing(command)
  if not self.leaf or type(command)~="string" then return end
  self.pending=nil
  if command:lower():match("^%s*train%s+list%s*$") then
    self.fresh=nil
    local id=room(self)
    if id then self.pending={id=id,at=self.adapter:epoch(),skills={}} end
  end
end
local function skillRow(row,skills)
  if row=="None." and not next(skills) then return "none" end
  local n=0
  for id,name in row:gmatch("(%d+)%. ([^%d]+)") do
    local key=tonumber(id)
    if key~=Skills.skillId(name) or skills[key] then return end
    n=n+1
    skills[key]=true
  end
  if n>0 and n<=2 and row:match("^%d+%. ") and not row:match("%d$") then return "rows" end
end
function Trainer:onLine(raw)
  local p=self.pending
  if not p then return end
  self.pending=nil
  local now=self.adapter:epoch()
  if type(raw)~="string" or #raw>300 or now-p.at>10 or p.id~=room(self) then return end
  local s=raw:gsub("\27%[[%d;]*m",""):gsub("%s+"," "):gsub("^ ",""):gsub(" $","")
  local cap=s:match("^We can only train through rank (%d+) in any skill we offer here%.$")
  if s=="" or (not p.started and (s:lower()==">train list" or s:lower()=="train list")) then
    -- spacing or local echo
  elseif not p.started and s=="New skills we can teach you:" then p.started=true
  elseif not p.existing and s=="Existing skills we can train you in (when you are ready):" then p.existing=true
  elseif not p.existing then
    if not p.started then return end -- new skills are never treated as trainable
  elseif cap and #cap<=4 and p.mode then
    if not self.rooms[p.id] and #sorted(self.rooms)>=MAX then return end
    self.rooms[p.id]={cap=tonumber(cap),skills=p.skills}
    self.fresh={room=p.id,at=now}
    if self.expected~=nil then
      local bytes=encode(self)
      if bytes==self.expected or self.store:writeData(self.leaf,self.expected,bytes,LIMIT) then self.expected=bytes
      else self.expected=nil end
    end
    return true
  else
    if p.mode=="none" then return end
    p.mode=skillRow(s,p.skills)
    if not p.mode then return end
  end
  self.pending=p
end
function Trainer:filter(queue)
  local id=room(self)
  local f=self.fresh
  local age=f and (self.adapter:epoch()-f.at)
  if not age or f.room~=id or age<0 or age>300 then return queue end
  local out,skipped={},{}
  for _,command in ipairs(queue) do
    local n=tonumber(command:match("^train raise (%d+)$"))
    if self.rooms[id].skills[n] then out[#out+1]=command
    else
      local best
      for other,row in pairs(self.rooms) do
        if row.skills[n] and (not best or row.cap>self.rooms[best].cap or (row.cap==self.rooms[best].cap and other<best)) then best=other end
      end
      skipped[#skipped+1]=Skills.nameById(n)..(best and (" → room "..best) or " (no known trainer)")
    end
  end
  return out,#skipped>0 and ("Not offered here. "..table.concat(skipped,", ")) or nil
end
function Trainer:report()
  local rows={"Known trainers. Run train list here to refresh before trainall."}
  if self.leaf and self.expected==nil then rows[#rows+1]="Session only. Saved data was preserved." end
  for _,id in ipairs(sorted(self.rooms)) do
    local r=self.rooms[id]
    local names={}
    for _,n in ipairs(sorted(r.skills)) do names[#names+1]=Skills.nameById(n) end
    rows[#rows+1]=("Room %d · rank %d · %s"):format(id,r.cap,#names>0 and table.concat(names,", ") or "None")
  end
  return table.concat(rows,"\n")
end
return Trainer
