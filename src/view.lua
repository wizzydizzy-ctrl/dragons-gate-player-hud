local Navigation=require("navigation")
local InventoryCare=require("inventory_care_view")
local Layout=require("layout")
local MapCatalog=require("map_catalog")
local ColorStyles=require("color_styles")
local ColorPreferences=require("color_preferences")
local MAX_CUSTOM_RULES=ColorPreferences.MAX_CUSTOM_RULES
local Sounds=require("chat_sounds")
local Channels=require("chat_channels")
local ChatSize=require("chat_size")
local chatSizeControls={"smaller","larger","compact","normal","large","reset"}
local RollerAudio=require("autoroller_audio")
local Roller=require("autoroller")
local SkillSort=require("skill_sort")
local SkillSettingsView=require("skill_settings_view")
local RefreshSettings=require("settings")
local MapPanel=require("map_panel")
local View={}; View.__index=View
local mainInputAlignmentTooltip="Align input with main display (left edge only). Input ends before Mudlet's native Search/status controls, which stay visible on the right. Your normal input, draft, history, and aliases remain available. OFF restores the previous input style and compact-input preference."
function View.withFont(text,size) return "<span style='font-size:"..tonumber(size).."px'>"..text.."</span>" end
function View.raiseCards(cards)
  for _,card in ipairs(cards or {}) do
    if card and card.raise then
      card:raise()
      if card.report_indicator then card.report_indicator:raise() end
    end
  end
end
function View.monospaceFont(available)
  available=type(available)=="table" and available or {}
  for _,name in ipairs({"DejaVu Sans Mono","Liberation Mono","Consolas","Menlo","Monaco","Courier New","Courier","Monospace"}) do if available[name] then return name end end
  return "Courier New"
end
local function esc(v) return tostring(v or ""):gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;") end
local function safeText(v) return esc(tostring(v or ""):gsub("%c"," ")) end
local function safeChatText(v) return tostring(v or ""):gsub("%c"," ") end
local function viewCopy(value) if type(value)~="table" then return value end; local out={}; for key,item in pairs(value) do out[key]=viewCopy(item) end; return out end
local function groupedNumber(value)
  local text=tostring(math.floor(tonumber(value) or 0)); local changed
  repeat text,changed=text:gsub("^(-?%d+)(%d%d%d)","%1,%2") until changed==0
  return text
end
local chat_colors={ROOM="text",OWN="jade",WHISPER="#d49bc8",MENTAL="#a6a3e8",PSYCIAN="#c6a3e8",ESP="#a6a3e8",DRAGON="#d9a869",SECIAN="#8fcbd4",CONTACT="#8bc6b0",STAFF="#e09672",COMBAT="#e46c62",WORLD="#9eafc6"}
local CHAT_DISPLAY_LIMIT=1000
local CHAT_NATIVE_LINES=100000
local CHAT_NATIVE_DELETE_BATCH=1000
local chat_record_fields={"schema","timestamp","character","category","speaker","target","language","message","line","source"}
local function chatEntryEqual(left,right)
  if type(left)~="table" or type(right)~="table" then return false end
  for _,field in ipairs(chat_record_fields) do
    local value=left[field]; local kind=type(value)
    if kind~="nil" and kind~="string" and kind~="number" and kind~="boolean" then return false end
    if value~=right[field] then return false end
  end
  return true
end
local function lastChatLine(output)
  local ok,line=pcall(function() return output:getLastLineNumber() end)
  line=ok and tonumber(line) or nil
  if line and line>=0 and line<math.huge and line==math.floor(line) then return line end
end
local function chatScroll(output,ranges)
  local okCurrent,current=pcall(function() return output:getScroll() end)
  local okLast,last=pcall(function() return output:getLastLineNumber() end)
  if not okCurrent or not okLast or current==nil or last==nil then return {at_bottom=true,line=0} end
  local state={at_bottom=current>=last,line=current}
  if not state.at_bottom then
    for index,range in ipairs(ranges or {}) do
      if current>=range.first and current<=range.last then
        state.entry=range.entry; state.index=index; state.offset=current-range.first; break
      end
    end
  end
  return state
end
local function restoreChatScroll(output,state,ranges)
  if state.at_bottom then pcall(function() output:scrollTo() end); return end
  local ok,last=pcall(function() return output:getLastLineNumber() end)
  local line=state.line
  for index,range in ipairs(ranges or {}) do
    if chatEntryEqual(range.entry,state.entry) or (state.entry==nil and index==state.index) then
      line=range.first+math.min(math.max(0,state.offset or 0),range.last-range.first); break
    end
  end
  pcall(function() output:scrollTo(math.min(line,(ok and tonumber(last)) or line)) end)
end
function View.chatLine(entry,t,timestamps,colorConfig,colorOptions)
  entry=Channels.project(type(entry)=="table" and entry or {})
  local category=tostring(entry.category or "CHAT"):upper()
  local color=chat_colors[category] or t.accent
  if color=="text" then color=t.text elseif color=="jade" then color=t.jade end
  local style
  if category=="WORLD" then
    colorConfig=type(colorConfig)=="table" and colorConfig or {}
    colorOptions=type(colorOptions)=="table" and colorOptions or {}
    local id=entry.message=="just arrived in the world." and "world_arrival" or
      ((entry.message=="has left the world." or entry.message=="has left the world unexpectedly.") and "world_departure" or nil)
    if id and colorConfig.enabled~=false and colorConfig.world_enabled~=false and colorOptions.enabled~=false and colorOptions.world~=false then
      local resolved=ColorStyles.resolve(colorConfig,id)
      if resolved and resolved.enabled then style=resolved; color=resolved.foreground end
    end
  end
  local stamp=""
  if timestamps~=false then
    local time=tostring(entry.timestamp or ""):match("T(%d%d:%d%d)")
    if time then stamp="#"..t.muted:gsub("^#","").."["..time.."]#r " end
  end
  local prefix=stamp.."#"..tostring(color):gsub("^#","")..safeText(category).."#r"
  return prefix," "..safeChatText(entry.line or entry.message).."\n",style
end
local function applyChatStyle(output,style)
  if not style then return end
  -- Keep game text literal: apply validated colors through the native API,
  -- never interpolate a player's name or statement into hecho/HTML markup.
  for _,field in ipairs({{"foreground","setFgColor"},{"background","setBgColor"}}) do
    local rgb=style[field[1]] and ColorStyles.toRGB(style[field[1]])
    if rgb and type(output[field[2]])=="function" then pcall(output[field[2]],output,rgb[1],rgb[2],rgb[3]) end
  end
  if type(output.setBold)=="function" then pcall(output.setBold,output,style.bold==true) end
  if type(output.setUnderline)=="function" then pcall(output.setUnderline,output,style.underline==true) end
end
function View.identityContent(character,t,layout,needs,visibility)
  local physical=character.physical or {}; local detail=""
  if physical.age or physical.sex or physical.height then detail="<br><span style='color:"..t.muted.."'>"..esc(physical.age or "")..(physical.age and " · " or "")..esc(physical.sex or "")..(physical.height and " · "..esc(physical.height) or "").."</span>" end
  local faithValues={}
  if character.deity and character.deity~="" then faithValues[#faithValues+1]=esc(character.deity) end
  if character.religion and character.religion~="" then faithValues[#faithValues+1]=esc(character.religion) end
  if character.favors~=nil then faithValues[#faithValues+1]=groupedNumber(character.favors) end
  local faith=#faithValues>0 and "<br><span style='color:"..t.muted.."'>"..table.concat(faithValues," · ").."</span>" or ""
  needs=type(needs)=="table" and needs or {}; local hunger=needs.hunger or {}; local thirst=needs.thirst or {}
  local hungerText={unknown="—",ok="Ok",satiated="Satiated",full="Full",hungry="Hungry",ravenous="Ravenous",starving="Starving"}; local thirstText={unknown="—",ok="Ok",quenched="Quenched",sloshing="Sloshing",thirsty="Thirsty",very_thirsty="Very Thirsty",parched="Parched",dehydrated="Dehydrated"}
  local hungerColor={unknown=t.muted,ok=t.jade,satiated=t.jade,full=t.jade,hungry="#d6a84b",ravenous="#d9792b",starving="#d34a42"}; local thirstColor={unknown=t.muted,ok=t.jade,quenched=t.jade,sloshing="#d6a84b",thirsty="#d6a84b",very_thirsty="#d9792b",parched="#d34a42",dehydrated="#d34a42"}
  local needsLine="<br><span style='color:"..t.muted.."'>Food: </span><span style='color:"..(hungerColor[hunger.status] or t.muted).."'><b>"..(hungerText[hunger.status] or "—").."</b></span><span style='color:"..t.muted.."'> · Water: </span><span style='color:"..(thirstColor[thirst.status] or t.muted).."'><b>"..(thirstText[thirst.status] or "—").."</b></span>"
  local languageLine=""
  if character.language then
    local width=(layout.left or 300)-2*(layout.panel_padding or 0)
    local caption=width<layout.body_font*11 and "Lang: " or "Language: "
    local font=math.max(11,math.min(layout.body_font,math.floor(width/((#caption+#character.language)*.56))))
    languageLine="<br>"..View.withFont("<span style='color:"..t.muted.."'>"..caption.."</span><span style='color:"..t.text.."'><b>"..esc(character.language).."</b></span>",font)
  end
  local role=character.class
  local visibilityLine=""
  if type(visibility)=="table" then
    local text=({hidden="Hidden",visible="Visible",unknown="Unknown"})[visibility.status] or "Unknown"
    local color=visibility.stale and "#d6a84b" or (visibility.status=="hidden" and t.jade or t.muted)
    visibilityLine="<br><span style='color:"..t.muted.."'>Visibility: </span><span style='color:"..color.."'><b>"..text.."</b>"..(visibility.stale and " · last confirmed" or "").."</span>"
  end
  if tostring(character.race or ""):lower()=="dragon" then
    local ordinal=tostring(physical.life_stage or ""):lower():match("^(%d+[a-z][a-z])%s+stage%f[%A]")
    if ordinal then role=ordinal.." Stage" end
  end
  return View.withFont("<span style='color:"..t.accent..";font-size:"..layout.heading_font.."px'><b>"..esc(character.full_name).."</b></span><br><span style='color:"..t.jade.."'><b>"..esc(character.race).." · "..esc(role).."</b></span>"..languageLine..detail..faith..needsLine..visibilityLine,layout.body_font)
end
function View.headerContent(layout,t,fullName,language)
  local detail=layout.mode=="compact" and " &nbsp; <span style='color:"..t.text.."'><b>"..esc(fullName).."</b></span>" or ""
  if layout.mode=="compact" and language then
    detail=detail.." · <span style='color:"..t.jade.."'>"..esc(language).."</span>"
  end
  return View.withFont("<span style='color:"..t.accent..";font-size:"..layout.heading_font.."px'><b>DRAGONS GATE</b></span>"..detail,layout.body_font)
end
function View.clockContent(layout,t,clock)
  clock=type(clock)=="table" and clock or {}
  local clockFont=math.max(10,tonumber(layout.header_clock_font) or ((tonumber(layout.body_font) or 16)-4))
  return "<div style='text-align:right'><span style='font-size:"..clockFont.."px;line-height:1.05'><span style='color:"..t.muted.."'>Real Time:</span> <b>"..esc(clock.real_time or "—").."</b><br><span style='color:"..t.muted.."'>Game Time:</span> <b>"..esc(clock.game_time or "—").."</b> <span style='color:"..t.jade.."'>· <b>"..esc(clock.period or "—").."</b></span></span></div>"
end
function View.inventoryRows(items,capacity)
  items=items or {}; capacity=math.max(0,tonumber(capacity) or 0); local rows={}
  if #items<=capacity then for _,item in ipairs(items) do rows[#rows+1]=item end; return rows end
  local visible=math.max(0,capacity-1); for i=1,visible do rows[#rows+1]=items[i] end
  if capacity>0 then rows[#rows+1]={label="+"..(#items-visible).." more",overflow=#items-visible} end
  return rows
end
function View.inventorySectionItems(items,section)
  local rows={}
  for _,item in ipairs(type(items)=="table" and items or {}) do
    -- Older carried-only snapshots have no section metadata.
    local key=item.section=="equipped" and "equipped" or "carried"
    if key==section then rows[#rows+1]=item end
  end
  return rows
end
local function clipped(value,width)
  value=tostring(value or ""):gsub("%c"," "); width=math.max(1,tonumber(width) or 1)
  if #value<=width then return value end
  return width>1 and value:sub(1,width-1).."~" or value:sub(1,1)
end
local function skillFormat(nameWidth,gaps,levelWidth,useWidth)
  gaps=math.max(0,math.min(2,tonumber(gaps) or 2))
  levelWidth=math.max(1,tonumber(levelWidth) or 3)
  useWidth=math.max(1,tonumber(useWidth) or 4)
  return "%-"..nameWidth.."s"..(gaps>=1 and " " or "").."%"..levelWidth.."s"..(gaps>=2 and " " or "").."%"..useWidth.."s"
end
local function skillHeading(value,width,alternatives)
  width=math.max(1,tonumber(width) or 1)
  if #value<=width then return value end
  for _,short in ipairs(alternatives or {}) do if #short<=width then return short end end
  return value:sub(1,width)
end
function View.skillHeader(nameWidth,gaps,levelWidth,useWidth)
  levelWidth=math.max(1,tonumber(levelWidth) or 3); useWidth=math.max(1,tonumber(useWidth) or 4)
  return string.format(skillFormat(nameWidth,gaps,levelWidth,useWidth),skillHeading("SKILLS",nameWidth,{"SKILL","SK","S"}),skillHeading("LVL",levelWidth,{"LV","L"}),skillHeading("USES",useWidth,{"USE","U"}))
end
function View.skillDisplayName(value)
  value=tostring(value or ""):gsub("%c"," ")
  value=SkillSort.canonicalName(value) or value
  value=value:gsub("^Identify%s+","ID "):gsub("Gems/Minerals","Gems"):gsub("%s+Quality$","")
  return value
end
function View.skillLine(skill,nameWidth,gaps,levelWidth,useWidth)
  nameWidth=math.max(1,tonumber(nameWidth) or 22); skill=skill or {}
  return string.format(skillFormat(nameWidth,gaps,levelWidth,useWidth),clipped(View.skillDisplayName(skill.name),nameWidth),tonumber(skill.level) or 0,tonumber(skill.remain) or 0)
end
local function combatValue(config,prefix,value)
  local text=esc(value or "—")
  local style
  if type(value)=="string" and (not config or config.enabled~=false) then
    style=ColorStyles.resolve(config,prefix..value:lower())
  end
  if not style or not style.enabled then return "<b>"..text.."</b>" end
  local css="color:"..style.foreground
  if style.background then css=css..";background-color:"..style.background end
  if style.bold then text="<b>"..text.."</b>" end
  if style.underline then text="<u>"..text.."</u>" end
  return "<span style='"..css.."'>"..text.."</span>"
end

local function postureName(vitals)
  return vitals.unconscious and "Unconscious" or vitals.sitting and "Sitting" or vitals.standing and "Standing" or nil
end

-- Compact mode hides the combat card. Keep the same posture on the HP bar.
function View.healthLabel(vitals,layout,bars)
  local hp=vitals.hp
  local posture=layout.mode=="compact" and postureName(vitals)
  if posture then return "HP "..hp.current.."/"..hp.maximum.." · "..posture end
  local short=(tonumber(layout.console_width) or 1200)/bars<150
  return (short and "HP  " or "Health  ")..hp.current.." / "..hp.maximum
end

function View.detailsContent(combat,attributes,t,layout,vitals,colors)
  combat=combat or {}; attributes=attributes or {}
  vitals=vitals or {}
  local roundtime=tonumber(vitals.roundtime) or 0
  local armor="Armor <b>"..(combat.body_armor~=nil and esc(combat.body_armor).."%" or "—").."</b>"
  local stance=combatValue(colors,"stance_",combat.stance)
  local offense=combat.or_rating~=nil and "OR <b>"..esc(combat.or_rating).."</b>" or ""
  local timing="Roundtime <b>"..(roundtime==0 and "READY" or esc(roundtime)).."</b>"; local defense=combat.dr~=nil and "DR <b>"..esc(combat.dr).."</b>" or ""
  local posture=postureName(vitals)
  local status=""
  if vitals.unconscious then
    status="<span style='color:"..(t.hp or "#ef806f").."'><b>Unconscious</b></span>"
  elseif posture then
    status=combatValue(colors,"posture_",posture)
  end
  local protected=combat.novice_protected==true
  local available=(layout.left or math.huge)-2*((layout.details_inset or layout.panel_padding or 0)+(layout.combat_padding or 0))
  local narrow=layout.details_columns==1 and available<(layout.combat_font or 14)*10
  local badge=protected and "<span style='color:"..(t.jade or t.accent).."'><b>"..(narrow and "N" or "Novice").."</b></span>" or ""
  local position="Position <b>"..esc(vitals.position~=nil and vitals.position or "—").."</b>"
  local font=layout.combat_font or math.max(12,(layout.equipment_font or layout.inventory_font or layout.body_font or 14)-2)
  if layout.details_columns==1 then
    if vitals.unconscious and narrow then status=View.withFont(status,math.min(font,math.max(10,math.floor(available/7.8)))) end
    local lines={armor,"Stance<br>"..stance,
      "OR <b>"..esc(combat.or_rating~=nil and combat.or_rating or "—").."</b>",
      "Roundtime<br><b>"..(roundtime==0 and "READY" or esc(roundtime)).."</b>",
      "DR <b>"..esc(combat.dr~=nil and combat.dr or "—").."</b>",position}
    if posture then lines[#lines+1]=status end
    return View.withFont("<span style='color:"..t.accent.."'><b>COMBAT</b></span>"..(protected and " · "..badge or "").."<br>"..table.concat(lines,"<br>"),font)
  end
  local function right(value) return value~="" and value or "&nbsp;" end
  local rows="<table width='100%' cellspacing='0' cellpadding='0' style='font-size:"..font.."px'>"..
    "<tr><td>"..armor.."</td><td align='right'>"..right(badge).."</td></tr>"..
    "<tr><td>Stance "..stance.."</td><td align='right'>"..right(offense).."</td></tr>"..
    "<tr><td>"..timing.."</td><td align='right'>"..right(defense).."</td></tr>"..
    "<tr><td>"..position.."</td><td align='right'>"..right(status).."</td></tr></table>"
  return View.withFont("<span style='color:"..t.accent.."'><b>COMBAT</b></span><br>"..rows,font)
end
function View.attributeStripContent(attributes,t,layout)
  local parts={}; attributes=attributes or {}
  local oldNames=attributes.VOI~=nil or attributes.APP~=nil
  local names=oldNames and {"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","VOI","PER","APP"} or {"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}
  if attributes.MP~=nil then names[#names+1]="MP" end
  for _,key in ipairs(names) do
    parts[#parts+1]="<span style='color:"..t.muted.."'>"..key.."</span> <b>"..esc(attributes[key] or "—").."</b>"
  end
  return View.withFont(table.concat(parts," &nbsp; "),layout.attribute_strip_font or layout.small_font)
end
local gearRows={{"RH","right","Right Hand"},{"LH","left","Left Hand"},{"BA","armor","Body Armor"}}
function View.equipmentContent(slots,t,layout)
  slots=slots or {}
  local width=(layout.left or 400)-2*((layout.panel_padding or 0)+(layout.equipment_padding or 0))-4
  local font=math.max(10,math.min(layout.equipment_font or layout.body_font,math.floor(width/14.8)))
  local timer=""
  local tip={}
  if slots.seconds then
    local minutes=math.floor(slots.seconds/60)
    local time=string.format("%dm %02ds",minutes,slots.seconds%60)
    local color=minutes<5 and "#ff9a76" or t.gold or t.accent
    timer="<span style='color:"..color.."'><b>"..(width>=font*16 and "Light " or "")..time.."</b></span>"
    tip[1]="Light remaining (estimated)   "..time
  end
  local rows={"<table width='100%' cellspacing='0' cellpadding='0'><tr><td><span style='color:"..t.accent.."'><b>EQUIPMENT</b></span></td><td align='right'>"..timer.."</td></tr></table>"}
  rows[#rows+1]="<table width='100%' cellspacing='0' cellpadding='0'>"
  local limit=math.max(6,math.floor((width/font-2.1)/.54))
  for _,row in ipairs(gearRows) do
    local value=slots[row[2]]
    local text=value or "None"
    tip[#tip+1]=row[3].."   "..safeText(text)
    if #text>limit then text=text:gsub("^An? ","") end
    if #text>limit then text=text:gsub("^glowing ",""):gsub("^flaming ","") end
    if #text>limit then
      -- Keep the identifying noun in view. Full names remain in the tooltip.
      local tail=text:sub(2-limit):gsub("^[\128-\191]+","")
      if text:sub(1-limit,1-limit)~=" " then tail=tail:match("^%S+ (.+)$") or tail end
      text="…"..tail
    end
    local color=value and t.jade or t.muted or "#91a098"
    rows[#rows+1]="<tr><td nowrap>"..row[1].."&nbsp;</td><td align='right' nowrap><span style='color:"..color.."'>"..safeText(text).."</span></td></tr>"
  end
  rows[#rows+1]="</table>"
  return View.withFont(table.concat(rows),font),table.concat(tip,"\n")
end
function View:updateEquipment(slots)
  local html,tip=View.equipmentContent(slots,self.settings.theme,self.layout or {body_font=14})
  self.equipment:echo(html)
  if self.equipment.setToolTip then self.equipment:setToolTip(tip) end
end
function View.inventoryContent(inventory,vitals,t,layout,capacity)
  inventory=inventory or {}; vitals=vitals or {}
  local rows=View.inventoryRows(inventory.items,capacity); local lines={"<span style='color:"..t.accent.."'><b>INVENTORY</b></span>"}
  for _,item in ipairs(rows) do if item.overflow then lines[#lines+1]="<span style='color:"..t.muted.."'>"..item.label.."</span>" else lines[#lines+1]=View.inventoryItemContent(item,t) end end
  lines[#lines+1]="<span style='color:"..(t.gold or "#e0b84f").."'><b>"..esc(vitals.gold or 0).."gp</b></span> &nbsp; <span style='color:"..(t.silver or "#c0c0c0").."'><b>"..esc(vitals.silver or 0).."sp</b></span>"
  local carry=vitals.carry or {}; lines[#lines+1]="Carry <b>"..esc(carry.current or 0).."/"..esc(carry.maximum or 0).."</b> <span style='color:"..t.muted.."'><b>"..esc(carry.percent or 0).."%</b></span>"
  return View.withFont(table.concat(lines,"<br>"),layout.inventory_font)
end
local function inventoryLocation(item)
  return item.location or (item.section=="equipped" and "equipped" or nil)
end
function View.inventoryItemContent(item,t)
  local location=inventoryLocation(item)
  return esc(item.name or "").."  <span style='color:"..t.muted.."'>"..esc(item.weight or "").." lb"..
    (location and " · "..esc(location) or "").."</span>"
end
function View.inventoryRequiredColumns(items)
  local columns=36
  for _,item in ipairs(type(items)=="table" and items or {}) do
    local text=tostring(item.name or "").."  "..tostring(item.weight or "").." lb"
    local location=inventoryLocation(item); if location then text=text.." · "..tostring(location) end
    columns=math.max(columns,math.min(160,#text))
  end
  return columns
end
local RUNE_NAME_HEADER="Runes"
local RUNE_COUNT_HEADER="Weaves Remain"
local function runeFields(rune)
  local name=tostring(rune.name or rune.rune or rune.label or "—"):gsub("%c"," ")
  local amount=rune.remaining or rune.remain or rune.weaves or rune.count
  amount=tostring(amount~=nil and amount or ""):gsub("%c"," ")
  local count=amount:match("^%d+$") and tonumber(amount)
  local warning=count==0 and "Empty" or (count and count<20 and "Low" or "")
  return name,amount,warning
end
local function runeTextColumns(text)
  -- UTF-8 continuation bytes do not occupy extra monospace columns.
  local _,continuations=text:gsub("[\128-\191]","")
  return #text-continuations
end
local function runeColumnWidths(items)
  local nameWidth,countWidth=#RUNE_NAME_HEADER,#RUNE_COUNT_HEADER
  for _,rune in ipairs(type(items)=="table" and items or {}) do
    local name,amount,warning=runeFields(rune)
    nameWidth=math.max(nameWidth,runeTextColumns(name))
    countWidth=math.max(countWidth,runeTextColumns(amount)+(warning~="" and #warning+1 or 0))
  end
  return nameWidth,countWidth
end
function View.runesRequiredColumns(items)
  local nameWidth,countWidth=runeColumnWidths(items)
  return nameWidth+2+countWidth
end
-- Only the reader can date a confirmed count. A redraw or a failed cast
-- must never reset its age. Keep the age inside the minimum 20 columns.
local function runeReadTime(state)
  local stamp=state and state.runes_read_at
  if type(stamp)=="number" and stamp>0 and stamp<math.huge and state.runes and #(state.runes.items or {})>0 then return stamp end
end
local function runeRows(state)
  local count=state and state.runes and #(state.runes.items or {}) or 0
  return 1+count+(runeReadTime(state) and 1 or 0)
end
local function runeReadAge(state)
  local stamp=runeReadTime(state)
  if not stamp then return nil end
  local minutes=math.floor((os.time()-stamp)/60)
  if minutes<0 then return "Read time unknown" end
  if minutes==0 then return "Read <1m ago" end
  if minutes<60 then return "Read "..minutes.."m ago" end
  local hours=math.floor(minutes/60)
  if hours<24 then return "Read "..hours.."h "..(minutes%60).."m ago" end
  return "Read "..math.floor(hours/24).."d "..(hours%24).."h ago"
end
function View.inventoryFooterLines(vitals,t,capacity)
  vitals=type(vitals)=="table" and vitals or {}; t=type(t)=="table" and t or {}
  capacity=math.max(4,math.floor(tonumber(capacity) or 40))
  local gold,silver=tostring(vitals.gold or 0),tostring(vitals.silver or 0)
  local goldHTML="<span style='color:"..(t.gold or "#e0b84f").."'><b>"..esc(gold).."gp</b></span>"
  local silverHTML="<span style='color:"..(t.silver or "#c0c0c0").."'><b>"..esc(silver).."sp</b></span>"
  local lines={}
  if #(gold.."gp  "..silver.."sp")<=capacity then lines[1]=goldHTML.." &nbsp; "..silverHTML else lines[1]=goldHTML; lines[2]=silverHTML end
  local carry=vitals.carry or {}; local current,maximum,percent=tostring(carry.current or 0),tostring(carry.maximum or 0),tostring(carry.percent or 0)
  local values=current.."/"..maximum; local percentText=percent.."%"; local full="Carry "..values.." "..percentText
  local muted="<span style='color:"..(t.muted or "#75857c").."'><b>"..esc(percentText).."</b></span>"
  if #full<=capacity then
    lines[#lines+1]="Carry <b>"..esc(values).."</b> "..muted
  elseif #("Carry "..percentText)<=capacity and #values<=capacity then
    lines[#lines+1]="Carry "..muted; lines[#lines+1]="<b>"..esc(values).."</b>"
  else
    lines[#lines+1]="Carry"
    if #values<=capacity then lines[#lines+1]="<b>"..esc(values).."</b>" else lines[#lines+1]="<b>"..esc(current).."/</b>"; lines[#lines+1]="<b>"..esc(maximum).."</b>" end
    lines[#lines+1]=muted
  end
  return lines,"Carry: "..current.." / "..maximum.." / "..percentText
end
function View:renderInventoryFooter(vitals)
  local lines,tooltip=View.inventoryFooterLines(vitals,self.settings.theme,self.inventory_footer_capacity)
  local footer=self.inventory_footer_scrolling and self.inventory_scroll_footer or self.inventory_footer
  self.inventory_footer_rows=#lines; footer:echo(table.concat(lines,"<br>"))
  if footer.setToolTip then pcall(footer.setToolTip,footer,tooltip) end
  return lines
end
local function label(name,parent,style,geyser)
  local item=(geyser or Geyser).Label:new({name=name,x=0,y=0,width=10,height=10},parent); item:setStyleSheet(style or "background:transparent;"); return item
end
local function input(name,parent,geyser)
  local api=geyser or Geyser
  return api.CommandLine:new({name=name,x=0,y=0,width=100,height=24},parent)
end
local function gauge(name,parent,color,theme)
  local g=Geyser.Gauge:new({name=name,x=0,y=0,width=100,height=18},parent)
  g.front:setStyleSheet("background:"..color..";border-radius:5px;"); g.back:setStyleSheet("background:#080b0a;border:1px solid "..theme.border..";border-radius:5px;"); g.text:setStyleSheet("background:transparent;color:"..theme.text..";font-size:11px;font-weight:600;")
  return g
end
local function place(item,x,y,w,h) item:move(x,y); item:resize(w,h); item:show() end
local function hideMovementButtons(self)
  self.compass_area:hide(); self.compass_center:hide(); self.utility_area:hide()
  for _,entry in ipairs(self.direction_buttons) do entry.label:hide() end
  for _,entry in ipairs(self.utility_buttons) do entry.label:hide() end
end
local function widgetVisible(item)
  if not item or item.hidden or item.auto_hidden then return false end
  -- Native Geyser tracks hidden flags; some adapters expose a visible flag.
  return item.visible==nil or item.visible==true
end
local function widgetHeight(item,fallback)
  if item and type(item.get_height)=="function" then
    local ok,value=pcall(item.get_height,item); value=ok and tonumber(value) or nil
    if value and value>=0 and value<math.huge then return value end
  end
  local raw=item and item.height
  local value=tonumber(raw) or (type(raw)=="string" and tonumber(raw:match("^([%d%.]+)px$")))
  if value and value>=0 and value<math.huge then return value end
  return fallback or 0
end
local function fallbackListViewport(cardHeight,padding,titleHeight,rowHeight,scrollbarHeight)
  local minimum=rowHeight+scrollbarHeight
  local viewport=cardHeight-padding*2-titleHeight-4
  -- The outer tab already names the list. Shed its duplicate heading and
  -- inner whitespace before sacrificing a complete row or scrollbar.
  if viewport<minimum then titleHeight=0; viewport=cardHeight-padding*2 end
  if viewport<minimum and cardHeight>=minimum then
    padding=math.max(0,math.floor((cardHeight-minimum)/2))
    viewport=cardHeight-padding*2
  end
  return padding,titleHeight,math.max(1,viewport)
end
SkillSettingsView.attach(View,{label=label,copy=viewCopy,safeText=safeText})
require("character_insights_view").attach(View,{label=label,place=place,safeText=safeText})
require("roll_insights_view").attach(View,{label=label,place=place,safeText=safeText})
function View:ensureInventoryTabs()
  if not InventoryCare.tabs[self.inventory_active] then self.inventory_active="carried" end
  self.inventory_tabs=self.inventory_tabs or {}; self.inventory_scroll_tabs=self.inventory_scroll_tabs or {}
  for _,key in ipairs(InventoryCare.keys) do
    for _,target in ipairs({{self.inventory_tabs,self.inventory_title,"Header"},{self.inventory_scroll_tabs,self.inventory_output,"Scroll"}}) do
      local button=target[1][key]
      if not button then button=label("DGHUD.Inventory."..target[3].."Tab."..key,target[2],nil,self.geyser); target[1][key]=button end
      button:setClickCallback(function() return self:selectInventorySection(key) end); button:hide()
    end
  end
end
function View:selectInventorySection(section)
  if not InventoryCare.tabs[section] then return nil end
  self.inventory_active=section; self.inventory_signature=nil
  if self.layout then self:applyLayout(self.layout) end
  if self.last_state then self:renderInventory(self.last_state) end
  return section
end
function View:overlayOpen()
  return self.account_page~=nil or self.character_insights_visible or self.color_menu_visible or self.color_settings_visible or self.chat_settings_visible or self.keybindings_visible or self.skill_settings_visible or self.help_visible or self.feedback_visible or self.support_visible or self.roller_settings_visible or self.roller_result_alert_visible or self.latent_alert_visible or self.map_settings_visible or self.map_library_visible
end

-- A narrow, separate hit target keeps switching tabs local and command-free.
local markerColors={Unknown="#88928f",Stale="#edb95a",Failed="#ff7068",Checking="#77baff",Fresh="#65cf92"}
local function paintMarker(v,m)
  local row=(v.report_health or {})[m.tab] or {}
  local state=row.state or "Unknown"
  local age=row.age
  local caption=m.tab.." · "..state..(age and (" · "..(age<60 and age.."s" or math.floor(age/60).."m").." since last confirmation") or "").." · Click to refresh this report"
  if m.caption==caption then return end
  m.caption=caption
  if m.state~=state then
    m.state=state
    m.widget:setStyleSheet("background:"..markerColors[state]..";border:none;border-radius:2px;")
  end
  if m.widget.setToolTip then m.widget:setToolTip(caption) end
end
local function indicator(v,button,tab,height)
  if not button or not button.name or not v.geyser then return end
  v.report_marks=v.report_marks or {}
  local m=v.report_marks[button]
  if not m then
    local dot=label(button.name..".Freshness",button,nil,v.geyser)
    m={widget=dot,tab=tab}
    button.report_indicator=dot
    v.report_marks[button]=m
    dot:setClickCallback(function()
      if v.disposed or not v.root or v:overlayOpen() or not v.options_action_callback then return end
      return v.options_action_callback("refresh_one",tab)
    end)
  end
  place(m.widget,0,2,6,math.max(5,height-4))
  paintMarker(v,m)
end
function View:positionInventoryTabs()
  local layout=self.layout; if not layout then return end
  local visible=widgetVisible(self.inventory_output)
  local inHeader=visible and widgetVisible(self.inventory_title)
  local width=math.max(1,self.list_viewport_width or self.list_outer_width or 100)
  local height=math.max(18,(layout.list_font or 11)+8); local gap=2; local count=#InventoryCare.keys
  local buttonWidth=math.max(1,math.floor((width-gap*(count-1))/count))
  -- On very short panes the section controls scroll with the items instead of
  -- taking away the last full-height item row or hiding the section controls.
  self.inventory_scroll_header_height=visible and not inHeader and height+4 or 0
  local theme=self.settings.theme
  local overlayOpen=self:overlayOpen()
  for index,key in ipairs(InventoryCare.keys) do
    for _,target in ipairs({{self.inventory_tabs,inHeader},{self.inventory_scroll_tabs,visible and not inHeader}}) do
      local button=target[1][key]
      if target[2] then
        local selected=key==self.inventory_active
        place(button,(index-1)*(buttonWidth+gap),0,buttonWidth,height)
        button:setStyleSheet("background:"..(selected and "#193024" or "#111713")..";border:1px solid "..(selected and theme.jade or theme.border)..";border-radius:4px;color:"..(selected and theme.jade or theme.muted)..";font-weight:700;")
        local text,font=InventoryCare.tab(key,buttonWidth,layout.list_font)
        if button.setFontSize then button:setFontSize(font) end
        button:echo(View.withFont("<center><b>"..text.."</b></center>",font))
        if index==1 then indicator(self,button,"inventory",height) end
        if button.setToolTip then button:setToolTip(InventoryCare.tabs[key][4]) end
        -- Header labels are native main-window siblings. A data refresh must
        -- not lift them above an open settings overlay.
        if not overlayOpen then View.raiseCards({button}) end
      else button:hide() end
    end
  end
  -- Geyser positions the repair labels relative to inventory_content,
  -- but Mudlet draws them as siblings in the same scrollbox. Layout raises
  -- the opaque background even when the inventory render is a cache hit.
  if visible and self.inventory_active=="repair" then
    for _,card in ipairs(self.repair_cards or {}) do
      if card.order then
        card.body:raise(false)
        if card.order.room>0 then card.route:raise(false) end
        if card.order.fee and card.order.fee>0 and not card.order.charged then card.charge:raise(false) end
        if card.order.ready then card.button:raise(false) end
      end
    end
  end
end
function View:resizeInventoryContent(rows,minimumHeight)
  local layout=self.layout; local offset=self.inventory_scroll_header_height or 0
  local height=math.max(1,self.inventory_care_height or rows*layout.list_row_height)
  if self.inventory_footer_scrolling then
    -- Both labels stay in the same native scrollbox; resizing never reparents
    -- widgets. The footer follows the actual items, including an empty list.
    local lineHeight=math.max(math.ceil(layout.list_row_height*(layout.list_font+2)/layout.list_font),math.ceil((layout.list_font+2)*1.3))
    place(self.inventory_scroll_footer,0,offset+height+4,self.list_viewport_width,lineHeight*self.inventory_footer_rows+6)
  else
    height=math.max((minimumHeight or 0)-offset,height)
  end
  self.inventory_content:move(0,offset)
  self.inventory_content:resize(self.inventory_content_width or self.list_content_width or 1,height)
end
local help_entries={
  {command="dghud help",description="Open this command guide."},
  {command="skill | skill all",description="Show every possessed skill. All filters refresh the full Skills sidebar and also work with MAIN SKILLS formatting off."},
  {command="skill weapons",description="Show your Sharp, Blunt, Pole, Throw, and Missile Weapons plus Biting, Clawing, Breath Weapon, Webbing, and Stinging."},
  {command="skill combat",description="Show all combat skills, including ready-to-train skills. Zero-use rows stay green."},
  {command="skill utility",description="Show all utility skills, including ready-to-train skills. Zero-use rows stay green."},
  {command="skill train",description="Show green skills with 0 uses left, ready for training. Only displays the list; never sends a game train command."},
  {command="skill <prefix>",description="With SKILL FILTERS on, show matching skills: skill claw, skill bite, skill c, skill id, or skill ste. Matching ignores case and supports shortened names. OPTIONS > SKILLS & RUNES… > SKILL FILTERS: OFF sends arguments to the game instead, allowing staff skill Rath."},
  {command="info religion",description="Update deity, devotion and favors in your character details."},
  {command="info magick",description="Update elemental runes and remaining weaves on the Runes tab."},
  {command="info runespells",description="Update the Spells tab with prepared corridors, shortcuts and cast counts."},
  {command="shoprenew",description="Renew runes with fewer than 20 weaves remaining (including 0)."},
  {command="shoprenewall",description="Renew all possessed runes, regardless of weaves remaining."},
  {command="shoprenewmissing",description="Renew only runes below a known maximum. Renew once at a shop to learn each maximum."},
  {command="trainall",description="Train skills with 0 uses except Brawling and Dodging. Sends train raise <authoritative skill ID> lowest level first, then by skill ID."},
  {command="shoprenewstop",description="Cancel shoprenew, shoprenewall or shoprenewmissing."},
  {command="trainallstop",description="Cancel the current trainall command sequence."},
  {command="dghud colors [on|off|toggle|status]",description="Control all optional DGHUD output colors."},
  {command="dghud colors <feature> on|off|toggle|status",description="Toggle room, exits, currency, races, classes, travel, combat, spell, discovery, or illumination highlights."},
  {command="dghud check",description="Check GitHub for a newer HUD release."},
  {command="dghud update",description="Install the newest verified HUD release, then refresh character data."},
  {command="dghud recover",description="Emergency clean reinstall using the independent recovery companion."},
  {command="dghud reload",description="Reload the HUD using your saved preferences."},
  {command="rr build",description="Store separate roller targets with rr build save <name>. Use list, load <name> or remove <name>. Review and save a loaded draft to apply."},
  {command="dghud map area <name>",description="Browse an area in the embedded map. Use dghud map area here to follow your room again."},
  {command="dghud hunt",description="Open Hunting. Use dghud hunt on, off or reset to track kills, coins and hourly rates."},
  {command="dghud insights",description="Compare session and lifetime totals. Open Combat or Skills and press Restart for a timed practice interval."},
  {command="dghud refresh",description="Quietly update skills, tactics, combat, inventory, roundtime, character, religion, prepared spells and runes."},
  {command="dghud text small|normal|large|status",description="Adjust persistent HUD text sizing while leaving the main game-console font unchanged."},
  {command="dghud layout",description="Show safe window, rail, font, list-mode, and wrap diagnostics for layout troubleshooting."},
  {command="rr start|stop|status|show|stats|last|reset|help",description="Control both 11-characteristic rolling methods; status explains what it is waiting for, and show lists every saved setting."},
  {command="rr set total|hard|max|delay|greats|goodplus|STAT <value>",description="Adjust totals, arranged-pool counts, or 1-"..Roller.maximumRank.." minimums for the 11 current stats."},
  {command="rr set arrange manual|auto|minimums",description="Choose whether a qualifying arranged pool waits, uses game auto, or places your raw pool-label minimums before auto."},
  {command="dghud config",description="Open the DGHUD settings location."},
  {command="dghud purge",description="Remove DGHUD-owned installed data.",warning=true},
  {command="dghud chatstatus",description="Show chat capture, filter, and storage status."},
  {command="dghud chat clear",description="Clear the currently visible chatbox without deleting saved history."},
  {command="dghud chat clear saved confirm",description="Permanently delete DGHUD's saved profile chat history after explicit confirmation.",warning=true},
  {command="dghud mapstatus",description="Show mapper, walking, and latest-error status."},
  {command="dghud map debug",description="Send a sanitized mapper diagnostic anonymously and show its reference number."},
  {command="dghud map debug folder",description="Save a private local diagnostic copy and open its folder."},
  {command="dghud map library",description="Open the community map library inside the HUD."},
  {command="MAP SETTINGS → MAP LIBRARY…",description="Browse credited maps, export your map, review an import, or prepare an editable stash for publication."},
  {command="dghud map export <name> <publisher>",description="Create a private local JSON backup. Use Map Library → SHARE to submit maps anonymously for review."},
  {command="dghud map folder",description="Open the local export/import folder."},
  {command="dghud map import <name>",description="Validate a downloaded map and preview canonical room-ID conflicts without changing the map."},
  {command="dghud map import area <area> keep|replace|skip",description="Choose the conflict policy for one imported area."},
  {command="dghud map import room <number> keep|replace|skip",description="Override the choice for one canonical room number."},
  {command="dghud map import confirm|cancel",description="Apply the exact reviewed import transaction or discard its preview."},
  {command="dghud mapper [on|off|toggle|status]",description="Show or hide the mapper and enable or pause automatic mapping without deleting saved rooms."},
  {command="walkto <room number>",description="Walk to a known mapped room."},
  {command="walkstop",description="Stop the current automatic walk."},
  {command="mapcenter",description="Center the embedded map on your current room."},
  {command="dghud map delete room <number>",description="Preview deletion of one DGHUD-owned room.",warning=true},
  {command="dghud map clear submap <number>",description="Preview deletion of one DGHUD-owned submap.",warning=true},
  {command="dghud map clear area <name>",description="Preview deletion of one DGHUD-owned area.",warning=true},
  {command="dghud map clear current",description="Preview deletion of the HUD map or submap containing your current room.",warning=true},
  {command="dghud map clear all",description="Preview a reset of every DGHUD-owned map and submap.",warning=true},
  {command="dghud map cancel",description="Cancel a pending map cleanup preview."},
  {command="dghud map confirm <token>",description="Confirm the exact pending cleanup preview.",warning=true},
}
function View.defaultHelpEntries()
  local result={}; for i,entry in ipairs(help_entries) do result[i]={command=entry.command,description=entry.description,warning=entry.warning} end; return result
end
function View.helpContent(entries,t,layout)
  local font=math.max(11,tonumber(layout and layout.help_font) or 13); local lines={}
  for _,entry in ipairs(entries or View.defaultHelpEntries()) do
    local commandColor=entry.warning and t.hp or t.jade
    lines[#lines+1]="<span style='color:"..commandColor..";font-size:"..font.."px'><b>"..safeText(entry.command).."</b></span><br><span style='color:"..t.text..";font-size:"..font.."px'>"..safeText(entry.description).."</span>"
  end
  return table.concat(lines,"<br><br>")
end
function View.helpText(entries)
  local lines={}; for _,entry in ipairs(entries or View.defaultHelpEntries()) do lines[#lines+1]=tostring(entry.command).." — "..tostring(entry.description) end; return table.concat(lines,"\n")
end
function View.mapImportConflictModel(conflicts,choices)
  local allowed={keep_mine=true,use_imported=true,skip_area=true}; local rows={}
  for index,item in ipairs(type(conflicts)=="table" and conflicts or {}) do
    local choice=type(choices)=="table" and choices[index] or nil
    rows[#rows+1]={area=tostring(item.area or "Unknown area"),local_rooms=tonumber(item.local_rooms) or 0,imported_rooms=tonumber(item.imported_rooms) or 0,choice=allowed[choice] and choice or "skip_area"}
  end
  return rows
end
function View.poiTags(points,zoom,maxWidth)
  zoom=math.max(.1,tonumber(zoom) or 1); maxWidth=math.max(4,math.floor(tonumber(maxWidth) or 18)); local result={}; local occupied={}
  table.sort(points or {},function(a,b) local ap,bp=tonumber(a.priority) or 0,tonumber(b.priority) or 0; if ap~=bp then return ap>bp end; return tostring(a.text or "")<tostring(b.text or "") end)
  for _,point in ipairs(points or {}) do
    local full=tostring(point.text or ""):match("^%s*(.-)%s*$"); local x,y=tonumber(point.x),tonumber(point.y)
    if full~="" and x and y then
      local limit=math.max(4,math.min(maxWidth,math.floor(maxWidth*math.min(1,zoom))))
      local shown=#full>limit and full:sub(1,math.max(1,limit-1)).."…" or full
      local key=math.floor(x*zoom+.5)..":"..math.floor(y*zoom+.5)
      if not occupied[key] then occupied[key]=true; result[#result+1]={x=x,y=y,text=shown,tooltip=full,priority=tonumber(point.priority) or 0} end
    end
  end
  return result
end
local function listViewportWidth(output,plannedWidth,override)
  local outer=tonumber(plannedWidth) or 1
  if output and type(output.get_width)=="function" then
    local ok,value=pcall(output.get_width,output); value=ok and tonumber(value) or nil
    if value and value>0 and math.abs(value-outer)<=1 then outer=value end
  end
  local scrollbar=tonumber(override)
  -- Qt scrollbars observed on Mudlet 5 consume roughly 16-24 logical pixels.
  -- The previous 40-48px guess removed nearly half of a narrow laptop rail.
  -- Keep an overridable, DPI-safe allowance without starving list content.
  if not scrollbar then scrollbar=math.max(18,math.min(28,math.ceil(outer*.10))) end
  return math.max(1,outer-math.max(0,math.min(scrollbar,outer-1))),scrollbar
end
function View:ensureVersionLabel()
  if type(self.version_label)=="table" and self.version_label.deleted~=true and type(self.version_label.echo)=="function" and type(self.version_label.setStyleSheet)=="function" and type(self.version_label.move)=="function" and type(self.version_label.resize)=="function" and type(self.version_label.show)=="function" and type(self.version_label.hide)=="function" and type(self.version_label.raise)=="function" then return self.version_label end
  if type(self.version_label)=="table" and type(self.version_label.delete)=="function" then pcall(self.version_label.delete,self.version_label) end
  if not self.root then return nil end
  local t=self.settings and self.settings.theme or {muted="#75857c"}
  self.version_label=label("DGHUD.Header.Version",self.root,"background:transparent;color:"..(t.muted or "#75857c")..";font-weight:700;",self.geyser)
  if self.version_label.setToolTip then pcall(self.version_label.setToolTip,self.version_label,"Installed DGHUD version") end
  return self.version_label
end
function View:renderVersion()
  local versionLabel=self:ensureVersionLabel(); if not versionLabel then return nil end
  local settings=self.settings or {}
  local version=tostring(settings.version or "—"):gsub("^[vV]","")
  local font=self.version_font or (self.layout and math.max(8,(self.layout.color_toggle_font or 11)-1)) or 10
  local labelText=settings.developer_build and "DEV "..settings.developer_build or "v"..version
  versionLabel:echo(View.withFont("<center><b>"..safeText(labelText).."</b></center>",font))
  return true
end
local combinedTabs={"skills","runes","spells"}
local sharedLists={"skills","runes","spells","tactical"}
local outerLists={"inventory","runes","spells","skills","tactical"}
local listLabels={inventory="INVENTORY",runes="RUNES",spells="SPELLS",skills="SKILLS",tactical="TACTICAL"}
local shortLabels={inventory="INV",runes="RUN",spells="SPL",skills="SKL",tactical="TAC"}
local function reportTab(tab) return tab=="spells" or tab=="tactical" end
local function sharedTab(tab) return tab=="skills" or tab=="runes" or reportTab(tab) end
local function savedList(display)
  local tab=display and display.skills_runes_tab
  return sharedTab(tab) and tab or "skills"
end
function View.new(settings)
  local self=setmetatable({settings=settings,geyser=Geyser,direction_buttons={},utility_buttons={},exit_available={},main_input_aligned=false},View); local t=settings.theme
  self.view_contract=settings.view_contract
  self.view_settings_contract=settings.view_settings_contract
  local available={}; if type(rawget(_G,"getAvailableFonts"))=="function" then local ok,value=pcall(getAvailableFonts); if ok and type(value)=="table" then available=value end end
  self.list_font_family=View.monospaceFont(available)
  self.root=Geyser.Container:new({name="DGHUD.Root",x=0,y=0,width="100%",height="100%"})
  local rootHide=self.root.hide
  self.root.hide=function(root,...) self.chat_resize_drag=nil; return rootHide(root,...) end
  local rootShow=self.root.show
  self.root.show=function(root,...)
    if self.disposed or root~=self.root then return nil,"HUD view is unavailable." end
    local result=rootShow(root,...)
    if self.chat_settings_dirty and self.chat_settings_visible and self.layout and not root.hidden and not root.auto_hidden then
      self:syncChatSoundRows(); self:layoutChatSettings(self.layout)
    end
    return result
  end
  self.header=label("DGHUD.Header",self.root,"background:"..t.background..";border-bottom:1px solid "..t.border..";color:"..t.text..";padding:10px 18px;")
  self.color_toggle=label("DGHUD.Header.ColorToggle",self.root,"background:#17231c;border:1px solid "..t.jade..";border-radius:4px;color:"..t.jade..";font-weight:700;")
  self:ensureVersionLabel(); self:renderVersion()
  if self.color_toggle.setToolTip then pcall(self.color_toggle.setToolTip,self.color_toggle,"Open DGHUD options") end
  self.color_menu_scrim=label("DGHUD.Header.ColorMenuScrim",self.root,"background:transparent;")
  self.color_menu=Geyser.Container:new({name="DGHUD.Header.ColorMenu",x=0,y=0,width=220,height=164},self.root)
  self.color_menu_bg=label("DGHUD.Header.ColorMenu.Background",self.color_menu,"background:"..t.panel..";border:1px solid "..t.border..";border-radius:6px;")
  self.options_scroll=Geyser.ScrollBox:new({name="DGHUD.Header.Options.Scroll",x=4,y=4,width=212,height=156},self.color_menu)
  self.color_settings_overlay=label("DGHUD.ColorSettings.Overlay",self.root,"background:rgba(0,0,0,0.72);")
  self.color_settings_panel=Geyser.Container:new({name="DGHUD.ColorSettings.Panel",x=0,y=0,width=620,height=520},self.root)
  self.color_settings_bg=label("DGHUD.ColorSettings.Background",self.color_settings_panel,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;")
  self.color_settings_title=label("DGHUD.ColorSettings.Title",self.color_settings_panel,"background:transparent;color:"..t.accent..";font-weight:700;")
  self.color_settings_content=Geyser.ScrollBox:new({name="DGHUD.ColorSettings.Content",x=14,y=48,width=592,height=410},self.color_settings_panel)
  self.color_settings_close=label("DGHUD.ColorSettings.Close",self.color_settings_panel,"background:#17231c;border:1px solid "..t.border..";border-radius:5px;color:"..t.text..";font-weight:700;")
  self:createColorStyleEditor()
  self.color_option_buttons={}
  self.color_option_order={"mapper","enabled","notice","room","exits","currency","races","classes","portal","presence","attack","damage","danger","recovery","upkeep","spell","discovery","illumination","world"}
  local optionLabels={mapper="MAPPER",enabled="ALL HIGHLIGHTS",notice="IMPORTANT GAME NOTICES",room="ROOM TITLES",exits="EXITS / DIRECTIONS",currency="CURRENCY",races="RACES",classes="CLASSES",portal="TRAVEL OBJECTS",presence="OTHER OBJECTS / HERE",attack="ATTACKS ON YOU",damage="DAMAGE TO YOU",danger="DANGER / BLOCKS",recovery="RECOVERY",upkeep="ONGOING COSTS",spell="SPELL THREATS",discovery="DISCOVERY / LOOT",illumination="ILLUMINATED AREAS",world="WORLD ARRIVALS / DEPARTURES"}
  self.color_option_order[#self.color_option_order+1]="skills"; optionLabels.skills="SKILL ROW COLORS"
  for _,key in ipairs(self.color_option_order) do
    local option={key,optionLabels[key]}
    local key,text=option[1],option[2]; local button=label("DGHUD.ColorSettings."..key,self.color_settings_content)
    button:setClickCallback(function() return self:selectColorOption(key) end); button.option_text=text; self.color_option_buttons[key]=button
  end
  self.option_groups={
    {title="Character","character_insights","account_info","refresh_data","refresh_settings","roller_settings"},
    {title="Skills & lists","skill_settings","list_pins","main_skills","combine_skills_runes"},
    {title="Display & chat","text_size","color_settings","chat_settings","visibility_status","auto_main_wrap","align_main_input","base_ui_toggle"},
    {title="Maps & controls","keybindings_settings","movement_buttons","avoid_falls","map_settings"},
    {title="Help & updates","command_help","auto_update","support"},
  }
  local actionLabels={command_help="HELP & COMMANDS…",refresh_data="REFRESH CHARACTER DATA",auto_update="AUTOMATIC UPDATES: OFF",base_ui_toggle="MUDLET UI: UNAVAILABLE",text_size="HUD TEXT: NORMAL",auto_main_wrap="AUTO MAIN WRAP: ON",align_main_input="ALIGN INPUT: OFF",chat_settings="CHAT SETTINGS…",keybindings_settings="KEYBINDINGS…",color_settings="COLOR SETTINGS…",map_settings="MAP SETTINGS…",roller_settings="AUTOROLLER…",support="SUPPORT…"}
  if self.settings.world_map then
    local maps=self.option_groups[4]
    maps[#maps+1]="map_insights"
    actionLabels.map_insights="MAP INSIGHTS…"
    maps[#maps+1]="world_picker"
    maps[#maps+1]="large_map"
    actionLabels.world_picker="CHANGE MAP…"
    actionLabels.large_map="LARGE MAP…"
  end
  actionLabels.main_skills="MAIN SKILLS: ON"
  actionLabels.visibility_status="HIDDEN / VISIBLE: ON"
  actionLabels.skill_settings="SKILLS & RUNES…"
  actionLabels.list_pins="LIST ORDER & PINS…"
  actionLabels.combine_skills_runes="COMBINED SKILLS / RUNES: ON"
  actionLabels.avoid_falls="AVOID FALL RISKS: "..(self.settings.display and self.settings.display.avoid_falls and "ON" or "OFF")
  actionLabels.movement_buttons="MOVEMENT BUTTONS: OFF"
  actionLabels.character_insights="CHARACTER INSIGHTS"
  actionLabels.account_info="ACCOUNT INFO…"
  actionLabels.refresh_settings="REFRESH SETTINGS…"
  self:createRefreshMenu()
  self:createPinMenu()
  self.option_action_order,self.option_action_buttons={},{}
  for i,group in ipairs(self.option_groups) do
    group.heading=label("DGHUD.Header.Options.Group"..i,self.options_scroll,
      "background:#20332a;color:"..t.jade..";font-weight:700;border-bottom:1px solid "..t.border..";")
    group.heading:hide()
    for _,key in ipairs(group) do
      local button=label("DGHUD.Header.Options."..key,self.options_scroll)
      button.option_text=actionLabels[key]
      button:setClickCallback(function()
        if not self.refresh_page and not self.pin_page and not self.account_page then return self:selectOptionsAction(key) end
      end)
      self.option_action_order[#self.option_action_order+1]=key
      self.option_action_buttons[key]=button
    end
  end
  self:setMainSkillsEnabled(not (self.settings.display and self.settings.display.main_skills==false))
  self:setVisibilityDisplay(not (self.settings.display and self.settings.display.visibility_status==false))
  self:setMovementButtons(self.settings.display and self.settings.display.movement_buttons==true)
  self:setCombinedSkillsRunes(not (self.settings.display and self.settings.display.combine_skills_runes==false))
  self:createSkillSettings()
  self:setSkillSortPreferences(self.settings.display)
  local skillsButton=self.option_action_buttons.main_skills
  if skillsButton.setToolTip then pcall(skillsButton.setToolTip,skillsButton,"Format possessed skills in the main display with game skill numbers, level and remaining uses. The right-side skills list stays unchanged.") end
  local alignInputButton=self.option_action_buttons.align_main_input
  if alignInputButton.setToolTip then pcall(alignInputButton.setToolTip,alignInputButton,mainInputAlignmentTooltip) end
  local baseUIButton=self.option_action_buttons.base_ui_toggle
  if baseUIButton.setToolTip then pcall(baseUIButton.setToolTip,baseUIButton,"Show or hide Mudlet's optional starter panel (map, chat, and vitals). This does not hide game text, the command line, or the Dragons Gate HUD. The choice is remembered by Mudlet; its panel may overlap the HUD when shown.") end
  self.color_options={}; for _,key in ipairs(self.color_option_order) do self.color_options[key]=true end; self.color_menu_visible=false
  self.color_toggle:setClickCallback(function()
    if not self.color_menu_visible and self.base_ui_status_callback then self.base_ui_status_callback() end
    return self:setColorMenuVisible(not self.color_menu_visible)
  end)
  self.color_menu_scrim:setClickCallback(function() return self:setColorMenuVisible(false) end)
  self.color_settings_close:setClickCallback(function() return self:hideColorSettings() end); self.color_settings_overlay:setClickCallback(function() return self:hideColorSettings() end); self.color_settings_visible=false
  for _,widget in ipairs({self.color_menu_scrim,self.color_menu,self.color_menu_bg,self.options_scroll}) do widget:hide() end
  for _,widget in ipairs({self.color_settings_overlay,self.color_settings_panel,self.color_settings_bg,self.color_settings_title,self.color_settings_content,self.color_settings_close}) do widget:hide() end; for _,button in pairs(self.color_option_buttons) do button:hide() end
  for _,button in pairs(self.option_action_buttons) do button:hide() end
  self.clock_header=label("DGHUD.Header.Clock",self.root,"background:transparent;color:"..t.text..";padding:8px 18px;")
  self.attribute_strip=label("DGHUD.AttributeStrip",self.root,"background:transparent;color:"..t.text..";padding:10px 12px;")
  self.chat_container=Geyser.Container:new({name="DGHUD.Chat",x=0,y=0,width=100,height=240},self.root)
  self.chat=self.chat_container
  self.chat_bg=label("DGHUD.Chat.Background",self.chat_container,"background:#0d1210;border:1px solid "..t.border..";")
  self.chat_tabs=Geyser.Container:new({name="DGHUD.Chat.Tabs",x=0,y=0,width="100%",height=32},self.chat_container)
  self.chat_output=Geyser.MiniConsole:new({name="DGHUD.Chat.Output",x=8,y=36,width="100%-16",height="100%-44"},self.chat_container)
  self.chat_output:enableScrollBar()
  self.chat_output:disableHorizontalScrollBar()
  self.chat_resize_handle=label("DGHUD.Chat.ResizeHandle",self.chat_container,"background:transparent;border-bottom:2px solid "..t.border..";")
  if self.chat_resize_handle.setToolTip then self.chat_resize_handle:setToolTip("Drag the bottom edge to resize chat; saves on release.") end
  for _,widget in ipairs({self.chat_container,self.chat_resize_handle}) do
    local hide=widget.hide
    widget.hide=function(item,...) self.chat_resize_drag=nil; return hide(item,...) end
  end
  self.chat_settings_overlay=label("DGHUD.ChatSettings.Overlay",self.root,"background:rgba(0,0,0,0.72);")
  self.chat_settings_panel=Geyser.Container:new({name="DGHUD.ChatSettings.Panel",x=0,y=0,width=580,height=500},self.root)
  self.chat_settings_bg=label("DGHUD.ChatSettings.Background",self.chat_settings_panel,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;")
  self.chat_settings_title=label("DGHUD.ChatSettings.Title",self.chat_settings_panel,"background:transparent;color:"..t.accent..";font-weight:700;")
  self.chat_settings_content=Geyser.ScrollBox:new({name="DGHUD.ChatSettings.Content",x=12,y=46,width=556,height=406},self.chat_settings_panel)
  self.chat_settings_height_caption=label("DGHUD.ChatSettings.Height",self.chat_settings_content,"background:transparent;color:"..t.accent..";font-weight:700;")
  for _,key in ipairs(chatSizeControls) do self["chat_settings_height_"..key]=label("DGHUD.ChatSettings.Height."..key,self.chat_settings_content) end
  self:bindChatSizeCallbacks()
  self:createChatSoundControls()
  self.chat_settings_visibility=label("DGHUD.ChatSettings.Visibility",self.chat_settings_content)
  self.chat_settings_outgoing=label("DGHUD.ChatSettings.Outgoing",self.chat_settings_content)
  self.chat_capture_outgoing=not (settings.chat and settings.chat.capture_outgoing==false)
  self.chat_combine_links=true
  for _,row in ipairs({{self.chat_settings_outgoing,"chat_outgoing","chat_capture_outgoing"}}) do
    local button,action,field=row[1],row[2],row[3]
    button:setClickCallback(function()
      if not self.options_action_callback then return nil,"Chat settings are unavailable." end
      local saved,err=self.options_action_callback(action,nil,not self[field])
      if saved==nil then self.chat_settings_status_text=tostring(err or "Could not save chat preference."); self:renderChatSettings(); return nil,err end
      self[field]=saved==true
      self:renderChatSettings(); return saved
    end)
  end
  self.chat_settings_visibility:setClickCallback(function()
    if self.disposed or not self.root then return nil,"HUD view is unavailable." end
    local wanted=self.chat_visible==false
    local saved,err
    if self.options_action_callback then saved,err=self.options_action_callback("chat_visibility",nil,wanted)
    else err="Chat visibility settings are unavailable." end
    if saved==nil then err=tostring(err or "Could not save chat visibility."); self.chat_settings_status_text=err; self:renderChatSettings(); return nil,err end
    self:setChatVisible(saved)
    self.chat_settings_status_text=self.chat_visible and "Chatbox shown." or "Chatbox hidden. Capture and history continue; the main console expands."
    self:renderChatSettings(); return saved
  end)
  self.chat_settings_text=label("DGHUD.ChatSettings.Text",self.chat_settings_content,"background:transparent;color:"..t.text..";")
  self.chat_settings_sources_caption=label("DGHUD.ChatSettings.SourcesCaption",self.chat_settings_content,"background:transparent;color:"..t.accent..";font-weight:700;")
  self.chat_all_source_order=Channels.sourceOrder; self.chat_all_source_buttons={}; self.chat_all_sources={}
  local sourceLabels={ROOM="ROOM + OWN",WHISPER="WHISPERS",MENTAL="MENTAL",DRAGON="DRAGON",PSYCIAN="PSYCIAN",SECIAN="SECIAN",STAFF="STAFF",COMBAT="COMBAT",WORLD="WORLD"}
  for _,key in ipairs(self.chat_all_source_order) do local sourceKey=key; local button=label("DGHUD.ChatSettings.Source."..sourceKey,self.chat_settings_content); button.option_text=sourceLabels[sourceKey]; button:setClickCallback(function() local wanted=not (self.chat_all_sources[sourceKey]~=false); if not self.options_action_callback then return nil,"chat source settings are unavailable" end; local saved,err=self.options_action_callback("chat_all_source",sourceKey,wanted); if saved==nil then self.chat_settings_status_text=tostring(err or "Could not save ALL tab source"); self:renderChatSettings(); return nil,err end; self.chat_all_sources[sourceKey]=saved==true; self.chat_settings_status_text=sourceLabels[sourceKey].." is now "..(self.chat_all_sources[sourceKey] and "shown" or "hidden").." in ALL."; self:renderChatSettings(); return saved end); self.chat_all_source_buttons[sourceKey]=button end
  self.chat_settings_clear_visible=label("DGHUD.ChatSettings.ClearVisible",self.chat_settings_content,"background:#17231c;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;")
  self.chat_settings_clear_saved=label("DGHUD.ChatSettings.ClearSaved",self.chat_settings_content,"background:#3a1715;border:1px solid #a94d46;border-radius:5px;color:#ffb0a8;font-weight:700;")
  self.chat_settings_status=label("DGHUD.ChatSettings.Status",self.chat_settings_content,"background:transparent;color:"..t.muted..";")
  self.chat_settings_close=label("DGHUD.ChatSettings.Close",self.chat_settings_panel,"background:#171b18;border:1px solid "..t.border..";border-radius:5px;color:"..t.text..";font-weight:700;")
  self.chat_settings_clear_visible:setClickCallback(function()
    if self.disposed or not self.root then return nil,"HUD view is unavailable." end
    if not self.options_action_callback then return nil,"chat clearing is unavailable" end
    local ok,count=self.options_action_callback("chat_clear_visible"); self.chat_settings_status_text=ok and ("Cleared "..tostring(count or 0).." visible chat entries. Saved history was kept.") or tostring(count or "Could not clear the chatbox."); self:renderChatSettings(); return ok,count
  end)
  self.chat_settings_clear_saved:setClickCallback(function()
    if self.disposed or not self.root then return nil,"HUD view is unavailable." end
    if not self.chat_settings_clear_pending then self.chat_settings_clear_pending=true; self.chat_settings_status_text="Permanent deletion requires one more click. This cannot be undone."; self:renderChatSettings(); return true end
    if not self.options_action_callback then return nil,"saved chat clearing is unavailable" end
    local ok,count=self.options_action_callback("chat_clear_saved"); self.chat_settings_clear_pending=false; self.chat_settings_status_text=ok and ("Permanently removed "..tostring(count or 0).." saved chat log files.") or tostring(count or "Could not clear saved chat history."); self:renderChatSettings(); return ok,count
  end)
  self.chat_settings_close:setClickCallback(function() return self:hideChatSettings() end); self.chat_settings_overlay:setClickCallback(function() return self:hideChatSettings() end); self.chat_settings_visible=false
  for _,widget in ipairs(self:chatSettingsWidgets()) do widget:hide() end
  self.keybindings_overlay=label("DGHUD.Keybindings.Overlay",self.root,"background:rgba(0,0,0,0.72);")
  self.keybindings_panel=Geyser.Container:new({name="DGHUD.Keybindings.Panel",x=0,y=0,width=680,height=570},self.root)
  self.keybindings_bg=label("DGHUD.Keybindings.Background",self.keybindings_panel,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;")
  self.keybindings_title=label("DGHUD.Keybindings.Title",self.keybindings_panel,"background:transparent;color:"..t.accent..";font-weight:700;")
  self.keybindings_content=Geyser.ScrollBox:new({name="DGHUD.Keybindings.Content",x=14,y=48,width=652,height=450},self.keybindings_panel)
  self.keybindings_text=label("DGHUD.Keybindings.Text",self.keybindings_content,"background:transparent;color:"..t.text..";")
  self.keybindings_enable=label("DGHUD.Keybindings.Enable",self.keybindings_content,"background:#17231c;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;")
  self.keybindings_defaults=label("DGHUD.Keybindings.Defaults",self.keybindings_content,"background:#17231c;border:1px solid "..t.border..";border-radius:5px;color:"..t.accent..";font-weight:700;")
  self.keybindings_status=label("DGHUD.Keybindings.Status",self.keybindings_content,"background:transparent;color:"..t.muted..";")
  self.keybindings_save=label("DGHUD.Keybindings.Save",self.keybindings_panel,"background:#193024;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;")
  self.keybindings_cancel=label("DGHUD.Keybindings.Cancel",self.keybindings_panel,"background:#171b18;border:1px solid "..t.border..";border-radius:5px;color:"..t.text..";font-weight:700;")
  self.keybinding_order={"8","9","6","3","2","1","4","7","5","Plus","Minus","0","Period","Asterisk","Slash","Enter"}; self.keybinding_fields={}
  local keyLabels={["8"]="Numpad 8",["9"]="Numpad 9",["6"]="Numpad 6",["3"]="Numpad 3",["2"]="Numpad 2",["1"]="Numpad 1",["4"]="Numpad 4",["7"]="Numpad 7",["5"]="Numpad 5",Plus="Numpad +",Minus="Numpad -",["0"]="Numpad 0",Period="Numpad Decimal",Asterisk="Numpad *",Slash="Numpad /",Enter="Numpad Enter"}
  for _,key in ipairs(self.keybinding_order) do local caption=label("DGHUD.Keybindings.Caption."..key,self.keybindings_content,"background:transparent;color:"..t.text..";"); local edit=input("DGHUD.Keybindings.Input."..key,self.keybindings_content,self.geyser); self.keybinding_fields[key]={caption=caption,input=edit,label=keyLabels[key]} end
  self.keybindings_enable:setClickCallback(function() self.keybindings_draft.enabled=not self.keybindings_draft.enabled; return self:renderKeybindingSettings(false) end)
  self.keybindings_defaults:setClickCallback(function() self.keybindings_draft.commands={["8"]="north",["9"]="northeast",["6"]="east",["3"]="southeast",["2"]="south",["1"]="southwest",["4"]="west",["7"]="northwest",["5"]="look",Plus="up",Minus="down",["0"]="",Period="",Asterisk="",Slash="",Enter=""}; return self:renderKeybindingSettings(true) end)
  self.keybindings_save:setClickCallback(function() return self:saveKeybindingSettings() end); self.keybindings_cancel:setClickCallback(function() return self:hideKeybindingSettings() end); self.keybindings_overlay:setClickCallback(function() return self:hideKeybindingSettings() end); self.keybindings_visible=false
  local keyWidgets={self.keybindings_overlay,self.keybindings_panel,self.keybindings_bg,self.keybindings_title,self.keybindings_content,self.keybindings_text,self.keybindings_enable,self.keybindings_defaults,self.keybindings_status,self.keybindings_save,self.keybindings_cancel}; for _,field in pairs(self.keybinding_fields) do keyWidgets[#keyWidgets+1]=field.caption; keyWidgets[#keyWidgets+1]=field.input end; for _,widget in ipairs(keyWidgets) do widget:hide() end
  self.left_bg=label("DGHUD.LeftBackground",self.root,"background:"..t.panel..";border-right:1px solid "..t.border..";")
  self.identity=label("DGHUD.Identity",self.root,"background:"..t.panel..";border-right:1px solid "..t.border..";border-bottom:1px solid "..t.border..";color:"..t.text..";padding:18px;")
  self.details=label("DGHUD.Details",self.root,"background:"..t.panel..";border:1px solid "..t.border..";color:"..t.text..";padding:18px;")
  self.left=label("DGHUD.LeftRail",self.root,"background:"..t.panel..";border-left:1px solid "..t.border..";color:"..t.text..";padding:18px;")
  self.equipment=label("DGHUD.Equipment",self.root,"background:#101713;border:1px solid "..t.border..";border-radius:7px;color:"..t.text..";padding:14px;")
  self.inventory=label("DGHUD.Inventory",self.root,"background:#101713;border:1px solid "..t.border..";border-radius:7px;color:"..t.text..";padding:14px;")
  self.inventory_title=label("DGHUD.Inventory.Title",self.root,"background:transparent;color:"..t.accent..";")
  self.inventory_output=Geyser.ScrollBox:new({name="DGHUD.Inventory.Output",x=0,y=0,width=100,height=100},self.root)
  self.inventory_content=label("DGHUD.Inventory.Content",self.inventory_output,"background:#101713;color:"..t.text..";")
  self.inventory_footer=label("DGHUD.Inventory.Footer",self.root,"background:transparent;color:"..t.text..";")
  self.inventory_scroll_footer=label("DGHUD.Inventory.ScrollFooter",self.inventory_output,"background:transparent;color:"..t.text..";")
  self.inventory_scroll_footer:resize(1,1); self.inventory_scroll_footer:hide()
  self:ensureInventoryTabs()
  self.runes=label("DGHUD.Runes",self.root,"background:#101713;border:1px solid "..t.border..";border-radius:7px;color:"..t.text..";")
  self.runes_title=label("DGHUD.Runes.Title",self.root,"background:transparent;color:"..t.accent..";")
  self.runes_output=Geyser.ScrollBox:new({name="DGHUD.Runes.Output",x=0,y=0,width=100,height=100},self.root)
  self.runes_content=label("DGHUD.Runes.Content",self.runes_output,"background:#101713;color:"..t.text..";")
  self.skills=label("DGHUD.Skills",self.root,"background:#101713;border:1px solid "..t.border..";border-radius:7px;color:"..t.text..";")
  self.skills_title=label("DGHUD.Skills.Title",self.root,"background:transparent;color:"..t.accent..";")
  self.skills_output=Geyser.ScrollBox:new({name="DGHUD.Skills.Output",x=0,y=0,width=100,height=100},self.root)
  self.skills_content=label("DGHUD.Skills.Content",self.skills_output,"background:#101713;color:"..t.text..";")
  self.spells=label("DGHUD.Spells",self.root,"background:#101713;border:1px solid "..t.border..";border-radius:7px;")
  self.spells_output=Geyser.ScrollBox:new({name="DGHUD.Spells.Output",x=0,y=0,width=100,height=100},self.root)
  self.spells_content=label("DGHUD.Spells.Content",self.spells_output)
  self.spells:hide(); self.spells_output:hide(); self.spells_content:hide()
  self.tactical=label("DGHUD.Tactical",self.root,"background:#101713;border:1px solid "..t.border..";border-radius:7px;")
  self.tactical_output=Geyser.ScrollBox:new({name="DGHUD.Tactical.Output",x=0,y=0,width=100,height=100},self.root)
  self.tactical_refresh=label("DGHUD.Tactical.Refresh",self.tactical_output,"background:#193024;border:1px solid "..t.jade..";border-radius:4px;color:"..t.jade..";")
  self.tactical_content=label("DGHUD.Tactical.Content",self.tactical_output)
  self:hideTactical()
  self.skills_runes_active=savedList(self.settings.display)
  self.right_list_tab_order=viewCopy(outerLists)
  self.right_list_active=reportTab(self.skills_runes_active) and self.skills_runes_active or "inventory"; self.right_list_tabs={}
  for _,key in ipairs(self.right_list_tab_order) do
    local button=label("DGHUD.RightLists.Tab."..key,self.root,"background:#111713;border:1px solid "..t.border..";border-radius:4px;color:"..t.muted..";font-weight:700;")
    button.option_text=listLabels[key]; button:hide(); self.right_list_tabs[key]=button
  end
  self.list_measure=label("DGHUD.List.Measure",self.root,"background:transparent;color:transparent;")
  self.skills_runes_tabs={}
  for _,key in ipairs(combinedTabs) do
    local button=label("DGHUD.SkillsRunes.Tab."..key,self.root,"background:#111713;border:1px solid "..t.border..";border-radius:4px;color:"..t.muted..";font-weight:700;")
    button.option_text=key:upper()
    button:hide(); self.skills_runes_tabs[key]=button
  end
  self:bindSkillsRunesCallbacks()
  self.list_measure:move(-1000,-1000); self.list_measure:hide()
  self.right=Geyser.Container:new({name="DGHUD.RightRail",x=0,y=0,width=300,height=500},self.root)
  self.right_bg=label("DGHUD.RightBackground",self.right,"background:"..t.panel..";border-right:1px solid "..t.border..";")
  self.right_title=label("DGHUD.RightTitle",self.right,"background:transparent;color:"..t.accent..";font-size:13px;font-weight:700;padding:10px 14px;")
  self.vitals_right=Geyser.Container:new({name="DGHUD.CenterVitals",x=0,y=0,width=300,height=48},self.root)
  self.hp=gauge("DGHUD.Health",self.vitals_right,t.hp,t); self.fatigue=gauge("DGHUD.Fatigue",self.vitals_right,t.fatigue,t); self.carry=gauge("DGHUD.Carry",self.vitals_right,"#c9a359",t); self.psi=gauge("DGHUD.Psi",self.vitals_right,"#6a72c9",t); self.web=gauge("DGHUD.Web",self.vitals_right,"#9b78b5",t)
  self.room=label("DGHUD.Room",self.right,"background:#101a16;border:1px solid #385044;border-radius:6px;color:"..t.text..";padding:10px 12px;")
  self.mapper_frame=label("DGHUD.MapperFrame",self.right,"background:#101713;border:1px solid "..t.border..";border-radius:7px;")
  self.mapper=self.geyser.Mapper:new({name="DGHUD.Mapper",x=4,y=4,width="100%-8",height="100%-8"},self.mapper_frame)
  if self.settings.developer_build and type(setMapFloorControlsVisible)=="function" then
    setMapFloorControlsVisible(false)
  elseif self.settings.developer_build and type(setProfileStyleSheet)=="function" then
    -- Mudlet 5.1 groups the two floor buttons separately from the area picker.
    self.floor_controls_styled=pcall(setProfileStyleSheet,
      "      #MainFrame QWidget#widget_panControls,\n"..
      "      #MainFrame QToolButton#toolButton_shiftZup,\n"..
      "      #MainFrame QToolButton#toolButton_shiftZdown {\n"..
      "        min-width: 0px; max-width: 0px;\n"..
      "        min-height: 0px; max-height: 0px;\n"..
      "        border: none; margin: 0px; padding: 0px;\n"..
      "      }\n"..
      "    ")
  end
  local mapButtonStyle="background:#17231c;border:1px solid #385044;border-radius:4px;color:"..t.jade..";font-weight:700;"
  self.map_zoom_out=label("DGHUD.Mapper.ZoomOut",self.mapper_frame,mapButtonStyle)
  self.map_center=label("DGHUD.Mapper.Center",self.mapper_frame,mapButtonStyle)
  self.map_zoom_in=label("DGHUD.Mapper.ZoomIn",self.mapper_frame,mapButtonStyle)
  self.map_large=label("DGHUD.Mapper.Large",self.mapper_frame,mapButtonStyle)
  if self.settings.world_map then
    self.map_change=label("DGHUD.Mapper.Change",self.mapper_frame,mapButtonStyle)
    self.map_change:setToolTip("Change Map · World Map, My Maps and Community Maps")
    self.map_change:setClickCallback(function() return self.map_zoom_callback("world_picker") end)
  end
  self.map_clear_all=label("DGHUD.Mapper.ClearAll",self.mapper_frame,"background:#17231c;border:1px solid "..t.jade..";border-radius:4px;color:"..t.jade..";font-weight:700;")
  if self.map_clear_all.setToolTip then pcall(self.map_clear_all.setToolTip,self.map_clear_all,"Open Map Settings") end
  self.map_clear_all:setClickCallback(function() if self.map_clear_all_callback then return self.map_clear_all_callback() end end)
  local mapControls={
    {self.map_zoom_out,"−","Zoom out","smaller"},
    {self.map_center,"◎","Center current room","center"},
    {self.map_zoom_in,"+","Zoom in","larger"},
    {self.map_large,"↗","Open Large Map","large"},
  }
  if self.settings.developer_build and type(setMapFloorControlsVisible)~="function" then
    local largeZoomStyle="background:#273023;border:1px solid "..t.accent..";border-radius:4px;color:"..t.accent..";font-weight:700;"
    self.map_large_zoom_out=label("DGHUD.Mapper.LargeZoomOut",self.mapper_frame,largeZoomStyle)
    self.map_large_zoom_in=label("DGHUD.Mapper.LargeZoomIn",self.mapper_frame,largeZoomStyle)
    mapControls[#mapControls+1]={self.map_large_zoom_out,"−","Zoom out Large Map","large_out"}
    mapControls[#mapControls+1]={self.map_large_zoom_in,"+","Zoom in Large Map","large_in"}
  end
  for _,control in ipairs(mapControls) do
    local button,symbol,tooltip,action=control[1],control[2],control[3],control[4]
    button:echo("<center><b>"..symbol.."</b></center>")
    if button.setToolTip then pcall(button.setToolTip,button,tooltip) end
    button:setClickCallback(function() if self.map_zoom_callback then return self.map_zoom_callback(action) end end)
  end
  self.compass_area=Geyser.Container:new({name="DGHUD.Compass",x=0,y=0,width=100,height=100},self.right)
  self.compass_center=label("DGHUD.Compass.Center",self.compass_area,"background:transparent;color:"..t.muted..";")
  for i,direction in ipairs(Navigation.directions) do local b=label("DGHUD.Compass."..direction.key,self.compass_area); b:setClickCallback(function() if self.exit_available[direction.key] then send(direction.command) end end); self.direction_buttons[i]={label=b,direction=direction} end
  self.utility_area=Geyser.Container:new({name="DGHUD.Utilities",x=0,y=0,width=100,height=60},self.right)
  for i,utility in ipairs(Navigation.utilities) do local b=label("DGHUD.Utility."..i,self.utility_area); b:setClickCallback(function() send(utility.command) end); self.utility_buttons[i]={label=b,utility=utility} end
  hideMovementButtons(self)
  self.roundtime_bar=gauge("DGHUD.Roundtime",self.right,"#a86532",t)
  self.roundtime_bar:setValue(0,1,"Roundtime  READY"); self.roundtime_bar:hide(); self.roundtime_remaining=0; self.roundtime_total=1
  self.bottom=label("DGHUD.Bottom",self.root,"background:#151713;border-top:1px solid "..t.border..";color:"..t.muted..";padding:9px 15px;")
  self.compact=label("DGHUD.Compact",self.root,"background:"..t.panel..";border-bottom:1px solid "..t.border..";color:"..t.text..";padding:8px 12px;")
  self.help_overlay=label("DGHUD.Help.Overlay",self.root,"background:rgba(0,0,0,0.72);")
  self.help_panel=Geyser.Container:new({name="DGHUD.Help.Panel",x=0,y=0,width=600,height=500},self.root)
  self.help_bg=label("DGHUD.Help.Background",self.help_panel,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;")
  self.help_title=label("DGHUD.Help.Title",self.help_panel,"background:transparent;color:"..t.accent..";font-weight:700;")
  self.help_close=label("DGHUD.Help.Close",self.help_panel,"background:#17231c;border:1px solid "..t.border..";border-radius:4px;color:"..t.text..";font-weight:700;")
  self.help_copy=label("DGHUD.Help.Copy",self.help_panel,"background:#17231c;border:1px solid "..t.jade..";border-radius:4px;color:"..t.jade..";font-weight:700;")
  self.help_output=Geyser.ScrollBox:new({name="DGHUD.Help.Output",x=12,y=54,width=576,height=434},self.help_panel)
  self.help_content=label("DGHUD.Help.Content",self.help_output,"background:transparent;color:"..t.text..";")
  self.help_close:setClickCallback(function() self:hideHelp(); if self.help_close_callback then return self.help_close_callback() end end)
  self.help_copy:setClickCallback(function() if self.copy_text_callback then return self.copy_text_callback(View.helpText(self.help_entries or View.defaultHelpEntries())) end end)
  self.roller_overlay=label("DGHUD.RollerSettings.Overlay",self.root,"background:rgba(0,0,0,0.72);")
  self.roller_panel=Geyser.Container:new({name="DGHUD.RollerSettings.Panel",x=0,y=0,width=760,height=560},self.root)
  self.roller_bg=label("DGHUD.RollerSettings.Background",self.roller_panel,"background:"..t.panel..";border:2px solid "..t.border..";border-radius:8px;")
  self.roller_content=Geyser.ScrollBox:new({name="DGHUD.RollerSettings.Content",x=14,y=44,width=732,height=440},self.roller_panel)
  self.roller_session_best=label("DGHUD.RollerSettings.SessionBest",self.roller_content,"background:#15231b;border:1px solid "..t.jade..";border-radius:5px;color:"..t.text..";padding:6px;",self.geyser)
  self.roller_session_best:hide()
  self:createRollInsights()
  self.roller_title=label("DGHUD.RollerSettings.Title",self.roller_panel,"background:transparent;color:"..t.accent..";font-weight:700;")
  self.roller_status=label("DGHUD.RollerSettings.Status",self.roller_panel,"background:transparent;color:"..t.muted..";")
  self.roller_save=label("DGHUD.RollerSettings.Save",self.roller_panel,"background:#193024;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;")
  self.roller_cancel=label("DGHUD.RollerSettings.Cancel",self.roller_panel,"background:#171b18;border:1px solid "..t.border..";border-radius:5px;color:"..t.text..";font-weight:700;")
  self.roller_fields={}; self.roller_field_order={"target_total","hard_stop","max_rolls","reroll_delay","minimum_greats","minimum_good_plus","minimum_fit","log_folder","master_file","STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}
  local fieldLabels={minimum_fit="Minimum Fit in place (1-9/off)",target_total="Normal target total (1-"..Roller.maximumTotal.."/off)",hard_stop="Keep any roll at/above (1-"..Roller.maximumTotal.."/off; bypasses normal rules)",max_rolls="Stop safely after this many rolls (off=unlimited)",reroll_delay="Pause between rerolls (seconds)",minimum_greats="Arranged pools: minimum Great or better (1-11/off)",minimum_good_plus="Arranged pools: minimum Good or better (1-11/off)",log_folder="Log folder name",master_file="Master log filename"}
  for _,key in ipairs(self.roller_field_order) do local caption=label("DGHUD.RollerSettings.Caption."..key,self.roller_content,"background:transparent;color:"..t.text..";"); local edit=input("DGHUD.RollerSettings.Input."..key,self.roller_content,self.geyser); self.roller_fields[key]={caption=caption,input=edit,label=fieldLabels[key] or (key.." minimum (1-"..Roller.maximumRank.."/off)")} end
  local rollerTips={minimum_fit="Applies to normal in-place rolls. Missing Fit pauses for review. Hard stops still apply.",target_total="OFF disables normal qualification, including minimums. Use MINIMUMS ONLY for a total target of 1 with stat minimums required.",hard_stop="OFF disables the unconditional keep override. A number here can keep a roll even when stat minimums are missing."}
  for key,text in pairs(rollerTips) do for _,widget in ipairs({self.roller_fields[key].caption,self.roller_fields[key].input}) do if widget.setToolTip then widget:setToolTip(text) end end end
  self.roller_minimums_only=label("DGHUD.RollerSettings.MinimumsOnly",self.roller_content)
  self.roller_minimums_only:setClickCallback(function() return self:applyRollerMinimumsOnlyPreset() end)
  if self.roller_minimums_only.setToolTip then self.roller_minimums_only:setToolTip("Draft only until SAVE: normal total 1; unconditional keep and pool count filters OFF; both minimum switches ON; MY MINIMUMS + AUTO. Your stat values, alerts, safety cap, delay and logs stay unchanged. Game modifiers may change final shown ranks.") end
  self.roller_toggle_order={"auto_start_on_name","use_min_stats","require_min_stats_to_stop","show_every_roll","logging_enabled"}; self.roller_toggles={}
  local toggleLabels={auto_start_on_name="Auto-start when roll screen appears",use_min_stats="Enable stat minimums",require_min_stats_to_stop="Require minimums to stop",show_every_roll="Print every roll",logging_enabled="Enable roll logging"}
  for _,key in ipairs(self.roller_toggle_order) do local button=label("DGHUD.RollerSettings.Toggle."..key,self.roller_content); button.option_text=toggleLabels[key]; button:setClickCallback(function() self.roller_draft[key]=not self.roller_draft[key]; self:renderRollerSettings(false); return self.roller_draft[key] end); self.roller_toggles[key]=button end
  self.roller_arrange_caption=label("DGHUD.RollerSettings.ArrangeCaption",self.roller_content,"background:transparent;color:"..t.muted..";"); self.roller_arrange_buttons={}; self.roller_arrange_order={"manual","game_auto","minimums"}; local arrangeLabels={manual="LET ME PLACE",game_auto="GAME AUTO",minimums="MY MINIMUMS + AUTO"}
  for _,mode in ipairs(self.roller_arrange_order) do local button=label("DGHUD.RollerSettings.ArrangeMode."..mode,self.roller_content); button.option_text=arrangeLabels[mode]; button:setClickCallback(function() self.roller_draft.arrange_mode=mode; self:renderRollerSettings(false); return mode end); if button.setToolTip then button:setToolTip(mode=="manual" and "Stop on a qualifying pool so you can place every value." or mode=="game_auto" and "Ask Dragon's Gate to place the qualifying pool. GAME AUTO does not enforce individual stat minimums, even with both minimum switches ON. Choose MINIMUMS ONLY or MY MINIMUMS + AUTO to enforce them." or "Place your configured raw pool-label minimums first, then ask the game to fill the rest. Racial and profession modifiers may change final shown ranks.") end; self.roller_arrange_buttons[mode]=button end
  self.roller_action_order={"roller_start","roller_stop","roller_status","roller_show","roller_stats","roller_last","roller_reset","roller_help"}; self.roller_action_buttons={}; local rollerActionLabels={roller_start="START ROLLER",roller_stop="STOP ROLLER",roller_status="WHAT IS IT WAITING FOR?",roller_show="SHOW SAVED SETTINGS",roller_stats="SESSION BEST",roller_last="SHOW LAST ROLL",roller_reset="RESET SESSION",roller_help="ROLLER HELP"}
  for _,key in ipairs(self.roller_action_order) do local button=label("DGHUD.RollerSettings.Action."..key,self.roller_content); button.option_text=rollerActionLabels[key]; button:setClickCallback(function() if self.options_action_callback then return self.options_action_callback(key) end; return nil,"autoroller action is unavailable" end); self.roller_action_buttons[key]=button end
  self.roller_save:setClickCallback(function() return self:saveRollerSettings() end); self.roller_cancel:setClickCallback(function() return self:hideRollerSettings() end); self.roller_overlay:setClickCallback(function() return self:hideRollerSettings() end)
  self.roller_settings_visible=false
  self:createRollerAlertControls()
  self.latent_alert_overlay=label("DGHUD.LatentPsion.Overlay",self.root,"background:rgba(0,0,0,0.78);")
  self.latent_alert_panel=Geyser.Container:new({name="DGHUD.LatentPsion.Panel",x=0,y=0,width=620,height=230},self.root)
  self.latent_alert_bg=label("DGHUD.LatentPsion.Background",self.latent_alert_panel,"background:#24100f;border:3px solid #ffb347;border-radius:10px;")
  self.latent_alert_title=label("DGHUD.LatentPsion.Title",self.latent_alert_panel,"background:transparent;color:#ffd27a;font-weight:700;")
  self.latent_alert_text=label("DGHUD.LatentPsion.Text",self.latent_alert_panel,"background:transparent;color:#ffffff;")
  self.latent_alert_close=label("DGHUD.LatentPsion.Close",self.latent_alert_panel,"background:#503019;border:1px solid #ffd27a;border-radius:5px;color:#ffffff;font-weight:700;")
  self.latent_alert_close:setClickCallback(function() return self:hideLatentPsionAlert() end)
  self.latent_alert_visible=false; self.latent_alert_message=""
  for _,widget in ipairs({self.latent_alert_overlay,self.latent_alert_panel,self.latent_alert_bg,self.latent_alert_title,self.latent_alert_text,self.latent_alert_close}) do widget:hide() end
  self.map_settings_overlay=label("DGHUD.MapSettings.Overlay",self.root,"background:rgba(0,0,0,0.72);")
  self.map_settings_panel=Geyser.Container:new({name="DGHUD.MapSettings.Panel",x=0,y=0,width=760,height=600},self.root)
  self.map_settings_bg=label("DGHUD.MapSettings.Background",self.map_settings_panel,"background:"..t.panel..";border:2px solid "..t.border..";border-radius:8px;")
  self.map_settings_content=Geyser.ScrollBox:new({name="DGHUD.MapSettings.Content",x=14,y=44,width=732,height=470},self.map_settings_panel)
  self.map_settings_title=label("DGHUD.MapSettings.Title",self.map_settings_panel,"background:transparent;color:"..t.accent..";font-weight:700;")
  self.map_settings_status=label("DGHUD.MapSettings.Status",self.map_settings_panel,"background:transparent;color:"..t.muted..";")
  self.map_settings_save=label("DGHUD.MapSettings.Save",self.map_settings_panel,"background:#193024;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;")
  self.map_settings_cancel=label("DGHUD.MapSettings.Cancel",self.map_settings_panel,"background:#171b18;border:1px solid "..t.border..";border-radius:5px;color:"..t.text..";font-weight:700;")
  self.map_settings_fields={}; self.map_settings_field_order={"minimum_height","height_percent","maximum_height","zoom_step","zoom_min","zoom_max","walk_timeout","special_timeout"}
  local mapFieldLabels={minimum_height="Minimum height (90–300 px)",height_percent="Height share (20–70%)",maximum_height="Maximum height (140–700 px)",zoom_step="Zoom step (0.5–10)",zoom_min="Minimum zoom (3–30)",zoom_max="Maximum zoom (10–100)",walk_timeout="Step timeout (3–60 sec)",special_timeout="Special exit timeout (3–60 sec)"}
  for _,key in ipairs(self.map_settings_field_order) do local caption=label("DGHUD.MapSettings.Caption."..key,self.map_settings_content,"background:transparent;color:"..t.text..";"); local edit=input("DGHUD.MapSettings.Input."..key,self.map_settings_content,self.geyser); self.map_settings_fields[key]={caption=caption,input=edit,label=mapFieldLabels[key]} end
  self.map_settings_toggle_order={"enabled","gate","portal","door","arch","path","other"}; self.map_settings_toggles={}
  local mapToggleLabels={enabled="Automapping",gate="Gates",portal="Portals",door="Doors",arch="Arches",path="Paths",other="Other special exits"}
  for _,key in ipairs(self.map_settings_toggle_order) do local button=label("DGHUD.MapSettings.Toggle."..key,self.map_settings_content); button.option_text=mapToggleLabels[key]; button:setClickCallback(function() self.map_settings_draft[key]=not self.map_settings_draft[key]; self:renderMapSettings(false) end); self.map_settings_toggles[key]=button end
  self.map_settings_clear_current=label("DGHUD.MapSettings.ClearCurrent",self.map_settings_content,"background:#302018;border:1px solid #9b6a42;border-radius:5px;color:#e5b17a;font-weight:700;")
  self.map_settings_clear_all=label("DGHUD.MapSettings.ClearAll",self.map_settings_content,"background:#3a1715;border:1px solid #a94d46;border-radius:5px;color:#ffb0a8;font-weight:700;")
  self.map_settings_library=label("DGHUD.MapSettings.Library",self.map_settings_content,"background:#193024;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;")
  self.map_settings_area_name=input("DGHUD.MapSettings.AreaName",self.map_settings_content,self.geyser)
  self.map_settings_subarea_name=input("DGHUD.MapSettings.SubareaName",self.map_settings_content,self.geyser)
  self.map_settings_rename_area=label("DGHUD.MapSettings.RenameArea",self.map_settings_content,"background:#17231c;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;")
  self.map_settings_rename_subarea=label("DGHUD.MapSettings.RenameSubarea",self.map_settings_content,"background:#17231c;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;")
  self.map_settings_save:setClickCallback(function() return self:saveMapSettings() end); self.map_settings_cancel:setClickCallback(function() return self:hideMapSettings() end); self.map_settings_overlay:setClickCallback(function() return self:hideMapSettings() end)
  self.map_settings_clear_current:setClickCallback(function() if self.map_settings_action_callback then return self.map_settings_action_callback("clear_current") end end)
  self.map_settings_clear_all:setClickCallback(function() if self.map_settings_action_callback then return self.map_settings_action_callback("clear_all") end end)
  if self.settings.world_map then
    self.map_settings_change=label("DGHUD.MapSettings.Change",self.map_settings_content,"background:#193024;border:1px solid #66957e;border-radius:4px;color:#edf5ee;")
    self.map_settings_change:echo("<center><b>CHANGE MAP…</b></center>")
    self.map_settings_change:setClickCallback(function() return self.map_settings_action_callback("world_picker") end)
    self.map_settings_reset=label("DGHUD.MapSettings.Reset",self.map_settings_content,"background:#17231c;border:1px solid #aa8750;border-radius:4px;color:#efcb86;")
    self.map_settings_reset:echo("<center><b>RESET TO WORLD MAP…</b></center>")
    self.map_settings_reset:setClickCallback(function() return self.map_settings_action_callback("world_reset") end)
  end
  self.map_settings_library:setClickCallback(function() if self.map_settings_action_callback then return self.map_settings_action_callback("map_library") end end)
  local function renameMapPart(action,input,key)
    if not self.map_settings_action_callback then return nil,"map naming is unavailable" end
    local ok,native=self.map_settings_action_callback(action,input:getText())
    if not ok then self.map_settings_error=native; self:renderMapSettings(false); return nil,native end
    self.map_settings_error=nil; self.map_settings_draft[key]=ok; self.map_settings_status_text="Saved map name: "..tostring(native or ok); self:renderMapSettings(false); return ok
  end
  self.map_settings_rename_area:setClickCallback(function() return renameMapPart("rename_area",self.map_settings_area_name,"current_area_name") end)
  self.map_settings_rename_subarea:setClickCallback(function() return renameMapPart("rename_subarea",self.map_settings_subarea_name,"current_subarea_name") end)
  self.map_settings_visible=false
  MapPanel.create(self,label)
  self.feedback_overlay=label("DGHUD.Feedback.Overlay",self.root,"background:rgba(0,0,0,0.72);")
  self.feedback_panel=Geyser.Container:new({name="DGHUD.Feedback.Panel",x=0,y=0,width=680,height=430},self.root)
  self.feedback_bg=label("DGHUD.Feedback.Background",self.feedback_panel,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;")
  self.feedback_title=label("DGHUD.Feedback.Title",self.feedback_panel,"background:transparent;color:"..t.accent..";font-weight:700;")
  self.feedback_explanation=label("DGHUD.Feedback.Explanation",self.feedback_panel,"background:transparent;color:"..t.text..";")
  self.feedback_kind=label("DGHUD.Feedback.Kind",self.feedback_panel,"background:#193024;border:1px solid "..t.jade..";border-radius:4px;color:"..t.jade..";font-weight:700;")
  self.feedback_summary_label=label("DGHUD.Feedback.SummaryLabel",self.feedback_panel,"background:transparent;color:"..t.muted..";")
  self.feedback_summary=input("DGHUD.Feedback.Summary",self.feedback_panel,self.geyser)
  self.feedback_details_label=label("DGHUD.Feedback.DetailsLabel",self.feedback_panel,"background:transparent;color:"..t.muted..";")
  self.feedback_details=input("DGHUD.Feedback.Details",self.feedback_panel,self.geyser)
  self.feedback_status=label("DGHUD.Feedback.Status",self.feedback_panel,"background:transparent;color:"..t.muted..";")
  self.feedback_send=label("DGHUD.Feedback.Send",self.feedback_panel,"background:#193024;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;")
  self.feedback_cancel=label("DGHUD.Feedback.Cancel",self.feedback_panel,"background:#171b18;border:1px solid "..t.border..";border-radius:5px;color:"..t.text..";font-weight:700;")
  self.feedback_kind:setClickCallback(function() self.feedback_draft.kind=self.feedback_draft.kind=="request" and "feedback" or "request"; return self:renderFeedback(false) end)
  self.feedback_send:setClickCallback(function() return self:sendFeedback() end); self.feedback_cancel:setClickCallback(function() return self:hideFeedback() end); self.feedback_overlay:setClickCallback(function() return self:hideFeedback() end)
  self.feedback_visible=false; self.feedback_sending=false
  for _,widget in ipairs({self.feedback_overlay,self.feedback_panel,self.feedback_bg,self.feedback_title,self.feedback_explanation,self.feedback_kind,self.feedback_summary_label,self.feedback_summary,self.feedback_details_label,self.feedback_details,self.feedback_status,self.feedback_send,self.feedback_cancel}) do widget:hide() end
  self.support_overlay=label("DGHUD.Support.Overlay",self.root,"background:rgba(0,0,0,0.72);"); self.support_panel=Geyser.Container:new({name="DGHUD.Support.Panel",x=0,y=0,width=520,height=330},self.root); self.support_bg=label("DGHUD.Support.Background",self.support_panel,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;"); self.support_title=label("DGHUD.Support.Title",self.support_panel,"background:transparent;color:"..t.accent..";font-weight:700;"); self.support_text=label("DGHUD.Support.Text",self.support_panel,"background:transparent;color:"..t.text..";"); self.support_feedback=label("DGHUD.Support.Feedback",self.support_panel,"background:#193024;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";font-weight:700;"); self.support_debug=label("DGHUD.Support.Debug",self.support_panel,"background:#17231c;border:1px solid "..t.border..";border-radius:5px;color:"..t.accent..";font-weight:700;"); self.support_close=label("DGHUD.Support.Close",self.support_panel,"background:#171b18;border:1px solid "..t.border..";border-radius:5px;color:"..t.text..";font-weight:700;"); self.support_status=label("DGHUD.Support.Status",self.support_panel,"background:transparent;color:"..t.muted..";")
  self.support_feedback:setClickCallback(function() self:hideSupport(); return self:showFeedback() end); self.support_debug:setClickCallback(function() if not self.options_action_callback then return nil,"debug submission is unavailable" end; self.support_status_text="Sending privacy-safe debug report…"; self:renderSupport(); local ok,err=self.options_action_callback("send_debug"); if not ok then self.support_status_text="Could not send: "..tostring(err); self:renderSupport() end; return ok,err end); self.support_close:setClickCallback(function() return self:hideSupport() end); self.support_overlay:setClickCallback(function() return self:hideSupport() end); self.support_visible=false
  for _,widget in ipairs({self.support_overlay,self.support_panel,self.support_bg,self.support_title,self.support_text,self.support_feedback,self.support_debug,self.support_close,self.support_status}) do widget:hide() end
  local rollerWidgets={self.roller_overlay,self.roller_panel,self.roller_bg,self.roller_content,self.roller_title,self.roller_status,self.roller_save,self.roller_cancel,self.roller_arrange_caption,self.roller_minimums_only}; for _,button in pairs(self.roller_arrange_buttons) do rollerWidgets[#rollerWidgets+1]=button end; for _,entry in pairs(self.roller_fields) do rollerWidgets[#rollerWidgets+1]=entry.caption; rollerWidgets[#rollerWidgets+1]=entry.input end; for _,button in pairs(self.roller_toggles) do rollerWidgets[#rollerWidgets+1]=button end; for _,button in pairs(self.roller_action_buttons) do rollerWidgets[#rollerWidgets+1]=button end; for _,widget in ipairs(rollerWidgets) do widget:hide() end
  if self.help_close.setToolTip then pcall(self.help_close.setToolTip,self.help_close,"Close DGHUD command guide") end
  self.help_visible=false
  for _,widget in ipairs({self.help_overlay,self.help_panel,self.help_bg,self.help_title,self.help_copy,self.help_close,self.help_output,self.help_content}) do widget:hide() end
  self.map_library_overlay=label("DGHUD.MapLibrary.Overlay",self.root,"background:rgba(0,0,0,0.72);")
  self.map_library_panel=Geyser.Container:new({name="DGHUD.MapLibrary.Panel",x=0,y=0,width=720,height=520},self.root)
  self.map_library_bg=label("DGHUD.MapLibrary.Background",self.map_library_panel,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;")
  self.map_library_title=label("DGHUD.MapLibrary.Title",self.map_library_panel,"background:transparent;color:"..t.accent..";font-weight:700;")
  self.map_library_copy=label("DGHUD.MapLibrary.Copy",self.map_library_panel,"background:transparent;color:"..t.text..";")
  self.map_library_search_label=label("DGHUD.MapLibrary.SearchLabel",self.map_library_panel,"background:transparent;color:"..t.muted..";")
  self.map_library_search=input("DGHUD.MapLibrary.Search",self.map_library_panel,self.geyser)
  self.map_library_modes={}; self.map_library_mode_order={"collections","library"}; self.map_library_mode="collections"
  local modeLabels={collections="MY MAPS",library="SHARED LIBRARY"}
  for _,key in ipairs(self.map_library_mode_order) do local button=label("DGHUD.MapLibrary.Mode."..key,self.map_library_panel); button.option_text=modeLabels[key]; button:setClickCallback(function() return self:setMapLibraryMode(key) end); self.map_library_modes[key]=button end
  self.map_library_filters={}; self.map_library_filter_order={"all","full_map","area","subarea"}; self.map_library_filter="all"; self.map_library_query=""
  local filterLabels={all="ALL",full_map="FULL MAPS",area="AREAS",subarea="SUBAREAS"}
  for _,key in ipairs(self.map_library_filter_order) do local button=label("DGHUD.MapLibrary.Filter."..key,self.map_library_panel); button.option_text=filterLabels[key]; button:setClickCallback(function() return self:setMapLibraryFilter(key) end); self.map_library_filters[key]=button end
  if self.map_library_search.setAction then self.map_library_search:setAction(function(value) if self.map_library_mode=="collections" then self.map_collection_name=tostring(value or ""); return true end; return self:setMapLibrarySearch(value) end) end
  self.map_library_list=Geyser.ScrollBox:new({name="DGHUD.MapLibrary.List",x=18,y=154,width=684,height=214},self.map_library_panel)
  self.map_library_rows={}; self.map_library_catalog={}; self.map_library_visible_catalog={}; self.map_library_selected=nil; self.map_library_import_pending=false; self.map_library_status="Choose FIND MAPS to see shared maps, or SHARE MY MAP to send yours for review."
  self.map_collection_list=Geyser.ScrollBox:new({name="DGHUD.MapLibrary.Collections",x=18,y=154,width=684,height=214},self.map_library_panel)
  self.map_collection_rows={}; self.map_collections={}; self.map_collection_selected=nil; self.map_collection_replace_pending=false
  self.map_library_copy_button=label("DGHUD.MapLibrary.CopyButton",self.map_library_panel,"background:#17231c;border:1px solid "..t.jade..";border-radius:4px;color:"..t.jade..";font-weight:700;")
  self.map_library_close=label("DGHUD.MapLibrary.Close",self.map_library_panel,"background:#17231c;border:1px solid "..t.border..";border-radius:4px;color:"..t.text..";font-weight:700;")
  self.map_library_actions={}; self.map_library_action_order={"browse","install","publish_all","publish_area","publish_subarea","export_all","export_area","export_subarea","keep","replace","skip","confirm","cancel","report"}
  local libraryLabels={browse="FIND SHARED MAPS",install="USE SELECTED MAP",publish_all="SHARE ALL",publish_area="SHARE CURRENT AREA",publish_subarea="SHARE CURRENT SUBAREA",export_all="BACK UP ALL",export_area="BACK UP CURRENT AREA",export_subarea="BACK UP CURRENT SUBAREA",keep="KEEP MY MAP",replace="USE SHARED MAP",skip="SKIP THIS AREA",confirm="FINISH INSTALLING",cancel="GO BACK",report="REPORT A PROBLEM"}
  for _,key in ipairs(self.map_library_action_order) do local button=label("DGHUD.MapLibrary.Action."..key,self.map_library_panel,"background:#17231c;border:1px solid "..t.border..";border-radius:5px;color:"..t.jade..";font-weight:700;"); button.option_text=libraryLabels[key]; button:setClickCallback(function() if self.map_library_action_callback then return self.map_library_action_callback(key) end; return nil,"map library action is not connected" end); self.map_library_actions[key]=button end
  self.map_collection_actions={}; self.map_collection_action_order={"use_collection","share_collection","rename_collection","duplicate_edit","backup_collection","delete_collection","replace_collection"}
  local collectionLabels={use_collection="USE",share_collection="SHARE SELECTED MAP",rename_collection="RENAME",duplicate_edit="DUPLICATE & EDIT",backup_collection="BACKUP",delete_collection="DELETE",replace_collection="REPLACE"}
  for _,key in ipairs(self.map_collection_action_order) do local button=label("DGHUD.MapLibrary.CollectionAction."..key,self.map_library_panel,"background:#17231c;border:1px solid "..t.border..";border-radius:5px;color:"..t.jade..";font-weight:700;"); button.option_text=collectionLabels[key]; button:setClickCallback(function() return self:selectMapCollectionAction(key) end); self.map_collection_actions[key]=button end
  self.map_library_download_actions={}; self.map_library_download_action_order={"download_new","merge_current","replace_current","update_collection","upload_my_version"}; local downloadLabels={download_new="DOWNLOAD AS NEW",merge_current="ADD TO CURRENT MAP",replace_current="REPLACE CURRENT",update_collection="UPDATE MY COPY",upload_my_version="UPLOAD MY VERSION"}
  for _,key in ipairs(self.map_library_download_action_order) do local button=label("DGHUD.MapLibrary.DownloadAction."..key,self.map_library_panel,"background:#17231c;border:1px solid "..t.border..";border-radius:5px;color:"..t.jade..";font-weight:700;"); button.option_text=downloadLabels[key]; button:setClickCallback(function() return self:selectMapLibraryDownloadAction(key) end); self.map_library_download_actions[key]=button end
  self.map_library_close:setClickCallback(function() return self:hideMapLibrary() end); self.map_library_overlay:setClickCallback(function() return self:hideMapLibrary() end)
  self.map_library_copy_button:setClickCallback(function() if self.copy_text_callback then return self.copy_text_callback("Map Library\n\nFIND SHARED MAPS: Load maps shared by other players.\nDOWNLOAD AS NEW: Keep the selected map as a separate editable collection.\nADD TO CURRENT MAP: Combine your Current Map with the selected Downloaded Map, then create a new editable combined copy. Choose which map wins room-number collisions before installing.\nREPLACE CURRENT: Replace your active map after a warning and automatic backup.\nSHARE MY MAP: Send your current map to the owner for safety review. No GitHub account is needed.\nREPORT A PROBLEM: Send the most recent map error for help.\n\nShared maps never silently overwrite personal rooms. You choose whether the Current Map wins, the Downloaded Map wins, or overlapping areas are skipped.") end end)
  self.map_library_visible=false
  for _,widget in ipairs({self.map_library_overlay,self.map_library_panel,self.map_library_bg,self.map_library_title,self.map_library_copy,self.map_library_search_label,self.map_library_search,self.map_library_list,self.map_collection_list,self.map_library_copy_button,self.map_library_close}) do widget:hide() end; for _,button in pairs(self.map_library_filters) do button:hide() end; for _,button in pairs(self.map_library_modes) do button:hide() end; for _,button in pairs(self.map_library_actions) do button:hide() end; for _,button in pairs(self.map_collection_actions) do button:hide() end; for _,button in pairs(self.map_library_download_actions) do button:hide() end
  self:setChatVisible(settings.chat and settings.chat.visible)
  self:setChatSounds(settings.chat and settings.chat.sounds)
  return self
end
function View:isChatVisible()
  return self.chat_visible~=false and not (self.layout and self.layout.chat_visible==false)
end
function View:applyChatVisibility()
  local layout=self.layout
  local widgets={self.chat_container,self.chat_bg,self.chat_tabs,self.chat_output,self.chat_resize_handle}
  if not self:isChatVisible() then
    self.chat_drag=nil; self.chat_tabs_refresh_pending=true
    for _,widget in ipairs(widgets) do widget:hide() end
    for _,button in ipairs(self.chat_buttons or {}) do button:hide() end
    self.chat_container:resize(layout and (layout.chat_width or layout.console_width) or "100%",0)
    self.chat_output:resize("100%-"..((layout and layout.chat_padding or 8)*2),0)
    return false
  end
  if layout then
    place(self.chat_container,layout.chat_x or layout.left,layout.header_height or layout.top,layout.chat_width or layout.console_width,layout.chat_height or 240)
    place(self.chat_bg,0,0,"100%","100%")
    place(self.chat_tabs,0,0,"100%",32)
    place(self.chat_output,layout.chat_padding or 8,36,"100%-"..((layout.chat_padding or 8)*2),"100%-44")
    place(self.chat_resize_handle,0,math.max(0,(layout.chat_height or 240)-8),"100%",math.min(8,layout.chat_height or 240))
  else
    self.chat_container:resize("100%",240); self.chat_output:resize("100%-16","100%-44")
    place(self.chat_resize_handle,0,232,"100%",8)
    for _,widget in ipairs(widgets) do widget:show() end
  end
  self.chat_resize_handle:raise()
  if self.practice_visible then self:raisePracticePanel() end
  for _,button in ipairs(self.chat_buttons or {}) do button:show() end
  if self.chat_tabs_refresh_pending then self:renderChatTabs(self.chat_categories,self.chat_active_filter) end
  return true
end
function View:setChatVisible(visible)
  self.chat_visible=visible~=false
  self:applyChatVisibility()
  if self.chat_settings_visibility then self:renderChatSettings() end
  return self.chat_visible
end
local function chatWidgetAvailable(widget)
  return type(widget)=="table" and not widget.deleted and widget.visible~=false and not widget.hidden and not widget.auto_hidden
end
local function chatResizeY(event,coordinate)
  if type(event)~="table" or (event.button~=nil and event.button~="LeftButton") then return nil end
  coordinate=coordinate or (event.globalY~=nil and "globalY" or "y")
  local value=tonumber(event[coordinate])
  -- Native callbacks may carry malformed or non-finite coordinates.
  if not value or value~=value or math.abs(value)==math.huge then return nil end
  return value,coordinate
end
function View:setChatSize(mode,height_pixels)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  mode=mode or "normal"
  local height=mode=="custom" and ChatSize.clamp(height_pixels) or nil
  if mode=="custom" and not height or not ({normal=true,compact=true,large=true,custom=true})[mode] then return nil,"Invalid chat height." end
  self.settings.chat=self.settings.chat or {}
  self.settings.chat.size_mode=mode; self.settings.chat.height_pixels=height
  self.chat_resize_drag=nil
  if self.chat_settings_height_caption then self:renderChatSettings() end
  return true
end
function View:changeChatHeight(wanted)
  if self.disposed or not chatWidgetAvailable(self.root) then return nil,"HUD view is unavailable." end
  local candidate,err=ChatSize.change(self.settings.chat,wanted)
  if candidate and self.options_action_callback then
    local ok,saved,message=pcall(self.options_action_callback,"chat_height",nil,wanted)
    if self.disposed or not self.root then return nil,"HUD view is unavailable." end
    if ok and saved==true then
      self:setChatSize(ChatSize.mode(candidate),candidate.height_pixels)
      self.chat_settings_status_text="Chat height saved."
      self:renderChatSettings(); return true
    end
    err=ok and message or saved
  elseif candidate then err="Chat height settings are unavailable." end
  self.chat_settings_status_text=tostring(err or "Could not save chat height.")
  self:renderChatSettings(); return nil,self.chat_settings_status_text
end
function View:bindChatSizeCallbacks()
  local binding={}; self.chat_size_binding=binding; self.chat_resize_drag=nil
  self.chat_resize_release_mode="inert"
  for _,key in ipairs(chatSizeControls) do
    local button=self["chat_settings_height_"..key]
    button:setClickCallback(function()
      if self.chat_size_binding~=binding or self.disposed or not self.chat_settings_visible or not chatWidgetAvailable(self.root) or not chatWidgetAvailable(button) then return nil,"Chat settings are unavailable." end
      local wanted=key
      if key=="smaller" or key=="larger" then
        local height=self.layout and (self.layout.chat_requested_height or self.layout.chat_height) or self.settings.chat and self.settings.chat.height_pixels
        wanted=ChatSize.clamp((tonumber(height) or 240)+(key=="smaller" and -20 or 20))
      end
      return self:changeChatHeight(wanted)
    end)
  end
  local handle=self.chat_resize_handle
  local function active()
    return self.chat_size_binding==binding and self.chat_resize_release_mode~="inert" and self.chat_resize_handle==handle and not self.disposed and self:isChatVisible() and chatWidgetAvailable(self.root) and chatWidgetAvailable(self.chat_container) and chatWidgetAvailable(handle)
  end
  handle:setClickCallback(function(event)
    if self.chat_size_binding~=binding then return nil end
    self.chat_resize_drag=nil
    local y,coordinate=chatResizeY(event)
    local height=self.layout and tonumber(self.layout.chat_height)
    if not active() or not y or not height or height<=0 or height~=height or height==math.huge then return nil end
    self.chat_resize_drag={binding=binding,layout=self.layout,start_y=y,coordinate=coordinate,height=height}
    return true
  end)
  local release=function(event)
    if self.chat_size_binding~=binding then return nil end
    local drag=self.chat_resize_drag; self.chat_resize_drag=nil
    if not drag or drag.binding~=binding or not active() or drag.layout~=self.layout or drag.height~=self.layout.chat_height then return nil end
    local y=chatResizeY(event,drag.coordinate)
    if not y or y==drag.start_y then return nil end
    local wanted=ChatSize.clamp(drag.height+y-drag.start_y)
    if not wanted then return nil end
    return self:changeChatHeight(wanted)
  end
  -- Older Geyser labels expose only Mudlet's global release registration API.
  -- Without either API the grip stays inert; settings buttons still work.
  if type(handle.setReleaseCallback)=="function" and pcall(handle.setReleaseCallback,handle,release) then
    self.chat_resize_release_mode="method"
  elseif type(setLabelReleaseCallback)=="function" and pcall(setLabelReleaseCallback,handle.name,release) then
    self.chat_resize_release_mode="global"
  end
  if type(handle.setToolTip)=="function" then
    local tooltip=self.chat_resize_release_mode=="inert" and "Use Chat Settings > Height to resize chat. Dragging is unavailable in this Mudlet version." or "Drag the bottom edge to resize chat; saves on release."
    pcall(handle.setToolTip,handle,tooltip)
  end
end
local default_chat_filters=Channels.order
local reserved_chat_filters={ALL=true,ROOM=true,PRIVATE=true,MENTAL=true,DRAGON=true,PSYCIAN=true,STAFF=true,COMBAT=true,WORLD=true,OWN=true,WHISPER=true}
local function cleanChatCategory(value)
  local category=Channels.category(value)
  if category=="" or #category>32 or category:find("[%c<>]") or category=="OWN" or category=="WHISPER" then return nil end
  return category
end
local function chatFilterOrder(categories,preferred)
  local result={}; local seen={}
  local available={}; for _,category in ipairs(default_chat_filters) do available[category]=true end
  for _,value in ipairs(categories or {}) do
    local category=cleanChatCategory(value)
    if category and not reserved_chat_filters[category] then available[category]=true end
  end
  for _,value in ipairs(type(preferred)=="table" and preferred or {}) do local category=cleanChatCategory(value); if category and available[category] and not seen[category] then result[#result+1]=category; seen[category]=true end end
  for _,category in ipairs(default_chat_filters) do if not seen[category] then result[#result+1]=category; seen[category]=true end end
  for _,value in ipairs(categories or {}) do local category=cleanChatCategory(value); if category and available[category] and not seen[category] then result[#result+1]=category; seen[category]=true end end
  return result
end
View.chatFilterOrder=chatFilterOrder
local function chatTabWidth(category,font,combined)
  local caption=combined and (category==Channels.linkFilter and "LINK" or category=="LINK" and "LINK (custom)") or category
  return math.max(42,math.min(combined and category=="LINK" and 120 or 96,math.floor(#tostring(caption)*(tonumber(font) or 13)*.55+18)))
end
function View:setChatFilterCallback(callback)
  self.chat_filter_callback=type(callback)=="function" and callback or nil
  return true
end
function View:setChatOrderCallback(callback)
  self.chat_order_callback=type(callback)=="function" and callback or nil
  return true
end
function View:reorderChatTab(category,targetIndex)
  category=cleanChatCategory(category); local old=self.chat_filter_order or {}
  if not category or #old<2 then return false end
  local sourceIndex; for index,value in ipairs(old) do if value==category then sourceIndex=index; break end end
  targetIndex=math.max(1,math.min(#old,math.floor(tonumber(targetIndex) or sourceIndex or 1)))
  if not sourceIndex or sourceIndex==targetIndex then return false end
  local reordered={}; for index,value in ipairs(old) do if index~=sourceIndex then reordered[#reordered+1]=value end end
  table.insert(reordered,targetIndex,category)
  if self.chat_order_callback then
    local ok,accepted,message=pcall(self.chat_order_callback,reordered)
    if not ok or accepted==nil or accepted==false then self.chat_drag=nil; return nil,tostring(message or accepted or "Could not save chat tab order") end
  end
  self.settings.chat=self.settings.chat or {}; self.settings.chat[self.chat_presentation_combined and "combined_tab_order" or "tab_order"]=reordered; self.chat_filter_order=reordered; self.chat_drag=nil
  self:renderChatTabs(self.chat_categories,self.chat_active_filter)
  return true
end
function View:renderChatTabs(categories,activeFilter)
  self.chat_categories={}; for _,category in ipairs(type(categories)=="table" and categories or {}) do self.chat_categories[#self.chat_categories+1]=category end
  if self:syncChatSoundRows() and self.chat_settings_visible and self.layout then self:layoutChatSettings(self.layout) end
  self.chat_active_filter=Channels.category(activeFilter or "ALL")
  categories=self.chat_categories; activeFilter=self.chat_active_filter
  if not self:isChatVisible() then self:applyChatVisibility(); return true end
  if self.chat_drag then self.chat_tabs_refresh_pending=true; return true end
  self.chat_tabs_refresh_pending=nil
  for _,button in ipairs(self.chat_buttons or {}) do if button.delete then button:delete() end end
  self.chat_buttons={}; self.chat_overflow_button=nil; self.chat_filter_order=chatFilterOrder(categories,self.settings.chat and self.settings.chat.tab_order)
  self.chat_presentation_combined=false
  if self.chat_combine_links then self.chat_filter_order,self.chat_presentation_combined=Channels.combinedOrder(self.chat_filter_order,categories,self.settings.chat and self.settings.chat.combined_tab_order) end
  if self.chat_presentation_combined and Channels.linkMembers[activeFilter] then activeFilter=Channels.linkFilter end
  local width=math.max(80,tonumber(self.layout and self.layout.chat_width) or 640)
  local font=tonumber(self.layout and self.layout.chat_font) or 13
  local gap,padding,overflowWidth=4,8,64
  local total=padding
  for _,category in ipairs(self.chat_filter_order) do total=total+chatTabWidth(category,font,self.chat_presentation_combined)+gap end
  local visible={}; local hidden={}
  if total+padding-gap<=width then
    for _,category in ipairs(self.chat_filter_order) do visible[#visible+1]=category end
  else
    local room=math.max(42,width-padding*2-overflowWidth-gap)
    local used=0
    for _,category in ipairs(self.chat_filter_order) do
      local needed=chatTabWidth(category,font,self.chat_presentation_combined)+(used>0 and gap or 0)
      if used+needed<=room or #visible==0 then visible[#visible+1]=category; used=used+needed else hidden[#hidden+1]=category end
    end
    local active=tostring(activeFilter or "ALL"):upper(); local activeHidden=false
    for _,category in ipairs(hidden) do if category==active then activeHidden=true; break end end
    if activeHidden and #visible>0 then visible[#visible]=active; hidden={}; local selected={}
      for _,category in ipairs(visible) do selected[category]=true end
      for _,category in ipairs(self.chat_filter_order) do if not selected[category] then hidden[#hidden+1]=category end end
    end
  end
  self.chat_overflow_categories=hidden
  local t=self.settings.theme; local x=padding; local active=tostring(activeFilter or "ALL"):upper()
  local maxNormal=width-padding-(#hidden>0 and overflowWidth+gap or 0)
  for visibleIndex,category in ipairs(visible) do
    local remaining=maxNormal-x; if remaining<=0 then break end
    local button=label("DGHUD.Chat.Tab."..(#self.chat_buttons+1),self.chat_tabs,nil,self.geyser)
    local buttonWidth=math.min(chatTabWidth(category,font,self.chat_presentation_combined),remaining)
    place(button,x,4,buttonWidth,24); x=x+buttonWidth+gap
    local selected=category
    button.category=selected
    button:setStyleSheet("background:"..(selected==active and "#26382d" or "#121a16")..";border:1px solid "..(selected==active and t.jade or t.border)..";border-radius:4px;color:"..(selected==active and t.jade or t.muted)..";font-size:"..font.."px;")
    local caption=self.chat_presentation_combined and (selected==Channels.linkFilter and "LINK" or selected=="LINK" and "LINK (custom)") or selected
    button:echo("<center><b>"..safeText(caption).."</b></center>")
    if button.setToolTip then button:setToolTip("Click to view. Drag left or right to reorder.") end
    local logicalIndex; for index,value in ipairs(self.chat_filter_order) do if value==selected then logicalIndex=index; break end end
    button:setClickCallback(function(event)
      if type(event)~="table" then if self.chat_filter_callback then return self.chat_filter_callback(selected) end; return end
      if event.button and event.button~="LeftButton" then return end
      self.chat_drag={category=selected,index=logicalIndex,start_x=tonumber(event.globalX or event.x),width=buttonWidth}
    end)
    local release=function(event)
      local drag=self.chat_drag; self.chat_drag=nil
      if not drag or drag.category~=selected then return end
      local finish=type(event)=="table" and tonumber(event.globalX or event.x) or drag.start_x
      local delta=(finish and drag.start_x) and finish-drag.start_x or 0
      if math.abs(delta)<math.max(8,drag.width*.2) then if self.chat_filter_callback then return self.chat_filter_callback(selected) end; return end
      local step=math.max(1,drag.width+gap); local offset=delta>0 and math.floor(delta/step+.5) or math.ceil(delta/step-.5)
      return self:reorderChatTab(selected,drag.index+offset)
    end
    if button.setReleaseCallback then button:setReleaseCallback(release) elseif type(setLabelReleaseCallback)=="function" then setLabelReleaseCallback(button.name,release) end
    button.drag_index=logicalIndex; button.visible_index=visibleIndex
    self.chat_buttons[#self.chat_buttons+1]=button
  end
  if #hidden>0 then
    local button=label("DGHUD.Chat.Tab.More",self.chat_tabs,nil,self.geyser); place(button,math.max(padding,width-padding-overflowWidth),4,overflowWidth,24)
    button:setStyleSheet("background:#121a16;border:1px solid "..t.border..";border-radius:4px;color:"..t.muted..";font-size:"..font.."px;")
    button:echo("<center><b>MORE "..#hidden.."</b></center>")
    button:setClickCallback(function()
      self.chat_overflow_cursor=((self.chat_overflow_cursor or 0)%#self.chat_overflow_categories)+1
      if self.chat_filter_callback then self.chat_filter_callback(self.chat_overflow_categories[self.chat_overflow_cursor]) end
    end)
    self.chat_overflow_button=button; self.chat_buttons[#self.chat_buttons+1]=button
  end
  if self.practice_visible then self:raisePracticePanel() end
end
local function listTabs(view,buttons,keys,active,x,y,width,height,gap)
  local theme=view.settings.theme
  -- Give longer captions more room at the same font size. Shorten Inventory
  -- and Tactical before falling back to three-letter tabs on tiny rails.
  local usable=width-gap*(#keys-1)
  local captions,letters,font={}
  for _,limit in ipairs({9,6,3}) do
    letters=0
    for i,key in ipairs(keys) do
      captions[i]=#listLabels[key]<=limit and listLabels[key] or shortLabels[key]
      letters=letters+#captions[i]
    end
    font=math.floor((usable-4*#keys)/(.75*letters))
    if font>=10 then break end
  end
  font=math.min(view.layout.list_font,math.max(8,font))
  local pad=(usable-letters*font*.75)/#keys
  for i,key in ipairs(keys) do
    -- Tactical keeps one button and callback across all four presentations.
    local button=buttons[key] or view.right_list_tabs[key]; local selected=key==active
    local text=captions[i]
    local w=pad+#text*font*.75
    place(button,x,y,w,height)
    x=x+w+gap
    button:setStyleSheet("background:"..(selected and "#193024" or "#111713")..";border:1px solid "..(selected and theme.jade or theme.border)..";border-radius:4px;color:"..(selected and theme.jade or theme.muted)..";font-weight:700;font-size:"..font.."px;")
    button:echo(View.withFont("<center><b>"..text.."</b></center>",font))
    indicator(view,button,key,height)
  end
end

-- The heading scrolls with the corridors. Keep the cast count and full names
-- even on narrow rails, adding alignment only when it needs no extra scroll.
function View:renderSpells(viewport,glyph)
  local spells=self.last_state and self.last_state.spells or {}
  local items=spells.known and spells.items or {}
  local theme=self.settings.theme
  local lines,columns={},0
  if #items==0 then
    if spells.known then lines[1]="No prepared spells" end
    lines[#lines+1]="<span style='color:"..theme.accent.."'>Type info runespells</span>"
    columns=spells.known and #"No prepared spells" or #"Type info runespells"
  else
    local rows={{"#","Spell","Alias","Al","Casts"}}
    local widths={}
    for i,heading in ipairs(rows[1]) do widths[i]=#heading end
    for _,spell in ipairs(items) do
      local row={spell.number,spell.name,spell.alias,spell.alignment,spell.casts}
      for i=1,#widths do
        row[i]=safeChatText(row[i])
        widths[i]=math.max(widths[i],runeTextColumns(row[i]))
      end
      rows[#rows+1]=row
    end
    columns=widths[1]+widths[2]+widths[3]+widths[5]+3
    local align=(columns+widths[4]+1)*glyph<=viewport
    if align then columns=columns+widths[4]+1 end
    -- In the shortest compact band a horizontal scrollbar can cover the
    -- only row. Put the alias and casts below the name in that case.
    local split=columns*glyph>viewport and widgetHeight(self.spells_output)<
      self.layout.list_row_height+self.layout.list_horizontal_scrollbar_height
    if split then columns=widths[1]+1+math.max(widths[2],widths[3]+1+widths[5]) end
    for index,row in ipairs(rows) do
      local function cell(i)
        local pad=string.rep("&nbsp;",widths[i]-runeTextColumns(row[i]))
        local text=esc(row[i]):gsub(" ","&nbsp;")
        if index>1 and i==3 then text="<span style='color:"..theme.jade.."'>"..text.."</span>" end
        return (i==1 or i==5) and pad..text or text..pad
      end
      local name=cell(1).."&nbsp;"..cell(2)
      local casts=cell(3).."&nbsp;"..(align and cell(4).."&nbsp;" or "")..cell(5)
      if split then
        lines[#lines+1]=name
        lines[#lines+1]=string.rep("&nbsp;",widths[1]+1)..casts
      else lines[#lines+1]=name.."&nbsp;"..casts end
    end
    for i=1,split and 2 or 1 do lines[i]="<span style='color:"..theme.accent.."'><b>"..lines[i].."</b></span>" end
  end
  local html="<div style='white-space:nowrap'>"..table.concat(lines,"<br>").."</div>"
  if self.spells_signature~=html then self.spells_content:echo(html); self.spells_signature=html end
  self.spells_content_width=math.max(viewport,math.ceil(columns*glyph))
  self.spells_horizontal_overflow=self.spells_content_width>viewport
  place(self.spells_content,0,0,self.spells_content_width,math.ceil(#lines*self.layout.list_row_height)+2)
end

function View:hideTactical()
  self.tactical:hide(); self.tactical_output:hide(); self.tactical_refresh:hide(); self.tactical_content:hide()
end

-- Both reports use the same slot, with independent native scroll positions.
function View:layoutReport(key,x,y,width,height,listX,top,bottom)
  self.placed_report=key
  local layout,t=self.layout,self.settings.theme
  local card,output=self[key],self[key.."_output"]
  local outer=self.list_outer_width
  place(card,x,y,width,height)
  place(output,listX,top,outer,math.max(1,bottom-top))
  local viewport=listViewportWidth(output,outer,self.list_scrollbar_width)
  local glyph=math.max(1,self.list_character_width)
  if key=="spells" then
    self:renderSpells(viewport,glyph)
    View.raiseCards({card,output,self.spells_content})
    return
  end
  -- Keep Tactical's refresh button inside its scroll box so short panes
  -- can reach every rank. Selecting either tab sends no game commands.
  local data=self.last_state and self.last_state.tactical or {}
  local columns=math.max(6,math.floor(viewport/glyph))
  local heading=math.max(18,layout.list_row_height+2)
  local button=self.tactical_refresh
  local action=data.pending and "WAITING" or columns>=12 and "REFRESH TAC" or "REFRESH"
  place(button,0,0,viewport,heading)
  button:echo(View.withFont("<center><b>"..action.."</b></center>",math.min(layout.list_font,math.max(9,math.floor(viewport/#action)))))
  local rows,longest={},0
  local function row(text,color)
    longest=math.max(longest,runeTextColumns(text))
    local html=safeText(text):gsub(" ","&nbsp;")
    rows[#rows+1]=color and "<span style='color:"..color.."'><b>"..html.."</b></span>" or html
  end
  local function wrapped(text,color)
    local line=""
    for word in text:gmatch("%S+") do
      if line~="" and runeTextColumns(line)+1+runeTextColumns(word)>columns then row(line,color); line="" end
      line=line=="" and word or line.." "..word
    end
    if line~="" then row(line,color) end
  end
  local focus=data.focus==true and "On" or data.focus==false and "Off" or "Unknown"
  local ranks=data.ranks or {}
  local label=#ranks==0 and "No ranks" or data.stale and "Stale" or "Fresh"
  local statusColor=data.stale and t.accent or (#ranks>0 and t.jade or t.muted)
  local summary=label.." · Focus "..focus
  if runeTextColumns(summary)<=columns then row(summary,statusColor)
  else row(label,statusColor); wrapped("Focus "..focus) end
  if data.summary then
    local stats=data.summary
    local change=stats.delta and string.format(" (%+d)",stats.delta) or ""
    wrapped((stats.practice and "Practice targets " or "Listed ")..stats.total..change,t.jade)
    if stats.nearest then
      local n=stats.nearest
      wrapped("Nearest: "..(n==0 and "your rank" or n..(n==1 and " UD" or " UDs")),t.muted)
    end
  end
  if data.failure then wrapped(data.failure,t.accent)
  elseif data.stale and data.reason and data.reason~="Age" then wrapped(data.reason,t.muted) end
  if data.hint then wrapped(data.hint,t.accent) end
  if self.tactical_refresh_error then wrapped(self.tactical_refresh_error,t.accent) end
  for _,rank in ipairs(ranks) do
    local n=math.abs(rank.offset)
    local name=n==0 and "Your rank" or n..(n==1 and " UD" or " UDs")..(rank.offset>0 and " ahead" or " behind")
    wrapped(name,n==0 and t.jade or t.accent)
    for _,group in ipairs(rank.groups) do
      wrapped(group.name..(group.count>1 and " ×"..group.count or ""))
    end
  end
  local html="<div style='white-space:nowrap'>"..table.concat(rows,"<br>").."</div>"
  if html~=self.tactical_signature then self.tactical_content:echo(html); self.tactical_signature=html end
  place(self.tactical_content,0,heading+2,math.max(viewport,longest*glyph),math.ceil(#rows*layout.list_row_height)+4)
  View.raiseCards({self.tactical,self.tactical_output,self.tactical_content,button})
end

function View:layoutCompactLists(layout,top)
  self.right_lists_presentation="compact-tabs"
  local t=self.settings.theme; local width=math.max(1,tonumber(layout.window_width) or 760); local band_top=tonumber(layout.compact_band_top) or 62; local band_height=math.max(0,top-band_top)
  local listWidgets={inventory={self.inventory,self.inventory_title,self.inventory_output,self.inventory_content,self.inventory_footer},runes={self.runes,self.runes_title,self.runes_output,self.runes_content},skills={self.skills,self.skills_title,self.skills_output,self.skills_content}}
  for _,widgets in pairs(listWidgets) do for _,widget in ipairs(widgets) do widget:hide() end end
  for _,button in pairs(self.right_list_tabs or {}) do button:hide() end
  local summary_h=band_height>=130 and math.min(30,(layout.body_font or 16)+14) or 0
  if summary_h>0 then place(self.compact,6,band_top,width-12,summary_h) else self.compact:hide() end
  local tab_h=math.max(20,math.min(26,(layout.list_font or 10)+12)); local gap=4; local tab_y=band_top+summary_h+(summary_h>0 and 3 or 0)
  if top-tab_y<tab_h then return true end
  listTabs(self,self.right_list_tabs,self.right_list_tab_order,self.right_list_active,6,tab_y,width-12,tab_h,gap)
  local card_y=tab_y+tab_h+3; local card_h=math.max(0,top-card_y); if card_h<20 then return true end
  local active=self.right_list_active or "inventory"; if not self.right_list_tabs[active] then active="inventory"; self.right_list_active=active end
  -- Preserve at least one complete rendered row in very short windows. The
  -- card keeps normal padding whenever it fits and sheds only inner whitespace.
  local row_h=math.max(1,tonumber(layout.list_row_height) or 1)
  local row_minimum=row_h+(layout.list_horizontal_scrollbar_height or 0)
  local rp=math.max(0,math.min(7,layout.list_padding or 4,math.floor(math.max(0,card_h-row_minimum)/2)))
  local card_x=6; local card_w=width-12; local list_x=card_x+rp; local list_w=math.max(1,card_w-rp*2)
  self.list_outer_width=list_w; self.list_viewport_width,self.list_resolved_scrollbar_width=listViewportWidth(active=="inventory" and self.inventory_output or active=="runes" and self.runes_output or self.skills_output,list_w,self.list_scrollbar_width)
  self.skills_content_width=math.max(self.list_viewport_width,29*self.list_character_width); self.runes_content_width=math.max(self.list_viewport_width,View.runesRequiredColumns(self.last_state and self.last_state.runes and self.last_state.runes.items)*self.list_character_width)
  local inventoryItems=View.inventorySectionItems(self.last_state and self.last_state.inventory and self.last_state.inventory.items,self.inventory_active); self.inventory_content_width=math.max(self.list_viewport_width,(self.inventory_active=="backpack" or self.inventory_active=="damaged" or self.inventory_active=="repair") and 0 or View.inventoryRequiredColumns(inventoryItems)*self.list_character_width); self.list_content_width=self.skills_content_width
  self.inventory_horizontal_overflow=self.inventory_content_width>self.list_viewport_width; self.runes_horizontal_overflow=self.runes_content_width>self.list_viewport_width; self.skills_horizontal_overflow=self.skills_content_width>self.list_viewport_width
  self.skill_character_capacity=math.max(1,math.floor(self.skills_content_width/self.list_character_width)); self.skill_level_width=self.skill_character_capacity>=8 and 3 or 2; self.skill_use_width=self.skill_character_capacity>=8 and 4 or 3
  local fixedColumns=self.skill_level_width+self.skill_use_width; self.skill_column_gaps=math.min(2,math.max(0,self.skill_character_capacity-fixedColumns-1)); self.skill_name_width=math.min(20,math.max(1,self.skill_character_capacity-fixedColumns-self.skill_column_gaps))
  for key,widgets in pairs(listWidgets) do if key~=active then for _,widget in ipairs(widgets) do widget:hide() end end end
  local inventory_rows=#inventoryItems; local rune_rows=runeRows(self.last_state); local skill_rows=self.last_state and self.last_state.skills and #(self.last_state.skills.items or {}) or 0
  if reportTab(active) then
    self:layoutReport(active,card_x,card_y,card_w,card_h,list_x,card_y+rp,card_y+card_h-rp)
  elseif active=="inventory" then
    local vitals=self.last_state and self.last_state.vitals or {}; local footer_capacity=math.max(4,math.floor(list_w/math.max(1,self.list_character_width*((layout.list_font+2)/math.max(1,layout.list_font))))); self.inventory_footer_capacity=footer_capacity
    local footer_lines=View.inventoryFooterLines(vitals,t,footer_capacity); local footer_h=math.max(math.ceil(layout.list_row_height*(layout.list_font+2)/math.max(1,layout.list_font)),math.ceil((layout.list_font+2)*1.3))*#footer_lines+3; local inner_h=math.max(1,card_h-rp*2)
    local scrollbar_h=self.inventory_horizontal_overflow and layout.list_horizontal_scrollbar_height or 0
    if inner_h<footer_h+math.max(1,layout.list_row_height)+scrollbar_h then
      footer_h=0; self.inventory_footer_scrolling=true
    end
    local viewport_h=math.max(1,inner_h-footer_h)
    place(self.inventory,card_x,card_y,card_w,card_h); self.inventory_title:hide(); place(self.inventory_output,list_x,card_y+rp,list_w,viewport_h)
    if footer_h>0 then place(self.inventory_footer,list_x,card_y+card_h-rp-footer_h,list_w,footer_h) else self.inventory_footer:hide() end
    self:renderInventoryFooter(vitals)
    self.inventory_content:resize(self.inventory_content_width,math.max(viewport_h,inventory_rows*layout.list_row_height)); self.inventory_content:show()
  elseif active=="runes" then
    local viewport_h=math.max(1,card_h-rp*2); place(self.runes,card_x,card_y,card_w,card_h); self.runes_title:hide(); place(self.runes_output,list_x,card_y+rp,list_w,viewport_h); self.runes_content:resize(self.runes_content_width,math.max(viewport_h,rune_rows*layout.list_row_height)); self.runes_content:show()
  else
    local inner_h=math.max(1,card_h-rp*2); local wanted_title=layout.list_row_height+2
    local scrollbar_h=self.skills_horizontal_overflow and layout.list_horizontal_scrollbar_height or 0
    local title_h=inner_h>=wanted_title+row_h+scrollbar_h and wanted_title or 0
    local viewport_h=math.max(1,inner_h-title_h)
    place(self.skills,card_x,card_y,card_w,card_h); if title_h>0 then place(self.skills_title,list_x,card_y+rp,list_w,title_h) else self.skills_title:hide() end
    place(self.skills_output,list_x,card_y+rp+title_h,list_w,viewport_h); self.skills_content:resize(self.skills_content_width,math.max(viewport_h,skill_rows*layout.list_row_height)); self.skills_content:show()
  end
  local raised={self.compact,self.inventory,self.inventory_output,self.inventory_content,self.inventory_footer,self.runes,self.runes_output,self.runes_content,self.skills,self.skills_title,self.skills_output,self.skills_content}; for _,button in pairs(self.right_list_tabs or {}) do raised[#raised+1]=button end; View.raiseCards(raised)
  return true
end
function View:chartLayers()
  if not self.world_image then
    self.world_image=label("DGHUD.Chart.Image",self.mapper_frame,"background:#0b1315;border:0px;padding:0px;")
    self.world_caption=label("DGHUD.Chart.Caption",self.mapper_frame,"background:#162522;border:0px;color:#a1e5cf;")
  end
  return self.world_image,self.world_caption
end

function View:renderCombatDetails()
  local s=self.last_state
  if not s or not self.layout or not self.details then return end
  self.details:echo(View.detailsContent(s.combat,s.attributes,self.settings.theme,self.layout,s.vitals,self.color_styles_config))
  local protected=s.combat and s.combat.novice_protected==true
  if self.details.setToolTip then self.details:setToolTip(protected and "Novice protection confirmed by STAT." or "") end
end

local function paintHeader(self,s,layout)
  local t=self.settings.theme
  self.header:echo(View.headerContent(layout,t,s.character and s.character.full_name,s.character and s.character.language))
  self.attribute_strip:echo(View.attributeStripContent(s.attributes,t,layout))
  self:updateClock(s.clock)
end

function View:applyLayout(layout)
  self.data_layout_key=nil
  self.clock_text=nil
  self.world_size=nil
  self.layout=layout; local top=layout.header_height or layout.top; local t=self.settings.theme; local p=layout.panel_padding; local lp=layout.lower_panel_padding
  local was_inventory_footer_scrolling=self.inventory_footer_scrolling
  self.right_lists_presentation="hidden"
  self.placed_report=nil
  if self.skills_runes_active~="tactical" or not self.last_state or not self.last_state.tactical
      or self.last_state.tactical.pending then self.tactical_refresh_error=nil end
  for _,button in pairs(self.skills_runes_tabs or {}) do button:hide(); if button.setFontSize then button:setFontSize(layout.list_font) end end
  self.inventory_footer_scrolling=false
  local side_bottom=layout.command_line_clearance or 0
  local header_top_padding=math.max(10,(layout.color_toggle_height or 20)+8)
  self.header:setStyleSheet("background:"..t.background..";border-bottom:1px solid "..t.border..";color:"..t.text..";padding:"..header_top_padding.."px "..p.."px 6px "..p.."px;font-size:"..layout.body_font.."px;")
  self.clock_header:setStyleSheet("background:transparent;color:"..t.text..";padding:8px "..p.."px;text-align:right;")
  self.attribute_strip:setStyleSheet("background:transparent;color:"..t.text..";padding:10px 12px;font-size:"..layout.attribute_strip_font.."px;")
  self.identity:setStyleSheet("background:"..t.panel..";border-right:1px solid "..t.border..";border-bottom:1px solid "..t.border..";color:"..t.text..";padding:"..p.."px;font-size:"..layout.body_font.."px;qproperty-alignment: 'AlignTop | AlignLeft';")
  self.details:setStyleSheet("background:"..t.panel..";border:1px solid "..t.border..";border-radius:7px;color:"..t.text..";padding:"..(layout.combat_padding or layout.equipment_padding or p).."px;font-size:"..(layout.combat_font or layout.equipment_font or layout.body_font).."px;qproperty-alignment: 'AlignTop | AlignLeft';")
  self.left:setStyleSheet("background:"..t.panel..";border-left:1px solid "..t.border..";color:"..t.text..";padding:"..p.."px;font-size:"..layout.body_font.."px;")
  self.equipment:setStyleSheet("background:#101713;border:1px solid "..t.border..";border-radius:7px;color:"..t.text..";padding:2px "..(layout.equipment_padding or p).."px;font-size:"..(layout.equipment_font or layout.body_font).."px;")
  for _,card in ipairs({self.inventory,self.runes,self.skills}) do card:setStyleSheet("background:#101713;border:1px solid "..t.border..";border-radius:7px;color:"..t.text..";padding:"..(layout.list_padding or p).."px;font-size:"..layout.body_font.."px;") end
  for _,title in ipairs({self.inventory_title,self.runes_title,self.skills_title}) do title:setStyleSheet("background:transparent;color:"..t.accent..";font-size:"..layout.list_title_font.."px;font-weight:700;") end
  for _,footer in ipairs({self.inventory_footer,self.inventory_scroll_footer}) do
    footer:setStyleSheet("background:transparent;color:"..t.text..";font-size:"..(layout.list_font+2).."px;")
    if footer.setFontSize then footer:setFontSize(layout.list_font+2) end
  end
  for _,widget in ipairs({self.inventory_content,self.runes_content,self.skills_content,self.spells_content,self.tactical_content,self.list_measure}) do
    if widget.setFont then widget:setFont(self.list_font_family) end
    if widget.setFontSize then widget:setFontSize(layout.list_font) end
  end
  for _,title in ipairs({self.inventory_title,self.runes_title,self.skills_title}) do
    if title.setFont then title:setFont(self.list_font_family) end
    if title.setFontSize then title:setFontSize(layout.list_title_font) end
  end
  for _,button in pairs(self.right_list_tabs or {}) do if button.setFontSize then button:setFontSize(layout.list_font) end end
  self.list_measure:setStyleSheet("background:transparent;color:transparent;font-family:'"..self.list_font_family.."';font-size:"..layout.list_font.."px;")
  local glyphRun=string.rep("M",10)
  self.list_measure:echo(table.concat({glyphRun,glyphRun,glyphRun,glyphRun,glyphRun},"<br>"))
  local measured,measuredWidth
  if self.list_measure.getSizeHint then
    local ok,width,height=pcall(self.list_measure.getSizeHint,self.list_measure)
    if ok then measuredWidth=tonumber(width); measured=tonumber(height) end
  end
  local fallbackCharacterWidth=math.max(1,layout.list_font)
  self.list_character_width=measuredWidth and measuredWidth>0 and measuredWidth/#glyphRun or fallbackCharacterWidth
  local fallback=math.ceil(layout.list_font*1.3)*5
  layout.list_viewport_height=measured and measured>0 and math.ceil(measured) or fallback
  layout.list_row_height=layout.list_viewport_height/5
  self.list_row_height=layout.list_row_height
  -- QLabel otherwise vertically centers short lists in their tall scroll area.
  for _,content in ipairs({self.inventory_content,self.runes_content,self.skills_content,self.spells_content,self.tactical_content}) do content:setStyleSheet("background:#101713;color:"..t.text..";font-family:'"..self.list_font_family.."';font-size:"..layout.list_font.."px;qproperty-alignment: 'AlignTop | AlignLeft';") end
  self.right_title:setStyleSheet("background:transparent;color:"..t.accent..";font-size:"..layout.lower_body_font.."px;font-weight:700;padding:"..lp.."px;")
  -- Leave room for the name and room number even at the minimum height.
  local room_pad=math.min(lp,math.max(2,math.floor((layout.lower_room_visible_height-layout.lower_heading_font-layout.lower_body_font-12)/2)))
  self.room:setStyleSheet("background:#101a16;border:1px solid #385044;border-radius:7px;color:"..t.text..";padding:"..room_pad.."px "..lp.."px;font-size:"..layout.lower_body_font.."px;qproperty-alignment: 'AlignTop | AlignLeft';")
  self.bottom:setStyleSheet("background:#151713;border-top:1px solid "..t.border..";color:"..t.muted..";padding:9px "..p.."px;font-size:"..layout.small_font.."px;")
  self.compact:setStyleSheet("background:"..t.panel..";border-bottom:1px solid "..t.border..";color:"..t.text..";padding:10px "..p.."px;font-size:"..layout.body_font.."px;")
  for _,g in ipairs({self.hp,self.fatigue,self.psi,self.web}) do g.text:setStyleSheet("background:transparent;color:"..t.text..";font-size:"..layout.lower_small_font.."px;font-weight:700;"); if g.text.setFontSize then g.text:setFontSize(layout.lower_small_font) end end
  self.carry:hide()
  place(self.header,0,0,"100%",top)
  local windowWidth=tonumber(layout.window_width) or 1200; local clock_x=layout.mode=="compact" and math.floor(windowWidth*.5) or windowWidth-layout.right
  local toggle_x=0; local toggle_y=4; local version_gap=4
  local version_boundary=layout.mode=="compact" and clock_x-4 or (tonumber(layout.console_left or layout.left) or 0)-4
  if version_boundary<96 then version_boundary=math.min(clock_x-4,164) end
  local toggle_width=math.max(48,math.min(92,math.floor(windowWidth*.10),version_boundary-version_gap-40))
  local version_x=toggle_x+toggle_width+version_gap; local version_width=math.max(1,math.min(72,version_boundary-version_x))
  self.version_font=math.max(7,math.min((layout.color_toggle_font or 11)-1,math.floor(math.max(1,version_width-4)/4.5)))
  local attributeWidth=math.max(1,clock_x-(layout.console_left or layout.left)-6)
  if layout.compact_minimal_header then self.attribute_strip:hide() else place(self.attribute_strip,layout.console_left or layout.left,0,attributeWidth,top); self.attribute_strip:raise() end
  place(self.color_toggle,toggle_x,toggle_y,toggle_width,layout.color_toggle_height); self.options_anchor={x=toggle_x,y=toggle_y,width=toggle_width,height=layout.color_toggle_height}; self:setColorEnabled(self.color_enabled~=false); self.color_toggle:raise()
  local versionLabel=self:ensureVersionLabel(); versionLabel:setStyleSheet("background:transparent;color:"..t.muted..";font-weight:700;"); place(versionLabel,version_x,toggle_y,version_width,layout.color_toggle_height); self:renderVersion(); versionLabel:raise()
  if layout.compact_minimal_header then self.header:echo(""); self.clock_header:hide()
  elseif layout.mode=="compact" then place(self.clock_header,"50%",0,"50%",top); self.clock_header:raise()
  else place(self.clock_header,"100%-"..layout.right,0,layout.right,top); self.clock_header:raise() end
  if not layout.compact_minimal_header and self.last_state then paintHeader(self,self.last_state,layout) end
  self.bottom:hide()
  self:applyChatVisibility()
  if layout.mode=="wide" or layout.mode=="medium" then
    self.compact:hide()
    place(self.left_bg,0,top,layout.left,"100%-"..top)
    place(self.left,"100%-"..layout.right,top,layout.right,"100%-"..(top+side_bottom))
    local psi_visible=self.last_state and self.last_state.vitals.psi.visible or false
    local web_visible=self.last_state and self.last_state.vitals.web.visible or false
    local lower=Layout.lowerPanelGeometry(layout,psi_visible,web_visible,true)
    layout.lower_geometry=lower
    if lower.identity_height>0 then place(self.identity,0,top,layout.left,lower.identity_height) else self.identity:hide() end
    if lower.details_height>0 then
      place(self.details,layout.details_inset,lower.details_y,layout.left-2*layout.details_inset,lower.details_height)
    else self.details:hide() end
    if lower.equipment_height>0 then
      place(self.equipment,p,lower.equipment_y,layout.left-2*p,lower.equipment_height)
    else self.equipment:hide() end
    -- The legacy "right" container holds the lower left room and map.
    if lower.panel_height>0 then
      place(self.right,0,"100%-"..(side_bottom+lower.panel_height),layout.left,lower.panel_height)
    else self.right:hide() end
    local card_x="100%-"..(layout.right-p); local card_w=layout.right-p*2
    local rp=layout.list_padding or p; local list_x="100%-"..(layout.right-p-rp); local list_w=card_w-rp*2
    self.list_outer_width=list_w
    self.list_viewport_width,self.list_resolved_scrollbar_width=listViewportWidth(self.skills_output,self.list_outer_width,self.list_scrollbar_width)
    self.skills_content_width=math.max(self.list_viewport_width,29*self.list_character_width)
    self.runes_content_width=math.max(self.list_viewport_width,View.runesRequiredColumns(self.last_state and self.last_state.runes and self.last_state.runes.items)*self.list_character_width)
    local inventoryItems=View.inventorySectionItems(self.last_state and self.last_state.inventory and self.last_state.inventory.items,self.inventory_active)
    self.inventory_content_width=math.max(self.list_viewport_width,(self.inventory_active=="backpack" or self.inventory_active=="damaged" or self.inventory_active=="repair") and 0 or View.inventoryRequiredColumns(inventoryItems)*self.list_character_width)
    self.list_content_width=self.skills_content_width
    self.inventory_horizontal_overflow=self.inventory_content_width>self.list_viewport_width
    self.runes_horizontal_overflow=self.runes_content_width>self.list_viewport_width
    self.skills_horizontal_overflow=self.skills_content_width>self.list_viewport_width
    self.list_horizontal_overflow=self.skills_horizontal_overflow or self.runes_horizontal_overflow or self.inventory_horizontal_overflow
    self.skill_character_capacity=math.max(1,math.floor(self.skills_content_width/self.list_character_width))
    self.skill_level_width=self.skill_character_capacity>=8 and 3 or 2
    self.skill_use_width=self.skill_character_capacity>=8 and 4 or 3
    local fixedColumns=self.skill_level_width+self.skill_use_width
    self.skill_column_gaps=math.min(2,math.max(0,self.skill_character_capacity-fixedColumns-1))
    self.skill_name_width=math.min(20,math.max(1,self.skill_character_capacity-fixedColumns-self.skill_column_gaps))
    local inventory_rows=#inventoryItems
    local rune_rows=runeRows(self.last_state)
    local skill_rows=self.last_state and self.last_state.skills and #(self.last_state.skills.items or {}) or 0
    self.inventory_content:resize(self.inventory_content_width,math.max(layout.list_row_height*5,inventory_rows*layout.list_row_height))
    self.runes_content:resize(self.runes_content_width,math.max(layout.list_row_height*5,rune_rows*layout.list_row_height))
    self.skills_content:resize(self.skills_content_width,math.max(layout.list_row_height*5,skill_rows*layout.list_row_height))
    self:renderCombatDetails()
    local inventory_y=top+p; local rail_bottom=(layout.window_height or 800)-side_bottom-12
    local title_h=layout.list_row_height+4
    local footer_character_width=self.list_character_width*((layout.list_font+2)/math.max(1,layout.list_font)); local footer_capacity=math.max(4,math.floor(list_w/math.max(1,footer_character_width)))
    local footer_lines=View.inventoryFooterLines(self.last_state and self.last_state.vitals or {},t,footer_capacity); self.inventory_footer_rows=#footer_lines; self.inventory_footer_capacity=footer_capacity
    local footer_line_height=math.max(math.ceil(layout.list_row_height*(layout.list_font+2)/math.max(1,layout.list_font)),math.ceil((layout.list_font+2)*1.3)); local footer_h=footer_line_height*self.inventory_footer_rows+6
    local inventory_scroll_h=self.inventory_horizontal_overflow and layout.list_horizontal_scrollbar_height or 0
    local runes_scroll_h=self.runes_horizontal_overflow and layout.list_horizontal_scrollbar_height or 0
    local skills_scroll_h=self.skills_horizontal_overflow and layout.list_horizontal_scrollbar_height or 0
    local remaining=math.max(0,rail_bottom-inventory_y); local gap=8
    local minimum_inventory=rp*2+title_h+layout.list_row_height+inventory_scroll_h+footer_h+4
    local minimum_runes=rp*2+title_h+layout.list_row_height+runes_scroll_h+4
    local minimum_skills=rp*2+title_h+layout.list_row_height+skills_scroll_h+4
    local stackedFits=remaining>=minimum_inventory+gap+minimum_runes+gap+minimum_skills
    local combinedEnabled=self.combine_skills_runes~=false
    local shared_tab_h=math.max(22,layout.list_font+12)
    local minimum_shared=math.max(minimum_runes,minimum_skills)+shared_tab_h+3
    local combined_h=math.floor((remaining-gap)/2)
    local combinedFits=combined_h>=math.max(minimum_inventory,minimum_shared)
    local tabbed=combinedEnabled and not combinedFits or (not combinedEnabled and (layout.right_lists_mode=="tabbed" or not stackedFits))
    local listWidgets={
      inventory={self.inventory,self.inventory_title,self.inventory_output,self.inventory_content,self.inventory_footer},
      runes={self.runes,self.runes_title,self.runes_output,self.runes_content},
      skills={self.skills,self.skills_title,self.skills_output,self.skills_content},
    }
    local function hideList(key)
      for _,widget in ipairs(listWidgets[key] or {}) do widget:hide() end
    end
    if combinedEnabled and combinedFits then
      self.right_lists_presentation="combined"
      for _,button in pairs(self.right_list_tabs or {}) do button:hide() end
      -- Split the usable rail evenly, regardless of the selected list or
      -- content count. At most one rounding pixel remains at the bottom.
      -- Use the existing compact tabs if either equal card cannot fit a row.
      local inventory_h=combined_h
      local shared_h=combined_h; local shared_y=inventory_y+inventory_h+gap
      local inventory_view_h=inventory_h-rp*2-title_h-footer_h-4
      place(self.inventory,card_x,inventory_y,card_w,inventory_h); place(self.inventory_title,list_x,inventory_y+rp,list_w,title_h)
      place(self.inventory_output,list_x,inventory_y+rp+title_h,list_w,inventory_view_h)
      place(self.inventory_footer,list_x,inventory_y+inventory_h-rp-footer_h,list_w,footer_h)
      self.inventory_content:resize(self.inventory_content_width,math.max(inventory_view_h,inventory_rows*layout.list_row_height))
      self:renderInventoryFooter(self.last_state and self.last_state.vitals or {})
      local active=self.skills_runes_active
      for _,key in ipairs(sharedLists) do if key~=active then hideList(key) end end
      local tab_left=(layout.window_width or 800)-layout.right+p+rp
      listTabs(self,self.skills_runes_tabs,sharedLists,active,tab_left,shared_y+rp,list_w,shared_tab_h,3)
      local title_y=shared_y+rp+shared_tab_h+3
      if reportTab(active) then
        self:layoutReport(active,card_x,shared_y,card_w,shared_h,list_x,title_y,shared_y+shared_h-rp)
      else
        local viewport_h=shared_h-rp*2-shared_tab_h-3-title_h-4
        local widgets=listWidgets[active]
        place(widgets[1],card_x,shared_y,card_w,shared_h); place(widgets[2],list_x,title_y,list_w,title_h)
        place(widgets[3],list_x,title_y+title_h,list_w,viewport_h)
        widgets[4]:resize(active=="skills" and self.skills_content_width or self.runes_content_width,math.max(viewport_h,(active=="skills" and skill_rows or rune_rows)*layout.list_row_height))
        widgets[4]:show()
      end
    elseif not tabbed then
      self.right_lists_presentation="stacked"
      for _,button in pairs(self.right_list_tabs or {}) do button:hide() end
      local usable=remaining-gap*2; local equal=math.floor(usable/3); local inventory_h,runes_h,skills_h
      if equal>=math.max(minimum_inventory,minimum_runes,minimum_skills) then
        inventory_h=equal; runes_h=math.floor((usable-inventory_h)/2); skills_h=usable-inventory_h-runes_h
      else
        local extra=usable-minimum_inventory-minimum_runes-minimum_skills; local share=math.floor(extra/3)
        inventory_h=minimum_inventory+share; runes_h=minimum_runes+math.floor((extra-share)/2); skills_h=usable-inventory_h-runes_h
      end
      local runes_y=inventory_y+inventory_h+gap; local skills_y=runes_y+runes_h+gap
      local inventory_view_h=math.max(layout.list_row_height+inventory_scroll_h,inventory_h-rp*2-title_h-footer_h-4)
      local runes_view_h=math.max(layout.list_row_height+runes_scroll_h,runes_h-rp*2-title_h-4)
      local skills_view_h=math.max(layout.list_row_height+skills_scroll_h,skills_h-rp*2-title_h-4)
      place(self.inventory,card_x,inventory_y,card_w,inventory_h); place(self.inventory_title,list_x,inventory_y+rp,list_w,title_h); place(self.inventory_output,list_x,inventory_y+rp+title_h,list_w,inventory_view_h); place(self.inventory_footer,list_x,inventory_y+inventory_h-rp-footer_h,list_w,footer_h)
      -- Runes already draws its column headings inside the scroll area.
      -- Reuse the empty header above it without shrinking the Skills card.
      local middle=reportTab(self.skills_runes_active) and self.skills_runes_active or "runes"
      local tab_left=(layout.window_width or 800)-layout.right+p+rp
      listTabs(self,self.right_list_tabs,{"runes","spells","tactical"},middle,tab_left,runes_y+rp,list_w,title_h-2,3)
      if reportTab(middle) then
        hideList("runes")
        self:layoutReport(middle,card_x,runes_y,card_w,runes_h,list_x,runes_y+rp+title_h,runes_y+runes_h-rp)
      else
        place(self.runes,card_x,runes_y,card_w,runes_h); place(self.runes_title,list_x,runes_y+rp,list_w,title_h); place(self.runes_output,list_x,runes_y+rp+title_h,list_w,runes_view_h)
      end
      place(self.skills,card_x,skills_y,card_w,skills_h); place(self.skills_title,list_x,skills_y+rp,list_w,title_h); place(self.skills_output,list_x,skills_y+rp+title_h,list_w,skills_view_h)
      self.inventory_content:resize(self.inventory_content_width,math.max(inventory_view_h,inventory_rows*layout.list_row_height))
      self.runes_content:resize(self.runes_content_width,math.max(runes_view_h,rune_rows*layout.list_row_height))
      self.skills_content:resize(self.skills_content_width,math.max(skills_view_h,skill_rows*layout.list_row_height))
      self:renderInventoryFooter(self.last_state and self.last_state.vitals or {})
    elseif remaining>=math.max(72,title_h+layout.list_row_height+28) then
      self.right_lists_presentation="tabbed"
      local tab_h=math.max(22,layout.list_font+12); local tab_left=(layout.window_width or 800)-layout.right+p
      local active=self.right_list_active or "inventory"; if not self.right_list_tabs[active] then active="inventory"; self.right_list_active=active end
      listTabs(self,self.right_list_tabs,self.right_list_tab_order,active,tab_left,inventory_y,card_w,tab_h,3)
      for _,key in ipairs(self.right_list_tab_order) do if key~=active then hideList(key) end end
      local card_y=inventory_y+tab_h+4; local card_h=math.max(1,rail_bottom-card_y); local viewport_h
      if reportTab(active) then
        local row=layout.list_row_height+(active=="spells" and layout.list_horizontal_scrollbar_height or 0)
        local padding=math.min(rp,math.max(0,math.floor((card_h-row)/2)))
        self:layoutReport(active,card_x,card_y,card_w,card_h,list_x,card_y+padding,card_y+card_h-padding)
      elseif active=="inventory" then
        local minimum_viewport=layout.list_row_height+inventory_scroll_h
        local inventory_title_h=title_h; local inventory_padding_y=rp
        viewport_h=card_h-rp*2-inventory_title_h-footer_h-4
        if viewport_h<minimum_viewport then
          self.inventory_footer_scrolling=true
          -- Scrolling totals use a slightly larger font than item rows. Allow
          -- one complete totals line above the horizontal scrollbar as well.
          minimum_viewport=math.max(minimum_viewport,footer_line_height+math.ceil(6/math.max(1,self.inventory_footer_rows))+inventory_scroll_h)
          viewport_h=card_h-rp*2-inventory_title_h
          if viewport_h<minimum_viewport then inventory_title_h=0; viewport_h=card_h-rp*2 end
          if inventory_title_h==0 and viewport_h<minimum_viewport and card_h>=minimum_viewport then
            inventory_padding_y=math.max(0,math.floor((card_h-minimum_viewport)/2))
            viewport_h=card_h-inventory_padding_y*2
          end
          self.inventory_footer_capacity=math.max(4,math.floor(self.list_viewport_width/math.max(1,footer_character_width)))
          self.inventory_footer:hide()
        else
          place(self.inventory_footer,list_x,card_y+card_h-rp-footer_h,list_w,footer_h)
        end
        place(self.inventory,card_x,card_y,card_w,card_h)
        if inventory_title_h>0 then place(self.inventory_title,list_x,card_y+inventory_padding_y,list_w,inventory_title_h) else self.inventory_title:hide() end
        place(self.inventory_output,list_x,card_y+inventory_padding_y+inventory_title_h,list_w,math.max(1,viewport_h))
        self:renderInventoryFooter(self.last_state and self.last_state.vitals or {})
        self:resizeInventoryContent(inventory_rows,viewport_h); self.inventory_content:show()
      elseif active=="runes" then
        local padding,title; padding,title,viewport_h=fallbackListViewport(card_h,rp,title_h,layout.list_row_height,runes_scroll_h)
        place(self.runes,card_x,card_y,card_w,card_h)
        if title>0 then place(self.runes_title,list_x,card_y+padding,list_w,title) else self.runes_title:hide() end
        place(self.runes_output,list_x,card_y+padding+title,list_w,viewport_h)
        self.runes_content:resize(self.runes_content_width,math.max(viewport_h,rune_rows*layout.list_row_height)); self.runes_content:show()
      else
        local padding,title; padding,title,viewport_h=fallbackListViewport(card_h,rp,title_h,layout.list_row_height,skills_scroll_h)
        place(self.skills,card_x,card_y,card_w,card_h)
        if title>0 then place(self.skills_title,list_x,card_y+padding,list_w,title) else self.skills_title:hide() end
        place(self.skills_output,list_x,card_y+padding+title,list_w,viewport_h)
        self.skills_content:resize(self.skills_content_width,math.max(viewport_h,skill_rows*layout.list_row_height)); self.skills_content:show()
      end
    else
      for _,key in ipairs(self.right_list_tab_order) do hideList(key) end; for _,button in pairs(self.right_list_tabs or {}) do button:hide() end
    end
    if widgetVisible(self.inventory_output) then self.inventory_content:show() end
    if widgetVisible(self.runes_output) then self.runes_content:show() end
    if widgetVisible(self.skills_output) then self.skills_content:show() end
    local raised={self.equipment,self.inventory,self.details,self.runes,self.skills,self.inventory_title,self.inventory_output,self.inventory_content,self.inventory_footer,self.runes_title,self.runes_output,self.runes_content,self.skills_title,self.skills_output,self.skills_content}; for _,button in pairs(self.right_list_tabs or {}) do raised[#raised+1]=button end; View.raiseCards(raised)
    -- Native Geyser uses hidden/auto_hidden rather than a .visible field.
    -- Raise the selected card's tabs after its frame and content so the
    -- sibling labels remain clickable instead of ending up behind the card.
    if self.right_lists_presentation=="combined" then for _,button in pairs(self.skills_runes_tabs or {}) do button:raise() end end
  else
    self.left_bg:hide(); self.identity:hide(); self.details:hide(); self.left:hide(); self.equipment:hide(); self.mapper_frame:hide(); self.mapper:hide(); self.map_zoom_out:hide(); self.map_center:hide(); self.map_zoom_in:hide(); self.map_large:hide(); self.map_clear_all:hide(); self.roundtime_bar:hide(); self.right:hide(); self.attribute_strip:hide(); self:layoutCompactLists(layout,top)
    self.right_bg:hide(); self.room:hide(); hideMovementButtons(self)
    if self.map_change then self.map_change:hide() end
    if self.map_large_zoom_out then self.map_large_zoom_out:hide(); self.map_large_zoom_in:hide() end
  end
  if self.placed_report~="tactical" then self:hideTactical() end
  if self.placed_report~="spells" then self.spells:hide(); self.spells_output:hide(); self.spells_content:hide() end
  do
    local vitals=self.last_state and self.last_state.vitals or {}; local bars={self.hp,self.fatigue}
    if vitals.psi and vitals.psi.visible then bars[#bars+1]=self.psi else self.psi:hide() end
    if vitals.web and vitals.web.visible then bars[#bars+1]=self.web else self.web:hide() end
    if vitals.hp then
      self.hp:setValue(vitals.hp.current,math.max(vitals.hp.maximum,1),View.healthLabel(vitals,layout,#bars))
    end
    local inset=layout.vitals_strip_padding or 6; local gap=layout.vitals_strip_gap or 6
    local rows=layout.vitals_strip_rows or 1; local columns=math.ceil(#bars/rows)
    local width=math.max(1,tonumber(layout.console_width) or 1); local usable=math.max(columns,width-inset*2-gap*(columns-1)); local barWidth=usable/columns
    place(self.vitals_right,layout.console_left or 0,"100%-"..(layout.bottom or 0),layout.console_width or "100%",layout.vitals_strip_height)
    for index,g in ipairs(bars) do local row=math.floor((index-1)/columns); local column=(index-1)%columns; place(g,inset+column*(barWidth+gap),inset+row*(layout.lower_gauge_height+gap),barWidth,layout.lower_gauge_height) end
    self.carry:hide(); self.vitals_right:raise()
  end
  if layout.mode~="compact" then
    local lower=layout.lower_geometry
    if lower.panel_height>0 then place(self.right_bg,0,0,"100%","100%") else self.right_bg:hide() end
    self.right_title:hide()
    local inset=lp
    local compass_h,utility_h=lower.compass_height,lower.utility_height
    local utility_y,compass_y=lower.utility_y,lower.compass_y
    local mapper_h,mapper_y=lower.mapper_height,lower.mapper_y
    local content_top=lower.content_top
    local room_h=lower.room_height
    layout.lower_room_visible_height=room_h
    if room_h>0 then place(self.room,inset,content_top,"100%-"..(inset*2),room_h) else self.room:hide() end
    if layout.mapper_visible and mapper_h>0 then
      place(self.mapper_frame,inset,mapper_y,"100%-"..(inset*2),mapper_h)
      local toolbar=layout.lower_mapper_toolbar_height or 0; local button_h=math.max(16,toolbar-6)
      local frame_w=math.max(1,layout.left-inset*2)
      local large_w=self.settings.developer_build and (frame_w>=180 and 65 or 19) or 0
      local change_w=0
      if self.map_change then
        large_w=frame_w>=252 and 69 or 21
        change_w=frame_w>=252 and 79 or 28
      end
      local stockZoomW=self.map_large_zoom_out and (frame_w>=180 and 18 or 13) or 0
      local large_group_w=large_w+stockZoomW*2+change_w
      local clear_w=math.max(48,math.min(110,frame_w-large_group_w-48))
      self.map_settings_compact_caption=false
      if stockZoomW>0 or self.map_change then
        local available=frame_w-large_group_w-52
        self.map_settings_compact_caption=available<94
        clear_w=self.map_settings_compact_caption and 22 or math.min(110,available)
      end
      -- The narrowest MultiView panes can have eight icons in one toolbar.
      if frame_w-clear_w-large_group_w-10<30 and self.map_change and stockZoomW>0 then
        local icon=math.floor((frame_w-10)/8)
        change_w,large_w,stockZoomW,clear_w=icon,icon,icon,icon
        large_group_w=4*icon
      end
      local zoom_w=math.max(10,math.min(24,math.floor((frame_w-clear_w-large_group_w-10)/3)))
      place(self.map_zoom_out,4,3,zoom_w,button_h); place(self.map_center,4+zoom_w,3,zoom_w,button_h); place(self.map_zoom_in,4+zoom_w*2,3,zoom_w,button_h)
      place(self.map_clear_all,frame_w-clear_w-4,3,clear_w,button_h)
      if large_w>0 then
        local large_x=frame_w-clear_w-large_group_w-6
        if self.map_change then
          place(self.map_change,large_x,3,change_w-2,button_h)
          self.map_change:echo(View.withFont("<center><b>"..(change_w>30 and "CHANGE MAP" or "⇄").."</b></center>",10))
          self.map_change:raise()
          large_x=large_x+change_w
        end
        place(self.map_large,large_x,3,large_w,button_h)
        if stockZoomW>0 then
          place(self.map_large_zoom_out,large_x+large_w,3,stockZoomW,button_h)
          place(self.map_large_zoom_in,large_x+large_w+stockZoomW,3,stockZoomW,button_h)
          self.map_large_zoom_out:raise(); self.map_large_zoom_in:raise()
        end
        local large_text=large_w>24 and "LARGE MAP" or "↗"
        self.map_large:echo(View.withFont("<center><b>"..large_text.."</b></center>",math.min(10,layout.lower_utility_font or 10)))
        self.map_large:raise()
      else self.map_large:hide() end
      self.map_zoom_out:echo(View.withFont("<center><b>−</b></center>",layout.lower_utility_font)); self.map_center:echo(View.withFont("<center><b>◎</b></center>",layout.lower_utility_font)); self.map_zoom_in:echo(View.withFont("<center><b>+</b></center>",layout.lower_utility_font))
      self:setMapClearPending(self.map_clear_pending)
      place(self.mapper,4,toolbar,"100%-8","100%-"..toolbar); self.mapper:raise()
      -- Keep Mudlet's native area selector below the embedded drawing.
      local chart_h=math.floor(mapper_h-toolbar-61)
      if (self.settings.developer_build or self.settings.world_map) and chart_h>=56 and frame_w>=100 then
        self.world_size={width=math.floor(frame_w-8),height=chart_h,top=toolbar}
        if self.world_image and not self.world_image.hidden then self.world_image:raise(); self.world_caption:raise() end
      end
      self.map_zoom_out:raise(); self.map_center:raise(); self.map_zoom_in:raise(); self.map_clear_all:raise()
    else self.mapper_frame:hide(); self.mapper:hide(); self.map_zoom_out:hide(); self.map_center:hide(); self.map_zoom_in:hide(); self.map_large:hide(); self.map_clear_all:hide()
      if self.map_change then self.map_change:hide() end
      if self.map_large_zoom_out then self.map_large_zoom_out:hide(); self.map_large_zoom_in:hide() end
    end
    if compass_h>0 then
      place(self.compass_area,inset,compass_y,"100%-"..(inset*2),compass_h); self.compass_area:raise()
      local cell_width=33.333; for _,entry in ipairs(self.direction_buttons) do local d=entry.direction; place(entry.label,(d.col-1)*cell_width.."%",(d.row-1)*layout.lower_compass_cell,cell_width.."%",layout.lower_compass_cell) end
      place(self.compass_center,cell_width.."%",layout.lower_compass_cell,cell_width.."%",layout.lower_compass_cell)
      place(self.utility_area,inset,utility_y,"100%-"..(inset*2),utility_h); self.utility_area:raise()
      for i,entry in ipairs(self.utility_buttons) do local col=(i-1)%2; local row=math.floor((i-1)/2); place(entry.label,(col*50).."%",row*(layout.lower_utility_height+2),"49%",layout.lower_utility_height) end
      self:renderNavigation(self.last_state and self.last_state.room and self.last_state.room.exits)
    else hideMovementButtons(self) end
    if lower.roundtime_visible then
      place(self.roundtime_bar,inset,lower.roundtime_y,"100%-"..(inset*2),lower.roundtime_height)
      self.roundtime_bar.text:setStyleSheet("background:transparent;color:"..self.settings.theme.text..";font-size:"..layout.lower_roundtime_font.."px;font-weight:700;")
      self.roundtime_bar:raise()
    else self.roundtime_bar:hide() end
  end
  if was_inventory_footer_scrolling and not self.inventory_footer_scrolling then
    -- Clear the old extent only when leaving this mode; temporarily shrinking
    -- it on every refresh would clamp the native scroll position above the footer.
    self.inventory_scroll_footer:hide(); self.inventory_scroll_footer:move(0,0); self.inventory_scroll_footer:resize(1,1)
  end
  self:positionInventoryTabs()
  local inventoryItems=View.inventorySectionItems(self.last_state and self.last_state.inventory and self.last_state.inventory.items,self.inventory_active)
  self:resizeInventoryContent(math.max(1,#inventoryItems),widgetHeight(self.inventory_output))
  local listLayoutSignature=table.concat({tostring(layout.mode),tostring(layout.list_font),tostring(math.floor(tonumber(self.list_outer_width) or 0)),tostring(self.skill_name_width or 0)},":")
  if self.list_layout_signature~=listLayoutSignature then
    self.list_layout_signature=listLayoutSignature
    if self.last_state then self.inventory_signature=nil; self.runes_signature=nil; self.skills_signature=nil; self:renderInventory(self.last_state); self:renderRunes(self.last_state); self:renderSkills(self.last_state) end
  end
  if self.deferred_lists and self.last_state then
    for key,fn in pairs(self.deferred_lists) do
      if widgetVisible(self[key.."_output"]) then
        self.deferred_lists[key]=nil
        self[fn](self,self.last_state)
      end
    end
  end
  self:applyChatWrap(layout)
  if self.practice_visible then self:renderPracticePanel() end
  self:layoutColorMenu(layout)
  self:layoutColorSettings(layout)
  self:layoutChatSettings(layout)
  self:layoutKeybindingSettings(layout)
  self:layoutSkillSettings(layout)
  self:layoutCharacterInsights(layout)
  self:layoutAccountInfo(layout)
  self:layoutHelp(layout)
  self:layoutFeedback(layout)
  self:layoutSupport(layout)
  self:layoutRollerSettings(layout)
  self:layoutLatentPsionAlert(layout)
  self:layoutMapSettings(layout)
  self:layoutMapLibrary(layout)
  self:layoutRollerResultAlert(layout)
end
function View:layoutLatentPsionAlert(layout)
  local widgets={self.latent_alert_overlay,self.latent_alert_panel,self.latent_alert_bg,self.latent_alert_title,self.latent_alert_text,self.latent_alert_close}
  if not self.latent_alert_visible then for _,widget in ipairs(widgets) do widget:hide() end; return true end
  local width,height=math.max(1,layout.window_width or 1200),math.max(1,layout.window_height or 800)
  local margin=layout.mode=="compact" and 8 or 18; local pw=math.min(640,math.max(1,width-margin*2)); local ph=math.min(240,math.max(1,height-margin*2))
  local x,y=math.floor((width-pw)/2),math.floor((height-ph)/2); local font=math.max(11,math.min(17,(layout.body_font or 14)))
  place(self.latent_alert_overlay,0,0,"100%","100%"); place(self.latent_alert_panel,x,y,pw,ph); place(self.latent_alert_bg,0,0,"100%","100%")
  place(self.latent_alert_title,18,16,pw-36,36); place(self.latent_alert_text,18,58,pw-36,math.max(44,ph-122)); place(self.latent_alert_close,math.max(18,pw-198),ph-52,180,36)
  self.latent_alert_title:echo(View.withFont("<center><b>⚠ RARE RESULT: LATENT PSIONIC GIFT</b></center>",font+2))
  self.latent_alert_text:echo(View.withFont("<center>"..safeText(self.latent_alert_message).."</center>",font))
  self.latent_alert_close:echo(View.withFont("<center><b>I UNDERSTAND</b></center>",font))
  View.raiseCards(widgets); return true
end
function View:showLatentPsionAlert(message)
  self:hideSkillSettings()
  if self.color_settings_visible then self:hideColorSettings() end
  self.latent_alert_message=tostring(message or "Automatic rolling has stopped. Choose the profession yourself.")
  self.latent_alert_visible=true
  if self.layout then self:layoutLatentPsionAlert(self.layout) end
  return true
end
function View:hideLatentPsionAlert()
  self.latent_alert_visible=false
  if self.layout then self:layoutLatentPsionAlert(self.layout) end
  return true
end
-- Use a second page of the existing scrollable Options menu, including on
-- small screens. Every selection is saved before the button changes state.
local refreshLabels={skills="Skills",tac="Tactical",status="Combat status",inventory="Inventory",
  delay="Roundtime",info="Character",["info religion"]="Religion",
  ["info runespells"]="Prepared spells",["info languages"]="Language",time="Game Time",["info magick"]="Rune weaves"}
function View:createRefreshMenu()
  self.refresh_buttons={}
  local function control(key)
    local button=label("DGHUD.Header.Refresh."..tostring(key):gsub(" ","_"),self.options_scroll)
    self.refresh_buttons[key]=button
    button:hide()
    button:setClickCallback(function()
      if self.disposed or not self.root or not self.color_menu_visible or not self.refresh_page then return end
      if key=="back" then
        self.refresh_page=false
      elseif key~="hint" and self.options_action_callback then
        local ok,result=pcall(self.options_action_callback,"auto_refresh",key)
        self.refresh_save_error=not ok or type(result)~="table"
        if not self.refresh_save_error then
          local display=self.settings.display or {}
          display.refresh_profile=RefreshSettings.profile(result.refresh_profile)
          display.smart_refresh=result.smart_refresh==true
          display.auto_refresh_seconds=result.auto_refresh_seconds
          display.auto_refresh_sections=RefreshSettings.refreshSections(result.auto_refresh_sections)
          self.settings.display=display
        end
      end
      self:layoutColorMenu(self.layout)
      return not self.refresh_save_error
    end)
  end
  control("back"); control("hint"); control("smart"); control("profile")
  for _,seconds in ipairs(RefreshSettings.refreshIntervals) do control(seconds) end
  for _,command in ipairs(RefreshSettings.refreshCommands) do control(command) end
end

function View:layoutRefreshMenu(width,row,font)
  local t=self.settings.theme
  local display=self.settings.display or {}
  local seconds=RefreshSettings.refreshSeconds(display.auto_refresh_seconds)
  local sections=RefreshSettings.refreshSections(display.auto_refresh_sections)
  local function show(key,text,y,x,w,on)
    local button=self.refresh_buttons[key]
    local color=on==nil and t.accent or on and t.jade or t.muted
    button:setStyleSheet("background:"..(on and "#172c21" or "#101814")..";color:"..color..";border:1px solid "..(on and t.jade or t.border)..";border-radius:4px;")
    button:echo(View.withFont("<center><b>"..text.."</b></center>",font))
    place(button,x,y,w,row-2)
    if button.raise then button:raise() end
  end
  show("back","‹ OPTIONS &nbsp; / &nbsp; AUTO REFRESH",0,0,width)
  local count=#RefreshSettings.refreshIntervals
  for i,n in ipairs(RefreshSettings.refreshIntervals) do
    local left=math.floor((i-1)*width/count)
    show(n,n==0 and "OFF" or n.."s",row,left,math.floor(i*width/count)-left-2,n==seconds)
  end
  self.refresh_row_font=font
  self.refresh_row_width=width
  self.refresh_age_labels={}
  local any=false
  for i,command in ipairs(RefreshSettings.refreshCommands) do
    local on=sections[command]
    any=any or on
    show(command,refreshLabels[command].." &nbsp; "..(on and "ON" or "OFF"),(i+2)*row,0,width,on)
  end
  local smart=display.smart_refresh==true
  show("smart","Smart refresh &nbsp; "..(smart and "ON" or "OFF"),(#RefreshSettings.refreshCommands+3)*row,0,width,smart)
  local name=RefreshSettings.profile(display.refresh_profile)
  show("profile","Profile · "..name.."  ›",(#RefreshSettings.refreshCommands+4)*row,0,width,name~="Normal")
  if self.refresh_buttons.profile.setToolTip then
    self.refresh_buttons.profile:setToolTip("Cycle Normal, Practice, Hunting, Minimal and Adaptive. Adaptive follows combat, training, shopping, exploration and idle time. Your interval and switches still apply.")
  end
  if self.refresh_buttons.smart.setToolTip then
    self.refresh_buttons.smart:setToolTip("Reuse recent readings, watch skill and target changes, and skip unchanged backpack checks for up to two minutes. Full refresh always checks everything.")
  end
  self.refresh_hint_font=seconds>0 and any and math.min(font,11) or nil
  local hint=(seconds==0 or not any) and "Paused · Manual refresh still works" or "Login and manual refresh check all"
  show("hint",self.refresh_save_error and "Could not save. Try again." or hint,2*row,0,width)
end

-- Menu widths are layout pixels. Geyser's raw widget widths can be strings.
local function menuText(value,width,font)
  local text=tostring(value or ""):gsub("%c"," ")
  local limit=math.max(4,math.floor((width-12)/(font*.67)))
  local lines={}
  while #text>limit do
    local cut=text:sub(1,limit+1):match("^.*() ")
    if cut then
      lines[#lines+1]=safeText(text:sub(1,cut-1))
    else
      cut=limit
      while cut>0 and text:sub(cut+1,cut+1):match("[\128-\191]") do cut=cut-1 end
      if cut==0 then break end
      lines[#lines+1]=safeText(text:sub(1,cut))
    end
    text=text:sub(cut+1)
  end
  lines[#lines+1]=safeText(text)
  return table.concat(lines,"<br>"),#lines
end

local pinKinds={"skills","runes","spells"}
local pinHints={skills="skill",runes="info magick",spells="info runespells"}
local pinPageSize=8
local pinControls={"back","close","title","skills","runes","spells","hint","previous","count","next"}
function View:createPinMenu()
  self.pin_buttons={}
  local function control(key)
    local button=label("DGHUD.Header.Pins."..key,self.options_scroll)
    self.pin_buttons[key]=button
    button:hide()
  end
  for _,key in ipairs(pinControls) do control(key) end
  for i=1,pinPageSize do control(i) end
end

-- Only an explicit open, tab choice or save reads pins. Relayouts are passive.
function View:showPinMenu(kind,notice,failed,previous,display,focus)
  if self.disposed or not self.root or not self.color_menu_visible or not self.layout then return end
  local ok,data,err=pcall(self.options_action_callback,"list_pins",display or (previous and previous.target))
  local page={kind=kind,rows={},number=1}
  self.pin_page=page
  if not ok or type(data)~="table" then
    page.error=ok and err or "Could not load pins. Select a tab to retry."
  else
    page.character=data.character
    page.owner=type(data.owner)=="string" and data.owner~="" and data.owner or nil
    if previous and previous.owner==page.owner then
      page.number=previous.number
      page.notice,page.error=notice,failed
    end
    page.target=data.target
    page.sort=data.rules and data.rules[kind]
    page.format=data.format
    page.orderError=data.orderError
    if previous and previous.owner==page.owner and previous.kind==kind then
      page.expanded=previous.expanded
    end
    -- Preserve the supplied order within each group, without editing the snapshot.
    local groups={{},{},{}}
    for _,row in ipairs(data[kind] or {}) do
      local disabled=row.disabled or (kind=="skills" and row.name=="Dodging")
      local group=groups[page.sort and 1 or disabled and 3 or row.pinned and 1 or 2]
      group[#group+1]=row
    end
    for _,group in ipairs(groups) do
      for _,row in ipairs(group) do page.rows[#page.rows+1]=row end
    end
    if not page.owner then page.error=err or "Enter the world, then select a tab to load your character." end
  end
  for i,entry in ipairs(page.rows) do
    if focus and entry.key==focus then page.number=math.ceil(i/pinPageSize) end
  end
  page.pages=math.max(1,math.ceil(#page.rows/pinPageSize))
  page.number=math.min(page.number,page.pages)
  self:bindPinMenu()
  return self:layoutColorMenu(self.layout)
end

function View:bindPinMenu()
  local page=self.pin_page
  local number=page.number
  local function bind(key,callback)
    self.pin_buttons[key]:setClickCallback(function()
      if self.disposed or not self.root or not self.color_menu_visible or self.pin_page~=page
          or page.number~=number or page.saving then return end
      return callback()
    end)
  end
  bind("back",function() self.pin_page=nil; return self:layoutColorMenu(self.layout) end)
  bind("close",function() return self:setColorMenuVisible(false) end)
  for _,kind in ipairs(pinKinds) do bind(kind,function() return self:showPinMenu(kind) end) end
  for _,key in ipairs({"previous","next"}) do
    bind(key,function()
      local target=number+(key=="next" and 1 or -1)
      if target<1 or target>page.pages then return end
      page.number,page.notice=target,nil
      self:bindPinMenu()
      return self:layoutColorMenu(self.layout)
    end)
  end
  for i=1,pinPageSize do
    local row=page.rows[(number-1)*pinPageSize+i]
    bind(i,function()
      if not row or row.disabled or not page.owner then return end
      page.saving=true
      local ok,saved,err=pcall(self.options_action_callback,"toggle_pin",page.kind,{owner=page.owner,name=row.name})
      if self.pin_page~=page then return end
      if ok and saved==true then
        self:showPinMenu(page.kind,"Saved · "..row.name,nil,page,nil,row.key)
        return true
      end
      local message=ok and err or "Could not save. Try again."
      self:showPinMenu(page.kind,nil,message,page)
      return nil,message
    end)
  end
end

function View:layoutPinMenu(width,row,font,raised)
  local page,t=self.pin_page,self.settings.theme
  local y=0
  local function show(key,text,x,w,style,callback)
    local button=self.pin_buttons[key]
    if not button then
      button=label("DGHUD.Header.Pins."..key,self.options_scroll,nil,self.geyser)
      self.pin_buttons[key]=button
    end
    if callback then
      local number=page.number
      button:setClickCallback(function()
        if self.disposed or not self.root or not self.color_menu_visible or self.pin_page~=page
            or page.number~=number or page.saving or style=="disabled" then return end
        return callback()
      end)
    end
    local active=style=="active"
    local ink=style=="disabled" and t.muted or style=="error" and t.hp or active and t.jade or style=="title" and t.accent or t.text
    local html,lines=menuText(text,w,font)
    local height=math.max(row,lines*(font+4)+8)
    button:setStyleSheet("background:"..(active and "#193427" or "#101814")..";color:"..ink..
      ";border:1px solid "..(active and t.jade or t.border)..";border-radius:4px;")
    button:echo(View.withFont("<center>"..(active and "<b>"..html.."</b>" or html).."</center>",font))
    place(button,x,y,w,height-2)
    raised[#raised+1]=button
    return height
  end
  if page.sort and page.owner then
    return require("list_order_view").layout(self,page,show,function(v) y=v end,width,pinPageSize,pinHints)
  end
  local half=math.floor(width/2)
  y=y+math.max(show("back","‹ OPTIONS",0,half-1),show("close","CLOSE",half+1,half-1))
  local title="LIST ORDER & PINS"
  if page.character and page.character~="" then title=title.." · "..page.character end
  y=y+show("title",title,0,width,"title")
  local slot=math.floor(width/3)
  local h=0
  for i,kind in ipairs(pinKinds) do
    h=math.max(h,show(kind,kind:gsub("^%l",string.upper),(i-1)*slot,slot-2,kind==page.kind and "active"))
  end
  y=y+h
  local hint=page.error or page.notice or "Click to pin or unpin. Changes save immediately."
  if not page.error and #page.rows==0 then
    hint="No "..page.kind.." yet. Run "..pinHints[page.kind]..", then select this tab again."
  end
  y=y+show("hint",hint,0,width,page.error and "error" or nil)
  if page.pages>1 then
    y=y+math.max(show("previous","Prev",0,slot-2,page.number==1 and "disabled"),
      show("count",page.number.." / "..page.pages,slot,slot-2,"title"),
      show("next","Next",2*slot,slot-2,page.number==page.pages and "disabled"))
  end
  for i=1,pinPageSize do
    local item=page.rows[(page.number-1)*pinPageSize+i]
    if not item then break end
    local disabled=item.disabled or not page.owner
    local prefix=disabled and "Unavailable" or item.pinned and "Pinned" or "Pin"
    y=y+show(i,prefix.." · "..item.name,0,width,disabled and "disabled" or item.pinned and "active")
  end
  return y
end


-- Profile-wide, including while the game is at character selection.
require("account_view").attach(View,label,place,menuText,input)

local function refreshHistory(view,width,font,top)
  local items=view.refresh_history or {}
  local lines,count={},0
  local function line(text,color)
    local html,n=menuText(text,width-8,font)
    lines[#lines+1]="<span style='color:"..color.."'>"..html.."</span>"
    count=count+n
  end
  local t=view.settings.theme
  line(view.refresh_success and ("Last successful refresh · "..os.date("%b %d %H:%M:%S",view.refresh_success))
    or "Waiting for a successful refresh",t.text)
  for _,text in ipairs(view.refresh_stats and view.refresh_stats.summary or {}) do line(text,t.text) end
  line("Last 20 checks",t.accent)
  if #items==0 then line("No completed checks yet.",t.muted) end
  for _,e in ipairs(items) do
    local brief=os.date("%H:%M:%S",e.at).."  "..e.kind.."  "..e.result.."  "..(e.seconds==0 and "<1" or e.seconds).."s"
    line(brief,e.missing=="" and t.text or t.accent)
    if e.reason then line(e.reason,t.muted) end
    if e.retried~="" then line("Retried "..e.retried,t.muted) end
    if e.missing~="" then line("Missing "..e.missing..(e.retrying and " · retry queued" or ""),t.accent) end
  end
  local panel=view.refresh_buttons.history
  if not panel then
    panel=label("DGHUD.Header.Refresh.history",view.options_scroll,"background:"..t.panel..";",view.geyser)
    view.refresh_buttons.history=panel
  end
  local height=count*(font+6)+10
  panel:echo(View.withFont(table.concat(lines,"<br>"),font))
  place(panel,0,top,width,height)
  return top+height
end

function View:layoutColorMenu(layout)
  for _,button in pairs(self.refresh_buttons) do button:hide() end
  for _,button in pairs(self.pin_buttons) do button:hide() end
  if not self.color_menu_visible or self.refresh_page or self.pin_page or self.account_page then
    for _,group in ipairs(self.option_groups) do group.heading:hide() end
    for _,button in pairs(self.option_action_buttons) do button:hide() end
  end
  if not self.color_menu_visible then
    self.color_menu_scrim:hide(); self.color_menu:hide(); self.color_menu_bg:hide(); self.options_scroll:hide()
    return true
  end
  local width=tonumber(layout.window_width) or 1200
  local height=tonumber(layout.window_height) or 800
  local anchor=self.options_anchor or {}
  local y=(tonumber(anchor.y) or 0)+(tonumber(anchor.height) or 0)+4
  local menuWidth=math.min(self.pin_page and 610 or self.refresh_page and 316 or 304,math.max(1,width-8))
  local inner=math.max(12,menuWidth-28) -- reserve space for the vertical scrollbar
  local row=math.max(30,(layout.color_toggle_font or 11)+16)
  local font=math.min(13,layout.color_toggle_font or 11)
  local total=0
  local raised={self.color_menu_scrim,self.color_menu,self.color_menu_bg,self.options_scroll}
  if self.pin_page then
    total=self:layoutPinMenu(inner,row,font,raised)
  elseif self.refresh_page then
    total=refreshHistory(self,inner,math.min(font,11),row*(#RefreshSettings.refreshCommands+5))
  else
    self.option_inner=inner
    self:renderColorOptions()
    local function add(button,h)
      place(button,0,total,inner,h)
      raised[#raised+1]=button
      total=total+h
    end
    for _,group in ipairs(self.option_groups) do
      group.heading:echo(View.withFont("<b>&nbsp; "..esc(group.title:upper()).."</b>",font))
      add(group.heading,font+10)
      for _,key in ipairs(group) do
        local button=self.option_action_buttons[key]
        add(button,math.max(row,button.option_lines*(font+4)+8))
      end
    end
  end
  local menuHeight=math.min(math.max(1,height-y-4),total+8)
  place(self.color_menu_scrim,0,0,"100%","100%")
  place(self.color_menu,0,y,menuWidth,menuHeight)
  place(self.color_menu_bg,0,0,"100%","100%")
  place(self.options_scroll,4,4,math.max(1,menuWidth-8),math.max(1,menuHeight-8))
  self.options_scroll.content_height=total
  raised[#raised+1]=self.color_toggle
  View.raiseCards(raised)
  if self.refresh_page then self:layoutRefreshMenu(inner,row,font) end
  return true
end
local colorPalette={"#FFFFFF","#C0C0C0","#808080","#000000","#FF6860","#FFA34D","#FFD966","#79D98B","#56CFD2","#74A9FF","#B69CFF","#F29CCC"}
function View:createColorStyleEditor()
  local t=self.settings.theme
  self.color_style_widgets={}; self.color_style_entries=ColorStyles.entries(); self.color_style_by_id={}; self.color_style_rows={}
  self.color_style_groups={}; self.color_style_group_order={}; self.color_style_group_buttons={}; self.color_style_group="all"
  self.color_styles_config={}; self.color_style_saved={}; self.color_settings_page="groups"
  local function remember(widget) self.color_style_widgets[#self.color_style_widgets+1]=widget; widget:hide(); return widget end
  local function text(key,parent,copy,callback)
    local widget=remember(label("DGHUD.ColorStyles."..key,parent,"background:transparent;color:"..t.text..";",self.geyser))
    widget.option_text=copy; if callback then widget:setClickCallback(callback) end; return widget
  end
  local function scroll(key)
    return remember(self.geyser.ScrollBox:new({name="DGHUD.ColorStyles."..key,x=0,y=0,width=100,height=100},self.color_settings_panel))
  end
  self.color_settings_groups_tab=text("GroupsTab",self.color_settings_panel,"CATEGORIES",function() return self:showColorSettingsPage("groups") end)
  self.color_settings_styles_tab=text("StylesTab",self.color_settings_panel,"TEXT STYLES",function() return self:showColorSettingsPage("styles") end)
  self.color_settings_custom_tab=text("CustomTab",self.color_settings_panel,"CUSTOM WORDS/PHRASES",function() return self:showColorSettingsPage("custom") end)
  self.color_settings_status=text("CategoryStatus",self.color_settings_panel,"")
  self.color_style_catalog=scroll("Catalog"); self.color_style_content=scroll("Editor")
  self.color_style_catalog_help=text("CatalogHelp",self.color_style_catalog,"Choose game text to edit its colors and highlights.")
  local groups={}
  for _,entry in ipairs(self.color_style_entries) do
    self.color_style_by_id[entry.id]=entry; self.color_style_saved[entry.id]=viewCopy(ColorStyles.resolve({},entry.id))
    local group=entry.group or "Other"
    if not groups[group] then groups[group]={}; self.color_style_group_order[#self.color_style_group_order+1]=group end
    groups[group][#groups[group]+1]=entry
    self.color_style_rows[entry.id]=text("Entry."..entry.id,self.color_style_catalog,entry.label,function() return self:selectColorStyle(entry.id) end)
  end
  self.color_style_group_buttons.all=text("Group.All",self.color_style_catalog,"All",function() return self:selectColorStyleGroup("all") end)
  for index,group in ipairs(self.color_style_group_order) do
    self.color_style_groups[group]={entries=groups[group],heading=text("Heading."..index,self.color_style_catalog,group)}
    self.color_style_group_buttons[group]=text("Group."..index,self.color_style_catalog,group,function() return self:selectColorStyleGroup(group) end)
  end
  self.color_style_heading=text("Heading",self.color_style_content,"")
  self.color_style_help=text("Help",self.color_style_content,"Use a swatch or enter #RRGGBB, then press Enter to preview. Save applies this style.")
  self.color_style_status=text("Status",self.color_settings_panel,"")
  self.color_style_preview=text("Preview",self.color_style_content,"")
  self.color_style_fields={}
  for _,key in ipairs({"foreground","background"}) do
    local field={caption=text(key..".Caption",self.color_style_content,key=="foreground" and "Text color" or "Highlight color")}
    field.input=remember(input("DGHUD.ColorStyles."..key,self.color_style_content,self.geyser))
    -- Enter is consumed by the editor; color text is never sent to the game.
    field.input:setAction(function(value)
      if not self.color_style_draft then return nil end
      if value~=nil then field.input:print(tostring(value)) end
      return self:previewColorStyle()
    end)
    self.color_style_fields[key]=field
  end
  self.color_style_toggle_order={"background_enabled","bold","underline","enabled"}; self.color_style_toggles={}
  local toggles={background_enabled="Background highlight",bold="Bold",underline="Underline",enabled="Use this style"}
  for _,key in ipairs(self.color_style_toggle_order) do
    self.color_style_toggles[key]=text("Toggle."..key,self.color_style_content,toggles[key],function() return self:toggleColorStyle(key) end)
  end
  self.color_style_palette_targets={}
  for _,key in ipairs({"foreground","background"}) do
    self.color_style_palette_targets[key]=text("Palette."..key,self.color_style_content,key=="foreground" and "SWATCHES: TEXT" or "SWATCHES: HIGHLIGHT",function()
      if not self.color_style_draft then return nil end
      self.color_style_palette_target=key; self:renderColorStyle(); return true
    end)
  end
  self.color_style_swatches={}
  for index,color in ipairs(colorPalette) do
    local swatch=text("Swatch."..index,self.color_style_content,color,function() return self:chooseColorStyleSwatch(color) end)
    if swatch.setToolTip then swatch:setToolTip(color.." — apply to the selected text or highlight color") end
    self.color_style_swatches[index]=swatch
  end
  self.color_style_reset=text("Reset",self.color_settings_panel,"RESET",function() return self:resetColorStyle() end)
  self.color_style_reset:setToolTip("Reset only this style to its original colors. Save to apply.")
  self.color_style_cancel=text("Cancel",self.color_settings_panel,"CANCEL",function() return self:cancelColorStyle() end)
  self.color_style_save=text("Save",self.color_settings_panel,"SAVE",function() return self:saveColorStyle() end)
  self.custom_highlight_rules={}; self.custom_highlight_rows={}
  self.custom_highlight_list=scroll("CustomList"); self.custom_highlight_content=scroll("CustomEditor")
  self.custom_highlight_status=text("CustomStatus",self.color_settings_panel,"")
  self.custom_highlight_help=text("CustomHelp",self.custom_highlight_list,"Match literal words or phrases in game text. Up to "..MAX_CUSTOM_RULES.." saved rules.")
  self.custom_highlight_add=text("CustomAdd",self.custom_highlight_list,"+ ADD WORD / PHRASE",function() return self:addCustomHighlight() end)
  self.custom_highlight_count=text("CustomCount",self.custom_highlight_list,"")
  self.custom_highlight_phrase_caption=text("CustomPhraseCaption",self.custom_highlight_content,"Word or phrase (literal match, 1–120 bytes)")
  self.custom_highlight_phrase=remember(input("DGHUD.ColorStyles.CustomPhrase",self.custom_highlight_content,self.geyser))
  self.custom_highlight_phrase:setAction(function(value)
    if value~=nil then self.custom_highlight_phrase:print(tostring(value)) end
    return self:previewCustomHighlight()
  end)
  self.custom_highlight_preview=text("CustomPreview",self.custom_highlight_content,"")
  self.custom_highlight_editor_help=text("CustomEditorHelp",self.custom_highlight_content,"Enter #RRGGBB or choose a swatch. Preview only until saved.")
  self.custom_highlight_fields={}
  for _,key in ipairs({"foreground","background"}) do
    local field={caption=text("Custom."..key..".Caption",self.custom_highlight_content,key=="foreground" and "Text color" or "Highlight color")}
    field.input=remember(input("DGHUD.ColorStyles.Custom."..key,self.custom_highlight_content,self.geyser))
    field.input:setAction(function(value)
      if value~=nil then field.input:print(tostring(value)) end
      return self:previewCustomHighlight()
    end)
    self.custom_highlight_fields[key]=field
  end
  self.custom_highlight_toggle_order={"background_enabled","bold","underline","enabled"}; self.custom_highlight_toggles={}
  for _,key in ipairs(self.custom_highlight_toggle_order) do
    self.custom_highlight_toggles[key]=text("CustomToggle."..key,self.custom_highlight_content,toggles[key],function() return self:toggleCustomHighlight(key) end)
  end
  self.custom_highlight_palette_targets={}
  for _,key in ipairs({"foreground","background"}) do
    self.custom_highlight_palette_targets[key]=text("CustomPalette."..key,self.custom_highlight_content,key=="foreground" and "SWATCHES: TEXT" or "SWATCHES: HIGHLIGHT",function()
      if not self.custom_highlight_draft then return nil end
      self.custom_highlight_palette_target=key; self:renderCustomHighlight(); return true
    end)
  end
  self.custom_highlight_swatches={}
  for index,color in ipairs(colorPalette) do
    local swatch=text("CustomSwatch."..index,self.custom_highlight_content,color,function() return self:chooseCustomHighlightSwatch(color) end)
    self.custom_highlight_swatches[index]=swatch
  end
  self.custom_highlight_cancel=text("CustomCancel",self.color_settings_panel,"BACK",function() return self:showColorSettingsPage("custom") end)
  self.custom_highlight_delete=text("CustomDelete",self.color_settings_panel,"DELETE",function() return self:deleteCustomHighlight() end)
  self.custom_highlight_save=text("CustomSave",self.color_settings_panel,"SAVE",function() return self:saveCustomHighlight() end)
end
function View:colorSettingsWidgets()
  local widgets={self.color_settings_overlay,self.color_settings_panel,self.color_settings_bg,self.color_settings_title,self.color_settings_content,self.color_settings_close}
  for _,widget in ipairs(self.color_style_widgets or {}) do widgets[#widgets+1]=widget end
  for _,button in pairs(self.color_option_buttons) do widgets[#widgets+1]=button end
  return widgets
end
function View:layoutColorSettings(layout)
  local widgets=self:colorSettingsWidgets()
  if self.color_style_draft then self:readColorStyleDraft() end
  if self.custom_highlight_draft then self:readCustomHighlightDraft() end
  for _,widget in ipairs(widgets) do widget:hide() end
  if not self.color_settings_visible then return true end
  local width,height=math.max(1,layout.window_width or 1200),math.max(1,layout.window_height or 800)
  local margin=layout.mode=="compact" and 8 or 18
  local pw,ph=math.min(720,math.max(1,width-margin*2)),math.min(680,math.max(1,height-margin*2))
  local pad,gap=10,6; local inner=math.max(1,pw-pad*2); local body=math.max(1,inner-24)
  local font=math.max(10,math.min(14,(layout.body_font or 14)-2)); self.color_style_font=font
  place(self.color_settings_overlay,0,0,"100%","100%"); place(self.color_settings_panel,math.floor((width-pw)/2),math.floor((height-ph)/2),pw,ph)
  place(self.color_settings_bg,0,0,"100%","100%"); place(self.color_settings_title,pad,8,math.max(1,inner-76),28)
  self.color_settings_title:echo(View.withFont("<b>COLOR SETTINGS</b>",pw<360 and font or font+3))
  place(self.color_settings_close,pw-pad-70,8,70,28); self.color_settings_close:echo(View.withFont("<center><b>CLOSE</b></center>",font))
  local tabWidth=(inner-gap*2)/3
  for index,key in ipairs({"groups","styles","custom"}) do
    local tab=self["color_settings_"..key.."_tab"]; place(tab,pad+(index-1)*(tabWidth+gap),42,tabWidth,30)
    local original=tab.option_text; if key=="custom" and pw<520 then tab.option_text="CUSTOM" end
    self:renderColorStyleButton(tab,self.color_settings_page==key or (key=="styles" and self.color_settings_page=="editor") or (key=="custom" and self.color_settings_page=="custom_editor"))
    tab.option_text=original
  end
  local top=self.color_settings_page=="styles" and 80 or 128
  local footer=(self.color_settings_page=="editor" or self.color_settings_page=="custom_editor") and 48 or 10; local contentHeight=math.max(1,ph-top-footer)
  if self.color_settings_page=="groups" then
    place(self.color_settings_content,pad,top,inner,contentHeight)
    place(self.color_settings_status,pad,78,inner,44)
    self.color_settings_status:echo(View.withFont("<span style='color:"..(self.color_settings_error and self.settings.theme.hp or self.settings.theme.muted).."'>"..safeText(self.color_settings_error or "Switch whole categories on or off. Choose Text styles to change individual game-text colors.").."</span>",font))
    local columns=body>=400 and 2 or 1; local cw=(body-gap*(columns-1))/columns; local row=math.max(34,font+20)
    for index,key in ipairs(self.color_option_order) do place(self.color_option_buttons[key],((index-1)%columns)*(cw+gap),math.floor((index-1)/columns)*row,cw,row-4) end
    self.color_settings_content.content_height=math.ceil(#self.color_option_order/columns)*row; self:renderColorOptions()
  elseif self.color_settings_page=="styles" then
    place(self.color_style_catalog,pad,top,inner,contentHeight); self:layoutColorStyleCatalog(body)
  elseif self.color_settings_page=="custom" then
    place(self.custom_highlight_status,pad,78,inner,44); self:renderCustomHighlightStatus()
    place(self.custom_highlight_list,pad,top,inner,contentHeight); self:layoutCustomHighlightList(body)
  elseif self.color_settings_page=="custom_editor" and self.custom_highlight_draft then
    place(self.custom_highlight_status,pad,78,inner,44); self:renderCustomHighlightStatus()
    place(self.custom_highlight_content,pad,top,inner,contentHeight); self:layoutCustomHighlightEditor(body)
    local bw=(inner-gap*2)/3
    for index,key in ipairs({"cancel","delete","save"}) do
      local button=self["custom_highlight_"..key]
      if key~="delete" or self.custom_highlight_selected then
        place(button,pad+(index-1)*(bw+gap),ph-40,bw,30); self:renderColorStyleButton(button,key=="save")
      end
    end
    self:renderCustomHighlight()
  elseif self.color_style_draft then
    place(self.color_style_status,pad,78,inner,44)
    place(self.color_style_content,pad,top,inner,contentHeight); self:layoutColorStyleEditor(body)
    local bw=(inner-gap*2)/3
    for index,key in ipairs({"reset","cancel","save"}) do
      local button=self["color_style_"..key]; place(button,pad+(index-1)*(bw+gap),ph-40,bw,30); self:renderColorStyleButton(button,key=="save")
    end
    self:renderColorStyle()
  end
  View.raiseCards(widgets); return true
end
function View:renderColorStyleButton(button,active)
  local t=self.settings.theme
  button:setStyleSheet("background:"..(active and "#193024" or "#111512")..";border:1px solid "..(active and t.jade or t.border)..";border-radius:4px;color:"..(active and t.jade or t.text)..";")
  button:echo(View.withFont("<center>"..safeText(button.option_text).."</center>",self.color_style_font or 11),"nocolor")
end
function View:layoutColorStyleCatalog(width)
  local font=self.color_style_font or 11; local gap=6; local columns=width>=480 and 3 or 2; local cw=(width-gap*(columns-1))/columns
  place(self.color_style_catalog_help,0,0,width,40); self.color_style_catalog_help:echo(View.withFont(self.color_style_catalog_help.option_text,font))
  local order={"all"}; for _,group in ipairs(self.color_style_group_order) do order[#order+1]=group end
  for index,key in ipairs(order) do local button=self.color_style_group_buttons[key]; place(button,((index-1)%columns)*(cw+gap),46+math.floor((index-1)/columns)*36,cw,30); self:renderColorStyleButton(button,key==self.color_style_group) end
  local y=46+math.ceil(#order/columns)*36+8
  for _,group in ipairs(self.color_style_group_order) do
    if self.color_style_group=="all" or self.color_style_group==group then
      local section=self.color_style_groups[group]; place(section.heading,0,y,width,24); section.heading:echo(View.withFont("<b>"..safeText(group).."</b>",font)); y=y+28
      for _,entry in ipairs(section.entries) do
        local row=self.color_style_rows[entry.id]; place(row,0,y,width,32); y=y+36
        local style=self.color_style_saved[entry.id] or entry.default
        -- Only canonical colors enter rich text and CSS; catalog labels are escaped.
        local color=ColorStyles.normalizeColor(style.foreground) or "#FFFFFF"
        row:setStyleSheet("background:#111814;border:1px solid "..self.settings.theme.border..";border-radius:4px;color:"..self.settings.theme.text..";")
        row:echo(View.withFont("<span style='color:"..color.."'>■</span> &nbsp; "..safeText(entry.label)..(style.enabled==false and " (off)" or "").." &nbsp; ›",font))
      end
    end
  end
  self.color_style_catalog.content_height=y
end
function View:layoutColorStyleEditor(width)
  local font=self.color_style_font or 11; local gap=6; local y=0
  local function row(widget,height) place(widget,0,y,width,height); y=y+height+gap end
  row(self.color_style_heading,30); row(self.color_style_preview,52); row(self.color_style_help,56)
  row(self.color_style_fields.foreground.caption,20); row(self.color_style_fields.foreground.input,30)
  row(self.color_style_toggles.background_enabled,30)
  if self.color_style_draft.background_enabled then row(self.color_style_fields.background.caption,20); row(self.color_style_fields.background.input,30) end
  local targetWidth=(width-gap)/2
  for index,key in ipairs({"foreground","background"}) do place(self.color_style_palette_targets[key],(index-1)*(targetWidth+gap),y,targetWidth,36) end
  y=y+42
  local columns=width>=400 and 12 or 6; local sw=(width-gap*(columns-1))/columns
  for index,swatch in ipairs(self.color_style_swatches) do place(swatch,((index-1)%columns)*(sw+gap),y+math.floor((index-1)/columns)*32,sw,26) end
  y=y+math.ceil(#self.color_style_swatches/columns)*32+gap
  for _,key in ipairs({"bold","underline","enabled"}) do row(self.color_style_toggles[key],30) end
  self.color_style_content.content_height=y
  for _,field in pairs(self.color_style_fields) do field.input:setStyleSheet("background:#080b0a;border:1px solid "..self.settings.theme.border..";color:"..self.settings.theme.text..";font-size:"..font.."px;") end
end
local function customPhrase(value)
  if type(value)~="string" then return nil end
  local phrase=value:match("^%s*(.-)%s*$")
  if #phrase<1 or #phrase>120 or phrase:find("%c") then return nil end
  return phrase
end
local function customRule(value)
  if type(value)~="table" or getmetatable(value)~=nil then return nil end
  local phrase=customPhrase(rawget(value,"phrase"))
  local foreground=ColorStyles.normalizeColor(rawget(value,"foreground"))
  local rawBackground=rawget(value,"background")
  local background
  if rawBackground==false then background=false else background=ColorStyles.normalizeColor(rawBackground) end
  if not phrase or not foreground or not background and background~=false then return nil end
  return {phrase=phrase,foreground=foreground,background=background,bold=rawget(value,"bold")==true,underline=rawget(value,"underline")==true,enabled=rawget(value,"enabled")~=false}
end
function View:syncCustomHighlightRows()
  local t=self.settings.theme
  for index=1,#self.custom_highlight_rules do
    if not self.custom_highlight_rows[index] then
      local row=label("DGHUD.ColorStyles.CustomEntry."..index,self.custom_highlight_list,"background:#111814;border:1px solid "..t.border..";color:"..t.text..";",self.geyser)
      row:setClickCallback(function() return self:selectCustomHighlightAt(index) end)
      row:hide(); self.custom_highlight_rows[index]=row; self.color_style_widgets[#self.color_style_widgets+1]=row
    end
  end
  for index=#self.custom_highlight_rules+1,#self.custom_highlight_rows do self.custom_highlight_rows[index]:hide() end
end
function View:renderCustomHighlightStatus(message,isError)
  local t=self.settings.theme; local copy=message or self.custom_highlight_error or self.custom_highlight_message or "Choose a saved phrase or add a new one. Matches are literal, not patterns."
  local errorState=isError~=nil and isError or self.custom_highlight_error~=nil
  self.custom_highlight_status:echo(View.withFont("<span style='color:"..(errorState and t.hp or t.muted).."'>"..safeText(copy).."</span>",self.color_style_font or 11))
  if self.custom_highlight_status.setToolTip then self.custom_highlight_status:setToolTip(copy) end
end
function View:layoutCustomHighlightList(width)
  local font=self.color_style_font or 11
  place(self.custom_highlight_help,0,0,width,40); self.custom_highlight_help:echo(View.withFont(safeText(self.custom_highlight_help.option_text),font))
  place(self.custom_highlight_add,0,44,width,32); self:renderColorStyleButton(self.custom_highlight_add,true)
  place(self.custom_highlight_count,0,84,width,24)
  self.custom_highlight_count:echo(View.withFont(#self.custom_highlight_rules.." / "..MAX_CUSTOM_RULES.." saved",font))
  local y=112
  for index,rule in ipairs(self.custom_highlight_rules) do
    local row=self.custom_highlight_rows[index]; place(row,0,y,width,34); y=y+38
    local color=ColorStyles.normalizeColor(rule.foreground) or "#FFFFFF"
    row:setStyleSheet("background:#111814;border:1px solid "..self.settings.theme.border..";border-radius:4px;color:"..self.settings.theme.text..";")
    row:echo(View.withFont("<span style='color:"..color.."'>■</span> &nbsp; "..safeText(rule.phrase)..(rule.enabled==false and " (off)" or "").." &nbsp; ›",font))
    if row.setToolTip then row:setToolTip(safeText(rule.phrase)) end
  end
  self.custom_highlight_list.content_height=y
end
function View:layoutCustomHighlightEditor(width)
  local font=self.color_style_font or 11; local gap=6; local y=0
  local function row(widget,height) place(widget,0,y,width,height); y=y+height+gap end
  row(self.custom_highlight_phrase_caption,24); row(self.custom_highlight_phrase,30)
  row(self.custom_highlight_preview,52); row(self.custom_highlight_editor_help,42)
  row(self.custom_highlight_fields.foreground.caption,20); row(self.custom_highlight_fields.foreground.input,30)
  row(self.custom_highlight_toggles.background_enabled,30)
  if self.custom_highlight_draft.background_enabled then row(self.custom_highlight_fields.background.caption,20); row(self.custom_highlight_fields.background.input,30) end
  local targetWidth=(width-gap)/2
  for index,key in ipairs({"foreground","background"}) do place(self.custom_highlight_palette_targets[key],(index-1)*(targetWidth+gap),y,targetWidth,36) end
  y=y+42
  local columns=width>=400 and 12 or 6; local sw=(width-gap*(columns-1))/columns
  for index,swatch in ipairs(self.custom_highlight_swatches) do place(swatch,((index-1)%columns)*(sw+gap),y+math.floor((index-1)/columns)*32,sw,26) end
  y=y+math.ceil(#self.custom_highlight_swatches/columns)*32+gap
  for _,key in ipairs({"bold","underline","enabled"}) do row(self.custom_highlight_toggles[key],30) end
  self.custom_highlight_content.content_height=y
  for _,field in pairs(self.custom_highlight_fields) do field.input:setStyleSheet("background:#080b0a;border:1px solid "..self.settings.theme.border..";color:"..self.settings.theme.text..";font-size:"..font.."px;") end
  self.custom_highlight_phrase:setStyleSheet("background:#080b0a;border:1px solid "..self.settings.theme.border..";color:"..self.settings.theme.text..";font-size:"..font.."px;")
end
function View:setCustomHighlightCallbacks(saveCallback,deleteCallback)
  self.custom_highlight_save_callback=type(saveCallback)=="function" and saveCallback or nil
  self.custom_highlight_delete_callback=type(deleteCallback)=="function" and deleteCallback or nil
  return true
end
function View:readCustomHighlightDraft()
  local draft=self.custom_highlight_draft; if not draft then return nil end
  draft.phrase=self.custom_highlight_phrase:getText()
  draft.foreground=self.custom_highlight_fields.foreground.input:getText()
  draft.background_text=self.custom_highlight_fields.background.input:getText()
  draft.background=draft.background_enabled and draft.background_text or false
  return draft
end
function View:customHighlightValues()
  local draft=self:readCustomHighlightDraft(); if not draft then return nil,"Choose or add a phrase first." end
  local phrase=customPhrase(draft.phrase)
  if not phrase then return nil,"Enter a literal phrase of 1–120 bytes without line breaks." end
  for _,rule in ipairs(self.custom_highlight_rules) do
    if ColorPreferences.foldCase(rule.phrase)==ColorPreferences.foldCase(phrase) and rule.phrase~=self.custom_highlight_selected then return nil,"That phrase is already saved." end
  end
  if not self.custom_highlight_selected and #self.custom_highlight_rules>=MAX_CUSTOM_RULES then return nil,"The "..MAX_CUSTOM_RULES.."-rule limit has been reached." end
  local foreground=ColorStyles.normalizeColor(tostring(draft.foreground):match("^%s*(.-)%s*$"))
  if not foreground then return nil,"Text color: enter # and six color digits, such as #79D98B." end
  local background=false
  if draft.background_enabled then
    background=ColorStyles.normalizeColor(tostring(draft.background_text):match("^%s*(.-)%s*$"))
    if not background then return nil,"Highlight color: enter # and six color digits, such as #333333." end
  end
  return {phrase=phrase,foreground=foreground,background=background,bold=draft.bold==true,underline=draft.underline==true,enabled=draft.enabled==true}
end
function View:renderCustomHighlight()
  local draft=self.custom_highlight_draft; if not draft then return true end
  local t=self.settings.theme; local font=self.color_style_font or 11
  self.custom_highlight_delete.option_text=self.custom_highlight_delete_pending and "CONFIRM DELETE" or "DELETE"
  if self.custom_highlight_delete.visible then self:renderColorStyleButton(self.custom_highlight_delete,false) end
  local rule,validationError=self:customHighlightValues()
  if rule then self.custom_highlight_preview_style=viewCopy(rule) end
  local preview=self.custom_highlight_preview_style or {foreground="#FFFFFF",background=false,bold=false,underline=false,enabled=true}
  local background=preview.enabled and preview.background or false
  local color=preview.enabled and preview.foreground or t.text
  self.custom_highlight_preview:setStyleSheet("background:"..(background or "#080B0A")..";color:"..color..";border:1px solid "..t.border..";font-weight:"..(preview.enabled and preview.bold and "bold" or "normal")..";text-decoration:"..(preview.enabled and preview.underline and "underline" or "none")..";")
  local sample=safeText(customPhrase(draft.phrase) or "Your phrase preview")
  if preview.enabled and preview.bold then sample="<b>"..sample.."</b>" end
  if preview.enabled and preview.underline then sample="<u>"..sample.."</u>" end
  self.custom_highlight_preview:echo(View.withFont("<center><span style='color:"..color.."'>"..sample.."</span></center>",font+2),"nocolor")
  self.custom_highlight_phrase_caption:echo(View.withFont(safeText(self.custom_highlight_phrase_caption.option_text),font))
  self.custom_highlight_editor_help:echo(View.withFont(safeText(self.custom_highlight_editor_help.option_text),font))
  for _,field in pairs(self.custom_highlight_fields) do field.caption:echo(View.withFont(field.caption.option_text.." (#RRGGBB)",font)) end
  for _,key in ipairs(self.custom_highlight_toggle_order) do
    local button=self.custom_highlight_toggles[key]; local enabled=draft[key]==true
    self:renderColorStyleButton(button,enabled); button:echo(View.withFont("<center>"..safeText(button.option_text)..": <b>"..(enabled and "ON" or "OFF").."</b></center>",font))
  end
  for key,button in pairs(self.custom_highlight_palette_targets) do self:renderColorStyleButton(button,key==self.custom_highlight_palette_target) end
  for index,swatch in ipairs(self.custom_highlight_swatches) do swatch:setStyleSheet("background:"..colorPalette[index]..";border:2px solid "..t.border..";border-radius:3px;"); swatch:echo("") end
  local message=self.custom_highlight_error or validationError or self.custom_highlight_message or "Preview only. Save applies this phrase."
  if not self.custom_highlight_error and not validationError and self.color_options.enabled==false then message=message.." All highlights are currently off." end
  self:renderCustomHighlightStatus(message,self.custom_highlight_error~=nil or validationError~=nil)
  return rule~=nil,validationError
end
function View:previewCustomHighlight()
  if not self.custom_highlight_draft then return nil,"Choose or add a phrase first." end
  self.custom_highlight_error=nil; self.custom_highlight_message=nil; self.custom_highlight_delete_pending=false
  return self:renderCustomHighlight()
end
function View:toggleCustomHighlight(key)
  local draft=self:readCustomHighlightDraft(); if not draft or not self.custom_highlight_toggles[key] then return nil,"Choose or add a phrase first." end
  draft[key]=not draft[key]; self.custom_highlight_error=nil; self.custom_highlight_message=nil; self.custom_highlight_delete_pending=false
  if self.layout then self:layoutColorSettings(self.layout) else self:renderCustomHighlight() end
  return true
end
function View:chooseCustomHighlightSwatch(color)
  local draft=self:readCustomHighlightDraft(); color=ColorStyles.normalizeColor(color)
  if not draft or not color then return nil,"Choose a valid color." end
  local target=self.custom_highlight_palette_target or "foreground"
  self.custom_highlight_fields[target].input:print(color)
  if target=="background" then draft.background_enabled=true end
  self.custom_highlight_error=nil; self.custom_highlight_message=nil; self.custom_highlight_delete_pending=false
  if self.layout then self:layoutColorSettings(self.layout) else self:renderCustomHighlight() end
  return true
end
function View:addCustomHighlight()
  if #self.custom_highlight_rules>=MAX_CUSTOM_RULES then
    self.custom_highlight_error="The "..MAX_CUSTOM_RULES.."-rule limit has been reached."; self:renderCustomHighlightStatus(); return nil,self.custom_highlight_error
  end
  self.custom_highlight_selected=nil; self.custom_highlight_draft={phrase="",foreground="#FFFFFF",background=false,background_enabled=false,background_text="#333333",bold=false,underline=false,enabled=true}
  self.custom_highlight_phrase:print(""); self.custom_highlight_fields.foreground.input:print("#FFFFFF"); self.custom_highlight_fields.background.input:print("#333333")
  self.custom_highlight_preview_style=viewCopy(self.custom_highlight_draft)
  self.custom_highlight_palette_target="foreground"; self.custom_highlight_error=nil; self.custom_highlight_message=nil; self.custom_highlight_delete_pending=false; self.color_settings_page="custom_editor"
  if self.layout then self:layoutColorSettings(self.layout) end
  return true
end
function View:selectCustomHighlightAt(index)
  local rule=self.custom_highlight_rules[index]
  if not rule then return nil,"Unknown phrase." end
  return self:selectCustomHighlight(rule.phrase)
end
function View:selectCustomHighlight(phrase)
  local selected
  for _,rule in ipairs(self.custom_highlight_rules) do if rule.phrase==phrase then selected=rule; break end end
  if not selected then return nil,"Unknown phrase." end
  self.custom_highlight_selected=selected.phrase; self.custom_highlight_draft=viewCopy(selected)
  self.custom_highlight_draft.background_enabled=selected.background~=false
  self.custom_highlight_draft.background_text=selected.background or "#333333"
  self.custom_highlight_phrase:print(selected.phrase); self.custom_highlight_fields.foreground.input:print(selected.foreground); self.custom_highlight_fields.background.input:print(self.custom_highlight_draft.background_text)
  self.custom_highlight_preview_style=viewCopy(selected); self.custom_highlight_palette_target="foreground"
  self.custom_highlight_error=nil; self.custom_highlight_message=nil; self.custom_highlight_delete_pending=false; self.color_settings_page="custom_editor"
  if self.layout then self:layoutColorSettings(self.layout) end
  return true
end
function View:saveCustomHighlight()
  if self.custom_highlight_saving then return nil,"A save is already in progress." end
  local rule,err=self:customHighlightValues()
  if not rule then self.custom_highlight_error=err; self:renderCustomHighlight(); return nil,err end
  if not self.custom_highlight_save_callback then
    self.custom_highlight_error="Saving custom phrases is unavailable. No changes were applied."; self:renderCustomHighlight(); return nil,self.custom_highlight_error
  end
  local oldPhrase=self.custom_highlight_selected
  self.custom_highlight_saving=true; self.custom_highlight_pending_config=nil
  local ok,result,why=pcall(self.custom_highlight_save_callback,oldPhrase,viewCopy(rule))
  self.custom_highlight_saving=false
  local pending=self.custom_highlight_pending_config; self.custom_highlight_pending_config=nil
  if not ok or result~=true then
    self.custom_highlight_error="Could not save. "..tostring((ok and why) or (not ok and result) or "Your changes have not been applied.")
    self:renderCustomHighlight(); return nil,self.custom_highlight_error
  end
  if pending then self:setColorStyles(pending) else
    local rules=viewCopy(self.custom_highlight_rules); local replaced=false
    for index,saved in ipairs(rules) do if saved.phrase==oldPhrase then rules[index]=viewCopy(rule); replaced=true; break end end
    if not replaced then rules[#rules+1]=viewCopy(rule) end
    self.color_styles_config.custom_rules=viewCopy(rules); self.custom_highlight_rules=rules; self:syncCustomHighlightRows()
  end
  self.custom_highlight_selected=rule.phrase; self.custom_highlight_draft=viewCopy(rule)
  self.custom_highlight_draft.background_enabled=rule.background~=false; self.custom_highlight_draft.background_text=rule.background or "#333333"
  self.custom_highlight_phrase:print(rule.phrase); self.custom_highlight_fields.foreground.input:print(rule.foreground); self.custom_highlight_fields.background.input:print(self.custom_highlight_draft.background_text)
  self.custom_highlight_preview_style=viewCopy(rule); self.custom_highlight_error=nil; self.custom_highlight_message="Saved. This phrase will be highlighted in new game text."; self.custom_highlight_delete_pending=false
  if self.layout then self:layoutColorSettings(self.layout) else self:renderCustomHighlight() end
  return true
end
function View:deleteCustomHighlight()
  if self.custom_highlight_saving then return nil,"A save is already in progress." end
  local phrase=self.custom_highlight_selected
  if not phrase then return nil,"Choose a saved phrase first." end
  if not self.custom_highlight_delete_pending then
    self.custom_highlight_delete_pending=true; self.custom_highlight_error=nil; self.custom_highlight_message="Click CONFIRM DELETE again to remove this saved phrase."
    self.custom_highlight_delete.option_text="CONFIRM DELETE"
    if self.layout then self:layoutColorSettings(self.layout) else self:renderCustomHighlight() end
    return true
  end
  if not self.custom_highlight_delete_callback then
    self.custom_highlight_error="Deleting custom phrases is unavailable. No changes were applied."; self:renderCustomHighlight(); return nil,self.custom_highlight_error
  end
  self.custom_highlight_saving=true; self.custom_highlight_pending_config=nil
  local ok,result,why=pcall(self.custom_highlight_delete_callback,phrase)
  self.custom_highlight_saving=false
  local pending=self.custom_highlight_pending_config; self.custom_highlight_pending_config=nil
  if not ok or result~=true then
    self.custom_highlight_error="Could not delete. "..tostring((ok and why) or (not ok and result) or "Your phrase is still saved.")
    self:renderCustomHighlight(); return nil,self.custom_highlight_error
  end
  if pending then self:setColorStyles(pending) else
    local rules={}; for _,rule in ipairs(self.custom_highlight_rules) do if rule.phrase~=phrase then rules[#rules+1]=viewCopy(rule) end end
    self.color_styles_config.custom_rules=viewCopy(rules); self.custom_highlight_rules=rules; self:syncCustomHighlightRows()
  end
  self.custom_highlight_draft=nil; self.custom_highlight_selected=nil; self.custom_highlight_error=nil; self.custom_highlight_message="Deleted “"..phrase.."”."; self.custom_highlight_delete_pending=false; self.custom_highlight_delete.option_text="DELETE"; self.color_settings_page="custom"
  if self.layout then self:layoutColorSettings(self.layout) end
  return true
end
function View:setColorStyleCallback(callback) self.color_style_callback=type(callback)=="function" and callback or nil; return true end
function View:setColorStyles(config)
  config=viewCopy(type(config)=="table" and config or {})
  -- A controller may publish a snapshot inside its save callback. Accept it
  -- only when that callback confirms persistence, so a failure cannot repaint.
  if self.color_style_saving then self.color_style_pending_config=config; return true end
  if self.custom_highlight_saving then self.custom_highlight_pending_config=config; return true end
  self.color_styles_config=config
  local custom,seen={},{}
  for _,item in ipairs(type(config.custom_rules)=="table" and config.custom_rules or {}) do
    if #custom>=MAX_CUSTOM_RULES then break end
    local rule=customRule(item)
    if rule and not seen[ColorPreferences.foldCase(rule.phrase)] then custom[#custom+1]=rule; seen[ColorPreferences.foldCase(rule.phrase)]=true end
  end
  self.custom_highlight_rules=custom; self:syncCustomHighlightRows()
  for _,entry in ipairs(self.color_style_entries) do self.color_style_saved[entry.id]=ColorStyles.resolve(config,entry.id) end
  local options={enabled=config.enabled~=false}
  for _,key in ipairs(self.color_option_order) do
    if key~="mapper" and key~="enabled" then
      local value=config[key.."_enabled"]
      if value==nil and ({portal=true,presence=true,attack=true,damage=true,danger=true,recovery=true,upkeep=true,spell=true,discovery=true,illumination=true,notice=true,world=true})[key] then value=config.highlights_enabled end
      options[key]=value~=false
    end
  end
  self:setColorOptions(options)
  self:renderCombatDetails()
  if self.color_settings_visible and self.layout then self:layoutColorSettings(self.layout) end
  return true
end
function View:showColorSettingsPage(page)
  self:hideSkillSettings()
  if page~="groups" and page~="styles" and page~="custom" then return nil,"Unknown color settings page." end
  self.color_style_draft=nil; self.color_style_selected=nil; self.color_style_error=nil; self.color_style_note=nil
  self.custom_highlight_draft=nil; self.custom_highlight_selected=nil; self.custom_highlight_error=nil; self.custom_highlight_message=nil; self.custom_highlight_delete_pending=false; self.custom_highlight_delete.option_text="DELETE"
  self.color_settings_page=page
  if self.layout then self:layoutColorSettings(self.layout) end
  return true
end
function View:selectColorStyleGroup(group)
  if group~="all" and not self.color_style_groups[group] then return nil,"Unknown group." end
  self.color_style_group=group
  if self.layout then self:layoutColorSettings(self.layout) end
  return true
end
function View:populateColorStyle(style)
  self.color_style_draft=viewCopy(style)
  self.color_style_draft.background_enabled=style.background~=false
  self.color_style_draft.background_text=style.background or "#333333"
  self.color_style_fields.foreground.input:print(style.foreground)
  self.color_style_fields.background.input:print(self.color_style_draft.background_text)
  self.color_style_preview_style=viewCopy(style)
end
function View:selectColorStyle(id)
  if not self.color_style_by_id[id] then return nil,"Unknown text style." end
  self.color_style_selected=id; self.color_style_error=nil; self.color_style_note=nil; self.color_style_palette_target="foreground"
  self:populateColorStyle(self.color_style_saved[id]); self.color_settings_page="editor"
  if self.layout then self:layoutColorSettings(self.layout) end
  return true
end
function View:readColorStyleDraft()
  local draft=self.color_style_draft; if not draft then return nil end
  draft.foreground=self.color_style_fields.foreground.input:getText()
  draft.background_text=self.color_style_fields.background.input:getText()
  draft.background=draft.background_enabled and draft.background_text or false
  return draft
end
function View:colorStyleValues()
  local draft=self:readColorStyleDraft(); if not draft then return nil,"Choose a text style first." end
  local foreground=ColorStyles.normalizeColor(tostring(draft.foreground):match("^%s*(.-)%s*$"))
  if not foreground then return nil,"Text color: enter # and six color digits, such as #79D98B." end
  local background=false
  if draft.background_enabled then
    background=ColorStyles.normalizeColor(tostring(draft.background_text):match("^%s*(.-)%s*$"))
    if not background then return nil,"Highlight color: enter # and six color digits, such as #333333." end
  end
  return ColorStyles.validateStyle(self.color_style_selected,{foreground=foreground,background=background,bold=draft.bold,underline=draft.underline,enabled=draft.enabled})
end
function View:renderColorStyle()
  local draft=self.color_style_draft; if not draft then return true end
  local t=self.settings.theme; local font=self.color_style_font or 11; local entry=self.color_style_by_id[self.color_style_selected]
  local style,validationError=self:colorStyleValues()
  if style then self.color_style_preview_style=viewCopy(style) end
  local preview=self.color_style_preview_style
  self.color_style_heading:echo(View.withFont("<b>"..safeText(entry.label).."</b> · "..safeText(entry.group),font+1))
  self.color_style_help:echo(View.withFont(self.color_style_help.option_text,font))
  for _,field in pairs(self.color_style_fields) do field.caption:echo(View.withFont(field.caption.option_text.." (#RRGGBB)",font)) end
  local samples={room="The town square",label="Obvious exits:",direction="north, east, up",gold="100 gold",silver="50 silver",portal="a shimmering portal",presence="a wooden chest",presence_phrase="is here / are here",attack="An enemy attacks you!",damage="You take damage!",danger="Your way is blocked.",recovery="You feel refreshed.",upkeep="Your spell draws energy.",spell="A spell flashes nearby.",discovery="You discover a hidden treasure.",illumination="The room is illuminated.",darkness="The room is dark.",notice="An important game notice.",world_arrival=" ** Test Player just arrived in the world.",world_departure=" ** Test Player has left the world."}
  local previewCSS="background:"..(preview.enabled and preview.background or "#080B0A")..";color:"..(preview.enabled and preview.foreground or t.text)..";border:1px solid "..t.border..";"
  previewCSS=previewCSS.."font-weight:"..(preview.enabled and preview.bold and "bold" or "normal")..";text-decoration:"..(preview.enabled and preview.underline and "underline" or "none")..";"
  self.color_style_preview:setStyleSheet(previewCSS)
  -- Geyser's default echo wraps text in its own foreground color. Keep the
  -- preview explicit so that Qt renders the chosen text color and emphasis.
  local sample=safeText(samples[entry.id] or entry.label)
  if preview.enabled and preview.bold then sample="<b>"..sample.."</b>" end
  if preview.enabled and preview.underline then sample="<u>"..sample.."</u>" end
  sample="<span style='color:"..(preview.enabled and preview.foreground or t.text).."'>"..sample.."</span>"
  self.color_style_preview:echo(View.withFont("<center>"..sample.."</center>",font+2),"nocolor")
  for _,key in ipairs(self.color_style_toggle_order) do
    local button=self.color_style_toggles[key]; local enabled=draft[key]==true
    self:renderColorStyleButton(button,enabled); button:echo(View.withFont("<center>"..button.option_text..": <b>"..(enabled and "ON" or "OFF").."</b></center>",font))
  end
  for key,button in pairs(self.color_style_palette_targets) do self:renderColorStyleButton(button,key==self.color_style_palette_target) end
  for index,swatch in ipairs(self.color_style_swatches) do
    swatch:setStyleSheet("background:"..colorPalette[index]..";border:2px solid "..t.border..";border-radius:3px;"); swatch:echo("")
  end
  local errorText=self.color_style_error or validationError
  local message=errorText or self.color_style_note or "Preview only. Save applies this style. Cancel discards edits."
  if not errorText then
    if self.color_options.enabled==false then message=message.." All highlights are currently off."
    elseif self.color_options[entry.feature]==false then message=message.." This category is currently off."
    elseif draft.enabled==false then message=message.." This style is off." end
  end
  self.color_style_status:echo(View.withFont("<span style='color:"..(errorText and t.hp or t.muted).."'>"..safeText(message).."</span>",font))
  if self.color_style_status.setToolTip then self.color_style_status:setToolTip(message) end
  return style~=nil,validationError
end
function View:previewColorStyle()
  if not self.color_style_draft then return nil,"Choose a text style first." end
  self.color_style_error=nil; self.color_style_note=nil
  return self:renderColorStyle()
end
function View:toggleColorStyle(key)
  local draft=self:readColorStyleDraft(); if not draft or not self.color_style_toggles[key] then return nil,"Choose a text style first." end
  draft[key]=not draft[key]; self.color_style_error=nil; self.color_style_note=nil
  if self.layout then self:layoutColorSettings(self.layout) else self:renderColorStyle() end
  return true
end
function View:chooseColorStyleSwatch(color)
  local draft=self:readColorStyleDraft(); color=ColorStyles.normalizeColor(color)
  if not draft or not color then return nil,"Choose a valid color." end
  local target=self.color_style_palette_target or "foreground"
  self.color_style_fields[target].input:print(color)
  if target=="background" then draft.background_enabled=true end
  self.color_style_error=nil; self.color_style_note=nil
  if self.layout then self:layoutColorSettings(self.layout) else self:renderColorStyle() end
  return true
end
function View:resetColorStyle()
  if not self.color_style_selected then return nil,"Choose a text style first." end
  self:populateColorStyle(ColorStyles.defaults(self.color_style_selected))
  self.color_style_error=nil; self.color_style_note="Original style restored in the preview. Save to apply."
  if self.layout then self:layoutColorSettings(self.layout) else self:renderColorStyle() end
  return true
end
function View:cancelColorStyle() return self:showColorSettingsPage("styles") end
function View:saveColorStyle()
  if self.color_style_saving then return nil,"A save is already in progress." end
  local style,err=self:colorStyleValues()
  if not style then self.color_style_error=err; self:renderColorStyle(); return nil,err end
  if not self.color_style_callback then
    self.color_style_error="Color saving is unavailable. Your changes have not been applied."; self:renderColorStyle(); return nil,self.color_style_error
  end
  local id=self.color_style_selected
  self.color_style_saving=true; self.color_style_pending_config=nil
  local ok,result,why=pcall(self.color_style_callback,id,viewCopy(style))
  self.color_style_saving=false
  local pending=self.color_style_pending_config; self.color_style_pending_config=nil
  if not ok or result~=true then
    self.color_style_error="Could not save. "..tostring((ok and why) or (not ok and result) or "Your changes have not been applied.")
    self:renderColorStyle(); return nil,self.color_style_error
  end
  if pending then self:setColorStyles(pending) else
    self.color_styles_config.styles=self.color_styles_config.styles or {}; self.color_styles_config.styles[id]=viewCopy(style)
    self.color_style_saved[id]=viewCopy(style)
    if self.color_style_by_id[id].feature=="combat" then self:renderCombatDetails() end
    if (id=="damage" or id=="danger") and self.last_state then self:renderRunes(self.last_state) end
  end
  self:populateColorStyle(self.color_style_saved[id]); self.color_style_error=nil; self.color_style_note=self.color_style_by_id[id].feature=="combat" and "Saved. The Combat panel uses this style now." or "Saved. This style will be used for new game text."
  if self.layout then self:layoutColorSettings(self.layout) else self:renderColorStyle() end
  return true
end
local chatSoundExplanation="Staff ON; other tabs OFF. Choose a sound, Preview, changes save automatically."
local chatSoundDetails="Staff alerts start ON; others OFF. One sound per new message. Preview works even when OFF. Mudlet/media mute still applies. Specific enabled tabs win, then PRIVATE for private messages, then ALL when included. ALL is a fallback; it never adds a second alert. Rapid bursts are limited to one ding per second per tab."
local chatSoundRowControls={"caption","enabled","previous","choice","next","preview"}
function View:createChatSoundControls()
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  self.chat_sounds=Sounds.defaults(); self.chat_sound_rows={}; self.chat_sound_order={}
  local t=self.settings.theme
  local textStyle="background:transparent;color:"..t.text..";"
  local buttonStyle="background:#17231c;border:1px solid "..t.border..";border-radius:5px;color:"..t.text..";font-weight:700;"
  self.chat_sound_caption=label("DGHUD.ChatSettings.Sounds.Caption",self.chat_settings_content,"background:transparent;color:"..t.accent..";font-weight:700;",self.geyser)
  self.chat_sound_explanation=label("DGHUD.ChatSettings.Sounds.Explanation",self.chat_settings_content,textStyle,self.geyser)
  self.chat_sound_volume=label("DGHUD.ChatSettings.Sounds.Volume",self.chat_settings_content,textStyle,self.geyser)
  self.chat_sound_volume_down=label("DGHUD.ChatSettings.Sounds.VolumeDown",self.chat_settings_content,buttonStyle,self.geyser)
  self.chat_sound_volume_up=label("DGHUD.ChatSettings.Sounds.VolumeUp",self.chat_settings_content,buttonStyle,self.geyser)
  self.chat_sound_status=label("DGHUD.ChatSettings.Sounds.Status",self.chat_settings_content,"background:transparent;color:"..t.muted..";",self.geyser)
  for _,widget in ipairs({self.chat_sound_caption,self.chat_sound_explanation}) do if widget.setToolTip then widget:setToolTip(chatSoundDetails) end end
  self.chat_sound_volume_down:setClickCallback(function() return self:changeChatSound("chat_sound_volume",nil,math.max(1,self.chat_sounds.volume-10)) end)
  self.chat_sound_volume_up:setClickCallback(function() return self:changeChatSound("chat_sound_volume",nil,math.min(100,self.chat_sounds.volume+10)) end)
  self:syncChatSoundRows()
end
function View:syncChatSoundRows()
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  local order,seen={},{}
  local function add(value)
    local key=Sounds.tabKey(value)
    if key and not seen[key] and #order<Sounds.MAX_TABS then order[#order+1]=key; seen[key]=true end
  end
  for _,key in ipairs(Sounds.tabOrder) do add(key) end
  local preferred=self.settings.chat and self.settings.chat.tab_order
  for _,key in ipairs(type(preferred)=="table" and preferred or {}) do add(key) end
  for _,key in ipairs(self.chat_categories or {}) do add(key) end
  local changed=table.concat(order,"\n")~=table.concat(self.chat_sound_order or {},"\n")
  self.chat_sound_order=order
  for key,row in pairs(self.chat_sound_rows) do
    if not seen[key] then
      self.chat_sound_rows[key]=nil
      for _,name in ipairs(chatSoundRowControls) do row[name]:delete() end
    end
  end
  local t=self.settings.theme
  for _,key in ipairs(order) do
    if not self.chat_sound_rows[key] then
      local row={}
      for _,name in ipairs(chatSoundRowControls) do
        -- Tab names are canonical data; widget names use a fixed numeric slot.
        self.chat_sound_row_serial=(self.chat_sound_row_serial or 0)+1
        local style=(name=="caption" or name=="choice") and ("background:transparent;color:"..t.text..";") or ("background:#17231c;border:1px solid "..t.border..";border-radius:5px;color:"..t.text..";font-weight:700;")
        row[name]=label("DGHUD.ChatSettings.Sounds.Row."..self.chat_sound_row_serial,self.chat_settings_content,style,self.geyser)
        row[name]:hide()
      end
      local function currentRow(callback)
        return function()
          if self.disposed or not self.root or self.chat_sound_rows[key]~=row then return nil,"Chat sound control is unavailable." end
          return callback()
        end
      end
      row.enabled:setClickCallback(currentRow(function() return self:changeChatSound("chat_sound_enabled",key,not self:chatSoundSetting(key).enabled) end))
      row.previous:setClickCallback(currentRow(function() return self:cycleChatSound(key,-1) end))
      row.next:setClickCallback(currentRow(function() return self:cycleChatSound(key,1) end))
      row.preview:setClickCallback(currentRow(function() return self:changeChatSound("chat_sound_preview",key,self:chatSoundSetting(key).sound) end))
      for name,tip in pairs({caption=key,enabled="Turn "..key.." sound alerts ON or OFF",previous="Previous sound for "..key,next="Next sound for "..key,preview="Preview "..key.." sound, even when alerts are OFF"}) do
        if row[name].setToolTip then row[name]:setToolTip(tip) end
      end
      self.chat_sound_rows[key]=row
    end
  end
  return changed
end
function View:chatSoundSetting(tab)
  return self.chat_sounds.tabs[tab] or {enabled=false,sound="all"}
end
function View:setChatSounds(config)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  local normalized,err=Sounds.validate(config==nil and Sounds.defaults() or config)
  if not normalized then return nil,err end
  self.chat_sounds=viewCopy(normalized)
  self.chat_settings_dirty=true
  -- Saving a preference must not paint a closed dialog or touch its labels.
  if self.chat_settings_visible and not self.root.hidden and not self.root.auto_hidden then
    self:syncChatSoundRows()
    if self.layout then self:layoutChatSettings(self.layout) end
  end
  return true
end
function View:cycleChatSound(tab,step)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  if not self.chat_sound_rows[tab] then return nil,"Unknown chat sound tab." end
  local current=self:chatSoundSetting(tab).sound; local index=1
  for i,entry in ipairs(Sounds.catalog) do if entry.id==current then index=i; break end end
  local entry=Sounds.catalog[(index-1+step)%#Sounds.catalog+1]
  return self:changeChatSound("chat_sound_choice",tab,entry.id)
end
function View:changeChatSound(action,tab,value)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  local function fail(err)
    err=tostring(err or "Could not save sound settings.")
    self.chat_sound_status_text=err; self.chat_settings_status_text=err; self:renderChatSettings()
    return nil,err
  end
  if action=="chat_sound_volume" then
    if type(value)~="number" or value~=value or value<1 or value>100 or value%1~=0 then return fail("Invalid sound volume.") end
  elseif not self.chat_sound_rows[tab] then return fail("Unknown chat sound tab.")
  elseif action=="chat_sound_enabled" then
    if type(value)~="boolean" then return fail("Invalid sound toggle.") end
  elseif action=="chat_sound_choice" or action=="chat_sound_preview" then
    if not Sounds.get(value) then return fail("Unknown built-in sound.") end
  else return fail("Unknown sound setting.") end
  if not self.options_action_callback then return fail("Sound settings are unavailable.") end
  -- Only the owner persists or plays audio. False is a successful saved OFF.
  local ok,saved,err=pcall(self.options_action_callback,action,tab,value)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  if not ok then return fail(saved) end
  if saved==nil then return fail(err) end
  if action=="chat_sound_preview" then
    if saved~=true then return fail(err or "Could not preview sound.") end
    self.chat_sound_status_text="Preview requested. Mudlet/media mute still applies."
  else
    local config=viewCopy(self.chat_sounds)
    if action=="chat_sound_volume" then
      if type(saved)~="number" then return fail("Invalid saved sound volume.") end
      config.volume=saved
    else
      config.tabs[tab]=viewCopy(self:chatSoundSetting(tab))
      if action=="chat_sound_enabled" then
        if type(saved)~="boolean" then return fail("Invalid saved sound toggle.") end
        config.tabs[tab].enabled=saved
      else
        if type(saved)~="string" or not Sounds.get(saved) then return fail("Invalid saved sound choice.") end
        config.tabs[tab].sound=saved
      end
    end
    local normalized,why=Sounds.validate(config); if not normalized then return fail(why) end
    self.chat_sounds=viewCopy(normalized)
    self.settings.chat=self.settings.chat or {}; self.settings.chat.sounds=viewCopy(normalized)
    self.chat_sound_status_text="Sound settings saved."
  end
  self:renderChatSettings()
  return saved
end
function View:layoutChatSounds(width,y,font)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  if not self.chat_settings_visible then return y end
  local gap,h=6,math.max(32,width>=460 and font+18 or font*2+8)
  place(self.chat_sound_caption,0,y,width,26); y=y+30
  local chars=math.max(1,math.floor(width/(font*.65)))
  local explanation_h=math.max(36,math.ceil(#chatSoundExplanation/chars)*(font+5)+6)
  place(self.chat_sound_explanation,0,y,width,explanation_h); y=y+explanation_h+gap
  place(self.chat_sound_volume,0,y,width-104,h)
  place(self.chat_sound_volume_down,width-98,y,46,h); place(self.chat_sound_volume_up,width-46,y,46,h); y=y+h+gap
  local status_h=width>=460 and math.max(32,font*2+8) or (font+5)*3
  place(self.chat_sound_status,0,y,width,status_h); y=y+status_h+gap
  for _,key in ipairs(self.chat_sound_order) do
    local row=self.chat_sound_rows[key]
    if width>=460 then
      place(row.caption,0,y,92,h); place(row.enabled,98,y,52,h); place(row.previous,156,y,32,h)
      place(row.choice,194,y,width-312,h); place(row.next,width-112,y,32,h); place(row.preview,width-74,y,74,h)
      y=y+h+gap
    else
      place(row.caption,0,y,width-64,h); place(row.enabled,width-58,y,58,h); y=y+h+gap
      place(row.previous,0,y,32,h); place(row.choice,38,y,width-76,h); place(row.next,width-32,y,32,h); y=y+h+gap
      place(row.preview,0,y,width,h); y=y+h+gap*2
    end
  end
  return y+gap
end
function View:renderChatSounds(font)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  if not self.chat_settings_visible or not self.layout or self.root.hidden or self.root.auto_hidden then return true end
  font=font or self.chat_settings_font or 11
  self.chat_sound_caption:echo(View.withFont("<b>SOUND ALERTS</b>",font+1))
  self.chat_sound_explanation:echo(View.withFont(chatSoundExplanation,font))
  self.chat_sound_volume:echo(View.withFont("<b>Volume: "..self.chat_sounds.volume.."%</b>",font))
  self.chat_sound_volume_down:echo(View.withFont("<center><b>-10</b></center>",font))
  self.chat_sound_volume_up:echo(View.withFont("<center><b>+10</b></center>",font))
  self.chat_sound_status:echo(View.withFont(safeText(self.chat_sound_status_text or "All tabs share this volume."),font))
  for _,key in ipairs(self.chat_sound_order) do
    local row=self.chat_sound_rows[key]; local setting=self:chatSoundSetting(key); local sound=Sounds.get(setting.sound)
    -- Geyser stores constraints such as "10px" in width, even after resize.
    local captionWidth=100
    if type(row.caption.get_width)=="function" then
      local ok,value=pcall(row.caption.get_width,row.caption); value=ok and tonumber(value) or nil
      if value and value>0 and value<math.huge then captionWidth=value end
    end
    local caption=clipped(key,math.max(1,math.floor(captionWidth/(font*.7))))
    row.caption:echo(View.withFont("<b>"..safeText(caption).."</b>",font))
    row.enabled:setStyleSheet("background:"..(setting.enabled and "#173526" or "#2a1d1b")..";border:1px solid "..(setting.enabled and "#4fa772" or "#72504b")..";border-radius:5px;color:"..(setting.enabled and "#c8f2d5" or "#c7aaa5")..";font-weight:700;")
    row.enabled:echo(View.withFont("<center><b>"..(setting.enabled and "ON" or "OFF").."</b></center>",font))
    row.previous:echo(View.withFont("<center><b>&lt;</b></center>",font)); row.next:echo(View.withFont("<center><b>&gt;</b></center>",font))
    row.choice:echo(View.withFont("<center>"..safeText(sound.label).."</center>",font))
    if row.choice.setToolTip then row.choice:setToolTip(sound.label) end
    row.preview:echo(View.withFont("<center><b>PREVIEW</b></center>",font))
  end
end
function View:chatSettingsWidgets()
  local widgets={self.chat_settings_overlay,self.chat_settings_panel,self.chat_settings_bg,self.chat_settings_title,self.chat_settings_content,self.chat_settings_visibility,self.chat_settings_text,self.chat_settings_sources_caption,self.chat_settings_clear_visible,self.chat_settings_clear_saved,self.chat_settings_status,self.chat_settings_close,self.chat_sound_caption,self.chat_sound_explanation,self.chat_sound_volume,self.chat_sound_volume_down,self.chat_sound_volume_up,self.chat_sound_status}
  widgets[#widgets+1]=self.chat_settings_outgoing
  widgets[#widgets+1]=self.chat_settings_height_caption
  for _,key in ipairs(chatSizeControls) do widgets[#widgets+1]=self["chat_settings_height_"..key] end
  for _,key in ipairs(self.chat_sound_order or {}) do for _,name in ipairs(chatSoundRowControls) do widgets[#widgets+1]=self.chat_sound_rows[key][name] end end
  for _,button in pairs(self.chat_all_source_buttons or {}) do widgets[#widgets+1]=button end
  return widgets
end
function View:layoutChatSettings(layout)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  local widgets=self:chatSettingsWidgets(); if not self.chat_settings_visible then for _,widget in ipairs(widgets) do widget:hide() end; return true end
  local width,height=math.max(1,layout.window_width or 1200),math.max(1,layout.window_height or 800); local margin=layout.mode=="compact" and 8 or 18; local pw,ph=math.min(740,math.max(1,width-margin*2)),math.min(740,math.max(1,height-margin*2)); local x=math.floor((width-pw)/2); local y=math.floor((height-ph)/2); local font=math.max(layout.mode=="compact" and 9 or 10,math.min(14,(layout.body_font or 14)-2)); local pad=math.max(6,math.min(14,math.floor(math.min(pw,ph)*.03))); local gap=6; local title_h=math.max(24,font+14); local close_h=math.max(26,font+14); local close_y=math.max(pad,ph-pad-close_h); local content_y=pad+title_h+gap; local content_h=math.max(1,close_y-gap-content_y); local inner_w=math.max(1,pw-pad*2); self.chat_settings_compact_copy=pw<430
  place(self.chat_settings_overlay,0,0,"100%","100%"); place(self.chat_settings_panel,x,y,pw,ph); place(self.chat_settings_bg,0,0,"100%","100%"); place(self.chat_settings_title,pad,pad,pw-pad*2,title_h); place(self.chat_settings_content,pad,content_y,inner_w,content_h); place(self.chat_settings_close,math.max(pad,pw-pad-110),close_y,math.min(110,pw-pad*2),close_h)
  local control_w=listViewportWidth(self.chat_settings_content,inner_w,self.list_scrollbar_width); self.chat_settings_font=font
  local cy=0; local visibility_h=math.max(36,font+22); place(self.chat_settings_visibility,0,cy,control_w,visibility_h); cy=cy+visibility_h+gap
  place(self.chat_settings_outgoing,0,cy,control_w,visibility_h); cy=cy+visibility_h+gap
  local height_h=math.max(30,font*2+10); place(self.chat_settings_height_caption,0,cy,control_w,height_h); cy=cy+height_h+gap
  local size_row_h=math.max(30,font+18)
  local size_rows={{"smaller","larger"},{"compact","normal","large"},{"reset"}}
  for _,row in ipairs(size_rows) do
    local cell=math.max(1,(control_w-gap*(#row-1))/#row)
    for index,key in ipairs(row) do place(self["chat_settings_height_"..key],(index-1)*(cell+gap),cy,cell,size_row_h) end
    cy=cy+size_row_h+gap
  end
  cy=self:layoutChatSounds(control_w,cy,font)
  local text_h=math.max(self.chat_settings_compact_copy and 100 or 88,(font+5)*(self.chat_settings_compact_copy and 8 or 6)); place(self.chat_settings_text,0,cy,control_w,text_h); cy=cy+text_h+gap; place(self.chat_settings_sources_caption,0,cy,control_w,24); cy=cy+28
  local columns=control_w>=500 and 4 or 2; local column_gap=6; local cell_w=math.max(1,(control_w-column_gap*(columns-1))/columns); local row_h=math.max(28,font+16,math.ceil(14*font*.65/cell_w)*(font+5)+8); local rows=math.ceil(#self.chat_all_source_order/columns)
  for index,key in ipairs(self.chat_all_source_order) do local column=(index-1)%columns; local row=math.floor((index-1)/columns); place(self.chat_all_source_buttons[key],column*(cell_w+column_gap),cy+row*row_h,cell_w,row_h-4) end
  cy=cy+rows*row_h+gap; local action_h=math.max(30,font+18,math.ceil(43*font*.65/control_w)*(font+5)+8); place(self.chat_settings_clear_visible,0,cy,control_w,action_h); cy=cy+action_h+gap; place(self.chat_settings_clear_saved,0,cy,control_w,action_h); cy=cy+action_h+gap; place(self.chat_settings_status,0,cy,control_w,math.max(34,font*2+8)); cy=cy+math.max(34,font*2+8); self.chat_settings_content.content_height=cy
  self:renderChatSettings(font); View.raiseCards(widgets); return true
end
function View:renderChatSettings(font)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  self.chat_settings_dirty=true
  for _,button in ipairs({self.chat_settings_outgoing}) do
    button:setStyleSheet("background:#17231c;border:1px solid "..self.settings.theme.border..";border-radius:5px;color:"..self.settings.theme.text..";font-weight:700;")
  end
  self.chat_settings_outgoing:echo(View.withFont("<center><b>CAPTURE OUTGOING CONTACTS: "..(self.chat_capture_outgoing and "ON" or "OFF").."</b></center>",(font or 11)+1))
  if not self.chat_settings_visible or not self.layout or self.root.hidden or self.root.auto_hidden then return true end
  font=font or self.chat_settings_font
  self:renderChatSounds(font)
  self:renderChatHeight(font or 11)
  local visible=self.chat_visible~=false; local t=self.settings.theme
  self.chat_settings_visibility:setStyleSheet("background:"..(visible and "#173526" or "#252b28")..";border:2px solid "..t.accent..";border-radius:5px;color:"..(visible and "#c8f2d5" or t.text)..";font-weight:700;")
  self.chat_settings_visibility:echo(View.withFont("<center><b>SHOW CHATBOX: "..(visible and "ON" or "OFF").."</b></center>",(font or 11)+2))
  font=font or (self.layout and math.max(10,math.min(14,(self.layout.body_font or 14)-2)) or 11); self.chat_settings_title:echo(View.withFont("<b>CHAT SETTINGS</b>",font+3)); local explanation=self.chat_settings_compact_copy and "Choose what appears in ALL. LINK and other chat views keep their messages." or "Choose which sources appear in ALL. Turning one off only excludes it from ALL; LINK and other chat views still capture and save its messages."; self.chat_settings_text:echo(View.withFont("Hide the chatbox to expand the main console. Capture and history continue.<br><br>"..explanation,font)); self.chat_settings_sources_caption:echo(View.withFont("<b>SHOW IN ALL</b>",font+1)); for _,key in ipairs(self.chat_all_source_order or {}) do local button=self.chat_all_source_buttons[key]; local enabled=self.chat_all_sources[key]~=false; button:setStyleSheet("background:"..(enabled and "#173526" or "#2a1d1b")..";border:1px solid "..(enabled and "#4fa772" or "#72504b")..";border-radius:5px;color:"..(enabled and "#c8f2d5" or "#c7aaa5")..";font-weight:700;"); button:echo(View.withFont("<center><b>"..button.option_text..": "..(enabled and "ON" or "OFF").."</b></center>",font)) end; self.chat_settings_clear_visible:echo(View.withFont("<center><b>CLEAR CHATBOX NOW</b></center>",font)); self.chat_settings_clear_saved:echo(View.withFont("<center><b>"..(self.chat_settings_clear_pending and "WARNING: CLICK AGAIN TO DELETE SAVED HISTORY" or "PERMANENTLY CLEAR SAVED HISTORY…").."</b></center>",font)); self.chat_settings_status:echo(View.withFont(safeText(self.chat_settings_status_text or "Combat is hidden from ALL by default. Its COMBAT tab remains available."),font)); self.chat_settings_close:echo(View.withFont("<center><b>CLOSE</b></center>",font)); self.chat_settings_dirty=false; return true
end
function View:renderChatHeight(font)
  local chat=self.settings.chat or {}; local mode=ChatSize.mode(chat); local layout=self.layout or {}
  local actual=tonumber(layout.chat_height) or 0
  local requested=tonumber(layout.chat_requested_height) or chat.height_pixels or actual
  local caption="<b>HEIGHT: "..safeText(actual).."px · "..mode:upper().."</b>"
  if requested~=actual then caption=caption.."<br>Requested: "..safeText(requested).."px" end
  self.chat_settings_height_caption:echo(View.withFont(caption,font))
  local captions={smaller="SMALLER −20px",larger="LARGER +20px",compact="COMPACT",normal="NORMAL",large="LARGE",reset="RESET SIZE"}
  local t=self.settings.theme
  for _,key in ipairs(chatSizeControls) do
    local button=self["chat_settings_height_"..key]; local selected=key==mode
    button:setStyleSheet("background:"..(selected and "#173526" or "#17231c")..";border:1px solid "..(selected and t.jade or t.border)..";border-radius:5px;color:"..(selected and t.jade or t.text)..";font-weight:700;")
    button:echo(View.withFont("<center><b>"..captions[key].."</b></center>",font))
  end
end
function View:setChatAllSources(sources) self.chat_all_sources=Channels.allSources(sources); if self.chat_settings_visible then self:renderChatSettings() end; return true end
function View:setChatPresentation(outgoing,combined)
  self.chat_capture_outgoing=outgoing~=false; self.chat_combine_links=combined==true
  if self.chat_output and self.chat_entries then self:renderChatTabs(self.chat_categories,self.chat_active_filter) end
  if self.chat_settings_outgoing then self:renderChatSettings() end
  return true
end
function View:setVisibilityDisplay(enabled)
  self.settings.display=self.settings.display or {}; self.settings.display.visibility_status=enabled~=false
  local button=self.option_action_buttons and self.option_action_buttons.visibility_status
  if button then button.option_text="HIDDEN / VISIBLE: "..(enabled~=false and "ON" or "OFF"); button:echo("<center><b>"..button.option_text.."</b></center>") end
  return enabled~=false
end
function View:showChatSettings()
  self:hideSkillSettings()
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  self.chat_settings_visible=false
  self:hideHelp(); self:hideMapSettings(); self:hideMapLibrary(); self:hideRollerSettings(); if self.feedback_visible then self:hideFeedback() end; if self.color_settings_visible then self:hideColorSettings() end; if self.support_visible then self:hideSupport() end
  self.chat_sound_status_text=nil
  local config=self.settings.chat and self.settings.chat.sounds
  local ok,err=self:setChatSounds(config==nil and self.chat_sounds or config)
  if not ok then self.chat_sound_status_text=tostring(err) end
  self:syncChatSoundRows()
  self.chat_settings_visible=true; self.chat_settings_clear_pending=false; self.chat_settings_status_text=nil; self:setColorMenuVisible(false); if self.layout then self:layoutChatSettings(self.layout) end; return true
end
function View:hideChatSettings() if self.disposed or not self.root then return nil,"HUD view is unavailable." end; self.chat_settings_visible=false; self.chat_settings_clear_pending=false; for _,widget in ipairs(self:chatSettingsWidgets()) do widget:hide() end; return true end
function View:keybindingWidgets() local widgets={self.keybindings_overlay,self.keybindings_panel,self.keybindings_bg,self.keybindings_title,self.keybindings_content,self.keybindings_text,self.keybindings_enable,self.keybindings_defaults,self.keybindings_status,self.keybindings_save,self.keybindings_cancel}; for _,field in pairs(self.keybinding_fields or {}) do widgets[#widgets+1]=field.caption; widgets[#widgets+1]=field.input end; return widgets end
function View:layoutKeybindingSettings(layout)
  local widgets=self:keybindingWidgets(); if not self.keybindings_visible then for _,widget in ipairs(widgets) do widget:hide() end; return true end
  local width,height=math.max(1,layout.window_width or 1200),math.max(1,layout.window_height or 800); local margin=layout.mode=="compact" and 8 or 18; local pw,ph=math.min(720,width-margin*2),math.min(620,height-margin*2); local x=math.floor((width-pw)/2); local y=math.floor((height-ph)/2); local font=math.max(9,math.min(13,(layout.body_font or 14)-3)); local footer=52
  place(self.keybindings_overlay,0,0,"100%","100%"); place(self.keybindings_panel,x,y,pw,ph); place(self.keybindings_bg,0,0,"100%","100%"); place(self.keybindings_title,14,9,pw-28,32); place(self.keybindings_content,14,44,pw-28,ph-44-footer)
  local inner=pw-38; place(self.keybindings_text,0,0,inner,46); place(self.keybindings_enable,0,50,inner,32); place(self.keybindings_defaults,0,88,inner,32)
  local columns=pw>=540 and 2 or 1; local gap=10; local cw=columns==2 and (inner-gap)/2 or inner; local rowHeight=43; local top=128
  for index,key in ipairs(self.keybinding_order) do local column=(index-1)%columns; local row=math.floor((index-1)/columns); local field=self.keybinding_fields[key]; local fx=column*(cw+gap); local fy=top+row*rowHeight; place(field.caption,fx,fy,cw,18); place(field.input,fx,fy+18,cw,23); field.input:setStyleSheet("background:#080b0a;border:1px solid "..self.settings.theme.border..";border-radius:3px;color:"..self.settings.theme.text..";font-size:"..font.."px;") end
  local rows=math.ceil(#self.keybinding_order/columns); local statusY=top+rows*rowHeight+8; place(self.keybindings_status,0,statusY,inner,50); self.keybindings_content.content_height=statusY+54
  local bw=120; place(self.keybindings_cancel,pw-14-bw*2-10,ph-42,bw,32); place(self.keybindings_save,pw-14-bw,ph-42,bw,32); self:renderKeybindingSettings(false); View.raiseCards(widgets); return true
end
function View:renderKeybindingSettings(populate)
  if not self.keybindings_draft then return true end; local font=self.layout and math.max(9,math.min(13,(self.layout.body_font or 14)-3)) or 11; local t=self.settings.theme
  self.keybindings_title:echo(View.withFont("<b>NUMPAD KEYBINDINGS</b>",font+3)); self.keybindings_text:echo(View.withFont("Use the numeric keypad. On Windows, Num Lock should be on. Blank commands stay unassigned. Existing personal Mudlet keys are never replaced.",font)); local enabled=self.keybindings_draft.enabled==true; self.keybindings_enable:setStyleSheet("background:"..(enabled and "#193024" or "#2a1d1b")..";border:1px solid "..(enabled and t.jade or t.border)..";border-radius:5px;color:"..(enabled and t.jade or t.muted)..";font-weight:700;"); self.keybindings_enable:echo(View.withFont("<center><b>NUMPAD MOVEMENT: "..(enabled and "ON" or "OFF").."</b></center>",font)); self.keybindings_defaults:echo(View.withFont("<center><b>RESTORE STANDARD COMMANDS</b></center>",font))
  for _,key in ipairs(self.keybinding_order) do local field=self.keybinding_fields[key]; field.caption:echo(View.withFont(field.label,font)); if populate and field.input.print then field.input:print(tostring((self.keybindings_draft.commands or {})[key] or "")) end end
  self.keybindings_status:echo(View.withFont(self.keybindings_error and ("<span style='color:"..t.hp.."'><b>"..safeText(self.keybindings_error).."</b></span>") or safeText(self.keybindings_status_text or "Changes apply after Save. If any key conflicts, DGHUD leaves the full keypad set inactive."),font)); self.keybindings_cancel:echo(View.withFont("<center><b>CANCEL</b></center>",font)); self.keybindings_save:echo(View.withFont("<center><b>SAVE</b></center>",font)); return true
end
function View:showKeybindingSettings(config)
  self:hideSkillSettings() self:hideHelp(); self:hideMapSettings(); self:hideMapLibrary(); self:hideRollerSettings(); self:hideChatSettings(); if self.color_settings_visible then self:hideColorSettings() end; if self.feedback_visible then self:hideFeedback() end; if self.support_visible then self:hideSupport() end; config=type(config)=="table" and config or {}; self.keybindings_draft={enabled=config.enabled==true,commands={}}; for _,key in ipairs(self.keybinding_order) do self.keybindings_draft.commands[key]=tostring(type(config.commands)=="table" and config.commands[key] or "") end; self.keybindings_visible=true; self.keybindings_error=nil; self.keybindings_status_text=nil; self:setColorMenuVisible(false); self:renderKeybindingSettings(true); if self.layout then self:layoutKeybindingSettings(self.layout) end; return true end
function View:hideKeybindingSettings() self.keybindings_visible=false; self.keybindings_draft=nil; self.keybindings_error=nil; if self.layout then self:layoutKeybindingSettings(self.layout) end; return true end
function View:keybindingSettingsValues() local result={enabled=self.keybindings_draft.enabled==true,commands={}}; for _,key in ipairs(self.keybinding_order) do local field=self.keybinding_fields[key]; result.commands[key]=field.input.getText and field.input:getText() or "" end; return result end
function View:saveKeybindingSettings() if not self.keybindings_settings_callback then return nil,"keybinding settings callback is unavailable" end; local ok,err,config,status=self.keybindings_settings_callback(self:keybindingSettingsValues()); if not ok then self.keybindings_error=err or "Could not save keybindings"; self:renderKeybindingSettings(false); return nil,self.keybindings_error end; self.keybindings_error=nil; if status and status.conflicts and #status.conflicts>0 then self.keybindings_status_text="Saved, but inactive because: "..table.concat(status.conflicts,", "); self.keybindings_draft=config; self:renderKeybindingSettings(true); return true,config,status end; self:hideKeybindingSettings(); return true,config,status end
local rollerStatNames={"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}
local function rollerNumber(value)
  local number=tonumber(value)
  if number and number==number and number>=0 and number<math.huge then return number end
end
local function rollerRank(value,label)
  local number=rollerNumber(value)
  if not number then return "—" end
  return (label~=nil and safeText(label).." " or "").."("..safeText(number)..")"
end
local function rollerTextHeight(text,width,font)
  local columns=math.max(1,math.floor(math.max(1,width)/(font*.72)))
  return math.max(1,math.ceil(#tostring(text)/columns))*math.ceil(font*1.6)
end
function View.rollerSessionContent(summary,theme,font,width)
  summary=type(summary)=="table" and summary or {}
  local stats=type(summary.stats)=="table" and summary.stats or {}
  local pool=type(summary.pool)=="table" and summary.pool or {}
  local named=(rollerNumber(summary.stat_rolls) or 0)>0
  for _,row in ipairs(stats) do if type(row)=="table" and rollerNumber(row.value) then named=true end end
  local showStats=named or #pool==0
  if showStats and #stats==0 then stats={}; for _,name in ipairs(rollerStatNames) do stats[#stats+1]={name=name} end end
  local showRoll=(tonumber(width) or 700)>=480
  local bodyWidth=math.max(1,(tonumber(width) or 700)-16)
  local lineHeight=math.ceil(font*1.6); local rowHeight=lineHeight+6
  local metrics="Confirmed rolls: "..groupedNumber(rollerNumber(summary.rolls) or 0).."    Best total: "..tostring(rollerNumber(summary.best_total) or "—").."/"..tostring(rollerNumber(summary.maximum) or Roller.maximumTotal)
  local status=(summary.active==true and "Active" or "Stopped")..(summary.phase~=nil and " · "..tostring(summary.phase) or "").." · Stat rolls: "..groupedNumber(rollerNumber(summary.stat_rolls) or 0).." · Pool rolls: "..groupedNumber(rollerNumber(summary.pool_rolls) or 0)
  local caution="Observed highs are not confirmed race/class limits; targets never auto lowered. Each high can come from a different roll."
  -- Reserve the full late warning before it appears, at the current width and
  -- font. Count wrapped metrics separately from the aligned table rows.
  local warningHeight=rollerTextHeight(string.rep("M",200),bodyWidth,font)
  if type(summary.warning)=="string" then warningHeight=math.max(warningHeight,rollerTextHeight(summary.warning,bodyWidth,font)) end
  local metricsHeight=math.max(rollerTextHeight(metrics,bodyWidth,font),rollerTextHeight(string.rep("M",70),bodyWidth,font))
  local statusHeight=math.max(rollerTextHeight(status,bodyWidth,font),rollerTextHeight(string.rep("M",130),bodyWidth,font))
  local height=rollerTextHeight("SESSION BEST",bodyWidth,font+3)+metricsHeight+statusHeight+rollerTextHeight(caution,bodyWidth,font)+warningHeight+lineHeight+20
  local parts={"<span style='color:"..theme.accent..";font-size:"..(font+3).."px'><b>SESSION BEST</b></span><br>",
    "<b>Confirmed rolls: "..safeText(groupedNumber(rollerNumber(summary.rolls) or 0)).." &nbsp; Best total: "..
    safeText(rollerNumber(summary.best_total) or "—").."/"..safeText(rollerNumber(summary.maximum) or Roller.maximumTotal).."</b><br>",
    "<span style='color:"..theme.muted.."'>"..(summary.active==true and "Active" or "Stopped")..
    (summary.phase~=nil and " · "..safeText(summary.phase) or "").." · Stat rolls: "..
    safeText(groupedNumber(rollerNumber(summary.stat_rolls) or 0)).." · Pool rolls: "..
    safeText(groupedNumber(rollerNumber(summary.pool_rolls) or 0)).."</span><br>",
    "<span style='color:"..theme.accent.."'>"..safeText(caution).."</span><br>"}
  local tableWidths
  local function tableRowHeight(cells)
    local tallest=rowHeight
    for index,cell in ipairs(cells) do
      local text=cell:gsub("<[^>]*>",""):gsub("&lt;","<"):gsub("&gt;",">"):gsub("&amp;","&")
      tallest=math.max(tallest,rollerTextHeight(text,bodyWidth*tableWidths[index]/100-6,font)+6)
    end
    return tallest
  end
  local function tableStart(headings,widths)
    tableWidths=widths
    local cells={}
    for index,heading in ipairs(headings) do cells[#cells+1]="<td width='"..widths[index].."%'><b>"..heading.."</b></td>" end
    parts[#parts+1]="<table width='100%' cellspacing='0' cellpadding='3' style='font-size:"..font.."px'><tr>"..table.concat(cells).."</tr>"
    height=height+tableRowHeight(headings)
  end
  if showStats then
    tableStart(showRoll and {"Stat","Target","Best seen","Seen on roll"} or {"Stat","Target","Best seen"},showRoll and {14,28,32,26} or {16,42,42})
    for _,row in ipairs(stats) do
      row=type(row)=="table" and row or {}
      local target,value=rollerNumber(row.target),rollerNumber(row.value)
      local targetText=target and rollerRank(target,row.target_label) or "—"
      if target and (not value or target>value) then targetText="<span style='color:#ffb347'><b>"..targetText.."</b></span>" end
      parts[#parts+1]="<tr><td>"..safeText(row.name).."</td><td>"..targetText.."</td><td>"..
        rollerRank(value,row.label).."</td>"..(showRoll and "<td>"..safeText(value and rollerNumber(row.roll) or "—").."</td>" or "").."</tr>"
      height=height+tableRowHeight({safeText(row.name),targetText,rollerRank(value,row.label),showRoll and safeText(value and rollerNumber(row.roll) or "—") or nil})
    end
    parts[#parts+1]="</table>"
  end
  if #pool>0 then
    parts[#parts+1]="<b>RANKED POOL-SLOT HIGHS</b><br><span style='color:"..theme.accent.."'>Pool values are unassigned; per-stat limits cannot be inferred.</span><br>"
    height=height+rollerTextHeight("RANKED POOL-SLOT HIGHS",bodyWidth,font)+rollerTextHeight("Pool values are unassigned; per-stat limits cannot be inferred.",bodyWidth,font)
    tableStart(showRoll and {"Pool slot","Best seen","Seen on roll"} or {"Pool slot","Best seen"},showRoll and {22,48,30} or {28,72})
    for _,row in ipairs(pool) do
      row=type(row)=="table" and row or {}
      parts[#parts+1]="<tr><td>"..safeText(rollerNumber(row.slot) or "—").."</td><td>"..rollerRank(row.value,row.label).."</td>"..
        (showRoll and "<td>"..safeText(rollerNumber(row.value) and rollerNumber(row.roll) or "—").."</td>" or "").."</tr>"
      height=height+tableRowHeight({safeText(rollerNumber(row.slot) or "—"),rollerRank(row.value,row.label),showRoll and safeText(rollerNumber(row.value) and rollerNumber(row.roll) or "—") or nil})
    end
    parts[#parts+1]="</table>"
  end
  if (rollerNumber(summary.stat_rolls) or 0)>=100 and type(summary.warning)=="string" and summary.warning~="" then
    parts[#parts+1]="<br><span style='color:#ffb347'><b>"..safeText(summary.warning).."</b></span>"
  end
  return View.withFont(table.concat(parts),font),height
end
function View:renderRollerSession()
  if self.disposed or not self.roller_settings_visible or not self.roller_session_best then return false end
  local font=self.layout and math.max(10,math.min(14,(self.layout.body_font or 14)-3)) or 11
  local width=self.roller_content and tonumber(self.roller_content.width) or 700
  local html,height=View.rollerSessionContent(self.roller_session,self.settings.theme,font,width)
  self.roller_session_best:echo(html)
  return height
end
function View:setRollerSession(summary)
  if self.disposed then return nil,"HUD view is unavailable." end
  self.roller_session=type(summary)=="table" and viewCopy(summary) or nil
  if self.roller_settings_visible and self.roller_insight_request then
    return self:refreshRollInsights()
  end
  if self.roller_settings_visible then
    local height=self:renderRollerSession()
    if height and self.roller_session_height and height>self.roller_session_height then
      -- Only grow an open section. Never shrink the scroll extent during a
      -- reset, or repopulate inputs while a settings draft is being edited.
      local delta=height-self.roller_session_height
      self.roller_session_height=height
      self.roller_session_best:resize(self.roller_session_best.width,height)
      local widgets={self.roller_arrange_caption}
      for _,button in pairs(self.roller_arrange_buttons or {}) do widgets[#widgets+1]=button end
      for _,field in pairs(self.roller_fields or {}) do widgets[#widgets+1]=field.caption; widgets[#widgets+1]=field.input end
      for _,button in pairs(self.roller_toggles or {}) do widgets[#widgets+1]=button end
      for key,button in pairs(self.roller_action_buttons or {}) do if key~="roller_start" and key~="roller_stop" and key~="roller_stats" then widgets[#widgets+1]=button end end
      for _,widget in ipairs(widgets) do widget:move(widget.x,widget.y+delta) end
      self.roller_content.content_height=self.roller_content.content_height+delta
    end
  end
  return true
end
local rollerAlertControlNames={"heading","enabled","sound_caption","custom","choose","preview","stop_preview","volume_caption","volume","volume_down","volume_up","repeat_enabled","reset","warning","status"}
local rollerResultControlNames={"overlay","panel","bg","scroll","title","text","dismiss"}
function View:rollerAlertSettingsWidgets()
  local widgets={}
  for _,key in ipairs(rollerAlertControlNames) do widgets[#widgets+1]=self.roller_alert_controls[key] end
  for _,entry in ipairs(RollerAudio.catalog) do widgets[#widgets+1]=self.roller_alert_sounds[entry.id] end
  return widgets
end
function View:rollerResultAlertWidgets()
  local widgets={}
  for _,key in ipairs(rollerResultControlNames) do widgets[#widgets+1]=self["roller_result_"..key] end
  return widgets
end
function View:createRollerAlertControls()
  local t=self.settings.theme
  self.roller_alert_controls={}; self.roller_alert_sounds={}
  for _,key in ipairs(rollerAlertControlNames) do
    self.roller_alert_controls[key]=key=="volume" and input("DGHUD.RollerSettings.Alerts.Volume",self.roller_content,self.geyser) or
      label("DGHUD.RollerSettings.Alerts."..key,self.roller_content,"background:transparent;color:"..t.text..";",self.geyser)
  end
  for _,entry in ipairs(RollerAudio.catalog) do
    local id=entry.id
    local button=label("DGHUD.RollerSettings.Alerts.Sound."..id,self.roller_content,nil,self.geyser)
    button:setClickCallback(function() return self:editRollerAlert("sound",id) end)
    self.roller_alert_sounds[id]=button
  end
  local c=self.roller_alert_controls
  for _,key in ipairs({"enabled","repeat_enabled","custom","reset","volume_down","volume_up"}) do
    local action=key
    c[key]:setClickCallback(function() return self:editRollerAlert(action) end)
  end
  for _,key in ipairs({"choose","preview","stop_preview"}) do
    local action=key
    c[key]:setClickCallback(function() return self:performRollerAlertAction(action) end)
  end
  self.roller_result_overlay=label("DGHUD.RollerResult.Overlay",self.root,"background:rgba(0,0,0,0.65);",self.geyser)
  self.roller_result_panel=self.geyser.Container:new({name="DGHUD.RollerResult.Panel",x=0,y=0,width=600,height=280},self.root)
  self.roller_result_bg=label("DGHUD.RollerResult.Background",self.roller_result_panel,"background:"..t.panel..";border:2px solid "..t.jade..";border-radius:8px;",self.geyser)
  self.roller_result_scroll=self.geyser.ScrollBox:new({name="DGHUD.RollerResult.Scroll",x=12,y=44,width=576,height=180},self.roller_result_panel)
  self.roller_result_title=label("DGHUD.RollerResult.Title",self.roller_result_scroll,"background:transparent;color:"..t.jade..";",self.geyser)
  self.roller_result_text=label("DGHUD.RollerResult.Text",self.roller_result_scroll,"background:transparent;color:"..t.text..";",self.geyser)
  self.roller_result_dismiss=label("DGHUD.RollerResult.Dismiss",self.roller_result_panel,"background:#193024;border:1px solid "..t.jade..";border-radius:5px;color:"..t.jade..";",self.geyser)
  self.roller_result_dismiss:setClickCallback(function()
    if self.disposed or not self.root then return nil,"HUD view is unavailable." end
    if not self.roller_result_alert_visible then return nil,"Autoroller result alert is no longer visible." end
    local called,ok,err=true,true,nil
    if self.roller_alert_action_callback then called,ok,err=pcall(self.roller_alert_action_callback,"silence") end
    self:hideRollerResultAlert()
    if not called then return nil,tostring(ok) end
    return ok,err
  end)
  self.roller_result_alert_visible=false
  for _,widgets in ipairs({self:rollerAlertSettingsWidgets(),self:rollerResultAlertWidgets()}) do
    for _,widget in ipairs(widgets) do widget:hide() end
  end
end
function View:setRollerAlertActionCallback(callback)
  self.roller_alert_action_callback=type(callback)=="function" and callback or nil
  return true
end
function View:rollerAlertValues()
  local values=viewCopy(self.roller_draft and self.roller_draft.alerts or RollerAudio.defaults())
  local inputWidget=self.roller_alert_controls.volume
  local text=inputWidget.getText and inputWidget:getText() or values.volume
  values.volume=tonumber(text) or text
  return RollerAudio.validate(values)
end
function View:setRollerAlertStatus(message)
  self.roller_alert_status=tostring(message or "")
  if self.layout and self.roller_settings_visible then self:layoutRollerSettings(self.layout) else self:renderRollerAlertSettings(false) end
end
function View:editRollerAlert(action,value)
  if self.disposed or not self.root or not self.roller_settings_visible or not self.roller_draft then return nil,"Autoroller settings are unavailable." end
  local alerts=self.roller_draft.alerts
  if action=="enabled" or action=="repeat_enabled" then alerts[action]=not alerts[action]
  elseif action=="sound" then
    local found=false; for _,entry in ipairs(RollerAudio.catalog) do if entry.id==value then found=true end end
    if not found then return nil,"Choose a bundled alert sound." end
    alerts.sound=value
  elseif action=="custom" then
    if not alerts.custom_file then self:setRollerAlertStatus("Choose a WAV file first."); return nil,"Choose a WAV file first." end
    alerts.sound="custom"
  elseif action=="reset" then
    self:stopRollerAlertPreview()
    self.roller_draft.alerts=RollerAudio.defaults()
    self.roller_alert_controls.volume:print(tostring(self.roller_draft.alerts.volume))
  elseif action=="volume_down" or action=="volume_up" then
    local current,err=self:rollerAlertValues()
    if not current then self:setRollerAlertStatus(err); return nil,err end
    alerts.volume=math.max(1,math.min(100,current.volume+(action=="volume_up" and 5 or -5)))
    self.roller_alert_controls.volume:print(tostring(alerts.volume))
  else return nil,"Unknown alert setting." end
  self:setRollerAlertStatus("Draft updated. Use SAVE to keep these settings.")
  return true
end
function View:stopRollerAlertPreview()
  local shouldStop=self.roller_alert_preview_active or self.roller_settings_visible
  self.roller_alert_preview_active=false
  if shouldStop and self.roller_alert_action_callback then
    local alerts=viewCopy(self.roller_draft and self.roller_draft.alerts or RollerAudio.defaults())
    if self.roller_draft and self.roller_alert_controls then
      local volume=self.roller_alert_controls.volume:getText(); alerts.volume=tonumber(volume) or volume
    end
    local called,ok,err=pcall(self.roller_alert_action_callback,"stop_preview",alerts)
    if not called then return nil,tostring(ok) end
    return ok,err
  end
  return true
end
function View:performRollerAlertAction(action)
  if self.disposed or not self.root or not self.roller_settings_visible or not self.roller_draft then return nil,"Autoroller settings are unavailable." end
  if action=="stop_preview" then
    local ok,err=self:stopRollerAlertPreview(); self:setRollerAlertStatus(err or "Preview stopped."); return ok,err
  end
  if action~="choose" and action~="preview" then return nil,"Unknown alert action." end
  if not self.roller_alert_action_callback then self:setRollerAlertStatus("Alert audio is unavailable."); return nil,self.roller_alert_status end
  local alerts,err=self:rollerAlertValues()
  if not alerts then self:setRollerAlertStatus(err); return nil,err end
  -- Callbacks receive a detached validated snapshot, never the live draft.
  local called,result,why=pcall(self.roller_alert_action_callback,action,viewCopy(alerts))
  if not called then why=tostring(result); result=nil end
  if not result then
    local message=action=="choose" and (why==nil or why=="cancelled") and "File selection cancelled. Draft unchanged." or (why or "Could not preview alert.")
    self:setRollerAlertStatus(message); return nil,why
  end
  if action=="choose" then
    if type(result)~="table" then self:setRollerAlertStatus("Invalid WAV selection."); return nil,self.roller_alert_status end
    local chosen=viewCopy(alerts)
    chosen.custom_file=result.custom_file or result.file
    chosen.custom_name=result.custom_name or result.name
    if not chosen.custom_file or not chosen.custom_name then self:setRollerAlertStatus("Invalid WAV selection."); return nil,self.roller_alert_status end
    chosen.sound="custom"
    local validated,validationError=RollerAudio.validate(chosen)
    if not validated then self:setRollerAlertStatus(validationError); return nil,validationError end
    self.roller_draft.alerts=validated
    self:setRollerAlertStatus("WAV selected for this draft. Use SAVE to keep it.")
  else
    self.roller_alert_preview_active=true
    self:setRollerAlertStatus(why or "Preview playing. Client and system mute still apply.")
  end
  return result
end
function View:renderRollerAlertSettings(populate)
  if not self.roller_draft or not self.roller_alert_controls then return true end
  local alerts=self.roller_draft.alerts; local c=self.roller_alert_controls; local t=self.settings.theme
  local font=self.layout and math.max(10,math.min(14,(self.layout.body_font or 14)-3)) or 11
  local function button(widget,text,selected)
    widget:setStyleSheet("background:"..(selected and "#193024" or "#111512")..";border:1px solid "..(selected and t.jade or t.border)..";border-radius:4px;color:"..(selected and t.jade or t.text)..";")
    widget:echo(View.withFont("<center><b>"..safeText(text).."</b></center>",font))
  end
  c.heading:echo(View.withFont("<b>ALERTS</b> · TARGET HIT",font+2))
  button(c.enabled,"ALERT SOUND: "..(alerts.enabled and "ON" or "OFF"),alerts.enabled)
  c.sound_caption:echo(View.withFont("<b>SOUND CHOICES</b>",font))
  for _,entry in ipairs(RollerAudio.catalog) do button(self.roller_alert_sounds[entry.id],entry.label,alerts.sound==entry.id) end
  button(c.custom,"CUSTOM WAV"..(alerts.custom_file and " · READY" or " · CHOOSE FILE"),alerts.sound=="custom")
  for key,text in pairs({choose="CHOOSE WAV FILE…",preview="PREVIEW",stop_preview="STOP PREVIEW",reset="RESET SOUND TO DEFAULTS",volume_down="−",volume_up="+"}) do button(c[key],text,false) end
  button(c.repeat_enabled,"REPEAT ALERT: "..(alerts.repeat_enabled and "ON" or "OFF"),alerts.repeat_enabled)
  c.volume_caption:echo(View.withFont("<b>VOLUME (1–100)</b>",font))
  if populate then c.volume:print(tostring(alerts.volume)) end
  c.volume:setStyleSheet("background:#080b0a;border:1px solid "..t.border..";color:"..t.text..";font-size:"..font.."px;")
  local warning="Repeat plays every 10 seconds, capped at 5 minutes. Client/system mute is respected. No anti-idle commands. Preview works while alerts are OFF."
  if alerts.custom_file then warning=warning.."\nCustom WAV: "..tostring(alerts.custom_name or "Selected WAV") end
  c.warning:echo(View.withFont(safeText(warning),font))
  c.status:echo(View.withFont(safeText(self.roller_alert_status or "Changes are saved with the existing SAVE button."),font))
  return true
end
function View:layoutRollerAlertSettings(top,width,font,compact)
  local c=self.roller_alert_controls; local gap=6; local row=math.max(30,font+20); local y=top
  local function full(widget,height) place(widget,0,y,width,height or row); y=y+(height or row)+gap end
  full(c.heading,math.max(26,rollerTextHeight("ALERTS · TARGET HIT",width,font+2)))
  full(c.enabled,math.max(row,rollerTextHeight("ALERT SOUND: OFF",width,font)+4))
  full(c.sound_caption,math.max(22,rollerTextHeight("SOUND CHOICES",width,font)))
  local columns=not compact and width>=420 and 2 or 1; local cw=(width-gap*(columns-1))/columns
  local choices={}; for _,entry in ipairs(RollerAudio.catalog) do choices[#choices+1]=self.roller_alert_sounds[entry.id] end; choices[#choices+1]=c.custom
  for index,widget in ipairs(choices) do place(widget,((index-1)%columns)*(cw+gap),y+math.floor((index-1)/columns)*(row+gap),cw,row) end
  y=y+math.ceil(#choices/columns)*(row+gap)
  full(c.choose,math.max(row,rollerTextHeight("CHOOSE WAV FILE…",width,font)+4))
  if width>=300 then
    place(c.preview,0,y,(width-gap)/2,row); place(c.stop_preview,(width+gap)/2,y,(width-gap)/2,row); y=y+row+gap
  else full(c.preview); full(c.stop_preview) end
  full(c.volume_caption,math.max(22,rollerTextHeight("VOLUME (1–100)",width,font)))
  local step=math.min(40,width*.22)
  place(c.volume_down,0,y,step,row); place(c.volume,step+gap,y,math.max(1,width-step*2-gap*2),row); place(c.volume_up,width-step,y,step,row); y=y+row+gap
  full(c.repeat_enabled,math.max(row,rollerTextHeight("REPEAT ALERT: OFF",width,font)+4))
  full(c.reset,math.max(row,rollerTextHeight("RESET SOUND TO DEFAULTS",width,font)+4))
  local warning="Repeat plays every 10 seconds, capped at 5 minutes. Client/system mute is respected. No anti-idle commands. Preview works while alerts are OFF."
  local alerts=self.roller_draft.alerts
  if alerts.custom_file then warning=warning.." Custom WAV: "..tostring(alerts.custom_name or "Selected WAV") end
  full(c.warning,rollerTextHeight(warning,width,font)+10)
  full(c.status,math.max(rollerTextHeight(string.rep("M",180),width,font),rollerTextHeight(self.roller_alert_status or "",width,font))+6)
  return y
end
function View:showRollerResultAlert(event)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  self:stopRollerAlertPreview()
  event=type(event)=="table" and event or {}
  local roll=type(event.roll)=="table" and event.roll or {}
  local protocol=event.protocol or roll.protocol
  local command=event.acceptance_command or event.accept_command or ((protocol=="creator" or protocol=="arrange") and "done" or "y")
  local instruction="Result held at the game prompt. Review it and manually type "..tostring(command).." to accept, or reroll yourself."
  if protocol=="arrange" and event.placement=="manual" then
    instruction="Result held at the game prompt. Review the pool. Place the pool values yourself first, then manually type "..tostring(command).." to accept, or reroll yourself."
  end
  self.roller_result_lines={"Reason: "..tostring(event.reason or "Target reached"),
    "Score: "..tostring(event.score or event.total or roll.total or "—").." / "..tostring(event.maximum or roll.maximum or Roller.maximumTotal),
    "Confirmed rolls: "..tostring(event.roll_count or event.rolls or event.count or roll.roll or "—"),
    instruction,
    "DGHUD never accepts the result for you. Dismiss / Silence only acknowledges this alert."}
  self.roller_result_alert_visible=true
  self:layoutRollerResultAlert(self.layout or {window_width=1200,window_height=800})
  return true
end
function View:hideRollerResultAlert()
  self.roller_result_alert_visible=false; self.roller_result_lines=nil
  for _,widget in ipairs(self:rollerResultAlertWidgets()) do widget:hide() end
  return true
end
function View:layoutRollerResultAlert(layout)
  local widgets=self:rollerResultAlertWidgets()
  if not self.roller_result_alert_visible then for _,widget in ipairs(widgets) do widget:hide() end; return true end
  local width=math.max(1,tonumber(layout.window_width) or 1200); local height=math.max(1,tonumber(layout.window_height) or 800)
  local margin=math.min(12,math.floor(math.min(width,height)*.025)); local pw=math.min(620,width-margin*2); local ph=math.min(340,height-margin*2)
  local pad=math.min(12,math.floor(pw*.04)); local font=math.max(10,math.min(14,(layout.body_font or 14)-2)); local inner=math.max(1,pw-pad*2)
  local buttonHeight=math.min(34,ph*.24); local buttonY=ph-pad-buttonHeight
  place(self.roller_result_overlay,0,0,"100%","100%"); place(self.roller_result_panel,math.floor((width-pw)/2),math.floor((height-ph)/2),pw,ph); place(self.roller_result_bg,0,0,"100%","100%")
  place(self.roller_result_scroll,pad,pad,inner,math.max(1,buttonY-pad-6))
  local html={}; local textHeight=8; local textWidth=math.max(1,inner-16)
  local titleHeight=rollerTextHeight("AUTOROLLER TARGET HIT",textWidth,font+3)+6
  place(self.roller_result_title,0,0,textWidth,titleHeight); self.roller_result_title:echo(View.withFont("<b>AUTOROLLER TARGET HIT</b>",font+3))
  for _,line in ipairs(self.roller_result_lines or {}) do html[#html+1]=safeText(line); textHeight=textHeight+rollerTextHeight(line,textWidth,font)+math.ceil(font*1.6) end
  place(self.roller_result_text,0,titleHeight+6,textWidth,textHeight); self.roller_result_text:echo(View.withFont(table.concat(html,"<br><br>"),font)); self.roller_result_scroll.content_height=titleHeight+6+textHeight
  place(self.roller_result_dismiss,pad,buttonY,inner,buttonHeight); self.roller_result_dismiss:echo(View.withFont("<center><b>DISMISS / SILENCE</b></center>",font))
  View.raiseCards(widgets); return true
end
function View:layoutRollerSettings(layout)
  local widgets={self.roller_overlay,self.roller_panel,self.roller_bg,self.roller_content,self.roller_title,self.roller_status,self.roller_save,self.roller_cancel,self.roller_arrange_caption,self.roller_minimums_only}; for _,button in pairs(self.roller_arrange_buttons or {}) do widgets[#widgets+1]=button end; for _,entry in pairs(self.roller_fields or {}) do widgets[#widgets+1]=entry.caption; widgets[#widgets+1]=entry.input end; for _,button in pairs(self.roller_toggles or {}) do widgets[#widgets+1]=button end; for _,button in pairs(self.roller_action_buttons or {}) do widgets[#widgets+1]=button end
  widgets[#widgets+1]=self.roller_session_best
  for _,widget in ipairs(self:rollerAlertSettingsWidgets()) do widgets[#widgets+1]=widget end
  if not self.roller_settings_visible then
    self:hideRollInsights()
    for _,widget in ipairs(widgets) do widget:hide() end; return true
  end
  local width=math.max(1,tonumber(layout.window_width) or 1200); local height=math.max(1,tonumber(layout.window_height) or 800); local margin=math.min(18,math.max(6,math.floor(math.min(width,height)*.025)))
  local panelWidth=math.min(820,math.max(1,width-margin*2)); local panelHeight=math.min(650,math.max(1,height-margin*2)); local x=math.floor((width-panelWidth)/2); local y=math.floor((height-panelHeight)/2)
  place(self.roller_overlay,0,0,"100%","100%"); place(self.roller_panel,x,y,panelWidth,panelHeight); place(self.roller_bg,0,0,"100%","100%")
  local font=math.max(10,math.min(14,(layout.body_font or 14)-3)); local header=math.min(math.max(30,font+20),math.max(30,panelHeight*.28)); local buttonHeight=math.max(24,font+14); local footer=panelHeight<220 and buttonHeight+14 or math.max(76,font*4+20)
  if self.roller_insight_request then
    for _,widget in ipairs(widgets) do
      if widget~=self.roller_overlay and widget~=self.roller_panel and widget~=self.roller_bg then widget:hide() end
    end
    View.raiseCards({self.roller_overlay,self.roller_panel,self.roller_bg})
    return self:layoutRollInsights(panelWidth,panelHeight,font)
  end
  local tabWidth=math.min(156,math.floor(panelWidth*.42))
  place(self.roller_title,14,8,panelWidth-34-tabWidth,header-8)
  self.roller_title:echo(View.withFont(panelWidth<440 and "<b>AUTOROLLER</b>" or "<b>AUTOROLLER SETTINGS</b>",font+2))
  place(self.roller_insight_tab,panelWidth-14-tabWidth,3,tabWidth,header-6)
  self.roller_insight_tab:echo(View.withFont("<center><b>ROLL INSIGHTS</b></center>",math.min(font,math.max(9,math.floor(tabWidth/11)))))
  widgets[#widgets+1]=self.roller_insight_tab
  local gap=10; local contentWidth=math.max(1,panelWidth-28); local compact=layout.mode=="compact"; local columns=not compact and panelWidth>=400 and 2 or 1; local columnWidth=columns==2 and (contentWidth-gap)/2 or contentWidth; local contentTop=header; local viewportHeight=math.max(1,panelHeight-header-footer); local rowHeight=42; local modeSectionHeight=compact and 110 or 64
  place(self.roller_content,14,contentTop,contentWidth,viewportHeight)
  local actionGap=6; local actionWidth=(contentWidth-actionGap*2)/3; local actionHeight=math.max(30,font+20)
  for index,key in ipairs({"roller_start","roller_stop","roller_stats"}) do place(self.roller_action_buttons[key],(index-1)*(actionWidth+actionGap),0,actionWidth,actionHeight) end
  place(self.roller_minimums_only,0,actionHeight+6,contentWidth,actionHeight)
  local sessionTop=self:layoutRollerAlertSettings(actionHeight*2+14,math.max(1,contentWidth-16),font,compact)+8
  local sessionHeight=math.max(self.roller_session_height or 0,self:renderRollerSession())
  self.roller_session_height=sessionHeight
  place(self.roller_session_best,0,sessionTop,contentWidth,sessionHeight)
  local modeTop=sessionTop+sessionHeight+10
  modeSectionHeight=modeSectionHeight+modeTop
  local modeGap=6
  if compact then
    local halfWidth=(contentWidth-modeGap)/2
    place(self.roller_arrange_caption,0,modeTop,contentWidth,28)
    place(self.roller_arrange_buttons.manual,0,modeTop+30,halfWidth,34)
    place(self.roller_arrange_buttons.game_auto,halfWidth+modeGap,modeTop+30,halfWidth,34)
    place(self.roller_arrange_buttons.minimums,0,modeTop+70,contentWidth,34)
  else
    place(self.roller_arrange_caption,0,modeTop,contentWidth,22)
    local modeWidth=(contentWidth-modeGap*2)/3
    for index,mode in ipairs(self.roller_arrange_order) do place(self.roller_arrange_buttons[mode],(index-1)*(modeWidth+modeGap),modeTop+24,modeWidth,34) end
  end
  local left={"target_total","hard_stop","max_rolls","reroll_delay","log_folder","master_file","auto_start_on_name","use_min_stats","require_min_stats_to_stop","show_every_roll","logging_enabled","roller_status","roller_show","roller_last","roller_reset","roller_help"}
  local right={"minimum_greats","minimum_good_plus","minimum_fit","STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}
  local function layoutColumn(items,column)
    local cx=(column-1)*(columnWidth+gap)
    for index,key in ipairs(items) do local ry=modeSectionHeight+(index-1)*rowHeight; local field=self.roller_fields[key]
      if field then local captionHeight=math.max(10,math.min(font+5,rowHeight*.42)); place(field.caption,cx,ry,columnWidth,captionHeight); place(field.input,cx,ry+captionHeight,columnWidth,math.max(12,rowHeight-captionHeight-2)); field.input:setStyleSheet("background:#080b0a;border:1px solid "..self.settings.theme.border..";border-radius:3px;color:"..self.settings.theme.text..";font-size:"..font.."px;")
      else local button=self.roller_toggles[key] or self.roller_action_buttons[key]; place(button,cx,ry+2,columnWidth,math.max(16,rowHeight-4)) end
    end
  end
  local contentRows
  if columns==2 then layoutColumn(left,1); layoutColumn(right,2); contentRows=math.max(#left,#right)
  else local combined={}; for _,key in ipairs(left) do combined[#combined+1]=key end; for _,key in ipairs(right) do combined[#combined+1]=key end; layoutColumn(combined,1); contentRows=#combined end
  self.roller_content.content_height=modeSectionHeight+contentRows*rowHeight
  local statusY=panelHeight-footer+5; if panelHeight>=220 then place(self.roller_status,14,statusY,panelWidth-28,math.max(24,font*2+4)) else self.roller_status:hide() end
  local buttonY=panelHeight-buttonHeight-8; local buttonWidth=math.min(130,(panelWidth-38)/2); place(self.roller_cancel,panelWidth-14-buttonWidth*2-10,buttonY,buttonWidth,buttonHeight); place(self.roller_save,panelWidth-14-buttonWidth,buttonY,buttonWidth,buttonHeight); self.roller_cancel:echo(View.withFont("<center><b>CANCEL</b></center>",font)); self.roller_save:echo(View.withFont("<center><b>SAVE</b></center>",font))
  self:renderRollerSettings(false); View.raiseCards(widgets); return true
end
function View:layoutMapSettings(layout)
  return MapPanel.layout(self,layout)
end
function View:updateMapInsights()
  MapPanel.refresh(self,true)
end
function View:layoutHelp(layout)
  if not self.help_visible then
    for _,widget in ipairs({self.help_overlay,self.help_panel,self.help_bg,self.help_title,self.help_copy,self.help_close,self.help_output,self.help_content}) do widget:hide() end
    return true
  end
  local width=math.max(1,tonumber(layout.window_width) or 1200); local height=math.max(1,tonumber(layout.window_height) or 800)
  local margin=layout.mode=="compact" and 12 or math.max(18,layout.panel_padding or 12)
  local panelWidth
  if layout.mode=="compact" then panelWidth=math.max(1,width-margin*2)
  else panelWidth=math.min(780,math.max(360,math.floor((layout.console_width or width)*.72))) end
  panelWidth=math.min(panelWidth,math.max(1,width-margin*2))
  local panelHeight=math.min(layout.mode=="compact" and math.floor(height*.84) or 620,math.max(180,math.floor(height*.72)))
  panelHeight=math.min(panelHeight,math.max(1,height-margin*2))
  local x=math.max(0,math.floor((width-panelWidth)/2)); local y=math.max(0,math.floor((height-panelHeight)/2))
  self.help_font=math.max(11,math.min(15,tonumber(layout.body_font or 16)-3)); layout.help_font=self.help_font
  place(self.help_overlay,0,0,"100%","100%"); place(self.help_panel,x,y,panelWidth,panelHeight); place(self.help_bg,0,0,"100%","100%")
  local closeWidth=math.max(64,math.min(94,math.floor(panelWidth*.22))); local headerHeight=math.max(40,self.help_font+24)
  local copyWidth=math.max(64,math.min(94,math.floor(panelWidth*.22))); place(self.help_title,16,10,panelWidth-closeWidth-copyWidth-50,headerHeight-14); self.help_title:echo(View.withFont("<b>DGHUD COMMAND GUIDE</b>",self.help_font+2))
  place(self.help_copy,panelWidth-closeWidth-copyWidth-18,8,copyWidth,headerHeight-14); self.help_copy:echo(View.withFont("<center><b>COPY</b></center>",self.help_font)); place(self.help_close,panelWidth-closeWidth-12,8,closeWidth,headerHeight-14); self.help_close:echo(View.withFont("<center><b>× CLOSE</b></center>",self.help_font))
  local outputHeight=math.max(1,panelHeight-headerHeight-14); place(self.help_output,12,headerHeight,panelWidth-24,outputHeight)
  local contentWidth=math.max(1,panelWidth-52); local entries=self.help_entries or View.defaultHelpEntries()
  local contentHeight=math.max(outputHeight,#entries*math.ceil(self.help_font*3.8)+20)
  place(self.help_content,8,6,contentWidth,contentHeight); self.help_content:echo(View.helpContent(entries,self.settings.theme,layout))
  View.raiseCards({self.help_overlay,self.help_panel,self.help_bg,self.help_title,self.help_copy,self.help_close,self.help_output,self.help_content})
  return true
end
function View:feedbackWidgets() return {self.feedback_overlay,self.feedback_panel,self.feedback_bg,self.feedback_title,self.feedback_explanation,self.feedback_kind,self.feedback_summary_label,self.feedback_summary,self.feedback_details_label,self.feedback_details,self.feedback_status,self.feedback_send,self.feedback_cancel} end
function View:layoutFeedback(layout)
  local widgets=self:feedbackWidgets(); if not self.feedback_visible then for _,widget in ipairs(widgets) do widget:hide() end; return true end
  local width,height=math.max(1,tonumber(layout.window_width) or 1200),math.max(1,tonumber(layout.window_height) or 800); local margin=layout.mode=="compact" and 8 or 18
  local pw,ph=math.min(700,width-margin*2),math.min(460,height-margin*2); local x=math.max(0,math.floor((width-pw)/2)); local y=math.max(0,math.floor((height-ph)/2)); local font=math.max(10,math.min(14,(layout.body_font or 14)-2))
  place(self.feedback_overlay,0,0,"100%","100%"); place(self.feedback_panel,x,y,pw,ph); place(self.feedback_bg,0,0,"100%","100%")
  place(self.feedback_title,16,10,pw-32,30); place(self.feedback_explanation,16,44,pw-32,76); place(self.feedback_kind,16,124,math.min(190,pw-32),32)
  place(self.feedback_summary_label,16,164,pw-32,22); place(self.feedback_summary,16,187,pw-32,32)
  place(self.feedback_details_label,16,226,pw-32,22); place(self.feedback_details,16,249,pw-32,math.max(32,ph-335))
  local buttonWidth=math.min(140,(pw-42)/2); place(self.feedback_status,16,ph-78,pw-buttonWidth*2-48,60); place(self.feedback_cancel,pw-buttonWidth*2-26,ph-50,buttonWidth,34); place(self.feedback_send,pw-buttonWidth-16,ph-50,buttonWidth,34)
  local style="background:#080b0a;border:1px solid "..self.settings.theme.border..";border-radius:3px;color:"..self.settings.theme.text..";font-size:"..font.."px;"; self.feedback_summary:setStyleSheet(style); self.feedback_details:setStyleSheet(style)
  self:renderFeedback(false); View.raiseCards(widgets); return true
end
function View:supportWidgets() return {self.support_overlay,self.support_panel,self.support_bg,self.support_title,self.support_text,self.support_feedback,self.support_debug,self.support_close,self.support_status} end
function View:layoutSupport(layout)
  local widgets=self:supportWidgets(); if not self.support_visible then for _,widget in ipairs(widgets) do widget:hide() end; return true end
  local width,height=math.max(1,layout.window_width or 1200),math.max(1,layout.window_height or 800); local margin=layout.mode=="compact" and 8 or 18; local pw,ph=math.min(560,width-margin*2),math.min(360,height-margin*2); local x=math.floor((width-pw)/2); local y=math.floor((height-ph)/2); local font=math.max(10,math.min(14,(layout.body_font or 14)-2))
  place(self.support_overlay,0,0,"100%","100%"); place(self.support_panel,x,y,pw,ph); place(self.support_bg,0,0,"100%","100%"); place(self.support_title,16,10,pw-32,32); place(self.support_text,16,50,pw-32,70); place(self.support_feedback,16,126,pw-32,40); place(self.support_debug,16,174,pw-32,40); place(self.support_status,16,222,pw-32,math.max(24,ph-278)); place(self.support_close,pw-126,ph-48,110,34); self:renderSupport(font); View.raiseCards(widgets); return true
end
function View:renderSupport(font) font=font or (self.layout and math.max(10,math.min(14,(self.layout.body_font or 14)-2)) or 11); self.support_title:echo(View.withFont("<b>SUPPORT</b>",font+3)); self.support_text:echo(View.withFont("Send feedback, request a feature, or anonymously submit the latest privacy-safe debug report. No GitHub account or browser is needed.",font)); self.support_feedback:echo(View.withFont("<center><b>FEEDBACK & REQUESTS…</b></center>",font)); self.support_debug:echo(View.withFont("<center><b>SEND LAST DEBUG REPORT</b></center>",font)); self.support_status:echo(View.withFont(safeText(self.support_status_text or "Debug reports exclude chat, room prose, credentials, character names, and command history."),font)); self.support_close:echo(View.withFont("<center><b>CLOSE</b></center>",font)); return true end
function View:showSupport()
  self:hideSkillSettings() self:hideHelp(); self:hideMapSettings(); self:hideMapLibrary(); self:hideRollerSettings(); self:hideChatSettings(); if self.color_settings_visible then self:hideColorSettings() end; self.support_visible=true; self.support_status_text=nil; self:setColorMenuVisible(false); if self.layout then self:layoutSupport(self.layout) end; return true end
function View:hideSupport() self.support_visible=false; if self.layout then self:layoutSupport(self.layout) end; return true end
function View:setSupportStatus(message) self.support_status_text=tostring(message or ""); if self.support_visible then self:renderSupport() end; return true end
function View:setHelpCloseCallback(callback) self.help_close_callback=type(callback)=="function" and callback or nil; return true end
function View:setHelpVisible(visible,entries)
  self.help_visible=visible==true
  if self.help_visible then self:hideSkillSettings(); self:setColorMenuVisible(false); self:hideRollerSettings(); self:hideMapSettings(); self:hideMapLibrary(); self:hideChatSettings(); if self.feedback_visible then self:hideFeedback() end; if self.color_settings_visible then self:hideColorSettings() end; if self.support_visible then self:hideSupport() end end
  if entries~=nil then self.help_entries=type(entries)=="table" and entries or View.defaultHelpEntries() end
  if self.layout then return self:layoutHelp(self.layout) end
  return true
end
function View:showHelp(entries) return self:setHelpVisible(true,entries) end
function View:hideHelp() return self:setHelpVisible(false) end
function View:setMapCenterCallback(callback) self.map_center_callback=type(callback)=="function" and callback or nil; return true end
function View:setColorToggleCallback(callback) self.color_toggle_callback=type(callback)=="function" and callback or nil; return true end
function View:setColorOptionsCallback(callback) self.color_options_callback=type(callback)=="function" and callback or nil; return true end
function View:setOptionsActionCallback(callback) self.options_action_callback=type(callback)=="function" and callback or nil; return true end
function View:setBaseUIStatusCallback(callback) self.base_ui_status_callback=type(callback)=="function" and callback or nil; return true end
function View:setAutoUpdateEnabled(enabled)
  self.auto_update_enabled=enabled==true
  local button=self.option_action_buttons and self.option_action_buttons.auto_update
  if button then
    button.option_text=self.settings.developer_build and "DEVELOPER BUILD: LOCAL UPDATES" or "AUTOMATIC UPDATES: "..(self.auto_update_enabled and "ON" or "OFF")
  end
  if self.color_menu_visible then self:renderColorOptions() end
  return self.auto_update_enabled
end
function View:setBaseUIVisible(enabled,available)
  self.base_ui_visible=enabled==true
  self.base_ui_available=available==true
  local button=self.option_action_buttons and self.option_action_buttons.base_ui_toggle
  if button then button.option_text="MUDLET UI: "..(not self.base_ui_available and "UNAVAILABLE" or (self.base_ui_visible and "ON" or "OFF")) end
  if self.color_menu_visible then self:renderColorOptions() end
  return self.base_ui_visible
end
function View:setDisplayTextSize(name)
  name=tostring(name or "normal"):lower()
  if not ({small=true,normal=true,large=true})[name] then name="normal" end
  self.display_text_size=name
  local button=self.option_action_buttons and self.option_action_buttons.text_size
  if button then button.option_text="HUD TEXT: "..name:upper() end
  if self.color_menu_visible then self:renderColorOptions() end
  return name
end
function View:setMainConsoleAutoWrap(enabled)
  self.main_console_auto_wrap=enabled~=false
  local button=self.option_action_buttons and self.option_action_buttons.auto_main_wrap
  if button then button.option_text="AUTO MAIN WRAP: "..(self.main_console_auto_wrap and "ON" or "OFF") end
  if self.color_menu_visible then self:renderColorOptions() end
  return self.main_console_auto_wrap
end
function View:setMainSkillsEnabled(enabled)
  self.main_skills_enabled=enabled~=false
  local button=self.option_action_buttons and self.option_action_buttons.main_skills
  if button then button.option_text="MAIN SKILLS: "..(self.main_skills_enabled and "ON" or "OFF") end
  if self.color_menu_visible then self:renderColorOptions() end
  return self.main_skills_enabled
end
function View:setMovementButtons(enabled)
  local button=self.option_action_buttons and self.option_action_buttons.movement_buttons
  if button then
    button.option_text="MOVEMENT BUTTONS: "..(enabled and "ON" or "OFF")
    if button.setToolTip then button:setToolTip("Show the compass and GO buttons below the map. Keypad bindings are separate.") end
  end
  if self.color_menu_visible then self:renderColorOptions() end
end
function View:setCombinedSkillsRunes(enabled)
  self.combine_skills_runes=enabled~=false
  self.settings.display=type(self.settings.display)=="table" and self.settings.display or {}
  self.settings.display.combine_skills_runes=self.combine_skills_runes
  local button=self.option_action_buttons and self.option_action_buttons.combine_skills_runes
  if button then
    button.option_text="COMBINED SKILLS / RUNES: "..(self.combine_skills_runes and "ON" or "OFF")
    if button.setToolTip then pcall(button.setToolTip,button,"Share a taller box for Skills, Runes, Spells and Tactical. OFF keeps Skills separate when space allows. Switching tabs sends no game command.") end
  end
  if self.layout then self:applyLayout(self.layout) end
  if self.color_menu_visible then self:renderColorOptions() end
  return self.combine_skills_runes
end
function View:bindSkillsRunesCallbacks()
  for _,button in ipairs({self.skills_runes_tabs.spells,self.right_list_tabs.spells}) do
    if button.setToolTip then button:setToolTip("Prepared spells by corridor. Type info runespells to update the list.") end
  end
  for _,key in ipairs(combinedTabs) do
    local button=self.skills_runes_tabs and self.skills_runes_tabs[key]
    if button then button:setClickCallback(function() return self:selectSkillsRunesTab(key) end) end
  end
  for _,key in ipairs(self.right_list_tab_order) do
    self.right_list_tabs[key]:setClickCallback(function()
      if self.disposed or not self.root then return nil,"HUD view is unavailable." end
      if key~="inventory" and (self.combine_skills_runes~=false or reportTab(key) or reportTab(self.skills_runes_active)) then
        local selected,err=self:selectSkillsRunesTab(key)
        if not selected then return nil,err end
      end
      self.right_list_active=key
      if self.layout then self:applyLayout(self.layout) end
      return key
    end)
  end
  self.tactical_refresh:setClickCallback(function()
    if self.disposed or not self.root or not widgetVisible(self.tactical_output) or not self.options_action_callback then
      return nil,"Tactical refresh unavailable."
    end
    local data=self.last_state and self.last_state.tactical
    if data and data.pending then return nil,"Waiting for tac." end
    self.tactical_refresh_error=nil
    local ok,err=self.options_action_callback("tactical_refresh")
    if not ok then
      self.tactical_refresh_error=tostring(err or "Tactical refresh unavailable."):sub(1,128)
      if self.layout then self:applyLayout(self.layout) end
    end
    return ok,err
  end)
  if self.tactical_refresh.setToolTip then self.tactical_refresh:setToolTip("Request one tac report. Ranks go stale after movement, combat or 30 seconds.") end
  return true
end
function View:setSkillsRunesTab(tab)
  if not sharedTab(tab) then return nil,"Choose Skills, Runes, Spells or Tactical." end
  self.skills_runes_active=tab
  self.settings.display=type(self.settings.display)=="table" and self.settings.display or {}
  self.settings.display.skills_runes_tab=tab
  if reportTab(tab) or reportTab(self.right_list_active) or
      (self.combine_skills_runes~=false and (self.right_lists_presentation=="tabbed" or self.right_lists_presentation=="compact-tabs")) then
    self.right_list_active=tab
  end
  if self.layout then self:applyLayout(self.layout) end
  return tab
end
function View:selectSkillsRunesTab(tab)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  if not sharedTab(tab) then return nil,"Choose Skills, Runes, Spells or Tactical." end
  if self.options_action_callback then
    -- The controller saves first. Never change the active tab on a failed save.
    local saved,err=self.options_action_callback("skills_runes_tab",tab)
    if saved~=tab then return nil,err or "Could not save the selected tab. Try again." end
  end
  return self:setSkillsRunesTab(tab)
end
function View:setMainInputAligned(enabled,reason)
  self.main_input_aligned=enabled==true
  local pauseReason=type(reason)=="string" and reason:gsub("%c"," "):match("^%s*(.-)%s*$") or nil
  self.main_input_alignment_reason=self.main_input_aligned and pauseReason~="" and pauseReason or nil
  local button=self.option_action_buttons and self.option_action_buttons.align_main_input
  if button then
    button.option_text="ALIGN INPUT: "..(self.main_input_aligned and (self.main_input_alignment_reason and "ON (PAUSED)" or "ON") or "OFF")
    if button.setToolTip then pcall(button.setToolTip,button,self.main_input_alignment_reason and ("Input alignment paused: "..safeText(self.main_input_alignment_reason)) or mainInputAlignmentTooltip) end
  end
  if self.color_menu_visible then self:renderColorOptions() end
  return self.main_input_aligned
end
function View:setFeedbackCallback(callback) self.feedback_callback=type(callback)=="function" and callback or nil; return true end
function View:setCopyTextCallback(callback) self.copy_text_callback=type(callback)=="function" and callback or nil; return true end
function View:setMapLibraryActionCallback(callback) self.map_library_action_callback=type(callback)=="function" and callback or nil; return true end
function View:setMapCollectionActionCallback(callback) self.map_collection_action_callback=type(callback)=="function" and callback or nil; return true end
function View:setRollerSettingsCallback(callback) self.roller_settings_callback=type(callback)=="function" and callback or nil; return true end
function View:setKeybindingSettingsCallback(callback) self.keybindings_settings_callback=type(callback)=="function" and callback or nil; return true end
function View:setMapSettingsCallback(callback) self.map_settings_callback=type(callback)=="function" and callback or nil; return true end
function View:setMapSettingsActionCallback(callback) self.map_settings_action_callback=type(callback)=="function" and callback or nil; return true end
function View:selectOptionsAction(action)
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  if self.account_page then return end
  if action=="avoid_falls" and self.options_action_callback then
    local saved=self.options_action_callback("auto_refresh",action)
    if not saved then return nil,"Could not save route settings." end
    self.settings.display.avoid_falls=saved.avoid_falls
    self.option_action_buttons.avoid_falls.option_text="AVOID FALL RISKS: "..(saved.avoid_falls and "ON" or "OFF")
    self:renderColorOptions()
    return true
  end
  if action=="account_info" then return self:showAccountInfo() end
  if action=="list_pins" then
    if self.refresh_page or self.pin_page then return end
    return self:showPinMenu("skills")
  end
  if action=="refresh_settings" then
    if not self.color_menu_visible or self.pin_page then return end
    self.refresh_page=true; self.refresh_save_error=false
    return self:layoutColorMenu(self.layout)
  end
  self:setColorMenuVisible(false)
  if action=="character_insights" then return self:showCharacterInsights() end
  if action=="skill_settings" then return self:showSkillSettings() end
  if action=="command_help" then return self:showHelp() end
  if action=="chat_settings" then return self:showChatSettings() end
  if action=="keybindings_settings" then if self.options_action_callback then local config=self.options_action_callback(action); if type(config)=="table" then return self:showKeybindingSettings(config) end; return config end; return nil,"keybinding settings are unavailable" end
  if action=="color_settings" then return self:showColorSettings() end
  if action=="support" then return self:showSupport() end
  if action=="map_settings" or action=="map_insights" then
    if not self.options_action_callback then return nil,"map settings are unavailable" end
    local config=self.options_action_callback("map_settings")
    if type(config)=="table" then return self:showMapSettings(config,action=="map_insights" and "Insights" or "Map") end
    return config
  end
  if action=="roller_settings" then if self.options_action_callback then local config=self.options_action_callback(action); if type(config)=="table" then return self:showRollerSettings(config) end; return config end; return nil,"autoroller settings are unavailable" end
  if self.options_action_callback then return self.options_action_callback(action) end
  return nil,"options action is unavailable"
end
function View:showColorSettings()
  self:hideSkillSettings() self:hideHelp(); self:hideMapSettings(); self:hideMapLibrary(); self:hideRollerSettings(); self:hideChatSettings(); self:hideKeybindingSettings(); self:hideLatentPsionAlert(); if self.feedback_visible then self:hideFeedback() end; if self.support_visible then self:hideSupport() end; self.color_settings_visible=true; self.color_settings_error=nil; self:setColorMenuVisible(false); if self.layout then self:layoutColorSettings(self.layout) end; return true end
function View:hideColorSettings()
  self.color_settings_visible=false; self.color_style_draft=nil; self.color_style_selected=nil; self.color_style_error=nil; self.color_style_note=nil; self.color_settings_error=nil
  if self.color_settings_page=="editor" then self.color_settings_page="styles" end
  self.custom_highlight_draft=nil; self.custom_highlight_selected=nil; self.custom_highlight_error=nil; self.custom_highlight_message=nil; self.custom_highlight_delete_pending=false; self.custom_highlight_delete.option_text="DELETE"
  if self.color_settings_page=="custom_editor" then self.color_settings_page="custom" end
  for _,widget in ipairs(self:colorSettingsWidgets()) do widget:hide() end
  return true
end
function View:showFeedback()
  self:hideSkillSettings()
  self:hideHelp(); self:hideMapSettings(); self:hideMapLibrary(); self:hideRollerSettings(); self:hideChatSettings(); if self.color_settings_visible then self:hideColorSettings() end; if self.support_visible then self:hideSupport() end; self:setColorMenuVisible(false); self.feedback_draft={kind="feedback"}; self.feedback_visible=true; self.feedback_sending=false; self.feedback_error=nil; self.feedback_result=nil
  if self.feedback_summary.print then self.feedback_summary:print("") end; if self.feedback_details.print then self.feedback_details:print("") end
  if self.layout then self:layoutFeedback(self.layout) end; return true
end
function View:hideFeedback() if self.feedback_sending then return nil,"feedback is being sent" end; self.feedback_visible=false; self.feedback_draft=nil; if self.layout then self:layoutFeedback(self.layout) end; return true end
function View:renderFeedback()
  if not self.feedback_draft then return true end; local font=self.layout and math.max(10,math.min(14,(self.layout.body_font or 14)-2)) or 11; local kind=self.feedback_draft.kind=="request" and "FEATURE REQUEST" or "FEEDBACK"
  self.feedback_title:echo(View.withFont("<b>FEEDBACK & REQUESTS</b>",font+3)); self.feedback_explanation:echo(View.withFont("Tell us what happened or what you would like added. Be as detailed as possible. This submits anonymously to the DGHUD GitHub project; no GitHub account or browser is needed. Do not include passwords or private account information.",font))
  self.feedback_kind:echo(View.withFont("<center><b>TYPE: "..kind.."</b></center>",font)); self.feedback_summary_label:echo(View.withFont("Short summary",font)); self.feedback_details_label:echo(View.withFont("Detailed description",font))
  local status=self.feedback_error and ("<span style='color:"..self.settings.theme.hp.."'><b>"..safeText(self.feedback_error).."</b></span>") or safeText(self.feedback_result or "Click the type button to switch between feedback and a feature request."); self.feedback_status:echo(View.withFont(status,font)); self.feedback_cancel:echo(View.withFont("<center><b>CANCEL</b></center>",font)); self.feedback_send:echo(View.withFont("<center><b>"..(self.feedback_sending and "SENDING…" or "SEND").."</b></center>",font)); return true
end
function View:finishFeedback(result,err)
  self.feedback_sending=false; if err then self.feedback_error="Could not send: "..tostring(err) else self.feedback_error=nil; self.feedback_result="Sent anonymously. Reference: "..tostring(result and (result.report_id or result.number) or "received"); if self.feedback_summary.print then self.feedback_summary:print("") end; if self.feedback_details.print then self.feedback_details:print("") end end; self:renderFeedback(false); return err==nil
end
function View:sendFeedback()
  if self.feedback_sending then return nil,"feedback is already being sent" end; if not self.feedback_callback then self.feedback_error="Feedback service is unavailable"; self:renderFeedback(false); return nil,self.feedback_error end
  local payload={kind=self.feedback_draft and self.feedback_draft.kind or "feedback",summary=self.feedback_summary.getText and self.feedback_summary:getText() or "",details=self.feedback_details.getText and self.feedback_details:getText() or ""}
  self.feedback_sending=true; self.feedback_error=nil; self:renderFeedback(false); local called,ok,err=pcall(self.feedback_callback,payload,function(result,sendErr) self:finishFeedback(result,sendErr) end); if not called then err=tostring(ok); ok=nil end; if not ok then self.feedback_sending=false; self.feedback_error=err or "Could not start upload"; self:renderFeedback(false); return nil,self.feedback_error end; return true
end
function View:showMapLibrary()
  self:hideSkillSettings()
  self:hideMapSettings(); self.map_library_visible=true; self:setColorMenuVisible(false); self:hideHelp(); self:hideRollerSettings(); if self.feedback_visible then self:hideFeedback() end; if self.color_settings_visible then self:hideColorSettings() end; if self.support_visible then self:hideSupport() end; if self.layout then self:layoutMapLibrary(self.layout) end; return true
end
function View:hideMapLibrary() self.map_library_visible=false; if self.layout then self:layoutMapLibrary(self.layout) end; return true end
function View:layoutMapLibrary(layout)
  local widgets={self.map_library_overlay,self.map_library_panel,self.map_library_bg,self.map_library_title,self.map_library_copy,self.map_library_search_label,self.map_library_search,self.map_library_list,self.map_collection_list,self.map_library_copy_button,self.map_library_close}; for _,group in ipairs({self.map_library_filters,self.map_library_modes,self.map_library_actions,self.map_collection_actions,self.map_library_download_actions}) do for _,button in pairs(group or {}) do widgets[#widgets+1]=button end end; for _,row in ipairs(self.map_library_rows or {}) do widgets[#widgets+1]=row end; for _,row in ipairs(self.map_collection_rows or {}) do widgets[#widgets+1]=row end
  if not self.map_library_visible then for _,widget in ipairs(widgets) do widget:hide() end; return true end
  local width,height=math.max(1,tonumber(layout.window_width) or 1200),math.max(1,tonumber(layout.window_height) or 800); local margin=layout.mode=="compact" and 8 or 18
  local panelWidth=math.min(760,math.max(1,width-margin*2)); local panelHeight=math.min(560,math.max(1,height-margin*2)); local x=math.floor((width-panelWidth)/2); local y=math.floor((height-panelHeight)/2); local font=math.max(10,math.min(15,(layout.body_font or 16)-2))
  place(self.map_library_overlay,0,0,"100%","100%"); place(self.map_library_panel,x,y,panelWidth,panelHeight); place(self.map_library_bg,0,0,"100%","100%")
  local closeWidth=math.min(92,math.max(58,math.floor(panelWidth*.2))); local copyWidth=math.min(92,math.max(58,math.floor(panelWidth*.2))); place(self.map_library_title,16,10,panelWidth-closeWidth-copyWidth-48,34); place(self.map_library_copy_button,panelWidth-closeWidth-copyWidth-18,8,copyWidth,30); place(self.map_library_close,panelWidth-closeWidth-12,8,closeWidth,30)
  self.map_library_title:echo(View.withFont("<b>MAP LIBRARY</b>",font+2)); self.map_library_copy_button:echo(View.withFont("<center><b>COPY</b></center>",font)); self.map_library_close:echo(View.withFont("<center><b>× CLOSE</b></center>",font))
  local tabTop=44; local tabGap=6; local tabWidth=(panelWidth-36-tabGap)/2
  for index,key in ipairs(self.map_library_mode_order) do local button=self.map_library_modes[key]; local active=self.map_library_mode==key; button:setStyleSheet("background:"..(active and "#193024" or "#111512")..";border:1px solid "..(active and self.settings.theme.jade or self.settings.theme.border)..";border-radius:4px;color:"..(active and self.settings.theme.jade or self.settings.theme.muted)..";font-weight:700;"); button:echo(View.withFont("<center><b>"..button.option_text.."</b></center>",font)); place(button,18+(index-1)*(tabWidth+tabGap),tabTop,tabWidth,28) end
  place(self.map_library_copy,18,76,panelWidth-36,50); self.map_library_copy:echo(View.withFont(safeText(self.map_library_status or "Map library ready."),font))
  local libraryMode=self.map_library_mode=="library" or self.map_library_import_pending
  local searchTop=126; place(self.map_library_search_label,18,searchTop,64,28); self.map_library_search_label:echo(View.withFont(libraryMode and "<b>SEARCH</b>" or "<b>NAME</b>",font)); place(self.map_library_search,82,searchTop,panelWidth-100,28); if self.map_library_search.setStyleSheet then self.map_library_search:setStyleSheet("background:#080b0a;color:"..self.settings.theme.text..";border:1px solid "..self.settings.theme.border..";") end
  local filterTop=158; local filterGap=4; local filterWidth=(panelWidth-36-filterGap*3)/4
  for index,key in ipairs(self.map_library_filter_order) do local button=self.map_library_filters[key]; if libraryMode then local active=self.map_library_filter==key; button:setStyleSheet("background:"..(active and "#193024" or "#111512")..";border:1px solid "..(active and self.settings.theme.jade or self.settings.theme.border)..";border-radius:4px;color:"..(active and self.settings.theme.jade or self.settings.theme.muted)..";font-weight:700;"); button:echo(View.withFont("<center>"..button.option_text.."</center>",math.max(9,font-1))); place(button,18+(index-1)*(filterWidth+filterGap),filterTop,filterWidth,26) else button:hide() end end
  for _,group in ipairs({self.map_library_actions,self.map_collection_actions,self.map_library_download_actions}) do for _,button in pairs(group or {}) do button:hide() end end
  local actionOrder,actionSource
  if self.map_library_import_pending then actionOrder={"keep","replace","skip","confirm","cancel","report"}; actionSource=self.map_library_actions
  elseif libraryMode then actionOrder={"browse","download_new","merge_current","replace_current","update_collection","upload_my_version","report"}; actionSource={browse=self.map_library_actions.browse,report=self.map_library_actions.report,download_new=self.map_library_download_actions.download_new,merge_current=self.map_library_download_actions.merge_current,replace_current=self.map_library_download_actions.replace_current,update_collection=self.map_library_download_actions.update_collection,upload_my_version=self.map_library_download_actions.upload_my_version}
  else actionOrder=self.map_collection_action_order; actionSource=self.map_collection_actions end
  local gap=6; local columns=panelWidth<430 and 1 or 2; local buttonHeight=math.max(28,font+14); local actionRows=math.ceil(#actionOrder/columns); local top=panelHeight-actionRows*(buttonHeight+gap)-12; local listTop=188; local activeList=libraryMode and self.map_library_list or self.map_collection_list; local inactiveList=libraryMode and self.map_collection_list or self.map_library_list; inactiveList:hide(); place(activeList,18,listTop,panelWidth-36,math.max(1,top-listTop-8)); local rowHeight=math.max(48,font*3+10)
  for index,row in ipairs(self.map_library_rows or {}) do place(row,0,(index-1)*(rowHeight+4),panelWidth-58,rowHeight) end; self.map_library_list.content_height=math.max(1,#(self.map_library_rows or {})*(rowHeight+4))
  for index,row in ipairs(self.map_collection_rows or {}) do place(row,0,(index-1)*(rowHeight+4),panelWidth-58,rowHeight) end; self.map_collection_list.content_height=math.max(1,#(self.map_collection_rows or {})*(rowHeight+4))
  local buttonWidth=(panelWidth-36-gap*(columns-1))/columns
  for index,key in ipairs(actionOrder) do local column=(index-1)%columns; local row=math.floor((index-1)/columns); local button=actionSource[key]; place(button,18+column*(buttonWidth+gap),top+row*(buttonHeight+gap),buttonWidth,buttonHeight); local warning=(key=="replace_collection" and self.map_collection_replace_pending) or (key=="replace_current" and self.map_library_replace_pending); local text=button.option_text; if self.map_library_combine_pending then text=({keep="CURRENT MAP WINS",replace="DOWNLOADED MAP WINS",skip="SKIP COLLISIONS",confirm="CREATE COMBINED MAP"})[key] or text end; button:setStyleSheet(warning and "background:#4b1111;border:2px solid #ff6860;border-radius:5px;color:#fff;font-weight:700;" or "background:#17231c;border:1px solid "..self.settings.theme.border..";border-radius:5px;color:"..self.settings.theme.jade..";font-weight:700;"); button:echo(View.withFont("<center><b>"..(warning and "WARNING: CLICK AGAIN TO REPLACE" or text).."</b></center>",font)) end
  View.raiseCards(widgets); return true
end
function View:setMapLibraryCatalog(entries,status)
  self.map_library_catalog=entries or {}; self.map_library_selected=nil; self.map_library_status=status or (#self.map_library_catalog==0 and "No community maps have been published yet." or "Search by map, area, subarea, or creator. Press Enter to search.")
  return self:refreshMapLibraryRows()
end
function View:setMapLibraryMode(mode)
  if mode~="collections" and mode~="library" then return nil,"unknown map library mode" end
  self.map_library_mode=mode; self.map_collection_replace_pending=false
  self.map_library_status=mode=="collections" and (#self.map_collections==0 and "No map collections are available yet." or "Choose one of your maps, then choose what you want to do.") or "Find complete maps or smaller area sets shared by other players."
  if self.layout then self:layoutMapLibrary(self.layout) end; return true
end
function View:setMapCollections(collections,status)
  for _,row in ipairs(self.map_collection_rows or {}) do if row.delete then pcall(row.delete,row) else row:hide() end end
  self.map_collection_rows={}; self.map_collections={}; self.map_collection_selected=nil; self.map_collection_replace_pending=false
  for _,source in ipairs(type(collections)=="table" and collections or {}) do
    local item={id=source.id,name=tostring(source.name or "Unnamed Map"),creator=tostring(source.creator or source.author or "You"),area_count=math.max(0,tonumber(source.area_count) or #(source.areas or {})),room_count=math.max(0,tonumber(source.room_count) or 0),active=source.active==true,editable=source.editable~=false,update_available=source.update_available==true,version=source.version}
    self.map_collections[#self.map_collections+1]=item; local index=#self.map_collections
    local row=label("DGHUD.MapLibrary.CollectionRow."..index,self.map_collection_list,"background:#111814;border:1px solid "..self.settings.theme.border..";border-radius:4px;color:"..self.settings.theme.text..";",self.geyser)
    row:setClickCallback(function() self.map_collection_selected=index; self.map_collection_replace_pending=false; self.map_library_status=item.name.." — "..item.area_count.." areas, "..item.room_count.." rooms"; if self.layout then self:layoutMapLibrary(self.layout) end; return true end)
    local state=item.active and "ACTIVE" or (item.update_available and "UPDATE AVAILABLE" or (item.editable and "EDITABLE COPY" or "READ ONLY")); row:echo(View.withFont("<span style='color:"..self.settings.theme.jade.."'><b>"..state.."</b></span> &nbsp; <b>"..safeText(item.name).."</b><br>"..safeText(item.area_count).." areas · "..safeText(item.room_count).." rooms · by "..safeText(item.creator),11)); self.map_collection_rows[index]=row
  end
  self.map_library_status=status or (#self.map_collections==0 and "No map collections are available yet." or "Choose one of your maps, then choose what you want to do.")
  if self.layout then self:layoutMapLibrary(self.layout) end; return true
end
function View:selectedMapCollection() return self.map_collection_selected and self.map_collections[self.map_collection_selected] or nil end
function View:selectMapLibraryDownloadAction(action)
  local entry=self:selectedMapLibraryEntry(); if not entry then self.map_library_status="Choose a shared map first."; if self.layout then self:layoutMapLibrary(self.layout) end; return nil,"select a shared map first" end
  if action=="replace_current" and not self.map_library_replace_pending then self.map_library_replace_pending=true; self.map_library_status="WARNING: This replaces every room in the active map. A backup will be made first. Click the red button again to continue."; if self.layout then self:layoutMapLibrary(self.layout) end; return nil,"replace confirmation required" end
  self.map_library_replace_pending=false; if self.map_library_action_callback then return self.map_library_action_callback(action,entry) end; return nil,"map library action is not connected"
end
function View:selectMapCollectionAction(action)
  local selected=self:selectedMapCollection(); if not selected then self.map_library_status="Choose one of your maps first."; if self.layout then self:layoutMapLibrary(self.layout) end; return nil,"select a map collection first" end
  if action=="replace_collection" and not self.map_collection_replace_pending then self.map_collection_replace_pending=true; self.map_library_status="WARNING: Replacing can discard changes in this copy. Click the red button again only if you want to continue."; if self.layout then self:layoutMapLibrary(self.layout) end; return nil,"replace confirmation required" end
  self.map_collection_replace_pending=false
  if self.map_collection_action_callback then return self.map_collection_action_callback(action,selected,self.map_collection_name) end
  return nil,"map collection action is not connected"
end
function View:refreshMapLibraryRows()
  for _,row in ipairs(self.map_library_rows or {}) do if row.delete then pcall(row.delete,row) else row:hide() end end; self.map_library_rows={}; self.map_library_visible_catalog=MapCatalog.filterEntries(self.map_library_catalog,self.map_library_query,self.map_library_filter); self.map_library_selected=nil
  for index,entry in ipairs(self.map_library_visible_catalog) do local row=label("DGHUD.MapLibrary.Row."..index,self.map_library_list,"background:#111814;border:1px solid "..self.settings.theme.border..";border-radius:4px;color:"..self.settings.theme.text..";",self.geyser); row:setClickCallback(function() self.map_library_selected=index; self.map_library_status=entry.name.." by "..entry.author.." — "..entry.room_count.." rooms; "..table.concat(entry.areas or {},", "); if self.layout then self:layoutMapLibrary(self.layout) end; return true end); local scope=MapCatalog.scopeLabel(entry):upper(); row:echo(View.withFont("<span style='color:"..self.settings.theme.jade.."'><b>"..scope.."</b></span> &nbsp; <b>"..safeText(entry.name).."</b><br>by "..safeText(entry.author or entry.publisher).." · "..safeText(entry.room_count).." rooms · "..safeText(table.concat(entry.areas or {},", ")),11)); self.map_library_rows[index]=row end
  if #self.map_library_visible_catalog==0 and #self.map_library_catalog>0 then self.map_library_status="No shared maps match this search and filter." end
  if self.layout then self:layoutMapLibrary(self.layout) end; return true
end
function View:setMapLibrarySearch(query) self.map_library_query=tostring(query or ""):gsub("^%s+",""):gsub("%s+$",""); return self:refreshMapLibraryRows() end
function View:setMapLibraryFilter(scope) if scope~="all" and scope~="full_map" and scope~="area" and scope~="subarea" then return nil,"unknown map library filter" end; self.map_library_filter=scope; return self:refreshMapLibraryRows() end
function View:selectedMapLibraryEntry() return self.map_library_selected and self.map_library_visible_catalog[self.map_library_selected] or nil end
function View:setMapLibraryImportPending(value,combine) self.map_library_import_pending=value==true; self.map_library_combine_pending=self.map_library_import_pending and combine==true; if self.layout then self:layoutMapLibrary(self.layout) end; return true end
function View:setColorMenuVisible(visible)
  if self.account_page then self:hideAccountInfo() end
  self.pin_page=nil
  self.refresh_page=false; self.refresh_save_error=false
  self.color_menu_visible=visible==true
  if self.color_menu_visible then self:hideSkillSettings(); self:hideCharacterInsights() end
  if self.color_menu_visible and self.color_settings_visible then self:hideColorSettings() end
  if self.color_menu_visible and self.roller_settings_visible then self:hideRollerSettings() end
  if self.layout then return self:layoutColorMenu(self.layout) end
  return true
end
function View:renderColorOptions()
  local t=self.settings.theme; local font=self.layout and self.layout.color_toggle_font or 11
  for key,button in pairs(self.color_option_buttons or {}) do
    local enabled=self.color_options[key]~=false; local color=enabled and t.jade or t.muted
    button:setStyleSheet("background:"..(enabled and "#17231c" or "#111512")..";border:1px solid "..(enabled and "#385044" or t.border)..";border-radius:4px;color:"..color..";font-weight:700;")
    button:echo(View.withFont("<center>"..button.option_text.." &nbsp; <b>"..(enabled and "ON" or "OFF").."</b></center>",font))
  end
  local menuFont=math.min(13,font)
  for _,button in pairs(self.option_action_buttons or {}) do
    local text,lines=menuText(button.option_text,self.option_inner or 276,menuFont)
    button.option_lines=lines
    button:setStyleSheet("background:#151d18;border:1px solid "..t.border..";border-radius:4px;color:"..t.accent..";font-weight:700;")
    button:echo(View.withFont("<center>"..text.."</center>",menuFont))
  end
  return true
end
function View:showRollerSettings(config)
  if self.character_insights_visible then self:hideCharacterInsights() end
  if self.assign_notice then self.assign_notice:hide() end
  if self.roller_insight_request then self:hideRollInsights() end
  if self.disposed or not self.root then return nil,"HUD view is unavailable." end
  self:stopRollerAlertPreview()
  config=type(config)=="table" and config or {}
  local alerts,alertError=RollerAudio.validate(config.alerts)
  if not alerts then return nil,alertError end
  self:hideSkillSettings()
  self.roller_session_height=nil
  self:hideHelp(); self:hideMapSettings(); self:hideMapLibrary(); self:hideChatSettings(); if self.feedback_visible then self:hideFeedback() end; if self.color_settings_visible then self:hideColorSettings() end; if self.support_visible then self:hideSupport() end; self.roller_draft=viewCopy(config); self.roller_draft.alerts=viewCopy(alerts); self.roller_draft.min_stats=viewCopy(self.roller_draft.min_stats or {}); if not ({manual=true,game_auto=true,minimums=true})[self.roller_draft.arrange_mode] then self.roller_draft.arrange_mode="manual" end; self.roller_settings_visible=true; self:setColorMenuVisible(false); self.roller_error=nil; self.roller_alert_status=nil; self:renderRollerSettings(true); if self.layout then self:layoutRollerSettings(self.layout) end; return true
end
function View:showMapSettings(config,tab)
  self:hideSkillSettings()
  self:hideHelp(); self:hideRollerSettings(); self:hideMapLibrary(); self:hideChatSettings(); if self.feedback_visible then self:hideFeedback() end; if self.color_settings_visible then self:hideColorSettings() end; if self.support_visible then self:hideSupport() end; self.map_settings_draft=viewCopy(config or {}); local t=self.map_settings_draft.transition_submaps or {}; for _,key in ipairs({"gate","portal","door","arch","path","other"}) do self.map_settings_draft[key]=t[key]==true end
  self.map_settings_visible=true
  self.map_settings_status_text=nil
  MapPanel.open(self,tab)
  self:setColorMenuVisible(false); self.map_settings_error=nil; self:renderMapSettings(true); if self.layout then self:layoutMapSettings(self.layout) end; return true
end
function View:hideMapSettings() self.map_settings_visible=false; self.map_settings_draft=nil; self.map_settings_error=nil; if self.layout then self:layoutMapSettings(self.layout) end; return true end
function View:renderMapSettings(populate)
  if not self.map_settings_draft then return true end; local t=self.settings.theme; local font=self.layout and math.max(10,(self.layout.body_font or 14)-3) or 11
  for _,key in ipairs(self.map_settings_field_order) do local f=self.map_settings_fields[key]; local value=self.map_settings_draft[key]; if key=="height_percent" then value=(tonumber(value) or .4)*100 end; f.caption:echo(View.withFont(f.label,font)); if populate and f.input.print then f.input:print(tostring(value or "")) end end
  for _,key in ipairs(self.map_settings_toggle_order) do local enabled=self.map_settings_draft[key]==true; local b=self.map_settings_toggles[key]; b:setStyleSheet("background:"..(enabled and "#193024" or "#111512")..";border:1px solid "..(enabled and t.jade or t.border)..";border-radius:4px;color:"..(enabled and t.jade or t.muted)..";font-weight:700;"); b:echo(View.withFont("<center>"..b.option_text.." &nbsp; <b>"..(enabled and "ON" or "OFF").."</b></center>",font)) end
  if populate then if self.map_settings_area_name.print then self.map_settings_area_name:print(tostring(self.map_settings_draft.current_area_name or "")) end; if self.map_settings_subarea_name.print then self.map_settings_subarea_name:print(tostring(self.map_settings_draft.current_subarea_name or "")) end end
  self.map_settings_rename_area:echo(View.withFont("<center><b>Rename area</b></center>",font)); self.map_settings_rename_subarea:echo(View.withFont("<center><b>Rename subarea</b></center>",font))
  self.map_settings_library:echo(View.withFont("<center><b>MAP LIBRARY…</b></center>",font)); self.map_settings_clear_current:echo(View.withFont("<center><b>Delete current map…</b></center>",font)); self.map_settings_clear_all:echo(View.withFont("<center><b>"..(self.map_clear_pending and "Confirm clear all" or "Clear all maps…").."</b></center>",font))
  local hint=self.map_ui.tab=="Insights" and "★ Pin for Large Map   ·   Click a room to preview   ·   — No confirmed route"
    or self.map_ui.tab=="Tools" and "New submaps apply only to newly discovered destinations."
    or "Solid: directions. Dotted: special exits."
  self.map_settings_status:echo(View.withFont(self.map_settings_error and ("<span style='color:"..t.hp.."'><b>"..safeText(self.map_settings_error).."</b></span>") or safeText(self.map_settings_status_text or hint),font)); return true
end
function View:mapSettingsValues()
  local values={transition_submaps={}}; for _,key in ipairs(self.map_settings_field_order) do local f=self.map_settings_fields[key]; values[key]=f.input.getText and f.input:getText() or "" end; values.height_percent=(tonumber(values.height_percent) or 0)/100; values.enabled=self.map_settings_draft.enabled~=false; for _,key in ipairs({"gate","portal","door","arch","path","other"}) do values.transition_submaps[key]=self.map_settings_draft[key]==true end; return values
end
function View:saveMapSettings()
  if not self.map_settings_callback then return nil,"map settings callback is unavailable" end
  for _,entry in ipairs({{"rename_area",self.map_settings_area_name,"current_area_name"},{"rename_subarea",self.map_settings_subarea_name,"current_subarea_name"}}) do
    local value=entry[2].getText and entry[2]:getText() or ""; value=tostring(value):match("^%s*(.-)%s*$")
    if value~="" and value~=tostring(self.map_settings_draft[entry[3]] or "") then
      if not self.map_settings_action_callback then self.map_settings_error="map naming is unavailable"; self:renderMapSettings(false); return nil,self.map_settings_error end
      local named,nameErr=self.map_settings_action_callback(entry[1],value)
      if not named then self.map_settings_error=nameErr; self:renderMapSettings(false); return nil,nameErr end
      self.map_settings_draft[entry[3]]=named
    end
  end
  local called,ok,err,config=pcall(self.map_settings_callback,self:mapSettingsValues()); if not called then err="Could not save mapper settings: "..tostring(ok); ok=nil end; if not ok then self.map_settings_error=err; self:renderMapSettings(false); return nil,err end; if type(config)=="table" then self:setColorOptions({mapper=config.enabled~=false}) end
  self:hideMapSettings(); return true,config
end
function View:hideRollerSettings()
  self:hideRollInsights()
  self:stopRollerAlertPreview()
  self.roller_settings_visible=false; self.roller_draft=nil; self.roller_error=nil; self.roller_alert_status=nil
  if self.layout then
    self:layoutRollerSettings(self.layout)
    if self.assign_notice_text then self:layoutCharacterInsights(self.layout) end
  end
  return true
end
function View:applyRollerMinimumsOnlyPreset()
  if self.disposed or not self.root or not self.roller_settings_visible or not self.roller_draft then return nil,"Autoroller settings are unavailable." end
  for key,value in pairs(Roller.minimumsOnlyPreset()) do
    if value=="off" then self.roller_draft[key]=nil else self.roller_draft[key]=value end
    local field=self.roller_fields[key]
    if field and field.input.print then field.input:print(tostring(value)) end
  end
  -- Repopulating the form would discard unsaved minimums, alerts and log edits.
  self.roller_error=nil
  self:renderRollerSettings(false)
  self.roller_status:echo(View.withFont("MINIMUMS ONLY draft. SAVE to apply.",self.layout and math.max(10,(self.layout.body_font or 14)-3) or 11))
  return true
end
function View:renderRollerSettings(populate)
  self:renderRollerSession()
  if not self.roller_draft then return true end; local t=self.settings.theme; local font=self.layout and math.max(10,(self.layout.body_font or 14)-3) or 11
  self:renderRollerAlertSettings(populate)
  self.roller_minimums_only:setStyleSheet("background:#193024;border:1px solid "..t.jade..";border-radius:4px;color:"..t.jade..";font-weight:700;")
  self.roller_minimums_only:echo(View.withFont("<center><b>MINIMUMS ONLY (DRAFT)</b></center>",font))
  for _,key in ipairs(self.roller_field_order) do local field=self.roller_fields[key]; local value=key:match("^[A-Z]+$") and (self.roller_draft.min_stats or {})[key] or self.roller_draft[key]; if value==nil then value="off" end; field.caption:echo(View.withFont(field.label,font)); if populate and field.input.print then field.input:print(tostring(value)) end end
  for _,key in ipairs(self.roller_toggle_order) do local enabled=self.roller_draft[key]==true; local button=self.roller_toggles[key]; button:setStyleSheet("background:"..(enabled and "#193024" or "#111512")..";border:1px solid "..(enabled and t.jade or t.border)..";border-radius:4px;color:"..(enabled and t.jade or t.muted)..";font-weight:700;"); button:echo(View.withFont("<center>"..button.option_text.." &nbsp; <b>"..(enabled and "ON" or "OFF").."</b></center>",font)) end
  local mode=self.roller_draft.arrange_mode or "manual"; self.roller_arrange_caption:echo(View.withFont("<b>WHEN A ROLL-AND-ARRANGE POOL QUALIFIES</b> &nbsp; (DGHUD never sends done)",font)); for _,key in ipairs(self.roller_arrange_order) do local selected=key==mode; local button=self.roller_arrange_buttons[key]; button:setStyleSheet("background:"..(selected and "#193024" or "#111512")..";border:1px solid "..(selected and t.jade or t.border)..";border-radius:4px;color:"..(selected and t.jade or t.muted)..";font-weight:700;"); button:echo(View.withFont("<center><b>"..button.option_text.."</b></center>",font)) end
  for _,key in ipairs(self.roller_action_order or {}) do local button=self.roller_action_buttons[key]; button:setStyleSheet("background:#151d18;border:1px solid "..t.border..";border-radius:4px;color:"..t.accent..";font-weight:700;"); button:echo(View.withFont("<center><b>"..button.option_text.."</b></center>",font)) end
  local note
  if self.roller_draft.auto_start_on_name~=true then note="Auto-start is OFF. Use START ROLLER or rr start at the rolling screen."
  elseif mode=="minimums" and self.roller_draft.use_min_stats~=true then note="Minimums are disabled; this choice will behave like Game Auto."
  else note="Ranks: "..Roller.rankLegend end
  self.roller_status:echo(View.withFont(self.roller_error and ("<span style='color:"..t.hp.."'><b>"..safeText(self.roller_error).."</b></span>") or note,font))
  return true
end
function View:rollerSettingsValues()
  local alerts,err=self:rollerAlertValues(); if not alerts then return nil,err end
  local values={alerts=viewCopy(alerts),min_stats={},arrange_mode=self.roller_draft.arrange_mode or "manual"}; for _,key in ipairs(self.roller_field_order) do local field=self.roller_fields[key]; local value=field.input.getText and field.input:getText() or ""; if key:match("^[A-Z]+$") then values.min_stats[key]=value else values[key]=value end end
  for _,key in ipairs(self.roller_toggle_order) do values[key]=self.roller_draft[key]==true end
  if values.use_min_stats and values.arrange_mode=="minimums" then
    local any=false
    for _,raw in pairs(values.min_stats) do local value=tonumber(raw); if value and value>=1 and value<=Roller.maximumRank and value==math.floor(value) then any=true; break end end
    if not any then return nil,"Set at least one stat minimum (1-"..Roller.maximumRank.."), then SAVE." end
  end
  return values
end
function View:saveRollerSettings()
  if self.disposed or not self.root or not self.roller_settings_visible or not self.roller_draft then return nil,"Autoroller settings are unavailable." end
  if not self.roller_settings_callback then self.roller_error="Save callback is unavailable"; self:renderRollerSettings(false); return nil,self.roller_error end
  local values,validationError=self:rollerSettingsValues()
  if not values then self.roller_error=validationError; self:setRollerAlertStatus(validationError); return nil,validationError end
  local called,ok,err,config=pcall(self.roller_settings_callback,values)
  if not called then err=tostring(ok); ok=nil end
  if not ok then self.roller_error=err or "Could not save settings"; self:renderRollerSettings(false); return nil,self.roller_error end
  self:hideRollerSettings(); return true,config
end
function View:setColorOptions(options)
  options=type(options)=="table" and options or {}
  for _,key in ipairs(self.color_option_order) do if options[key]~=nil then self.color_options[key]=options[key]~=false end end
  self.color_enabled=self.color_options.enabled~=false; self:setColorEnabled(self.color_enabled); self:renderColorOptions(); return true
end
function View:selectColorOption(key)
  if not self.color_option_buttons[key] then return nil,"unknown color option" end
  local wanted=not (self.color_options[key]~=false); local ok,result,err
  if key=="enabled" and self.color_toggle_callback then ok,result,err=pcall(self.color_toggle_callback,wanted)
  elseif self.color_options_callback then ok,result,err=pcall(self.color_options_callback,key,wanted) end
  if not ok or type(result)~="boolean" then
    self.color_settings_error=tostring((ok and err) or (ok==false and result) or "Color settings could not be saved.")
    if self.layout then self:layoutColorSettings(self.layout) end
    return nil,self.color_settings_error
  end
  wanted=result; self.color_settings_error=nil
  self.color_options[key]=wanted; if key=="enabled" then self:setColorEnabled(wanted) else self:renderColorOptions() end
  if (key=="damage" or key=="danger") and self.last_state then self:renderRunes(self.last_state) end
  self:setColorMenuVisible(false); if self.layout then self:layoutColorSettings(self.layout) end; return wanted
end
-- Reuse the player's saved critical and warning styles. Text labels also
-- distinguish these counts with all highlighting turned off.
local function runeWarningStyle(view,key)
  local style=view.color_style_saved[key]
  if not view.color_enabled or not view.color_options[key] or not style.enabled then return "" end
  return "color:"..style.foreground..";"..(style.background and "background-color:"..style.background..";" or "")
    ..(style.bold and "font-weight:bold;" or "")..(style.underline and "text-decoration:underline;" or "")
end
function View:setColorEnabled(enabled)
  self.color_enabled=enabled~=false
  self.color_options.enabled=self.color_enabled
  local t=self.settings.theme; local color=self.color_enabled and t.jade or t.muted
  self.color_toggle:setStyleSheet("background:"..(self.color_enabled and "#17231c" or "#111512")..";border:1px solid "..color..";border-radius:4px;color:"..color..";font-weight:700;")
  local font=self.layout and self.layout.color_toggle_font or 11
  self.color_toggle:echo(View.withFont("<center><b>OPTIONS ▾</b></center>",font)); self:renderColorOptions()
  if self.last_state and self.runes_signature and
      (self.runes_empty_style~=runeWarningStyle(self,"damage") or self.runes_low_style~=runeWarningStyle(self,"danger")) then
    self:renderRunes(self.last_state)
  end
  return true
end
function View:setMapZoomCallback(callback) self.map_zoom_callback=type(callback)=="function" and callback or nil; return true end
function View:setMapClearAllCallback(callback) self.map_clear_all_callback=type(callback)=="function" and callback or nil; return true end
function View:setMapClearPending(pending)
  self.map_clear_pending=pending==true
  local font=self.layout and self.layout.lower_utility_font or 12
  local caption=self.map_settings_compact_caption and "⚙" or "MAP SETTINGS"
  self.map_clear_all:echo(View.withFont("<center><b>"..caption.."</b></center>",font))
  if self.map_settings_draft then self:renderMapSettings(false) end
  return true
end
function View:centerMap(roomID)
  if not self.map_center_callback then return nil,"map center callback is unavailable" end
  return self.map_center_callback(roomID)
end
function View:renderNavigation(exits)
  if not self.layout or not self.layout.show_room_compass then return end
  self.compass_center:echo("<center>◆</center>")
  local t=self.settings.theme; self.exit_available=Navigation.availability(exits)
  for _,entry in ipairs(self.direction_buttons) do local active=self.exit_available[entry.direction.key]; entry.label:setStyleSheet("background:"..(active and "#193024" or "rgba(16,23,19,0.28)")..";border:1px solid "..(active and "#5d9b71" or "#273029")..";border-radius:5px;color:"..(active and "#b8efc2" or "#536058")..";font-weight:700;"); entry.label:echo(View.withFont("<center><b>"..entry.direction.label.."</b></center>",self.layout.lower_compass_font)) end
  for _,entry in ipairs(self.utility_buttons) do entry.label:setStyleSheet("background:#17231c;border:1px solid #385044;border-radius:5px;color:"..t.jade..";font-weight:700;"); entry.label:echo(View.withFont("<center><b>"..entry.utility.label.."</b></center>",self.layout.lower_utility_font)) end
end
function View:updateRoundtime(remaining,total)
  local prefix=self.combat_cue and "RT " or "Roundtime  "
  local suffix=self.combat_cue and ("  "..self.combat_cue) or ""
  remaining=tonumber(remaining) or 0; if remaining<0 then remaining=0 end
  if remaining<=0 then
    self.roundtime_remaining=0; self.roundtime_total=1; self.roundtime_bar:setValue(0,1,prefix.."READY"..suffix)
  else
    total=tonumber(total)
    if not total or total<=0 then total=math.max(remaining,tonumber(self.roundtime_total) or 0) end
    total=math.max(remaining,total,1); self.roundtime_remaining=remaining; self.roundtime_total=total
    self.roundtime_bar:setValue(remaining,total,prefix..tostring(math.ceil(remaining)).."s"..suffix)
  end
  local isActive=self.roundtime_remaining>0
  if self.layout and self.layout.lower_geometry and self.layout.lower_geometry.roundtime_visible then
    self.roundtime_bar:show(); self.roundtime_bar:raise()
  end
  return isActive
end
function View:renderInventory(s)
  local t=self.settings.theme; local layout=self.layout; if not layout then return end
  local inventory=s.inventory or {}; local v=s.vitals or {}; local carry=v.carry or {}; local signature={self.inventory_active or "carried",tostring(inventory.total_weight or ""),tostring(v.gold or 0),tostring(v.silver or 0),tostring(carry.current or ""),tostring(carry.maximum or ""),tostring(carry.percent or "")}
  for _,item in ipairs(inventory.items or {}) do signature[#signature+1]=tostring(item.name or "").."\31"..tostring(item.weight or "").."\31"..tostring(item.section or "").."\31"..tostring(item.location or "") end
  InventoryCare.signature(self,inventory,signature)
  signature=table.concat(signature,"\30"); if signature==self.inventory_signature then return end; self.inventory_signature=signature
  self.inventory_title:echo("")
  self.inventory_sections={equipped=View.inventorySectionItems(inventory.items,"equipped"),carried=View.inventorySectionItems(inventory.items,"carried")}
  local lines=InventoryCare.render(self,inventory,label,place,safeText)
  if not lines then
    lines={}
    for _,item in ipairs(self.inventory_sections[self.inventory_active or "carried"]) do lines[#lines+1]=View.inventoryItemContent(item,t) end
    if #lines==0 then lines[1]="<span style='color:"..t.muted.."'>No "..(self.inventory_active or "carried").." items.</span>" end
  end
  self:renderInventoryFooter(v)
  self:positionInventoryTabs()
  self.inventory_content:echo("<div style='white-space:nowrap'>"..table.concat(lines,"<br>").."</div>"); self:resizeInventoryContent(#lines,widgetHeight(self.inventory_output,layout.list_row_height*5)); self.inventory_content:show()
end
function View:renderRunes(s)
  local layout=self.layout; if not layout then return end
  local runes=s.runes or {}; local items=runes.items or {}; local signature={}
  local age=runeReadAge(s)
  local emptyStyle,lowStyle=runeWarningStyle(self,"damage"),runeWarningStyle(self,"danger")
  for _,rune in ipairs(items) do signature[#signature+1]=tostring(rune.name or rune.rune or rune.label or "").."\31"..tostring(rune.remaining or rune.remain or rune.weaves or rune.count or "") end
  signature=table.concat(signature,"\30")
  if signature==self.runes_signature and age==self.runes_age and emptyStyle==self.runes_empty_style and lowStyle==self.runes_low_style then return end
  self.runes_content_width=math.max(self.list_viewport_width or self.list_outer_width or 1,View.runesRequiredColumns(items)*(self.list_character_width or layout.list_font))
  self.runes_horizontal_overflow=self.runes_content_width>(self.list_viewport_width or self.list_outer_width or 1)
  -- Keep both headers inside the ScrollBox so the count column scrolls with
  -- every row. Nonbreaking spaces preserve the measured monospace columns.
  self.runes_title:echo("")
  local nameWidth,countWidth=runeColumnWidths(items)
  local function fixed(text) return (esc(text):gsub(" ","&nbsp;")) end
  local function columns(name,amount,warning,style)
    local left=fixed(name..string.rep(" ",nameWidth-runeTextColumns(name)+2))
    local gap=string.rep("&nbsp;",countWidth-runeTextColumns(amount)-#warning)
    local right=fixed(amount)
    if style and style~="" then
      local span="<span style='"..style.."'>"
      warning=span..warning.."</span>"
      right=span..right.."</span>"
    end
    return left..warning..gap..right
  end
  local lines={}
  if age then lines[1]=fixed(age) end
  lines[#lines+1]="<span style='color:"..self.settings.theme.accent.."'><b>"..columns(RUNE_NAME_HEADER,RUNE_COUNT_HEADER,"").."</b></span>"
  local styles={Empty=emptyStyle,Low=lowStyle}
  for _,rune in ipairs(items) do
    local name,amount,warning=runeFields(rune)
    lines[#lines+1]=columns(name,amount,warning,styles[warning])
  end
  self.runes_content:echo("<div style='white-space:nowrap'>"..table.concat(lines,"<br>").."</div>"); self.runes_content:move(0,0); self.runes_content:resize(self.runes_content_width or self.list_content_width or 1,math.max(layout.list_row_height*5,#lines*layout.list_row_height))
  if not widgetVisible(self.runes_output) then self.runes_content:hide() else self.runes_content:show() end
  self.runes_signature=signature
  self.runes_age,self.runes_empty_style,self.runes_low_style=age,emptyStyle,lowStyle
end
function View:renderSkills(s)
  local layout=self.layout; if not layout then return end
  local config=SkillSort.normalize(self.settings.display and self.settings.display.sidebar_skill_sort)
  -- Keep the State array and its records owned by the runtime.
  local source=(s.skills or {}).items or {}; local copy={}
  for index,skill in ipairs(source) do copy[index]=viewCopy(skill) end
  local items=require("list_order").sorted("skills",copy,s.skill_pins,s.skill_order,config)
  local nameWidth=self.skill_name_width or 22; local signature={tostring(nameWidth),config.primary,config.direction,config.secondary,config.secondary_direction}
  for _,skill in ipairs(items) do signature[#signature+1]=tostring(skill.name or "").."\31"..tostring(skill.level or "").."\31"..tostring(skill.remain or "") end
  signature=table.concat(signature,"\30"); if signature==self.skills_signature then return end; self.skills_signature=signature
  local function fixed(value) return (esc(value):gsub(" ","&nbsp;")) end
  self.skills_title:echo("<b>"..fixed(View.skillHeader(nameWidth,self.skill_column_gaps,self.skill_level_width,self.skill_use_width)).."</b>")
  local lines={}; for _,skill in ipairs(items) do lines[#lines+1]=fixed(View.skillLine(skill,nameWidth,self.skill_column_gaps,self.skill_level_width,self.skill_use_width)) end
  self.skills_content:echo("<div style='white-space:nowrap'>"..table.concat(lines,"<br>").."</div>"); self.skills_content:move(0,0); self.skills_content:resize(self.skills_content_width or self.list_content_width or 1,math.max(layout.list_row_height*5,#lines*layout.list_row_height))
  if not widgetVisible(self.skills_output) then self.skills_content:hide() else self.skills_content:show() end
end
function View:chatDisplayMatches(entries,categories,activeFilter)
  entries=type(entries)=="table" and entries or {}; categories=type(categories)=="table" and categories or {}
  if self.disposed or self.chat_display_complete==false or type(self.chat_entries)~="table" or type(self.chat_categories)~="table" or type(self.chat_line_ranges)~="table" then return false end
  local first=math.max(1,#entries-CHAT_DISPLAY_LIMIT+1); local count=math.min(#entries,CHAT_DISPLAY_LIMIT)
  if #self.chat_entries~=count or #self.chat_categories~=#categories or #self.chat_line_ranges~=count then return false end
  if self.chat_active_filter~=Channels.category(activeFilter or "ALL") then return false end
  for index,value in ipairs(categories) do if value~=self.chat_categories[index] then return false end end
  local last=lastChatLine(self.chat_output); if last==nil then return false end
  local previous=0
  for index,entry in ipairs(self.chat_entries) do
    if not chatEntryEqual(entry,entries[first+index-1]) then return false end
    local range=self.chat_line_ranges[index]
    if type(range)~="table" or not chatEntryEqual(range.entry,entry) or range.first~=previous+1 or type(range.last)~="number" or range.last<range.first or range.last>last or range.last~=math.floor(range.last) then return false end
    previous=range.last
  end
  -- Older adopted views have ranges but no separately recorded last line.
  -- Checking both catches a native clear/truncation without reading chat text.
  local recorded=self.chat_last_line; if recorded==nil then recorded=previous end
  return last==previous and last==recorded
end
local function writeChatEntry(self,index,entry)
  local chatSettings=self.settings.chat or {}
  local before=lastChatLine(self.chat_output)
  local prefix,message,style=View.chatLine(entry,self.settings.theme,chatSettings.timestamps,self.color_styles_config or {},self.color_options)
  self.chat_output:hecho(prefix)
  applyChatStyle(self.chat_output,style)
  self.chat_output:echo(message)
  if style and type(self.chat_output.resetFormat)=="function" then pcall(self.chat_output.resetFormat,self.chat_output) end
  local after=lastChatLine(self.chat_output)
  if before==nil or after==nil or after<=before then self.chat_display_complete=false end
  before=before or 0; after=after or before
  self.chat_line_ranges[index]={entry=entry,first=before+1,last=math.max(before+1,after)}
  self.chat_last_line=after
end

-- The chat buffer counts wrapped lines, the history counts messages.
-- Trim only the verified oldest range of our own named MiniConsole. Never
-- issue an unscoped cursor or deletion command against the game console.
local function trimChatHead(self)
  local name=self.chat_output.name
  local first=self.chat_line_ranges[1]
  if name~="DGHUD.Chat.Output" or type(moveCursor)~="function" or type(deleteLine)~="function"
      or type(moveCursorEnd)~="function" or type(getLineNumber)~="function"
      or not first or first.first~=1 or first.last<1 or first.last>16
      or not chatEntryEqual(first.entry,self.chat_entries[1]) then return false end
  local expected=self.chat_last_line-first.last
  for n=1,first.last do
    if moveCursor(name,0,0)~=true or getLineNumber(name)~=0 or deleteLine(name)~=true then
      moveCursorEnd(name)
      return false
    end
  end
  moveCursorEnd(name)
  if lastChatLine(self.chat_output)~=expected then return false end
  table.remove(self.chat_entries,1)
  table.remove(self.chat_line_ranges,1)
  for _,range in ipairs(self.chat_line_ranges) do
    range.first,range.last=range.first-first.last,range.last-first.last
  end
  return true
end

-- Only extend an intact, current display. A changed tab list, native buffer
-- trim, or reflow must be rebuilt from the authoritative filtered history.
function View:appendChat(entry,categories,filter,limit,removed)
  if self.disposed or not self.chat_display_complete or not self.chat_entries
    or self.chat_active_filter~=Channels.category(filter) or #categories~=#self.chat_categories
    or #self.chat_line_ranges~=#self.chat_entries or self.chat_last_line==nil
    or self.chat_last_line~=lastChatLine(self.chat_output) then return false end
  for i,category in ipairs(categories) do if category~=self.chat_categories[i] then return false end end
  if not entry then return removed==nil end
  local count=#self.chat_entries
  local cap=math.min(limit,CHAT_DISPLAY_LIMIT)
  if count>cap or (removed and (count<cap or not chatEntryEqual(removed,self.chat_entries[1]))) then return false end
  local state=chatScroll(self.chat_output,self.chat_line_ranges)
  if count==cap and not trimChatHead(self) then return false end
  local index=#self.chat_entries+1
  self.chat_entries[index]=entry
  writeChatEntry(self,index,entry)
  if not self.chat_display_complete then return false end
  restoreChatScroll(self.chat_output,state,self.chat_line_ranges)
  return true
end
function View:renderChat(entries,categories,activeFilter,savedScroll)
  entries=type(entries)=="table" and entries or {}; categories=type(categories)=="table" and categories or {}
  local state=savedScroll or chatScroll(self.chat_output,self.chat_line_ranges); local first=math.max(1,#entries-CHAT_DISPLAY_LIMIT+1)
  self.chat_entries={}; for index=first,#entries do self.chat_entries[#self.chat_entries+1]=entries[index] end
  self.chat_categories={}; for index,value in ipairs(categories) do self.chat_categories[index]=value end
  self.chat_active_filter=Channels.category(activeFilter or "ALL")
  self:renderChatTabs(self.chat_categories,self.chat_active_filter)
  self.chat_output:clear()
  -- A thousand wrapped records can exceed a small native line buffer. Keep a
  -- finite ceiling; do not assume a particular Mudlet default or grow forever.
  if type(self.chat_output.setBufferSize)=="function" and self.chat_buffer_limit~=CHAT_NATIVE_LINES then
    local ok,applied,why=pcall(self.chat_output.setBufferSize,self.chat_output,CHAT_NATIVE_LINES,CHAT_NATIVE_DELETE_BATCH)
    if ok and applied~=false and not (applied==nil and why~=nil) then self.chat_buffer_limit=CHAT_NATIVE_LINES end
  end
  self.chat_line_ranges={}; self.chat_display_complete=true
  for index,entry in ipairs(self.chat_entries) do writeChatEntry(self,index,entry) end
  self.chat_last_line=lastChatLine(self.chat_output)
  if self.chat_last_line==nil then self.chat_display_complete=false end
  restoreChatScroll(self.chat_output,state,self.chat_line_ranges)
  if not self:isChatVisible() then self:applyChatVisibility() end
  return true
end
local function chatFontWidth(output)
  if type(output.calcFontSize)=="function" then
    local ok,width=pcall(output.calcFontSize,output)
    width=ok and tonumber(width) or nil
    if width and width>0 then return width end
  end
  local calculator=rawget(_G,"calcFontSize")
  if type(calculator)=="function" and output.name then
    local ok,width=pcall(calculator,output.name)
    width=ok and tonumber(width) or nil
    if width and width>0 then return width end
  end
end
local function chatConsoleWidth(output,layout)
  if type(output.get_width)=="function" then
    local ok,width=pcall(output.get_width,output)
    width=ok and tonumber(width) or nil
    if width and width>0 then return width end
  end
  return math.max(1,(tonumber(layout.chat_width) or 1)-(2*(tonumber(layout.chat_padding) or 0)))
end
local function liveChatColumns(output,layout)
  local fontWidth=chatFontWidth(output)
  if not fontWidth then return math.max(1,math.floor(tonumber(layout.chat_wrap_columns) or 1)) end
  local allowance=output.scrollBar==false and 0 or (tonumber(layout.chat_scrollbar_allowance) or 15)
  local width=math.max(1,chatConsoleWidth(output,layout)-allowance)
  return math.max(1,math.floor(width/fontWidth)),fontWidth
end
function View:applyChatWrap(layout)
  layout=layout or self.layout or {}; local output=self.chat_output
  local font=math.max(1,math.floor(tonumber(layout.chat_font) or 13))
  local previousState=chatScroll(output,self.chat_line_ranges)
  pcall(function() output:setFontSize(font) end)
  local columns,fontWidth=liveChatColumns(output,layout)
  local changed=self.chat_wrap_columns~=columns or self.chat_font~=font
  local state=changed and previousState or nil
  local ok,applied,why=pcall(function() return output:setWrap(columns) end)
  if not ok then return nil,tostring(applied) end
  if applied==false or (applied==nil and why~=nil) then return nil,tostring(why or "could not apply chat wrap") end
  self.chat_wrap_columns=columns; self.chat_font=font; self.chat_character_width=fontWidth
  if changed then
    if self.chat_entries then self:renderChat(self.chat_entries,self.chat_categories,self.chat_active_filter,state)
    else restoreChatScroll(output,state,self.chat_line_ranges) end
  end
  return true
end
function View:renderRoundtimeFooter(s)
  local v,layout=s.vitals,self.layout or {}
  self.bottom:echo(View.withFont("EXITS &nbsp; <b>"..esc(table.concat(s.room.exits,", ")).."</b> &nbsp;&nbsp; | &nbsp;&nbsp; CARRY &nbsp; <b>"..v.carry.current.." / "..v.carry.maximum.."</b> &nbsp;&nbsp; | &nbsp;&nbsp; ROUND &nbsp; <b>"..(v.roundtime==0 and "READY" or v.roundtime).."</b>",layout.small_font))
end
function View:updateCountdown(seconds)
  local s=self.last_state
  if not self.layout or not s or not s.vitals then return false end
  s.vitals.roundtime=seconds
  self:updateRoundtime(seconds)
  self:renderCombatDetails()
  self:renderRoundtimeFooter(s)
  return true
end
-- This path is only selected for Char.Vitals. Changes affecting geometry,
-- equipment, identity, room, or inventory footer need the usual full pass.
function View:updateVitals(s)
  local prior=self.last_state
  local prev=prior and prior.vitals
  local v=s.vitals
  local layout=self.layout
  if not (layout and prev and v and prior.room and s.room and prior.character and s.character)
      or prior.character.full_name~=s.character.full_name or prior.room.num~=s.room.num
      or prev.psi.visible~=v.psi.visible or prev.web.visible~=v.web.visible
      or prev.weapon_readied~=v.weapon_readied or prev.shield_readied~=v.shield_readied
      or prev.gold~=v.gold or prev.silver~=v.silver
      or prev.carry.current~=v.carry.current or prev.carry.maximum~=v.carry.maximum then return false end
  self.last_state=s
  local count=2+(v.psi.visible and 1 or 0)+(v.web.visible and 1 or 0)
  local short=(tonumber(layout.console_width) or 1200)/count<150
  local postureChanged=prev.position~=v.position or prev.standing~=v.standing or prev.sitting~=v.sitting
      or prev.unconscious~=v.unconscious
  for _,key in ipairs({"hp","fatigue","psi","web"}) do
    local old,new=prev[key],v[key]
    if (key=="hp" or key=="fatigue" or new.visible) and
        (old.current~=new.current or old.maximum~=new.maximum or key=="hp" and layout.mode=="compact" and postureChanged) then
      local label=key=="hp" and View.healthLabel(v,layout,count) or
        (key=="fatigue" and (short and "FAT  " or "Fatigue  ") or key:upper().."  ")..new.current.." / "..new.maximum
      self[key]:setValue(new.current,math.max(new.maximum,1),label)
    end
  end
  if prev.roundtime~=v.roundtime then self:updateCountdown(v.roundtime)
  elseif postureChanged then self:renderCombatDetails() end
  return true
end
-- Live reports change the text much more often than the widget geometry.
-- Keep the explicit layout path for resizes, settings, popups and reports
-- with their own interactive controls. Only cache small scalar measurements.
local function dataLayoutKey(self,s)
  local layout=self.layout
  if not layout or self.placed_report or self.tactical_refresh_error
      or self.color_menu_visible or self.chat_settings_visible or self.color_settings_visible
      or self.keybindings_visible or self.skill_settings_visible or self.map_settings_visible
      or self.map_library_visible or self.roller_settings_visible or self.account_page
      or self.character_insights_visible or self.practice_visible or self.help_visible
      or self.support_visible or self.feedback_visible or self.latent_alert_visible
      or self.roller_result_alert_visible or self.chat_drag then return end
  local v=s.vitals
  local items=View.inventorySectionItems(s.inventory and s.inventory.items,self.inventory_active)
  local rows=self.inventory_footer_capacity and #View.inventoryFooterLines(v,self.settings.theme,self.inventory_footer_capacity) or 0
  return table.concat({layout.mode,tostring(self.inventory_active),tostring(self.skills_runes_active),
    tostring(self.right_list_active),tostring(self.combine_skills_runes),tostring(self.reduced_load),
    tostring(v.psi.visible),tostring(v.web.visible),#items,View.inventoryRequiredColumns(items),
    runeRows(s),View.runesRequiredColumns(s.runes and s.runes.items),#(s.skills and s.skills.items or {}),rows},"|")
end

function View:update(s,live)
  self.last_state=s; local t=self.settings.theme; local v=s.vitals; local layout=self.layout or {mode="wide",heading_font=20}; local ready=function(x) return x and "<span style='color:"..t.jade.."'><b>READY</b></span>" or "<span style='color:"..t.hp.."'><b>NOT READY</b></span>" end
  local key=live and dataLayoutKey(self,s)
  local reuse=key and key==self.data_layout_key
  if layout.compact_minimal_header then self:updateClock(s.clock)
  elseif not self.layout or reuse then paintHeader(self,s,layout) end
  self.identity:echo(View.identityContent(s.character,t,layout,s.needs,not (self.settings.display and self.settings.display.visibility_status==false) and s.visibility or nil))
  self:updateEquipment(s.equipment.slots)
  self:updateRoundtime(v.roundtime)
  local activeBars=2+(v.psi.visible and 1 or 0)+(v.web.visible and 1 or 0)
  local shortLabels=(tonumber(layout.console_width) or 1200)/activeBars<150
  if not self.layout or reuse then self.hp:setValue(v.hp.current,math.max(v.hp.maximum,1),View.healthLabel(v,layout,activeBars)) end
  self.fatigue:setValue(v.fatigue.current,math.max(v.fatigue.maximum,1),(shortLabels and "FAT  " or "Fatigue  ")..v.fatigue.current.." / "..v.fatigue.maximum)
  if v.psi.visible then self.psi:setValue(v.psi.current,math.max(v.psi.maximum,1),"PSI  "..v.psi.current.." / "..v.psi.maximum) end; if v.web.visible then self.web:setValue(v.web.current,math.max(v.web.maximum,1),"Web  "..v.web.current.." / "..v.web.maximum) end
  self.room:echo(View.withFont("<span style='color:"..t.accent..";font-size:"..layout.lower_heading_font.."px'><b>"..esc(s.room.name).."</b></span><br><span style='color:"..t.muted.."'>Room "..esc(s.room.num or "—").." · Area "..esc(s.room.area or "—").."</span><br><br>"..esc(s.room.environment).."<br>Players &nbsp; <b>"..#s.room.players.."</b><br>Flags &nbsp; "..esc(table.concat(s.room.flags,", ")),layout.lower_body_font))
  self.compact:echo(View.withFont("<span style='color:"..t.accent.."'><b>"..esc(s.room.name).."</b></span> &nbsp; EXITS "..esc(table.concat(s.room.exits,", ")).." &nbsp; · &nbsp; <span style='color:"..(t.gold or "#e0b84f").."'><b>"..esc(v.gold or 0).."gp</b></span> <span style='color:"..(t.silver or "#c0c0c0").."'><b>"..esc(v.silver or 0).."sp</b></span>",layout.body_font))
  self:renderRoundtimeFooter(s)
  if self.layout then
    if reuse then
      if layout.mode~="compact" then
        self:renderCombatDetails()
        if layout.lower_geometry and layout.lower_geometry.compass_height>0 then self:renderNavigation(s.room.exits) end
      end
    else
      self:applyLayout(self.layout)
      self.data_layout_key=dataLayoutKey(self,s)
    end
    for key,fn in pairs({inventory="renderInventory",runes="renderRunes",skills="renderSkills"}) do
      if self.reduced_load and not widgetVisible(self[key.."_output"]) then
        self.deferred_lists=self.deferred_lists or {}
        self.deferred_lists[key]=fn
      else
        if self.deferred_lists then self.deferred_lists[key]=nil end
        self[fn](self,s)
      end
    end
  end
end
function View:updateClock(clock)
  if clock and clock.sidebar_health then
    self.report_health=clock.sidebar_health
    for _,m in pairs(self.report_marks or {}) do paintMarker(self,m) end
  end
  if self.practice_visible then self:renderPracticePanel() end
  if self.account_page then self:updateAccountInfo() end
  local summary=self.refresh_page and clock and clock.refresh_stats and table.concat(clock.refresh_stats.summary,"|")
  if self.refresh_page and self.color_menu_visible and clock and clock.refresh_history
      and (self.refresh_history~=clock.refresh_history or self.refresh_summary~=summary) then
    self.refresh_stats=clock.refresh_stats
    self.refresh_summary=summary
    self.refresh_success=clock.refresh_success
    self.refresh_history=clock.refresh_history
    self:layoutColorMenu(self.layout)
  end
  if self.refresh_page and self.color_menu_visible and self.refresh_row_font and clock and clock.section_ages then
    local sections=RefreshSettings.refreshSections((self.settings.display or {}).auto_refresh_sections)
    for _,command in ipairs(RefreshSettings.refreshCommands) do
      local text=refreshLabels[command].." &nbsp; "..(sections[command] and "ON" or "OFF").." · "..esc(clock.section_ages[command] or "—")
      local pending=clock.refresh_stats and clock.refresh_stats.nextRead[command]
      if pending and sections[command] then text=text.." · "..esc(pending) end
      if self.refresh_age_labels[command]~=text then
        local font=self.refresh_row_font
        local button=self.refresh_buttons[command]
        if pending and sections[command] then
          local chars=#text:gsub("&nbsp;"," "):gsub("·"," ")
          font=math.min(font,math.max(9,math.floor((self.refresh_row_width-10)/(chars*.65))))
        end
        button:echo(View.withFont("<center><b>"..text.."</b></center>",font))
        self.refresh_age_labels[command]=text
      end
    end
  end
  if self.refresh_page and self.color_menu_visible and self.refresh_hint_font and not self.refresh_save_error
      and clock and clock.auto_refresh then
    self.refresh_buttons.hint:echo(View.withFont("<center><b>"..esc(clock.auto_refresh).."</b></center>",self.refresh_hint_font))
  end
  local layout=self.layout or {mode="wide",body_font=16,heading_font=20}; local t=self.settings.theme
  local text=View.clockContent(layout,t,clock)
  if self.clock_text~=text then self.clock_header:echo(text);self.clock_text=text end
  if self.runes_age and self.last_state and (not self.reduced_load or widgetVisible(self.runes_output)) and self.runes_age~=runeReadAge(self.last_state) then self:renderRunes(self.last_state) end
  return true
end
local reusableWidgetNames={
  "chat_resize_handle","chat_settings_height_caption","chat_settings_height_smaller","chat_settings_height_larger","chat_settings_height_compact","chat_settings_height_normal","chat_settings_height_large","chat_settings_height_reset",
  "chat_settings_outgoing",
  "header","color_toggle","clock_header","attribute_strip","color_menu_scrim","color_menu","color_menu_bg","options_scroll",
  "color_settings_overlay","color_settings_panel","color_settings_bg","color_settings_title","color_settings_content","color_settings_close",
  "color_settings_groups_tab","color_settings_styles_tab","color_settings_custom_tab","color_settings_status","color_style_catalog","color_style_content","color_style_catalog_help","color_style_heading","color_style_help","color_style_status","color_style_preview","color_style_reset","color_style_cancel","color_style_save",
  "custom_highlight_list","custom_highlight_content","custom_highlight_status","custom_highlight_help","custom_highlight_add","custom_highlight_count","custom_highlight_phrase_caption","custom_highlight_phrase","custom_highlight_preview","custom_highlight_editor_help","custom_highlight_cancel","custom_highlight_delete","custom_highlight_save",
  "chat_container","chat_bg","chat_tabs","chat_output","chat_settings_overlay","chat_settings_panel","chat_settings_bg","chat_settings_title","chat_settings_content","chat_settings_visibility","chat_settings_text","chat_settings_sources_caption","chat_settings_clear_visible","chat_settings_clear_saved","chat_settings_status","chat_settings_close",
  "chat_sound_caption","chat_sound_explanation","chat_sound_volume","chat_sound_volume_down","chat_sound_volume_up","chat_sound_status",
  "keybindings_overlay","keybindings_panel","keybindings_bg","keybindings_title","keybindings_content","keybindings_text","keybindings_enable","keybindings_defaults","keybindings_status","keybindings_save","keybindings_cancel",
  "left_bg","identity","details","left","equipment","inventory","inventory_title","inventory_output","inventory_content","inventory_footer","inventory_scroll_footer","runes","runes_title","runes_output","runes_content","skills","skills_title","skills_output","skills_content","list_measure",
  "right","right_bg","right_title","vitals_right","hp","fatigue","carry","psi","web","room","mapper_frame","mapper","map_zoom_out","map_center","map_zoom_in","map_large","map_clear_all","compass_area","compass_center","utility_area","roundtime_bar","bottom","compact",
  "help_overlay","help_panel","help_bg","help_title","help_close","help_copy","help_output","help_content",
  "roller_overlay","roller_panel","roller_bg","roller_content","roller_title","roller_status","roller_save","roller_cancel","roller_arrange_caption","roller_session_best","roller_minimums_only",
  "latent_alert_overlay","latent_alert_panel","latent_alert_bg","latent_alert_title","latent_alert_text","latent_alert_close",
  "map_settings_overlay","map_settings_panel","map_settings_bg","map_settings_content","map_settings_title","map_settings_status","map_settings_save","map_settings_cancel","map_settings_clear_current","map_settings_clear_all","map_settings_library","map_settings_area_name","map_settings_subarea_name","map_settings_rename_area","map_settings_rename_subarea",
  "feedback_overlay","feedback_panel","feedback_bg","feedback_title","feedback_explanation","feedback_kind","feedback_summary_label","feedback_summary","feedback_details_label","feedback_details","feedback_status","feedback_send","feedback_cancel",
  "support_overlay","support_panel","support_bg","support_title","support_text","support_feedback","support_debug","support_close","support_status",
  "map_library_overlay","map_library_panel","map_library_bg","map_library_title","map_library_copy","map_library_search_label","map_library_search","map_library_list","map_collection_list","map_library_copy_button","map_library_close",
}
local function reusableWidget(value) return type(value)=="table" and value.deleted~=true and type(value.move)=="function" and type(value.resize)=="function" and type(value.show)=="function" and type(value.hide)=="function" and type(value.raise)=="function" end
local function reusableStyledWidget(value) return reusableWidget(value) and type(value.setStyleSheet)=="function" end
local function reusableLabel(value) return reusableStyledWidget(value) and type(value.echo)=="function" end
local function reusableInput(value) return reusableStyledWidget(value) and type(value.print)=="function" and type(value.getText)=="function" end
local function reusableConsole(value) return reusableWidget(value) and type(value.setFontSize)=="function" and type(value.setWrap)=="function" and type(value.clear)=="function" and type(value.hecho)=="function" and type(value.echo)=="function" end
local function nameSet(values) local result={}; for _,name in ipairs(values) do result[name]=true end; return result end
local plainReusableWidgets=nameSet({
  "root","color_menu","options_scroll","color_settings_panel","color_settings_content","chat_container","chat_tabs","chat_settings_panel","chat_settings_content","keybindings_panel","keybindings_content",
  "color_style_catalog","color_style_content","custom_highlight_list","custom_highlight_content",
  "inventory_output","runes_output","skills_output","right","vitals_right","mapper","compass_area","utility_area","help_panel","help_output",
  "roller_panel","roller_content","latent_alert_panel","map_settings_panel","map_settings_content","feedback_panel","support_panel","map_library_panel","map_library_list","map_collection_list",
  "hp","fatigue","carry","psi","web","roundtime_bar",
})
local inputReusableWidgets=nameSet({"map_settings_area_name","map_settings_subarea_name","feedback_summary","feedback_details","map_library_search","custom_highlight_phrase"})
function View.validateReusable(candidate,settings)
  if type(candidate)=="table" and candidate.disposed then return nil,"preserved HUD view is disposed" end
  if type(candidate)~="table" or not reusableWidget(candidate.root) or type(candidate.root.delete)~="function" then return nil,"preserved HUD view is unavailable" end
  local expected=type(settings)=="table" and settings.view_contract or nil
  local expectedSettings=type(settings)=="table" and settings.view_settings_contract or nil
  if type(expected)~="string" or #expected~=64 or candidate.view_contract~=expected then return nil,"preserved HUD view contract does not match" end
  if type(expectedSettings)~="string" or #expectedSettings~=64 or candidate.view_settings_contract~=expectedSettings then return nil,"preserved HUD settings contract does not match" end
  if type(candidate.option_groups)~="table" or #candidate.option_groups~=5 then return nil,"Missing options groups" end
  for _,group in ipairs(candidate.option_groups) do
    if not reusableLabel(group.heading) then return nil,"Missing options heading" end
  end
  if not reusableLabel(candidate.option_action_buttons and candidate.option_action_buttons.account_info) then return nil,"Missing training times" end
  if not reusableLabel(candidate.option_action_buttons and candidate.option_action_buttons.list_pins)
      or type(candidate.pin_buttons)~="table" then return nil,"Missing pinned lists" end
  for _,key in ipairs(pinControls) do
    if not reusableLabel(candidate.pin_buttons[key]) then return nil,"Missing pin control" end
  end
  for i=1,pinPageSize do
    if not reusableLabel(candidate.pin_buttons[i]) then return nil,"Missing pin row" end
  end
  if not reusableLabel(candidate.option_action_buttons and candidate.option_action_buttons.refresh_settings)
      or type(candidate.refresh_buttons)~="table" then return nil,"Missing refresh settings" end
  for _,group in ipairs({{"back","hint"},RefreshSettings.refreshIntervals,RefreshSettings.refreshCommands}) do
    for _,key in ipairs(group) do
      if not reusableLabel(candidate.refresh_buttons[key]) then return nil,"Missing refresh control" end
    end
  end
  local skillSettingsValid,skillSettingsError=SkillSettingsView.validate(candidate,reusableWidget,reusableLabel)
  if not skillSettingsValid then return nil,skillSettingsError end
  for _,name in ipairs(reusableWidgetNames) do
    local valid
    if name=="chat_output" then valid=reusableConsole(candidate[name])
    elseif inputReusableWidgets[name] then valid=reusableInput(candidate[name])
    elseif plainReusableWidgets[name] then valid=reusableWidget(candidate[name])
    else valid=reusableLabel(candidate[name]) end
    if not valid then return nil,"preserved HUD view is missing "..name end
  end
  if settings.developer_build and type(setMapFloorControlsVisible)~="function" then
    for _,name in ipairs({"map_large_zoom_out","map_large_zoom_in"}) do
      local button=candidate[name]
      local children=candidate.mapper_frame.windowList
      if not reusableLabel(button) or button.container~=candidate.mapper_frame or not children or children[button.name]~=button then
        return nil,"preserved HUD view is missing "..name
      end
    end
  end
  if candidate.chat_resize_handle.container~=candidate.chat_container or type(candidate.chat_resize_handle.setClickCallback)~="function" then return nil,"preserved HUD chat_resize_handle is incomplete" end
  local releaseMode=candidate.chat_resize_release_mode
  if not ({method=true,global=true,inert=true})[releaseMode] or releaseMode=="method" and type(candidate.chat_resize_handle.setReleaseCallback)~="function" then return nil,"preserved HUD chat_resize_handle release binding is incomplete" end
  if candidate.chat_settings_height_caption.container~=candidate.chat_settings_content then return nil,"preserved HUD chat height caption parent is invalid" end
  for _,key in ipairs(chatSizeControls) do
    local button=candidate["chat_settings_height_"..key]
    if button.container~=candidate.chat_settings_content or type(button.setClickCallback)~="function" then return nil,"preserved HUD chat height control is incomplete" end
  end
  for _,name in ipairs({"hp","fatigue","carry","psi","web","roundtime_bar"}) do local gauge=candidate[name]; if type(gauge.setValue)~="function" or not reusableStyledWidget(gauge.front) or not reusableStyledWidget(gauge.back) or not reusableStyledWidget(gauge.text) then return nil,"preserved HUD gauge is incomplete: "..name end end
  if type(candidate.color_options)~="table" then return nil,"preserved HUD color state is incomplete" end
  for _,name in ipairs(candidate.color_option_order or {}) do if type(candidate.color_options[name])~="boolean" then return nil,"preserved HUD color state is incomplete" end end
  if type(candidate.color_style_widgets)~="table" or type(candidate.color_style_saved)~="table" or type(candidate.color_styles_config)~="table" or type(candidate.color_style_entries)~="table" or type(candidate.color_style_by_id)~="table" or type(candidate.color_style_group_order)~="table" or type(candidate.color_style_toggle_order)~="table" then return nil,"preserved HUD color editor is incomplete" end
  for _,widget in ipairs(candidate.color_style_widgets) do if not reusableWidget(widget) then return nil,"preserved HUD color editor widget is incomplete" end end
  for _,key in ipairs({"foreground","background"}) do
    local field=type(candidate.color_style_fields)=="table" and candidate.color_style_fields[key]
    if type(field)~="table" or not reusableLabel(field.caption) or not reusableInput(field.input) then return nil,"preserved HUD color inputs are incomplete" end
    if type(candidate.color_style_palette_targets)~="table" or not reusableLabel(candidate.color_style_palette_targets[key]) then return nil,"preserved HUD color palette is incomplete" end
  end
  for index=1,#colorPalette do if type(candidate.color_style_swatches)~="table" or not reusableLabel(candidate.color_style_swatches[index]) then return nil,"preserved HUD color palette is incomplete" end end
  for index,key in ipairs({"background_enabled","bold","underline","enabled"}) do if candidate.color_style_toggle_order[index]~=key or type(candidate.color_style_toggles)~="table" or not reusableLabel(candidate.color_style_toggles[key]) then return nil,"preserved HUD color toggles are incomplete" end end
  if type(candidate.color_style_groups)~="table" or type(candidate.color_style_group_buttons)~="table" or not reusableLabel(candidate.color_style_group_buttons.all) then return nil,"preserved HUD color groups are incomplete" end
  for _,entry in ipairs(ColorStyles.entries()) do
    if type(candidate.color_style_rows)~="table" or not reusableLabel(candidate.color_style_rows[entry.id]) or not candidate.color_style_by_id[entry.id] or type(candidate.color_style_saved[entry.id])~="table" then return nil,"preserved HUD color catalog is incomplete" end
    local group=candidate.color_style_groups[entry.group]; if type(group)~="table" or not reusableLabel(group.heading) or not reusableLabel(candidate.color_style_group_buttons[entry.group]) then return nil,"preserved HUD color groups are incomplete" end
  end
  if type(candidate.custom_highlight_rules)~="table" or type(candidate.custom_highlight_rows)~="table" or type(candidate.custom_highlight_fields)~="table" or type(candidate.custom_highlight_toggles)~="table" or type(candidate.custom_highlight_palette_targets)~="table" or type(candidate.custom_highlight_swatches)~="table" or type(candidate.custom_highlight_toggle_order)~="table" then return nil,"preserved HUD custom highlights are incomplete" end
  if #candidate.custom_highlight_rules>MAX_CUSTOM_RULES or #candidate.custom_highlight_rows<#candidate.custom_highlight_rules then return nil,"preserved HUD custom highlights are incomplete" end
  for index=1,#candidate.custom_highlight_rules do if not reusableLabel(candidate.custom_highlight_rows[index]) then return nil,"preserved HUD custom highlight row is incomplete" end end
  -- Geyser's .parent refers to a superclass; .container owns the widget.
  -- Validate actual containment without mistaking inheritance for corruption.
  for index,row in ipairs(candidate.custom_highlight_rows) do if not reusableLabel(row) or row.container~=candidate.custom_highlight_list then return nil,"preserved HUD custom highlight row is incomplete" end end
  for _,key in ipairs({"foreground","background"}) do
    local field=candidate.custom_highlight_fields[key]
    if type(field)~="table" or not reusableLabel(field.caption) or not reusableInput(field.input) or not reusableLabel(candidate.custom_highlight_palette_targets[key]) then return nil,"preserved HUD custom highlight inputs are incomplete" end
  end
  for index=1,#colorPalette do if not reusableLabel(candidate.custom_highlight_swatches[index]) then return nil,"preserved HUD custom highlight palette is incomplete" end end
  for index,key in ipairs({"background_enabled","bold","underline","enabled"}) do if candidate.custom_highlight_toggle_order[index]~=key or not reusableLabel(candidate.custom_highlight_toggles[key]) then return nil,"preserved HUD custom highlight toggles are incomplete" end end
  if type(candidate.right_list_tab_order)~="table" or type(candidate.right_list_tabs)~="table" then return nil,"preserved HUD list tabs are incomplete" end
  if #candidate.right_list_tab_order~=#outerLists then return nil,"preserved HUD list tabs are incomplete" end
  for index,name in ipairs(outerLists) do
    local button=candidate.right_list_tabs[name]
    if candidate.right_list_tab_order[index]~=name or not reusableLabel(button) or button.container~=candidate.root
        or type(button.setClickCallback)~="function" then return nil,"preserved HUD list tabs are incomplete" end
  end
  if not reusableLabel(candidate.spells) or candidate.spells.container~=candidate.root
      or not reusableWidget(candidate.spells_output) or candidate.spells_output.container~=candidate.root
      or not reusableLabel(candidate.spells_content) or candidate.spells_content.container~=candidate.spells_output then return nil,"preserved HUD spells list is incomplete" end
  if not reusableLabel(candidate.tactical) or candidate.tactical.container~=candidate.root
      or not reusableWidget(candidate.tactical_output) or candidate.tactical_output.container~=candidate.root
      or not reusableLabel(candidate.tactical_content) or candidate.tactical_content.container~=candidate.tactical_output
      or not reusableLabel(candidate.tactical_refresh) or candidate.tactical_refresh.container~=candidate.tactical_output
      or type(candidate.tactical_refresh.setClickCallback)~="function" then return nil,"preserved HUD tactical list is incomplete" end
  if candidate.right_list_active~=nil and not candidate.right_list_tabs[candidate.right_list_active] then return nil,"preserved HUD active list tab is invalid" end
  if type(candidate.skills_runes_tabs)~="table" or type(candidate.combine_skills_runes)~="boolean" then return nil,"preserved HUD skills/runes tabs are incomplete" end
  for _,name in ipairs(combinedTabs) do
    local button=candidate.skills_runes_tabs[name]
    if not reusableLabel(button) or button.container~=candidate.root or type(button.setClickCallback)~="function" then return nil,"preserved HUD skills/runes tabs are incomplete" end
  end
  if not sharedTab(candidate.skills_runes_active) then return nil,"preserved HUD active skills/runes tab is invalid" end
  if not reusableLabel(candidate.option_action_buttons and candidate.option_action_buttons.combine_skills_runes) then return nil,"preserved HUD combined-list option is missing" end
  if type(candidate.chat_sounds)~="table" or not Sounds.validate(candidate.chat_sounds) or type(candidate.chat_sound_order)~="table" or type(candidate.chat_sound_rows)~="table" then return nil,"preserved HUD sound controls are incomplete" end
  for index,key in ipairs(Sounds.tabOrder) do if candidate.chat_sound_order[index]~=key then return nil,"preserved HUD sound tabs are incomplete" end end
  for _,key in ipairs(candidate.chat_sound_order) do
    local row=candidate.chat_sound_rows[key]
    if type(row)~="table" then return nil,"preserved HUD sound row is incomplete" end
    for _,name in ipairs(chatSoundRowControls) do if not reusableLabel(row[name]) then return nil,"preserved HUD sound control is incomplete" end end
  end
  for _,collection in ipairs({
    {"color_option_order","color_option_buttons"},{"option_action_order","option_action_buttons"},{"chat_all_source_order","chat_all_source_buttons"},{"roller_toggle_order","roller_toggles"},{"roller_arrange_order","roller_arrange_buttons"},{"roller_action_order","roller_action_buttons"},{"map_settings_toggle_order","map_settings_toggles"},{"map_library_mode_order","map_library_modes"},{"map_library_filter_order","map_library_filters"},{"map_library_action_order","map_library_actions"},{"map_collection_action_order","map_collection_actions"},{"map_library_download_action_order","map_library_download_actions"},
  }) do
    local order,items=candidate[collection[1]],candidate[collection[2]]
    if type(order)~="table" or type(items)~="table" then return nil,"preserved HUD controls are incomplete" end
    for _,key in ipairs(order) do if not reusableLabel(items[key]) then return nil,"preserved HUD controls are incomplete" end end
  end
  for _,group in ipairs({{"inventory_tabs","inventory_title"},{"inventory_scroll_tabs","inventory_output"}}) do
    local buttons=candidate[group[1]]
    if type(buttons)~="table" then return nil,"preserved HUD inventory tabs are incomplete" end
    for _,key in ipairs(InventoryCare.keys) do
      if not reusableLabel(buttons[key]) or buttons[key].container~=candidate[group[2]] then return nil,"preserved HUD inventory tabs are incomplete" end
    end
  end
  if type(candidate.keybinding_order)~="table" or type(candidate.keybinding_fields)~="table" then return nil,"preserved HUD keybinding controls are incomplete" end
  for _,key in ipairs(candidate.keybinding_order) do local field=candidate.keybinding_fields[key]; if type(field)~="table" or not reusableLabel(field.caption) or not reusableInput(field.input) then return nil,"preserved HUD keybinding controls are incomplete" end end
  for _,collection in ipairs({{"map_library_rows","map library rows"},{"map_collection_rows","map collection rows"}}) do
    local rows=candidate[collection[1]]; if type(rows)~="table" then return nil,"preserved HUD "..collection[2].." are incomplete" end
    for _,row in ipairs(rows) do if not reusableLabel(row) then return nil,"preserved HUD "..collection[2].." are incomplete" end end
  end
  for index=1,#Navigation.directions do if type(candidate.direction_buttons)~="table" or type(candidate.direction_buttons[index])~="table" or not reusableLabel(candidate.direction_buttons[index].label) then return nil,"preserved HUD direction controls are incomplete" end end
  for index=1,#Navigation.utilities do if type(candidate.utility_buttons)~="table" or type(candidate.utility_buttons[index])~="table" or not reusableLabel(candidate.utility_buttons[index].label) then return nil,"preserved HUD utility controls are incomplete" end end
  local rollerRequired={"target_total","hard_stop","max_rolls","reroll_delay","minimum_greats","minimum_good_plus","minimum_fit","log_folder","master_file","STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}
  for _,name in ipairs(rollerRequired) do local field=type(candidate.roller_fields)=="table" and candidate.roller_fields[name] or nil; if type(field)~="table" or not reusableLabel(field.caption) or not reusableInput(field.input) then return nil,"preserved HUD autoroller view is incomplete" end end
  if not reusableLabel(candidate.roller_insight_tab) or candidate.roller_insight_tab.container~=candidate.roller_panel then return nil,"preserved HUD roll insights control is incomplete" end
  if candidate.roller_session_best.container~=candidate.roller_content then return nil,"preserved HUD autoroller session parent is invalid" end
  if candidate.roller_minimums_only.container~=candidate.roller_content or type(candidate.roller_minimums_only.setClickCallback)~="function" then return nil,"preserved HUD autoroller preset control is incomplete" end
  if type(candidate.roller_alert_controls)~="table" or type(candidate.roller_alert_sounds)~="table" then return nil,"preserved HUD autoroller alert controls are incomplete" end
  for _,key in ipairs(rollerAlertControlNames) do
    local widget=candidate.roller_alert_controls[key]
    if not (key=="volume" and reusableInput(widget) or key~="volume" and reusableLabel(widget)) or widget.container~=candidate.roller_content then return nil,"preserved HUD autoroller alert control is incomplete" end
  end
  for _,entry in ipairs(RollerAudio.catalog) do
    local widget=candidate.roller_alert_sounds[entry.id]
    if not reusableLabel(widget) or widget.container~=candidate.roller_content or type(widget.setClickCallback)~="function" then return nil,"preserved HUD autoroller sound choice is incomplete" end
  end
  for _,key in ipairs(rollerResultControlNames) do
    local widget=candidate["roller_result_"..key]
    local plain=key=="panel" or key=="scroll"
    local parent=(key=="overlay" or key=="panel") and candidate.root or ((key=="text" or key=="title") and candidate.roller_result_scroll or candidate.roller_result_panel)
    if not (plain and reusableWidget(widget) or not plain and reusableLabel(widget)) or widget.container~=parent then return nil,"preserved HUD autoroller result control is incomplete" end
  end
  if type(candidate.roller_result_dismiss.setClickCallback)~="function" then return nil,"preserved HUD autoroller acknowledgement is incomplete" end
  if type(candidate.map_ui)~="table" or not reusableLabel(candidate.map_ui.close) or
      not reusableLabel(candidate.map_ui.thumb) then return nil,"preserved HUD map panel is incomplete" end
  if settings.world_map and (not reusableLabel(candidate.map_settings_change)
      or not reusableLabel(candidate.map_settings_reset)) then return nil,"preserved HUD map selection is incomplete" end
  local mapSettingsRequired={"minimum_height","height_percent","maximum_height","zoom_step","zoom_min","zoom_max","walk_timeout","special_timeout"}
  if type(candidate.map_settings_field_order)~="table" or type(candidate.map_settings_fields)~="table" then return nil,"preserved HUD mapper settings are incomplete" end
  for index,name in ipairs(mapSettingsRequired) do local field=candidate.map_settings_fields[name]; if candidate.map_settings_field_order[index]~=name or type(field)~="table" or not reusableLabel(field.caption) or not reusableInput(field.input) then return nil,"preserved HUD mapper settings are incomplete" end end
  return true
end
function View:prepareForReuse(settings)
  local valid,why=View.validateReusable(self,settings); if not valid then return nil,why end
  self:bindChatSizeCallbacks()
  self.refresh_page=false; self.refresh_save_error=false
  self:hideAccountInfo()
  self:hidePracticePanel()
  self:hideCharacterInsights(); self:setAssignNotice(nil)
  self:hideRollerSettings(); self:hideRollerResultAlert()
  self.roller_alert_action_callback=nil
  self.settings=settings or self.settings
  self:ensureInventoryTabs()
  self:hideSkillSettings()
  self.skill_settings_saving=false; self.skill_settings_pending_snapshot=nil
  self:bindSkillSettingsCallbacks()
  self:setSkillSortPreferences(self.settings.display)
  self:ensureVersionLabel(); self:renderVersion()
  -- Keep the selected tab, but discard reports from the previous runtime.
  self.tactical_signature=nil; self.tactical_refresh_error=nil
  self.spells_signature=nil; self.spells_content:echo("")
  if self.last_state and (self.last_state.tactical or self.last_state.spells) then
    local current={}
    for k,v in pairs(self.last_state) do if not reportTab(k) then current[k]=v end end
    self.last_state=current
  end
  self.tactical_content:echo("")
  self:setMovementButtons(self.settings.display and self.settings.display.movement_buttons==true)
  self:setCombinedSkillsRunes(not (self.settings.display and self.settings.display.combine_skills_runes==false))
  self:setSkillsRunesTab(savedList(self.settings.display))
  self:bindSkillsRunesCallbacks()
  self.chat_filter_callback=nil; self.chat_order_callback=nil; self.chat_drag=nil; self.map_center_callback=nil; self.color_toggle_callback=nil; self.color_options_callback=nil
  self.color_style_callback=nil; self.color_style_pending_config=nil; self.color_style_saving=false
  self.custom_highlight_save_callback=nil; self.custom_highlight_delete_callback=nil; self.custom_highlight_pending_config=nil; self.custom_highlight_saving=false
  self.options_action_callback=nil; self.base_ui_status_callback=nil; self.feedback_callback=nil; self.copy_text_callback=nil; self.map_library_action_callback=nil
  self.map_collection_action_callback=nil; self.roller_settings_callback=nil; self.keybindings_settings_callback=nil; self.map_settings_callback=nil; self.map_settings_action_callback=nil
  self.map_zoom_callback=nil; self.map_clear_all_callback=nil
  self:hideRollInsights()
  self.roller_session=nil; self.roller_session_height=nil
  -- Force the first refresh under the new runtime to repaint list content even
  -- when the character data itself did not change across the update.
  self.inventory_signature=nil; self.runes_signature=nil; self.skills_signature=nil
  self.runes_age,self.runes_empty_style,self.runes_low_style=nil,nil,nil
  self.color_menu_visible=false; self.color_settings_visible=false; self.chat_settings_visible=false; self.chat_settings_clear_pending=false; self.keybindings_visible=false; self.help_visible=false; self.roller_settings_visible=false; self.latent_alert_visible=false
  self.map_settings_visible=false; self.feedback_visible=false; self.feedback_sending=false; self.support_visible=false; self.map_library_visible=false
  local methods={"setColorMenuVisible","hideColorSettings","hideChatSettings","hideKeybindingSettings","hideHelp","hideRollerSettings","hideLatentPsionAlert","hideMapSettings","hideFeedback","hideSupport","hideMapLibrary"}
  for _,name in ipairs(methods) do if type(self[name])=="function" then pcall(self[name],self) end end
  -- The explicit hide methods above already cover every overlay and its
  -- children. Recursively walking Geyser's parent/child object graph here made
  -- otherwise safe in-place updates spend seconds traversing UI internals.
  for key,value in pairs(self) do
    if type(key)=="string" and (key:match("^color_menu") or key:match("^color_settings") or key:match("^color_option") or key:match("^option_action") or key:match("^chat_settings") or key:match("^keybinding") or key:match("^help_") or key:match("^roller_") or key:match("^latent_alert") or key:match("^map_settings_") or key:match("^feedback_") or key:match("^support_") or key:match("^map_library_") or key:match("^map_collection_")) and type(value)=="table" and type(value.hide)=="function" then pcall(value.hide,value) end
  end
  if type(self.root.show)=="function" then pcall(self.root.show,self.root) end
  self:hideSkillSettings()
  self:setChatVisible(self.settings.chat and self.settings.chat.visible)
  self:setChatPresentation(not (self.settings.chat and self.settings.chat.capture_outgoing==false),true)
  self:setVisibilityDisplay(not (self.settings.display and self.settings.display.visibility_status==false))
  self.chat_sound_status_text=nil
  self:setChatSounds(self.settings.chat and self.settings.chat.sounds)
  return true
end
-- Command line actions live in Mudlet independently of the Geyser widget.
-- Release only when destroying the view, never on handoff to an update.
local function releaseInput(field)
  if field and field.resetAction then
    pcall(field.hide,field)
    pcall(field.resetAction,field)
  end
end

function View:delete()
  if self._delete_in_progress then return nil,"HUD cleanup is already running." end
  local root=self._pending_delete_root or self.root
  if self.disposed and not root then return true end
  -- Native deletion may deliver callbacks before it returns. Retire this view
  -- first so retained closures cannot save preferences or repaint old labels.
  self.disposed=true; self.chat_settings_visible=false; self.chat_resize_drag=nil; self.chat_size_binding=nil
  if self.floor_controls_styled then
    pcall(setProfileStyleSheet,"")
    self.floor_controls_styled=nil
  end
  pcall(self.stopRollerAlertPreview,self)
  pcall(self.hideRollerResultAlert,self)
  self.roller_settings_visible=false; self.roller_draft=nil; self.roller_alert_status=nil
  pcall(self.hideSkillSettings,self)
  self.character_insights_visible=false; self.assign_notice_text=nil
  self.skill_settings_visible=false; self.skill_settings_draft=nil
  self.skill_settings_saving=false; self.skill_settings_pending_snapshot=nil
  self.roller_session=nil
  for key,value in pairs(self) do if type(key)=="string" and key:match("_callback$") and type(value)=="function" then self[key]=nil end end
  -- Rejected or partially constructed views may lack editor widgets. Their
  -- root still needs deleting before the replacement uses the same names.
  if self.root then pcall(self.hideColorSettings,self) end; self.color_style_callback=nil; self.custom_highlight_save_callback=nil; self.custom_highlight_delete_callback=nil
  -- Preserve the cleanup handle if native deletion throws part way through.
  -- The view stays retired, but a caller can safely retry the remaining cleanup.
  self.root=nil; self._pending_delete_root=root
  if root then
    self._delete_in_progress=true
    releaseInput(self.map_library_search)
    releaseInput(self.account_buttons and self.account_buttons.input)
    releaseInput(self.custom_highlight_phrase)
    for _,fields in ipairs({self.color_style_fields or {},self.custom_highlight_fields or {}}) do
      for _,field in pairs(fields) do releaseInput(field.input) end
    end
    local ok,err=pcall(root.delete,root)
    self._delete_in_progress=nil
    if not ok then error(err,0) end
  end
  self._pending_delete_root=nil
  return true
end
return View
