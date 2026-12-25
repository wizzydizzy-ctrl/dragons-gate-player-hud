-- Display only. Keep the unmodified report available to every other trigger.
local Parser=require("command_parser")
local Runes=require("rune_variables")
local Display={}; Display.__index=Display
local TITLE="You have prepared the following corridors"
local COLUMNS="Corridor Name Name Al #cast"
local TIMEOUT,MAX_LINES,MAX_ROWS=10,256,128

local function now(self)
  return self.adapter.epoch and self.adapter:epoch() or os.time()
end

local function pins(self,kind)
  local ok,config,owner=pcall(self.provider)
  if not ok or type(owner)~="string" or owner=="" or type(config)~="table" then return end
  local set=rawget(config,kind)
  if type(set)=="table" and next(set) then return set,owner end
end

function Display.new(adapter,provider)
  return setmetatable({adapter=adapter,provider=provider},Display)
end

local function clear(self,kind)
  local request=self[kind]
  self[kind]=nil
  if request and request.timer then pcall(self.adapter.cancelTimer,self.adapter,request.timer) end
end

function Display:cancel()
  clear(self,"runes")
  clear(self,"spells")
end

local function live(self,kind)
  local request=self[kind]
  if request then
    local clock=now(self)
    if clock>=request.start and clock-request.start<TIMEOUT then return request end
    clear(self,kind)
  end
end

local function subject(word)
  if #word>=3 and ("magick"):sub(1,#word)==word then return "runes" end
  if #word>=4 and ("runespells"):sub(1,#word)==word then return "spells" end
end

function Display:onOutgoing(command)
  if command=="" then return end -- the collector's empty prompt nudge
  if type(command)~="string" or #command>512 then self:cancel(); return end
  local args=command:lower():match("^[ \t]*info[ \t]+(.-)[ \t]*$")
  local kind=args and subject(args)
  -- Targeted reports have exactly the same titles. Quarantine overlapping
  -- requests in either order, without keeping the target or its output.
  local key=kind
  if not key and args then
    for word in args:gmatch("%a+") do key=subject(word); if key then break end end
  end
  if not key then
    for _,k in ipairs({"runes","spells"}) do
      local r=self[k]
      if r and not r.blocked and not r.timer then clear(self,k) end
    end
    return
  end
  local old=live(self,key)
  if not kind or old then
    local waiting=old and (old.blocked or (old.rows and 0 or 1)) or 0
    clear(self,key)
    self[key]={start=now(self),blocked=waiting+1}
    return
  end
  local set,owner=pins(self,key)
  if set then self[key]={start=now(self),owner=owner,lines=0} end
end

-- Preserve each original cell, including count padding and singular "weave".
-- The destination supplies the indentation, inter-column space and row width.
local function runeRow(r,row,source)
  local rest=source
  while rest:find("%S") do
    local pad,name,count,last=rest:match("^( *)(%a[%a %-]-) *%- *(%d+) +weaves? +remain()")
    if not last or not Runes.validName(name) or #count>9 or (#pad==0 and #row>0)
        or #row>=2 then return false end
    local key=name:lower()
    local label=key:gsub("[ %-]","_")
    if r.seen[label] then return false end
    r.seen[label]=true
    row[#row+1]=pad
    r.items[#r.items+1]={key=key,text=rest:sub(#pad+1,last-1)}
    rest=rest:sub(last)
  end
  row.tail=rest
  if not r.width then r.width=#row end
  -- Only the final physical row may have fewer cells.
  if #row>r.width or r.short then return false end
  r.short=#row<r.width
  return #row>0
end

local function spellRow(r,row,source,text)
  local number,name,alias,casts=text:match("^(%d+) (%a[%w '%-]*) %( ?([%w_%-]+) ?%) ?%[%u%] (%d+)$")
  if not number or #number>4 or tonumber(number)<=(r.last or 0)
      or #name>64 or #alias>32 or #casts>9 then return false end
  r.last=tonumber(number)
  row[1],row.tail="",""
  r.items[#r.items+1]={key=name:lower(),text=source}
  return true
end

local function reorder(r,set)
  local first,rest={},{}
  for _,item in ipairs(r.items) do
    local group=rawget(set,item.key)==true and first or rest
    group[#group+1]=item.text
  end
  if #first==0 or #rest==0 then return end
  local output,changed,index={},false,0
  for i,row in ipairs(r.rows) do
    local text=""
    for _,pad in ipairs(row) do
      index=index+1
      text=text..pad..(first[index] or rest[index-#first])
    end
    text=text..row.tail
    if #text>512 then return end
    if text~=row.source then changed=true end
    output[i]={line_number=row.number,source_line=row.source,display_text=text,category="neutral"}
  end
  if changed then return output end
end

local function finish(self,kind,r)
  if #r.rows==0 then clear(self,kind); return end
  local set,owner=pins(self,kind)
  if owner~=r.owner then clear(self,kind); return end
  local unpinned,changed=false,false
  for _,item in ipairs(r.items) do
    if rawget(set,item.key)~=true then unpinned=true
    elseif unpinned then changed=true; break end
  end
  if not changed then clear(self,kind); return end
  -- The adapter preflights every captured data slot before editing any of
  -- them. Never include headers, separators, prompts, or the magick tail.
  local ok,id=pcall(self.adapter.schedule,self.adapter,0,function()
    if self[kind]~=r or not live(self,kind) then return end
    self[kind]=nil
    if not r.timer then return end -- synchronous scheduler, still in the trigger pass
    local current,key=pins(self,kind)
    if key~=r.owner then return end
    local rows=reorder(r,current)
    if rows then pcall(self.adapter.replaceSkillOutput,self.adapter,rows) end
  end)
  if self[kind]~=r then return end
  if ok and id then r.timer=id else clear(self,kind) end
end

local function consume(self,kind,r,heading,source,text,number)
  if r.blocked then
    if heading==kind then
      r.blocked=r.blocked-1
      if r.blocked==0 then clear(self,kind) end
    end
    return
  end
  if r.timer then
    -- A second corridor row after an apparent blank boundary in this same
    -- burst means the captured table may have been only a prefix.
    if heading==kind or (r.blankEnd and text:match("^%d+ .+ %(")) then clear(self,kind) end
    return
  end
  r.lines=r.lines+1
  if r.lines>MAX_LINES then clear(self,kind); return end
  if not r.rows then
    if heading==kind then
      r.rows,r.items,r.seen={},{},{}
      r.header=number
    end
    return
  end
  if heading==kind then clear(self,kind); return end
  if Parser.isPrompt(source) or (kind=="runes" and Parser.runeSectionBoundary(source))
      or (kind=="spells" and (heading=="runes" or (text=="" and #r.rows>0))) then
    r.blankEnd=text==""
    finish(self,kind,r)
    return
  end
  if text=="" then r.gap=#r.rows>0; return end
  if kind=="spells" and not r.columns then
    if text==COLUMNS then r.columns=true else clear(self,kind) end
    return
  end
  local previous=r.rows[#r.rows]
  if r.gap or #r.rows>=MAX_ROWS or type(number)~="number" or number<0 or number%1~=0
      or (previous and number~=previous.number+1)
      or (not previous and type(r.header)=="number" and number<=r.header) then
    clear(self,kind); return
  end
  local row={number=number,source=source}
  local parse=kind=="runes" and runeRow or spellRow
  if not parse(r,row,source,text) then clear(self,kind); return end
  r.rows[#r.rows+1]=row
end

function Display:onLine(line,number)
  if not self.runes and not self.spells then return end
  if type(line)~="string" or #line>2048 then self:cancel(); return end
  local source=line:gsub("\27%[[%d;]*m",""):gsub("\r$","")
  if #source>512 or source:find("%c") then self:cancel(); return end
  local text=source:match("^ *(.-) *$"):gsub(" +"," ")
  if text=="Dragon's Gate Menu" or text:find("^Welcome to Dragon's Gate,")
      or text:find("^Dragon's Gate Character Creator") then self:cancel(); return end
  local title=text:gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg ?> *",""):gsub("^> *","")
  local heading
  if Parser.runeHeader(title) then heading="runes"
  elseif title==TITLE.."..." or title==TITLE.."." then heading="spells" end
  for _,kind in ipairs({"spells","runes"}) do
    local r=live(self,kind)
    if r then consume(self,kind,r,heading,source,text,number) end
  end
end

return Display
