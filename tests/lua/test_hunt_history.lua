local History=require("hunt_history")
local Hunt=require("hunt")
local Storage=require("character_storage")

-- All paths, contents and failures live in this fixture, never a user profile.
local function fixture(windows)
  local root=windows and "C:/profiles" or "/profiles"
  local home=root.."/Player"
  local base=home.."/DGHUDData"
  local fs={home=home,files={},modes={[root]="directory",[home]="directory"},writes=0,
    path=base.."/hunt-616c706861.tsv",separator=windows and "\\" or "/"}
  function fs.getHome()
    if windows then return (fs.home:gsub("/","\\")).."\\" end
    return fs.home
  end
  function fs.symlinkattributes(path,key)
    if fs.fault=="inspect" then error(home) end
    local kind=fs.modes[path] or (fs.files[path] and "file")
    if not kind then return nil,"missing",2 end
    if key=="mode" then return kind end
    if key=="nlink" then return fs.link==path and 2 or 1 end
    if key=="size" then return #fs.files[path] end
  end
  function fs.mkdir(path)
    assert(path==base)
    fs.modes[path]="directory"
    return true
  end
  function fs.open(path,mode)
    if mode=="wb" then
      assert(path:sub(-4)==".tmp" and not fs.files[path])
      fs.writes=fs.writes+1
      fs.files[path]=""
    else assert(mode=="rb" and fs.files[path]) end
    return {
      read=function(_,n) return fs.files[path]:sub(1,n) end,
      write=function(_,bytes)
        if fs.fault=="write" then error(home) end
        fs.files[path]=fs.fault=="short" and bytes:sub(1,5) or bytes
        if fs.fault=="change" then fs.files[fs.path]="another writer" end
        return true
      end,
      flush=function() return fs.fault~="flush" end,
      close=function() return true end,
    }
  end
  function fs.rename(a,b)
    if fs.files[b] or not fs.files[a] or (fs.fault=="install" and a:sub(-4)==".tmp") then return nil end
    fs.files[b],fs.files[a]=fs.files[a],nil
    return true
  end
  function fs.remove(path)
    fs.files[path]=nil
    return true
  end
  return History.new({fs=fs,home=home}),fs
end

local function empty(h)
  eq(#h.entries,0);eq(h.bestKills,0);eq(h.bestRate,0);eq(h.bestSilverRate,0)
end

test("hunt history is lazy, character-specific and saves only an explicit numeric summary and room",function()
  local history,fs=fixture()
  empty(assert(history:load("alpha")));empty(assert(history:clear("alpha")))
  eq(fs.writes,0);eq(next(fs.files),nil)
  local hunt=Hunt.new()
  hunt:control("on");hunt:location(86,"  King's   Road  ");hunt:location(92,"Other Place")
  hunt:line("you pick up 2 gold coins.",1);hunt:line("you pick up 8 silver coins.",2)
  hunt:transaction("buy",3,12);hunt:transaction("renew",0,7);hunt:transaction("sell",1,1)
  hunt:line(nil,3,nil,nil,"someone")
  hunt.seconds=1800
  local s=hunt:snapshot()
  s.message="private text";s.targets["private name"]=7;s.net=999
  local h=assert(history:finish("alpha",s,12345))
  eq(h.bestKills,1);eq(h.bestRate,2);eq(h.bestSilverRate,416)
  local e=h.entries[1]
  eq(e.finished,12345);eq(e.seconds,1800);eq(e.kills,1)
  eq(e.silver,208);eq(e.spent,319);eq(e.sold,101);eq(e.net,-10)
  eq(e.startRoom,86);eq(e.startName,"King's Road");eq(e.message,nil);eq(e.targets,nil)
  eq(s.silver,8);eq(s.net,999);eq(s.running,true)
  local bytes=assert(fs.files[fs.path])
  eq(bytes:find("private",1,true),nil);eq(bytes:find("someone",1,true),nil)
  eq(bytes:find("Other Place",1,true),nil)
  e.kills=55
  local fresh=History.new({fs=fs})
  eq(assert(fresh:load("alpha")).entries[1].kills,1)
  empty(assert(fresh:load("beta")))
  assert(fresh:finish("beta",{seconds=7,kills=3,silver=45},12346))
  empty(assert(fresh:clear("alpha")));empty(assert(history:load("alpha")))
  eq(fs.files[fs.path]:find("King's Road",1,true),nil)
  local other=assert(history:load("beta"))
  eq(other.bestKills,3);eq(other.bestRate,3*3600/7);eq(other.bestSilverRate,45*3600/7)
end)

test("ten newest hunts retain independent all-time records across reloads and ties",function()
  local history,fs=fixture(true)
  local h=assert(history:finish("alpha",{seconds=0,kills=55,gold=99},1))
  eq(h.bestKills,55);eq(h.bestRate,0);eq(h.bestSilverRate,0)
  assert(history:finish("alpha",{seconds=60,kills=4,sold=9999},2))
  assert(history:finish("alpha",{seconds=1800,kills=2,gold=4,silver=1,spent=400},3))
  for i=4,13 do assert(history:finish("alpha",{seconds=3600,kills=i,silver=i},i)) end
  local loaded=assert(History.new({fs=fs}):load("alpha"))
  eq(#loaded.entries,10);eq(loaded.bestKills,55);eq(loaded.bestRate,240);eq(loaded.bestSilverRate,802)
  for i=1,10 do eq(loaded.entries[i].finished,14-i) end
  h=assert(history:finish("alpha",{seconds=120,kills=2},13))
  eq(#h.entries,10);eq(h.entries[1].kills,2);eq(h.entries[2].kills,13)
  empty(assert(history:clear("alpha")));empty(assert(history:load("alpha")))
end)

test("hunt history bounds numbers and room labels and ignores untrusted snapshot fields",function()
  local history,fs=fixture()
  for _,name in ipairs({"<b>Room</b>","Hall\nprivate text","Hall\tprivate text","[Channel] text",
      "Someone tells you: private text","\27[31mHall","Hall\0private text"}) do
    local h=assert(history:finish("alpha",{seconds=1,kills=0,startRoom=1,startName=name},10))
    eq(h.entries[1].startName,"");eq(fs.files[fs.path]:find("private",1,true),nil)
  end
  local h=assert(history:finish("alpha",{seconds=1,kills=0,startRoom=2,startName=string.rep("A",100)},11))
  eq(#h.entries[1].startName,64)
  local before=fs.files[fs.path]
  for _,key in ipairs({"../alpha","Alpha","unknown","","a/b"}) do
    eq(history:load(key),nil);eq(history:finish(key,{seconds=1,kills=0},100),nil);eq(history:clear(key),nil)
  end
  for _,field in ipairs({"seconds","kills","gold","silver","spent","sold","startRoom"}) do
    for _,bad in ipairs({-1,0.5,1e20,0/0,math.huge,"1",false}) do
      local s={seconds=3,kills=1}
      s[field]=bad
      eq(history:finish("alpha",s,123),nil)
    end
  end
  eq(history:finish("alpha",{seconds=1,kills=1,silver=9007199254740991,sold=1},123),nil)
  eq(history:finish("alpha",{seconds=1,kills=1},math.huge),nil)
  eq(fs.files[fs.path],before)
end)

test("unsafe or damaged hunt history is never treated as missing or overwritten",function()
  local history,fs=fixture()
  local s={seconds=11,kills=3}
  assert(history:finish("alpha",s,100))
  local before=fs.files[fs.path]
  local function refused()
    local h,err=history:load("alpha")
    eq(h,nil);assert(err and not err:find(fs.home,1,true))
    eq(history:finish("alpha",s,101),nil);eq(history:clear("alpha"),nil)
    eq(fs.writes,1)
  end
  for _,bad in ipairs({"",before:sub(1,-2),before:gsub("\n100\t","\n101\t"),string.rep("x",4097)}) do
    fs.files[fs.path]=bad;refused();eq(fs.files[fs.path],bad)
  end
  local body="3\t3\t11\t0\t0\n100\t11\t3\t0\t0\t0\t1\t<unsafe>\n"
  fs.files[fs.path]="DGHUD-Hunt-1\t"..Storage.checksum(body).."\n"..body
  refused()
  fs.files[fs.path]=before
  fs.link=fs.path;refused();fs.link=nil
  fs.modes[fs.path..".tmp"]="link";refused();fs.modes[fs.path..".tmp"]=nil
  fs.files[fs.path..".bak"]=before;refused();fs.files[fs.path..".bak"]=nil
  fs.modes[fs.home]="link";refused();fs.modes[fs.home]="directory"
  fs.fault="inspect";refused();fs.fault=nil
  fs.home="/profiles/Other";refused()
end)

test("history save failures leave the active hunt and previous file intact for retry",function()
  local history,fs=fixture()
  local hunt=Hunt.new()
  hunt:control("on");hunt:location(33,"River Bank");hunt:transaction("renew",1,0)
  hunt.seconds=60;hunt:line(nil,1,nil,nil,"the ork")
  assert(history:finish("alpha",hunt:snapshot(),100))
  local before=fs.files[fs.path]
  hunt:line(nil,2,nil,nil,"the skeleton")
  local snapshot=hunt:snapshot()
  for _,fault in ipairs({"write","flush","short","install"}) do
    fs.fault=fault
    local h,err=history:finish("alpha",snapshot,101)
    eq(h,nil);assert(err and not err:find(fs.home,1,true))
    eq(snapshot.running,true);eq(snapshot.kills,2);eq(snapshot.spent,100)
    eq(hunt.running,true);eq(hunt.kills,2);eq(fs.files[fs.path],before)
    eq(fs.files[fs.path..".tmp"],nil);eq(fs.files[fs.path..".bak"],nil)
  end
  fs.fault=nil
  local h=assert(history:finish("alpha",snapshot,101))
  eq(#h.entries,2);eq(h.entries[1].kills,2);eq(h.entries[2].kills,1)
  fs.fault="change"
  eq(history:finish("alpha",snapshot,102),nil);eq(fs.files[fs.path],"another writer")
end)

test("Insights finishes only after a successful save and keeps the active hunt on failure",function()
  local _,fs=fixture()
  local now=1700000000
  local insights=require("character_insights").new({fs=fs,clock=function() return now end})
  assert(insights:start("Alpha"))
  insights:onRoom({num="47",name="  Stone   Bridge "})
  assert(insights:controlHunt("on"))
  insights:onLine("You pick up 1 gold coin.")
  insights:onLine("You have killed the 2nd ork!")
  insights:onRoom({num=48,name="West Road"})
  now=now+60
  fs.fault="install"
  local ok,err=insights:controlHunt("finish")
  eq(ok,nil);assert(err);eq(fs.files[fs.path],nil)
  local active=insights:snapshot().hunt
  eq(active.running,true);eq(active.seconds,60);eq(active.kills,1);eq(active.gold,1)
  fs.fault=nil
  assert(insights:controlHunt("finish"))
  local report=insights:snapshot()
  eq(report.hunt.running,false);eq(report.hunt.kills,0)
  eq(report.hunt_history.bestRate,60);eq(report.hunt_history.bestSilverRate,6000)
  local e=report.hunt_history.entries[1]
  eq(e.finished,now);eq(e.startRoom,47);eq(e.startName,"Stone Bridge")
  assert(insights:controlHunt("clear"));empty(insights:snapshot().hunt_history)
end)
