local SHA=require("sha256")
local SkillSort=require("skill_sort")
local Channels=require("chat_channels")
local ChatSize=require("chat_size")
local Settings={CURRENT_SCHEMA=1}
-- Only these read-only game commands can be scheduled. Never use a saved
-- string as a command or pass through extra keys from the preferences file.
Settings.refreshCommands={"skills","tac","status","inventory","delay","info","info religion","info runespells","info languages","time","info magick"}
Settings.refreshIntervals={15,30,60,120,240,0}
local profiles={Normal="Practice",Practice="Hunting",Hunting="Minimal",Minimal="Adaptive",Adaptive="Normal"}
function Settings.profile(value)
  return profiles[value] and value or "Normal"
end
function Settings.nextProfile(value) return profiles[Settings.profile(value)] end
-- Commands keep their own switches. Presets only slow down stable reports.
function Settings.cadence(mode,key,period)
  if period==0 then return 0 end
  local minimum
  if mode=="Idle" then minimum=300
  elseif mode=="Shopping" then
    minimum=({inventory=period,["info magick"]=period,["info runespells"]=60,stat=60,delay=60})[key] or 300
  elseif mode=="Combat" then
    minimum=({tac=period,stat=period,delay=period,skill=60,inventory=60,["info magick"]=60})[key] or 300
  elseif mode=="Training" then
    minimum=({skill=period,stat=period,delay=period,tac=60,inventory=120})[key] or 300
  elseif mode=="Exploring" then
    minimum=({tac=period,stat=60,inventory=60,info=120,time=120,delay=60})[key] or 300
  elseif mode=="Practice" then
    minimum=({inventory=180,info=180,["info religion"]=300,["info runespells"]=300,["info languages"]=300,time=300,["info magick"]=300})[key]
  elseif mode=="Hunting" then
    minimum=({skill=120,info=180,["info religion"]=300,["info runespells"]=300,["info languages"]=300,time=300})[key]
  elseif mode=="Minimal" then
    minimum=key=="skill" and 120 or 300
  end
  return math.max(period,minimum or period)
end
function Settings.refreshSeconds(value)
  for _,seconds in ipairs(Settings.refreshIntervals) do if value==seconds then return seconds end end
  return 60
end
function Settings.manualRefreshOnly(display)
  return display and display.refresh_on_login==false and display.auto_refresh_seconds==0
end
function Settings.refreshSections(value)
  local sections={}
  for _,key in ipairs(Settings.refreshCommands) do
    sections[key]=type(value)~="table" or value[key]~=false
  end
  -- Preserve all-off profiles saved before TIME or INFO LANGUAGES existed.
  if type(value)=="table" then
    for key,on in pairs(sections) do
      if on and (value[key]~=nil or (key~="time" and key~="info languages")) then return sections end
    end
    sections.time=false
    sections["info languages"]=false
  end
  return sections
end
local function copy(value,seen)
  if type(value)~="table" then return value end
  seen=seen or {}; if seen[value] then return seen[value] end
  local result={}; seen[value]=result; for k,v in pairs(value) do result[copy(k,seen)]=copy(v,seen) end; return result
end
local function overlay(target,source)
  for k,v in pairs(source or {}) do if type(v)=="table" and type(target[k])=="table" then overlay(target[k],v) else target[k]=copy(v) end end
end
function Settings.merge(defaults,overrides) local result=copy(defaults or {}); overlay(result,overrides or {}); return result end
local function canonical(value)
  local kind=type(value)
  if kind~="table" then return kind..":"..tostring(value) end
  local keys={}; for key in pairs(value) do keys[#keys+1]=tostring(key) end; table.sort(keys)
  local parts={"{"}; for _,key in ipairs(keys) do parts[#parts+1]=key; parts[#parts+1]="="; parts[#parts+1]=canonical(value[key]); parts[#parts+1]=";" end; parts[#parts+1]="}"; return table.concat(parts)
end
function Settings.viewSettingsContract(settings)
  return SHA.hex(canonical({theme=type(settings)=="table" and settings.theme or {}}))
end
function Settings.migrate(input)
  local result=copy(input or {}); local changed=false; local schema=tonumber(result.schema) or 0
  if schema<1 then result.update=result.update or {}; result.update.auto_apply=false; result.auto_update=nil; result.schema=1; changed=true end
  local minimums=type(result.roller)=="table" and result.roller.min_stats or nil
  if type(minimums)=="table" then
    -- Carry forward saved thresholds in the two renamed characteristic slots.
    if minimums.PRE==nil and minimums.VOI~=nil then minimums.PRE=minimums.VOI; changed=true end
    if minimums.LUK==nil and minimums.APP~=nil then minimums.LUK=minimums.APP; changed=true end
  end
  local chat=type(result.chat)=="table" and result.chat or nil
  if chat then
    if type(chat.tab_order)=="table" then
      local order=Channels.tabOrder(chat.tab_order)
      local differs=#order~=#chat.tab_order
      for index,value in ipairs(order) do if value~=chat.tab_order[index] then differs=true end end
      if differs then chat.tab_order=order; changed=true end
    end
    if type(chat.all_sources)=="table" then
      local sources=Channels.allSources(chat.all_sources)
      for key,value in pairs(sources) do if chat.all_sources[key]~=value then changed=true end end
      if chat.all_sources.ESP~=nil or chat.all_sources.CONTACT~=nil then changed=true end
      chat.all_sources=sources
    end
  end
  local colors=type(result.colorization)=="table" and result.colorization or nil
  if colors and colors.highlights_enabled~=nil then
    for _,name in ipairs({"portal","presence","attack","damage","danger","recovery","upkeep","spell","discovery","illumination","notice","world","skills"}) do
      local key=name.."_enabled"; if colors[key]==nil then colors[key]=colors.highlights_enabled~=false; changed=true end
    end
  end
  return result,changed
end
function Settings.resolve(defaults,input)
  local migrated,changed=Settings.migrate(input)
  local resolved=Settings.merge(defaults,migrated)
  if type(resolved.chat)=="table" then
    if resolved.chat.size_mode~=nil or resolved.chat.height_pixels~=nil then
      resolved.chat.size_mode=ChatSize.mode(resolved.chat)
      resolved.chat.height_pixels=resolved.chat.size_mode=="custom" and ChatSize.clamp(resolved.chat.height_pixels) or nil
    end
    if type(resolved.chat.capture_outgoing)~="boolean" then resolved.chat.capture_outgoing=true end
    -- LINK is standard even for profiles saved as separate in v0.3.103.
    -- Raw channel history, ALL inclusion, and alert choices stay unchanged.
    resolved.chat.combine_links=true
    resolved.chat.hide_from_main=Channels.mainFilters(resolved.chat.hide_from_main)
    if type(resolved.chat.combined_tab_order)=="table" then resolved.chat.combined_tab_order=Channels.combinedTabOrder(resolved.chat.combined_tab_order) end
  end
  if type(resolved.chat)=="table" and type(resolved.chat.tab_order)=="table" then resolved.chat.tab_order=Channels.tabOrder(resolved.chat.tab_order) end
  resolved.display=type(resolved.display)=="table" and resolved.display or {}
  if type(resolved.display.visibility_status)~="boolean" then resolved.display.visibility_status=true end
  for _,key in ipairs({"shoprenew","shoprenewall","shoprenewmissing","trainall"}) do
    if type(resolved.display[key])~="boolean" then resolved.display[key]=true end
  end
  resolved.display.movement_buttons=resolved.display.movement_buttons==true
  resolved.display.refresh_profile=Settings.profile(resolved.display.refresh_profile)
  resolved.display.avoid_falls=resolved.display.avoid_falls==true
  resolved.display.refresh_on_login=resolved.display.refresh_on_login~=false
  resolved.display.smart_refresh=resolved.display.smart_refresh==true
  resolved.display.auto_refresh_seconds=Settings.refreshSeconds(resolved.display.auto_refresh_seconds)
  resolved.display.auto_refresh_sections=Settings.refreshSections(resolved.display.auto_refresh_sections)
  if type(resolved.display.combine_skills_runes)~="boolean" then resolved.display.combine_skills_runes=true end
  if resolved.display.skills_runes_tab~="skills" and resolved.display.skills_runes_tab~="runes" and resolved.display.skills_runes_tab~="spells" and resolved.display.skills_runes_tab~="tactical" then resolved.display.skills_runes_tab="skills" end
  for _,key in ipairs({"main_skill_sort","sidebar_skill_sort"}) do
    resolved.display[key]=SkillSort.normalize(resolved.display[key])
  end
  -- Release identity and compatibility values belong to the installed package,
  -- never to a persisted user override from an older release.
  for _,key in ipairs({"view_schema","view_contract","edition","package_name","version","github","developer_build","world_map"}) do resolved[key]=copy(defaults and defaults[key]) end
  if resolved.developer_build then
    resolved.update=type(resolved.update)=="table" and resolved.update or {}
    resolved.update.auto_apply=false
  end
  resolved.view_settings_contract=Settings.viewSettingsContract(resolved)
  return resolved,migrated,changed
end
function Settings.colorEnabled(settings)
  local colorization=type(settings)=="table" and settings.colorization or nil
  return not (type(colorization)=="table" and colorization.enabled==false)
end
function Settings.setColorEnabled(userSettings,enabled)
  userSettings=type(userSettings)=="table" and userSettings or {}
  userSettings.colorization=type(userSettings.colorization)=="table" and userSettings.colorization or {}
  userSettings.colorization.enabled=enabled~=false
  return userSettings
end
function Settings.autoUpdateEnabled(settings)
  local update=type(settings)=="table" and settings.update or nil
  return type(update)=="table" and update.auto_apply==true
end
return Settings
