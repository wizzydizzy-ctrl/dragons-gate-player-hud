local OutputColorizer=require("output_colorizer")
local Channels=require("chat_channels")
local Parser={}

local name="([%w_%-']+)"
local activeName="([%w_%-'][%w_%-%' ]*)"

local function trim(value)
  if type(value)~="string" then return nil end
  value=value:match("^%s*(.-)%s*$")
  return value~="" and value or nil
end

local function plain(value)
  if type(value)~="string" then return nil end
  value=value:gsub("\27%[[0-?]*[ -/]*[@-~]","")
  return trim(value)
end

local function timestamp(now)
  if type(now)=="string" then return trim(now) or os.date("%Y-%m-%dT%H:%M:%S%z") end
  if type(now)=="number" then return os.date("%Y-%m-%dT%H:%M:%S%z",now) end
  return os.date("%Y-%m-%dT%H:%M:%S%z")
end

function Parser.category(value)
  value=Channels.category(value)
  return value:match("^[A-Z][A-Z0-9_%-]*$") and value or nil
end

local function entry(category,message,metadata,character,now,source,line)
  message=trim(message)
  if not message then return nil end
  local result={
    schema=1,
    timestamp=timestamp(now),
    category=category,
    message=message,
    line=plain(line) or message,
    source=source,
  }
  local characterName=trim(character)
  if characterName then result.character=characterName end
  metadata=type(metadata)=="table" and metadata or {}
  for _,field in ipairs({"speaker","target","language"}) do
    local value=trim(metadata[field])
    if value then result[field]=value end
  end
  return result
end

local rules={
  {category="ALL",pattern="^(You have improved your skill at%s+%a[%a%s'/%-]*!)$",message=1},
  {category="ALL",pattern="^(You have improved your skill with your%s+%a[%a%s'/%-]*!)$",message=1},
  {category="ALL",pattern="^(You are ready to train your skill in%s+%a[%a%s'/%-]*[.!]?)$",message=1},
  {category="ALL",pattern="^(You now feel more skilled in%s+[^%s%.][^%c]-%.)$",message=1},
  {category="ALL",pattern="^(Due to your diligent training, you have gained additional fatigue!)$",message=1},
  {category="ALL",pattern="^(You now feel prepared to train further in%s+%S.*)$",message=1},
  {category="MENTAL",pattern='^'..name..' %(ESP%): "(.*)"$',speaker=1,message=2},
  {category="PSYCIAN",pattern="^You pick up "..activeName.."'s Psycian link, \"(.*)\" %[%s*r%-(%d+)%s*%]$",speaker=1,message=2},
  {category="PSYCIAN",pattern="^You pick up "..activeName.."'s Psycian link, \"(.*)\"$",speaker=1,message=2},
  {category="STAFF",pattern='^'..name..' %(ELDER%): "(.*)"$',speaker=1,message=2},
  {category="STAFF",pattern='^%[GUIDE%] '..activeName..': (.+)$',speaker=1,message=2},
  {category="STAFF",pattern='^%[GM%] '..activeName..': (.+)$',speaker=1,message=2},
  {category="STAFF",pattern='^%[GM%] '..activeName..' %[[%w_.%-]+%] reports: (.+)$',speaker=1,message=2},
  {category="STAFF",pattern='^%[GM%] '..activeName..' %[[%w_.%-]+%] (reports a bug in room %d+: .+)$',speaker=1,message=2},
  {category="STAFF",pattern='^%[GM%] '..activeName..' %[[%w_.%-]+%] (submits an idea: .+)$',speaker=1,message=2},
  {category="STAFF",pattern='^%[GM%] '..activeName..' (resolved report #%d+: .+)$',speaker=1,message=2},
  {category="STAFF",pattern='^'..name..' sends: (.+)$',speaker=1,message=2},
  {category="MENTAL",pattern="^You pick up "..name.."'s mental link, \"(.*)\" %[%s*r%-(%d+)%s*%]$",speaker=1,message=2},
  {category="MENTAL",pattern="^You pick up "..name.."'s mental link, \"(.*)\"$",speaker=1,message=2},
  {category="MENTAL",pattern="^"..name.." picks up "..name.."'s mental link, \"(.*)\" %[%s*r%-(%d+)%s*%]$",speaker=2,message=3},
  {category="MENTAL",pattern="^"..name.." picks up "..name.."'s mental link, \"(.*)\"$",speaker=2,message=3},
  {category="DRAGON",pattern="^You pick up "..name.."'s Dragon link, \"(.*)\" %[%s*r%-(%d+)%s*%]$",speaker=1,message=2},
  {category="DRAGON",pattern="^You pick up "..name.."'s Dragon link, \"(.*)\"$",speaker=1,message=2},
  {category="SECIAN",pattern="^You pick up "..name.."'s Secian link, \"(.*)\" %[%s*r%-(%d+)%s*%]$",speaker=1,message=2},
  {category="SECIAN",pattern="^You pick up "..name.."'s Secian link, \"(.*)\"$",speaker=1,message=2},
  {category="MENTAL",pattern='^'..activeName..' thinks to you, "(.*)"$',speaker=1,message=2},
  {category="MENTAL",pattern="^You pick up "..activeName.."'s thoughts, \"(.*)\" %[%s*r%-(%d+)%s*%]$",speaker=1,message=2},
  {category="MENTAL",pattern="^You pick up "..activeName.."'s thoughts, \"(.*)\"$",speaker=1,message=2},
  {category="MENTAL",pattern="^You pick up "..name.."'s thoughts echoing through the area, \"(.*)\"$",speaker=1,message=2},
}

local function builtIn(category,message,metadata,character,now,line)
  return entry(category,message,metadata,character,now,"builtin",line)
end

local function parseWorldNotice(line,character,now)
  local speaker,message=OutputColorizer.worldNotice(line)
  if speaker then return builtIn("WORLD",message,{speaker=speaker},character,now,line) end
end

local playerStats={strength=true,intelligence=true,wisdom=true,dexterity=true,["manual dexterity"]=true,agility=true,constitution=true,charisma=true,will=true,presence=true,perception=true,luck=true,voice=true,appearance=true}
local function parseStatIncrease(line,character,now)
  -- Accept current and legacy stat names, not arbitrary "has increased" prose.
  local stat=line:lower():match("^your ([%a ]+) has increased!$")
  if stat and playerStats[stat] then return builtIn("ALL",line,nil,character,now,line) end
end

local function parseAssistanceRequest(line,character,now)
  local speaker,room,pending=line:match('^%[GUIDE%] '..activeName..' %(room (%d+)%) requests your assistance%.%s+%((%d+) total requests pending%.%)$')
  if not speaker then return nil end
  local message="requests your assistance in room "..room.." ("..pending.." total requests pending)."
  return builtIn("STAFF",message,{speaker=speaker},character,now,line)
end

local function parseAssistanceCancellation(line,character,now)
  local speaker,pronoun=line:match('^%[GUIDE%] '..activeName..' just canceled (%a+) assistance request%.$')
  if not speaker or not ({his=true,her=true,their=true})[pronoun] then return nil end
  return builtIn("STAFF","just canceled "..pronoun.." assistance request.",{speaker=speaker},character,now,line)
end

local function parseAssistanceHandling(line,character,now)
  local speaker,target,pending=line:match("^%[GUIDE%] "..activeName.." is handling "..activeName.."'s assist%.%s+%((%d+) more pending%.%)$")
  if not speaker then return nil end
  local message="is handling "..target.."'s assist ("..pending.." more pending)."
  return builtIn("STAFF",message,{speaker=speaker,target=target},character,now,line)
end

local function parseReferralHandling(line,character,now)
  local speaker,target,pending=line:match("^%[GM%] "..activeName.." is handling "..activeName.."'s referral%.%s+%((%d+) more pending%.%)$")
  if not speaker then return nil end
  return builtIn("STAFF","is handling "..target.."'s referral ("..pending.." more pending).",{speaker=speaker,target=target},character,now,line)
end

local function parseReferral(line,character,now)
  -- Only the server's numbered list and angle-bracket detail formats qualify.
  -- Ordinary speech or room prose mentioning referrals is not staff traffic.
  local payload=line:match("^%d+%.%s+(.+)$")
  local kind="list"
  if not payload then payload=line:match("^<(.+)$"); kind="detail" end
  if not payload then return nil end
  local speaker,target,account,body=payload:match("^"..activeName.." refers "..activeName.." %(([%w_.%-]+)%):%s+'(.*)$")
  if not speaker then return nil end
  local result=builtIn("STAFF","refers "..target.." ("..account.."): '"..body,{speaker=speaker,target=target},character,now,line)
  -- Internal, transient framing: the controller removes this before storage.
  result.staff_referral=kind
  return result
end

local combatKinds={attack=true,damage=true,danger=true,recovery=true,upkeep=true,spell=true}
local combatActions={attack="attacks",swing="swings",slash="slashes",stab="stabs",bite="bites",claw="claws",kick="kicks",punch="punches",strike="strikes",shoot="shoots",fire="fires",breathe="breathes",charge="charges",pounce="pounces",throw="throws"}
local combatResultKinds={"blow","gouge","kick","punch","shot","slash"}
local function aimedAttack(line,actor,verb,target)
  for _,preposition in ipairs({"at","towards"}) do
    if line:match("^"..actor.." "..verb.." "..preposition.." "..target.."!$") or line:match("^"..actor.." "..verb.." .+ "..preposition.." "..target.."!$") then return true end
  end
  return false
end

local function parseCombat(line,character,now)
  -- Chat capture is independent of highlight switches and ALL membership.
  local lower=line:lower()
  local narrative=lower:match("%f[%a]depicts%f[%A]") or lower:match("%f[%a]shows%f[%A]") or lower:match("%f[%a]reads%f[%A]")
  if lower:sub(1,4)=="you " then
    for own in pairs(combatActions) do
      if aimedAttack(lower,"you",own,".+") then return builtIn("COMBAT",line,nil,character,now,line) end
    end
  elseif lower:sub(1,4)=="the " and not narrative then
    for _,other in pairs(combatActions) do
      if aimedAttack(lower,"the .+",other,"you") then return builtIn("COMBAT",line,nil,character,now,line) end
    end
  end
  local action,result=lower:match("^the (%a+) (.+)$")
  if action=="attack" or action=="swing" or action=="shot" then
    if result=="fumbles!" or result=="fumbles." or result=="badly fumbles." or result=="badly fumbles!" then
      return builtIn("COMBAT",line,nil,character,now,line)
    end
    if require("combat_events").missResult(result) then return builtIn("COMBAT",line,nil,character,now,line) end
    for _,kind in ipairs(combatResultKinds) do
      if result:match("^is an? [%w %-]+ "..kind.." to the .+[%.!]$") then return builtIn("COMBAT",line,nil,character,now,line) end
    end
  end
  local segments=OutputColorizer.parse(line)
  for _,segment in ipairs(type(segments)=="table" and segments or {}) do
    if combatKinds[segment.kind] then return builtIn("COMBAT",line,nil,character,now,line) end
  end
end

local function parseStaffVoice(line,character,now)
  for _,verb in ipairs({"say","ask","exclaim","shout","yell"}) do
    local speaker,target,message=line:match('^You hear the voice of '..name..' '..verb..' '..name..', "(.*)"$')
    if speaker then return builtIn("STAFF",message,{speaker=speaker,target=target},character,now,line) end
    speaker,message=line:match('^You hear the voice of '..name..' '..verb..', "(.*)"$')
    if speaker then return builtIn("STAFF",message,{speaker=speaker},character,now,line) end
  end
end

local function roomCategory(speaker,character)
  local active=trim(character)
  if active and speaker:lower()==active:lower() then return "OWN" end
  return "ROOM"
end

local function parseActiveRoom(line,character,now)
  local active=trim(character)
  if not active then return nil end
  for _,verb in ipairs({"says","asks","exclaims","shouts","yells"}) do
    if verb=="asks" then
      local speaker,target,language,message=line:match("^"..activeName.." asks "..name.." in (.+), \"(.*)\"$")
      if speaker and speaker:lower()==active:lower() then return builtIn("OWN",message,{speaker=speaker,target=target,language=language},character,now,line) end
      speaker,target,message=line:match("^"..activeName.." asks "..name..", \"(.*)\"$")
      if speaker and speaker:lower()==active:lower() then return builtIn("OWN",message,{speaker=speaker,target=target},character,now,line) end
    end
    local speaker,target,language,message=line:match("^"..activeName.." "..verb.." to "..name.." in (.+), \"(.*)\"$")
    if speaker and speaker:lower()==active:lower() then return builtIn("OWN",message,{speaker=speaker,target=target,language=language},character,now,line) end
    speaker,language,target,message=line:match("^"..activeName.." "..verb.." in (.+) to "..name..", \"(.*)\"$")
    if speaker and speaker:lower()==active:lower() then return builtIn("OWN",message,{speaker=speaker,target=target,language=language},character,now,line) end
    speaker,target,message=line:match("^"..activeName.." "..verb.." to "..name..", \"(.*)\"$")
    if speaker and speaker:lower()==active:lower() then return builtIn("OWN",message,{speaker=speaker,target=target},character,now,line) end
    speaker,language,message=line:match("^"..activeName.." "..verb.." in (.+), \"(.*)\"$")
    if speaker and speaker:lower()==active:lower() then return builtIn("OWN",message,{speaker=speaker,language=language},character,now,line) end
    speaker,message=line:match("^"..activeName.." "..verb..", \"(.*)\"$")
    if speaker and speaker:lower()==active:lower() then return builtIn("OWN",message,{speaker=speaker},character,now,line) end
  end
end

local function parseRoom(line,character,now)
  local activeEntry=parseActiveRoom(line,character,now)
  if activeEntry then return activeEntry end
  for _,verb in ipairs({"says","asks","exclaims","shouts","yells"}) do
    if verb=="asks" then
      local speaker,target,language,message=line:match("^"..name.." asks "..name.." in (.+), \"(.*)\"$")
      if speaker then return builtIn(roomCategory(speaker,character),message,{speaker=speaker,target=target,language=language},character,now,line) end
      speaker,target,message=line:match("^"..name.." asks "..name..", \"(.*)\"$")
      if speaker then return builtIn(roomCategory(speaker,character),message,{speaker=speaker,target=target},character,now,line) end
    end
    local speaker,target,language,message=line:match("^"..name.." "..verb.." to "..name.." in (.+), \"(.*)\"$")
    if speaker then return builtIn(roomCategory(speaker,character),message,{speaker=speaker,target=target,language=language},character,now,line) end
    speaker,language,target,message=line:match("^"..name.." "..verb.." in (.+) to "..name..", \"(.*)\"$")
    if speaker then return builtIn(roomCategory(speaker,character),message,{speaker=speaker,target=target,language=language},character,now,line) end
    speaker,target,message=line:match("^"..name.." "..verb.." to "..name..", \"(.*)\"$")
    if speaker then return builtIn(roomCategory(speaker,character),message,{speaker=speaker,target=target},character,now,line) end
    speaker,language,message=line:match("^"..name.." "..verb.." in (.+), \"(.*)\"$")
    if speaker then return builtIn(roomCategory(speaker,character),message,{speaker=speaker,language=language},character,now,line) end
    speaker,message=line:match("^"..name.." "..verb..", \"(.*)\"$")
    if speaker then return builtIn(roomCategory(speaker,character),message,{speaker=speaker},character,now,line) end
  end
end

function Parser.parse(line,character,now)
  line=plain(line)
  if not line then return nil end
  local world=parseWorldNotice(line,character,now)
  if world then return world end
  local statIncrease=parseStatIncrease(line,character,now)
  if statIncrease then return statIncrease end
  local assistance=parseAssistanceRequest(line,character,now)
  if assistance then return assistance end
  local cancellation=parseAssistanceCancellation(line,character,now)
  if cancellation then return cancellation end
  local handling=parseAssistanceHandling(line,character,now)
  if handling then return handling end
  local referralHandling=parseReferralHandling(line,character,now)
  if referralHandling then return referralHandling end
  local referral=parseReferral(line,character,now)
  if referral then return referral end
  local staffVoice=parseStaffVoice(line,character,now)
  if staffVoice then return staffVoice end
  for _,rule in ipairs(rules) do
    local captures={line:match(rule.pattern)}
    if #captures>0 then
      return builtIn(rule.category,captures[rule.message],{speaker=captures[rule.speaker]},character,now,line)
    end
  end
  local target,language,message=line:match('^You ask '..name..' in (.+), "(.*)"$')
  if target then return builtIn("OWN",message,{speaker=trim(character),target=target,language=language},character,now,line) end
  target,message=line:match('^You ask '..name..', "(.*)"$')
  if target then return builtIn("OWN",message,{speaker=trim(character),target=target},character,now,line) end
  target,language,message=line:match('^You say to '..name..' in (.+), "(.*)"$')
  if target then return builtIn("OWN",message,{speaker=trim(character),target=target,language=language},character,now,line) end
  language,target,message=line:match('^You say in (.+) to '..name..', "(.*)"$')
  if language then return builtIn("OWN",message,{speaker=trim(character),target=target,language=language},character,now,line) end
  language,message=line:match('^You say in (%u[%a\'%-]*), "(.*)"$')
  if language then return builtIn("OWN",message,{speaker=trim(character),language=language},character,now,line) end
  target,message=line:match('^You say to '..name..', "(.*)"$')
  if target then return builtIn("OWN",message,{speaker=trim(character),target=target},character,now,line) end
  message=line:match("^You say (.+)$")
  if message then return builtIn("OWN",message,{speaker=trim(character)},character,now,line) end
  local speaker,message=line:match("^"..name.." whispers to you, \"(.*)\"$")
  if speaker then return builtIn("WHISPER",message,{speaker=speaker,target=trim(character)},character,now,line) end
  speaker,message=line:match("^"..name.." whispers, \"(.*)\"$")
  if speaker then return builtIn("WHISPER",message,{speaker=speaker,target=trim(character)},character,now,line) end
  local target
  target,message=line:match("^You whisper to "..name..", \"(.*)\"$")
  if target then return builtIn("WHISPER",message,{speaker=trim(character),target=target},character,now,line) end
  local combat=parseCombat(line,character,now)
  if combat then return combat end
  return parseRoom(line,character,now)
end

function Parser.custom(category,text,metadata,character,now)
  category=Parser.category(category)
  if not category then return nil,"invalid chat category" end
  metadata=type(metadata)=="table" and metadata or {}
  local result=entry(category,text,metadata,character,metadata.timestamp or now,"custom",metadata.line or text)
  if not result then return nil,"chat text is empty" end
  return result
end

return Parser
