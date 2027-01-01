local previous=rawget(_G,"DGHUD")
local userSettings=previous and previous.user_settings
-- Carry only a session flag across a package swap, never name input.
local creationPaused
do
  local old=previous and type(previous.controller)=="table" and previous.controller
  local state=old and old.roller and old.roller.state
  creationPaused=old and (old.creation_paused or state and (state.active or state.result_held))
end
local updateReinstallPending=previous and previous._update_reinstall_pending
local viewHandoff=previous and previous._view_handoff
local mainWrapBaseline=previous and (previous._main_wrap_baseline or (type(previous.controller)=="table" and previous.controller.original_main_console_wrap))
local roundtimeHandoff
do
  local controller=previous and type(previous.controller)=="table" and previous.controller
  local tracker=controller and controller.roundtime
  if controller and type(controller.roundtimeHandoff)=="function" then
    local called,snapshot=pcall(controller.roundtimeHandoff,controller)
    if called and type(snapshot)=="table" then roundtimeHandoff=snapshot end
  elseif type(tracker)=="table" and type(tracker.handoff)=="function" then
    local called,snapshot=pcall(tracker.handoff,tracker)
    if called and type(snapshot)=="table" then roundtimeHandoff=snapshot end
  end
  if roundtimeHandoff and controller then
    local character=controller.last_state and controller.last_state.character
    roundtimeHandoff.character=controller.character_entry_name or roundtimeHandoff.character or (character and character.name)
  end
end
local function copyChatEntries(entries,partial)
  -- Capture before replacing loaded modules. A full controller snapshot carries
  -- All thirteen bounded source histories; a view-only fallback carries one visible tab.
  local limit=partial==true and 1000 or 13000
  local source=type(entries)=="table" and entries or {}; local result={}; local first=math.max(1,#source-limit+1)
  for index=first,#source do
    local entry=source[index]
    if type(entry)=="table" then
      local copy={}
      for key,value in pairs(entry) do local kind=type(value); if type(key)=="string" and (kind=="string" or kind=="number" or kind=="boolean") then copy[key]=value end end
      result[#result+1]=copy
    end
  end
  return result
end
local function captureChatHandoff(hud)
  if type(hud)~="table" then return nil end
  local controller=type(hud.controller)=="table" and hud.controller or nil
  local active=controller and type(controller.chat)=="table" and controller.chat or nil
  local handoff
  if active and type(active.handoff)=="function" then local ok,value=pcall(active.handoff,active); if ok and type(value)=="table" then handoff=value end end
  if not handoff and active and type(active.history)=="table" and type(active.history.entries)=="function" then
    local ok,entries=pcall(active.history.entries,active.history,"ALL")
    if ok then handoff={schema=1,character_key=active.currentCharacterKey,filter=active.filter,entries=entries,last_key=active.history.lastKey,last_epoch=active.history.lastEpoch} end
  end
  if not handoff and type(hud._chat_handoff)=="table" then handoff=hud._chat_handoff end
  if not handoff and controller and controller.view and type(controller.view.chat_entries)=="table" then handoff={schema=1,partial=true,character_key="unknown",filter=controller.view.chat_active_filter,entries=controller.view.chat_entries} end
  if type(handoff)~="table" then return nil end
  return {schema=1,partial=handoff.partial==true,character_key=handoff.character_key,filter=handoff.filter,entries=copyChatEntries(handoff.entries,handoff.partial),last_key=handoff.last_key,last_epoch=handoff.last_epoch,last_mental_kind=handoff.last_mental_kind,previous_link_filter=handoff.previous_link_filter}
end
local insightHandoff
do
  local old=previous and type(previous.controller)=="table" and previous.controller.insights
  if old and type(old.handoff)=="function" then
    local ok,value=pcall(old.handoff,old)
    if ok then insightHandoff=value end
  end
end
local chatHandoff=captureChatHandoff(previous)
if updateReinstallPending and previous and type(previous.controller)=="table" then
  -- The replacement package owns this handoff. Detaching the retiring
  -- collection manager also gives pre-0.3.8 HUDs the fast path: their shutdown
  -- cannot serialize the map, while Mudlet's native map remains untouched.
  previous.controller.update_handoff=true
  previous.controller.map_collections=nil
end
if previous and previous.shutdown then pcall(previous.shutdown) end
local keybindingRetiredIds=previous and type(previous.controller)=="table" and previous.controller.keybinding_retired_ids or nil
local chat=previous and type(previous.chat)=="table" and previous.chat or {}
chat.capture=function() return nil,"chatbox is not running" end
chat.setFilter=function() return nil,"chatbox is not running" end
chat.status=function() return nil,"HUD is not running" end
DGHUD = {user_settings=userSettings,chat=chat,_update_reinstall_pending=updateReinstallPending,_view_handoff=viewHandoff,_chat_handoff=chatHandoff,_main_wrap_baseline=mainWrapBaseline}
local moduleNames={"defaults","keybindings","command_parser","command_collector","chat_parser","chat_history","chat_storage","chat_controller","chat_sounds","output_colorizer","posture_tracker","needs_tracker","autoroller","game_clock","navigation","mapper_model","map_adapter","map_transfer","map_catalog","map_collections","map_cleanup","map_diagnostics","failure_report","automapper","special_transition","map_walker","state","settings","sha256","release","events","layout","view","mudlet_adapter","main","updater"}
moduleNames[#moduleNames+1]="color_styles"; moduleNames[#moduleNames+1]="color_preferences"; moduleNames[#moduleNames+1]="travel_highlights"; moduleNames[#moduleNames+1]="roundtime"
moduleNames[#moduleNames+1]="skill_display"
moduleNames[#moduleNames+1]="skill_sort"; moduleNames[#moduleNames+1]="skill_settings_view"
moduleNames[#moduleNames+1]="roundtime_check"
moduleNames[#moduleNames+1]="equipment_tracker"
moduleNames[#moduleNames+1]="autoroller_audio"; moduleNames[#moduleNames+1]="autoroller_alerts"
moduleNames[#moduleNames+1]="roll_context"; moduleNames[#moduleNames+1]="roll_history"
for _,name in ipairs({'tactical','prepared_spells','refresh_reports','refresh_policy','options_view','refresh_view','hud_load','quiet_refresh','roll_builds','roll_rules','assign_assistant','character_insights','stat_log','stat_import','stat_progress','practice_records','skill_outcomes','stance_insights','combat_details','insight_details_view','combat_events','recovery_events','hunt','hunt_history','character_dashboard','training_assistant','smart_alerts','healing_estimate','character_storage','character_insights_view','shop_parser','shopping','server_time','character_roster','training_returns','character_sheet','bank_observer','shop_stock','account_tools','account_reports','account_view','journal','journal_view','repairs','inventory_care_view','backpack'}) do moduleNames[#moduleNames+1]=name end
moduleNames[#moduleNames+1]="roll_insights"; moduleNames[#moduleNames+1]="roll_insights_view"
moduleNames[#moduleNames+1]="quick_actions"; moduleNames[#moduleNames+1]="rune_variables"
moduleNames[#moduleNames+1]="rune_limits"; moduleNames[#moduleNames+1]="rune_learning"
moduleNames[#moduleNames+1]="list_order"; moduleNames[#moduleNames+1]="list_order_view"
moduleNames[#moduleNames+1]="magic_pins"; moduleNames[#moduleNames+1]="list_pins"; moduleNames[#moduleNames+1]="pinned_magic_display"
moduleNames[#moduleNames+1]="chat_channels"
moduleNames[#moduleNames+1]="chat_outgoing"; moduleNames[#moduleNames+1]="visibility_tracker"
moduleNames[#moduleNames+1]="chat_size"
moduleNames[#moduleNames+1]="wealth_display"
moduleNames[#moduleNames+1]="world_import"
moduleNames[#moduleNames+1]="world_mapper"
moduleNames[#moduleNames+1]="world_walker"
moduleNames[#moduleNames+1]="world_label_layout"
moduleNames[#moduleNames+1]="world_places"
moduleNames[#moduleNames+1]="travel"
moduleNames[#moduleNames+1]="world_preview"
moduleNames[#moduleNames+1]="world_window"
moduleNames[#moduleNames+1]="world_embed"
moduleNames[#moduleNames+1]="world_map"
moduleNames[#moduleNames+1]="world_drawing"
moduleNames[#moduleNames+1]="world_canvas"
moduleNames[#moduleNames+1]="world_large"
moduleNames[#moduleNames+1]="world_picker"
moduleNames[#moduleNames+1]="map_review"
moduleNames[#moduleNames+1]="map_list"
moduleNames[#moduleNames+1]="map_panel"
moduleNames[#moduleNames+1]="trainer_advisor"
for _,name in ipairs(moduleNames) do package.loaded[name]=nil end
local defaults=require("defaults")
local Settings=require("settings")
local Adapter=require("mudlet_adapter")
local Main=require("main")
local Updater=require("updater")
local Storage=require("chat_storage")
if Adapter.prepareDataDirectory then
  local called,prepared,prepareMessage=pcall(Adapter.prepareDataDirectory)
  if not called or not prepared or prepareMessage then pcall(cecho,"\n<yellow>[DGHUD]<reset> Persistent data preparation warning: "..tostring((not called and prepared) or prepareMessage or "filesystem is unavailable").."\n") end
end
if type(userSettings)~="table" then userSettings={} end
if Adapter.loadColorSettings then
  local called,persisted,colorErr=pcall(Adapter.loadColorSettings)
  if called and type(persisted)=="table" then userSettings.colorization=persisted
  elseif not called or colorErr then pcall(cecho,"\n<yellow>[DGHUD]<reset> Color settings could not be loaded; existing colors retained.\n")
  elseif type(userSettings.colorization)=="table" and Adapter.saveColorSettings then
    -- Migrate explicit pre-editor choices once, before a cold restart can
    -- discard their old in-memory-only storage. Never overwrite a bad file.
    local saved,value=pcall(Adapter.saveColorSettings,Adapter,userSettings.colorization)
    if not saved or not value then pcall(cecho,"\n<yellow>[DGHUD]<reset> Existing color choices are active but could not be saved for restart.\n") end
  end
end
if userSettings.update==nil then local persisted=Adapter.loadUpdateSettings and Adapter.loadUpdateSettings(); if type(persisted)=="table" then userSettings.update=persisted end end
do local persisted=Adapter.loadRollerSettings and Adapter.loadRollerSettings(); if type(persisted)=="table" then userSettings.roller=persisted end end
local persistedMapper=Adapter.loadMapperSettings and Adapter.loadMapperSettings()
if type(persistedMapper)=="table" then
  userSettings.mapper=type(userSettings.mapper)=="table" and userSettings.mapper or {}
  for key,value in pairs(persistedMapper) do
    if key=="transition_submaps" and type(value)=="table" then
      userSettings.mapper.transition_submaps=type(userSettings.mapper.transition_submaps)=="table" and userSettings.mapper.transition_submaps or {}
      for category,enabled in pairs(value) do userSettings.mapper.transition_submaps[category]=enabled==true end
    elseif userSettings.mapper[key]==nil then userSettings.mapper[key]=value end
  end
end
local persistedDisplay=Adapter.loadDisplaySettings and Adapter.loadDisplaySettings()
if type(persistedDisplay)=="table" then
  userSettings.display=type(userSettings.display)=="table" and userSettings.display or {}
  for key,value in pairs(persistedDisplay) do
    if key~="main_skills" or type(value)=="boolean" then userSettings.display[key]=value end
  end
end
local persistedChat=Adapter.loadChatSettings and Adapter.loadChatSettings()
if type(persistedChat)=="table" then
  userSettings.chat=type(userSettings.chat)=="table" and userSettings.chat or {}
  userSettings.chat.tab_order=persistedChat.tab_order
  if type(persistedChat.combined_tab_order)=="table" then userSettings.chat.combined_tab_order=persistedChat.combined_tab_order end
  for _,key in ipairs({"visible","capture_outgoing"}) do
    if type(persistedChat[key])=="boolean" then userSettings.chat[key]=persistedChat[key] end
  end
  if type(persistedChat.all_sources)=="table" then userSettings.chat.all_sources=persistedChat.all_sources end
  if type(persistedChat.hide_from_main)=="table" then userSettings.chat.hide_from_main=persistedChat.hide_from_main end
end
if type(persistedChat)=="table" and type(persistedChat.sounds)=="table" then userSettings.chat.sounds=persistedChat.sounds end
if type(persistedChat)=="table" and persistedChat.size_mode~=nil then
  userSettings.chat.size_mode=persistedChat.size_mode; userSettings.chat.height_pixels=persistedChat.height_pixels
end
local persistedKeys=Adapter.loadKeybindingSettings and Adapter.loadKeybindingSettings()
if type(persistedKeys)=="table" then userSettings.keybindings=persistedKeys end
DGHUD.user_settings=userSettings
local function applyUserSettings()
  local ok,resolvedSettings,migratedSettings=pcall(Settings.resolve,defaults,DGHUD.user_settings or {})
  if not ok then return nil,resolvedSettings end
  DGHUD.user_settings=migratedSettings
  DGHUD.settings=resolvedSettings
  if DGHUD.controller then DGHUD.controller.settings=resolvedSettings end
  if DGHUD.updater then DGHUD.updater.settings=resolvedSettings end
  return true
end
local applied,applyErr=applyUserSettings()
if not applied then error(applyErr) end
DGHUD.chatStorageApi=Storage.mudletApi(getMudletHomeDir(),"DGHUDData")
local adapter=Adapter.new()
if type(keybindingRetiredIds)=="table" then adapter._dghudRetiredKeyIds=keybindingRetiredIds end
DGHUD.controller=Main.new(adapter,DGHUD.settings,viewHandoff,chatHandoff,roundtimeHandoff)
DGHUD.controller.insight_handoff=insightHandoff
DGHUD.controller.creation_paused=creationPaused or nil
if tonumber(mainWrapBaseline) and tonumber(mainWrapBaseline)>=1 then DGHUD.controller.original_main_console_wrap=math.floor(tonumber(mainWrapBaseline)) end
if defaults.developer_build then
  local function reportDeveloperBuild()
    local client=type(setMapFloorControlsVisible)=="function" and "Mudlet DGHUD Dev" or "standard Mudlet"
    cecho("\n<gold>[DGHUD DEV]<reset> "..defaults.edition.." "..defaults.version.." in "..client..".\n")
    return true
  end
  DGHUD.updater={check=reportDeveloperBuild,update=reportDeveloperBuild}
else
  DGHUD.updater=Updater.new(DGHUD.controller.adapter,DGHUD.settings)
end
DGHUD.controller.updater=DGHUD.updater
Main.installChatApi(DGHUD)
function DGHUD.start() return DGHUD.controller:start() end
function DGHUD.shutdown() return DGHUD.controller:shutdown() end
function DGHUD.reload()
  local applied,err=applyUserSettings()
  if not applied then return nil,err end
  return DGHUD.controller:reload()
end
function DGHUD.healthCheck()
  return DGHUD.controller:healthCheck()
end
local started,startErr=DGHUD.start()
if not started then error("DGHUD startup failed: "..tostring(startErr or "unknown error"),0) end
DGHUD._view_handoff=nil
DGHUD._chat_handoff=nil
DGHUD._main_wrap_baseline=nil
local installedController=DGHUD.controller
local function maintainRecoveryCompanion()
  local hud=rawget(_G,"DGHUD")
  if type(hud)~="table" or hud.controller~=installedController then return end
  local adapter=hud.controller and hud.controller.adapter
  if adapter and adapter.ensureRecoveryPackage then pcall(adapter.ensureRecoveryPackage,adapter) end
end
-- Recovery maintenance is independent of HUD readiness. Let package import and
-- Mudlet's mandatory profile save finish before doing any companion I/O.
if not defaults.developer_build then
  if type(rawget(_G,"tempTimer"))=="function" then tempTimer(0,maintainRecoveryCompanion) else maintainRecoveryCompanion() end
end
