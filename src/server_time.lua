-- Real Pacific TIME, separate from the accelerated game calendar. A TIME
-- sample plus elapsed seconds works even if the player's clock is off.
local Server={}
Server.__index=Server
local months={"Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"}
local weekdays={"Sun","Mon","Tue","Wed","Thu","Fri","Sat"}
local starts={0,31,59,90,120,151,181,212,243,273,304,334}
local units={day=86400,hour=3600,hr=3600,min=60,minute=60,sec=1,second=1}
function Server.parseDuration(text)
  if type(text)~="string" then return end
  local total,previous=0,math.huge
  while true do
    local number,word,tail=text:match("^(%d+) (%a+)(.*)$")
    local scale=word and units[(word:gsub("s$",""))]
    if not scale or scale>=previous then return end
    total,previous=total+tonumber(number)*scale,scale
    if total>366*86400 then return end
    if tail=="" then return total>0 and total or nil end
    text=tail:match("^, and (.+)$") or tail:match("^, (.+)$") or tail:match("^ and (.+)$") or tail:match("^ (.+)$")
    if not text then return end
  end
end

local function leaps(y)
  return math.floor(y/4)-math.floor(y/100)+math.floor(y/400)
end
local function days(y,m,d)
  local leap=m>2 and leaps(y)-leaps(y-1) or 0
  return (y-1970)*365+leaps(y-1)-leaps(1969)+starts[m]+leap+d-1
end

-- Since 2007 the Pacific transitions are the second Sunday in March
-- at 10:00 UTC and the first Sunday in November at 09:00 UTC.
local function sunday(y,m,d)
  local day=days(y,m,d)
  return (day+(-(day+4))%7)*86400
end
local function daylight(epoch,y)
  return epoch>=sunday(y,3,8)+36000 and epoch<sunday(y,11,1)+32400
end
local function parse(raw)
  local s=raw:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("\7",""):gsub("%s+"," ")
  s=s:gsub("^ ?%[%d+%] %d+/%d+ hp, %d+/%d+ ftg *> *",""):gsub("^ *>? *","")
  s=s:gsub(" $","")
  s=s:match("^Server local time is: (.+)%.$") or s:match("^Current time is: (.+)%.$")
  if s then return Server.parseTimestamp(s) end
end

function Server.parseTimestamp(s)
  local wd,mon,d,h,min,sec,y,zone=s:match("^(%a%a%a) (%a%a%a) (%d%d?) (%d%d?):(%d%d):(%d%d) (%d%d%d%d) (.+)$")
  if zone~="PST" and zone~="PDT" and zone~="(pacific)" then return end
  local m
  for i,abbr in ipairs(months) do if mon==abbr then m=i; break end end
  y,d,h,min,sec=tonumber(y),tonumber(d),tonumber(h),tonumber(min),tonumber(sec)
  if not m or y<2007 or y>2099 or d<1 or d>31 or h>=24 or min>=60 or sec>=60 then return end
  local day=days(y,m,d)
  if wd~=weekdays[(day+4)%7+1] or (m<12 and day>=days(y,m+1,1)) then return end
  local wall=day*86400+h*3600+min*60+sec
  local dst=zone=="PDT" or (zone=="(pacific)" and daylight(wall+28800,y))
  local epoch=wall+(dst and 25200 or 28800)
  if daylight(epoch,y)~=dst then return end
  return epoch
end

function Server.new(adapter)
  return setmetatable({adapter=adapter},Server)
end
function Server:sync(line)
  if type(line)~="string" or #line>256 or not line:find("time is:",1,true) then return false end
  local epoch=parse(line)
  if not epoch then return false end
  self.epoch,self.at=epoch,self.adapter:epoch()
  return true
end
function Server:now(at)
  if self.epoch then return self.epoch+((at or self.adapter:epoch())-self.at) end
end
-- Stored deadlines are absolute seconds. Resolve the player's zone at
-- the deadline so local date changes and daylight saving are automatic.
function Server.formatLocal(epoch)
  return os.date("%a %b %d %Y %H:%M:%S %Z",epoch)
end
function Server.format(epoch)
  local utc=os.date("!*t",epoch)
  local dst=daylight(epoch,utc.year)
  local t=os.date("!*t",epoch-(dst and 25200 or 28800))
  return string.format("%s %s %d %02d:%02d:%02d %04d %s",weekdays[t.wday],months[t.month],
    t.day,t.hour,t.min,t.sec,t.year,dst and "PDT" or "PST")
end
return Server
