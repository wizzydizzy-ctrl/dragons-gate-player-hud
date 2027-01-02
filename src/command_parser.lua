local Parser={}

-- Input is already trimmed and stripped of ANSI. Match game prompts only,
-- never a quoted mention of a creator step or the character's actual name.
function Parser.isCreationScreen(line)
  if #line>512 or #line<10 then return false end
  if not line:find("?",1,true) and not line:find("Step ",1,true)
      and not line:find("Character Creator",1,true) and not line:find("Finally,",1,true) then return false end
  if line:find("Step ",1,true) then
    local step=line:match("^┌─ (.-) ─.*┐$") or line
    local n,total=step:match("^Step (%d+) of (%d+) [^%w]+ %a")
    if n and (total=="10" or total=="3") and tonumber(n)>=1 and tonumber(n)<=tonumber(total) then return true end
  end
  return line=="Dragon's Gate Character Creator" or line:match("^│%s*Dragon's Gate Character Creator%s*│$")~=nil
    or line:match("^How would you like to begin %(1%-2%) %[1%] %?")~=nil
    or line:match("^Method %(1%-3%) %[1%] %?")~=nil
    or line:match("^Finally, please select a first and last name for your character%.")~=nil
    or line:match("^First name%s*%?")~=nil or line:match("^Last name%s*%?")~=nil
    or line:match("^>?%s*reroll%s+done%s+%?%s*help$")~=nil
    or line:match("^>?%s*<stat>%s+<label>%s+auto%s+%a+%s+reroll%s+done%s+%?%s*help$")~=nil
end
local Runes=require("rune_variables")
local ATTR_ORDERS={
  {"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"},
  {"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","VOI","PER","APP"},
}
local RANKS={awful="Awful",poor="Poor",low="Low",aver="Aver",fair="Fair",good="Good",great="Great",excel="Excel",super="Super",superb="Superb",godly="Godly"}
local GAME_MONTHS={tanei=1,odeth=2,daleth=3,majus=4,mateth=5,rina=6}
local function clean(value)
  return tostring(value or ""):gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("%s+$","")
end
local function trim(value) return clean(value):match("^%s*(.-)%s*$") end
local function infoLine(value)
  return trim(value):gsub("^%[%d+%]%s+%d+/%d+%s+hp,%s+%d+/%d+%s+ftg%s*>%s*",""):gsub("^>%s*","")
end
local function isPrompt(value)
  local line=clean(value)
  return line:match("^>%s*$")~=nil or line:match("^%[%d+%]%s+%d+/%d+%s+hp,%s+%d+/%d+%s+ftg%s*>%s*$")~=nil
end
local function hasPrompt(lines) for _,raw in ipairs(lines or {}) do if isPrompt(raw) then return true end end return false end
Parser.isPrompt=isPrompt
-- Strict physical row for removal between owned reports. Do not normalize
-- control characters or accept any command or text following the prompt.
function Parser.isRefreshVitalsPrompt(value)
  return type(value)=="string" and #value<=128
    and value:match("^ *%[%d+%] +%d+/%d+ +hp, +%d+/%d+ +ftg *> *$")~=nil
end
local function infoBoundary(line)
  line=trim(line)
  local lower=line:lower()
  return line=="" or isPrompt(line) or lower:match("^hp:%s*") or lower:match("^str%s*$") or lower:match("^str%s+int%s+wis") or lower:match("^use:%s+info")
end
local function infoBlock(lines,startPattern,limit)
  for start=1,#lines do
    local first=infoLine(lines[start])
    if first:match(startPattern) then
      local parts={first}
      for index=start+1,math.min(#lines,start+(limit or 6)) do
        local line=infoLine(lines[index]); if infoBoundary(line) then break end; parts[#parts+1]=line
      end
      return table.concat(parts," ")
    end
  end
  return ""
end

function Parser.parseInventory(lines)
  local result={items={}}; local section
  for _,raw in ipairs(lines or {}) do
    local line=clean(raw)
    if trim(line)=="Items equipped:" then section="equipped"
    elseif trim(line)=="Items carried:" then section="carried" end
    local name,weight,tail=line:match('^%s*%[%s*%d+%]%s+"(.-)".-%[([%d%.]+)%s+lbs?%](.-)%s*$')
    -- Never reinterpret an indexed row as an unnumbered item. The current
    -- player format needs an inventory section; legacy period rows still work.
    if not name and not line:match("^%s*%[") then
      name,weight,tail=line:match("^%s+(.-)%s+%[([%d%.]+)%s+lbs?%](.-)%s*$")
      if name then
        name=trim(name); tail=trim(tail)
        if tail=="." then tail="" elseif not section then name=nil end
        if name=="" then name=nil end
      end
    end
    local location
    if name then
      tail=trim(tail)
      if tail~="" then
        -- Location is display data, never a command. Reject unrelated trailing
        -- prose instead of silently accepting an incomplete inventory row.
        local wrapped=tail:match("^%b()$")
        location=wrapped and wrapped:sub(2,-2) or nil
        if location then location=trim(location) end
        if not location or location=="" or #location>80 or location:find("%c") then name=nil end
      end
    end
    weight=tonumber(weight)
    if name and weight then result.items[#result.items+1]={name=name,weight=weight,section=section,location=location} end
    local silver,gold=trim(line):match("^You have (%d+) silver pieces? and (%d+) gold pieces?%.$")
    if silver then result.silver,result.gold=tonumber(silver),tonumber(gold) end
    if section and not name and line:find("lbs?%]") then result.incomplete=true end
    local total=line:match("^Your inventory totals ([%d%.]+) lbs?%.$")
    if total then result.total_weight=tonumber(total); return result end
  end
  return nil,"incomplete inventory response"
end

-- The Barbarian status uses BERSERK! while history and style keys use
-- plain stance names. No other stance accepts punctuation.
function Parser.stanceToken(value)
  if not value then return nil end
  local word,bang=value:match("^([A-Za-z]+)(!?)$")
  if word and word:lower()=="berserk" then return "Berserk" end
  if bang=="" then return word end
end

local COMBAT_FIELDS={
  {label="Body Armor",key="body_armor",pattern="^(%d+)%%%.$"},
  {label="OR",key="or_rating",pattern="^(%d+)$"},
  {label="DR",key="dr",pattern="^(%d+)$"},
  {label="Move Rate",key="move",pattern="^(%d+)%s*/%s*(%d+)%s+UDs$"},
  {label="Dam Bonus",key="damage_bonus",pattern="^(%S+)$"},
  {label="Stance",key="stance",parse=Parser.stanceToken},
}
local function combatStart(line)
  for _,field in ipairs(COMBAT_FIELDS) do
    if line:sub(1,#field.label+1)==field.label..":" then return true end
  end
  return false
end
local function combatRow(row,result)
  local fields={}
  for _,field in ipairs(COMBAT_FIELDS) do
    local cursor=1
    while true do
      local first,last=row:find(field.label..":",cursor,true); if not first then break end
      if first==1 or row:sub(first-1,first-1):match("%s") then fields[#fields+1]={first=first,last=last,field=field} end
      cursor=last+1
    end
  end
  table.sort(fields,function(a,b) return a.first<b.first end)
  for index,entry in ipairs(fields) do
    local value=trim(row:sub(entry.last+1,fields[index+1] and fields[index+1].first-1 or #row))
    if entry.field.key=="damage_bonus" then value=value:gsub("%s*/%s*","/") end
    local first,second
    if entry.field.parse then first=entry.field.parse(value)
    else first,second=value:match(entry.field.pattern) end
    if first then
      local key=entry.field.key
      if key=="move" then result.move={current=tonumber(first),maximum=tonumber(second)}
      elseif key=="damage_bonus" or key=="stance" then result[key]=first
      else result[key]=tonumber(first) end
    end
  end
end
function Parser.parseStance(value)
  local line=infoLine(value)
  local label=line:match("^Stance:%s*(%S+)$")
  if label then return Parser.stanceToken(label) end
  local stance,tail=line:match("^Attack strategy set to:%s*(%S+)(.*)$")
  -- Explanatory prose is only allowed after --.
  if stance and (tail=="" or tail:match("^%s+%-%-%s+")) then return Parser.stanceToken(stance) end
  return nil
end
function Parser.parseStatCombat(lines)
  local result={}; local row=""; local parts=0
  for _,raw in ipairs(lines or {}) do
    local line=infoLine(raw); local stance=Parser.parseStance(raw)
    local pending=row:match(":%s*$") or row:match("/%s*$") or row:match("Move Rate:%s*%d+%s*/%s*%d+%s*$")
    local token,rest=line:match("^([A-Za-z%d/%%%.%+%-%!]+)%s*(.*)$")
    local continuation=pending and token and (rest=="" or combatStart(rest) or rest:match("^UDs%f[%A]") or (token=="UDs" and rest=="Dam"))
    continuation=continuation or (row:match("%f[%a]Move%s*$") and line:match("^Rate:")) or (row:match("%f[%a]Dam%s*$") and line:match("^Bonus:"))
    if stance then result.stance=stance; row=""; parts=0
    elseif combatStart(line) or (row~="" and continuation) then
      -- Bound reconstruction and only join labeled rows or unfinished field values.
      -- NPC prose never starts a combat row or an equipment/posture update.
      if parts>=16 then row=""; parts=0 end
      row=row~="" and row.." "..line or line; parts=parts+1; combatRow(row,result)
    else row=""; parts=0 end
    local position=line:match("^You are in the (.-) of the area!$"); if position then result.area_position=position end
    if line:match("^You are still protected by the %d+ hour novice protection%.$") then result.novice_protected=true end
  end
  if next(result)==nil then return nil,"unrecognized stat combat response" end
  return result
end
-- A known equipment noun can also be recognized after an interleaved
-- prompt. For unfamiliar items require an open STATUS list and the game's
-- two-space indent. Never infer an item from a bare sentence elsewhere.
local gear = {}
for word in ([[armor armour mail helm helmet shield sash robes robe dress pants shirt cloak boots shoes
  sandals tabard belt gloves gauntlets pack backpack bag pouch sack sheath ring necklace amulet bracers
  torch lantern boomerang blade sword axe club spear mace dagger dart staff cudgel hammer lance bow
  crossbow blowgun arrow arrows whip pan wand buckler tunic trousers cap hat slippers quiver knife
  apron coat mop bucket talisman broadsword pike rock]]):gmatch("%S+") do gear[word] = true end
local action = {}
for word in ([[you your he she it they its his her their our is are was were here there has have had
  attacks strikes hits misses scratches bites claws draws swings drops picks puts takes gives wields
  glows goes falls speaks says asks tells looks stands sits moves appears vanishes runs turns
  starts stops arrives leaves scurries dies begins seems suddenly]]):gmatch("%S+") do action[word]=true end
function Parser.isReadiedEquipment(s, indented, listRow)
  if not indented and not s:match("^A pair of .+ of [%a'%-]+%.$") then return false end
  local item = s:match("^An? (.+)%.$") or s:match("^Some (.+)%.$")
  if not item or not item:match("^[%a][%w '%-]*$") then return false end
  if #item > 180 or item:match(" %a+s an? ") or item:match(" %a+s the ") then return false end
  for word in item:gmatch("%S+") do if action[word] then return false end end
  if listRow and indented then return true end
  if gear[item:match("(%a+)$")] then return true end
  -- Split at the last "of" so a pair of boots of wandering retains its
  -- equipment noun. Accept a single enchantment or a proper name.
  local base, suffix = item:match("^(.+) of ([%a][%a'%- ]*)$")
  if not base or not gear[base:match("(%a+)$")] then return false end
  return suffix:match("^%u") ~= nil or not suffix:find(" ", 1, true)
end

function Parser.parseStat(lines)
  if not hasPrompt(lines) then return nil,"incomplete stat response" end
  local result=Parser.parseStatCombat(lines); if not result then return nil,"unrecognized stat response" end
  -- A fragment of STAT (or incidental prose) cannot revoke protection.
  if result.novice_protected==nil and result.or_rating and result.dr and result.body_armor then
    result.novice_protected=false
  end
  local reading=false
  for _,raw in ipairs(lines or {}) do
    local line=clean(raw)
    local message=infoLine(raw)
    if message=="You are seated." or message=="You are lying down." or message=="You are sitting."
        or message=="You are standing." then result.posture_message=message end
    if message=="::: Equipment Readied :::" then result.equipment={}; reading=true
    elseif reading then
      local item=line:match("^%s+(.+)%.$")
      if not item and Parser.isReadiedEquipment(line,false) then item=line:sub(1,-2) end
      if item then result.equipment[#result.equipment+1]=item elseif trim(line)~="" then reading=false end
    end
  end
  return result
end

-- Some biographies append a profession or an entire clerical order.
-- Keep multiword races together and retain Dragon stage details verbatim.
local function infoRace(text)
  local stage,name=text:match("^(%l+) (%u[%a'%-]* Elf)%f[%A]")
  if not name then stage,name=text:match("^(%l+) (%u[%a'%-]*) ") end
  if name then return name,stage end
  local race=text:match("(%S+)$")
  if race then return race,trim(text:sub(1,#text-#race)) end
end

function Parser.parseInfo(lines)
  lines=lines or {}
  local result={physical={},attributes={}}
  local biography=infoBlock(lines,"^You are .-,",64)
  local _,last,full,description,age,alignment,sex,stageAndRace,height,weight=biography:find('^You are ([^,"]+), ([^"]-) (%d+) year old (%S+) (%S+) (.-)%.%s+You are (.-) and weigh (%d+%.?%d*) lbs%.')
  if full then
    local race,stage=infoRace(trim(stageAndRace))
    if race then
      result.character={full_name=full,alignment=alignment,race=race}
      result.physical={description=description,age=tonumber(age),sex=sex,life_stage=stage~="" and stage or nil,height=height,weight=tonumber(weight)}
      local tail=trim(biography:sub(last+1)):gsub("%s+"," "); local lower=tail:lower(); local stop
      for _,needle in ipairs({" hp:"," str int wis"," use: info"}) do local at=lower:find(needle,1,true); if at and (not stop or at<stop) then stop=at end end
      if stop then tail=trim(tail:sub(1,stop-1)) end; result.condition_text=tail
    end
  end
  local vitals=infoBlock(lines,"^HP:%s*",3)
  local hp,hpMax=vitals:match("HP:%s*(%d+%.?%d*)%s+of%s+(%d+%.?%d*)")
  local fatigue,fatigueMax=vitals:match("Ftg:%s*(%d+%.?%d*)%s+of%s+(%d+%.?%d*)")
  local carry,carryMax=vitals:match("Carry:%s*(%d+%.?%d*)%s+of%s+(%d+%.?%d*)%s+lbs?%.")
  if hp or fatigue or carry then result.vitals={hp=tonumber(hp),hp_max=tonumber(hpMax),fatigue=tonumber(fatigue),fatigue_max=tonumber(fatigueMax),carry=tonumber(carry),carry_max=tonumber(carryMax)} end

  local headerEnd,headerAttrs,baseCount
  for _,attrs in ipairs(ATTR_ORDERS) do
    for start=1,#lines do
      local expected=1
      for index=start,math.min(#lines,start+#attrs+1) do
        local words={}; for word in trim(lines[index]):gmatch("[%a]+") do words[#words+1]=word:lower() end
        if index==start and words[1]~="str" then break end
        for _,word in ipairs(words) do
          if expected<=#attrs then
            if word~=attrs[expected]:lower() then expected=0; break end
            expected=expected+1
          end
        end
        if expected==#attrs+1 then
          headerEnd=index; headerAttrs={}; baseCount=#attrs
          for n,key in ipairs(attrs) do headerAttrs[n]=key end
          -- MP is optional INFO data, not a twelfth autoroller characteristic.
          if words[#words]=="mp" then headerAttrs[#headerAttrs+1]="MP"
          elseif lines[index+1] and trim(lines[index+1]):lower()=="mp" then
            headerAttrs[#headerAttrs+1]="MP"; headerEnd=index+1
          end
          break
        end
        if expected==0 then break end
      end
      if headerEnd then break end
    end
    if headerEnd then break end
  end
  if headerEnd then
    for start=headerEnd+1,math.min(#lines,headerEnd+#headerAttrs+2) do
      local values={}; local index=start; local valid=true
      while #values<#headerAttrs and index<=math.min(#lines,headerEnd+#headerAttrs+2) do
        local found=0
        for word in trim(lines[index]):gmatch("[%a]+") do
          local rank=RANKS[word:lower()]; if not rank then valid=false; break end
          values[#values+1]=rank; found=found+1
        end
        if not valid or found==0 then
          -- The optional MP value can be absent or incomplete without losing
          -- the eleven characteristic ranks already confirmed before it.
          if not valid and #values>=baseCount and found>0 then index=index+1 end
          break
        end
        index=index+1
      end
      if #values>=baseCount and #values<=#headerAttrs then
        for n,key in ipairs(headerAttrs) do result.attributes[key]=values[n] end
        result.attribute_values={}
        -- Preserve numeric values when the server supplies them. A malformed
        -- or partial numeric row must not erase the confirmed rank strings.
        local numbers={}; local cursor=index; local numericValid=true
        while #numbers<#headerAttrs and cursor<=math.min(#lines,index+#headerAttrs) do
          local numericLine=trim(lines[cursor])
          if numericLine=="" then break end
          local row={}
          for token in numericLine:gmatch("%S+") do
            if not token:match("^%d+$") or #token>6 then numericValid=false; break end
            row[#row+1]=tonumber(token)
          end
          if not numericValid then
            -- Help/prompt text ends a complete eleven-value row when optional
            -- MP is absent. Never accept a partly numeric malformed row.
            if #row==0 and #numbers>=baseCount then numericValid=true end
            break
          end
          if #row==0 then break end
          for _,number in ipairs(row) do numbers[#numbers+1]=number end
          cursor=cursor+1
        end
        if numericValid and (#numbers==baseCount or #numbers==#headerAttrs) then
          for n,key in ipairs(headerAttrs) do result.attribute_values[key]=numbers[n] end
        end
        break
      end
    end
  end
  if not result.physical.age and not result.attributes.STR and not result.vitals then return nil,"unrecognized info response" end
  return result
end

-- The language being spoken is explicit. The known-language list is not
-- ordered by preference and can span several rows on staff characters.
function Parser.languageLine(raw)
  local name=infoLine(raw):match("^Current language:%s+(%u[%a'%-]*)%.$")
  if name and #name<=32 then return name end
end

-- A live switch is visible game output, never an INFO LANGUAGES heading.
function Parser.languageChange(raw)
  local name=infoLine(raw):match("^You are now speaking (%u[%a'%-]*)%.$")
  if name and #name<=32 then return name end
end

function Parser.parseLanguages(lines)
  local current
  for _,raw in ipairs(lines or {}) do
    local name=Parser.languageLine(raw)
    if name then
      if current and current~=name then return nil,"ambiguous language response" end
      current=name
    end
  end
  if current then return {current=current} end
  return nil,"missing current language"
end

function Parser.parseReligion(lines)
  if not hasPrompt(lines) then return nil,"incomplete religion response" end
  local result={}
  for _,raw in ipairs(lines or {}) do
    local line=clean(raw)
    local rank,deity=line:match("^You are an? (.-) follower of (.-)%.$")
    if rank then result.rank=rank; result.deity=deity end
    if line:match("^You have not yet dedicated to a deity%.$") then result.rank="None"; result.deity="None" end
    local favors=line:match("^You have earned (%d+) favors?%.$")
    if favors then result.favors=tonumber(favors) end
    local balance,alignment=line:match("^You are (.-) within your (.-) alignment%.$")
    if balance then result.balance=balance; result.alignment=alignment end
  end
  if not result.rank or not result.deity then return nil,"unrecognized religion response" end
  return result
end

local RUNE_HEADER="You have the following elemental runes available to you..."
local RUNE_MODIFIERS="You may use the following modifier runes upon them..."
local RUNE_SHAPES="You may use them with the following shapes..."
local RUNE_FOOTER="See INFO RUNESPELLS for memorized corridors."
local CHAT_SPEAKER="[%w_%-'][%w_%-' ]*"
local CHAT_VERBS={"says","asks","exclaims","shouts","yells","whispers","thinks"}
local VOICE_VERBS={"say","ask","exclaim","shout","yell"}
local function responseChatter(line)
  if line:match("^%[GM%]") or line:match("^%[GUIDE%]")
    or line:match("^%*%* .- just arrived in the world%.$")
    or line:match("^%*%* .- has left the world")
    or line:match('^'..CHAT_SPEAKER..' %([A-Z]+%):%s*"')
    or line:match("^"..CHAT_SPEAKER.." sends: ")
    or line:match("^You say %S")
    or line:match('^You ask '..CHAT_SPEAKER..', "')
    or line:match('^You ask '..CHAT_SPEAKER..' .-, "')
    or line:match('^You whisper to '..CHAT_SPEAKER..', "')
    or line:match("^You pick up "..CHAT_SPEAKER.."'s [%a ]+ link, \"")
    or line:match("^"..CHAT_SPEAKER.." picks up "..CHAT_SPEAKER.."'s mental link, \"")
    or line:match("^You pick up "..CHAT_SPEAKER.."'s thoughts, \"")
    or line:match("^You pick up "..CHAT_SPEAKER.."'s thoughts echoing through the area, \"")
    or line:match("^You now feel more skilled in .-%.$")
    or line:match("^You now feel prepared to train further in .-%.$")
    or line:match("^Your [%a ]+ has increased!$")
    or line=="Due to your diligent training, you have gained additional fatigue!" then return true end
  -- Match chat framing, not the quoted payload: a player can mention any
  -- rune/count in speech or a link without adding it to the renewal list.
  for _,verb in ipairs(CHAT_VERBS) do
    if line:match('^'..CHAT_SPEAKER..' '..verb..', "')
      or line:match('^'..CHAT_SPEAKER..' '..verb..' .-, "') then return true end
  end
  for _,verb in ipairs(VOICE_VERBS) do
    if line:match('^You hear the voice of '..CHAT_SPEAKER..' '..verb..', "')
      or line:match('^You hear the voice of '..CHAT_SPEAKER..' '..verb..' .-, "') then return true end
  end
  return false
end
function Parser.runeHeader(value)
  return trim(value)==RUNE_HEADER
end
function Parser.runeSectionBoundary(value)
  local line=trim(value)
  if line==RUNE_MODIFIERS then return "modifiers" end
  if line==RUNE_SHAPES then return "shapes" end
  if line==RUNE_FOOTER then return "footer" end
end

function Parser.parseRunes(lines,tableBoundary)
  local result={items={}}; local seen={}; local header=false; local complete=false; local tail=false; local empty=false
  for _,raw in ipairs(lines or {}) do
    local line=clean(raw)
    if trim(line)==RUNE_HEADER then
      if header then return nil,"repeated rune response header" end
      header=true
    elseif header and isPrompt(line) then complete=true; break
    elseif header and Parser.runeSectionBoundary(line) then tail=true
    elseif header and not tail and trim(line)=="None." then
      if empty or #result.items>0 then return nil,"conflicting empty rune list" end
      empty=true
    elseif header and not tail and not responseChatter(trim(line)) then
      local cursor=1
      while true do
        local first,last,name,remaining=line:find("([%a][%a%s%-]-)%s*%-%s*(%d+)%s+weaves?%s+remain",cursor)
        if not first then break end
        name=name:match("^%s*(.-)%s*$"):gsub("%s+"," ")
        if name~="" then
          if empty or not Runes.validName(name) then return nil,"invalid rune row" end
          local key,count=name:lower(),tonumber(remaining)
          if seen[key]~=nil and seen[key]~=count then return nil,"conflicting rune counts" end
          if seen[key]==nil then result.items[#result.items+1]={name=name:gsub("^%l",string.upper),remaining=count}; seen[key]=count end
        end
        cursor=last+1
      end
    end
  end
  -- Known modifier/shape headings prove the elemental table has ended. This
  -- optional flag is for an immediate sidebar preview, never a spending queue.
  if not complete and not (tableBoundary==true and header and tail) then return nil,"incomplete rune response" end
  if not header then return nil,"unrecognized rune response" end
  -- Reject aliases that would collide in the HUD before any preview or action.
  if not Runes.snapshot(result.items) then return nil,"invalid or ambiguous rune list" end
  table.sort(result.items,function(a,b) if a.remaining~=b.remaining then return a.remaining<b.remaining end; return a.name:lower()<b.name:lower() end)
  return result
end

function Parser.parseSkills(lines,tableBoundary)
  -- Only the owned collector supplies this flag after a table-ending blank
  -- survives one event-loop turn. A header or a partial row is never enough.
  local result={items={}}; local header=false; local complete=tableBoundary==true
  for _,raw in ipairs(lines or {}) do
    local line=clean(raw)
    if line:match("^%s*Skill%s+Remain%s+Level%s*$") then header=true
    elseif header and isPrompt(line) then complete=true
    elseif header then
      local name,remain,level=line:match("^%s*(.-)%s+(%d+)%s+(%d+)%s*$")
      if name and name~="" then result.items[#result.items+1]={name=name:gsub("^%*",""),remain=tonumber(remain),level=tonumber(level)} end
    end
  end
  if not complete then return nil,"incomplete skill response" end
  if not header or #result.items==0 then return nil,"unrecognized skill response" end
  table.sort(result.items,function(a,b)
    if a.level~=b.level then return a.level>b.level end
    if a.remain~=b.remain then return a.remain<b.remain end
    return a.name:lower()<b.name:lower()
  end)
  return result
end

-- Automated renew/train requests must not act on a partially parsed table.
-- Manual/startup parsing remains tolerant of unrelated output; owned actions
-- validate every table row and parse only the vetted rows below.
function Parser.validateActionResponse(command,lines,tableBoundary)
  if command~="skill" and command~="info mag" and command~="info magic" and command~="info magick" then return true,nil,lines end
  if type(lines)~="table" or #lines>1024 then return nil,"The game response could not be confirmed. No actions were sent." end
  local header=false; local vetted={}; local complete=false; local rows=0; local runeTail; local emptyRunes=false
  for _,raw in ipairs(lines) do
    local line=trim(raw)
    local isHeader=command=="skill" and line:match("^Skill%s+Remain%s+Level$")
      or command~="skill" and line==RUNE_HEADER
    if isHeader then
      if header then return nil,"The game response changed while refreshing. Try again; no actions were sent." end
      header=true; vetted[#vetted+1]=line
    elseif header then
      if isPrompt(line) then vetted[#vetted+1]=line; complete=true; break end
      local boundary=command~="skill" and Parser.runeSectionBoundary(line)
      if boundary then
        runeTail=boundary; vetted[#vetted+1]=line
      elseif line=="" then vetted[#vetted+1]=line
      elseif responseChatter(line) then -- Never reinterpret interleaved chat as a data row.
      elseif runeTail then
        -- Modifiers and shapes are labels, not rune counts or commands. Never
        -- let a weave-like tail row become an extra renewal target.
        if runeTail=="footer" or #line>4096 or not (line:match("^[A-Za-z][A-Za-z ]*$") or line=="None.") then
          return nil,"The game response contained an unreadable rune section. Refresh it and try again; no actions were sent."
        end
      elseif command~="skill" and line=="None." then
        if emptyRunes or rows>0 then return nil,"Conflicting empty rune list. No actions were sent." end
        emptyRunes=true; vetted[#vetted+1]=line
      else
        local valid=true
        if emptyRunes or #line>4096 or line:find("%c") then valid=false
        elseif command=="skill" then
          local name= line:match("^(.-)%s+%d+%s+%d+$")
          name=name and name:gsub("^%*","")
          valid=name and #name<=2048 and name:match("^[A-Za-z][A-Za-z /'%-]*$")~=nil
        else
          local remaining=line; local count=0
          while remaining~="" do
            local _,finish,rune=remaining:find("^([A-Za-z][A-Za-z %-]-)%s*%-%s*%d+%s+weaves?%s+remain")
            local name=rune and rune:match("^%s*(.-)%s*$"); local last=finish
            if not last or not Runes.validName(name) then valid=false; break end
            count=count+1
            remaining=remaining:sub(last+1)
            -- Adjacent columns require whitespace, not an attached suffix.
            if remaining~="" and not remaining:match("^%s+") then valid=false; break end
            remaining=remaining:match("^%s*(.-)%s*$")
            if count>256 then valid=false; break end
          end
        end
        if not valid then return nil,"The game response contained an unreadable row. Refresh it and try again; no actions were sent." end
        rows=rows+1
        vetted[#vetted+1]=line
      end
    end
  end
  if command=="skill" and rows>0 and trim(lines[#lines])=="" then complete=true end
  if command~="skill" and tableBoundary==true and runeTail then complete=true end
  if not header or not complete then return nil,"The game response was incomplete. Try again; no actions were sent." end
  return true,nil,vetted
end

-- The game date is authoritative. Never substitute the server's wall clock.
function Parser.gameTimeLine(line)
  local day,monthName,year,hour,minute=line:match("^Today is the (%d%d?)%a* day of (%a+) in the year (%d+)%. The time is (%d%d?):(%d%d)%.$")
  if hour then
    local month=GAME_MONTHS[monthName:lower()]
    if month and tonumber(hour)<24 and tonumber(minute)<60 and tonumber(day)>=1 then
      -- The server has returned the 61st and 62nd in some months.
      return {hour=tonumber(hour),minute=tonumber(minute),day=tonumber(day),month=month,month_name=monthName,year=tonumber(year),days_per_month=math.max(60,tonumber(day)),months_per_year=6}
    end
    return
  end
  local meridiem,oldDay,oldMonth,oldYear
  hour,minute,meridiem,oldDay,oldMonth,oldYear=line:match("^It is now (%d%d?):(%d%d) ([ap]m) on the (%d+)%a* day of the (%d+)%a* month in the year (%d+)%.$")
  if hour and tonumber(hour)>=1 and tonumber(hour)<=12 and tonumber(minute)<60 then
    hour=tonumber(hour)%12+(meridiem=="pm" and 12 or 0)
    return {hour=hour,minute=tonumber(minute),day=tonumber(oldDay),month=tonumber(oldMonth),year=tonumber(oldYear)}
  end
end

function Parser.timeFooter(line)
  local text=line:match("^You have been adventuring for (.+) this session%.$")
  if not text then return false end
  for _,unit in ipairs({"day","hr","min","sec"}) do
    local part="^%d+ "..unit.."s?"
    if text:match(part.."$") then return true end
    text=text:gsub(part..", ","")
  end
  return false
end

function Parser.parseTime(lines)
  if not hasPrompt(lines) then return nil,"incomplete time response" end
  for _,raw in ipairs(lines or {}) do
    local result=Parser.gameTimeLine(trim(raw):gsub("^\7",""):gsub(" +"," "))
    if result then return result end
  end
  return nil,"unrecognized time response"
end

function Parser.isComplete(command,lines)
  local fn={inventory=Parser.parseInventory,stat=Parser.parseStat,info=Parser.parseInfo,["info religion"]=Parser.parseReligion,["info languages"]=Parser.parseLanguages,["info mag"]=Parser.parseRunes,["info magic"]=Parser.parseRunes,["info magick"]=Parser.parseRunes,skill=Parser.parseSkills,time=Parser.parseTime}
  if not fn[command] or type(lines)~="table" or #lines==0 or not isPrompt(lines[#lines]) then return false end
  if command=="info mag" or command=="info magic" or command=="info magick" then
    -- A recognized response ends at the prompt even when its counts are bad;
    -- finish() must reject it promptly, not stall on a parser failure.
    for _,line in ipairs(lines) do if trim(line)==RUNE_HEADER then return true end end
    return false
  end
  return fn[command](lines)~=nil
end
return Parser
