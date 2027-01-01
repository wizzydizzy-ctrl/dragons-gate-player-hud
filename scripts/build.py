#!/usr/bin/env python3
import argparse, hashlib, html, json, re, zipfile
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
DEVELOPER_PACKAGE='DragonsGateHUDDev'
MAX_RUNTIME_BYTES=3*1024*1024
MODULES=['defaults','keybindings','command_parser','command_collector','game_clock','chat_parser','chat_history','chat_storage','chat_controller','chat_sounds','color_styles','color_preferences','travel_highlights','output_colorizer','posture_tracker','needs_tracker','autoroller','navigation','mapper_model','map_adapter','map_transfer','map_catalog','map_collections','map_cleanup','map_diagnostics','failure_report','automapper','special_transition','map_walker','state','settings','sha256','release','events','layout','view','mudlet_adapter','main','updater']
def source_version():
    match=re.search(r'\bversion\s*=\s*["\']([^"\']+)["\']',(ROOT/'src/defaults.lua').read_text())
    if not match: raise ValueError('could not determine defaults.version')
    return match.group(1)
def migration_source_version():
    match=re.search(r'\bBridge\s*=\s*\{version\s*=\s*["\']([^"\']+)["\']',(ROOT/'src/migration_bridge.lua').read_text())
    if not match: raise ValueError('could not determine migration bridge version')
    return match.group(1)
MODULES.append('roundtime')
MODULES.extend(('roundtime_check','equipment_tracker'))
MODULES.extend(('autoroller_audio','autoroller_alerts'))
MODULES.extend(('roll_insights','roll_context','roll_history','roll_insights_view'))
MODULES.append('skill_display')
MODULES.append('skill_sort')
MODULES.append('skill_settings_view')
MODULES.extend(('quick_actions','rune_variables','rune_limits','rune_learning'))
MODULES.extend(('magic_pins','list_order','list_pins','pinned_magic_display','list_order_view'))
MODULES.append('chat_channels')
MODULES.extend(('chat_outgoing','visibility_tracker'))
MODULES.append('chat_size')
MODULES.append('wealth_display')
MODULES.extend(('world_map', 'world_drawing', 'world_canvas', 'world_large', 'world_picker'))
MODULES.extend(('world_import','world_mapper','world_walker','world_label_layout','world_places','travel','world_preview','world_window','world_embed'))
MODULES.extend(('tactical','prepared_spells','refresh_reports','refresh_policy','options_view','refresh_view','hud_load','quiet_refresh','roll_builds','roll_rules','assign_assistant','character_insights','stat_log','stat_import','stat_progress','combat_events','recovery_events','hunt','hunt_history','character_dashboard','training_assistant','practice_records','skill_outcomes','stance_insights','combat_details','insight_details_view','smart_alerts','healing_estimate','character_storage','character_insights_view','shop_parser','shopping','server_time','character_roster','training_returns','character_sheet','bank_observer','shop_stock','account_tools','account_reports','account_view','journal','journal_view','repairs','inventory_care_view','backpack'))
MODULES.extend(('trainer_advisor','map_review','map_panel','map_list'))
VIEW_CONTRACT_FILES=('view.lua','options_view.lua','list_order_view.lua','refresh_view.lua','map_panel.lua','map_list.lua','inventory_care_view.lua','account_view.lua','account_reports.lua','journal_view.lua','roll_insights_view.lua','character_insights_view.lua','insight_details_view.lua','navigation.lua','skill_settings_view.lua','chat_channels.lua','chat_sounds.lua','chat_size.lua')
def view_contract():
    digest=hashlib.sha256()
    for name in VIEW_CONTRACT_FILES:
        payload=(ROOT/'src'/name).read_bytes()
        digest.update(name.encode('utf-8')+b'\0')
        digest.update(len(payload).to_bytes(8,'big'))
        digest.update(payload)
    return digest.hexdigest()
def script_node(name,code,package_name='DragonsGateHUD'):
    return f'''<Script isActive="yes" isFolder="no"><name>{html.escape(name)}</name><packageName>{html.escape(package_name)}</packageName><script>{html.escape(code)}</script><eventHandlerList/></Script>'''
def recovery_script_node(code):
    return f'''<Script isActive="yes" isFolder="no"><name>DGHUD Recovery Runtime</name><packageName>DGHUDRecovery</packageName><script>{html.escape(code)}</script><eventHandlerList/></Script>'''
def package_module(code):
    # Preserve line numbers and literal text. Do not touch a module with
    # long brackets, a continued string or a whitespace escape.
    if re.search(r'\\\r?\n|\\z', code):
        return code
    # A bracket pair inside a quoted Lua pattern is ordinary text.
    tokens = r"""--\[=*\[|--[^\r\n]*|"(?:\\.|[^"\\\r\n])*"|'(?:\\.|[^'\\\r\n])*'|\[=*\["""
    if any(t[0].startswith(('[', '--[')) for t in re.finditer(tokens, code)):
        return code
    # Drop indentation only under the same single-line literal guard.
    # Keep every newline so runtime errors still refer to the same line.
    code = re.sub(r'(?m)^[ \t]*--[^\r\n]*$', '', code)
    return re.sub(r'(?m)^[ \t]+', '', code)

def runtime_source(developer_build=None, version=None):
    readiness='DGHUD = DGHUD or {}\nDGHUD.healthCheck = function() return nil, "HUD startup is still loading" end'
    module_loaders=[]
    for module in MODULES:
        code=package_module((ROOT/'src'/f'{module}.lua').read_text())
        if module=='defaults':
            marker='__DGHUD_VIEW_CONTRACT__'
            if code.count(marker)!=1: raise ValueError('defaults.view_contract marker is missing or ambiguous')
            code=code.replace(marker,view_contract())
            if developer_build is not None:
                code=(
                    'local defaults = (function()\n'+code+'\nend)()\n'
                    'defaults.world_map = false\n'
                    f'defaults.developer_build = {developer_build}\n'
                    f'defaults.package_name = {json.dumps(DEVELOPER_PACKAGE)}\n'
                    f'defaults.version = {json.dumps(version)}\n'
                    'return defaults'
                )
        module_loaders.append(f'package.preload["{module}"] = function(...)\n{code}\nend')
    return '\n'.join([readiness,*module_loaders,(ROOT/'src/entry.lua').read_text()])
def bootstrap_code(package_name='DragonsGateHUD', test_profile=None):
    guard=''
    if test_profile is not None:
        guard=f'''local testProfile = {json.dumps(test_profile)}
if type(getProfileName) ~= "function" or getProfileName() ~= testProfile then
  cecho("\\n<yellow>[DGHUD DEV]<reset> Open the " .. testProfile .. " profile to use this test build.\\n")
  return
end
for _, name in ipairs(getPackages()) do
  if name == "DragonsGateHUD" or name == "DGHUDRecovery" or name == "DGHUDMigration" then
    cecho("\\n<yellow>[DGHUD DEV]<reset> Use a test profile without the live HUD or its recovery packages.\\n")
    return
  end
end
'''
    return guard+('''DGHUD = DGHUD or {}
DGHUD.healthCheck = function() return nil, "HUD startup is still loading" end
local path=getMudletHomeDir().."/__DGHUD_PACKAGE__/DGHUDRuntime.lua"
local file,openErr=io.open(path,"rb")
if not file then error("DGHUD runtime resource is unavailable: "..tostring(openErr),0) end
local limit=__RUNTIME_LIMIT__
local payload=file:read(limit+1); file:close()
if type(payload)~="string" or #payload<1 or #payload>limit then error("DGHUD runtime resource has an invalid size",0) end
local loader=loadstring or load
local chunk,loadErr=loader(payload,"@"..path)
if not chunk then error("DGHUD runtime could not be loaded: "..tostring(loadErr),0) end
local ok,runErr=pcall(chunk)
if not ok then error("DGHUD runtime failed: "..tostring(runErr),0) end''').replace('__DGHUD_PACKAGE__',package_name).replace('__RUNTIME_LIMIT__',str(MAX_RUNTIME_BYTES))
def recovery_code(owner,repository,version):
    url=f'https://github.com/{owner}/{repository}/releases/latest/download/DragonsGateHUD.mpackage'
    return f'''local previous=rawget(_G,"DGHUDRecovery")
local runtime={{version={version!r},owner={owner!r},repository={repository!r}}}
local function recover()
if runtime.running then cecho("\\n<yellow>[DGHUD Recovery]<reset> Recovery is already running.\\n"); return end
runtime.running=true
local url={url!r}
local base=getMudletHomeDir().."/DGHUDUpdater"; local recovery=base.."/recovery"
pcall(function() lfs.mkdir(base); lfs.mkdir(recovery) end)
local path=recovery.."/DragonsGateHUD.mpackage"
local handlers={{}}; local timers={{}}; local timeout
local function stopWatchers() for _,id in ipairs(handlers) do killAnonymousEventHandler(id) end; handlers={{}}; if timeout then killTimer(timeout); timeout=nil end end
local function finish() stopWatchers(); for _,id in ipairs(timers) do killTimer(id) end; timers={{}}; runtime.running=false end
local function fail(message) finish(); cecho("\\n<red>[DGHUD Recovery]<reset> "..tostring(message).."\\n") end
local function hasHUDPackage() for _,name in ipairs(getPackages() or {{}}) do if name=="DragonsGateHUD" then return true end end; return false end
local function preserveData()
  local bridge=rawget(_G,"DGHUDMigration")
  if type(bridge)=="table" and type(bridge.migrate)=="function" then local ok,value,why=pcall(bridge.migrate,getMudletHomeDir()); if not ok or not value then return nil,tostring(ok and why or value) end; return true end
  local hud=rawget(_G,"DGHUD"); local adapter=type(hud)=="table" and type(hud.controller)=="table" and hud.controller.adapter or nil
  if type(adapter)=="table" and type(adapter.prepareDataDirectory)=="function" then local ok,value,warning=pcall(adapter.prepareDataDirectory,getMudletHomeDir()); if not ok or not value or warning then return nil,tostring((not ok and value) or warning or "persistent data preparation failed") end; return true end
  local legacy=getMudletHomeDir().."/DragonsGateHUD"; local resources={{["DragonsGateHUD.xml"]=true,["DGHUDRuntime.lua"]=true,["config.lua"]=true}}
  if not lfs or type(lfs.dir)~="function" or type(lfs.symlinkattributes)~="function" then return nil,"safe filesystem inspection is unavailable; install DGHUDMigration.mpackage before recovery" end
  local inspected,mode,message,code=pcall(lfs.symlinkattributes,legacy,"mode")
  if not inspected then return nil,"could not inspect legacy HUD data: "..tostring(mode) end
  if mode==nil then
    local lower=tostring(message or ""):lower()
    if tonumber(code)==2 or lower:find("no such file",1,true) or lower:find("cannot find the file",1,true) then return true end
    return nil,"could not prove the legacy HUD data directory is absent"
  end
  if mode~="directory" then return nil,"legacy HUD data path has an unsupported type; install DGHUDMigration.mpackage before recovery" end
  local opened,iterator,state=pcall(lfs.dir,legacy)
  if not opened or type(iterator)~="function" then return nil,"could not inspect legacy HUD data; install DGHUDMigration.mpackage before recovery" end
  for name in iterator,state do if name~="." and name~=".." and not resources[name] then return nil,"legacy personal HUD data is still inside the replaceable package; install DGHUDMigration.mpackage before recovery" end end
  return true
end
handlers[#handlers+1]=registerAnonymousEventHandler("sysDownloadError",function(_,message,failedUrl) if failedUrl==url then fail("Download failed: "..tostring(message)) end end)
handlers[#handlers+1]=registerAnonymousEventHandler("sysDownloadDone",function(_,downloaded)
  if downloaded~=path then return end; stopWatchers(); cecho("\\n<gold>[DGHUD Recovery]<reset> Replacing only the DragonsGateHUD package…\\n")
  local preserved,preserveErr=preserveData(); if not preserved then fail("Personal data preflight failed; nothing was removed: "..tostring(preserveErr)); return end
  local retired=rawget(_G,"DGHUD")
  local function clearHandoff() local hud=rawget(_G,"DGHUD"); if hud==retired and type(hud)=="table" then hud._update_reinstall_pending=nil; hud._view_handoff=nil; if type(hud.controller)=="table" then hud.controller.update_handoff=nil; hud.controller.update_preserve_view=nil end end end
  local function awaitHealthy(remaining)
    local hud=rawget(_G,"DGHUD"); local healthy=false
    if hasHUDPackage() and type(hud)=="table" and hud~=retired and type(hud.healthCheck)=="function" then local ok,value=pcall(hud.healthCheck); healthy=ok and value==true end
    if healthy then finish(); cecho("\\n<green>[DGHUD Recovery]<reset> Reinstalled and verified DragonsGateHUD. Your personal Mudlet content was preserved.\\n"); return end
    if remaining<=0 then clearHandoff(); fail("Reinstall was accepted, but the HUD did not start. Close and reopen this profile, then run dghud recover again."); return end
    timers[#timers+1]=tempTimer(0.25,function() awaitHealthy(remaining-1) end)
  end
  local function installClean() local installed=installPackage(path); if installed==nil then clearHandoff(); fail("Reinstall failed. Close and reopen this profile, then run dghud recover again."); return end; awaitHealthy(120) end
    local function removeThenInstall(remaining)
    if not hasHUDPackage() then installClean(); return end
    local hud=rawget(_G,"DGHUD"); if type(hud)=="table" then hud._update_reinstall_pending=true; hud._view_handoff=nil; if type(hud.controller)=="table" then local controller=hud.controller; controller.update_handoff=true; controller.update_preserve_view=nil end end
    local synced,syncErr=preserveData(); if not synced then clearHandoff(); fail("Final personal data sync failed; nothing was removed: "..tostring(syncErr)); return end
    if uninstallPackage("DragonsGateHUD") then installClean(); return end
    if remaining<=0 then clearHandoff(); fail("Could not remove the broken HUD package after waiting for Mudlet to finish saving."); return end
    timers[#timers+1]=tempTimer(0.10,function() removeThenInstall(remaining-1) end)
  end
  removeThenInstall(300)
end)
timeout=tempTimer(45,function() fail("Download timed out. Check your connection and run dghud recover again.") end)
cecho("\\n<gold>[DGHUD Recovery]<reset> Downloading a clean HUD package…\\n"); local queued,queueErr=downloadFile(path,url); if queued==false then fail("Download could not start: "..tostring(queueErr or "unknown error")) end
end
runtime.run=recover
local aliasOK,alias=pcall(tempAlias,"^dghud recover$",recover)
if not aliasOK or type(alias)~="number" or alias<1 then
  cecho("\\n<red>[DGHUD Recovery]<reset> Emergency command registration failed. Reinstall DGHUDRecovery.mpackage.\\n")
  return
end
runtime.alias=alias
DGHUDRecovery=runtime
if type(previous)=="table" and type(previous.alias)=="number" and previous.alias~=alias then pcall(killAlias,previous.alias) end'''
def build(output,owner,repository,version,developer_build=None):
    expected=source_version()
    if version != expected: raise ValueError(f'build version {version} does not match defaults.version {expected}')
    output.mkdir(parents=True,exist_ok=True)
    # Keep the large runtime out of Mudlet's saved profile XML. Package updates
    # otherwise force Mudlet to serialize more than half a megabyte of script
    # source during install. The small registered loader reads the runtime from
    # this package's own extracted, update-verified resource directory.
    package_name='DragonsGateHUD'
    title='Dragons Gate GMCP HUD'
    test_profile=None
    if developer_build is not None:
        if developer_build < 1: raise ValueError('developer build number must be positive')
        edition=re.search(r'\bedition\s*=\s*"(player|staff)"',(ROOT/'src/defaults.lua').read_text())
        if edition is None: raise ValueError('could not determine HUD edition for the developer profile')
        test_profile=f'DGHUD Dev {edition.group(1).title()}'
        title=f'Dragons Gate HUD Dev ({edition.group(1).title()})'
        package_name=DEVELOPER_PACKAGE
        version=f'{version}-dev.{developer_build}'
    runtime=runtime_source(developer_build,version)
    if developer_build is None:
        world=(ROOT/'data'/'WorldMap.json').read_bytes()
        if len(world)>10*1024*1024 or not isinstance(json.loads(world),dict) or runtime.count('__WORLD_MAP_SHA256__')!=1:
            raise ValueError('missing or invalid World Map data')
        runtime=runtime.replace('__WORLD_MAP_SHA256__', hashlib.sha256(world).hexdigest())
    if len(runtime.encode())>MAX_RUNTIME_BYTES:
        raise ValueError('runtime exceeds the bootstrap limit')
    node=script_node('DGHUD Bootstrap',bootstrap_code(package_name,test_profile),package_name)
    xml=f'''<?xml version="1.0" encoding="UTF-8"?><MudletPackage version="1.001"><PackageInfo><packageName>{package_name}</packageName><title>{title}</title><version>{html.escape(version)}</version><author>Dragons Gate HUD contributors</author></PackageInfo><ScriptPackage><ScriptGroup isActive="yes" isFolder="yes"><name>{package_name}</name><packageName>{package_name}</packageName>{node}</ScriptGroup></ScriptPackage></MudletPackage>'''
    package=output/f'{package_name}.mpackage'
    with zipfile.ZipFile(package,'w',zipfile.ZIP_DEFLATED) as z:
        info=zipfile.ZipInfo(f'{package_name}.xml',(2026,1,1,0,0,0)); info.compress_type=zipfile.ZIP_DEFLATED; z.writestr(info,xml)
        info=zipfile.ZipInfo('DGHUDRuntime.lua',(2026,1,1,0,0,0)); info.compress_type=zipfile.ZIP_DEFLATED; z.writestr(info,runtime)
        if developer_build is None:
            z.writestr(zipfile.ZipInfo('WorldMap.json',(2026,1,1,0,0,0)),world,compress_type=zipfile.ZIP_DEFLATED)
        info=zipfile.ZipInfo('config.lua',(2026,1,1,0,0,0)); info.compress_type=zipfile.ZIP_DEFLATED; z.writestr(info,f'mpackage = "{package_name}"\n')
    if developer_build is not None:
        return
    if package.stat().st_size>10485760:
        raise ValueError('package exceeds updater size limit')
    digest=hashlib.sha256(package.read_bytes()).hexdigest()
    defaults_text=(ROOT/'src/defaults.lua').read_text()
    view_schema_match=re.search(r'\bview_schema\s*=\s*(\d+)',defaults_text)
    if not view_schema_match: raise ValueError('could not determine defaults.view_schema')
    manifest={'package':'DragonsGateHUD','version':version,'minimum_mudlet':'5.0.0','view_schema':int(view_schema_match.group(1)),'view_contract':view_contract(),'archive_url':f'https://github.com/{owner}/{repository}/releases/download/v{version}/DragonsGateHUD.mpackage','archive_size':package.stat().st_size,'sha256':digest}
    (output/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
    recovery_version='1.7.0'
    recovery_xml=('''<?xml version="1.0" encoding="UTF-8"?><MudletPackage version="1.001"><PackageInfo><packageName>DGHUDRecovery</packageName><title>DGHUD Emergency Recovery</title><version>'''+recovery_version+'''</version><author>Dragons Gate HUD contributors</author></PackageInfo><ScriptPackage><ScriptGroup isActive="yes" isFolder="yes"><name>DGHUDRecovery</name><packageName>DGHUDRecovery</packageName>'''+recovery_script_node(recovery_code(owner,repository,recovery_version))+'''</ScriptGroup></ScriptPackage></MudletPackage>''')
    with zipfile.ZipFile(output/'DGHUDRecovery.mpackage','w',zipfile.ZIP_DEFLATED) as z:
        info=zipfile.ZipInfo('DGHUDRecovery.xml',(2026,1,1,0,0,0)); info.compress_type=zipfile.ZIP_DEFLATED; z.writestr(info,recovery_xml)
        info=zipfile.ZipInfo('config.lua',(2026,1,1,0,0,0)); info.compress_type=zipfile.ZIP_DEFLATED; z.writestr(info,'mpackage = "DGHUDRecovery"\n')
    migration_version=migration_source_version()
    migration_source=(ROOT/'src/migration_bridge.lua').read_text()
    migration_xml=('''<?xml version="1.0" encoding="UTF-8"?><MudletPackage version="1.001"><PackageInfo><packageName>DGHUDMigration</packageName><title>DGHUD Safe Upgrade Bridge</title><version>'''+migration_version+'''</version><author>Dragons Gate HUD contributors</author></PackageInfo><ScriptPackage><ScriptGroup isActive="yes" isFolder="yes"><name>DGHUDMigration</name><packageName>DGHUDMigration</packageName>'''+script_node('DGHUD Safe Upgrade Bridge',migration_source,'DGHUDMigration')+'''</ScriptGroup></ScriptPackage></MudletPackage>''')
    with zipfile.ZipFile(output/'DGHUDMigration.mpackage','w',zipfile.ZIP_DEFLATED) as z:
        info=zipfile.ZipInfo('DGHUDMigration.xml',(2026,1,1,0,0,0)); info.compress_type=zipfile.ZIP_DEFLATED; z.writestr(info,migration_xml)
        info=zipfile.ZipInfo('config.lua',(2026,1,1,0,0,0)); info.compress_type=zipfile.ZIP_DEFLATED; z.writestr(info,'mpackage = "DGHUDMigration"\n')
def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--output',type=Path)
    parser.add_argument('--owner',default='wizzydizzy-ctrl')
    parser.add_argument('--repository',default='dragons-gate-player-hud')
    parser.add_argument('--version',default=source_version())
    parser.add_argument('--dev-build',type=int,help='build a local developer package with this build number')
    args=parser.parse_args()
    output=args.output or ROOT/('dist-dev' if args.dev_build is not None else 'dist')
    build(output,args.owner,args.repository,args.version,args.dev_build)
if __name__=='__main__': main()
