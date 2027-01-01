local Adapter=require("mudlet_adapter")
local Settings=require("settings")
test("chat height snapshots validate finite bounds and preserve other preferences",function()
  local Size=require("chat_size")
  local config={tab_order={"STAFF","ALL","ROOM"},combined_tab_order={"STAFF","@LINK","ALL"},
    visible=false,capture_outgoing=false,all_sources={MENTAL=false,COMBAT=true},
    sounds={volume=27,tabs={STAFF={enabled=false,sound="staff"}}}}
  local legacy=assert(Adapter.chatSettingsSnapshot(config))
  eq(legacy.size_mode,nil); eq(legacy.height_pixels,nil)
  for _,wanted in ipairs({"compact","normal","large","reset",80,188,600,"250"}) do
    local candidate=assert(Size.change(config,wanted))
    local snapshot=assert(Adapter.chatSettingsSnapshot(candidate))
    eq(snapshot.size_mode,candidate.size_mode); eq(snapshot.height_pixels,candidate.height_pixels)
    eq(snapshot.visible,false); eq(snapshot.capture_outgoing,false); eq(snapshot.all_sources.MENTAL,false)
    eq(snapshot.all_sources.COMBAT,true); eq(snapshot.sounds.volume,27); eq(snapshot.sounds.tabs.STAFF.enabled,false)
    eq(snapshot.tab_order[1],"STAFF"); eq(snapshot.combined_tab_order[2],"@LINK")
    local restored=assert(Adapter.chatSettingsSnapshot(snapshot))
    eq(restored.size_mode,snapshot.size_mode); eq(restored.height_pixels,snapshot.height_pixels)
  end
  for _,bad in ipairs({false,true,{},math.huge,-math.huge,0/0,79,601,"large","200; error('unsafe')"}) do
    local result,err=Adapter.chatSettingsSnapshot({tab_order={"ALL"},size_mode="custom",height_pixels=bad})
    eq(result,nil); assert(type(err)=="string")
  end
  eq(Adapter.chatSettingsSnapshot({tab_order={"ALL"},size_mode="custom"}),nil)
  for _,bad in ipairs({false,true,{},"floating","normal; error('unsafe')"}) do
    eq(Adapter.chatSettingsSnapshot({tab_order={"ALL"},size_mode=bad,height_pixels=200}),nil)
  end
  eq(config.size_mode,nil); eq(config.height_pixels,nil)
end)

test("chat height saves privately per profile and survives reset and failed writes",function()
  local Size=require("chat_size")
  local previous={io=io,os=os,lfs=lfs,getMudletHomeDir=getMudletHomeDir,loadfile=loadfile}
  local files,failure,writes={},nil,0
  local home="/synthetic-chat-size-profile-a"
  local function destination() return home.."/DGHUDData/chat-settings.lua" end
  local ok,err=xpcall(function()
    io={open=function(name,mode)
      if mode=="rb" then return files[name] and {close=function() return true end} or nil,"missing" end
      eq(name,destination()..".tmp"); eq(mode,"wb")
      if failure=="open" then return nil,"open failed" end
      return {write=function(self,source)
        writes=writes+1; if failure=="write" then return nil,"write failed" end
        files[name]=source; return self
      end,close=function() if failure=="close" then return nil,"close failed" end; return true end}
    end}
    os={remove=function(name) files[name]=nil; return true end,rename=function(from,to)
      if failure=="backup" and from==destination() then return nil,"backup failed" end
      if failure=="replace" and from==destination()..".tmp" then return nil,"replace failed" end
      if files[from]==nil then return nil,"missing" end
      files[to]=files[from]; files[from]=nil; return true
    end}
    lfs={mkdir=function(base) eq(base,home.."/DGHUDData"); return true end}
    getMudletHomeDir=function() return home end
    loadfile=function(name) if not files[name] then return nil,"missing" end; return loadstring(files[name]) end
    local config={tab_order={"STAFF","ALL","ROOM"},visible=false,capture_outgoing=false,hide_from_main={WORLD=true,ROOM=false},
      all_sources={MENTAL=false,COMBAT=true},sounds={volume=27,tabs={STAFF={enabled=false,sound="staff"}}}}
    for _,wanted in ipairs({"compact","large",188,"normal",450,"reset",210}) do
      config=assert(Size.change(config,wanted)); assert(Adapter.new():saveChatSettings(config))
      local loaded=assert(Adapter.loadChatSettings())
      eq(loaded.size_mode,config.size_mode); eq(loaded.height_pixels,config.height_pixels)
      eq(loaded.visible,false); eq(loaded.capture_outgoing,false); eq(loaded.all_sources.MENTAL,false)
      eq(loaded.all_sources.COMBAT,true); eq(loaded.sounds.volume,27); eq(loaded.sounds.tabs.STAFF.enabled,false)
      eq(loaded.hide_from_main.WORLD,true);eq(loaded.hide_from_main.ROOM,false)
    end
    local first=files[destination()]
    home="/synthetic-chat-size-profile-b"
    assert(Adapter.new():saveChatSettings(assert(Size.change(config,"large"))))
    eq(assert(Adapter.loadChatSettings()).size_mode,"large")
    home="/synthetic-chat-size-profile-a"
    eq(files[destination()],first); eq(assert(Adapter.loadChatSettings()).height_pixels,210)
    local changed=assert(Size.change(config,315))
    for _,stage in ipairs({"open","write","close","backup","replace"}) do
      failure=stage; eq(Adapter.new():saveChatSettings(changed),nil); eq(files[destination()],first)
      eq(assert(Adapter.loadChatSettings()).height_pixels,210)
    end
    failure=nil; local before=writes
    changed.height_pixels="200; error('unsafe')"
    eq(Adapter.new():saveChatSettings(changed),nil); eq(writes,before); eq(files[destination()],first)
  end,debug.traceback)
  io=previous.io; os=previous.os; lfs=previous.lfs
  getMudletHomeDir=previous.getMudletHomeDir; loadfile=previous.loadfile
  if not ok then error(err) end
end)

test("chat snapshots retire the legacy LINK switch without changing independent preferences",function()
  for _,legacy in ipairs({false,true,"false",0,{}}) do
    local config={combine_links=legacy,capture_outgoing=false,visible=false,
      tab_order={"STAFF","MENTAL","DRAGON","ALL"},combined_tab_order={"LINK VIEW","STAFF","ALL"},
      all_sources={MENTAL=false,PSYCIAN=false,COMBAT=true},sounds={volume=27,tabs={STAFF={enabled=false,sound="staff"}}}}
    local saved=assert(Adapter.chatSettingsSnapshot(config))
    eq(saved.combine_links,true); eq(saved.capture_outgoing,false); eq(saved.visible,false)
    eq(saved.all_sources.MENTAL,false); eq(saved.all_sources.PSYCIAN,false); eq(saved.all_sources.COMBAT,true)
    eq(saved.sounds.volume,27); eq(saved.sounds.tabs.STAFF.enabled,false); eq(saved.sounds.tabs.STAFF.sound,"staff")
    eq(saved.tab_order[2],"MENTAL"); eq(saved.combined_tab_order[1],require("chat_channels").linkFilter)
    eq(config.combine_links,legacy); eq(config.combined_tab_order[1],"LINK VIEW")
    local cold=assert(Adapter.chatSettingsSnapshot(saved))
    eq(cold.combine_links,true); eq(cold.capture_outgoing,false); eq(cold.combined_tab_order[1],require("chat_channels").linkFilter)
  end
end)

test("quick command snapshots default ON and preserve independent explicit OFF values",function()
  local legacy=assert(Adapter.displaySettingsSnapshot({side_text_scale=1}))
  local quick={"shoprenew","shoprenewall","shoprenewmissing","trainall"}
  for _,key in ipairs(quick) do
    eq(legacy[key],true)
    local config={side_text_scale=1,[key]=false}; local snapshot=assert(Adapter.displaySettingsSnapshot(config))
    for _,other in ipairs(quick) do eq(snapshot[other],other~=key) end
    for _,invalid in ipairs({"false",0,1,{},function() end}) do
      config[key]=invalid; eq(Adapter.displaySettingsSnapshot(config),nil)
    end
  end
end)

test("combined display snapshot defaults legacy fields and validates exact enum types",function()
  local legacy=assert(Adapter.displaySettingsSnapshot({side_text_scale=1}))
  eq(legacy.combine_skills_runes,true); eq(legacy.skills_runes_tab,"skills")
  for _,enabled in ipairs({false,true}) do
    for _,tab in ipairs({"skills","spells","tactical","runes"}) do
      local config={side_text_scale=.9,combine_skills_runes=enabled,skills_runes_tab=tab,skill_filter=false,main_skills=false,auto_wrap=false,align_input=true}
      local snapshot=assert(Adapter.displaySettingsSnapshot(config))
      eq(snapshot.combine_skills_runes,enabled); eq(snapshot.skills_runes_tab,tab)
      eq(snapshot.skill_filter,false); eq(snapshot.main_skills,false); eq(snapshot.auto_wrap,false); eq(snapshot.align_input,true)
      snapshot.skills_runes_tab="changed"; eq(config.skills_runes_tab,tab)
    end
  end
  for _,invalid in ipairs({"false","true",0,1,{},function() end}) do eq(Adapter.displaySettingsSnapshot({side_text_scale=1,combine_skills_runes=invalid}),nil) end
  for _,invalid in ipairs({"SKILLS","RUNES","","runes; os.execute()",false,true,0,{},function() end}) do eq(Adapter.displaySettingsSnapshot({side_text_scale=1,skills_runes_tab=invalid}),nil) end
end)

test("combined settings serialize privately per profile and retain saved choices on every write failure",function()
  local previous={io=io,os=os,lfs=lfs,getMudletHomeDir=getMudletHomeDir,loadfile=loadfile}
  local files={}; local failure; local writes=0; local home="/combined-settings-profile-a"
  local function destination() return home.."/DGHUDData/display-settings.lua" end
  local ok,err=xpcall(function()
    io={open=function(name,mode)
      if mode=="rb" then return files[name] and {close=function() return true end} or nil,"missing" end
      eq(name,destination()..".tmp"); eq(mode,"wb")
      if failure=="open" then return nil,"open failed" end
      return {write=function(self,source)
        writes=writes+1; if failure=="write" then return nil,"write failed" end
        files[name]=source; return self
      end,close=function() if failure=="close" then return nil,"close failed" end; return true end}
    end}
    os={remove=function(name) files[name]=nil; return true end,rename=function(from,to)
      if failure=="backup" and from==destination() then return nil,"backup failed" end
      if failure=="replace" and from==destination()..".tmp" then return nil,"replace failed" end
      if files[from]==nil then return nil,"missing" end
      files[to]=files[from]; files[from]=nil; return true
    end}
    lfs={mkdir=function(base) eq(base,home.."/DGHUDData"); return true end}
    getMudletHomeDir=function() return home end
    loadfile=function(name) if not files[name] then return nil,"missing" end; return loadstring(files[name]) end
    local config={side_text_scale=.9,combine_skills_runes=false,skills_runes_tab="runes",auto_wrap=false,align_input=true,main_skills=false,skill_filter=false,shoprenew=false,shoprenewall=true,shoprenewmissing=false,trainall=false}
    eq(assert(Adapter.displaySettingsSnapshot(config)).auto_refresh_seconds,60)
    eq(assert(Adapter.displaySettingsSnapshot(config)).refresh_on_login,true)
    eq(Adapter.displaySettingsSnapshot({side_text_scale=1,refresh_on_login="yes"}),nil)
    for _,seconds in ipairs({15,30,60,120,240,0}) do
      config.refresh_on_login=seconds~=0
      config.smart_refresh=seconds==120
      config.refresh_profile=seconds==120 and "Adaptive" or "Normal"
      config.auto_refresh_seconds=seconds
      config.auto_refresh_sections={tac=false,["info runespells"]=false}
      assert(Adapter.new():saveDisplaySettings(config))
      local loaded=assert(Adapter.loadDisplaySettings())
      eq(loaded.refresh_on_login,seconds~=0)
      eq(loaded.smart_refresh,seconds==120)
      eq(loaded.refresh_profile,config.refresh_profile)
      eq(loaded.auto_refresh_seconds,seconds)
      for _,command in ipairs(Settings.refreshCommands) do
        eq(loaded.auto_refresh_sections[command],command~="tac" and command~="info runespells")
      end
    end
    eq(Adapter.displaySettingsSnapshot({side_text_scale=1,auto_refresh_seconds=9}),nil)
    eq(Adapter.displaySettingsSnapshot({side_text_scale=1,auto_refresh_sections={sell=true}}),nil)
    eq(Adapter.displaySettingsSnapshot({side_text_scale=1,auto_refresh_sections={skills="yes"}}),nil)
    for _,enabled in ipairs({false,true}) do
      for _,tab in ipairs({"skills","spells","tactical","runes"}) do
        config.movement_buttons=enabled; config.combine_skills_runes=enabled; config.skills_runes_tab=tab; assert(Adapter.new():saveDisplaySettings(config))
        local loaded=assert(Adapter.loadDisplaySettings()); eq(loaded.combine_skills_runes,enabled); eq(loaded.skills_runes_tab,tab); eq(loaded.movement_buttons,enabled)
        eq(loaded.auto_refresh_seconds,0);eq(loaded.auto_refresh_sections.tac,false)
        eq(loaded.auto_wrap,false); eq(loaded.align_input,true); eq(loaded.main_skills,false); eq(loaded.skill_filter,false)
        eq(loaded.shoprenew,false); eq(loaded.shoprenewall,true); eq(loaded.shoprenewmissing,false); eq(loaded.trainall,false)
        local resolved=Settings.resolve(require("defaults"),{schema=1,display=loaded,update={auto_apply=true}})
        eq(resolved.display.skills_runes_tab,tab); eq(resolved.display.combine_skills_runes,enabled); eq(resolved.update.auto_apply,true)
      end
    end
    config.combine_skills_runes=false; config.skills_runes_tab="runes"; assert(Adapter.new():saveDisplaySettings(config))
    local first=files[destination()]
    config.shoprenewmissing=true
    home="/combined-settings-profile-b"; config.combine_skills_runes=true; config.skills_runes_tab="skills"; assert(Adapter.new():saveDisplaySettings(config))
    eq(assert(Adapter.loadDisplaySettings()).skills_runes_tab,"skills")
    eq(assert(Adapter.loadDisplaySettings()).shoprenewmissing,true)
    home="/combined-settings-profile-a"; eq(files[destination()],first); eq(assert(Adapter.loadDisplaySettings()).skills_runes_tab,"runes")
    for _,stage in ipairs({"open","write","close","backup","replace"}) do
      failure=stage; local result=Adapter.new():saveDisplaySettings(config); eq(result,nil); eq(files[destination()],first)
      local loaded=assert(Adapter.loadDisplaySettings()); eq(loaded.combine_skills_runes,false); eq(loaded.skills_runes_tab,"runes")
      eq(loaded.shoprenew,false); eq(loaded.shoprenewall,true); eq(loaded.shoprenewmissing,false); eq(loaded.trainall,false)
    end
    failure=nil; local before=writes
    config.skills_runes_tab="runes; error('injection')"; eq(Adapter.new():saveDisplaySettings(config),nil); eq(writes,before); eq(files[destination()],first)
    config.skills_runes_tab="skills"; config.combine_skills_runes="false"; eq(Adapter.new():saveDisplaySettings(config),nil); eq(writes,before)
    files[destination()]="return {side_text_scale=.9,auto_wrap=false,align_input=true,main_skills=false,skill_filter=false,combine_skills_runes='invalid',skills_runes_tab='INVALID'}"
    local legacy=assert(Adapter.loadDisplaySettings())
    eq(legacy.shoprenew,true); eq(legacy.shoprenewall,true); eq(legacy.shoprenewmissing,true); eq(legacy.trainall,true)
    eq(legacy.combine_skills_runes,true); eq(legacy.skills_runes_tab,"skills"); eq(legacy.auto_wrap,false); eq(legacy.align_input,true); eq(legacy.main_skills,false); eq(legacy.skill_filter,false)
    files[destination()]="return {side_text_scale=1,auto_wrap=false,shoprenew=false,shoprenewall=false,trainall=false}"
    local prior=assert(Adapter.loadDisplaySettings())
    eq(prior.shoprenew,false); eq(prior.shoprenewall,false); eq(prior.shoprenewmissing,true); eq(prior.trainall,false)
    eq(assert(Adapter.loadDisplaySettings()).combine_skills_runes,true); eq(assert(Adapter.loadDisplaySettings()).skills_runes_tab,"skills")
  end,debug.traceback)
  io=previous.io; os=previous.os; lfs=previous.lfs; getMudletHomeDir=previous.getMudletHomeDir; loadfile=previous.loadfile
  if not ok then error(err,0) end
end)

test("map files use native Windows SHA-256 with a local, quoted path and strict result parsing",function()
  local oldConfig,oldPopen,oldEnv=package.config,io.popen,os.getenv
  local ok,err=pcall(function()
    package.config="\\"
    os.getenv=function(key) if key=="SystemRoot" then return [[C:\Windows]] end end
    local hash=string.rep("ab",32)
    local path="C:/Users/Player 1/Mudlet (Home)/WorldMap.json"
    local output="Header\r\n"..string.rep("AB ",32).."\r\nFinished\r\n"
    local count,command=0
    io.popen=function(line)
      count=count+1; command=line
      return {read=function() return output end,close=function() return true end}
    end
    eq(Adapter:verifyWorldData(path,"map",hash),true)
    eq(command,[[C:\Windows\System32\certutil.exe -hashfile "C:\Users\Player 1\Mudlet (Home)\WorldMap.json" SHA256 2>NUL]])
    output="Error opening file C:\\"..hash..".tmp"
    eq(Adapter:verifyWorldData(path,"map",hash),false)
    local expected=require("sha256").hex("map")
    eq(Adapter:verifyWorldData(path,"map",expected),true)
    for _,bad in ipairs({"C:/oops%TEMP%.json","C:/a!b","C:/a&b",'C:/a"b',"C:/a\nb","C:/a|b","relative","//share/test"}) do
      eq(Adapter:verifyWorldData(bad,"map",expected),true)
    end
    os.getenv=function() return "C:\\bad&root" end
    eq(Adapter:verifyWorldData(path,"map",expected),true)
    eq(count,3)
  end)
  package.config,io.popen,os.getenv=oldConfig,oldPopen,oldEnv
  if not ok then error(err,0) end
end)

test("fresh map verification rereads every byte without hashing twice and detects same-size damage",function()
  local config=package.config
  local oldIo,oldLfs,oldOs,oldSave,oldRooms=io,lfs,os,saveMap,getRooms
  local ok,err=pcall(function()
    package.config="/"
    local files,reads,hashes={},0,0
    local path="/test/map.dat"
    local payload=string.rep("m",80000)
    local digest=string.rep("ab",32)
    local adapter=setmetatable({mapCollectionPath=function(_,id) return "/test/"..id..".dat" end},Adapter)
    lfs={attributes=function(p,k)
      if p=="/usr/bin/sha256sum" then return "file" end
      if files[p] then return k=="size" and #files[p] or "file" end
    end}
    os={remove=function(p) files[p]=nil; return true end,rename=function(from,to) files[to]=files[from]; files[from]=nil; return true end}
    io={open=function(p)
      if not files[p] then return end
      return {read=function() reads=reads+1; return files[p] end,close=function() return true end}
    end,popen=function()
      hashes=hashes+1
      return {read=function() return digest.."  file\n" end,close=function() return true end}
    end}
    saveMap=function(p) files[p]=payload; return true end
    getRooms=function() return {[1]="Room"} end
    files[path]="earlier copy"
    local meta,why,finish,proof=adapter:saveMapCollection("map",true,true)
    assert(meta,why); eq(reads,1); eq(hashes,1)
    assert(adapter:verifyCollection("map",meta,proof)); eq(reads,2); eq(hashes,1)
    files[path]="z"..payload:sub(2)
    eq(adapter:verifyCollection("map",meta,proof),nil)
    files[path]=payload
    files["/test/other.dat"]=payload
    eq(adapter:verifyCollection("other",meta,proof),nil)
    meta.sha256=string.rep("cd",32)
    eq(adapter:verifyCollection("map",meta,proof),nil)
    eq(hashes,1)
    eq(adapter:verifyCollection("map",meta),nil); eq(hashes,2)
    assert(finish(false)); eq(files[path],"earlier copy")
  end)
  package.config=config
  io,lfs,os,saveMap,getRooms=oldIo,oldLfs,oldOs,oldSave,oldRooms
  if not ok then error(err,0) end
end)

test("an unavailable system verifier cannot trap a map switch in minutes of Lua or commit partial hashes",function()
  local oldIo,oldOs,oldLfs,oldSave,oldRooms=io,os,lfs,saveMap,getRooms
  local ok,err=pcall(function()
    local path="/test/map.dat"
    local staged=path..".tmp"
    local payload=string.rep("x",7500000)
    local files={[path]="original snapshot"}
    local adapter=setmetatable({mapCollectionPath=function() return path end},Adapter)
    local calls=0
    os={clock=function() calls=calls+1; return calls*2 end,remove=function(p) files[p]=nil; return true end}
    io={open=function(p)
      return {read=function() return files[p] end,close=function() return true end}
    end}
    lfs={attributes=function(p,k) if files[p] then return k=="size" and #files[p] or "file" end end}
    getRooms=function() return {[1]="Room"} end
    saveMap=function(p) files[p]=payload; return true end
    local valid,why=adapter:verifyWorldData("/test/WorldMap.json",payload,string.rep("a",64))
    eq(valid,nil); eq(why,Adapter.mapCheckTimeout)
    local meta,message=adapter:saveMapCollection("map",true,true)
    eq(meta,nil); eq(message,Adapter.mapCheckTimeout); eq(files[path],"original snapshot"); eq(files[staged],nil)
    eq(calls,4)
  end)
  io,os,lfs,saveMap,getRooms=oldIo,oldOs,oldLfs,oldSave,oldRooms
  if not ok then error(err,0) end
end)

test("refresh sends only the ten exact commands once each with local echo off",function()
  local adapter=Adapter.new(); local sent={}
  local api={send=function(...) sent[#sent+1]={...}; return true end}
  local commands={"skills","tac","status","inventory","delay","info","info religion","info runespells","info languages","time","info magick"}
  for i,command in ipairs(commands) do
    assert(adapter:sendRefreshCommand(command,api))
    eq(#sent,i); eq(#sent[i],2); eq(sent[i][1],command); eq(sent[i][2],false)
    eq(adapter:sendRefreshCommand(command:upper(),api),nil)
  end
  for _,bad in ipairs({"","skill","stat","time now","time ","info magic","info mag","info  religion"," delay","tac ",
      "skills;delay","info\n","status\r","info\0magick",42,false,{}}) do
    local result,err=adapter:sendRefreshCommand(bad,api)
    eq(result,nil); eq(type(err),"string")
  end
  eq(adapter:sendRefreshCommand(nil,api),nil); eq(#sent,#commands)
end)

test("refresh send failures never retry or fall back to a visible command",function()
  local adapter=Adapter.new(); local attempts=0
  eq(adapter:sendRefreshCommand("status",{}),nil)
  for _,failure in ipairs({function() return false end,function() return nil,"failed" end,function() error("failed") end}) do
    local result,err=adapter:sendRefreshCommand("status",{send=function() attempts=attempts+1; return failure() end})
    eq(result,nil); eq(type(err),"string")
  end
  eq(attempts,3)
end)

test("refresh hides one exact current row including blank and padded output",function()
  local adapter=Adapter.new(); local count=0
  for i,source in ipairs({"","  ","  Row  12  ","See <example> for details.","\27[32mExample\27[0m","\7You have 8 second(s) remaining!"}) do
    local api={getCurrentLine=function() return source end,isPrompt=function() return false end,
      getLineNumber=function() return 8 end,getLastLineNumber=function() return 8 end,
      deleteLine=function(...) count=count+1; eq(select("#",...),0); return true end}
    eq(adapter:hideRefreshLine(source,api),true); eq(count,i)
  end
end)

test("automatic delay accepts a leading bell only on the matching reply",function()
  local adapter=Adapter.new()
  local current="\7You have 8 second(s) remaining!"
  local n=0
  local api={getCurrentLine=function() return current end,deleteLine=function() n=n+1 end}
  eq(adapter:hideRoundtimeCheckLine(current,api),true)
  eq(adapter:hideRoundtimeCheckLine("\7You have 9 second(s) remaining!",api),false)
  eq(adapter:hideRoundtimeCheckLine("\7>"..current,api),false)
  eq(n,1)
end)

test("refresh leaves changed rows, prompts, malformed lines and Mudlet diagnostics visible",function()
  local adapter=Adapter.new(); local current; local count=0
  local api={getCurrentLine=function() return current end,deleteLine=function() count=count+1 end}
  for _,row in ipairs({">","  >example","\27[32m> \27[0mExample","[7] 8/9 hp, 3/4 ftg >",
      "  [7] 8/9 hp, 3/4 ftg >Example","Custom > ","ERROR: invalid line number","ERROR: mini console does not exist",
      "row\nrow","row\r","row\0text",string.rep("x",2049),false,7,{}}) do
    current=row; eq(adapter:hideRefreshLine(row,api),false)
  end
  current=nil; eq(adapter:hideRefreshLine(nil,api),false)
  current="Row"
  for _,source in ipairs({"","row"," Row","Row ","\27[32mRow\27[0m","Row\n","Other"}) do
    eq(adapter:hideRefreshLine(source,api),false)
  end
  current=" "; eq(adapter:hideRefreshLine("",api),false); eq(count,0)
end)

test("refresh skips ambiguous cursor and prompt reads and never retries a failed deletion",function()
  local adapter=Adapter.new(); local count=0
  local function fail() error("unavailable") end
  local function row() return "" end
  local function remove() count=count+1 end
  for _,api in ipairs({{}, {deleteLine=remove}, {getCurrentLine=row}, {getCurrentLine=fail,deleteLine=remove},
      {getCurrentLine=function() return "","unavailable" end,deleteLine=remove},
      {getCurrentLine=row,deleteLine=remove,isPrompt=function() return true end},
      {getCurrentLine=row,deleteLine=remove,isPrompt=function() return nil end},
      {getCurrentLine=row,deleteLine=remove,isPrompt=function() return false,"unknown" end},
      {getCurrentLine=row,deleteLine=remove,isPrompt=fail},
      {getCurrentLine=row,deleteLine=remove,getLineNumber=function() return 2 end,getLastLineNumber=function() return 3 end},
      {getCurrentLine=row,deleteLine=remove,getLineNumber=fail,getLastLineNumber=function() return 3 end}}) do
    eq(adapter:hideRefreshLine("",api),false)
  end
  eq(count,0)
  for i,failure in ipairs({fail,function() return false end,function() return nil,"unavailable" end}) do
    local api={getCurrentLine=row,deleteLine=function() remove(); return failure() end}
    eq(adapter:hideRefreshLine("",api),false); eq(count,i)
  end
end)

test("owned refresh prompts accept only a bare greater-than sign with optional spaces",function()
  local adapter=Adapter.new(); local current,flag,count=nil,true,0
  local api={getCurrentLine=function() return current end,isPrompt=function() return flag end,
    getLineNumber=function() return 8 end,getLastLineNumber=function() return 8 end,
    deleteLine=function(...) count=count+1; eq(select("#",...),0); return true end}
  for i,row in ipairs({">","> ","  >  "}) do
    current=row; flag=i~=2
    eq(adapter:hideRefreshLine(row,api),false)
    eq(adapter:hideRefreshPrompt(row,api),true); eq(count,i)
  end
  for _,row in ipairs({""," ","  >>",">look","> look"," >  look ","[7] 8/9 hp, 3/4 ftg >",
      "Custom >","\27[32m>\27[0m","\t>",">\t",">\n",">\r",">\0",string.rep(" ",2048)..">",false,7,{}}) do
    current=row; eq(adapter:hideRefreshPrompt(row,api),false)
  end
  eq(adapter:hideRefreshPrompt(nil,api),false)
  for _,row in ipairs({">look","> "," >",">>","ERROR: invalid line number"}) do
    current=row; eq(adapter:hideRefreshPrompt(">",api),false)
  end
  eq(count,3)
end)

test("refresh prompt requires a verified tail row and never retries a failed deletion",function()
  local adapter=Adapter.new(); local count=0
  local function fail() error("unavailable") end
  local function remove() count=count+1 end
  local function row() return ">" end
  local function last() return 8 end
  for _,api in ipairs({{}, {getLineNumber=last}, {getLastLineNumber=last},
      {getLineNumber=function() return 7 end,getLastLineNumber=last},
      {getLineNumber=last,getLastLineNumber=fail},
      {getLineNumber=function() return 8,"error" end,getLastLineNumber=last},
      {getLineNumber=last,getLastLineNumber=last,getCurrentLine=fail},
      {getLineNumber=last,getLastLineNumber=last,isPrompt=fail}}) do
    api.getCurrentLine=api.getCurrentLine or row; api.deleteLine=remove
    eq(adapter:hideRefreshPrompt(">",api),false)
  end
  eq(count,0)
  local api={getLineNumber=last,getLastLineNumber=last,getCurrentLine=row}
  eq(adapter:hideRefreshPrompt(">",api),false)
  for i,failure in ipairs({fail,function() return false end,function() return nil,"unavailable" end}) do
    api.deleteLine=function() remove(); return failure() end
    eq(adapter:hideRefreshPrompt(">",api),false); eq(count,i)
  end
end)

test("refresh result immediately prints one colored line and resets the color",function()
  local adapter=Adapter.new(); local saved,output=cecho,{}
  cecho=function(text) output[#output+1]=text end
  local ok,err=pcall(function()
    assert(adapter:reportRefreshResult(true,"ignored"))
    eq(output[1],"\n<green>[DGHUD] Refresh completed.<reset>\n")
    assert(adapter:reportRefreshResult(false,"Refresh timed out."))
    eq(output[2],"\n<red>[DGHUD] Refresh timed out.<reset>\n")
    assert(adapter:reportRefreshResult(false,"No TAC ranks while hidden.",true))
    eq(output[3],"\n<gold>[DGHUD] No TAC ranks while hidden.<reset>\n")
    eq(#output,3)
  end)
  cecho=saved
  if not ok then error(err,0) end
end)

test("late refresh trigger forwards raw rows after observers without consuming other triggers",function()
  local savedTrigger,savedLine,savedMatches,savedRead=tempRegexTrigger,line,matches,getCurrentLine
  local ok,err=xpcall(function()
    local adapter=Adapter.new(); local callbacks,observed,received={},{},{}
    tempRegexTrigger=function(pattern,callback)
      eq(pattern,"^.*$"); callbacks[#callbacks+1]=callback; return #callbacks
    end
    local current,deleted=nil,0
    getCurrentLine=function() return current end
    local api={getCurrentLine=getCurrentLine,deleteLine=function() deleted=deleted+1; current="ERROR: invalid line number" end}
    eq(adapter:addLineTrigger(function(raw)
      observed[#observed+1]=raw
      if raw=="You have 2 seconds remaining!" then assert(adapter:hideRoundtimeCheckLine(raw,api)) end
    end),1)
    eq(adapter:addRefreshTrigger(function(raw)
      received[#received+1]=raw
      if raw~="unowned" then adapter:hideRefreshLine(raw,api) end
    end),2)
    eq(#callbacks,2)
    for i,raw in ipairs({"  Example  ","","unowned","You have 2 seconds remaining!"}) do
      line,current,matches=raw,raw,{raw}
      callbacks[1](); eq(observed[i],raw); eq(#received,i-1)
      callbacks[2](); eq(received[i],raw)
    end
    eq(deleted,3) -- two refresh rows and one automatic delay response
    line,current,matches="edited","edited",{"original"}
    callbacks[2](); eq(received[5],"original"); eq(deleted,3)
    matches=nil; line="unowned"; callbacks[2](); eq(received[6],"unowned")
    line=nil; current=""; callbacks[2](); eq(received[7],""); eq(deleted,4)
    callbacks[2]() -- a deleted row is not a new separator
    getCurrentLine=function() error("read failed") end; callbacks[2]()
    getCurrentLine=nil; callbacks[2](); eq(#received,7); eq(deleted,4)
    line,current,matches="edited","> ",{"> "}
    callbacks[2](); eq(received[8],"> "); eq(deleted,4)
  end,debug.traceback)
  tempRegexTrigger,line,matches,getCurrentLine=savedTrigger,savedLine,savedMatches,savedRead
  if not ok then error(err,0) end
end)

test("only exact unchanged full health prompt rows can be removed with refresh ownership",function()
  local adapter=Adapter.new()
  local row="[9006] 299/299 hp, 100/100 ftg >"
  local current,last,count=row,8,0
  local api={getCurrentLine=function() return current end,isPrompt=function() return true end,
    getLineNumber=function() return 8 end,getLastLineNumber=function() return last end,
    deleteLine=function() count=count+1;return true end}
  eq(adapter:hideRefreshPrompt(row,api),false)
  eq(adapter:hideRefreshPrompt(row,api,true),true)
  last=9;eq(adapter:hideRefreshPrompt(row,api,true),false)
  last=8;current=row.."look";eq(adapter:hideRefreshPrompt(row,api,true),false)
  for _,bad in ipairs({row.."look",row.."\n","Wizzy*","[GM] "..row,"[1] x/3 hp, 3/4 ftg >",row.." >",row.."\0"}) do
    current=bad;eq(adapter:hideRefreshPrompt(bad,api,true),false)
  end
  eq(count,1)
end)

test("module-only LuaFileSystem and unavailable profile folders fail safely before opening a settings file",function()
  local global,loaded,home=lfs,package.loaded.lfs,getMudletHomeDir
  local module={mkdir=function() error("access denied") end}
  lfs=nil;package.loaded.lfs=module;getMudletHomeDir=function() return "/profile" end
  local ok,why=pcall(function()
    eq(require("character_storage").filesystem(),module)
    local a=require("mudlet_adapter")
    for _,name in ipairs({"Mapper","Chat","Display","Update","Keybinding"}) do
      local saved,message=a["save"..name.."Settings"](a,{})
      eq(saved,nil);assert(message)
    end
  end)
  lfs=global;package.loaded.lfs=loaded;getMudletHomeDir=home
  assert(ok,why)
end)

test("quiet inventory can only inspect the unnumbered backpack with echo off",function()
  local a=Adapter.new()
  local count=0
  local api={send=function(command,echo) count=count+1;eq(command,"look in backpack");eq(echo,false);return true end}
  eq(a:sendRefreshCommand("look in backpack",api),true)
  for _,command in ipairs({"look in 2 backpack","look in pouch","open backpack"}) do
    eq(a:sendRefreshCommand(command,api),nil)
  end
  eq(count,1)
end)
test("quiet refresh temporarily honors silent sends in Always mode and restores it on failure",function()
  local a=Adapter.new()
  for _,failure in ipairs({"none","throw","refuse"}) do
    local mode,sends,changes="always",0,{}
    local api={
      getConfig=function(k,extended) eq(k,"showSentText");eq(extended,true);return mode end,
      setConfig=function(k,v) eq(k,"showSentText");changes[#changes+1]=v;mode=v;return true end,
      send=function(cmd,echo)
        sends=sends+1;eq(cmd,"info religion");eq(echo,false);eq(mode,"script")
        if failure=="throw" then error("disconnected") end
        return failure~="refuse"
      end,
    }
    eq(a:sendRefreshCommand("info religion",api)==true,failure=="none")
    eq(sends,1);eq(mode,"always");eq(table.concat(changes,","),"script,always")
  end
end)

test("refresh leaves normal, legacy and inaccessible echo preferences alone",function()
  local a=Adapter.new()
  for _,setting in ipairs({"never","script",true,false,"throws"}) do
    local changed,sent=false,0
    local ok=a:sendRefreshCommand("info",{
      getConfig=function() if setting=="throws" then error("legacy") end;return setting end,
      setConfig=function() changed=true end,
      send=function(cmd,echo) eq(cmd,"info");eq(echo,false);sent=sent+1 end})
    eq(ok,true);eq(changed,false);eq(sent,1)
  end
  local mode="always"
  assert(a:sendRefreshCommand("tac",{
    getConfig=function() return mode end,
    setConfig=function(k,v) mode=v;return true end,
    send=function() mode="never";return true end}))
  eq(mode,"never")
end)

test("chat filtering only deletes an exact current non-prompt row",function()
  local adapter=Adapter.new()
  local text="** Aerin has left the world."
  local row,tail,prompt,current,deleted=1,1,false,text,0
  local api={getLineNumber=function() return row end,getLastLineNumber=function() return tail end,
    getCurrentLine=function() return current end, isPrompt=function() return prompt end,
    deleteLine=function() deleted=deleted+1;return true end}
  eq(adapter:hideChatLine(text,api),true)
  tail=2;eq(adapter:hideChatLine(text,api),false)
  tail=1;prompt=true;eq(adapter:hideChatLine(text,api),false)
  prompt=false;current="A different row.";eq(adapter:hideChatLine(text,api),false)
  for _,s in ipairs({">"..text,"[734] 50/80 hp, 35/60 ftg >"..text,text.."\nOther row",text.."\r",text.."\0",text.." [734] 50/80 hp, 35/60 ftg >"}) do
    current=s;eq(adapter:hideChatLine(s,api),false)
  end
  current=text;api.getCurrentLine=function() error("console missing") end
  eq(adapter:hideChatLine(text,api),false);eq(deleted,1)
end)

test("main window filters accept only explicit boolean choices for known tabs",function()
  local input={tab_order={"ALL"},hide_from_main={WORLD=true,COMBAT=false,UNKNOWN=true}}
  local result=assert(Adapter.chatSettingsSnapshot(input))
  eq(result.hide_from_main.WORLD,true);eq(result.hide_from_main.COMBAT,false)
  eq(result.hide_from_main.ROOM,false);eq(result.hide_from_main.UNKNOWN,nil)
  input.hide_from_main.WORLD="false";eq(Adapter.chatSettingsSnapshot(input),nil)
  input.hide_from_main=1;eq(Adapter.chatSettingsSnapshot(input),nil)
end)
