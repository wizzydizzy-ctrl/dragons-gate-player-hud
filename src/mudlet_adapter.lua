local View=require("view"); local Storage=require("chat_storage"); local MapAdapter=require("map_adapter")
local SkillSort=require("skill_sort")
local SHA256
local function sha256Hex(payload,continueWork)
  if not SHA256 then SHA256=require("sha256") end
  return SHA256.hex(payload,continueWork)
end
local Adapter={recovery_version="1.7.0"}; Adapter.__index=Adapter
local function settingsBase()
  local fs=require("character_storage").filesystem()
  if not fs or type(fs.mkdir)~="function" then return nil,"filesystem is unavailable" end
  local base=Adapter.dataBase()
  local ok,made=pcall(fs.mkdir,base)
  if not ok or not made then
    local inspect=fs.symlinkattributes or fs.attributes
    local checked,mode=pcall(inspect,base,"mode")
    if not checked or mode~="directory" then return nil,"could not open DGHUDData" end
  end
  return base
end
function Adapter.dataBase(home) return tostring(home or getMudletHomeDir()):gsub("[/\\]+$","").."/DGHUDData" end
function Adapter.prepareDataDirectory(home)
  local lfs=require("character_storage").filesystem()
  home=tostring(home or getMudletHomeDir()):gsub("[/\\]+$","")
  local target=Adapter.dataBase(home)
  local inspect=lfs and lfs.symlinkattributes
  if type(inspect)~="function" or type(lfs.mkdir)~="function" then return nil,"filesystem is unavailable" end
  local function mode(path)
    local ok,value,message,code=pcall(inspect,path,"mode")
    if not ok then return nil,tostring(value) end
    if value==nil and message then
      local lower=tostring(message):lower()
      if tonumber(code)~=2 and not lower:find("no such file",1,true) and not lower:find("cannot find the file",1,true) then return nil,tostring(message) end
    end
    return value
  end
  local function ensure(path)
    local current,currentErr=mode(path); if currentErr then return nil,currentErr end
    if current=="directory" then return true end
    if current~=nil then return nil,"path is not a directory" end
    local called,made,makeErr=pcall(lfs.mkdir,path); if called and made then return true end
    local retry,retryErr=mode(path); if retry=="directory" then return true end
    return nil,tostring((not called and made) or makeErr or retryErr or "could not create directory")
  end
  local made,makeErr=ensure(target); if not made then return nil,"could not create persistent HUD data directory: "..tostring(makeErr) end
  local legacy=home.."/DragonsGateHUD"
  local legacyMode,legacyErr=mode(legacy); if legacyErr then return nil,"could not inspect legacy HUD data: "..legacyErr end
  if legacyMode==nil then return true end
  if legacyMode~="directory" then return nil,"legacy HUD data path is not a directory" end
  local packageFiles={['DragonsGateHUD.xml']=true,['DGHUDRuntime.lua']=true,['WorldMap.json']=true,['config.lua']=true}
  local function readChunk(file)
    local ok,chunk,readErr=pcall(file.read,file,65536)
    if not ok then return nil,tostring(chunk),false end
    if chunk==nil and readErr then return nil,tostring(readErr),false end
    return chunk,nil,true
  end
  local function filesEqual(first,second)
    local left,leftErr=io.open(first,"rb"); if not left then return nil,tostring(leftErr) end
    local right,rightErr=io.open(second,"rb"); if not right then left:close(); return nil,tostring(rightErr) end
    while true do
      local a,aErr,aOK=readChunk(left); local b,bErr,bOK=readChunk(right)
      if not aOK or not bOK then left:close(); right:close(); return nil,aErr or bErr end
      if a~=b then left:close(); right:close(); return false end
      if a==nil then left:close(); right:close(); return true end
    end
  end
  local temporaryCounter=0
  local function temporaryPath(destination)
    for _=1,1000 do
      temporaryCounter=temporaryCounter+1
      local candidate=destination..".dghud-tmp-"..temporaryCounter
      local candidateMode,candidateErr=mode(candidate); if candidateErr then return nil,candidateErr end
      if candidateMode==nil then return candidate end
    end
    return nil,"could not reserve a unique migration staging path"
  end
  local function copyFile(source,destination)
    local destinationMode,destinationErr=mode(destination); if destinationErr then return nil,destinationErr end
    if destinationMode=="file" then
      local same,sameErr=filesEqual(source,destination); if same==nil then return nil,sameErr end
      if same then return true end
      return nil,"persistent destination differs; run the DGHUD safe-upgrade bridge"
    end
    if destinationMode~=nil then return nil,"persistent destination has the wrong type" end
    local input,inputErr=io.open(source,"rb"); if not input then return nil,tostring(inputErr) end
    local temporary,tempErr=temporaryPath(destination); if not temporary then input:close(); return nil,tempErr end
    local output,outputErr=io.open(temporary,"wb"); if not output then input:close(); return nil,tostring(outputErr) end
    while true do
      local chunk,readErr,readOK=readChunk(input)
      if not readOK then input:close(); output:close(); os.remove(temporary); return nil,readErr end
      if chunk==nil then break end
      local writeOK,wrote,writeErr=pcall(output.write,output,chunk)
      if not writeOK or not wrote then input:close(); output:close(); os.remove(temporary); return nil,tostring((not writeOK and wrote) or writeErr or "could not write copied data") end
    end
    input:close(); local closeOK,closed,closeErr=pcall(output.close,output)
    if not closeOK or closed==nil then os.remove(temporary); return nil,tostring((not closeOK and closed) or closeErr or "could not close copied data") end
    local same,verifyErr=filesEqual(source,temporary); if not same then os.remove(temporary); return nil,verifyErr or "copied data verification failed" end
    local renameOK,installed,installErr=pcall(os.rename,temporary,destination)
    if not renameOK or not installed then os.remove(temporary); return nil,tostring((not renameOK and installed) or installErr) end
    return true
  end
  local function copyTree(source,destination,depth)
    if depth>12 then return nil,"legacy data nesting exceeds the migration limit" end
    local sourceMode,sourceErr=mode(source); if sourceErr then return nil,sourceErr end
    if sourceMode==nil then return true end
    if sourceMode=="file" then return copyFile(source,destination) end
    if sourceMode~="directory" then return nil,"legacy data contains an unsupported filesystem entry" end
    local ok,err=ensure(destination); if not ok then return nil,err end
    local opened,iterator,state=pcall(lfs.dir,source); if not opened or type(iterator)~="function" then return nil,"could not inspect legacy HUD data" end
    for name in iterator,state do
      if name~="." and name~=".." then
        if type(name)~="string" or name:find("[/\\]") then return nil,"legacy data contains an unsafe name" end
        local copied,copyErr=copyTree(source.."/"..name,destination.."/"..name,depth+1); if not copied then return nil,copyErr end
      end
    end
    return true
  end
  local warnings={}
  local opened,iterator,state=pcall(lfs.dir,legacy); if not opened or type(iterator)~="function" then return true,"could not inspect legacy HUD data" end
  for name in iterator,state do
    if name~="." and name~=".." and not packageFiles[name] then
      local copied,copyErr=copyTree(legacy.."/"..name,target.."/"..name,1)
      if not copied then warnings[#warnings+1]=tostring(name)..": "..tostring(copyErr) end
    end
  end
  return true,#warnings>0 and table.concat(warnings,"; ") or nil
end
function Adapter.markUpdateHandoff(hud,destinationSchema,destinationContract)
  if type(hud)~="table" then return nil end
  hud._update_reinstall_pending=true
  local destination=tonumber(destinationSchema); local contract=type(destinationContract)=="string" and destinationContract:match("^[0-9a-fA-F]+$") and #destinationContract==64 and destinationContract or nil; local controller=type(hud.controller)=="table" and hud.controller or nil
  local existing=hud._view_handoff
  local existingValid=contract~=nil and type(existing)=="table" and tonumber(existing.schema)==destination and existing.contract==contract and type(existing.settings_contract)=="string" and #existing.settings_contract==64 and type(existing.view)=="table" and existing.view.root~=nil and existing.view.view_contract==contract and existing.view.view_settings_contract==existing.settings_contract
  if controller then
    controller.update_handoff=true
    local keybindings=type(controller.keybindings)=="table" and controller.keybindings or nil
    if keybindings then
      local retired=type(keybindings.retiredIds)=="table" and keybindings.retiredIds or {}
      keybindings.retiredIds=retired
      for _,id in pairs(type(keybindings.ids)=="table" and keybindings.ids or {}) do
        retired[id]=true; retired[tostring(id)]=true
      end
      controller.keybinding_retired_ids=retired
    end
    if type(controller.chat)=="table" and type(controller.chat.handoff)=="function" then
      local captured,snapshot=pcall(controller.chat.handoff,controller.chat)
      if captured and type(snapshot)=="table" then hud._chat_handoff=snapshot end
    end
    local sourceSchema=hud.settings and tonumber(hud.settings.view_schema); local sourceContract=hud.settings and hud.settings.view_contract; local settingsContract=hud.settings and hud.settings.view_settings_contract
    if contract and sourceSchema and sourceSchema==destination and sourceContract==contract and type(settingsContract)=="string" and #settingsContract==64 and controller.view and controller.view.root and controller.view.view_contract==contract and controller.view.view_settings_contract==settingsContract then
      hud._view_handoff={schema=sourceSchema,contract=sourceContract,settings_contract=settingsContract,view=controller.view}; controller.update_preserve_view=true
    elseif not existingValid then
      hud._view_handoff=nil; controller.update_preserve_view=nil
    end
  end
  return hud._view_handoff
end
function Adapter.updateBase(home) return home.."/DGHUDUpdater" end
function Adapter.updateArchivePath(home) return Adapter.updateBase(home).."/staging/DragonsGateHUD.mpackage" end
function Adapter.isCanonicalArchivePath(path)
  local normalized=tostring(path or ""):gsub("\\","/")
  return normalized:match("([^/]+)$")=="DragonsGateHUD.mpackage"
end
function Adapter.verifyArchive(payload,digest) return type(payload)=="string" and type(digest)=="string" and sha256Hex(payload)==digest end
function Adapter.nativeHashSpec(osName,path)
  osName=tostring(osName or ""):lower()
  if osName=="mac" or osName=="macos" or osName=="osx" then return "/usr/bin/shasum",{"-a","256",path} end
  if osName=="linux" or osName=="freebsd" or osName=="openbsd" or osName=="netbsd" then return "/usr/bin/sha256sum",{path} end
  if osName=="windows" then
    local root=os.getenv("SystemRoot") or os.getenv("WINDIR") or "C:\\Windows"
    return root.."\\System32\\certutil.exe",{"-hashfile",path,"SHA256"}
  end
end
function Adapter.parseNativeHash(output)
  output=tostring(output or "")
  for line in (output.."\n"):gmatch("([^\r\n]*)[\r\n]+") do
    local compact=line:gsub("%s",""):lower()
    if #compact==64 and compact:match("^[0-9a-f]+$") then return compact end
  end
  for token in output:gmatch("%x+") do if #token==64 then return token:lower() end end
end
function Adapter.manifestUrl(github,nonce)
  return "https://github.com/"..github.owner.."/"..github.repository.."/releases/latest/download/manifest.json"
end
function Adapter.latestReleaseUrl(github)
  return "https://api.github.com/repos/"..github.owner.."/"..github.repository.."/releases/latest"
end
function Adapter.versionManifestUrl(github,version,nonce)
  return "https://github.com/"..github.owner.."/"..github.repository.."/releases/download/v"..tostring(version).."/manifest.json"
end
function Adapter.sameDownloadPath(actual,expected)
  local function normalize(value)
    value=tostring(value or ""):gsub("^file://",""):gsub("\\","/"):gsub("/+","/")
    return value
  end
  local left,right=normalize(actual),normalize(expected)
  if left==right then return true end
  if left:match("^%a:/") and right:match("^%a:/") then return left:lower()==right:lower() end
  return false
end
local updateNonce=0
function Adapter.new() return setmetatable({},Adapter) end
function Adapter:getBorders() return getBorderLeft(),getBorderTop(),getBorderRight(),getBorderBottom() end
function Adapter:getWindowSize() return getMainWindowSize() end
function Adapter:setBorders(l,t,r,b) setBorderLeft(l);setBorderTop(t);setBorderRight(r);setBorderBottom(b) end
-- Mudlet 5's optional starter dock owns its own persistent hide/show choice.
-- Never use expandAlias here: without that package it could send text to the MUD.
function Adapter:baseUIStatus(api)
  local base=rawget(api or _G,"BaseUI")
  if type(base)~="table" or type(base.settings)~="table" or type(base.show)~="function" or (type(base.standAside)~="function" and type(base.hide)~="function") then
    return {available=false,visible=false,fresh=false}
  end
  local saved=base.settings
  return {available=true,visible=saved.hidden~=true and saved.standingAside==nil,fresh=saved.hidden==nil and saved.standingAside==nil}
end
function Adapter:setBaseUIVisible(visible,api)
  if type(visible)~="boolean" then return nil,"Mudlet starter UI visibility must be on or off" end
  local base=rawget(api or _G,"BaseUI")
  if type(base)~="table" or type(base.settings)~="table" or type(base.show)~="function" or (type(base.standAside)~="function" and type(base.hide)~="function") then
    return nil,"Mudlet's starter UI is not installed in this profile"
  end
  local ok,err
  if visible then ok,err=pcall(base.show)
  elseif type(base.standAside)=="function" then
    -- Unlike hide(), standing aside lets Mudlet restore its starter dock if
    -- this HUD package is ever uninstalled. An explicit show() still wins.
    ok,err=pcall(base.standAside,nil,"DragonsGateHUD")
  else ok,err=pcall(base.hide) end
  if not ok then return nil,"Could not change Mudlet's starter UI: "..tostring(err) end
  local shown=base.settings.hidden~=true and base.settings.standingAside==nil
  if shown~=visible then return nil,"Mudlet's starter UI did not confirm the change" end
  return true
end
function Adapter:getMainConsoleWrap(api)
  api=api or _G
  if type(api.getWindowWrap)~="function" then return nil end
  local ok,value=pcall(api.getWindowWrap,"main")
  value=ok and tonumber(value) or nil
  return value and value>=1 and math.floor(value) or nil
end
function Adapter:mainConsoleWrapColumns(pixelWidth,allowance,api)
  api=api or _G
  pixelWidth=math.max(1,tonumber(pixelWidth) or 1)
  allowance=math.max(0,tonumber(allowance) or 0)
  -- When Mudlet has already committed the new border geometry, its native
  -- column count accounts for platform DPI, frame styling, and scrollbars
  -- more accurately than any fixed pixel estimate. Reject stale geometry
  -- after a large resize and fall back to the known responsive width below.
  if type(api.getMainConsoleWidth)=="function" and type(api.getColumnCount)=="function" then
    local widthOK,liveWidth=pcall(api.getMainConsoleWidth)
    local columnsOK,liveColumns=pcall(api.getColumnCount,"main")
    liveWidth=widthOK and tonumber(liveWidth) or nil; liveColumns=columnsOK and tonumber(liveColumns) or nil
    local tolerance=math.max(32,pixelWidth*.04)
    if liveWidth and liveWidth>0 and liveColumns and liveColumns>0 and math.abs(liveWidth-pixelWidth)<=tolerance then
      return math.max(1,math.min(1000,math.floor(liveColumns)-1))
    end
  end
  local cellWidth
  if type(api.calcFontSize)=="function" then
    local ok,value=pcall(api.calcFontSize,"main")
    if ok and tonumber(value) and tonumber(value)>0 then cellWidth=tonumber(value) end
  end
  -- calcFontSize(window) is available in Mudlet 5.x. Keep a conservative
  -- fallback so a missing font metric never prevents the HUD from loading.
  cellWidth=cellWidth or 8
  return math.max(1,math.min(1000,math.floor(math.max(1,pixelWidth-allowance)/cellWidth)))
end
function Adapter:setMainConsoleWrap(columns,api)
  api=api or _G; columns=math.max(1,math.floor(tonumber(columns) or 1))
  if type(api.setWindowWrap)~="function" then return nil,"main-console wrapping is unavailable" end
  if self:getMainConsoleWrap(api)==columns then return columns end
  local ok,result=pcall(api.setWindowWrap,"main",columns)
  if not ok or result==false then return nil,ok and "main-console wrap was rejected" or tostring(result) end
  return columns
end
local inputStyleLimit=262144
-- A deliberately small data grammar: never execute a recovery file as Lua.
-- Hex preserves arbitrary stylesheet bytes, including quotes and line endings.
function Adapter.inputLayoutBaselineSource(baseline)
  if type(baseline)~="table" or type(baseline.style)~="string" or #baseline.style>inputStyleLimit or type(baseline.compact_input)~="boolean" then return nil,"invalid main input baseline" end
  local hex=baseline.style:gsub(".",function(byte) return string.format("%02x",string.byte(byte)) end)
  return 'return {schema=1,compact_input='..tostring(baseline.compact_input)..',style_hex="'..hex..'"}\n'
end
function Adapter.parseInputLayoutBaseline(source)
  if type(source)~="string" or #source>inputStyleLimit*2+100 then return nil,"invalid main input baseline file" end
  local compact,hex=source:match('^return {schema=1,compact_input=(%a+),style_hex="([0-9a-f]*)"}\n$')
  if (compact~="true" and compact~="false") or not hex or #hex%2~=0 or #hex>inputStyleLimit*2 then return nil,"invalid main input baseline file" end
  return {compact_input=compact=="true",style=(hex:gsub("..",function(pair) return string.char(tonumber(pair,16)) end))}
end
local function inputBaselinePath(api)
  if type(api.getMudletHomeDir)~="function" then return nil,"main input baseline profile directory is unavailable" end
  local home=api.getMudletHomeDir()
  if type(home)~="string" or home=="" then return nil,"main input baseline profile directory is unavailable" end
  return Adapter.dataBase(home).."/input-layout-baseline.lua"
end
function Adapter.loadMainInputBaseline(api)
  api=api or _G
  local path,err=inputBaselinePath(api); if not path then return nil,err end
  local file,openErr,code=(api.io or io).open(path,"rb")
  if not file then if code==2 then return nil end; return nil,openErr or "could not read main input baseline" end
  local source,readErr=file:read(inputStyleLimit*2+101); local closed,closeErr=file:close()
  if not source then return nil,readErr or "empty main input baseline file" end
  if not closed then return nil,closeErr or "could not close main input baseline" end
  return Adapter.parseInputLayoutBaseline(source)
end
function Adapter.saveMainInputBaseline(baseline,api)
  local lfs=require("character_storage").filesystem()
  api=api or _G
  -- An existing backup always wins: live settings may already be aligned after
  -- a crash or package replacement. Never recapture those as the original.
  local existing,loadErr=Adapter.loadMainInputBaseline(api)
  if existing or loadErr then return existing,loadErr end
  local source,sourceErr=Adapter.inputLayoutBaselineSource(baseline); if not source then return nil,sourceErr end
  local path,pathErr=inputBaselinePath(api); if not path then return nil,pathErr end
  local fs=api.lfs or lfs; if type(fs)~="table" then return nil,"main input baseline filesystem is unavailable" end
  local base=path:match("^(.*)/[^/]+$")
  if fs.attributes(base,"mode")~="directory" then local made,err=fs.mkdir(base); if not made then return nil,err or "could not create main input baseline directory" end end
  local file,openErr=(api.io or io).open(path..".tmp","wb"); if not file then return nil,openErr end
  local system=api.os or os
  local wrote,writeErr=file:write(source); local closed,closeErr=file:close()
  if not wrote or not closed then system.remove(path..".tmp"); return nil,writeErr or closeErr or "could not write main input baseline" end
  local installed,installErr=system.rename(path..".tmp",path)
  if not installed then system.remove(path..".tmp"); return nil,installErr or "could not install main input baseline" end
  return {style=baseline.style,compact_input=baseline.compact_input}
end
local function readMainInput(api)
  local style,styleErr=api.getCmdLineStyleSheet("main")
  if type(style)~="string" then return nil,styleErr or "could not read main input stylesheet" end
  local compact,compactErr=api.getConfig("compactInputLine")
  if type(compact)~="boolean" then return nil,compactErr or "could not read compact input setting" end
  return {style=style,compact_input=compact}
end
local function setInputValue(api,name,...)
  local called,result,err=pcall(api[name],...)
  if not called then return nil,name..": "..tostring(result) end
  if result~=true then return nil,name..": "..tostring(err or "change was rejected") end
  return true
end
local function applyMainInput(api,target,before)
  local called,ok,err=pcall(function()
    if before.compact_input~=target.compact_input then
      local changed,why=setInputValue(api,"setConfig","compactInputLine",target.compact_input); if not changed then return nil,why end
    end
    -- Changing compact mode can itself alter the native widget's style.
    if api.getCmdLineStyleSheet("main")~=target.style then
      local changed,why=setInputValue(api,"setCmdLineStyleSheet","main",target.style); if not changed then return nil,why end
    end
    local after,why=readMainInput(api); if not after then return nil,why end
    if after.style~=target.style or after.compact_input~=target.compact_input then return nil,"main input layout did not accept the change" end
    return true
  end)
  if called and ok then return true end
  local message=tostring(called and err or ok)
  -- Even a throwing setter may have changed state. Keep the durable original
  -- until an explicit successful OFF; roll this failed call back best-effort.
  local compactOK,compactErr=setInputValue(api,"setConfig","compactInputLine",before.compact_input)
  local styleOK,styleErr=setInputValue(api,"setCmdLineStyleSheet","main",before.style)
  if not compactOK or not styleOK then message=message.."; rollback failed: "..tostring(compactErr or styleErr) end
  return nil,message
end
function Adapter:mainInputAlignmentCompatibility(api)
  api=api or _G
  local version
  if type(api.getMudletVersion)=="function" then
    local ok,major,minor,patch=pcall(api.getMudletVersion,"table")
    if ok then version=type(major)=="table" and major or {major,minor,patch} end
  end
  local parts={}
  for index,key in ipairs({"major","minor","revision"}) do
    local value=type(version)=="table" and tonumber(version[index] or version[key])
    if not value or value~=value or value<0 or value==math.huge or value%1~=0 then
      return false,"Input alignment is paused because Mudlet's version could not be checked. Your saved ON choice is unchanged."
    end
    parts[index]=value
  end
  if parts[1]<5 then return false,"Input alignment is paused because it requires Mudlet 5.0 or newer. Your saved ON choice is unchanged." end
  -- Mudlet 5.1.0 can count a horizontal command-line margin as vertical
  -- height when typing (#12351). Do not apply that CSS on affected builds.
  if parts[1]==5 and parts[2]==1 and parts[3]==0 then
    return false,"Input alignment is paused on Mudlet 5.1.0 to prevent the input box growing while typing. Your saved ON choice is unchanged."
  end
  return true
end
function Adapter:setMainInputAlignment(enabled,layout,api,retainBaseline)
  if type(enabled)~="boolean" then return nil,"main input alignment must be a boolean" end
  -- Native setters can synchronously emit resize events. The outer operation
  -- owns the change and verifies it before returning; nested layout calls defer.
  if self._main_input_alignment_busy then return true end
  api=api or _G
  local pauseReason
  if enabled then
    local compatible,why=self:mainInputAlignmentCompatibility(api)
    if not compatible then enabled=false; pauseReason=why end
  end
  self._main_input_alignment_busy=true
  local called,result,err=pcall(function()
    local left
    if enabled then
      left=type(layout)=="table" and tonumber(layout.console_left)
      if not left or left~=left or left<0 or left==math.huge then return nil,"main input alignment requires a finite nonnegative left console margin" end
      left=math.floor(left+.5)
    end
    local baseline=self._main_input_baseline
    if not self._main_input_baseline_loaded then
      local loadErr; baseline,loadErr=Adapter.loadMainInputBaseline(api)
      if loadErr then return nil,loadErr end
      self._main_input_baseline=baseline
      self._main_input_baseline_loaded=true
    end
    -- A saved recovery record counts as ownership, even in a new runtime.
    if not enabled and not baseline then return true end
    for _,name in ipairs({"getCmdLineStyleSheet","setCmdLineStyleSheet","getConfig","setConfig"}) do
      if type(api[name])~="function" then return nil,"main input alignment API "..name.." is unavailable" end
    end
    local before,readErr=readMainInput(api); if not before then return nil,readErr end
    if not baseline then
      local saveErr; baseline,saveErr=Adapter.saveMainInputBaseline(before,api)
      if not baseline then return nil,saveErr end
      self._main_input_baseline=baseline
    end
    local target=baseline
    -- Search and status share one native pane on the right. Keep that pane
    -- visible and align only the input's left edge; its right edge stays native.
    if enabled then target={compact_input=false,style=baseline.style..string.format("\nQPlainTextEdit { margin-left:%.0fpx; }",left)} end
    local applied,applyErr=applyMainInput(api,target,before); if not applied then return nil,applyErr end
    -- A settings transaction can restore the native layout before committing
    -- OFF to disk. Keep both originals until it commits, so a failed settings
    -- save can re-enable alignment without needing another filesystem write.
    if not enabled and retainBaseline~=true then
      local path,pathErr=inputBaselinePath(api); if not path then return nil,pathErr end
      local removed,removeErr,code=(api.os or os).remove(path)
      if not removed and code~=2 then return nil,removeErr or "could not remove restored main input baseline" end
      self._main_input_baseline=nil
    end
    return true
  end)
  self._main_input_alignment_busy=nil
  if not called then return nil,"main input alignment failed: "..tostring(result) end
  return result,err,result and pauseReason or nil
end
function Adapter:suppressDefaultMapInfo(api)
  api=api or _G
  if type(api.disableMapInfo)~="function" then return true end
  local ok,err=pcall(function()
    api.disableMapInfo("Short")
    api.disableMapInfo("Full")
    if type(api.updateMap)=="function" then api.updateMap() end
  end)
  if not ok then return nil,tostring(err) end
  return true
end
function Adapter:centerMap(roomID)
  local ok,err=pcall(function() centerview(roomID); updateMap() end)
  if not ok then return nil,tostring(err) end
  return true
end
function Adapter:createView(settings)
  local view=View.new(settings)
  if view.setMapCenterCallback then view:setMapCenterCallback(function(roomID) return self:centerMap(roomID) end) end
  return view
end
function Adapter:adoptView(view,settings)
  if type(view)~="table" or not view.root then return nil,"preserved HUD view is unavailable" end
  local ok,result,message=pcall(View.validateReusable,view,settings)
  if not ok then return nil,result end
  if not result then return nil,message or "preserved HUD view is incompatible" end
  setmetatable(view,View)
  ok,result,message=pcall(view.prepareForReuse,view,settings)
  if not ok then return nil,result end
  if not result then return nil,message or "preserved HUD view could not be prepared" end
  if view.setMapCenterCallback then view:setMapCenterCallback(function(roomID) return self:centerMap(roomID) end) end
  return view
end
function Adapter:createMapAdapter(api)
  local map=MapAdapter.new(api or MapAdapter.mudletApi(_G))
  function map:setCurrent(roomID)
    if not self:isOwned(roomID) then return nil,"room "..tostring(roomID).." is not owned by DragonsGateHUD" end
    return self:center(roomID)
  end
  return map
end
function Adapter:createChatStorage(visibleLimit) local home=getMudletHomeDir(); return Storage.new(Storage.mudletApi(home,"DGHUDData"),Adapter.dataBase(home).."/chat",visibleLimit) end
function Adapter:saveMapDiagnostic(payload)
  local lfs=require("character_storage").filesystem()
  local base=Adapter.dataBase(); lfs.mkdir(base); local directory=base.."/diagnostics"; lfs.mkdir(directory)
  local path=directory.."/mapper-"..os.date("%Y%m%d-%H%M%S")..".txt"; local file,err=io.open(path,"wb"); if not file then return nil,err end
  local ok,writeErr=file:write(tostring(payload or "")); if not ok then file:close(); return nil,writeErr end; file:close(); return path
end
function Adapter:saveFailureReport(report)
  local lfs=require("character_storage").filesystem()
  local ok,payload=pcall(yajl.to_string,report); if not ok or type(payload)~="string" then return nil,"could not encode failure report" end; if #payload>16000 then return nil,"failure report exceeds the safety limit" end
  local base=Adapter.dataBase(); lfs.mkdir(base); local directory=base.."/diagnostics"; lfs.mkdir(directory); local path=directory.."/failure-"..os.date("%Y%m%d-%H%M%S")..".json"; local file,err=io.open(path,"wb"); if not file then return nil,err end
  local wrote,writeErr=file:write(payload.."\n"); if not wrote then file:close(); return nil,writeErr end; file:close(); return path
end
function Adapter:submitFailureReport(report,done)
  if type(done)~="function" then return nil,"failure report callback is required" end; if type(postHTTP)~="function" then return nil,"Mudlet HTTP upload support is unavailable" end
  local detailsOK,details=pcall(yajl.to_string,{generated_epoch=report.generated_epoch,category=report.category,context=report.context,events=report.events}); if not detailsOK then return nil,"could not encode failure report" end
  local request={component=report.category or "unknown",edition=report.edition or "unknown",version=report.hud_version or "unknown",mudlet_version=tostring((self.mudletVersion and self:mudletVersion()) or "unknown"),message=report.message or "unknown failure",details=details}
  local ok,payload=pcall(yajl.to_string,request); if not ok or type(payload)~="string" then return nil,"could not encode failure report" end; if #payload>16000 then return nil,"failure report exceeds the safety limit" end
  local url="https://dghud-maps.wallfamilyarchive.com/v1/diagnostics"; local ids={}; local timer; local finished=false
  local function cleanup() for _,id in ipairs(ids) do killAnonymousEventHandler(id) end; if timer then killTimer(timer) end end
  local function finish(value,err) if finished then return end; finished=true; cleanup(); done(value,err) end
  ids[#ids+1]=registerAnonymousEventHandler("sysPostHttpDone",function(_,actual,body) if actual~=url then return end; local parsed,value=pcall(yajl.to_value,body or ""); if not parsed or type(value)~="table" or value.ok~=true then return finish(nil,type(value)=="table" and value.error or "report service returned an invalid response") end; finish(value) end)
  ids[#ids+1]=registerAnonymousEventHandler("sysPostHttpError",function(_,message,actual) if actual==url then finish(nil,message or "failure report upload failed") end end)
  timer=tempTimer(30,function() timer=nil; finish(nil,"failure report upload timed out") end); local queued,err=postHTTP(payload,url,{["Content-Type"]="application/json",["Accept"]="application/json"}); if queued==false then cleanup(); return nil,err or "Mudlet could not start the report upload" end; return true
end
function Adapter:openMapDiagnosticsFolder()
  local lfs=require("character_storage").filesystem()
  local base=Adapter.dataBase(); lfs.mkdir(base); local directory=base.."/diagnostics"; lfs.mkdir(directory)
  if type(openUrl)=="function" then pcall(openUrl,"file://"..directory) end; return directory
end
function Adapter:addEvent(name,fn) return registerAnonymousEventHandler(name,fn) end
function Adapter:killEvent(id) return killAnonymousEventHandler(id) end
function Adapter:addAlias(pattern,fn) return tempAlias(pattern,fn) end
function Adapter:killAlias(id) return killAlias(id) end
function Adapter:addLineTrigger(fn)
  return tempRegexTrigger("^.*$",function()
    local value=line
    -- Some Mudlet/platform combinations do not populate the callback's
    -- global `line` consistently for temporary regex triggers.  Reading the
    -- current console line keeps all HUD parsers, including the autoroller,
    -- functional without changing or consuming the player's output.
    if value==nil and type(getCurrentLine)=="function" then value=getCurrentLine() end
    fn(value or "")
  end)
end
local function refreshCurrentLine(api)
  if type(api.getCurrentLine)~="function" then return nil end
  local ok,value,err=pcall(api.getCurrentLine)
  if ok and err==nil and type(value)=="string" and not value:match("^ERROR:") then return value end
end
function Adapter:addRefreshTrigger(fn)
  -- Register after the observers. The full match is the original row even
  -- if an earlier script changed the console or reassigned the global line.
  return tempRegexTrigger("^.*$",function()
    local source=type(matches)=="table" and matches[1] or line
    if source==nil then source=refreshCurrentLine(_G) end
    -- A failed read isn't a blank separator.
    if type(source)=="string" then fn(source) end
  end)
end
function Adapter:addColorizerTrigger(fn)
  -- Keep recognition in output_colorizer.lua. A broad owned trigger prevents
  -- new independently configurable categories from being silently excluded
  -- by an older registration prefilter.
  return tempRegexTrigger("^.*$",function()
    fn(line or (type(getCurrentLine)=="function" and getCurrentLine() or ""),type(getLineNumber)=="function" and getLineNumber() or nil)
  end)
end
function Adapter:addSkillDisplayTrigger(fn) return self:addColorizerTrigger(fn) end
function Adapter:addWealthDisplayTrigger(fn) return self:addColorizerTrigger(fn) end
function Adapter:replaceWealthOutput(rows,api)
  api=api or _G
  if type(api)~="table" then return nil,"Mudlet wealth replacement API is unavailable" end
  local required={"getLines","getLineNumber","getColumnNumber","getBackgroundColor","moveCursor",
    "selectSection","replace","setFgColor","setBgColor","setBold","setUnderline","deselect","resetFormat"}
  for _,key in ipairs(required) do
    if type(api[key])~="function" then return nil,"Mudlet wealth replacement API "..key.." is unavailable" end
  end
  local function integer(value)
    return type(value)=="number" and value>=0 and value<math.huge and value%1==0
  end
  local function plain(value) return type(value)=="table" and getmetatable(value)==nil end
  local function text(value,limit,source)
    return type(value)=="string" and #value>0 and #value<=limit
      and not value:find(source and "[^\t -~]" or "[^ -~]") and not value:find("[<>]")
  end
  local segments,byLine={},{}
  local originalLine,originalColumn
  local ready,why=pcall(function()
    assert(plain(rows) and #rows>=2 and #rows<=513,"invalid wealth output rows")
    local count=0
    for key in pairs(rows) do
      assert(integer(key) and key>=1 and key<=#rows,"invalid wealth output index")
      count=count+1
    end
    assert(count==#rows,"wealth output rows must be dense")
    local previous=-1
    for index,row in ipairs(rows) do
      assert(plain(row),"invalid wealth output row")
      for key in pairs(row) do
        assert(key=="line_number" or key=="source_line" or key=="display_text","invalid wealth output field")
      end
      assert(integer(row.line_number) and row.line_number>previous,"invalid wealth output coordinate")
      assert(text(row.source_line,512,true),"invalid wealth source line")
      assert(text(row.display_text,256),"invalid wealth display text")
      local trimmed=row.source_line:match("^[ \t]*(.-)[ \t]*$")
      if index==#rows then
        assert(trimmed=="Done.","wealth output requires its final Done. row")
      else
        assert(require("wealth_display").parseRow(row.source_line),"invalid wealth source syntax")
      end
      local segment={start=1,line_number=row.line_number,source_line=row.source_line,
        display_text=row.display_text,color={220,224,220},bold=false,underline=false}
      segments[index]=segment; byLine[row.line_number]=segment
      previous=row.line_number
    end
    originalLine=api.getLineNumber(); originalColumn=api.getColumnNumber()
    assert(integer(originalLine) and integer(originalColumn),"current console coordinate is unavailable")
    local r,g,b=api.getBackgroundColor("main")
    assert(integer(r) and r<=255 and integer(g) and g<=255 and integer(b) and b<=255,
      "main console background is unavailable")
    for _,segment in ipairs(segments) do
      local current=api.getLines(segment.line_number,segment.line_number+1)
      local source=type(current)=="table" and current[1]
      -- Only native trailing space padding may differ. Select the actual full
      -- buffer line so shorter replacements cannot leave an old silver tail.
      assert(text(source,512,true) and source:gsub(" +$","")==segment.source_line:gsub(" +$",""),
        "wealth source row changed")
      segment.source_line=source; segment.length=#source; segment.background={r,g,b}
    end
  end)
  if not ready then return nil,tostring(why) end

  -- Keep skill/colorizer semantics intact. Wealth replacements must report
  -- skipped rows and failed setters rather than claim a partial table succeeded.
  local guarded={}
  local failure
  local function checked(key,...)
    local called,value,err=pcall(api[key],...)
    if not called or value==false or (value==nil and err~=nil) or (key=="moveCursor" and value~=true) then
      failure="Mudlet wealth replacement API "..key.." failed"
      error(failure)
    end
    return value,err
  end
  for _,key in ipairs(required) do
    local name=key
    guarded[name]=function(...) return checked(name,...) end
  end
  guarded.getLines=function(first,last)
    local current=api.getLines(first,last)
    local segment=byLine[first]
    assert(segment and type(current)=="table" and current[1]==segment.source_line,
      "wealth source row changed during replacement")
    return current
  end
  local called,result,err=pcall(self.applyLineColors,self,segments,guarded)
  -- Always restore the cursor, including when the replaced slot was already
  -- current. No echo, deletion, insertion, logging, or command dispatch occurs.
  local clean,cleanupErr=pcall(function() checked("deselect") end)
  local restored,restoreErr=pcall(function() checked("moveCursor",originalColumn,originalLine) end)
  local reset,resetErr=pcall(function() checked("resetFormat") end)
  if not called then return nil,tostring(result) end
  if not result then return nil,tostring(err or failure or "wealth replacement failed") end
  if failure or not clean or not restored or not reset then
    return nil,tostring(failure or cleanupErr or restoreErr or resetErr)
  end
  return true
end
function Adapter:replaceSkillOutput(rows,api)
  api=api or _G
  for _,key in ipairs({"getLines","getLineNumber","getColumnNumber","moveCursor","selectSection","replace","setFgColor","deselect"}) do
    if type(api[key])~="function" then return nil,"Mudlet skill replacement API is unavailable" end
  end
  if type(rows)~="table" or #rows<1 or #rows>129 then return nil,"invalid skill output rows" end
  local segments,seen,hasRemovals={},{},false
  local originalLine,originalColumn
  -- Replacements inherit Mudlet's active echo format, which can retain an
  -- earlier notice's highlight. Skill rows without an explicit highlight use
  -- the actual main-console background, not the selected text's background.
  local defaultBackground={0,0,0}
  if type(api.getBackgroundColor)=="function" then
    local got,r,g,b=pcall(api.getBackgroundColor,"main")
    if got and type(r)=="number" and type(g)=="number" and type(b)=="number"
      and r>=0 and r<=255 and g>=0 and g<=255 and b>=0 and b<=255
      and r%1==0 and g%1==0 and b%1==0 then defaultBackground={r,g,b} end
  end
  -- Preflight the entire batch. A shifted/deleted/replaced row leaves the raw
  -- response alone rather than painting sorted skills over unrelated output.
  local ok,err=pcall(function()
    local cursor=api.getLineNumber()
    assert(type(cursor)=="number" and cursor>=0 and cursor%1==0,"current console coordinate is unavailable")
    originalLine=cursor; originalColumn=api.getColumnNumber()
    assert(type(originalColumn)=="number" and originalColumn>=0 and originalColumn%1==0,"current console column is unavailable")
    for _,row in ipairs(rows) do
      assert(type(row)=="table" and type(row.line_number)=="number" and row.line_number>=0
        and row.line_number%1==0 and not seen[row.line_number],"invalid skill output coordinate")
      assert(type(row.source_line)=="string" and #row.source_line>0 and #row.source_line<=2048
        and not row.source_line:find("[\r\n]"),"invalid skill source line")
      assert(row.remove==nil or type(row.remove)=="boolean","invalid skill row action")
      if row.remove then
        assert(type(api.deleteLine)=="function","Mudlet skill filtering API is unavailable")
        assert(type(rows[1])=="table" and not rows[1].remove
          and type(rows[1].source_line)=="string" and rows[1].source_line:match("^%s*Skill%s+Remain%s+Level%s*$"),"skill filtering requires the original table header")
        local skillName=row.source_line:match("^%s*(.-)%s%s+%d+%s+%d+%s*$")
        assert(skillName and skillName:find("%S") and not skillName:find("[%c<>:]"),"only captured skill rows may be removed")
        hasRemovals=true
      else
        assert(type(row.display_text)=="string" and #row.display_text<=512
          and not row.display_text:find("%c"),"invalid formatted skill line")
      end
      seen[row.line_number]=true
      local current=api.getLines(row.line_number,row.line_number+1)
      local bufferLine=type(current)=="table" and current[1]
      -- Fixed-width game rows carry trailing padding that some console paths
      -- omit. Only that padding may differ: never ignore leading/interior text,
      -- shifted rows or wrapping. Select exactly what is actually in the buffer.
      assert(type(bufferLine)=="string" and bufferLine:gsub(" +$","")==row.source_line:gsub(" +$",""),"skill source row changed")
      local segment={start=1,length=#bufferLine,color={220,224,220},background=defaultBackground,bold=false,underline=false,
        line_number=row.line_number,source_line=bufferLine,display_text=row.display_text,remove=row.remove==true}
      if row.style_id~=nil then
        assert(row.style_id=="skill_ready" or row.style_id=="skill_combat" or row.style_id=="skill_utility","invalid skill row style")
        local config=self.settings and self.settings.colorization or {}
        local styles=require("color_styles"); local style=styles.resolve(config,row.style_id)
        local skillsEnabled=config.skills_enabled
        if skillsEnabled==nil then skillsEnabled=config.highlights_enabled~=false end
        if config.enabled~=false and skillsEnabled~=false and style.enabled then
          segment.color=styles.toRGB(style.foreground)
          segment.background=style.background and styles.toRGB(style.background) or defaultBackground
          segment.bold=style.bold; segment.underline=style.underline
        end
      end
      segments[#segments+1]=segment
    end
  end)
  if not ok then return nil,tostring(err) end
  -- Map sorted skills into their original slots before this ordering step.
  -- Apply lower slots first so deletion cannot shift unprocessed coordinates.
  table.sort(segments,function(a,b) return a.line_number>b.line_number end)
  if hasRemovals then
    local removedBeforeCursor,removedRows=0,0
    local refreshTail=false
    if type(api.getScroll)=="function" and type(api.getLastLineNumber)=="function" and type(api.echo)=="function" then
      local measured,scroll,last=pcall(function() return api.getScroll("main"),api.getLastLineNumber("main") end)
      refreshTail=measured and type(scroll)=="number" and scroll>=0 and scroll%1==0
        and type(last)=="number" and last>=0 and last%1==0 and scroll==last
    end
    local applied,failure=pcall(function()
      for _,segment in ipairs(segments) do
        local current=api.getLines(segment.line_number,segment.line_number+1)
        assert(type(current)=="table" and current[1]==segment.source_line,"skill source row changed during filtering")
        if segment.remove then
          assert(api.moveCursor(0,segment.line_number)==true,"Mudlet could not select a filtered skill row")
          local deleted,deleteErr=api.deleteLine()
          assert(deleted~=false and not (deleted==nil and deleteErr~=nil),"Mudlet could not hide a filtered skill row")
          removedRows=removedRows+1
          if segment.line_number<originalLine then removedBeforeCursor=removedBeforeCursor+1 end
        else
          -- Color-only highlighting can safely skip an unavailable row. A skill
          -- replacement cannot: that would leave a different retained skill.
          assert(api.moveCursor(0,segment.line_number)==true,"Mudlet could not select a retained skill row")
          local rendered,renderErr=self:applyLineColors({segment},api)
          assert(rendered,renderErr)
        end
      end
    end)
    -- Deletion is bottom-up so unprocessed coordinates cannot shift. Restore
    -- the player's cursor on the same prompt/output, accounting for hidden rows.
    pcall(api.deselect)
    pcall(api.moveCursor,originalColumn,math.max(0,originalLine-removedBeforeCursor))
    -- Native deleteLine shrinks the buffer but not its painted tail viewport.
    -- This batch runs after the trigger pass: an empty echo invokes Mudlet's
    -- local console refresh without inserting output or sending a game command.
    -- Also settle a partially changed buffer if a later native edit fails.
    if removedRows>0 and refreshTail then pcall(api.echo,"main","") end
    if not applied then return nil,tostring(failure) end
    return true
  end
  return self:applyLineColors(segments,api)
end
function Adapter:applyLineColors(segments,api)
  api=api or _G
  if type(segments)~="table" or type(api.selectSection)~="function" or type(api.setFgColor)~="function" then return nil,"Mudlet line-color API is unavailable" end
  local originalLine=type(api.getLineNumber)=="function" and api.getLineNumber() or nil
  local originalColumn=type(api.getColumnNumber)=="function" and api.getColumnNumber() or 0
  local moved=false
  local function utf16Units(text)
    -- Native console text is valid UTF-8, but Mudlet selects by Qt UTF-16
    -- positions. Each four-byte code point occupies two surrogate units.
    local _,codePoints=text:gsub("[^\128-\191]","")
    local _,supplementary=text:gsub("[\240-\244]","")
    return codePoints+supplementary
  end
  local ok,err=pcall(function()
    for _,item in ipairs(segments) do
      local color=item.color
      assert(type(item.start)=="number" and type(item.length)=="number" and type(color)=="table","invalid color segment")
      assert(item.start>=1 and item.start%1==0 and item.length>=1 and item.length%1==0,"invalid color segment bounds")
      local usable=true
      if item.line_number~=nil then
        assert(type(item.line_number)=="number" and item.line_number>=0 and item.line_number%1==0,"invalid color line")
        if type(api.getLines)=="function" and item.source_line then
          local lines=api.getLines(item.line_number,item.line_number+1)
          usable=type(lines)=="table" and lines[1]==item.source_line
        end
        if usable and item.line_number~=originalLine then
          -- A wrapped object's prior text must still match at its recorded
          -- absolute row. Deleted/replaced lines are skipped, never recolored.
          usable=originalLine~=nil and type(api.getLines)=="function" and type(api.moveCursor)=="function" and type(item.source_line)=="string"
          if usable then usable=api.moveCursor(0,item.line_number)==true; moved=true end
        elseif usable and moved and type(api.moveCursor)=="function" then
          usable=api.moveCursor(0,originalLine)==true
        end
      elseif moved and type(api.moveCursor)=="function" then usable=api.moveCursor(0,originalLine)==true end
      if usable then
      local start,length=item.start-1,item.length
      if item.source_line then
        start=utf16Units(item.source_line:sub(1,item.start-1)); length=utf16Units(item.source_line:sub(item.start,item.start+item.length-1))
      end
      local selected=api.selectSection(start,length)
      if selected==false then error("Mudlet could not select the requested line segment") end
      if item.display_text and type(api.replace)=="function" then
        local replaced,replaceErr=api.replace(item.display_text)
        if replaced==false or (replaced==nil and replaceErr~=nil) then error("Mudlet could not replace the requested line segment") end
        selected=api.selectSection(start,utf16Units(item.display_text))
        if selected==false then error("Mudlet could not select the formatted notice") end
      end
      api.setFgColor(color[1],color[2],color[3])
      if item.background and type(api.setBgColor)=="function" then api.setBgColor(item.background[1],item.background[2],item.background[3]) end
      if item.bold~=nil and type(api.setBold)=="function" then api.setBold(item.bold==true) end
      if item.underline~=nil and type(api.setUnderline)=="function" then api.setUnderline(item.underline==true) end
      end
    end
    if type(api.deselect)=="function" then api.deselect() end
  end)
  if moved and type(api.moveCursor)=="function" then pcall(api.moveCursor,originalColumn,originalLine) end
  -- Native color setters also change the format used by subsequent scripted
  -- output. Clear that temporary format only after deselecting so cleanup does
  -- not erase the intended colors on the selected game text.
  if not ok and type(api.deselect)=="function" then pcall(api.deselect) end
  if type(api.resetFormat)=="function" then pcall(api.resetFormat) end
  if not ok then return nil,tostring(err) end
  return true
end
function Adapter:saveColorSettings(config)
  return require("color_preferences").save(getMudletHomeDir(),config)
end
function Adapter.loadColorSettings()
  return require("color_preferences").load(getMudletHomeDir())
end
function Adapter:killTrigger(id) return killTrigger(id) end
function Adapter:epoch() return os.time() end
function Adapter:chatSoundTime()
  -- Mudlet's existing clock returns fractional seconds without allocating a timer.
  if type(getEpoch)=="function" then
    local ok,value=pcall(getEpoch)
    local seconds=ok and tonumber(value) or nil
    if seconds and seconds==seconds and seconds~=math.huge and seconds~=-math.huge then return seconds end
  end
  return self:epoch()
end
function Adapter:localTime() return os.date("%I:%M:%S %p"):gsub("^0","") end
function Adapter:startClockTimer(fn) return tempTimer(1,fn,true) end
function Adapter:stopClockTimer(id) return killTimer(id) end
function Adapter:cleanupClock() return os.time() end
function Adapter:cleanupToken(source)
  source=source or io
  if type(source)~="table" or type(source.open)~="function" then return nil,"secure random source is unavailable" end
  local openOK,file=pcall(source.open,"/dev/urandom","rb")
  if not openOK or not file then return nil,"secure random source is unavailable" end
  local readOK,bytes=pcall(file.read,file,16)
  if type(file.close)=="function" then pcall(file.close,file) end
  if not readOK then return nil,"secure random source read failed" end
  if type(bytes)~="string" or #bytes~=16 then return nil,"secure random source returned incomplete data" end
  return sha256Hex(bytes):sub(1,16)
end
function Adapter:refreshMap(api)
  api=api or _G
  if type(api.updateMap)~="function" then return nil,"Mudlet mapper API updateMap is unavailable" end
  local ok,err=pcall(api.updateMap)
  if not ok then return nil,tostring(err) end
  return true
end
function Adapter:reportMapCleanup(message,isError)
  local color=isError and "red" or "gold"
  local ok,err=pcall(cecho,"\n<"..color..">[DGHUD Map]<reset> "..tostring(message).."\n")
  if not ok then return nil,tostring(err) end
  return true
end
local function mapToken(value,kind)
  value=tostring(value or ""):lower():gsub("%s+","-")
  if not value:match("^[a-z0-9][a-z0-9_%-]*$") or #value>64 then return nil,(kind or "map name").." must use 1-64 letters, numbers, dashes, or underscores" end
  return value
end
function Adapter:mapTransferDirectory()
  local lfs=require("character_storage").filesystem()
  local base=Adapter.dataBase(); local directory=base.."/maps"
  for _,path in ipairs({base,directory}) do if lfs.attributes(path,"mode")~="directory" then local ok,err=lfs.mkdir(path); if not ok and lfs.attributes(path,"mode")~="directory" then return nil,"could not create map export directory "..path..": "..tostring(err) end end end
  return directory
end
function Adapter:mapCollectionDirectory()
  local lfs=require("character_storage").filesystem()
  local base=Adapter.dataBase(); local directory=base.."/map-collections"
  for _,path in ipairs({base,directory}) do if lfs.attributes(path,"mode")~="directory" then local ok,err=lfs.mkdir(path); if not ok and lfs.attributes(path,"mode")~="directory" then return nil,"could not create map collection directory "..path..": "..tostring(err) end end end
  return directory
end
function Adapter:mapCollectionPath(id)
  local slug,err=mapToken(id,"collection id"); if not slug then return nil,err end
  local directory,dirErr=self:mapCollectionDirectory(); if not directory then return nil,dirErr end
  return directory.."/"..slug..".dat",slug
end
-- Use the same SHA-256 as the updater. This path runs inside an atomic map
-- transaction, so avoid multiple minutes of synchronous Lua on Windows.
local function nativeMapDigest(path)
  local lfs=require("character_storage").filesystem()
  if type(io.popen)~="function" or path:find("%c") then return end
  local command
  local windows=package.config:sub(1,1)=="\\"
  if windows then
    -- Only local absolute filenames. Never allow command expansion or quoting
    -- characters from a profile or environment variable into cmd.exe.
    local file=path:gsub("/","\\")
    local program=Adapter.nativeHashSpec("windows",file)
    if not program:match("^%a:\\[%w_%.\\%-]+$") or not file:match("^%a:\\")
        or file:find("[^ -~]") or file:find('[%%!"&|<>%^]') or file:sub(4):find(":") then return end
    command=program..' -hashfile "'..file..'" SHA256 2>NUL'
  else
    local utility
    if lfs.attributes("/usr/bin/sha256sum","mode")=="file" then utility="/usr/bin/sha256sum -- "
    elseif lfs.attributes("/usr/bin/shasum","mode")=="file" then utility="/usr/bin/shasum -a 256 -- " end
    if not utility then return end
    command=utility.."'"..path:gsub("'","'\\''").."' 2>/dev/null"
  end
  local pipe=io.popen(command,"r")
  if not pipe then return end
  local output=pipe:read("*a")
  if not pipe:close() or not output then return end
  if windows then
    -- certutil localizes the heading and footer. Accept only a standalone
    -- digest line, never a hex-looking substring of an echoed path.
    for line in output:gmatch("[^\r\n]+") do
      local digest=line:gsub("%s","")
      if #digest==64 and digest:match("^%x+$") then return digest:lower() end
    end
  else
    local digest=output:match("^(%x+)%s")
    if digest and #digest==64 then return digest:lower() end
  end
end

Adapter.mapCheckTimeout="Map verification took too long. Your saved maps are protected. Report this under Map Library > Report a Problem."
local function mapSnapshotDigest(path,payload,preferNative,interactive)
  if preferNative or #payload>=65536 then
    local ok,digest=pcall(nativeMapDigest,path)
    if ok and digest then return digest end
    -- A disabled native tool must not push a multi-megabyte interactive
    -- switch into minutes of uninterrupted Lua on Mudlet's UI thread.
    if interactive then
      local deadline=os.clock()+1
      return sha256Hex(payload,function() return os.clock()<deadline end)
    end
  end
  return sha256Hex(payload)
end

function Adapter:verifyWorldData(path,bytes,digest)
  local actual=mapSnapshotDigest(path,bytes,true,true)
  if not actual then return nil,Adapter.mapCheckTimeout end
  return actual==digest
end

-- Count every native room, including hand-drawn and other mappers' rooms.
-- A missing/malformed room inventory must never be interpreted as an empty map.
local function nativeRoomCount()
  local ok,rooms,err=pcall(getRooms)
  if not ok or type(rooms)~="table" or err then return nil end
  local n=0
  for id,name in pairs(rooms) do
    if type(id)~="number" or id<1 or id%1~=0 or type(name)~="string" then return nil end
    n=n+1
  end
  return n
end

function Adapter:saveMapCollection(id,stage,verifyImmediately)
  local lfs=require("character_storage").filesystem()
  if type(saveMap)~="function" then return nil,"Mudlet saveMap support is unavailable" end
  local path,err=self:mapCollectionPath(id); if not path then return nil,err end
  local count=nativeRoomCount()
  if not count then return nil,"Could not read the current map. Keep it open and try again." end
  local temporary=path..".tmp"
  os.remove(temporary)
  local function reject(why) os.remove(temporary); return nil,why end
  local called,saved=pcall(saveMap,temporary)
  if not called or saved~=true then return reject("Mudlet could not save the map backup.") end
  local size=lfs.attributes(temporary,"size")
  if not size or size<1 or size>20000000 then return reject("Map snapshot is empty or too large.") end
  local file=io.open(temporary,"rb")
  if not file then return reject("Could not open the map backup.") end
  local payload=file:read(size+1)
  if not file:close() or not payload or #payload~=size then return reject("The map backup is incomplete.") end
  local checksum=mapSnapshotDigest(temporary,payload,false,verifyImmediately)
  if not checksum then return reject(Adapter.mapCheckTimeout) end
  local meta={path=path,sha256=checksum,room_count=count,bytes=size}

  -- Keep the previous file until Main verifies the installed bytes and saves
  -- the matching collection index. On failure, put the old pair back together.
  local backup=path..".bak"
  local previous=lfs.attributes(path,"mode")=="file"
  if previous then
    os.remove(backup)
    if not os.rename(path,backup) then return reject("Could not preserve the previous map backup.") end
  end
  local function finish(commit)
    if commit then
      if previous then os.remove(backup) end
      return true
    end
    if lfs.attributes(path,"mode")=="file" and not os.remove(path) then return nil end
    if previous then return os.rename(backup,path) end
    return true
  end
  if not os.rename(temporary,path) then
    if previous then os.rename(backup,path) end
    return reject("Could not install the map backup.")
  end
  -- Keep one short-lived proof for the immediate read-back only. Never
  -- serialize these bytes or use a path, timestamp or size as a cache key.
  local proof
  if verifyImmediately then
    local digest=meta.sha256
    proof=function(file,bytes,expected) return file==path and bytes==payload and expected==digest end
  end
  if stage then return meta,nil,finish,proof end
  finish(true)
  return meta,nil,nil,proof
end

function Adapter:checkRoomCount(expected)
  return type(expected)=="number" and nativeRoomCount()==expected
end
function Adapter:verifyCollection(id,meta,proof)
  local lfs=require("character_storage").filesystem()
  local path=self:mapCollectionPath(id)
  if not path or not meta or not meta.bytes or meta.bytes<1 or meta.bytes>20000000 or
      lfs.attributes(path,"size")~=meta.bytes then return nil,"The saved map is missing or incomplete." end
  local f=io.open(path,"rb")
  if not f then return nil,"Could not open the saved map." end
  local bytes=f:read(meta.bytes+1)
  local closed=f:close()
  if closed and bytes and #bytes==meta.bytes then
    if proof then
      if proof(path,bytes,meta.sha256) then return true end
    else
      local checksum=mapSnapshotDigest(path,bytes,false,true)
      if not checksum then return nil,Adapter.mapCheckTimeout end
      if checksum==meta.sha256 then return true end
    end
  end
  return nil,"The saved map could not be verified. Kept the current map."
end
function Adapter:loadMapCollection(id)
  local lfs=require("character_storage").filesystem()
  if type(loadMap)~="function" then return nil,"Mudlet loadMap support is unavailable" end
  local path,err=self:mapCollectionPath(id); if not path then return nil,err end
  if lfs.attributes(path,"mode")~="file" then return nil,"map collection file was not found" end
  local called,loaded,loadErr=pcall(loadMap,path); if not called then return nil,tostring(loaded) end
  if loaded~=true then return nil,tostring(loadErr or "Mudlet could not load the map collection") end
  if type(updateMap)=="function" then pcall(updateMap) end; return path
end
function Adapter:mapCollectionMarker()
  return type(getMapUserData)=="function" and getMapUserData("dghud.active_collection") or nil
end

function Adapter:markMapCollection(id)
  if type(setMapUserData)~="function" then return nil,"Map identity storage is unavailable." end
  return setMapUserData("dghud.active_collection",id)
end

function Adapter:openLargeMap(roomID,viewID)
  if type(createMapView)~="function" or type(getMapViewInfo)~="function" or type(closeMapView)~="function" then
    return nil,"Large Map requires Mudlet's secondary map views."
  end
  if roomID and (type(roomExists)~="function" or not roomExists(roomID)) then roomID=nil end
  local existing=viewID and getMapViewInfo(viewID)
  local area
  if roomID and type(getRoomArea)=="function" then area=getRoomArea(roomID) end
  if not area and type(getAreaTable)=="function" then
    local areas=getAreaTable()
    if type(areas)=="table" then
      area=areas["Training Grounds"]
      if not area then
        local first
        for name,id in pairs(areas) do
          if type(id)=="number" and id>0 and (not first or name<first) then first=name; area=id end
        end
      end
    end
  end
  if not existing then
    local err
    if area and area>0 then viewID,err=createMapView(area) else viewID,err=createMapView() end
    if type(viewID)~="number" or viewID<1 then return nil,err or "Could not open the large map." end
  end
  if roomID and type(centerview)=="function" then
    local centered,err=centerview(roomID,viewID)
    if not centered then
      if not existing then closeMapView(viewID) end
      return nil,err or "Could not center the large map."
    end
  end
  return viewID
end

function Adapter:closeLargeMap(viewID)
  if viewID and type(getMapViewInfo)=="function" and type(closeMapView)=="function" and getMapViewInfo(viewID) then
    return closeMapView(viewID)
  end
  return true
end

function Adapter:zoomLargeMap(viewID,direction)
  local factor=({["in"]=0.8,out=1.25})[direction]
  if not factor then return nil,"Choose zoom in or zoom out." end
  if not viewID or type(getMapViewInfo)~="function" or type(setMapZoom)~="function" then
    return nil,"Open Large Map first."
  end
  local view=getMapViewInfo(viewID)
  if not view then return nil,"Open Large Map first." end
  local zoom=view.zoom
  if type(setMapFloorControlsVisible)~="function" and type(getMapZoom)=="function" then
    -- Stock Mudlet reports the last painted zoom for a secondary view.
    zoom=getMapZoom(view.areaId) or zoom
  end
  if not zoom or zoom<=0 then return nil,"Large Map zoom is unavailable." end
  return setMapZoom(math.max(3,math.min(math.max(zoom,160),zoom*factor)),0,viewID)
end

function Adapter:clearCurrentMap()
  if type(deleteMap)~="function" then return nil,"Mudlet deleteMap support is unavailable" end
  local called,ok,err=pcall(deleteMap); if not called then return nil,tostring(ok) end; if ok~=true then return nil,tostring(err or "Mudlet could not clear the current map") end; return true
end
function Adapter:deleteMapCollection(id)
  local lfs=require("character_storage").filesystem()
  local path,err=self:mapCollectionPath(id); if not path then return nil,err end
  if lfs.attributes(path,"mode")~="file" then return true end
  local removed,removeErr=os.remove(path); if not removed then return nil,"could not delete collection snapshot: "..tostring(removeErr) end; return true
end
function Adapter:stageDeleteMapCollection(id)
  local lfs=require("character_storage").filesystem()
  local path,err=self:mapCollectionPath(id); if not path then return nil,err end; if lfs.attributes(path,"mode")~="file" then return {path=path,staged=nil} end
  local staged=path..".delete-pending"; os.remove(staged); local ok,moveErr=os.rename(path,staged); if not ok then return nil,tostring(moveErr) end; return {path=path,staged=staged}
end
function Adapter:rollbackDeleteMapCollection(token) if not token or not token.staged then return true end; local ok,err=os.rename(token.staged,token.path); if not ok then return nil,tostring(err) end; return true end
function Adapter:commitDeleteMapCollection(token) if not token or not token.staged then return true end; local ok,err=os.remove(token.staged); if not ok then return nil,tostring(err) end; return true end
function Adapter:saveMapCollectionIndex(index)
  local lfs=require("character_storage").filesystem()
  local directory,err=self:mapCollectionDirectory(); if not directory then return nil,err end
  local ok,payload=pcall(yajl.to_string,index); if not ok or type(payload)~="string" then return nil,"could not encode map collection index" end
  local path=directory.."/collections.json"; local temporary=path..".tmp"; local file,openErr=io.open(temporary,"wb"); if not file then return nil,tostring(openErr) end
  local wrote,writeErr=file:write(payload.."\n"); if not wrote then file:close(); os.remove(temporary); return nil,tostring(writeErr) end
  if not file:close() then os.remove(temporary); return nil,"Could not finish saving the map index." end
  local function valid(candidate) local input=io.open(candidate,"rb"); if not input then return false end; local raw=input:read("*a"); input:close(); local parsed,value=pcall(yajl.to_value,raw); return parsed and type(value)=="table" end
  if not valid(temporary) then os.remove(temporary); return nil,"The new map index could not be verified." end
  local backup=path..".bak"; local previous=path..".previous"; os.remove(previous); local hadPrimary=lfs.attributes(path,"mode")=="file"; local primaryValid=hadPrimary and valid(path)
  if hadPrimary then local moved,moveErr=os.rename(path,previous); if not moved then os.remove(temporary); return nil,tostring(moveErr) end end
  local installed,installErr=os.rename(temporary,path); if not installed then if hadPrimary then os.rename(previous,path) end; return nil,tostring(installErr) end
  if primaryValid then
    os.remove(backup)
    if not os.rename(previous,backup) then
      os.remove(path)
      if not os.rename(previous,path) then return nil,"Could not restore the map index. Keep this map open." end
      return nil,"Could not preserve the previous map index."
    end
  else os.remove(previous) end
  return true
end
function Adapter:loadMapCollectionIndex()
  local lfs=require("character_storage").filesystem()
  local directory,err=self:mapCollectionDirectory(); if not directory then return nil,err end
  local function read(path) local file=io.open(path,"rb"); if not file then return nil end; local payload=file:read("*a"); file:close(); local ok,value=pcall(yajl.to_value,payload); if ok and type(value)=="table" then return value end end
  local path=directory.."/collections.json"; local value=read(path); if value then return value end; local backup=read(path..".bak"); if backup then return backup,"recovered map collection index from backup" end
  if lfs.attributes(path,"mode")=="file" or lfs.attributes(path..".bak","mode")=="file" then return nil,"map collection index is invalid and its backup could not be recovered" end
  return nil,"map collection index was not found"
end
function Adapter:saveMapTransfer(name,data)
  local slug,err=mapToken(name,"map name"); if not slug then return nil,err end
  local ok,payload=pcall(yajl.to_string,data); if not ok or type(payload)~="string" then return nil,"could not encode map JSON" end
  local directory,directoryErr=self:mapTransferDirectory(); if not directory then return nil,directoryErr end
  local destination=directory.."/"..slug..".json"; local nonce=tostring(os.time())..tostring({}):gsub("[^%w]",""); local temporary=destination..".tmp-"..nonce; local backup=destination..".bak"
  local file,openErr=io.open(temporary,"wb"); if not file then return nil,"could not open temporary map export "..temporary..": "..tostring(openErr) end
  local wrote,writeErr=file:write(payload.."\n"); if not wrote then file:close(); os.remove(temporary); return nil,"could not write temporary map export "..temporary..": "..tostring(writeErr) end
  local closed,closeErr=file:close(); if closed==nil then os.remove(temporary); return nil,"could not close temporary map export "..temporary..": "..tostring(closeErr) end
  os.remove(backup); local existing=io.open(destination,"rb"); if existing then existing:close(); local preserved,preserveErr=os.rename(destination,backup); if not preserved then os.remove(temporary); return nil,"could not preserve existing map export "..destination..": "..tostring(preserveErr) end end
  local moved,moveErr=os.rename(temporary,destination); if not moved then local restored,restoreErr=os.rename(backup,destination); os.remove(temporary); return nil,"could not install map export "..destination..": "..tostring(moveErr)..(restored and "" or "; rollback failed: "..tostring(restoreErr)) end
  os.remove(backup)
  return destination,slug
end
function Adapter:loadMapTransfer(name)
  local slug,err=mapToken(name,"map name"); if not slug then return nil,err end
  local directory,directoryErr=self:mapTransferDirectory(); if not directory then return nil,directoryErr end; local path=directory.."/"..slug..".json"; local file,openErr=io.open(path,"rb"); if not file then return nil,openErr or "map file was not found" end
  local payload=file:read("*a"); file:close(); if type(payload)~="string" or #payload>20000000 then return nil,"map file exceeds the 20 MB safety limit" end
  local ok,data=pcall(yajl.to_value,payload); if not ok then return nil,"map JSON is invalid" end; return data,path,slug
end
function Adapter:openMapTransferFolder() local directory,err=self:mapTransferDirectory(); if not directory then return nil,err end; if type(openUrl)=="function" then openUrl("file://"..directory:gsub(" ","%%20")) end; return directory end
function Adapter:copyText(value)
  local text=tostring(value or "")
  if type(setClipboardText)=="function" then local ok,err=pcall(setClipboardText,text); if ok then return true end; return nil,tostring(err) end
  if type(setClipboard)=="function" then local ok,err=pcall(setClipboard,text); if ok then return true end; return nil,tostring(err) end
  return nil,"clipboard integration is unavailable"
end
local function libraryRead(path,limit)
  local file,err=io.open(path,"rb"); if not file then return nil,err end; local value=file:read("*a"); file:close(); if #value>(limit or 20000000) then return nil,"download exceeds safety limit" end; return value
end
function Adapter:fetchMapCatalog(done)
  if type(done)~="function" then return nil,"catalog callback is required" end; if type(downloadFile)~="function" then return nil,"Mudlet download integration is unavailable" end
  local directory,dirErr=self:mapTransferDirectory(); if not directory then return nil,dirErr end; local path=directory.."/.catalog-download.json"; local url="https://raw.githubusercontent.com/wizzydizzy-ctrl/dragons-gate-map-library/main/catalog-v2.json?dghud="..tostring(os.time()); local ids={}; local timer; local finished=false
  local function cleanup() for _,id in ipairs(ids) do killAnonymousEventHandler(id) end; if timer then killTimer(timer) end; os.remove(path) end
  local function finish(value,err) if finished then return end; finished=true; cleanup(); done(value,err) end
  ids[#ids+1]=registerAnonymousEventHandler("sysDownloadDone",function(_,actual) if actual~=path then return end; local raw,readErr=libraryRead(path,1048576); if not raw then return finish(nil,readErr) end; local ok,value=pcall(yajl.to_value,raw); if not ok then return finish(nil,"catalog JSON is invalid") end; finish(value) end)
  ids[#ids+1]=registerAnonymousEventHandler("sysDownloadError",function(_,message,actualUrl) if actualUrl==url then finish(nil,message or "catalog download failed") end end)
  timer=tempTimer(30,function() timer=nil; finish(nil,"catalog download timed out") end); downloadFile(path,url); return true
end
function Adapter:downloadCatalogMap(entry,done)
  if type(entry)~="table" or type(done)~="function" then return nil,"selected catalog map is required" end; if type(downloadFile)~="function" then return nil,"Mudlet download integration is unavailable" end
  local directory,dirErr=self:mapTransferDirectory(); if not directory then return nil,dirErr end; local path=directory.."/.map-download-"..entry.slug..".json"; local url=entry.download_url; local ids={}; local timer; local finished=false
  local function cleanup() for _,id in ipairs(ids) do killAnonymousEventHandler(id) end; if timer then killTimer(timer) end; os.remove(path) end
  local function finish(value,err) if finished then return end; finished=true; cleanup(); done(value,err) end
  ids[#ids+1]=registerAnonymousEventHandler("sysDownloadDone",function(_,actual) if actual~=path then return end; local raw,readErr=libraryRead(path,20000000); if not raw then return finish(nil,readErr) end; if #raw~=entry.bytes then return finish(nil,"downloaded map size does not match the catalog") end; if sha256Hex(raw)~=entry.sha256 then return finish(nil,"downloaded map checksum does not match the catalog") end; local ok,value=pcall(yajl.to_value,raw); if not ok then return finish(nil,"downloaded map JSON is invalid") end; finish(value) end)
  ids[#ids+1]=registerAnonymousEventHandler("sysDownloadError",function(_,message,actualUrl) if actualUrl==url then finish(nil,message or "map download failed") end end)
  timer=tempTimer(30,function() timer=nil; finish(nil,"map download timed out") end); downloadFile(path,url); return true
end
function Adapter:publishMap(data,done)
  if type(done)~="function" then return nil,"publish callback is required" end
  if type(postHTTP)~="function" then return nil,"Mudlet HTTP upload support is unavailable" end
  local ok,payload=pcall(yajl.to_string,data); if not ok or type(payload)~="string" then return nil,"could not encode map submission" end
  if #payload>20000000 then return nil,"map submission exceeds the 20 MB limit" end
  local url="https://dghud-maps.wallfamilyarchive.com/v1/maps"; local ids={}; local timer; local finished=false
  local function cleanup() for _,id in ipairs(ids) do killAnonymousEventHandler(id) end; if timer then killTimer(timer) end end
  local function finish(value,err) if finished then return end; finished=true; cleanup(); done(value,err) end
  ids[#ids+1]=registerAnonymousEventHandler("sysPostHttpDone",function(_,actual,body) if actual~=url then return end; local parsed,value=pcall(yajl.to_value,body or ""); if not parsed or type(value)~="table" then return finish(nil,"publisher returned an invalid response") end; if value.ok~=true then return finish(nil,value.error or "map submission was rejected") end; finish(value) end)
  ids[#ids+1]=registerAnonymousEventHandler("sysPostHttpError",function(_,message,actual) if actual==url then finish(nil,message or "map upload failed") end end)
  timer=tempTimer(60,function() timer=nil; finish(nil,"map upload timed out") end)
  local queued,err=postHTTP(payload,url,{["Content-Type"]="application/json",["Accept"]="application/json"}); if queued==false then cleanup(); return nil,err or "Mudlet could not start the upload" end
  return true
end
local function urlEncode(value) return tostring(value or ""):gsub("\n","%%0A"):gsub("([^%w%-_%.~%%])",function(char) return string.format("%%%02X",string.byte(char)) end) end
function Adapter:submitFeedback(entry,done)
  if type(entry)~="table" then return nil,"feedback is required" end; if type(done)~="function" then return nil,"feedback callback is required" end
  local kind=entry.kind=="request" and "request" or entry.kind=="feedback" and "feedback" or nil; if not kind then return nil,"feedback type is invalid" end
  local summary=tostring(entry.summary or ""):match("^%s*(.-)%s*$"); local details=tostring(entry.details or ""):match("^%s*(.-)%s*$")
  if #summary<3 or #summary>200 then return nil,"summary must be 3-200 characters" end; if #details<10 or #details>10000 then return nil,"description must be 10-10000 characters" end
  if summary:find("[%z\1-\8\11\12\14-\31]") or details:find("[%z\1-\8\11\12\14-\31]") then return nil,"feedback contains unsupported characters" end
  if type(postHTTP)~="function" then return nil,"Mudlet HTTP upload support is unavailable" end
  local request={component=kind=="request" and "feature_request" or "user_feedback",edition=tostring((DGHUD and DGHUD.settings and DGHUD.settings.edition) or "unknown"),version=tostring(self.settings and self.settings.version or (DGHUD and DGHUD.settings and DGHUD.settings.version) or "unknown"),mudlet_version=tostring((self.mudletVersion and self:mudletVersion()) or "unknown"),message=summary,details="Type: "..kind.."\nDescription:\n"..details}
  local ok,payload=pcall(yajl.to_string,request); if not ok or type(payload)~="string" then return nil,"could not encode feedback" end; if #payload>16000 then return nil,"feedback exceeds the safety limit" end
  local url="https://dghud-maps.wallfamilyarchive.com/v1/diagnostics"; local ids={}; local timer; local finished=false
  local function cleanup() for _,id in ipairs(ids) do killAnonymousEventHandler(id) end; if timer then killTimer(timer) end end
  local function finish(value,err) if finished then return end; finished=true; cleanup(); done(value,err) end
  ids[#ids+1]=registerAnonymousEventHandler("sysPostHttpDone",function(_,actual,body) if actual~=url then return end; local parsed,value=pcall(yajl.to_value,body or ""); if not parsed or type(value)~="table" or value.ok~=true then return finish(nil,type(value)=="table" and value.error or "feedback service returned an invalid response") end; finish(value) end)
  ids[#ids+1]=registerAnonymousEventHandler("sysPostHttpError",function(_,message,actual) if actual==url then finish(nil,message or "feedback upload failed") end end)
  timer=tempTimer(30,function() timer=nil; finish(nil,"feedback upload timed out") end); local queued,err=postHTTP(payload,url,{["Content-Type"]="application/json",["Accept"]="application/json"}); if queued==false then cleanup(); return nil,err or "Mudlet could not start the feedback upload" end; return true
end
function Adapter:reportMapTransfer(message,isError)
  local color=isError and "red" or "gold"; cecho("\n<"..color..">[DGHUD Maps]<reset> "..tostring(message).."\n"); return true
end
function Adapter:timestamp() return os.date("%Y-%m-%dT%H:%M:%S%z") end
function Adapter:reportChatErrorOnce(message) cecho("\n<red>[DGHUD Chat]<reset> "..tostring(message).."\n") end
function Adapter:reportChatStatus(status)
  status=type(status)=="table" and status or {}
  local storage=status.storage_key or "unknown"; local error=status.last_storage_error or "none"
  cecho("\n<gold>[DGHUD Chat]<reset> filter="..tostring(status.active_filter or "OFF").." visible="..tostring(status.visible_count or 0).." storage="..tostring(storage).." last storage error="..tostring(error).."\n")
  return status
end
function Adapter:reportChatClear(kind,count)
  if kind=="saved" then cecho("\n<gold>[DGHUD Chat]<reset> Permanently removed "..tostring(count or 0).." saved chat log files and cleared the chatbox.\n")
  else cecho("\n<gold>[DGHUD Chat]<reset> Cleared "..tostring(count or 0).." visible chat entries; saved history was kept.\n") end
  return true
end
function Adapter:reportColorizerStatus(status)
  if type(status)~="table" then status={enabled=status==true} end
  local function word(value) return value and "ON" or "OFF" end
  cecho("\n<gold>[DGHUD Options]<reset> All "..word(status.enabled).."  Room "..word(status.room).."  Exits "..word(status.exits).."  Currency "..word(status.currency).."  Races "..word(status.races).."  Classes "..word(status.classes).."  Travel "..word(status.portal).."  Attacks "..word(status.attack).."  Damage "..word(status.damage).."  Danger "..word(status.danger).."  Recovery "..word(status.recovery).."  Costs "..word(status.upkeep).."  Spells "..word(status.spell).."  Discovery "..word(status.discovery).."  Illumination "..word(status.illumination).."  World "..word(status.world).."\n")
  return true
end
function Adapter:reportSmartAlert(message)
  cecho("\n<gold>[DGHUD Alert]<reset> "..tostring(message):gsub("[<>%c]"," ").."\n")
end
function Adapter:reportHunt(message) cecho("\n<gold>[DGHUD Hunting]<reset> "..message.."\n"); return true end
function Adapter:reportRoller(message) cecho("\n<gold>[DGHUD Roller]<reset> "..tostring(message or "").."\n"); return true end
function Adapter:alertLatentPsion()
  if type(rawget(_G,"beep"))=="function" then pcall(beep) elseif type(rawget(_G,"echo"))=="function" then pcall(echo,"\a") end
  return true
end
function Adapter:reportCharacterRefresh() cecho("\n<gold>[DGHUD]<reset> Refreshing inventory, combat, character, religion, runes, prepared spells, language, skills, and time…\n"); return true end
function Adapter:reportRefreshResult(success,message,partial)
  -- In a trigger after deleteLine(), echo appends to the preceding row.
  local text=success and "<green>[DGHUD] Refresh completed."
    or (partial and "<gold>" or "<red>").."[DGHUD] "..tostring(message or "Refresh failed.")
  cecho("\n"..text.."<reset>\n")
  return true
end
function Adapter:reportDisplayTextScale(name) cecho("\n<gold>[DGHUD]<reset> HUD text size: <white>"..tostring(name or "Normal").."<reset>.\n"); return true end
function Adapter:reportLayoutStatus(status)
  status=type(status)=="table" and status or {}
  cecho("\n<gold>[DGHUD Layout]<reset> "..tostring(status.window_width or 0).."x"..tostring(status.window_height or 0).."  mode=<white>"..tostring(status.mode or "unknown").."<reset>  rails="..tostring(status.left_width or 0).."/"..tostring(status.right_width or 0).."  center="..tostring(status.center_width or 0).."\n")
  cecho("<gold>[DGHUD Layout]<reset> lists="..tostring(status.right_lists_mode or "hidden").."  fonts="..tostring(status.body_font or 0).."/"..tostring(status.list_font or 0).."/"..tostring(status.chat_font or 0).."  text="..tostring(status.text_preset or "normal").."  wrap="..tostring(status.wrap_mode or "automatic")..":"..tostring(status.wrap_columns or 0).."\n")
  cecho("<gold>[DGHUD Layout]<reset> view schema="..tostring(status.view_schema or 0).." contract="..tostring(status.view_contract or "unavailable").."\n")
  return status
end
function Adapter:reportCommandError(message) cecho("\n<red>[DGHUD]<reset> "..tostring(message or "Command failed.").."\n"); return true end
function Adapter:standaloneRollerPresent() return type(rawget(_G,"OGDGROLLER"))=="table" end
function Adapter:startRollerLog(config)
  local lfs=require("character_storage").filesystem()
  local function component(value,fallback) value=tostring(value or ""):gsub("[^%w%._%-]","_"); if value=="" or value=="." or value==".." then return fallback end; return value end
  local base=Adapter.dataBase(); lfs.mkdir(base)
  local folder=base.."/"..component(config.log_folder,"og_dg_roller"); lfs.mkdir(folder)
  local stamp=os.date("%Y-%m-%d_%H-%M-%S")
  local log={session=folder.."/session_"..stamp..".txt",master=folder.."/"..component(config.master_file,"og_dg_rolls_master.txt")}
  log.session_handle=io.open(log.session,"ab"); log.master_handle=io.open(log.master,"ab")
  if not log.session_handle or not log.master_handle then if log.session_handle then log.session_handle:close() end; if log.master_handle then log.master_handle:close() end; return nil,"could not open roller logs" end
  return log
end
function Adapter:appendRollerLog(log,message)
  local line=os.date("%Y-%m-%d %H:%M:%S ")..tostring(message or "").."\n"
  local a,ae=log.session_handle:write(line); if not a then return nil,ae end; local b,be=log.session_handle:flush(); if not b then return nil,be end
  local c,ce=log.master_handle:write(line); if not c then return nil,ce end; local d,de=log.master_handle:flush(); if not d then return nil,de end
  return true
end
function Adapter:closeRollerLog(log) if log.session_handle then log.session_handle:close(); log.session_handle=nil end; if log.master_handle then log.master_handle:close(); log.master_handle=nil end; return true end
local function rollerSettingsPath() return Adapter.dataBase().."/roller-settings.lua" end
function Adapter.rollerSettingsSnapshot(config)
  config=type(config)=="table" and config or {}; local optional={target_total=true,hard_stop=true,max_rolls=true,minimum_greats=true,minimum_good_plus=true,minimum_fit=true}
  local alerts,alertErr=require("autoroller_audio").validate(config.alerts)
  if not alerts then return nil,alertErr end
  local fields={"target_total","hard_stop","max_rolls","reroll_delay","reroll_command","arrange_mode","minimum_greats","minimum_good_plus","minimum_fit","auto_start_on_name","use_min_stats","require_min_stats_to_stop","show_every_roll","logging_enabled","log_folder","master_file"}
  local result={schema=4,min_stats={},alerts=alerts}
  for _,key in ipairs(fields) do local value=config[key]; if optional[key] and value==nil then value=false end; result[key]=value end
  if result.arrange_mode==nil then result.arrange_mode="manual" end
  for _,key in ipairs({"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK","VOI","APP","MP"}) do local value=(config.min_stats or {})[key]; if value==nil then value=false end; result.min_stats[key]=value end
  return result
end
function Adapter.rollerSettingsSource(config)
  local snapshot,snapshotErr=Adapter.rollerSettingsSnapshot(config); if not snapshot then return nil,snapshotErr end
  local fields={"target_total","hard_stop","max_rolls","reroll_delay","reroll_command","arrange_mode","minimum_greats","minimum_good_plus","minimum_fit","auto_start_on_name","use_min_stats","require_min_stats_to_stop","show_every_roll","logging_enabled","log_folder","master_file"}
  local function literal(value) if type(value)=="string" then return string.format("%q",value) elseif value==nil then return "nil" else return tostring(value) end end
  local lines={"return {","  schema="..snapshot.schema..","}
  for _,key in ipairs(fields) do lines[#lines+1]="  "..key.."="..literal(snapshot[key]).."," end
  lines[#lines+1]="  min_stats={"
  for _,key in ipairs({"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK","VOI","APP","MP"}) do lines[#lines+1]="    "..key.."="..literal(snapshot.min_stats[key]).."," end
  lines[#lines+1]="  },"; lines[#lines+1]="  alerts={"
  for _,key in ipairs({"enabled","sound","volume","repeat_enabled","custom_file","custom_name"}) do
    lines[#lines+1]="    "..key.."="..literal(snapshot.alerts[key])..","
  end
  lines[#lines+1]="  },"; lines[#lines+1]="}"; return table.concat(lines,"\n")
end
function Adapter:saveRollerSettings(config)
  local source,sourceErr=Adapter.rollerSettingsSource(config); if not source then return nil,sourceErr end
  local base,why=settingsBase(); if not base then return nil,why end; local temp=rollerSettingsPath()..".tmp"
  local file,err=io.open(temp,"wb"); if not file then return nil,err end; local wrote,writeErr=file:write(source); if not wrote then file:close(); os.remove(temp); return nil,writeErr end; local closed,closeErr=file:close(); if closed==nil then os.remove(temp); return nil,closeErr end
  local destination=rollerSettingsPath(); local backup=destination..".bak"; os.remove(backup)
  local existing=io.open(destination,"rb"); if existing then existing:close(); local moved,moveErr=os.rename(destination,backup); if not moved then os.remove(temp); return nil,moveErr end end
  local ok,renameErr=os.rename(temp,destination); if not ok then os.rename(backup,destination); return nil,renameErr end; os.remove(backup); return true
end
function Adapter.loadRollerSettings()
  local path=rollerSettingsPath(); local source=""; local file=io.open(path,"rb"); if file then source=file:read("*a") or ""; file:close() end
  local loader=loadfile(path); if not loader then return nil end; local ok,value=pcall(loader); if not ok or type(value)~="table" then return nil end
  if tostring(value.reroll_command or ""):lower()=="n" then value.reroll_command="reroll" end
  local schema=tonumber(value.schema) or 0
  if schema<2 then
    value.min_stats=type(value.min_stats)=="table" and value.min_stats or {}
    if value.min_stats.MP==nil then value.min_stats.MP=false end
    for _,key in ipairs({"target_total","hard_stop","max_rolls"}) do if value[key]==nil and source:match("%f[%w_]"..key.."%f[^%w_]%s*=%s*nil%f[^%w_]") then value[key]=false end end
    for _,key in ipairs({"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","VOI","PER","APP"}) do if value.min_stats[key]==nil and source:match("%f[%w_]"..key.."%f[^%w_]%s*=%s*nil%f[^%w_]") then value.min_stats[key]=false end end
  end
  if schema<3 then
    if value.arrange_mode==nil then value.arrange_mode="manual" end
    if value.minimum_greats==nil then value.minimum_greats=false end
    if value.minimum_good_plus==nil then value.minimum_good_plus=false end
  end
  if schema<4 then
    value.min_stats=type(value.min_stats)=="table" and value.min_stats or {}
    if value.min_stats.PRE==nil and value.min_stats.VOI~=nil then value.min_stats.PRE=value.min_stats.VOI end
    if value.min_stats.LUK==nil and value.min_stats.APP~=nil then value.min_stats.LUK=value.min_stats.APP end
  end
  local alerts=require("autoroller_audio").validate(value.alerts); if not alerts then return nil end
  value.alerts=alerts; value.schema=4; return value
end
local function mapperSettingsPath() return Adapter.dataBase().."/mapper-settings.lua" end
function Adapter:saveMapperSettings(config)
  local base,why=settingsBase(); if not base then return nil,why end; local destination=mapperSettingsPath(); local temp=destination..".tmp"
  local file,err=io.open(temp,"wb"); if not file then return nil,err end
  local function n(key,default) return tonumber(config and config[key]) or default end; local transitions=config and config.transition_submaps or {}
  local body=string.format("return { schema=2, enabled=%s, minimum_height=%g, height_percent=%g, maximum_height=%g, zoom_step=%g, zoom_min=%g, zoom_max=%g, walk_timeout=%g, special_timeout=%g, transition_submaps={gate=%s,portal=%s,door=%s,arch=%s,path=%s,other=%s} }\n",tostring(not (config and config.enabled==false)),n("minimum_height",90),n("height_percent",.4),n("maximum_height",380),n("zoom_step",2.5),n("zoom_min",3),n("zoom_max",60),n("walk_timeout",12),n("special_timeout",12),tostring(transitions.gate==true),tostring(transitions.portal==true),tostring(transitions.door==true),tostring(transitions.arch==true),tostring(transitions.path==true),tostring(transitions.other==true))
  local wrote,writeErr=file:write(body); if not wrote then file:close(); os.remove(temp); return nil,writeErr end
  local closed,closeErr=file:close(); if closed==nil then os.remove(temp); return nil,closeErr end
  local backup=destination..".bak"; os.remove(backup)
  local existing=io.open(destination,"rb"); if existing then existing:close(); local moved,moveErr=os.rename(destination,backup); if not moved then os.remove(temp); return nil,moveErr end end
  local ok,renameErr=os.rename(temp,destination); if not ok then os.rename(backup,destination); return nil,renameErr end; os.remove(backup); return true
end
function Adapter.loadMapperSettings()
  local loader=loadfile(mapperSettingsPath()); if not loader then return nil end; local ok,value=pcall(loader); if not ok or type(value)~="table" or type(value.enabled)~="boolean" then return nil end
  local source=type(value.transition_submaps)=="table" and value.transition_submaps or {}; value.transition_submaps={}
  for _,key in ipairs({"gate","portal","door","arch","path","other"}) do value.transition_submaps[key]=source[key]==true end
  value.schema=2; return value
end
local function updateSettingsPath() return Adapter.dataBase().."/update-settings.lua" end
function Adapter:saveUpdateSettings(config)
  local base,why=settingsBase(); if not base then return nil,why end; local destination=updateSettingsPath(); local temp=destination..".tmp"
  local file,err=io.open(temp,"wb"); if not file then return nil,err end
  local wrote,writeErr=file:write("return { auto_apply="..tostring(type(config)=="table" and config.auto_apply==true).." }\n")
  if not wrote then file:close(); os.remove(temp); return nil,writeErr end; local closed,closeErr=file:close(); if closed==nil then os.remove(temp); return nil,closeErr end
  local backup=destination..".bak"; os.remove(backup); local existing=io.open(destination,"rb"); if existing then existing:close(); local moved,moveErr=os.rename(destination,backup); if not moved then os.remove(temp); return nil,moveErr end end
  local ok,renameErr=os.rename(temp,destination); if not ok then os.rename(backup,destination); return nil,renameErr end; os.remove(backup); return true
end
function Adapter.loadUpdateSettings()
  local loader=loadfile(updateSettingsPath()); if not loader then return nil end; local ok,value=pcall(loader); if ok and type(value)=="table" and type(value.auto_apply)=="boolean" then return value end; return nil
end
local function displaySettingsPath() return Adapter.dataBase().."/display-settings.lua" end
local RefreshSettings=require("settings")
function Adapter.displaySettingsSnapshot(config)
  local scale=tonumber(type(config)=="table" and config.side_text_scale)
  if not scale or scale<.8 or scale>1.2 then return nil,"HUD text scale must be between 0.8 and 1.2" end
  local autoWrap=config.auto_wrap
  if autoWrap==nil then autoWrap=true elseif type(autoWrap)~="boolean" then return nil,"automatic main-window wrap must be a boolean" end
  local alignInput=config.align_input
  if alignInput==nil then alignInput=false elseif type(alignInput)~="boolean" then return nil,"main input alignment must be a boolean" end
  local mainSkills=config.main_skills
  if mainSkills==nil then mainSkills=true elseif type(mainSkills)~="boolean" then return nil,"main skills display must be a boolean" end
  local skillFilter=config.skill_filter
  if skillFilter==nil then skillFilter=true elseif type(skillFilter)~="boolean" then return nil,"skill filters must be a boolean" end
  local visibilityStatus=config.visibility_status
  if visibilityStatus==nil then visibilityStatus=true elseif type(visibilityStatus)~="boolean" then return nil,"Visibility display must be ON or OFF" end
  if config.refresh_on_login~=nil and type(config.refresh_on_login)~="boolean" then return nil,"Invalid login refresh choice" end
  if config.smart_refresh~=nil and type(config.smart_refresh)~="boolean" then return nil,"Invalid smart refresh choice" end
  local seconds=RefreshSettings.refreshSeconds(config.auto_refresh_seconds)
  if config.auto_refresh_seconds~=nil and config.auto_refresh_seconds~=seconds then return nil,"Invalid refresh interval" end
  local sections=RefreshSettings.refreshSections(config.auto_refresh_sections)
  if config.auto_refresh_sections~=nil then
    if type(config.auto_refresh_sections)~="table" then return nil,"Invalid refresh sections" end
    for key,value in pairs(config.auto_refresh_sections) do
      if value~=sections[key] then return nil,"Invalid refresh section" end
    end
  end
  local movementButtons=config.movement_buttons
  if movementButtons==nil then movementButtons=false elseif type(movementButtons)~="boolean" then return nil,"Movement buttons must be ON or OFF" end
  local combineSkillsRunes=config.combine_skills_runes
  if combineSkillsRunes==nil then combineSkillsRunes=true elseif type(combineSkillsRunes)~="boolean" then return nil,"Combined Skills / Runes must be ON or OFF" end
  local skillsRunesTab=config.skills_runes_tab
  if skillsRunesTab==nil then skillsRunesTab="skills" elseif skillsRunesTab~="skills" and skillsRunesTab~="runes" and skillsRunesTab~="spells" and skillsRunesTab~="tactical" then return nil,"Choose Skills, Runes, Spells or Tactical" end
  local sorts={}
  local quick={}
  for _,key in ipairs({"shoprenew","shoprenewall","shoprenewmissing","trainall"}) do
    local enabled=config[key]
    if enabled==nil then enabled=true elseif type(enabled)~="boolean" then return nil,key.." must be ON or OFF" end
    quick[key]=enabled
  end
  for _,key in ipairs({"main_skill_sort","sidebar_skill_sort"}) do
    local selected=config[key]; if selected==nil then selected=SkillSort.normalize() end
    local value,err=SkillSort.validate(selected)
    if not value then return nil,err end
    sorts[key]=value
  end
  return {side_text_scale=scale,auto_wrap=autoWrap,align_input=alignInput,main_skills=mainSkills,skill_filter=skillFilter,visibility_status=visibilityStatus,
    shoprenew=quick.shoprenew,shoprenewall=quick.shoprenewall,shoprenewmissing=quick.shoprenewmissing,trainall=quick.trainall,
    movement_buttons=movementButtons,combine_skills_runes=combineSkillsRunes,skills_runes_tab=skillsRunesTab,
    refresh_profile=RefreshSettings.profile(config.refresh_profile),avoid_falls=config.avoid_falls==true,
    refresh_on_login=config.refresh_on_login~=false,smart_refresh=config.smart_refresh==true,auto_refresh_seconds=seconds,auto_refresh_sections=sections,
    main_skill_sort=sorts.main_skill_sort,sidebar_skill_sort=sorts.sidebar_skill_sort}
end
function Adapter:saveDisplaySettings(config)
  local snapshot,snapshotErr=Adapter.displaySettingsSnapshot(config); if not snapshot then return nil,snapshotErr end
  local base,why=settingsBase(); if not base then return nil,why end; local destination=displaySettingsPath(); local temp=destination..".tmp"
  local file,err=io.open(temp,"wb"); if not file then return nil,err end
  local function sortSource(value)
    -- Only validated enum values are serialized; no user text becomes code.
    return string.format("{primary=%q,direction=%q,secondary=%q,secondary_direction=%q,tertiary=%q,tertiary_direction=%q}",
      value.primary,value.direction,value.secondary,value.secondary_direction,value.tertiary,value.tertiary_direction)
  end
  local sections={}
  for _,key in ipairs(RefreshSettings.refreshCommands) do
    sections[#sections+1]=string.format("[%q]=%s",key,tostring(snapshot.auto_refresh_sections[key]))
  end
  local wrote,writeErr=file:write(string.format("return { side_text_scale=%.3f, auto_wrap=%s, align_input=%s, main_skills=%s, skill_filter=%s, visibility_status=%s, shoprenew=%s, shoprenewall=%s, shoprenewmissing=%s, trainall=%s, movement_buttons=%s, combine_skills_runes=%s, skills_runes_tab=%q, main_skill_sort=%s, sidebar_skill_sort=%s, refresh_on_login=%s, smart_refresh=%s, refresh_profile=%q, avoid_falls=%s, auto_refresh_seconds=%d, auto_refresh_sections={%s} }\n",snapshot.side_text_scale,tostring(snapshot.auto_wrap),tostring(snapshot.align_input),tostring(snapshot.main_skills),tostring(snapshot.skill_filter),tostring(snapshot.visibility_status),tostring(snapshot.shoprenew),tostring(snapshot.shoprenewall),tostring(snapshot.shoprenewmissing),tostring(snapshot.trainall),tostring(snapshot.movement_buttons),tostring(snapshot.combine_skills_runes),snapshot.skills_runes_tab,sortSource(snapshot.main_skill_sort),sortSource(snapshot.sidebar_skill_sort),tostring(snapshot.refresh_on_login),tostring(snapshot.smart_refresh),snapshot.refresh_profile,tostring(snapshot.avoid_falls),snapshot.auto_refresh_seconds,table.concat(sections,","))); if not wrote then file:close(); os.remove(temp); return nil,writeErr end
  local closed,closeErr=file:close(); if closed==nil then os.remove(temp); return nil,closeErr end
  local backup=destination..".bak"; os.remove(backup); local existing=io.open(destination,"rb"); if existing then existing:close(); local moved,moveErr=os.rename(destination,backup); if not moved then os.remove(temp); return nil,moveErr end end
  local ok,renameErr=os.rename(temp,destination); if not ok then os.rename(backup,destination); return nil,renameErr end; os.remove(backup); return true
end
function Adapter.loadDisplaySettings()
  local loader=loadfile(displaySettingsPath()); if not loader then return nil end
  local ok,value=pcall(loader); if not ok or type(value)~="table" then return nil end
  -- Bad/legacy sorting values cannot erase unrelated saved display choices.
  value.main_skill_sort=SkillSort.normalize(value.main_skill_sort)
  value.sidebar_skill_sort=SkillSort.normalize(value.sidebar_skill_sort)
  value.movement_buttons=value.movement_buttons==true
  value.auto_refresh_seconds=RefreshSettings.refreshSeconds(value.auto_refresh_seconds)
  value.auto_refresh_sections=RefreshSettings.refreshSections(value.auto_refresh_sections)
  if type(value.combine_skills_runes)~="boolean" then value.combine_skills_runes=true end
  if value.skills_runes_tab~="skills" and value.skills_runes_tab~="runes" and value.skills_runes_tab~="spells" and value.skills_runes_tab~="tactical" then value.skills_runes_tab="skills" end
  local snapshot=Adapter.displaySettingsSnapshot(value); return snapshot
end
local function chatSettingsPath() return Adapter.dataBase().."/chat-settings.lua" end
local ChatChannels=require("chat_channels")
local chatAllSourceOrder=ChatChannels.sourceOrder
function Adapter.chatSettingsSnapshot(config)
  local order=type(config)=="table" and config.tab_order or nil; if type(order)~="table" then return nil,"chat tab order must be a table" end
  if config.visible~=nil and type(config.visible)~="boolean" then return nil,"chat visibility must be a boolean" end
  local result={tab_order={},visible=config.visible~=false}; local seen={}
  if config.size_mode~=nil or config.height_pixels~=nil then
    local mode=config.size_mode
    if mode~="compact" and mode~="normal" and mode~="large" and mode~="custom" then return nil,"Invalid chat height preset." end
    local wanted=mode
    if mode=="custom" then
      local value=config.height_pixels
      wanted=(type(value)=="number" or type(value)=="string") and tonumber(value) or nil
    end
    local size,err=require("chat_size").change(config,wanted)
    if not size then return nil,err end
    result.size_mode=size.size_mode; result.height_pixels=size.height_pixels
  end
  for _,field in ipairs({"capture_outgoing"}) do
    if config[field]~=nil and type(config[field])~="boolean" then return nil,"Chat preferences must be ON or OFF" end
  end
  result.capture_outgoing=config.capture_outgoing~=false
  result.combine_links=true
  if config.combined_tab_order~=nil then
    if type(config.combined_tab_order)~="table" then return nil,"Combined link tab order must be a table" end
    result.combined_tab_order=ChatChannels.combinedTabOrder(config.combined_tab_order)
    while #result.combined_tab_order>require("chat_sounds").MAX_TABS do table.remove(result.combined_tab_order) end
  end
  local tabLimit=require("chat_sounds").MAX_TABS
  for index,value in ipairs(order) do
    if index>tabLimit then break end
    local category=ChatChannels.category(value)
    if category~="" and #category<=32 and not category:find("[%c<>]") and category~="OWN" and category~="WHISPER" and not seen[category] then result.tab_order[#result.tab_order+1]=category; seen[category]=true end
  end
  if #result.tab_order==0 then return nil,"chat tab order is empty" end
  if config.all_sources~=nil then
    if type(config.all_sources)~="table" then return nil,"ALL tab sources must be a table" end
    for _,category in ipairs({"ROOM","WHISPER","ESP","CONTACT","MENTAL","DRAGON","PSYCIAN","SECIAN","STAFF","COMBAT","WORLD"}) do
      local value=config.all_sources[category]
      if value~=nil and type(value)~="boolean" then return nil,"ALL tab source values must be booleans" end
    end
    result.all_sources=ChatChannels.allSources(config.all_sources)
  end
  if config.hide_from_main~=nil then
    if type(config.hide_from_main)~="table" then return nil,"Invalid main window filters." end
    for _,key in ipairs(ChatChannels.mainOrder) do
      local value=config.hide_from_main[key]
      if value~=nil and type(value)~="boolean" then return nil,"Invalid main window filter." end
    end
    result.hide_from_main=ChatChannels.mainFilters(config.hide_from_main)
  end
  if config.sounds~=nil then
    local sounds,err=require("chat_sounds").validate(config.sounds)
    if not sounds then return nil,err end
    result.sounds=sounds
  end
  return result
end
function Adapter:saveChatSettings(config)
  local snapshot,snapshotErr=Adapter.chatSettingsSnapshot(config); if not snapshot then return nil,snapshotErr end
  local base,why=settingsBase(); if not base then return nil,why end; local destination=chatSettingsPath(); local temp=destination..".tmp"; local values={}
  for _,value in ipairs(snapshot.tab_order) do values[#values+1]=string.format("%q",value) end
  local file,err=io.open(temp,"wb"); if not file then return nil,err end
  local sourceValues={}; for _,category in ipairs(chatAllSourceOrder) do if snapshot.all_sources then sourceValues[#sourceValues+1]="["..string.format("%q",category).."]="..tostring(snapshot.all_sources[category]==true) end end
  local sources=#sourceValues>0 and ", all_sources={"..table.concat(sourceValues,",").."}" or ""
  if snapshot.hide_from_main then
    local filters={}
    for _,key in ipairs(ChatChannels.mainOrder) do
      filters[#filters+1]=key.."="..tostring(snapshot.hide_from_main[key])
    end
    sources=sources..", hide_from_main={"..table.concat(filters,",").."}"
  end
  local sounds=""
  local presentation=", capture_outgoing="..tostring(snapshot.capture_outgoing)..", combine_links="..tostring(snapshot.combine_links)
  if snapshot.size_mode then
    presentation=presentation..", size_mode="..string.format("%q",snapshot.size_mode)
    if snapshot.height_pixels then presentation=presentation..string.format(", height_pixels=%d",snapshot.height_pixels) end
  end
  if snapshot.combined_tab_order then
    local combined={}
    for _,value in ipairs(snapshot.combined_tab_order) do combined[#combined+1]=string.format("%q",value) end
    presentation=presentation..", combined_tab_order={"..table.concat(combined,",").."}"
  end
  if snapshot.sounds then
    local tabs,order={},{}
    for category in pairs(snapshot.sounds.tabs) do order[#order+1]=category end
    table.sort(order)
    for _,category in ipairs(order) do
      local tab=snapshot.sounds.tabs[category]
      tabs[#tabs+1]=string.format("[%q]={enabled=%s,sound=%q}",category,tostring(tab.enabled),tab.sound)
    end
    sounds=string.format(", sounds={volume=%d,tabs={%s}}",snapshot.sounds.volume,table.concat(tabs,","))
  end
  local wrote,writeErr=file:write("return { visible="..tostring(snapshot.visible)..", tab_order={"..table.concat(values,",").."}"..sources..sounds..presentation.." }\n"); if not wrote then file:close(); os.remove(temp); return nil,writeErr end
  local closed,closeErr=file:close(); if closed==nil then os.remove(temp); return nil,closeErr end
  local backup=destination..".bak"; os.remove(backup); local existing=io.open(destination,"rb"); if existing then existing:close(); local moved,moveErr=os.rename(destination,backup); if not moved then os.remove(temp); return nil,moveErr end end
  local ok,renameErr=os.rename(temp,destination); if not ok then os.rename(backup,destination); return nil,renameErr end; os.remove(backup); return true
end
function Adapter.loadChatSettings()
  local loader=loadfile(chatSettingsPath()); if not loader then return nil end; local ok,value=pcall(loader); if not ok then return nil end
  local snapshot=Adapter.chatSettingsSnapshot(value); return snapshot
end
local function prepareChatSound(sounds,record,base)
  local lfs=require("character_storage").filesystem()
  if type(sounds.wav)~="function" then return nil,"chat sound generation is unavailable" end
  local generated,wav,generationErr=pcall(sounds.wav,record.id)
  if not generated then return nil,tostring(wav) end
  if type(wav)~="string" or #wav<44 or #wav>=65536 or wav:sub(1,4)~="RIFF" or wav:sub(9,12)~="WAVE" then return nil,generationErr or "invalid generated chat sound" end
  if type(lfs)~="table" or type(lfs.symlinkattributes)~="function" or type(lfs.mkdir)~="function" then return nil,"sound filesystem inspection is unavailable" end
  if type(io)~="table" or type(io.open)~="function" then return nil,"sound file access is unavailable" end
  local function mode(path)
    local inspected,value,err,code=pcall(lfs.symlinkattributes,path,"mode")
    if not inspected then return nil,tostring(value) end
    if value==nil and err and code~=2 then
      local lower=tostring(err):lower()
      if not lower:find("no such file",1,true) and not lower:find("cannot find the file",1,true) then return nil,tostring(err) end
    end
    return value
  end
  local directory=base.."/chat-sounds-v1"
  -- Inspect only the persistent parent, our cache directory, and this catalog file.
  for _,path in ipairs({base,directory}) do
    local current,err=mode(path); if err then return nil,err end
    if current==nil then
      local called,made,makeErr=pcall(lfs.mkdir,path)
      if not called or not made then return nil,tostring(makeErr or (not called and made) or "could not create chat sound directory") end
      current,err=mode(path); if err then return nil,err end
    end
    if current~="directory" then return nil,"chat sound cache path is not a regular directory" end
  end
  local path=directory.."/"..record.file
  local current,err=mode(path); if err then return nil,err end
  if current~=nil and current~="file" then return nil,"chat sound cache path is not a regular file" end
  local opened,file,openErr=pcall(io.open,path,current and "rb" or "wb")
  if not opened or not file then return nil,tostring(openErr or (not opened and file) or "could not open chat sound cache") end
  if current then
    local read,content,readErr=pcall(function() return file:read(65536) end)
    local closed,closeResult,closeErr=pcall(function() return file:close() end)
    if not read or content==nil then return nil,tostring(readErr or (not read and content) or "could not read chat sound cache") end
    if not closed or not closeResult then return nil,tostring(closeErr or closeResult or "could not close chat sound cache") end
    -- Exact comparison validates the bounded WAV and leaves unrelated files untouched.
    if content~=wav then return nil,"chat sound cache conflicts with the built-in sound" end
  else
    local wrote,result,writeErr=pcall(function() return file:write(wav) end)
    local closed,closeResult,closeErr=pcall(function() return file:close() end)
    if not wrote or not result or not closed or not closeResult then
      -- This call created the file; discard only its incomplete output on failure.
      pcall(os.remove,path)
      return nil,tostring(writeErr or (not wrote and result) or closeErr or (not closed and closeResult) or "could not write chat sound cache")
    end
  end
  return path
end
function Adapter:playChatSound(soundId,volume)
  if type(volume)~="number" or volume~=volume or volume<1 or volume>100 or volume%1~=0 then return nil,"chat sound volume must be an integer between 1 and 100" end
  if type(soundId)~="string" or not soundId:match("^[a-z]+$") then return nil,"invalid chat sound" end
  local loaded,sounds=pcall(require,"chat_sounds")
  if not loaded or type(sounds)~="table" or type(sounds.get)~="function" then return nil,"chat sound catalog is unavailable" end
  local found,record=pcall(sounds.get,soundId)
  -- The catalog is the allowlist; never accept a caller-supplied path or URL.
  if not found or type(record)~="table" or record.id~=soundId or record.file~="chat-"..soundId.."-v1.wav" then return nil,"invalid built-in chat sound" end
  if type(playSoundFile)~="function" then return nil,"sound playback is unavailable" end
  if type(getMudletHomeDir)~="function" then return nil,"Mudlet profile directory is unavailable" end
  local gotHome,home=pcall(getMudletHomeDir)
  if not gotHome or type(home)~="string" or home=="" or home:find("%c") then return nil,"Mudlet profile directory is unavailable" end
  local base=Adapter.dataBase(home); local path=base.."/chat-sounds-v1/"..record.file
  if not (self.chatSoundsReady and self.chatSoundsReady[path]) then
    local prepared,err=prepareChatSound(sounds,record,base); if not prepared then return nil,err end
    self.chatSoundsReady=self.chatSoundsReady or {}; self.chatSoundsReady[path]=true
  end
  local played,result,err=pcall(playSoundFile,{name=path,volume=volume,loops=1,key="DGHUD.ChatAlert",tag="DGHUD.ChatAlert"})
  if not played then return nil,tostring(result) end
  if result==false or (result==nil and err~=nil) then return nil,tostring(err or "could not play built-in chat sound") end
  return true
end
local function keybindingSettingsPath() return Adapter.dataBase().."/keybindings-settings.lua" end
function Adapter.keybindingSettingsSnapshot(config)
  local Keybindings=require("keybindings"); return Keybindings.validate(config)
end
function Adapter:saveKeybindingSettings(config)
  local snapshot,validationErr=Adapter.keybindingSettingsSnapshot(config); if not snapshot then return nil,validationErr end
  local base,why=settingsBase(); if not base then return nil,why end; local destination=keybindingSettingsPath(); local temp=destination..".tmp"; local values={}
  for _,key in ipairs(require("keybindings").order) do values[#values+1]="["..string.format("%q",key).."]="..string.format("%q",snapshot.commands[key]) end
  local file,err=io.open(temp,"wb"); if not file then return nil,err end
  local wrote,writeErr=file:write("return { enabled="..tostring(snapshot.enabled)..", commands={"..table.concat(values,",").."} }\n"); if not wrote then file:close(); os.remove(temp); return nil,writeErr end
  local closed,closeErr=file:close(); if closed==nil then os.remove(temp); return nil,closeErr end
  local backup=destination..".bak"; os.remove(backup); local existing=io.open(destination,"rb"); if existing then existing:close(); local moved,moveErr=os.rename(destination,backup); if not moved then os.remove(temp); return nil,moveErr end end
  local installed,installErr=os.rename(temp,destination); if not installed then os.rename(backup,destination); return nil,installErr end; os.remove(backup); return true
end
function Adapter.loadKeybindingSettings()
  local loader=loadfile(keybindingSettingsPath()); if not loader then return nil end; local ok,value=pcall(loader); if not ok then return nil end; return Adapter.keybindingSettingsSnapshot(value)
end
function Adapter:isKeyBindingUsed(key,api,ignoredIds)
  api=api or _G; local codes=type(api.mudlet)=="table" and api.mudlet.key or nil; local modifiers=type(api.mudlet)=="table" and api.mudlet.keymodifier or nil
  if type(codes)~="table" or type(modifiers)~="table" or codes[key]==nil or modifiers.Keypad==nil then return true,"keypad is unavailable" end
  if type(api.findItems)~="function" or type(api.getKeyCode)~="function" then return true,"collision detection is unavailable" end
  local ok,items=pcall(api.findItems,"","keybind",false); if not ok or type(items)~="table" then return true,"collision detection failed" end
  for _,id in pairs(items) do
    if not (type(ignoredIds)=="table" and (ignoredIds[id] or ignoredIds[tostring(id)])) then
      local read,code,modifier=pcall(api.getKeyCode,id)
      if not read or code==nil or modifier==nil then return true,"collision detection failed" end
      if code==codes[key] and modifier==modifiers.Keypad then return true,"already assigned in Mudlet" end
    end
  end
  return false
end
function Adapter:addKeyBinding(key,callback,api)
  api=api or _G; local codes=type(api.mudlet)=="table" and api.mudlet.key or nil; local modifiers=type(api.mudlet)=="table" and api.mudlet.keymodifier or nil
  if type(api.tempKey)~="function" or type(codes)~="table" or type(modifiers)~="table" or codes[key]==nil or modifiers.Keypad==nil then return nil,"keypad binding API is unavailable" end
  local ok,id=pcall(api.tempKey,modifiers.Keypad,codes[key],callback); if not ok or type(id)~="number" or id<=0 then return nil,ok and "Mudlet rejected the binding" or tostring(id) end; return id
end
function Adapter:removeKeyBinding(id,api) api=api or _G; if type(api.killKey)~="function" then return nil,"key removal API is unavailable" end; local ok,result,err=pcall(api.killKey,id); if not ok then return nil,tostring(result) end; if result~=true then return nil,tostring(err or "Mudlet rejected key removal") end; return true end
function Adapter:schedule(seconds,fn) return tempTimer(seconds,fn) end
function Adapter:cancelTimer(id) return killTimer(id) end
function Adapter:sendCommand(command) return send(command) end
function Adapter:reportQuickAction(message)
  cecho("\n<gold>[DGHUD Quick Commands]<reset> "..tostring(message).."\n")
  return true
end
local refreshCommands={
  ["look in backpack"]=true,
  skills=true,tac=true,status=true,inventory=true,delay=true,info=true,
  ["info religion"]=true,["info runespells"]=true,["info languages"]=true,time=true,["info magick"]=true,
}
function Adapter:sendRefreshCommand(command,api)
  if type(command)~="string" or not (refreshCommands[command] or require("equipment_tracker").commands[command]) then
    return nil,"Invalid character refresh command"
  end
  if api==nil then api=_G end
  if type(api)~="table" or type(api.send)~="function" then return nil,"Mudlet send API is unavailable" end
  -- Mudlet's Always mode overrides send(command,false). Only the enhanced
  -- getter distinguishes it from Script. Scope the change to this one
  -- synchronous send and restore it even when a send handler raises.
  local restore=false
  if type(api.getConfig)=="function" and type(api.setConfig)=="function" then
    local read,mode=pcall(api.getConfig,"showSentText",true)
    if read and mode=="always" then
      local ok,changed=pcall(api.setConfig,"showSentText","script")
      if not ok or changed~=true then return nil,"Cannot silence refresh command echo" end
      restore=true
    end
  end
  local ok,result,err=pcall(api.send,command,false)
  if restore then
    local read,mode=pcall(api.getConfig,"showSentText",true)
    -- Respect an explicit change made by another handler during the send.
    if not read or (mode~="never" and mode~="always") then
      local restored,changed=pcall(api.setConfig,"showSentText","always")
      if not restored or changed~=true then return nil,"Cannot restore command echo" end
    end
  end
  if not ok then return nil,tostring(result) end
  if err~=nil or (result~=true and result~=nil) then return nil,tostring(err or "Character refresh command was not sent") end
  return true
end
local function deleteCurrentRow(source,api,allowPrompt)
  if api.isPrompt~=nil then
    local ok,prompt,err=pcall(api.isPrompt)
    if not ok or err~=nil or type(prompt)~="boolean" or (prompt and not allowPrompt) then return false end
  end
  -- Mudlet dispatches before wrapping or appending the next row. A moved
  -- cursor can point at identical text, especially another blank separator.
  if allowPrompt or api.getLineNumber~=nil or api.getLastLineNumber~=nil then
    local read,row,rowErr=pcall(api.getLineNumber)
    local measured,last,lastErr=pcall(api.getLastLineNumber)
    if not read or not measured or rowErr~=nil or lastErr~=nil or type(row)~="number"
      or row<0 or row%1~=0 or row~=last then return false end
  end
  if refreshCurrentLine(api)~=source then return false end
  local deleted,result,err=pcall(api.deleteLine)
  return deleted and err==nil and (result==true or result==nil)
end
function Adapter:hideChatLine(source,api)
  api=api or _G
  if type(source)~="string" or #source>8192 or type(api.deleteLine)~="function" then return false end
  local text=source:gsub("\27%[[%d;]*m",""):gsub("^%s+","")
  if text=="" or source:find("[\r\n%z]") or text:find("[%c]") or Adapter.characterPrompt(text)
    or text:find("%[%d+%]%s+%d+/%d+%s+hp,%s+%d+/%d+%s+ftg%s*>") then return false end
  return deleteCurrentRow(source,api,false)
end
function Adapter:hideRefreshLine(source,api)
  if api==nil then api=_G end
  if type(api)~="table" or type(api.deleteLine)~="function" or type(source)~="string" or #source>2048 then return false end
  -- Strip color only for the safety checks. Never trim or normalize the
  -- classified row for comparison, including empty and space-padded rows.
  local plain=source:gsub("\27%[[%d;]*m",""):gsub("^\7+",""):gsub("^[ \t]+","")
  if plain:find("[%z\1-\8\10-\31\127]") or Adapter.characterPrompt(plain)
    or plain:find(">%s*$") or plain:lower():find("^error:") then return false end
  return deleteCurrentRow(source,api,false)
end
function Adapter:hideRefreshPrompt(source,api,allowVitals)
  if api==nil then api=_G end
  if type(api)~="table" or type(api.deleteLine)~="function" or type(source)~="string" or #source>2048 then return false end
  -- A vitals prompt requires explicit ownership during an active read.
  -- Both forms must still be unchanged at the end of the main display.
  if not source:match("^ *> *$") and not (allowVitals==true
      and require("command_parser").isRefreshVitalsPrompt(source)) then return false end
  return deleteCurrentRow(source,api,true)
end
function Adapter:sendRoundtimeCheck(api)
  api=api or _G
  if type(api.send)~="function" then return nil,"Mudlet send API is unavailable" end
  -- Fixed command and quiet local echo; manual sends keep their normal echo.
  local called,result,err=pcall(api.send,"delay",false)
  if not called or result==false or (result==nil and err~=nil) then return nil,called and (err or "delay check was not sent") or tostring(result) end
  return true
end
function Adapter:hideRoundtimeCheckLine(source,api)
  api=api or _G
  if type(source)~="string" or #source>2048 or type(api.getCurrentLine)~="function" or type(api.deleteLine)~="function" then return false end
  local function plain(value) return type(value)=="string" and value:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("^\7+",""):gsub("\r",""):match("^%s*(.-)%s*$") or nil end
  local expected=plain(source)
  if not expected or not (expected=="You may act at any time!" or expected:match("^You have %d+ second%(s%) remaining!$") or expected:match("^You have %d+ seconds? remaining!$")) then return false end
  -- Other triggers or command echoes may have moved the current row. Never
  -- delete any row unless it is still the exact isolated response we parsed.
  local read,current=pcall(api.getCurrentLine)
  if not read or plain(current)~=expected then return false end
  local deleted,result=pcall(api.deleteLine)
  return deleted and result~=false
end
function Adapter:getGMCP() return gmcp or {} end
function Adapter:getPostureVariables()
  return {standing=rawget(_G,"standing"),sitting=rawget(_G,"sitting"),unconscious=rawget(_G,"unconscious")}
end
function Adapter:setPostureVariables(state)
  state=type(state)=="table" and state or {}; rawset(_G,"standing",state.standing); rawset(_G,"sitting",state.sitting); rawset(_G,"unconscious",state.unconscious); return true
end
function Adapter.characterPrompt(value)
  local line=tostring(value or ""):gsub("\27%[[%d;]*m",""):gsub("%s+$","")
  return line:match("^>")~=nil or line:match("^%[%d+%]%s+%d+/%d+%s+hp,%s+%d+/%d+%s+ftg%s*>")~=nil
end
function Adapter:inCharacterCreation()
  local line=tostring(getCurrentLine and getCurrentLine() or ""):gsub("\27%[[0-?]*[ -/]*[@-~]",""):match("^%s*(.-)%s*$")
  return require("command_parser").isCreationScreen(line)
end
function Adapter:isCharacterActive()
  local line=tostring(getCurrentLine and getCurrentLine() or ""):gsub("\27%[[0-?]*[ -/]*[@-~]",""):match("^%s*(.-)%s*$")
  if line=="Dragon's Gate Menu" or line:find("Dragon's Gate Character Creator",1,true) or line:match("^Your selection,.-%?%s*$") or line:match("^Do you wish to %(C, D, V, Q%) %?%s*$") or line:match("^How would you like to begin") then return false end
  if Adapter.characterPrompt(line) then return true end
  local status=gmcp and gmcp.Char and gmcp.Char.Status
  if type(status)=="table" and type(status.name)=="string" and status.name~="" then return true end
  local controller=DGHUD and DGHUD.controller
  return controller and controller.character_entry_started==true or false
end
function Adapter:hasConfirmedCharacterPrompt()
  local line=tostring(getCurrentLine and getCurrentLine() or ""):gsub("\27%[[0-?]*[ -/]*[@-~]",""):match("^%s*(.-)%s*$")
  return line:match("^%[%d+%]%s+%d+/%d+%s+hp,%s+%d+/%d+%s+ftg%s*>")~=nil
end
function Adapter:mudletVersion()
  if type(getMudletVersion)~="function" then return nil end
  local ok,major,minor,revision=pcall(getMudletVersion,"table"); if not ok then return nil end
  if type(major)=="table" then return major end
  if tonumber(major) and tonumber(minor) and tonumber(revision) then return {major,minor,revision} end
  return nil
end
function Adapter:refreshCharacterData()
  -- The freshly installed package owns the pending refresh.  Do not let the
  -- retiring updater consume or duplicate that startup sequence.
  if DGHUD and DGHUD._update_reinstall_pending==true then return true end
  local controller=DGHUD and DGHUD.controller
  if not controller then return nil,"HUD controller is unavailable" end
  if controller.character_entry_started then
    local collector=controller.collector
    -- A freshly installed controller starts its own character refresh. Joining
    -- that sequence avoids cancelling it and sending every startup command twice.
    if collector and (collector.active or collector.refreshed) then return true end
    if collector and type(collector.refresh)=="function" then return collector:refresh() end
    return nil,"HUD command collector is unavailable"
  end
  if type(controller.onCharacterEntry)=="function" then return controller:onCharacterEntry() end
  return nil,"HUD startup refresh is unavailable"
end
function Adapter:consumeUpdateReinstall()
  if not DGHUD or DGHUD._update_reinstall_pending~=true then return false end
  DGHUD._update_reinstall_pending=nil
  return true
end
function Adapter:activateInstalledHUD()
  -- Mudlet activates newly installed package scripts after this callback
  -- unwinds. A forced profile reset races that registration and can remove the
  -- package just installed. Native activation is the safe handoff.
  return true
end
function Adapter:reportUpdateCheckFailure(message) cecho("\n<yellow>[DGHUD Update]<reset> Version check failed: "..tostring(message).."; refreshing character data. A privacy-safe report is ready under Map Library > REPORT A PROBLEM.\n"); local controller=DGHUD and DGHUD.controller; if controller and controller.captureFailure then controller:captureFailure("updater",message,{operation="update_check",stage="check"}) end end
function Adapter.isSafeUpgradeConflict(message)
  local prefix="persistent data preflight failed; nothing was removed: "
  local reason="persistent destination differs; run the DGHUD safe-upgrade bridge"
  return type(message)=="string" and message:sub(1,#prefix)==prefix
    and message:sub(-#reason)==reason and not message:find("; rollback failed:",1,true)
end
function Adapter:reportUpdateFailure(message)
  if Adapter.isSafeUpgradeConflict(message) then
    -- Advice only: do not execute commands or weaken the data-preservation
    -- preflight. Fixed official URLs cannot inject code from error text/settings.
    local edition=(self.settings and self.settings.edition) or require("defaults").edition
    local repository=edition=="staff" and "dragons-gate-staff-hud" or "dragons-gate-player-hud"
    local command='lua installPackage("https://github.com/wizzydizzy-ctrl/'..repository..'/releases/latest/download/DGHUDMigration.mpackage")'
    cecho("\n<yellow>[DGHUD Update]<reset> Update stopped safely. Nothing was deleted.\n"
      .."Stop the autoroller, then type this and press Enter:\n<white>dghud safe update<reset>\n"
      ..'\nIf Mudlet says "unknown command", paste this instead:\n<white>'..command.."<reset>\n"
      .."If nothing starts, run <white>dghud safe update<reset> again.\n"
      .."Wait for the repair to finish, then check your Autoroller settings.\n")
  else
    cecho("\n<red>[DGHUD Update]<reset> Update failed: "..tostring(message)..". A privacy-safe report is ready under Map Library > REPORT A PROBLEM.\n")
  end
  -- Keep the original reason in diagnostics, not in the customer instructions.
  local controller=DGHUD and DGHUD.controller
  if controller and controller.captureFailure then controller:captureFailure("updater",message,{operation="update_install",stage="install"}) end
end
function Adapter:updateClock()
  if type(getEpoch)=="function" then return tonumber(getEpoch()) or os.time() end
  return os.time()
end
function Adapter:reportUpdateStage(stage,elapsed)
  cecho(string.format("\n<gold>[DGHUD Update]<reset> %s (%.1fs)\n",tostring(stage),tonumber(elapsed) or 0))
end
function Adapter:reportVersionStatus(installed,latest,current)
  if current then cecho(string.format("\n<green>[DGHUD]<reset> Version %s is already up to date.\n",tostring(installed)))
  else cecho(string.format("\n<gold>[DGHUD]<reset> Update available: %s (installed: %s). Run <white>dghud update<reset> when ready.\n",tostring(latest),tostring(installed))) end
end
function Adapter:openSettings() cecho("\n<gold>[DGHUD]<reset> Persistent data: "..Adapter.dataBase().."\n") end
local function readFile(path) local f=io.open(path,"rb"); if not f then return nil end; local data=f:read("*a"); f:close(); return data end
local function fileSize(path) local f=io.open(path,"rb"); if not f then return nil end; local ok,size=pcall(function() return f:seek("end") end); if not ok then local data=f:read("*a"); size=type(data)=="string" and #data or nil end; f:close(); return tonumber(size) end
local function writeFile(path,data)
  if type(data)~="string" then return nil,"file payload is unavailable" end
  local temporary=path..".writing"; os.remove(temporary)
  local file,openErr=io.open(temporary,"wb"); if not file then return nil,tostring(openErr) end
  local writeOK,wrote,writeErr=pcall(file.write,file,data); local closeOK,closed,closeErr=pcall(file.close,file)
  if not writeOK or not wrote or not closeOK or closed==nil then os.remove(temporary); return nil,tostring((not writeOK and wrote) or writeErr or (not closeOK and closed) or closeErr or "file write failed") end
  if readFile(temporary)~=data then os.remove(temporary); return nil,"written file verification failed" end
  os.remove(path)
  local renameOK,installed,renameErr=pcall(os.rename,temporary,path)
  if not renameOK or not installed then os.remove(temporary); return nil,tostring((not renameOK and installed) or renameErr or "could not finalize file") end
  return true
end
local function hasPackage(name) for _,value in ipairs(getPackages() or {}) do if value==name then return true end end return false end
function Adapter.versionAtLeast(actual,required)
  local function tuple(value) local a,b,c=tostring(value or ""):match("^(%d+)%.(%d+)%.(%d+)$"); if not a then return nil end; return tonumber(a),tonumber(b),tonumber(c) end
  local aa,ab,ac=tuple(actual); local ra,rb,rc=tuple(required); if not aa or not ra then return false end
  if aa~=ra then return aa>ra end; if ab~=rb then return ab>rb end; return ac>=rc
end
function Adapter:recoveryPackageCurrent()
  if not hasPackage("DGHUDRecovery") then return false end
  local runtime=rawget(_G,"DGHUDRecovery")
  local github=self.settings and self.settings.github or {}
  return type(runtime)=="table" and Adapter.versionAtLeast(runtime.version,Adapter.recovery_version) and runtime.owner==github.owner and runtime.repository==github.repository and type(runtime.alias)=="number" and runtime.alias>0 and type(runtime.run)=="function"
end
function Adapter:verifyFileAsync(path,digest,done)
  done=done or function() end
  local expected=type(digest)=="string" and digest:lower() or nil
  local finished=false
  local function finish(ok,message) if finished then return end; finished=true; done(ok,message) end
  local function fallback()
    local payload=readFile(path)
    if not payload then finish(nil,"package is missing"); return end
    local valid=Adapter.verifyArchive(payload,expected)
    if valid then finish(true) else finish(false,"package checksum mismatch") end
  end
  if type(expected)~="string" or #expected~=64 or type(rawget(_G,"spawn"))~="function" or type(rawget(_G,"getOS"))~="function" then fallback(); return true end
  local osOK,osName=pcall(getOS); if not osOK then fallback(); return true end
  local program,args=Adapter.nativeHashSpec(osName,path); if not program then fallback(); return true end
  local chunks={}; local process
  local function receive(value) if value~=nil then chunks[#chunks+1]=tostring(value) end end
  local unpackValues=table.unpack or unpack
  local spawned,result=pcall(function() return spawn(receive,program,unpackValues(args)) end)
  if not spawned or type(result)~="table" or type(result.isRunning)~="function" then fallback(); return true end
  process=result
  local attempts=0
  local function closeProcess() if process and type(process.close)=="function" then pcall(process.close) end end
  local function poll()
    if finished then closeProcess(); return end
    attempts=attempts+1
    local runningOK,running=pcall(process.isRunning)
    if runningOK and running and attempts<80 then tempTimer(0.025,poll); return end
    closeProcess()
    local actual=Adapter.parseNativeHash(table.concat(chunks))
    if actual then
      local valid=actual==expected
      if valid then finish(true) else finish(false,"package checksum mismatch") end
    else fallback() end
  end
  tempTimer(0,poll)
  return true
end
function Adapter:ensureRecoveryPackage()
  if self:recoveryPackageCurrent() or self.recovery_installing then return true end
  self.recovery_installing=true
  local retiredRuntime=rawget(_G,"DGHUDRecovery")
  local github=self.settings and self.settings.github or {}; local owner=github.owner or "wizzydizzy-ctrl"; local repository=github.repository or "dragons-gate-player-hud"
  local url="https://github.com/"..owner.."/"..repository.."/releases/latest/download/DGHUDRecovery.mpackage"; local path=getMudletHomeDir().."/DGHUDRecovery.mpackage"; local doneId,errorId,timeoutId; local timers={}; local finished=false
  local function disarmDownload() if doneId then killAnonymousEventHandler(doneId); doneId=nil end; if errorId then killAnonymousEventHandler(errorId); errorId=nil end; if timeoutId then killTimer(timeoutId); timeoutId=nil end end
  local function finish(message) if finished then return end; finished=true; disarmDownload(); for _,id in ipairs(timers) do killTimer(id) end; timers={}; self.recovery_installing=false; if message then cecho("\n<yellow>[DGHUD Recovery]<reset> "..message.." Manual updates remain available.\n") end end
  local function scheduleRecovery(delay,fn) timers[#timers+1]=tempTimer(delay,fn) end
  local function awaitCurrent(remaining)
    local runtime=rawget(_G,"DGHUDRecovery")
    if runtime~=retiredRuntime and self:recoveryPackageCurrent() then finish(); return end
    if remaining<=0 then finish("Companion install was accepted, but version "..Adapter.recovery_version.." did not activate."); return end
    scheduleRecovery(0.25,function() awaitCurrent(remaining-1) end)
  end
  local function installRecovery()
    local installed=installPackage(path); if installed==nil then finish("Companion install failed."); return end
    awaitCurrent(120)
  end
  local function replaceRecovery(remaining)
    if not hasPackage("DGHUDRecovery") then installRecovery(); return end
    if uninstallPackage("DGHUDRecovery") then installRecovery(); return end
    if remaining<=0 then finish("Could not replace the outdated recovery companion after waiting for Mudlet to finish saving."); return end
    scheduleRecovery(0.10,function() replaceRecovery(remaining-1) end)
  end
  doneId=registerAnonymousEventHandler("sysDownloadDone",function(_,downloaded) if downloaded~=path then return end; disarmDownload(); replaceRecovery(300) end)
  errorId=registerAnonymousEventHandler("sysDownloadError",function(_,_,failedUrl) if failedUrl==url then finish("Companion download failed.") end end)
  timeoutId=tempTimer(45,function() finish("Companion download timed out.") end)
  local queued=downloadFile(path,url); if queued==false then finish("Companion download could not start."); return nil,"recovery companion download could not start" end; return true
end
function Adapter:checkLatestAsync(updater,done)
  local lfs=require("character_storage").filesystem()
  local settings=updater.settings; local github=settings.github or {}; local policy=settings.update or {}
  if github.owner=="GITHUB_OWNER" or not tostring(github.owner):match("^[%w_.-]+$") or not tostring(github.repository):match("^[%w_.-]+$") then return nil,"configure the GitHub owner and repository first" end
  local base=Adapter.updateBase(getMudletHomeDir()); local staging=base.."/staging"; lfs.mkdir(base); lfs.mkdir(staging)
  local manifestPath=staging.."/startup-manifest.json"; local ids={}; local timeoutId; local finished=false
  local function cleanup() for _,id in ipairs(ids) do killAnonymousEventHandler(id) end; ids={}; if timeoutId then killTimer(timeoutId); timeoutId=nil end end
  local function finish(manifest,message,raw) if finished then return end; finished=true; cleanup(); done(manifest,message,raw) end
  ids[#ids+1]=registerAnonymousEventHandler("sysDownloadError",function(_,message,url) if url and url:find(github.repository,1,true) then finish(nil,message) end end)
  ids[#ids+1]=registerAnonymousEventHandler("sysDownloadDone",function(_,path)
    if not Adapter.sameDownloadPath(path,manifestPath) then return end
    local raw=readFile(manifestPath); if not raw or #raw>(policy.manifest_limit or 65536) then finish(nil,"manifest is missing or too large"); return end
    local ok,manifest=pcall(yajl.to_value,raw); if not ok then finish(nil,"manifest JSON is invalid"); return end
    local valid,why=updater:validateManifest(manifest); if not valid then finish(nil,why); return end
    finish(manifest,nil,raw)
  end)
  updateNonce=updateNonce+1; os.remove(manifestPath)
  local queued,queueErr=downloadFile(manifestPath,Adapter.manifestUrl(github,tostring(os.time()).."-"..tostring(updateNonce)))
  if queued==false then finish(nil,queueErr or "manifest download could not start"); return nil,queueErr or "manifest download could not start" end
  timeoutId=tempTimer(policy.timeout_seconds or 30,function() timeoutId=nil; finish(nil,"download timed out") end)
  return true
end
function Adapter:startUpdate(updater,done,validatedManifest,validatedManifestRaw)
  local lfs=require("character_storage").filesystem()
  local settings=updater.settings; local github=settings.github or {}; local policy=settings.update or {}
  if github.owner=="GITHUB_OWNER" or not tostring(github.owner):match("^[%w_.-]+$") or not tostring(github.repository):match("^[%w_.-]+$") then return nil,"configure the GitHub owner and repository first" end
  local base=Adapter.updateBase(getMudletHomeDir()); local staging=base.."/staging"; lfs.mkdir(base); lfs.mkdir(staging)
  local manifestPath=staging.."/manifest.json"; local packagePath=Adapter.updateArchivePath(getMudletHomeDir())
  local rollbackManifestPath=staging.."/rollback-manifest.json"; local rollbackPackagePath=staging.."/rollback.mpackage"
  local currentPath=base.."/current.mpackage"; local currentManifestPath=base.."/current-manifest.json"; local previousPath=base.."/previous.mpackage"; local rollbackInstallPath=base.."/DragonsGateHUD.mpackage"
  local ids={}; local timers={}; local timeoutId; local expectedPath; local expectedUrl; local targetManifest; local targetManifestRaw; local rollbackManifest; local previousDigest; local finished=false
  local function schedule(delay,fn) local id; id=tempTimer(delay,function() for i,value in ipairs(timers) do if value==id then table.remove(timers,i); break end end; fn() end); timers[#timers+1]=id; return id end
  local function disarmTimeout() if timeoutId then killTimer(timeoutId); timeoutId=nil end end
  local function cleanup() for _,id in ipairs(ids) do killAnonymousEventHandler(id) end; ids={}; for _,id in ipairs(timers) do killTimer(id) end; timers={}; disarmTimeout(); updater:release() end
  local function fail(message)
    if finished then return end; finished=true; cleanup()
    -- The updater callback prints the actionable conflict message once.
    if not (done and Adapter.isSafeUpgradeConflict(message)) then cecho("\n<red>[DGHUD Update]<reset> "..tostring(message).."\n") end
    if done then done(nil,message) end
  end
  local function armTimeout() disarmTimeout(); timeoutId=tempTimer(policy.timeout_seconds or 30,function() timeoutId=nil; if updater.lock then fail("download timed out") end end) end
  local function request(path,url)
    expectedPath=path; expectedUrl=url; updater.expected_path=path; armTimeout()
    local queued,queueErr=downloadFile(path,url)
    if queued==false then fail(queueErr or "download could not start"); return nil end
    return true
  end
  local function parseManifest(path,rollback)
    local raw=readFile(path); if not raw or #raw>(policy.manifest_limit or 65536) then return nil,nil,"manifest is missing or too large" end
    local ok,manifest=pcall(yajl.to_value,raw); if not ok then return nil,nil,"manifest JSON is invalid" end
    local valid,why
    if rollback then valid,why=updater:validateRollbackManifest(manifest)
    else valid,why=updater:validateManifest(manifest) end
    if not valid then return nil,nil,why end
    return manifest,raw
  end
  local function exactInstalled(manifest) return manifest and tostring(manifest.version)==tostring(settings.version) end
  local function runtimeHealthy(version,retiredRuntime)
    if not hasPackage("DragonsGateHUD") then return nil,"installed HUD package was not registered" end
    local hud=rawget(_G,"DGHUD")
    if type(hud)~="table" or type(hud.settings)~="table" or tostring(hud.settings.version)~=tostring(version) then return nil,"installed HUD version did not activate" end
    if retiredRuntime~=nil and hud==retiredRuntime then return nil,"installed HUD runtime did not restart" end
    if type(hud.healthCheck)~="function" then return nil,"installed HUD health check is unavailable" end
    local ok,healthy,why=pcall(hud.healthCheck)
    if not ok then return nil,"installed HUD health check failed" end
    if not healthy then return nil,why or "installed HUD is not healthy" end
    return true
  end
  local function markUpdateHandoff(destinationSchema,destinationContract)
    Adapter.markUpdateHandoff(rawget(_G,"DGHUD"),destinationSchema,destinationContract)
  end
  local function clearUpdateHandoff()
    local hud=rawget(_G,"DGHUD")
    if type(hud)~="table" then return end
    hud._update_reinstall_pending=nil
    hud._view_handoff=nil
    if type(hud.controller)=="table" then hud.controller.update_handoff=nil; hud.controller.update_preserve_view=nil end
  end
  local function awaitRuntime(version,attempts,done,retiredRuntime)
    local remaining=tonumber(attempts) or 12
    local function probe()
      local healthy,why=runtimeHealthy(version,retiredRuntime)
      if healthy then done(true); return end
      if remaining<=0 then done(nil,why); return end
      remaining=remaining-1
      schedule(0.25,probe)
    end
    -- Synchronous activation succeeds without paying a fixed quarter-second;
    -- deferred Mudlet activation still receives the full three-second window.
    probe()
  end
  local function removeWhenReady(name,attempts,message,done)
    local remaining=tonumber(attempts) or 1
    local function attempt()
      if not hasPackage(name) then done(true); return end
      local removed=uninstallPackage(name)
      if removed then done(true); return end
      if remaining<=0 then done(nil,message); return end
      remaining=remaining-1
      schedule(0.10,attempt)
    end
    attempt()
  end
  local beginReplacement
  local function stageRollback(payload,preverified)
    if preverified~=true and not Adapter.verifyArchive(payload,rollbackManifest.sha256) then return fail("rollback package checksum mismatch") end
    local written,writeErr=writeFile(previousPath,payload); if not written then return fail("could not stage rollback package: "..tostring(writeErr)) end
    previousDigest=tostring(rollbackManifest.sha256):lower(); beginReplacement()
  end
  local function bootstrapRollback()
    updater:stage("Preparing rollback")
    local cachedManifestRaw=readFile(currentManifestPath)
    if cachedManifestRaw then
      local ok,cachedManifest=pcall(yajl.to_value,cachedManifestRaw)
      if ok then
        local valid=updater:validateRollbackManifest(cachedManifest)
        local cachedSize=fileSize(currentPath)
        if valid and exactInstalled(cachedManifest) and cachedSize and cachedSize<=(policy.package_limit or 10485760) then
          self:verifyFileAsync(currentPath,cachedManifest.sha256,function(verified)
            if finished then return end
            if verified then
              local cached=readFile(currentPath); if not cached then return fail("cached rollback package disappeared") end
              rollbackManifest=cachedManifest; stageRollback(cached,true); return
            end
            updateNonce=updateNonce+1
            request(rollbackManifestPath,Adapter.versionManifestUrl(github,settings.version,tostring(os.time()).."-"..tostring(updateNonce)))
          end)
          return
        end
      end
    end
    updateNonce=updateNonce+1
    request(rollbackManifestPath,Adapter.versionManifestUrl(github,settings.version,tostring(os.time()).."-"..tostring(updateNonce)))
  end
  beginReplacement=function()
    updater:stage("Installing")
    disarmTimeout(); expectedPath=nil; expectedUrl=nil
    self.replacePackageAsync=function(_,data,name,replaceDone)
      if name~="DragonsGateHUD" then replaceDone(nil,"package identity mismatch",false); return end
      if not Adapter.isCanonicalArchivePath(packagePath) then replaceDone(nil,"package archive filename is not canonical",false); return end
      local prepareCalled,prepared,prepareWarning=pcall(Adapter.prepareDataDirectory,getMudletHomeDir())
      if not prepareCalled or not prepared or prepareWarning then replaceDone(nil,"persistent data preflight failed; nothing was removed: "..tostring((not prepareCalled and prepared) or prepareWarning or "filesystem is unavailable"),false); return end
      local retiredRuntime=rawget(_G,"DGHUD")
      markUpdateHandoff(targetManifest.view_schema,targetManifest.view_contract)
      local retryWindow=math.max(12,math.ceil((tonumber(policy.timeout_seconds) or 30)/0.10))
      removeWhenReady(name,retryWindow,"could not remove existing HUD package while Mudlet was saving",function(removed,removeErr)
        if not removed then clearUpdateHandoff(); replaceDone(nil,removeErr,false); return end
        -- Mudlet queues a full profile save on the next event-loop pass after
        -- an uninstall. Install in this same callback so that save contains the
        -- replacement rather than forcing installation to wait behind it.
        local installed=installPackage(packagePath)
        if installed==nil then replaceDone(nil,"could not install HUD package",true); return end
        awaitRuntime(targetManifest.version,12,function(ok,why) replaceDone(ok,why,true) end,retiredRuntime)
      end)
    end
    self.healthCheck=nil
    self.rollbackAsync=function(_,name,rollbackDone)
      if name~="DragonsGateHUD" or not fileSize(previousPath) then rollbackDone(nil,"no rollback package available"); return end
      self:verifyFileAsync(previousPath,previousDigest,function(verified)
        if not verified then rollbackDone(nil,"rollback package checksum mismatch"); return end
        local rollbackPayload=readFile(previousPath); if not rollbackPayload then rollbackDone(nil,"no rollback package available"); return end
        -- Mudlet derives the installed package identity from the archive filename.
        -- Installing previous.mpackage registers a package named "previous" and
        -- leaves DragonsGateHUD missing, so stage the verified bytes under the
        -- canonical package filename before restoring.
        if not Adapter.isCanonicalArchivePath(rollbackInstallPath) then rollbackDone(nil,"rollback archive filename is not canonical"); return end
        local staged,stageErr=writeFile(rollbackInstallPath,rollbackPayload); if not staged then rollbackDone(nil,"could not stage rollback install: "..tostring(stageErr)); return end
        local retiredRuntime=rawget(_G,"DGHUD")
        local prepareCalled,prepared,prepareWarning=pcall(Adapter.prepareDataDirectory,getMudletHomeDir())
        if not prepareCalled or not prepared or prepareWarning then rollbackDone(nil,"rollback data preflight failed; nothing was removed: "..tostring((not prepareCalled and prepared) or prepareWarning or "filesystem is unavailable")); return end
        -- A failed candidate may have partially mutated or deleted its widgets.
        -- Rollback always constructs a clean view instead of leasing that tree.
        clearUpdateHandoff()
        local retryWindow=math.max(12,math.ceil((tonumber(policy.timeout_seconds) or 30)/0.10))
        removeWhenReady(name,retryWindow,"could not remove failed HUD package while Mudlet was saving",function(removed,removeErr)
          if not removed then clearUpdateHandoff(); rollbackDone(nil,removeErr); return end
          -- A successful uninstall guarantees no profile save was active at that
          -- instant. Install in the same callback, before its deferred save runs.
          local restored=installPackage(rollbackInstallPath)
          if restored==nil then clearUpdateHandoff(); rollbackDone(nil,"could not restore rollback package"); return end
          local healthAttempts=math.max(12,math.ceil((tonumber(policy.timeout_seconds) or 30)/0.25))
          awaitRuntime(rollbackManifest and rollbackManifest.version or settings.version,healthAttempts,rollbackDone,retiredRuntime)
        end)
      end)
    end
    local completed=false
    local started,why=updater:installVerifiedAsync(readFile(packagePath),targetManifest.sha256,function(installed,message)
      completed=true
      if not installed then fail(message); return end
      local cachedPackage,cachePackageErr=writeFile(currentPath,readFile(packagePath)); local cachedManifest,cacheManifestErr=writeFile(currentManifestPath,targetManifestRaw)
      if not cachedPackage or not cachedManifest then cecho("\n<yellow>[DGHUD Update]<reset> Update succeeded, but the rollback cache could not be refreshed: "..tostring(cachePackageErr or cacheManifestErr).."\n") end
      if finished then return end; updater:stage("Completed"); local elapsed=updater.update_started_at and math.max(0,updater.adapter:updateClock()-updater.update_started_at) or 0; finished=true; cleanup(); cecho(string.format("\n<green>[DGHUD Update]<reset> Installed version %s (%.1fs)\n",tostring(targetManifest.version),elapsed)); if done then done(true) end; local activated,activateErr=self:activateInstalledHUD(); if not activated then cecho("\n<yellow>[DGHUD Update]<reset> Installed successfully; automatic HUD reload was unavailable: "..tostring(activateErr).."\n") end
    end,true)
    if not started and not completed then fail(why) end
  end
  ids[#ids+1]=registerAnonymousEventHandler("sysDownloadError",function(_,message,url) if expectedUrl and url==expectedUrl then fail(message) end end)
  ids[#ids+1]=registerAnonymousEventHandler("sysDownloadDone",function(_,path)
    if finished or not Adapter.sameDownloadPath(path,expectedPath) then return end
    local completedPath=expectedPath
    disarmTimeout(); expectedPath=nil; expectedUrl=nil
    if completedPath==manifestPath then
      local manifest,raw,why=parseManifest(manifestPath); if not manifest then return fail(why) end
      targetManifest=manifest; targetManifestRaw=raw; updater:stage("Downloading package"); request(packagePath,manifest.archive_url)
    elseif completedPath==packagePath then
      local size=fileSize(packagePath)
      if not size or size>(policy.package_limit or 10485760) then return fail("package is missing or too large") end
      self:verifyFileAsync(packagePath,targetManifest.sha256,function(verified)
        if finished then return end
        if not verified then return fail("package checksum mismatch") end
        bootstrapRollback()
      end)
    elseif completedPath==rollbackManifestPath then
      local manifest,_,why=parseManifest(rollbackManifestPath,true); if not manifest then return fail("rollback bootstrap failed: "..tostring(why)) end
      if not exactInstalled(manifest) then return fail("rollback bootstrap returned the wrong installed version") end
      rollbackManifest=manifest
      local cachedSize=fileSize(currentPath)
      if cachedSize and cachedSize<=(policy.package_limit or 10485760) then
        self:verifyFileAsync(currentPath,manifest.sha256,function(verified)
          if finished then return end
          if verified then local cached=readFile(currentPath); if cached then stageRollback(cached,true); return end end
          request(rollbackPackagePath,manifest.archive_url)
        end)
      else request(rollbackPackagePath,manifest.archive_url) end
    elseif path==rollbackPackagePath then
      local size=fileSize(path)
      if not size or size>(policy.package_limit or 10485760) then return fail("rollback package is missing or too large") end
      self:verifyFileAsync(path,rollbackManifest.sha256,function(verified)
        if finished then return end
        if not verified then return fail("rollback package checksum mismatch") end
        local payload=readFile(path); if not payload then return fail("rollback package disappeared") end
        stageRollback(payload,true)
      end)
    end
  end)
  if validatedManifest then
    local valid,why=updater:validateManifest(validatedManifest); if not valid then cleanup(); return nil,why end
    targetManifest=validatedManifest
    targetManifestRaw=validatedManifestRaw
    if type(targetManifestRaw)~="string" and yajl and type(yajl.to_string)=="function" then targetManifestRaw=yajl.to_string(validatedManifest) end
    if type(targetManifestRaw)~="string" then cleanup(); return nil,"validated manifest source is unavailable" end
    updater:stage("Downloading package"); request(packagePath,targetManifest.archive_url)
  else
    updater:stage("Checking")
    updateNonce=updateNonce+1
    local latest=Adapter.manifestUrl(github,tostring(os.time()).."-"..tostring(updateNonce))
    request(manifestPath,latest)
  end
  return true
end
return Adapter
