-- All I/O is synthetic, including the failure and Windows cases. Can be run
-- standalone from the repo root or included from tests/run.lua.
local standalone=type(test)~="function"
if standalone then package.path="./src/?.lua;"..package.path end
local count=0
local test=test or function(name,fn)
  fn()
  count=count+1
  print("ok "..count.." - "..name)
end
local eq=eq or function(a,b)
  if a~=b then error("expected "..tostring(b)..", got "..tostring(a),2) end
end
local Insights=require("character_insights")
local Storage=require("character_storage")
local gain="You now feel more skilled in Blunt Weapons."
local ready="You now feel prepared to train further in First Aid."
local fatigue="Due to your diligent training, you have gained additional fatigue!"
local fumble="The swing fumbles!"
local function fixture(windows)
  local home=windows and "C:/profiles/Test Player" or "/profiles/Test Player"
  local root=windows and "C:/profiles" or "/profiles"
  local f={home=home,root=root,base=home.."/DGHUDData",modes={[root]="directory",[home]="directory"},
    files={},links={},opens=0,reads=0,writes=0,changes=0,inspects=0,t=100,separator=windows and "\\" or "/"}
  f.pref=f.base.."/character-history.pref"
  f.path=f.base.."/character-616c706861.tsv"
  function f.getHome()
    if windows then return (f.home:gsub("/","\\")).."\\" end
    return f.home.."/"
  end
  function f.symlinkattributes(path,key)
    f.inspects=f.inspects+1
    if f.fault=="inspect" then error(home) end
    if f.denied==path then return nil,"No such file or directory",13 end
    local mode=f.modes[path] or (f.files[path] and "file")
    if not mode then return nil,"absent",2 end
    if key=="mode" then return mode end
    if key=="nlink" then return f.links[path] or 1 end
    if key=="size" then return #f.files[path] end
    error("full attributes not supported")
  end
  function f.mkdir(path)
    f.changes=f.changes+1
    if path~=f.base or f.fault=="mkdir" then return nil end
    f.modes[path]="directory"
    return true
  end
  function f.open(path,mode)
    f.opens=f.opens+1
    if f.fault=="open" then error(home) end
    if mode=="wb" then
      f.changes=f.changes+1
      assert(path:sub(-4)==".tmp" and not f.files[path])
      f.files[path]=""
    else
      assert(mode=="rb" and f.files[path])
      f.reads=f.reads+1
    end
    return {
      read=function(_,limit)
        assert(limit>0 and limit<=1048577)
        if f.fault=="short" then return f.files[path]:sub(1,-2) end
        if f.fault=="read" then error(home) end
        return f.files[path]:sub(1,limit)
      end,
      write=function(_,s)
        f.writes=f.writes+1
        if f.fault=="write" then error(home) end
        f.files[path]=f.fault=="partial" and s:sub(1,3) or s
        if f.fault=="swap" then f.modes[f.base]="link" end
        return true
      end,
      flush=function() return f.fault~="flush" end,
      close=function() return mode=="rb" or f.fault~="close" end,
    }
  end
  function f.rename(a,b)
    f.changes=f.changes+1
    if f.files[b] or not f.files[a] or (f.fault=="install" and a:sub(-4)==".tmp")
        or (f.fault=="backup" and b:sub(-4)==".bak") then return nil end
    f.files[b],f.files[a]=f.files[a],nil
    return true
  end
  function f.remove(path)
    f.changes=f.changes+1
    if not f.files[path] then return nil end
    f.files[path]=nil
    return true
  end
  function f:new(token,override)
    return Insights.new({clock=function() return f.t end,fs=self,home=override,handoff=token})
  end
  return f
end

test("Character Insights waits for confirmed identity and isolates profiles, sessions and characters",function()
  local f=fixture()
  local h=f:new()
  eq(h:snapshot().active,false)
  eq(h:onLine(gain),false); eq(h:onRoom(1),false); assert(h:checkpoint())
  for _,name in ipairs({"","unknown","None","../Alpha","/absolute","X/Y","A\\B","C:","A\nB","A\0B","'","Alpha.","A  B",string.rep("a",49),{}}) do
    eq(h:start(name),nil); eq(h:onLine(fumble),false)
  end
  eq(f.changes,0); eq(f.opens,0)
  assert(h:start("Alpha")); assert(h:onLine(gain)); f.t=111
  assert(h:start("ALPHA")); eq(h:snapshot().session.seconds,11)
  assert(h:start("Beta")); eq(h:snapshot().session.skill_gains,0); eq(h:snapshot().lifetime.seconds,0)
  assert(h:onLine(ready)); f.t=119; assert(h:stop()); assert(h:stop())
  eq(h:snapshot().active,false); eq(h:onRoom(2),false); eq(h:onLine(fumble),false)
  f.t=5000; eq(h:snapshot().session.seconds,8)
  assert(h:start("alpha"))
  eq(h:snapshot().session.seconds,0); eq(h:snapshot().lifetime.seconds,11)
  eq(h:snapshot().lifetime.skill_gains,1); eq(h:snapshot().lifetime.train_ready,0)
  local other=fixture(); other.home=other.root.."/Other"; other.modes[other.home]="directory"
  local isolated=other:new(); assert(isolated:start("Alpha")); eq(isolated:snapshot().lifetime.seconds,0)
end)

test("Character Insights matches progression, pairs adjacent recap and live notices and counts later gains",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  assert(h:onLine("\7\27[1;32m[11] 12/34 hp, 22/55 ftg > "..gain.."\27[0m\r\n"))
  eq(h:onLine("You have improved your skill with your primary weapon!"),false)
  assert(h:onLine("You are ready to train your skill in First Aid"))
  eq(h:onLine(ready),false)
  assert(h:onLine("Your strength has increased!"))
  eq(h:onLine("Your STRENGTH has increased!"),false)
  assert(h:onLine(fatigue)); eq(h:onLine(fatigue),false)
  assert(h:onLine("You have improved your skill at Biting!"))
  eq(h:onLine("You now feel more skilled in Biting."),false)
  assert(h:onLine("You now feel more skilled in Dragon's Breath."))
  assert(h:onLine("You now feel more skilled in Identify Gems/Minerals."))
  h:onLine("The attack misses.")
  assert(h:onLine(gain)); f.t=f.t+3; assert(h:onLine(gain))
  assert(h:onLine("Your voice has increased!")); assert(h:onLine("Your luck has increased!"))
  local snap=h:snapshot().session
  eq(snap.skill_gains,6); eq(snap.skills["Blunt Weapons"],3)
  eq(snap.skills["Dragon's Breath"],1); eq(snap.skills["Identify Gems/Minerals"],1)
  eq(snap.train_ready,1); eq(snap.ready["First Aid"],1)
  eq(snap.fatigue_gains,1); eq(snap.attribute_gains,3); eq(snap.attributes.Strength,1)
  snap.skills.Biting=50
  eq(h:snapshot().session.skills.Biting,1)
  assert(h:stop()); local nextHUD=f:new(); assert(nextHUD:start("Alpha"))
  eq(nextHUD:snapshot().lifetime.skills.Biting,1)
  eq(nextHUD:snapshot().lifetime.attribute_gains,3)
end)

test("Character Insights excludes chat, narration, status rejections, hostile labels and unrelated activity",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  for _,s in ipairs({
    'Observer says, "'..gain..'"',"You say "..gain,"[GM] Observer: "..gain,
    "Observer sends: "..gain,"[GUIDE] "..gain,"The sign reads: "..gain,
    'You pick up a mental link, "'..fumble..'"',"> Observer sends: You have died!",
    "prefix\n"..gain,gain.."\n"..gain,"Your health has increased!","Your willpower has increased!",
    "You now feel more skilled in ","You now feel more skilled in Biting",
    "You now feel more skilled in x../etc.","You now feel more skilled in <tag>.",
    "You now feel prepared to train further in "..string.rep("x",80)..".",
    "You are ready to train your skill in A;look","You have improved your skill at %s!",
    "You have improved your skill at hidden\ttext\nstuff!",
    "You are unconscious, you can't do that!","You fall asleep.","You are knocked back!",
    "You stumble and fall down!","You faintly remember dying.","The target dies!",
    "You have been wounded!","You must stand up first!","You have killed a rat! Again!",
    "The merchant accepts your 2gp and hands you the item.","You expend 1 fatigue keeping up the ward.",
    "It will take about 10 minutes (real-time) to complete your training.",string.rep("x",513),
  }) do eq(h:onLine(s),false) end
  eq(h:onLine(nil),false); assert(h:stop()); eq(f.changes,0)
end)

test("Character Insights counts confirmed outcomes, separate knockouts and neutral fumble occurrences",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  assert(h:onLine("You pass out from blood loss.")); eq(h:onLine("You lose consciousness."),false)
  assert(h:onLine("You have died!")); eq(h:onLine("You are dead."),false)
  h:onLine("You stand up."); assert(h:onLine("You lose consciousness."))
  h:onLine("You regain consciousness."); assert(h:onLine("You have been killed by the beast!"))
  assert(h:onLine(fumble)); assert(h:onLine("The attack fumbles!"))
  assert(h:onLine("You have slain the beast!")); assert(h:onLine("You have killed the sentinel."))
  assert(h:checkpoint())
  local x=h:snapshot().lifetime
  eq(x.deaths,2); eq(x.knockouts,2); eq(x.fumbles,2); eq(x.kills,2)
  for _,s in ipairs({"beast","sentinel","You ","The ","Alpha"}) do eq(f.files[f.path]:find(s,1,true),nil) end
end)

test("Character Insights handles room revisits, GMCP resends, session unions and bounded clock changes",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  for _,bad in ipairs({false,0,-1,1.1,0/0,math.huge,2147483648,"1.2","1e6","-2","",{}, {num=false}}) do
    eq(h:onRoom(bad),false)
  end
  assert(h:onRoom({num="100"})); eq(h:onRoom(100),false)
  assert(h:onRoom(200)); assert(h:onRoom(100))
  f.t=110; eq(h:snapshot().session.seconds,10)
  f.t=105; eq(h:snapshot().session.seconds,10)
  f.t=112; assert(h:checkpoint()); local writes=f.writes
  assert(h:checkpoint()); eq(f.writes,writes)
  assert(h:stop()); eq(f.writes,writes+1) -- the completed session is recorded only on exit
  eq(require("journal").saved(h.store,"alpha")[1].seconds,12)
  f.t=500; assert(h:start("Alpha")); assert(h:onRoom(200)); assert(h:onRoom(300))
  local x=h:snapshot()
  eq(x.lifetime.seconds,12); eq(x.session.visits,2); eq(x.session.unique_rooms,2)
  eq(x.lifetime.visits,5); eq(x.lifetime.unique_rooms,3); eq(x.lifetime.visited,nil)
  eq(x.session.rooms,nil)
end)

test("Character Insights one-use handoff survives shutdown, preserves duplicate guards and retires prior callbacks",function()
  for _,stopFirst in ipairs({false,true}) do
    local f=fixture(); local a=f:new(); assert(a:start("Alpha"))
    assert(a:onRoom(20)); f.t=122; assert(a:onLine(gain))
    local token=a:handoff()
    if stopFirst then assert(a:stop()) end
    local b=f:new(token); assert(b:start("alpha"))
    eq(b:onLine(gain),false); eq(b:onRoom(20),false)
    eq(a:onLine(ready),false); assert(a:stop()); eq(a:snapshot().active,false)
    eq(b:snapshot().session.skill_gains,1); eq(b:snapshot().session.seconds,22)
    local c=f:new(token); assert(c:start("alpha")); eq(c:snapshot().session.skill_gains,0)
    assert(b:onRoom(21)); f.t=130; assert(b:stop())
    local d=f:new(); assert(d:start("Alpha")); local x=d:snapshot().lifetime
    eq(x.skill_gains,1); eq(x.visits,2); eq(x.unique_rooms,2); eq(x.seconds,30)
  end
end)

test("Character Insights never transfers a session to another profile or character",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha")); assert(h:onLine(fumble))
  local token=h:handoff()
  local g=fixture(); g.home="/profiles/Two"; g.modes[g.home]="directory"
  local other=g:new(token); assert(other:start("Alpha")); eq(other:snapshot().session.fumbles,0)
  local alt=f:new(token); assert(alt:start("Beta")); eq(alt:snapshot().session.fumbles,0)
end)

test("Character Insights opt-out writes only the preference and never backfills a disabled interval",function()
  local f=fixture(); local a=f:new(); assert(a:start("Alpha"))
  assert(a:onLine(gain)); f.t=105; assert(a:checkpoint())
  local old=f.files[f.path]; local writes=f.writes
  assert(a:setEnabled(false)); eq(f.writes,writes+1); eq(f.files[f.pref],"off\n")
  local changes=f.changes
  f.t=230; assert(a:onRoom(111)); assert(a:onLine(ready)); assert(a:checkpoint())
  eq(a:snapshot().session.seconds,130); eq(a:snapshot().lifetime.seconds,0)
  local token=a:handoff(); assert(a:stop()); local b=f:new(token); assert(b:start("Alpha"))
  eq(b:snapshot().enabled,false); eq(b:snapshot().session.train_ready,1)
  f.t=300; assert(b:onLine(fumble)); assert(b:stop()); assert(b:start("Beta")); assert(b:onLine(fumble))
  assert(b:stop()); assert(b:start("Alpha")); eq(f.changes,changes); eq(f.files[f.path],old)
  assert(b:setEnabled(true)); eq(f.files[f.pref],"on\n")
  f.t=310; assert(b:onRoom(3)); assert(b:stop())
  local x=b:snapshot().lifetime
  eq(x.skill_gains,1); eq(x.train_ready,0); eq(x.seconds,15); eq(x.unique_rooms,1); eq(x.fumbles,0)
end)

test("Character Insights disabled from the menu creates no per-character files",function()
  local f=fixture(); local h=f:new()
  assert(h:setEnabled(false)); local before=f.changes; local opens=f.opens
  for _,name in ipairs({"Alpha","Beta","Alpha"}) do
    assert(h:start(name)); assert(h:onLine(gain)); assert(h:onRoom(3)); f.t=f.t+90
    assert(h:checkpoint()); assert(h:stop())
  end
  eq(f.changes,before); eq(f.opens,opens); eq(f.writes,1); eq(f.files[f.path],nil)
  for path in pairs(f.files) do eq(path,f.pref) end
end)

local function seed(f)
  local a=f:new(); assert(a:start("Alpha")); assert(a:onLine(gain)); assert(a:onRoom(111))
  f.t=105; assert(a:stop()); return assert(f.files[f.path])
end

test("Character Insights retains valid primary through checkpoint failures and retries exactly once",function()
  for _,fault in ipairs({"inspect","open","short","read","write","partial","flush","close","backup","install"}) do
    local f=fixture(); local original=seed(f); local h=f:new(); assert(h:start("Alpha"))
    assert(h:onLine(ready)); f.t=f.t+1; f.fault=fault
    local ok,err=h:checkpoint()
    eq(ok,nil); assert(err and not err:find(f.home,1,true)); eq(f.files[f.path],original)
    f.fault=nil
    assert(h:checkpoint()); assert(h:stop()); eq(h:snapshot().error,nil)
    local b=f:new(); assert(b:start("Alpha"))
    local x=b:snapshot().lifetime
    eq(x.seconds,6); eq(x.train_ready,1); eq(x.skill_gains,1); eq(x.visits,1)
  end
end)

test("Character Insights fails closed on corruption, oversize, short reads and unexpected staging files",function()
  local f=fixture(); local valid=seed(f)
  for _,bytes in ipairs({"","not data","return { injected=true }",valid:sub(1,-2),valid..valid,
      (valid:gsub("seconds\t5","seconds\t9")),string.rep("1",1048577)}) do
    f.files[f.path]=bytes
    local before=f.changes
    local h=f:new(); local ok,err=h:start("Alpha")
    eq(ok,nil); assert(type(err)=="string" and not err:find(f.home,1,true))
    assert(h:onLine(gain)); eq(h:snapshot().session.skill_gains,1)
    eq(h:snapshot().lifetime.skill_gains,0); eq(h:stop(),nil)
    eq(f.changes,before); eq(f.files[f.path],bytes)
  end
  for _,ext in ipairs({".tmp",".bak"}) do
    f.files[f.path],f.files[f.path..ext]=nil,valid
    local h=f:new(); eq(h:start("Alpha"),nil); assert(h:onLine(gain)); eq(h:checkpoint(),nil)
    eq(f.files[f.path],nil); eq(f.files[f.path..ext],valid); f.files[f.path..ext]=nil
  end
end)

test("Character Insights protects existing data when the history preference cannot be trusted",function()
  for _,case in ipairs({"junk","missing-backup","symlink","denied"}) do
    local f=fixture(); local original=seed(f)
    if case=="junk" then f.files[f.pref]="return true"
    elseif case=="missing-backup" then f.files[f.pref..".bak"]="off\n"
    elseif case=="symlink" then f.modes[f.pref]="link"
    else f.denied=f.pref end
    local n=f.changes
    local h=f:new(); eq(h:snapshot().enabled,false); eq(h:start("Alpha"),nil)
    assert(h:onLine(gain)); eq(h:snapshot().session.skill_gains,1)
    eq(h:setEnabled(true),nil); eq(h:stop(),nil)
    eq(f.changes,n); eq(f.files[f.path],original)
  end
end)

test("Character Insights opt-out takes effect in memory even on a preference write failure",function()
  local f=fixture(); local original=seed(f); local h=f:new(); assert(h:start("Alpha"))
  f.fault="install"; eq(h:setEnabled(false),nil); eq(h:snapshot().enabled,false)
  f.fault=nil; local n=f.changes
  assert(h:onLine(gain)); f.t=300; eq(h:checkpoint(),nil)
  eq(f.changes,n); eq(f.files[f.path],original); eq(h:snapshot().lifetime.skill_gains,0)
  assert(h:setEnabled(false)); assert(h:stop()); eq(f.files[f.pref],"off\n")
end)

test("Character Insights uses mode-only inspections, guarded ancestors and no linked or foreign paths",function()
  for _,bad in ipairs({"","./profiles","/","/profiles/../profiles/Test Player","/profiles/./Test Player",
      "//profiles/Test Player","/profiles//Test Player","/profiles/Test Player\n","/profiles/X:stream",
      "/different/Profile","C:\\profiles\\Other","/profiles/Te\0st"}) do
    local f=fixture(); local h=f:new(nil,bad)
    eq(h:start("Alpha"),nil); eq(h:setEnabled(true),nil)
    assert(h:onLine(gain)); eq(h:stop(),nil); eq(f.changes,0); eq(f.opens,0)
  end
  for _,kind in ipairs({"root","home","base","history","staging","backup","hard","permission","unavailable"}) do
    local f=fixture(); f.modes[f.base]="directory"
    if kind=="hard" then f.files[f.path]="abc"; f.links[f.path]=2
    elseif kind=="permission" then f.denied=f.path
    elseif kind=="unavailable" then f.symlinkattributes=nil
    else
      local paths={root=f.root,home=f.home,base=f.base,history=f.path,staging=f.path..".tmp",backup=f.path..".bak"}
      f.modes[paths[kind]]="link"
    end
    local h=f:new(); eq(h:start("Alpha"),nil); assert(h:onLine(fumble))
    eq(h:checkpoint(),nil); eq(f.changes,0); eq(f.opens,0)
  end
  local f=fixture(true); seed(f); local h=f:new(); assert(h:start("Alpha"))
  assert(h:onLine(ready)); assert(h:checkpoint()); eq(h:snapshot().lifetime.train_ready,1)
  assert(h:start("O'Neil-Smith")); assert(h:onLine(fumble)); assert(h:stop())
  for path in pairs(f.files) do assert(path:match("character%-%x+%.tsv$") or path:match("journal%-%x+%.tsv$")) end
end)

test("Character Insights refuses live profile changes, parent replacement and stale writer collisions",function()
  local f=fixture(); local valid=seed(f)
  local a,b=f:new(),f:new()
  assert(a:start("Alpha")); assert(b:start("Alpha"))
  assert(a:onLine(ready)); assert(b:onLine(fumble)); assert(a:checkpoint())
  local updated=f.files[f.path]; assert(updated~=valid); eq(b:checkpoint(),nil); eq(f.files[f.path],updated)
  assert(a:onLine(fumble)); f.home="/profiles/Other"; eq(a:checkpoint(),nil); eq(f.files[f.path],updated)
  f.home=f.root.."/Test Player"; f.fault="swap"; eq(a:checkpoint(),nil); eq(f.files[f.path],updated)
end)

test("Character Insights no storage, unavailable clock and invalid character changes remain safe",function()
  local h=Insights.new({home="/synthetic",fs={},clock=function() error("unavailable") end})
  eq(h:start("Alpha"),nil); assert(h:onLine(fumble)); assert(h:onRoom(45))
  eq(h:snapshot().session.fumbles,1); eq(h:snapshot().session.seconds,0)
  eq(h:start("../Bad"),nil); eq(h:onLine(gain),false); eq(h:snapshot().active,false)
  local f=fixture(); f.fault="mkdir"
  h=f:new(); assert(h:start("Alpha")); assert(h:onLine(gain)); eq(h:checkpoint(),nil)
  eq(h:snapshot().session.skill_gains,1); eq(f.opens,0)
end)

test("Character Insights no per-line, per-room or per-render disk I/O, even with thousands of rooms",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  local inspections=f.inspects
  for i=1,5000 do
    assert(h:onRoom(i)); eq(h:onRoom(i),false)
    eq(h:onLine("Unrelated game output."),false)
    if i%20==0 then eq(h:snapshot().session.unique_rooms,i) end
  end
  eq(f.inspects,inspections); eq(f.opens,0); eq(f.changes,0)
  assert(h:checkpoint()); eq(f.writes,1)
  assert(h:checkpoint()); assert(h:stop()); eq(f.writes,1)
  local b=f:new(); assert(b:start("Alpha")); assert(b:onRoom(3500))
  eq(b:snapshot().lifetime.unique_rooms,5000); eq(b:snapshot().lifetime.visits,5001)
end)

test("Character Insights reconciles named and generic recaps, legacy articles and all combat fumble forms",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  assert(h:onLine("You have improved your skill at the Martial Arts!"))
  eq(h:onLine("You now feel more skilled in Martial Arts."),false)
  assert(h:onLine("You have improved your skill with your primary weapon!"))
  eq(h:onLine(gain),false)
  assert(h:onLine("You now feel more skilled in Sharp Weapons."))
  eq(h:snapshot().session.skills["Martial Arts"],1)
  eq(h:snapshot().session.skill_gains,3)
  for _,s in ipairs({"The attack fumbles.","The attack badly fumbles!","The swing badly fumbles.","The swing fumbles!"}) do
    assert(h:onLine(s))
  end
  eq(h:onLine("The warrior fumbles!"),false); eq(h:snapshot().session.fumbles,4)
  eq(h:onLine("You have killed yourself!"),false); eq(h:onLine("You have slain no one."),false)
  assert(h:onLine("*** You have died! ***")); eq(h:onLine("You have been killed!"),false)
  eq(h:snapshot().session.deaths,1);eq(h:snapshot().session.kills,0)
end)

test("Character Insights preserves failed opt-out across handoff without touching history",function()
  local f=fixture(); local valid=seed(f); local h=f:new(); assert(h:start("Alpha"))
  f.fault="write"; eq(h:setEnabled(false),nil); f.fault=nil
  local token=h:handoff(); h:stop()
  local before=f.changes
  local b=f:new(token); eq(b:start("Alpha"),nil); eq(b:snapshot().enabled,false)
  assert(b:onLine(ready)); f.t=180; b:checkpoint(); b:stop()
  eq(f.changes,before); eq(f.files[f.path],valid)
end)

local function shoppingSample()
  local data=Storage.emptyShopping()
  data.history=true
  data.totals.buy={gold=2,silver=14,count=5,unknown=1}
  data.totals.sell={gold=0,silver=8,count=1,unknown=0}
  data.totals.renew.count=1
  data.visits={
    {time=1700000000,room=42,shop="Weaver's 100% Silk",area="Café",rows={
      {kind="buy",name="fine silk",quantity=2,gold=1,silver=7},
      {kind="buy",name="fine silk",quantity=2,gold=1,silver=7},
      {kind="sell",name="linen",quantity=1,gold=0,silver=8},
    }},
    {time=1700000010,room=0,shop="",area="",rows={
      {kind="buy",name="unpriced",quantity=1},
      {kind="renew",name="free renewal",quantity=1,gold=0,silver=0},
    }},
  }
  return data
end

test("Shopping defaults are independent and absent files require no writes",function()
  local f=fixture(); local store=Storage.new({fs=f})
  local data,expected=store:loadShopping("alpha")
  eq(expected,false); eq(data.history,false); eq(#data.visits,0)
  for _,kind in ipairs({"buy","sell","renew"}) do
    local t=data.totals[kind]
    eq(t.gold,0); eq(t.silver,0); eq(t.count,0); eq(t.unknown,0)
  end
  data.totals.buy.count=2; data.visits[1]={}
  eq(data.totals.sell.count,0)
  local other=assert(store:loadShopping("alpha"))
  eq(other.totals.buy.count,0); eq(#other.visits,0)
  eq(f.changes,0); eq(f.opens,0)
end)

test("Shopping round trips ordered receipts, duplicates, unknown and zero prices per character and profile",function()
  local canonical
  for _,windows in ipairs({false,true}) do
    local f=fixture(windows); local progress=seed(f); local store=Storage.new({fs=f})
    local bytes=assert(store:saveShopping("alpha",shoppingSample(),false))
    eq(f.files[f.base.."/shopping-616c706861.tsv"],bytes); eq(f.files[f.path],progress)
    if canonical then eq(bytes,canonical) end
    canonical=bytes
    local data,expected=Storage.new({fs=f}):loadShopping("alpha")
    eq(expected,bytes); eq(data.history,true); eq(#data.visits,2)
    eq(data.totals.buy.gold,2); eq(data.totals.buy.silver,14); eq(data.totals.buy.count,5)
    eq(data.totals.buy.unknown,1); eq(data.totals.sell.silver,8); eq(data.totals.renew.count,1)
    local a,b=data.visits[1],data.visits[2]
    eq(a.time,1700000000); eq(a.room,42); eq(a.shop,"Weaver's 100% Silk"); eq(a.area,"Café")
    eq(#a.rows,3); eq(a.rows[1].quantity,2); eq(a.rows[2].name,"fine silk"); eq(a.rows[3].kind,"sell")
    eq(b.room,0); eq(b.shop,""); eq(b.area,""); eq(b.rows[1].gold,nil); eq(b.rows[1].silver,nil)
    eq(b.rows[2].kind,"renew"); eq(b.rows[2].gold,0); eq(b.rows[2].silver,0)
    eq(store:saveShopping("alpha",data,expected),bytes)
    local beta,missing=store:loadShopping("beta")
    eq(missing,false); eq(#beta.visits,0)
    assert(store:saveShopping("beta",beta,missing))
    local _,unchanged=store:loadShopping("alpha"); eq(unchanged,bytes)
    f.home=f.root.."/Other"; f.modes[f.home]="directory"
    local _,absent=Storage.new({fs=f}):loadShopping("alpha"); eq(absent,false)
    eq(store:loadShopping("alpha"),nil); eq(store:saveShopping("alpha",data,expected),nil)
  end
end)

test("Shopping explicit opt-out retains totals and clear resets them even with lifetime tracking off",function()
  local f=fixture(); local progress=seed(f); local store=Storage.new({fs=f})
  local data=shoppingSample()
  local bytes=assert(store:saveShopping("alpha",data,false))
  assert(store:setPreference(false))
  data.history=false; data.visits={}
  local totals=assert(store:saveShopping("alpha",data,bytes))
  assert(not totals:find("silk",1,true) and not totals:find("Café",1,true))
  local saved,expected=store:loadShopping("alpha")
  eq(expected,totals); eq(saved.history,false); eq(#saved.visits,0); eq(saved.totals.buy.unknown,1)
  eq(saved.totals.sell.silver,8); eq(saved.totals.renew.count,1)
  local cleared=assert(store:saveShopping("alpha",Storage.emptyShopping(),expected))
  local empty,token=store:loadShopping("alpha")
  eq(token,cleared); eq(empty.totals.buy.count,0); eq(empty.history,false); eq(#empty.visits,0)
  eq(store:preference(),false); eq(f.files[f.path],progress)
  for path in pairs(f.files) do assert(not path:match("%.bak$") and not path:match("%.tmp$")) end
end)

test("Shopping rejects invalid schema, labels, chronology, amounts and unsafe keys before writing",function()
  local f=fixture(); local store=Storage.new({fs=f})
  local bytes=assert(store:saveShopping("alpha",shoppingSample(),false))
  local before=f.changes
  local function reject(change)
    local d=shoppingSample()
    change(d,d.visits[1],d.visits[1].rows[1])
    local ok,err=store:saveShopping("alpha",d,bytes)
    eq(ok,nil); assert(type(err)=="string")
  end
  for _,change in ipairs({
    function(d) d.history=false end, function(d) d.history=1 end,
    function(d) d.budget=1 end, function(d) d.lists={} end,
    function(d) d.totals.sell=nil end, function(d) d.totals.extra={} end,
    function(d) d.totals.buy.count="5" end, function(d) d.totals.sell.unknown=-1 end,
    function(d) d.totals.renew.gold=9007199254740992 end, function(d) d.visits[1]=nil end,
    function(_,v) v.rows[2]=nil end, function(_,v) v.rows.note="unexpected" end,
    function(d,v) v.time=d.visits[2].time+1 end, function(_,v) v.time=1.5 end,
    function(_,v) v.room=-1 end, function(_,v) v.shop=string.rep("a",97) end,
    function(_,v) v.area=string.rep("é",49) end, function(_,v) v.shop="a\0b" end,
    function(_,v) v.area="a\127" end, function(_,v) v.area="<b>" end,
    function(_,_,r) r.kind="trade" end, function(_,_,r) r.name=string.rep("x",129) end,
    function(_,_,r) r.name="" end, function(_,_,r) r.name="bad>" end,
    function(_,_,r) r.name="bad\nname" end, function(_,_,r) r.name="bad\tname" end,
    function(_,_,r) r.raw="unexpected" end, function(_,_,r) r.quantity=0 end,
    function(_,_,r) r.quantity=0/0 end, function(_,_,r) r.gold=nil end,
    function(_,_,r) r.silver=nil end, function(_,_,r) r.gold=math.huge end,
    function(_,_,r) r.silver=-1 end, function(_,_,r) r.gold=0.5 end,
  }) do reject(change) end
  for _,key in ipairs({"../alpha","a\\b","Alpha","unknown",""}) do
    eq(store:loadShopping(key),nil); eq(store:saveShopping(key,Storage.emptyShopping(),false),nil)
  end
  eq(store:saveShopping("alpha",Storage.emptyShopping(),nil),nil)
  eq(f.changes,before); eq(f.files[f.base.."/shopping-616c706861.tsv"],bytes)
end)

test("Shopping accepts the full size limits and rejects excess visits or rows",function()
  local f=fixture(); local store=Storage.new({fs=f}); local data=Storage.emptyShopping()
  local max=9007199254740991
  data.history=true; data.totals.renew.gold=max
  local row={kind="renew",name=string.rep("x",128),quantity=max,gold=max,silver=max}
  for i=1,30 do
    local v={time=max,room=max,shop=string.rep("s",96),area=string.rep("a",96),rows={}}
    for j=1,64 do v.rows[j]=row end
    data.visits[i]=v
  end
  local bytes=assert(store:saveShopping("alpha",data,false))
  local saved,expected=store:loadShopping("alpha")
  eq(expected,bytes); eq(saved.totals.renew.gold,max); eq(#saved.visits,30)
  eq(#saved.visits[30].rows,64); eq(saved.visits[30].rows[64].quantity,max)
  eq(saved.visits[30].rows[64].name,row.name)
  data.visits[31]=data.visits[1]; eq(store:saveShopping("alpha",data,bytes),nil)
  data.visits[31]=nil; data.visits[30].rows[65]=row
  eq(store:saveShopping("alpha",data,bytes),nil); eq(f.writes,1)
end)

test("Shopping preserves newer or damaged records and rolls back interrupted replacements",function()
  local f=fixture(); local store=Storage.new({fs=f}); local path=f.base.."/shopping-616c706861.tsv"
  local empty=Storage.emptyShopping()
  local original=assert(store:saveShopping("alpha",empty,false))
  local bytes=assert(store:saveShopping("alpha",shoppingSample(),original))
  eq(store:saveShopping("alpha",empty,false),nil); eq(store:saveShopping("alpha",empty,original),nil)
  eq(f.writes,2); eq(f.files[path],bytes)
  f.fault="install"; eq(store:saveShopping("alpha",empty,bytes),nil); f.fault=nil
  local _,token=store:loadShopping("alpha"); eq(token,bytes)
  local before=f.changes
  for _,bad in ipairs({"",bytes:sub(1,-2),(bytes:gsub("fine silk","fine wool")),
      bytes.."extra\n",string.rep("x",384*1024+1)}) do
    f.files[path]=bad
    local data,err=store:loadShopping("alpha")
    eq(data,nil); assert(type(err)=="string")
    eq(store:saveShopping("alpha",empty,false),nil); eq(f.files[path],bad)
  end
  f.files[path]=bytes
  for _,unsafe in ipairs({path,path..".tmp",path..".bak",f.base}) do
    f.modes[unsafe]="link"
    eq(store:loadShopping("alpha"),nil); eq(store:saveShopping("alpha",empty,bytes),nil)
    f.modes[unsafe]=nil
  end
  f.modes[f.base]="directory"; f.links[path]=2
  eq(store:loadShopping("alpha"),nil); eq(store:saveShopping("alpha",empty,bytes),nil)
  eq(f.changes,before); eq(f.files[path],bytes)
end)

test("shopping handoff keeps the open receipt once, then isolates the next character and opt-out interval",function()
  local Shopping=require("shopping")
  local f=fixture()
  local h=f:new()
  assert(h:start("Alpha"))
  local shop=Shopping.new(h,function() end)
  local line="The merchant accepts your 3sp and hands you the wool cap."
  shop:location({num=1,name="Market"})
  assert(shop:history(true)); shop:feed(line)
  local token=h:handoff(); assert(shop:checkpoint()); assert(h:stop())
  local nextHud=f:new(token); assert(nextHud:start("Alpha"))
  local other=Shopping.new(nextHud,function() end)
  shop:feed(line); other:feed(line); assert(other:close())
  eq(other:report().totals.buy.silver,6); eq(#other:report().visits,1)
  assert(nextHud:start("Beta"))
  eq(Shopping.new(nextHud,function() end):report().lifetime.buy.count,0)
  assert(nextHud:start("Alpha")); local again=Shopping.new(nextHud,function() end)
  eq(again:report().totals.buy.count,0); eq(again:report().lifetime.buy.silver,6)
  eq(#again:report().visits,1)
  assert(nextHud:setEnabled(false)); again:syncSaving()
  local before=f.changes; again:feed(line); again:close(); eq(f.changes,before)
  assert(nextHud:setEnabled(true)); again:syncSaving()
  eq(again:report().lifetime.buy.silver,6); eq(again:report().totals.buy.silver,3)
end)

test("switching lifetime history off and on does not duplicate saved shopping visits",function()
  local Shopping=require("shopping")
  local f=fixture()
  local h=f:new(); assert(h:start("Alpha"))
  local shop=Shopping.new(h,function() end)
  assert(shop:history(true))
  for i=1,2 do shop:feed("The merchant accepts your 1sp and hands you the rope."); shop:close() end
  assert(h:setEnabled(false)); shop:syncSaving(); eq(#shop:report().visits,2)
  assert(h:setEnabled(true)); shop:syncSaving(); eq(#shop:report().visits,2)
  assert(shop:forget(shop:report().visits[1])); eq(#shop:report().visits,1)
  assert(h:stop()); local nextHud=f:new(); assert(nextHud:start("Alpha"))
  eq(#Shopping.new(nextHud,function() end):report().visits,1)
end)

test("Forget cannot hide a saved receipt while lifetime writes are off",function()
  local Shopping=require("shopping")
  local f=fixture()
  local h=f:new(); assert(h:start("Alpha"))
  local shop=Shopping.new(h,function() end)
  assert(shop:history(true))
  shop:feed("The merchant accepts your 3sp and hands you the rope.")
  assert(shop:close())
  assert(h:setEnabled(false)); shop:syncSaving()
  local before=f.changes
  eq(shop:forget(shop:report().visits[1]),nil); eq(f.changes,before)
  eq(#shop:report().visits,1)
  assert(h:setEnabled(true)); shop:syncSaving()
  assert(shop:forget(shop:report().visits[1])); eq(#shop:report().visits,0)
end)

test("Insights compares personal lists once per session, preserves levels and isolates pending readiness",function()
  local f=fixture()
  local h=f:new()
  assert(h:start("Alpha"))
  local first={{name="Piercing Weapons",level=2,remain=21},{name="Clawing",level=3,remain=3}}
  h:onSkills(first)
  first[1].remain=0
  assert(h:onLine("You now feel prepared to train further in Piercing Weapons."))
  eq(h:snapshot().ready_alerts[1],"Piercing Weapons")
  h:onSkills({})
  eq(#h:snapshot().ready_alerts,1)
  local last={{name="Pole Weapons",level=2,remain=0},{name="Clawing",level=4,remain=400}}
  h:onSkills(last);h:onSkills(last)
  local report=h:snapshot()
  eq(#report.ready_alerts,0);eq(report.session.train_ready,1)
  eq(#report.skill_changes,2);eq(report.skill_changes[1].name,"Clawing")
  eq(report.skill_changes[1].from,3);eq(report.skill_changes[1].to,4);eq(report.skill_changes[1].used,nil)
  eq(report.skill_changes[2].name,"Piercing Weapons");eq(report.skill_changes[2].used,21);eq(report.skill_changes[2].left,0)
  report.skill_changes[2].left=99
  eq(h:snapshot().skill_changes[2].left,0)
  assert(h:onLine("You now feel prepared to train further in First Aid."))
  local token=h:handoff(); local b=f:new(token);assert(b:start("Alpha"))
  eq(#b:snapshot().skill_changes,2);eq(#b:snapshot().ready_alerts,1)
  h:onSkills({{name="First Aid",remain=0,level=1}})
  eq(#b:snapshot().ready_alerts,1)
  b:onSkills({{name="Clawing",level=3,remain=22},{name="Piercing",level=2,remain=0},
    {name="Pole Weapons",level=2,remain=9}})
  eq(#b:snapshot().skill_changes,0)
  assert(b:stop()); assert(b:start("Beta"))
  b:onSkills(last);eq(#b:snapshot().skill_changes,0);eq(#b:snapshot().ready_alerts,0)
  assert(b:stop());assert(b:start("Alpha"));eq(b:snapshot().lifetime.train_ready,2)
  eq(#b:snapshot().ready_alerts,0);eq(#b:snapshot().skill_changes,0)
end)

local function observe(h,n,a,l)
  h:onSkills({{name="Shield Use",level=l or 2,remain=n},{name="First Aid",level=3,remain=a}})
end
test("practice counts observed uses once across refreshes, aliases, levels and fresh intervals",function()
  local f=fixture(); local h=f:new()
  assert(not h:restartPractice());assert(h:start("Alpha"))
  observe(h,100,60);f.t=1900
  h:onSkills({{name="Shield Parry",level=2,remain=95},{name="First Aid",level=3,remain=58}})
  observe(h,95,58);observe(h,100,60);observe(h,95,58)
  local p=h:snapshot().practice
  eq(p.session.uses["Shield Use"],5);eq(p.session.uses["First Aid"],2)
  eq(p.interval.seconds,1800);eq(p.lifetime.seconds,1800)
  p.session.uses["Shield Use"]=999;eq(h:snapshot().practice.session.uses["Shield Use"],5)
  assert(h:restartPractice());eq(h:snapshot().practice.waiting,true)
  observe(h,90,57);f.t=2200;observe(h,85,56);observe(h,200,56,3);observe(h,198,56,3)
  p=h:snapshot().practice
  eq(p.waiting,false);eq(p.interval.seconds,300);eq(p.interval.uses["Shield Use"],7)
  eq(p.interval.uses["First Aid"],1);eq(p.session.seconds,2100)
  eq(p.session.uses["Shield Use"],17);eq(p.lifetime.uses["First Aid"],4)
  assert(h:stop());f.t=8200
  h=f:new();assert(h:start("Alpha"));observe(h,125,25,3)
  p=h:snapshot().practice
  eq(p.interval.seconds,0);eq(p.lifetime.seconds,2100)
  eq(p.session.uses["First Aid"],0);eq(p.lifetime.uses["First Aid"],4)
  eq(p.lifetime.uses["Shield Use"],17)
end)

test("practice handoff keeps active interval and history opt-out cannot backfill uses",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  observe(h,100,50);observe(h,90,42);assert(h:checkpoint())
  assert(h:restartPractice());observe(h,90,42)
  assert(h:setEnabled(false));observe(h,85,35);eq(h:snapshot().practice.lifetime,nil)
  local token=h:handoff();assert(h:stop());local b=f:new(token);assert(b:start("Alpha"))
  assert(b:setEnabled(true));observe(b,80,31);observe(b,75,30)
  local p=b:snapshot().practice
  eq(p.interval.uses["Shield Use"],15);eq(p.session.uses["First Aid"],20)
  eq(p.lifetime.uses["Shield Use"],15);eq(p.lifetime.uses["First Aid"],9)
  assert(b:start("Beta"));eq(next(b:snapshot().practice.lifetime.uses),nil)
end)

test("combat and skill tracking stores only personal totals, preserves history and excludes idle offline time",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function strike(outcome)
    h:onLine("You claw at the practice target!");h:onLine(outcome)
  end
  strike("The attack is a good slash to the torso.");strike("The attack misses.")
  f.t=120;assert(h:restartPractice());strike("The attack misses.")
  f.t=135;local p=h:snapshot().practice
  eq(p.session.hits,1);eq(p.session.misses,2);eq(p.interval.hits,0);eq(p.interval.misses,1)
  eq(p.interval.seconds,15);eq(p.session.seconds,35);eq(p.lifetime.hits,1)
  assert(h:stop());assert(not f.files[f.path]:find("target",1,true))
  f.t=9999;local b=f:new();assert(b:start("Alpha"));p=b:snapshot().practice
  eq(p.session.hits,0);eq(p.lifetime.hits,1);eq(p.lifetime.misses,2);eq(p.lifetime.seconds,35)
end)

test("weapon fatigue counts one nearby GMCP drop and rejects stale, mixed or invalid readings",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  local function read(n,max) h:onVitals({fatigue=n,fatigue_max=max or 80}) end
  local function attack() h:onLine("You claw at the guard! The attack misses.") end
  read("80"); attack(); read("77"); read(77); read(75)
  f.t=104; h:onLine("You claw at the guard!"); read(71); h:onLine("The attack misses.")
  local w=h:snapshot().practice.session.weapons[1]
  eq(w.name,"claw"); eq(w.fatigue,7); eq(w.drops,2)
  f.t=130; attack(); read(60)
  attack(); f.t=135; read(55)
  attack(); read(51,75)
  attack(); read(52,75); read(49,75)
  attack(); h:onVitals(nil); read(40)
  attack(); h:onLine("Your head takes 3 points of burn damage!"); read(37)
  attack(); h:onRoom(20); read(34)
  attack(); read(-1); read(32)
  attack(); h:onLine("You expend 1 fatigue keeping up the ward."); read(31)
  w=h:snapshot().practice.session.weapons[1]
  eq(w.fatigue,7); eq(w.drops,2)
end)

test("weapon comparisons reset independently and never serialize names or transfer live samples",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  local strike="You swing your tin mace at the guard! The swing is a good blow to the head for 0 damage!"
  h:onLine(strike); h:onVitals({fatigue=45,fatigue_max=50})
  f.t=103; assert(h:restartPractice())
  eq(#h:snapshot().practice.interval.weapons,0)
  h:onLine(strike); h:onVitals({fatigue=43,fatigue_max=50})
  local p=h:snapshot().practice
  eq(p.session.weapons[1].hits,2); eq(p.interval.weapons[1].hits,1)
  eq(p.session.weapons[1].damage,0); eq(p.session.weapons[1].seconds,nil)
  eq(p.interval.weapons[1].drops,nil); eq(p.lifetime.weapons,nil)
  local token=h:handoff(); assert(h:stop()); assert(not f.files[f.path]:find("tin mace",1,true))
  local nextHUD=f:new(token); assert(nextHUD:start("Alpha"))
  f.t=106; nextHUD:onLine(strike); nextHUD:onVitals({fatigue=40,fatigue_max=50})
  p=nextHUD:snapshot().practice
  eq(p.session.weapons[1].hits,3); eq(p.interval.weapons[1].hits,2)
  eq(p.session.weapons[1].seconds,nil); eq(p.session.weapons[1].drops,nil)
  assert(nextHUD:start("Beta")); eq(#nextHUD:snapshot().practice.session.weapons,0)
end)

local function characterBytes(version,body)
  local a,b=1,0
  for i=1,#body do a=(a+body:byte(i))%65521;b=(b+a)%65521 end
  return ("DGHUD-Character-%d\t%04x%04x\n"):format(version,b,a)..body
end

test("previous character histories load without adding old time to the new practice rates",function()
  local f=fixture()
  local old=seed(f)
  local body=old:match("^[^\n]+\n(.-)p\tseconds\t")
  assert(body)
  f.files[f.path]=characterBytes(1,body)
  local h=f:new(); assert(h:start("Alpha"))
  eq(h:snapshot().lifetime.seconds,5);eq(h:snapshot().practice.lifetime.seconds,0)
  eq(h:snapshot().practice.lifetime.healSeconds,0)
  f.t=115;observe(h,12,23);observe(h,10,20);assert(h:stop())
  assert(f.files[f.path]:match("^DGHUD%-Character%-5\t"))
  local b=f:new();assert(b:start("Alpha"));local x=b:snapshot()
  eq(x.lifetime.seconds,15);eq(x.lifetime.skill_gains,1)
  eq(x.practice.lifetime.seconds,10);eq(x.practice.lifetime.uses["First Aid"],3)
end)

test("damage, defense and treatment history survives restart, opt-out, handoff and a new login",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onLine("Your torso takes 9 points of slash damage!")
  h:onLine("The attack is a strong blow to the torso, but is totally deflected by your wooden shield!")
  h:onLine("The swing is a decent blow to the left arm, but is barely parried by your bone shield!")
  h:onLine("Your natural protection absorbs a bit of the damage.")
  h:onLine("You tend your wounds.");h:onLine("q c");h:onLine("You feel a little better.")
  h:onLine("You tend your wounds.");h:onLine("More bandages down the drain...")
  h:onLine("You are healed and restored to full vitality!")
  h:onLine("You heal Example for 8 hit points.")
  h:onLine("You are healed for 90000000000000 HP.")
  f.t=160;assert(h:restartPractice())
  h:onLine("Your left leg takes 5 points of impact damage!")
  local p=h:snapshot().practice
  eq(p.session.takenDamage,14);eq(p.session.takenPeak,9);eq(p.session.takenAmounts,2)
  eq(p.interval.takenPeak,5);eq(p.interval.takenAmounts,1);eq(p.interval.aidAttempts,0)
  eq(p.session.shieldFull,1);eq(p.session.shieldPartial,1);eq(p.session.absorbedPartial,1)
  eq(p.session.aidSuccess,1);eq(p.session.aidFailures,1);eq(p.session.aidAttempts,2)
  eq(p.session.restored,1);eq(p.session.healingDone,8);eq(p.session.healingReceived,0)
  eq(p.session.detailSeconds,60);eq(p.lifetime.locations.torso,9)
  p.session.locations.torso=777;eq(h:snapshot().practice.session.locations.torso,9)
  local t=h:handoff();assert(h:stop())
  local j=f:new(t);assert(j:start("Alpha"));eq(j:snapshot().practice.interval.takenPeak,5)
  assert(j:checkpoint());assert(j:setEnabled(false))
  j:onLine("Your torso takes 12 points of impact damage!")
  assert(j:setEnabled(true));assert(j:stop())
  assert(not f.files[f.path]:find("Example",1,true))
  local k=f:new();assert(k:start("Alpha"));local v=k:snapshot().practice
  eq(v.lifetime.takenPeak,9);eq(v.lifetime.shieldPartial,1);eq(v.lifetime.aidFailures,1)
  eq(v.lifetime.types.slash,9);eq(v.lifetime.types.impact,5);eq(v.lifetime.locations["left leg"],5)
  eq(v.session.takenDamage,0);eq(v.interval.aidSuccess,0)
end)

test("v0.4.11 character data carries into expanded insights without inventing past maximum hits",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onLine("Your torso takes 9 points of slash damage!")
  observe(h,50,20);observe(h,48,16);f.t=120;assert(h:stop())
  -- Recreate the v2 practice fields and skill uses.
  local _,endAt=f.files[f.path]:find("p\ttakenAmounts\t1\n")
  local body=f.files[f.path]:match("^[^\n]+\n(.-)p\tdetailSeconds\t")..f.files[f.path]:sub(endAt+1):match("(u\t.*)$")
  f.files[f.path]=characterBytes(2,body)
  local j=f:new();assert(j:start("Alpha"))
  eq(j:snapshot().practice.lifetime.healSeconds,0);f.t=125
  local p=j:snapshot().practice.lifetime
  eq(p.takenDamage,9);eq(p.takenPeaks,0);eq(p.uses["First Aid"],4)
  eq(p.seconds,25);eq(p.detailSeconds,5)
  j:onLine("Your torso takes 5 points of slash damage!");assert(j:stop())
  assert(f.files[f.path]:match("^DGHUD%-Character%-5\t"))
  local k=f:new();assert(k:start("Alpha"));local totals=k:snapshot().practice.lifetime
  eq(totals.takenDamage,14);eq(totals.takenPeak,5);eq(totals.locations.torso,5)
end)

local healing={
  healSeconds=45,handsAttempts=9,handsSuccess=7,handsFailures=2,
  aidSamples=2,aidTotal=18,aidMin=7,aidMax=11,aidCapped=1,aidCappedHP=3,aidWounds=4,
  handsSamples=3,handsTotal=42,handsMin=10,handsMax=17,handsCapped=2,handsCappedHP=6,handsWounds=5,
}

test("v4 round trips separate First Aid and Lay Hands aggregates without raw HP or events",function()
  local f=fixture();local store=Storage.new({fs=f})
  local data=Storage.empty();local p=data.practice
  local exported={}
  for _,key in ipairs(Storage.practiceFields) do
    assert(not exported[key]);exported[key]=true
  end
  for key,value in pairs(healing) do
    assert(exported[key],key);eq(p[key],0);p[key]=value
  end
  p.seconds,p.detailSeconds=120,85
  p.aidAttempts,p.aidSuccess,p.aidFailures=6,4,2
  p.rawHP,p.events=87654321,{"private event"}
  local bytes=assert(store:save("alpha",data,false))
  assert(bytes:match("^DGHUD%-Character%-5\t"))
  assert(not bytes:find("87654321",1,true) and not bytes:find("private event",1,true))
  local saved,expected=store:load("alpha");eq(expected,bytes)
  local copy=Storage.practice(saved.practice)
  for key,value in pairs(healing) do eq(saved.practice[key],value);eq(copy[key],value) end
  eq(copy.detailSeconds,85);eq(copy.aidAttempts,6);eq(copy.aidSuccess,4);eq(copy.aidFailures,2)
  eq(store:save("alpha",saved,expected),bytes)
end)

test("v3 retains existing treatment, combat, rooms and skills and starts healing measurements at zero",function()
  local f=fixture();local store=Storage.new({fs=f})
  -- Captured from the v3 writer so the old field names and order are independent of v4.
  local old="DGHUD-Character-3\t16b7ce67\nseconds\t320\nvisits\t1\nunique_rooms\t1\nskill_gains\t1\n"..
    "train_ready\t0\nattribute_gains\t0\nfatigue_gains\t0\ndeaths\t0\nknockouts\t0\nfumbles\t0\nkills\t0\n"..
    "skills\tFirst Aid\t1\nr\t91\np\tseconds\t220\np\thits\t0\np\tmisses\t0\np\tdamage\t0\n"..
    "p\tdamagingHits\t0\np\tfumbles\t0\np\ttakenHits\t1\np\ttakenMisses\t0\np\ttakenDamage\t9\n"..
    "p\ttakenAmounts\t1\np\tdetailSeconds\t120\np\tpeakDamage\t0\np\ttakenPeak\t9\np\tpeaks\t0\n"..
    "p\ttakenPeaks\t1\np\ttakenFumbles\t0\np\tshieldFull\t0\np\tshieldPartial\t0\np\tabsorbedFull\t0\n"..
    "p\tabsorbedPartial\t0\np\taidAttempts\t7\np\taidSuccess\t5\np\taidFailures\t2\np\trestored\t1\n"..
    "p\thealingDone\t25\np\thealingReceived\t13\np\tdoneAmounts\t3\np\treceivedAmounts\t2\n"..
    "locations\ttorso\t9\ntypes\tslash\t9\nu\tFirst Aid\t10\n"
  f.modes[f.base]="directory";f.files[f.path]=old
  local data,expected=store:load("alpha");eq(expected,old);eq(f.writes,0)
  for key in pairs(healing) do eq(data.practice[key],0) end
  local bytes=assert(store:save("alpha",data,expected))
  assert(bytes:match("^DGHUD%-Character%-5\t"))
  local saved=assert(store:load("alpha"));local p=saved.practice
  eq(saved.seconds,320);eq(saved.visited[91],true);eq(saved.skills["First Aid"],1)
  eq(p.seconds,220);eq(p.detailSeconds,120);eq(p.uses["First Aid"],10)
  eq(p.aidAttempts,7);eq(p.aidSuccess,5);eq(p.aidFailures,2)
  eq(p.healingDone,25);eq(p.healingReceived,13);eq(p.locations.torso,9);eq(p.types.slash,9)
  for key in pairs(healing) do eq(p[key],0) end
end)

test("healing fields require bounded integers and the exact checksummed schema for each version",function()
  local f=fixture();local store=Storage.new({fs=f})
  local data=Storage.empty()
  data.practice.aidMin=-1/math.huge -- Lua 5.1 prints signed zero as "-0".
  local bytes=assert(store:save("alpha",data,false))
  eq(assert(store:load("alpha")).practice.aidMin,0)
  for _,bad in ipairs({-1,1.5,"1",false,math.huge,0/0,1000000000000}) do
    data.practice.handsCappedHP=bad
    eq(store:save("alpha",data,bytes),nil)
  end
  data.practice.handsCappedHP=nil
  eq(store:save("alpha",data,bytes),nil);eq(f.files[f.path],bytes);eq(f.writes,1)
  local body=bytes:match("^[^\n]+\n(.*)$")
  for _,invalid in ipairs({
    characterBytes(3,body),characterBytes(4,body),characterBytes(6,body),
    characterBytes(5,body:gsub("p\taidMin\t0\n","")),
    characterBytes(5,body:gsub("p\taidMin\t0\n","%0%0")),
    characterBytes(5,body:gsub("p\taidMin\t0\n","p\taidMin\t00\n")),
    characterBytes(5,body:gsub("p\taidMin\t0\n","p\taidMin\t1000000000000\n")),
    characterBytes(5,body:gsub("p\taidMin\t0\n","p\trawHP\t0\n")),
    characterBytes(5,body:gsub("p\taidMin\t0\np\taidMax\t0\n","p\taidMax\t0\np\taidMin\t0\n")),
  }) do
    f.files[f.path]=invalid
    eq(store:load("alpha"),nil);eq(f.files[f.path],invalid)
  end
end)

test("measured heals persist per character and unconfirmed HP never crosses an update or privacy boundary",function()
  local f=fixture()
  local h=f:new();assert(h:start("Alpha"))
  local function hp(n) h:onVitals({hp=n,hp_max=213}) end
  local function aid(before,after)
    hp(before)
    h:onLine("You tend your wounds.")
    h:onLine("You feel a little better.")
    hp(after)
    f.t=f.t+4
    h:tickHealing()
  end
  aid(155,168);aid(168,176)
  h:onLine("You place your hands upon your chest and pray for a moment.")
  h:onLine("You feel the healing power of your deity channel through you!")
  h:onLine("You suddenly feel better.");hp(194)
  h:onLine("A slash across your torso is healed.")
  f.t=f.t+4
  assert(h:checkpoint())
  h:onLine("You tend your wounds.");h:onLine("You feel a little better.")
  local token=h:handoff();assert(h:stop())
  h=f:new(token);assert(h:start("Alpha"));hp(201);f.t=f.t+4
  local p=h:snapshot().practice
  eq(p.interval.aidSamples,2);eq(p.session.aidTotal,21)
  eq(p.lifetime.handsTotal,18);eq(p.lifetime.handsWounds,1)
  assert(h:setEnabled(false));aid(201,213);assert(h:setEnabled(true))
  eq(h:snapshot().practice.session.aidCappedHP,12)
  eq(h:snapshot().practice.lifetime.aidCappedHP,0)
  assert(h:stop())
  h=f:new();assert(h:start("Alpha"))
  p=h:snapshot().practice
  eq(p.lifetime.aidSamples,2);eq(p.lifetime.aidMin,8);eq(p.lifetime.aidMax,13)
  eq(p.lifetime.handsSamples,1);eq(p.lifetime.handsMin,18);eq(p.lifetime.handsMax,18)
  -- Turning history off retains the last saved checkpoint without a final write.
  eq(p.lifetime.healSeconds,12);eq(p.session.handsSamples,0)
  assert(h:start("Beta"));eq(h:snapshot().practice.lifetime.aidSamples,0)
end)

test("dashboard splits midnight, compares adjacent weeks and retains records beyond the rolling window",function()
  local f=fixture()
  local midnight=os.time({year=2026,month=12,day=22,hour=0,min=0,sec=0})
  f.t=midnight-30
  local h=f:new();assert(h:start("Alpha"))
  h:onLine("You have killed the 2nd ork!")
  h:onLine("You claw at the practice target!")
  h:onLine("The attack is a good slash to the torso for 11 damage.")
  h:onLine("You heal yourself for 6 hit points.")
  observe(h,20,40)
  f.t=midnight+12;observe(h,17,38)
  local d=h:snapshot().dashboard
  eq(d.today.seconds,12);eq(d.yesterday.seconds,30);eq(d.session.seconds,42)
  eq(d.today.uses,5);eq(d.yesterday.kills,1);eq(d.yesterday.damage,11)
  eq(d.yesterday.healing,6);eq(d.session.healing,6);eq(d.week.hits,1)
  d.today.uses=999;eq(h:snapshot().dashboard.today.uses,5)
  assert(h:stop())
  f.t=midnight+7*86400;h=f:new();assert(h:start("Alpha"))
  d=h:snapshot().dashboard
  eq(d.priorWeek.uses,5);eq(d.week.uses,0);eq(d.session.seconds,0)
  eq(d.lifetime.seconds,42);eq(d.records.hits,1);eq(d.records.seconds,30)
  assert(h:stop());f.t=midnight+22*86400
  h=f:new();assert(h:start("Alpha"));h:onLine("You have slain the 1st rat!")
  d=h:snapshot().dashboard
  eq(d.priorWeek.uses,0);eq(d.today.kills,1);eq(d.lifetime.kills,2)
  eq(d.records.uses,5);eq(d.records.kills,1)
  assert(h:setEnabled(false));eq(h:snapshot().dashboard.lifetime,nil)
  assert(h:start("Beta"));eq(h:snapshot().dashboard.session.kills,0)
end)

test("v4 data opens with no invented days, then upgrades with efficiency and valid history",function()
  local f=fixture(); local store=Storage.new({fs=f})
  local d=Storage.empty()
  d.seconds=999; d.practice.handsSamples=2; d.practice.handsTotal=12
  local v5=assert(store:save("alpha",d,false))
  local old=characterBytes(4,v5:match("^[^\n]+\n(.-)p\tclosing\t"))
  f.files[f.path]=old
  local h=f:new();assert(h:start("Alpha"))
  eq(h:snapshot().dashboard.today.seconds,0)
  eq(h:snapshot().practice.lifetime.handsTotal,12)
  f.t=f.t+30
  for _,line in ipairs({"You must move closer to your opponent's rank to engage in combat.",
    "You must retreat to that target.","\7 ** Warning: Current fatigue below 10%!",
    "You try, but find you don't have enough energy to do that!",'Someone says, "You must retreat to that target."',
    "The shot fumbles!"}) do h:onLine(line) end
  assert(h:stop());h=f:new();assert(h:start("Alpha"))
  local s=h:snapshot()
  eq(s.lifetime.fumbles,1);eq(s.dashboard.lifetime.seconds,1029)
  eq(s.dashboard.week.seconds,30)
  local p=s.practice.lifetime
  eq(p.closing,1);eq(p.retreats,1);eq(p.lowFatigue,1);eq(p.noEnergy,1);eq(p.efficiencySeconds,30)
end)

test("training pins are per character and stale or reset practice never predicts a finish",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function list(t,n,l)
    f.t=t
    h:onSkills({{name="Swimming",level=l or 3,remain=n},{name="Clawing",level=4,remain=7}})
    return h:snapshot().training.rows[1]
  end
  eq(list(100,30).name,"Clawing")
  assert(h:pin("Swimming"));eq(h:pin("Fake"),nil)
  eq(list(130,28).minutes,nil)
  local row=list(160,26)
  eq(row.name,"Swimming");eq(row.pinned,true);eq(row.rate,240);eq(row.minutes,7)
  f.t=275;eq(h:snapshot().training.rows[1].rate,nil)
  eq(list(280,24).minutes,nil)
  eq(list(310,200,4).minutes,nil);eq(list(340,199,4).minutes,nil)
  assert(h:restartPractice());eq(#h:snapshot().training.rows,0)
  eq(list(360,0,4).minutes,nil)
  assert(h:stop());h=f:new();assert(h:start("Alpha"));eq(list(400,10).pinned,true)
  assert(h:start("Beta"));eq(list(430,10).pinned,false)
end)

test("finish saves a closed hunt once, keeps active data on write errors and isolates characters",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onRoom({num=99,name="North Hill"}); assert(h:controlHunt("on"))
  h:onLine("You have slain the 3rd ork!");h:onLine("You pick up 40 silver coins.")
  h.run.hunt:transaction("sell",0,8);h.run.hunt:transaction("buy",0,12)
  f.t=220;f.fault="open";eq(h:controlHunt("finish"),nil)
  eq(h:snapshot().hunt.running,true);eq(h:snapshot().hunt.kills,1)
  f.fault=nil;assert(h:controlHunt("finish"));eq(h:controlHunt("finish"),nil)
  local d=h:snapshot();eq(d.hunt.running,false);eq(d.hunt.kills,0)
  local e=d.hunt_history.entries[1];eq(e.startName,"North Hill");eq(e.kills,1);eq(e.net,36)
  e.kills=9;eq(h:snapshot().hunt_history.entries[1].kills,1)
  assert(h:start("Beta"));eq(#h:snapshot().hunt_history.entries,0)
  assert(h:start("Alpha"));eq(#h:snapshot().hunt_history.entries,1)
  assert(h:controlHunt("clear"));eq(#h:snapshot().hunt_history.entries,0)
  assert(h:controlHunt("on"));f.t=225;assert(h:setEnabled(false))
  eq(h:controlHunt("finish"),nil);eq(h:snapshot().hunt.running,true)
end)

local function accepted(name)
  return "There you are given advanced instruction in the "..name.." skill until your return."
end
local intellect="Your intelligence has increased!"

test("Gains keeps one dated row per raise, including repeated Intelligence across training sessions",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  local cases={{"Channeling",2},{"Identify Magick",1},{"Channeling",3}}
  for i,case in ipairs(cases) do
    local name,level=case[1],case[2]
    f.t=100+(i-1)*130*86400
    h:onSkills({{name=name,level=level,remain=0}})
    h:onLine(">train raise 9"); h:onLine("We do not offer that skill here.")
    h:onLine("[DGHUD Quick Commands] trainall finished.")
    h:onLine("\27[32m"..accepted(name).."\27[0m")
    h:onLine(""); assert(h:onLine(fatigue)); h:onLine("")
    assert(h:onLine(intellect));eq(h:onLine(intellect),false)
    local before=h:snapshot().session.raises[1]
    eq(before.stat,"Intelligence"); eq(before.skill,name); eq(before.from,level)
    eq(before.to,nil);eq(before.time,f.t)
    h:onSkills({{name=name,level=level+1,remain=200}})
    local report=h:snapshot()
    eq(report.skill_changes[1].from,level);eq(report.skill_changes[1].to,level+1)
    eq(report.session.raises[1].to,level+1)
    eq(report.lifetime.raises[i].to,level+1)
    report.lifetime.raises[i].skill="Changed"
    assert(h:stop()); h=f:new(); assert(h:start("Alpha"))
  end
  local data=h:snapshot()
  eq(#data.session.raises,0);eq(#data.lifetime.raises,3)
  eq(data.lifetime.attributes.Intelligence,3);eq(data.lifetime.attribute_gains,3)
  for i,v in ipairs(data.lifetime.raises) do
    eq(v.skill,cases[i][1]);eq(v.from,cases[i][2]);eq(v.to,v.from+1)
    eq(v.time,100+(i-1)*130*86400)
  end
end)

test("Gains scopes training to the trainer response, preserving distinct manual dexterity gains",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  h:onSkills({{name="Piercing",level=1,remain=0},{name="First Aid",level=3,remain=0}})
  h:onLine(accepted("Pole Weapons"))
  assert(h:onLine("Your manual dexterity has increased!"))
  assert(h:onLine("Your dexterity has increased!"))
  h:onLine(accepted("First Aid"))
  assert(h:onLine("Your manual dexterity has increased!"))
  h:onSkills({{name="Piercing Weapons",level=2,remain=200},{name="First Aid",level=4,remain=200}})
  local s=h:snapshot().session
  eq(s.attributes["Manual Dexterity"],2);eq(s.attributes.Dexterity,1)
  eq(s.raises[1].skill,"Piercing Weapons");eq(s.raises[1].from,1);eq(s.raises[1].to,2)
  eq(s.raises[2].skill,"Piercing Weapons");eq(s.raises[3].skill,"First Aid");eq(s.raises[3].to,4)
  assert(h:stop());assert(h:start("Alpha"));eq(h:snapshot().lifetime.raises[3].stat,"Manual Dexterity")
end)

test("Gains never guesses a skill from a request, chat, stale instruction or unrelated result",function()
  local f=fixture(); local h=f:new(); assert(h:start("Alpha"))
  for _,line in ipairs({"We do not offer that skill here.",">",">train raise 41",ready,gain,
    "You cannot do that while in combat!",'Observer says, "'..accepted("First Aid")..'"',
    "You step forward and speak with a trainer..."}) do
    h:onLine(accepted("Clawing"));h:onLine(line)
    assert(h:onLine(intellect))
    local rows=h:snapshot().session.raises
    eq(rows[#rows].skill,nil)
  end
  h:onLine(accepted("Biting"));f.t=f.t+5;assert(h:onLine(intellect))
  h:onSkills({{name="Biting",level=4,remain=300}})
  assert(h:stop());assert(h:start("Alpha"))
  for _,row in ipairs(h:snapshot().lifetime.raises) do
    eq(row.skill,nil);eq(row.from,nil);eq(row.to,nil)
  end
end)

test("Gains confirms a level after training logout only on the right character and never revises it",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function list(level) h:onSkills({{name="Thrown",level=level,remain=0}}) end
  list(6);h:onLine(accepted("Thrown Weapons"));assert(h:onLine("Your constitution has increased!"))
  assert(h:stop());assert(h:start("Beta")); list(4);eq(#h:snapshot().lifetime.raises,0)
  f.t=f.t+3600;assert(h:start("Alpha")); list(7);list(8)
  local row=h:snapshot().lifetime.raises[1];eq(row.from,6);eq(row.to,7)
  assert(h:stop());assert(h:start("Alpha"));eq(h:snapshot().lifetime.raises[1].to,7)
end)

test("Gains respects missing levels, repeated training and conflicting reports",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function sheet(n) h:onSkills({{name="Spellcasting",level=n,remain=100}}) end
  local function raise() h:onLine(accepted("Spellcasting"));assert(h:onLine(intellect)) end
  raise();sheet(2)
  raise();raise();sheet(4)
  raise();sheet(6)
  raise();f.t=f.t+90000;sheet(7)
  local r=h:snapshot().session.raises
  eq(r[1].from,nil);eq(r[1].to,2)
  eq(r[2].from,2);eq(r[2].to,nil)
  eq(r[3].from,nil);eq(r[3].to,4)
  eq(r[4].from,4);eq(r[4].to,nil)
  eq(r[5].from,6);eq(r[5].to,nil)
end)

test("Gains respects handoff and history opt-out with no backfill or double count",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onSkills({{name="Biting",level=2,remain=0}})
  h:onLine(accepted("Biting"));assert(h:onLine(intellect))
  local b=f:new(h:handoff());assert(b:start("Alpha"))
  b:onSkills({{name="Biting",level=3,remain=150}});eq(b:snapshot().session.raises[1].to,3)
  assert(b:checkpoint());assert(b:setEnabled(false));local writes=f.writes
  b:onLine(accepted("First Aid"));assert(b:onLine(intellect));assert(b:checkpoint())
  eq(f.writes,writes);eq(b:snapshot().session.raises[2].sessionOnly,true)
  assert(b:setEnabled(true));eq(#b:snapshot().session.raises,2);eq(#b:snapshot().lifetime.raises,1)
  assert(b:stop());assert(b:start("Alpha"));eq(#b:snapshot().lifetime.raises,1)
  eq(b:snapshot().lifetime.raises[1].skill,"Biting")
end)

test("Gains upgrades aggregate-only history without inventing details and rejects invalid saved rows",function()
  local f=fixture();local store=Storage.new({fs=f})
  local data=Storage.empty();data.attribute_gains=3;data.attributes.Intelligence=3
  local old=assert(store:save("alpha",data,false));assert(old:match("^DGHUD%-Character%-5"))
  local h=f:new();assert(h:start("Alpha"));eq(#h:snapshot().lifetime.raises,0)
  h:onLine(accepted("Channeling"));assert(h:onLine(intellect));assert(h:stop())
  local saved,bytes=store:load("alpha");eq(saved.attribute_gains,4);eq(#saved.raises,1)
  assert(bytes:match("^DGHUD%-Character%-6"));assert(not bytes:find("advanced instruction",1,true))
  local body=bytes:match("^[^\n]+\n(.*)$")
  for _,invalid in ipairs({"Bogus","../folder","<b>","a\tb"}) do
    local tampered=invalid=="Bogus" and body:gsub("a\tIntelligence","a\tBogus") or body:gsub("Channeling",invalid)
    f.files[f.path]=characterBytes(6,tampered)
    eq(store:load("alpha"),nil)
  end
  f.files[f.path]=bytes
  saved.raises[1].from=1;saved.raises[1].to=3;saved.raises[1].awaiting=nil
  eq(store:save("alpha",saved,bytes),nil);eq(f.files[f.path],bytes)
end)

-- Fake both the scheduler and the read-only active log. Neither a preview nor
-- an interrupted import may change the last valid character history.
local function importFixture()
  local f=fixture()
  f.log=f.home.."/log"
  f.modes[f.log]="directory"
  f.paths={".","..","errors.txt","../2026-10-10#00-00-00.txt","2026-12-31#25-90-00.txt"}
  f.n=0;f.closes=0
  f.t=os.time({year=2026,month=10,day=3,hour=13,min=0,sec=0})
  function f:add(name,body)
    self.paths[#self.paths+1]=name
    self.files[self.log.."/"..name]=body
  end
  function f.dir(dir)
    eq(dir,f.log)
    local i=0
    return function() i=i+1;return f.paths[i] end
  end
  local original=f.open
  function f.open(path,m)
    if path:sub(1,#f.log+1)~=f.log.."/" then return original(path,m) end
    eq(m,"rb")
    local data=assert(f.files[path])
    f.n=f.n+1
    local cursor=1
    return {
      read=function(_,length)
        if f.badRead then error(path) end
        local chunk=data:sub(cursor,cursor+length-1)
        cursor=cursor+#chunk
        return chunk
      end,
      close=function() f.closes=f.closes+1 end,
    }
  end
  function f:schedule(_,fn) assert(not self.next);self.next=fn;return 23 end
  function f:cancelTimer(id) eq(id,23);self.next=nil end
  function f:finish()
    local calls=0
    while self.next do
      local fn=self.next;self.next=nil;fn()
      calls=calls+1;assert(calls<500)
    end
  end
  local h=Insights.new({fs=f,adapter=f,clock=function() return f.t end})
  return f,h
end

local filename="2026-10-03#12-00-00.txt"
local function logged(name,skill)
  return table.concat({"Welcome to Dragon's Gate, "..name.."!",">skill",
    "Skill                     Remain Level","*"..skill.."    0    2","",">train raise 41",
    accepted(skill),"",fatigue,"",intellect,"",">skill","Skill                     Remain Level",
    " "..skill.."    290    3","",">",""},"\r\n")
end

test("stat import previews only the active character, fills old totals and rescans without duplicating",function()
  local f,h=importFixture()
  local old=Storage.empty()
  old.attributes.Intelligence=1;old.attribute_gains=1
  local bytes=assert(h.store:save("alpha",old,false))
  assert(h:start("Alpha"))
  f:add("2026-10-01#12-00-00.txt",logged("Alpha","Identify Magick"))
  f:add(filename,logged("Other","Hiding")..logged("Alpha","Channeling"))
  assert(h:statImport("scan"))
  eq(h:snapshot().stat_import.state,"scanning");eq(h:statImport("apply"),nil)
  f:finish()
  local report=h:snapshot().stat_import
  eq(report.state,"preview");eq(report.files,2);eq(report.added,1);eq(report.matched,1)
  eq(report.rows[1].skill,"Channeling");eq(report.rows[1].action,"Fill")
  eq(report.rows[2].skill,"Identify Magick");eq(report.rows[2].action,"Add")
  eq(f.files[f.path],bytes);eq(h:snapshot().lifetime.attribute_gains,1)
  report.rows[1].skill="Other"
  assert(h:statImport("apply"));eq(h:statImport("apply"),nil)
  local s=h:snapshot();eq(s.lifetime.attribute_gains,2);eq(s.session.attribute_gains,0)
  eq(s.lifetime.raises[2].skill,"Channeling");eq(s.lifetime.raises[2].from,2);eq(s.lifetime.raises[2].to,3)
  eq(s.stat_progress.scope,"Lifetime");eq(s.stat_progress.groups[1].unknown,0)
  assert(not f.files[f.path]:find("Welcome",1,true))
  assert(h:stop());assert(h:start("Alpha"))
  assert(h:statImport("scan"));f:finish();report=h:snapshot().stat_import
  eq(#report.rows,0);eq(report.skipped,2);eq(report.added,0);eq(h:statImport("apply"),nil)
  eq(h:snapshot().lifetime.attributes.Intelligence,2)
end)

test("stat import respects recorded live gains and separate repeated occurrences",function()
  local f,h=importFixture();assert(h:start("Alpha"))
  h:onLine(accepted("Channeling"));assert(h:onLine(intellect))
  f:add(filename,logged("Alpha","Channeling")..logged("Alpha","Channeling"))
  assert(h:statImport("scan"));f:finish()
  local r=h:snapshot().stat_import
  eq(r.skipped,1);eq(r.added,1)
  assert(h:statImport("apply"));assert(h:statImport("scan"));f:finish()
  eq(h:snapshot().stat_import.skipped,2);eq(h:snapshot().stat_import.added,0)
  eq(h:snapshot().session.attributes.Intelligence,1)
  eq(h:snapshot().lifetime.attributes.Intelligence,2)
end)

test("stat import cancels open files, stale callbacks and previews across characters, privacy and updates",function()
  local f,h=importFixture();f:add(filename,logged("Alpha","Channeling"))
  eq(h:statImport("scan"),nil)
  assert(h:start("Alpha"));assert(h:statImport("scan"));local late=f.next
  assert(h:statImport("cancel"));late();eq(f.n,f.closes);eq(f.next,nil)
  assert(h:statImport("scan"));assert(h:start("Beta"));eq(f.n,f.closes)
  eq(h:statImport("apply"),nil);eq(f.next,nil)
  assert(h:start("Alpha"));assert(h:statImport("scan"));f:finish()
  assert(h:setEnabled(false));eq(h:statImport("apply"),nil);eq(h:statImport("scan"),nil)
  eq(h:snapshot().stat_progress.scope,"Session")
  assert(h:setEnabled(true));assert(h:statImport("scan"));assert(h:handoff())
  eq(f.n,f.closes);eq(f.next,nil);eq(f.files[f.path],nil)
end)

test("stat import refuses unsafe files, wrong profiles, corrupt input and stale previews",function()
  local f,h=importFixture();assert(h:start("Alpha"));f:add(filename,logged("Alpha","Channeling"))
  local path=f.log.."/"..filename
  f.modes[path]="link";assert(h:statImport("scan"));f:finish()
  eq(h:snapshot().stat_import.state,"error");eq(f.n,0)
  f.modes[path]=nil;f.links[path]=2;assert(h:statImport("scan"));f:finish();eq(f.n,0)
  f.links[path]=1;f.modes[f.log]="link";eq(h:statImport("scan"),nil);eq(f.n,0)
  f.modes[f.log]="directory";f.badRead=true;eq(h:statImport("scan"),nil)
  eq(f.n,f.closes);assert(not h:snapshot().stat_import.message:find(f.home,1,true))
  f.badRead=false;assert(h:statImport("scan"));f:finish()
  h:onLine(accepted("Channeling"));assert(h:onLine(intellect))
  eq(h:statImport("apply"),nil);eq(h:snapshot().lifetime.attribute_gains,1)
  f.home=f.home.."Other";eq(h:statImport("scan"),nil)
end)

test("stat import preserves memory and disk if saving fails and continues after long lines",function()
  local f,h=importFixture();assert(h:start("Alpha"))
  f:add(filename,string.rep("a",70000).."\n"..logged("Alpha","Channeling"))
  assert(h:statImport("scan"));f:finish()
  eq(h:snapshot().stat_import.added,1)
  f.fault="install";eq(h:statImport("apply"),nil)
  eq(f.files[f.path],nil);eq(h:snapshot().lifetime.attribute_gains,0)
  eq(h:snapshot().stat_import.state,"error")
  f.fault=nil;assert(h:statImport("scan"));f:finish();assert(h:statImport("apply"))
  eq(h:snapshot().lifetime.attribute_gains,1)
end)

test("stat progress ranks actual contributions, keeps ties, aliases and counts missing data separately",function()
  local t=Storage.empty()
  t.attributes.Dexterity=14;t.attributes.Will=1
  for _,name in ipairs({"Piercing","Pole Weapons","Piercing Weapons","Piercing","Piercing","Piercing",
    "Hiding","Hiding","Hiding","Hiding","Hiding","Hiding","Stealth"}) do
    t.raises[#t.raises+1]={stat="Dexterity",skill=name}
  end
  local summary=require("stat_progress").report(t,true)
  local g=summary.groups[1]
  eq(g.total,14);eq(g.unknown,1);eq(summary.groups[2].unknown,1)
  eq(g.skills[1].name,"Hiding");eq(g.skills[2].name,"Piercing Weapons");eq(g.skills[2].count,6)
  eq(g.skills[1].recommended,true);eq(g.skills[2].recommended,true)
  eq(g.skills[1].confidence,"Strong");eq(g.skills[3].confidence,"Limited");eq(g.skills[3].recommended,false)
  for i=1,2 do t.raises[#t.raises+1]={stat="Dexterity",skill="Stealth"} end
  t.attributes.Dexterity=16
  eq(require("stat_progress").report(t,false).groups[1].skills[3].confidence,"Moderate")
end)

test("a second copy of the same log is ignored while distinct events in one log stay distinct",function()
  local f,h=importFixture();assert(h:start("Alpha"))
  local body=logged("Alpha","Channeling")
  f:add(filename,body)
  f:add("2026-10-04#12-00-00.txt",body)
  f:add("2026-10-05#12-00-00.txt",logged("Alpha","Disarming").."   ")
  assert(h:statImport("scan"));f:finish()
  local preview=h:snapshot().stat_import
  eq(preview.skipped,1);eq(preview.added,2);eq(f.n,f.closes)
  assert(h:statImport("apply"))
  eq(h:snapshot().lifetime.attribute_gains,2)
end)

test("repeat scan fills a new level from a growing personal log without adding another raise",function()
  local f,h=importFixture(); assert(h:start("Alpha"))
  local body=logged("Alpha","Channeling")
  f:add(filename,body:match("^(.-has increased!%s+)"))
  assert(h:statImport("scan"));f:finish();assert(h:statImport("apply"))
  eq(h:snapshot().lifetime.raises[1].from,2);eq(h:snapshot().lifetime.raises[1].to,nil)
  f.files[f.log.."/"..filename]=body
  assert(h:statImport("scan"));f:finish()
  local preview=h:snapshot().stat_import
  eq(preview.added,0);eq(preview.matched,1);eq(preview.rows[1].to,3)
  assert(h:statImport("apply"));assert(h:stop());assert(h:start("Alpha"))
  local data=h:snapshot().lifetime
  eq(data.attribute_gains,1);eq(data.raises[1].to,3)
  assert(h:statImport("scan"));f:finish()
  eq(#h:snapshot().stat_import.rows,0)
end)

test("log import preserves conflicting live levels",function()
  local f,h=importFixture();assert(h:start("Alpha"))
  h:onSkills({{name="Channeling",level=5,remain=0}})
  h:onLine(accepted("Channeling"));assert(h:onLine(intellect))
  f:add(filename,logged("Alpha","Channeling"))
  assert(h:statImport("scan"));f:finish()
  eq(h:snapshot().stat_import.skipped,1);eq(#h:snapshot().stat_import.rows,0)
  eq(h:snapshot().lifetime.raises[1].from,5);eq(h:snapshot().lifetime.raises[1].to,nil)
end)

test("wound locations respect reset, character boundary and snapshot isolation",function()
  local f=fixture()
  local h=f:new()
  assert(h:start("Alpha"))
  h:onLine("You tend your wounds.")
  h:onLine("You feel a little better.")
  h:onLine("The slash across your torso is healed.")
  local detail=h:snapshot().recent_heals.parts
  eq(detail.session.torso.aid,1);eq(detail.interval.torso.aid,1)
  detail.session.torso.aid=5
  assert(h:restartPractice())
  detail=h:snapshot().recent_heals.parts
  eq(detail.session.torso.aid,1);eq(detail.interval.torso,nil)
  h:stop()
  assert(h:start("Beta"));eq(h:snapshot().recent_heals.parts.session,nil)
end)

test("practice saves use confirmed payments and defenses, with independent reset and character history",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  assert(not h:practiceAction("practice_save","session"))
  h:onInventory({{section="equipped",location="shield arm",name="A light leather buckler"},
    {section="equipped",location="body armor",name="A leather mail"}})
  h:onLine("The swing is a well-delivered blow to the right leg, but is totally deflected by your light leather buckler!")
  h:onLine("The swing is a good blow to the left leg, but is almost completely blocked by your light leather buckler!")
  h:onLine("The swing is a good blow to the left leg, but is barely parried by your light leather buckler!")
  h:onLine("The swing is a decent blow to the right leg, but is partially stopped by your light leather buckler!")
  h:onLine("The swing is a decent blow to the right leg, but is partially stopped by your steel sword!")
  h:onLine("You expend 2 fatigue keeping up the righteous globe on yourself.")
  h:onLine("You expend 1 fatigue keeping up the righteous globe on yourself.")
  h:onLine("You expend 5 fatigue keeping up the dragon vigor on yourself.")
  h:onLine("You expend 4 psi points.")
  h:onLine("Someone says, \"You expend 77 fatigue keeping up the dragon vigor on yourself.\"")
  h:onLine("You tend your wounds.");h:onLine("You feel a little better.")
  f.t=115;assert(h:practiceAction("practice_save","interval"))
  local r=h:snapshot().records;local row=r.saved[1]
  eq(row.seconds,15);eq(row.upkeep,8);eq(row.shieldFull,1);eq(row.shieldPartial,3);eq(row.aidSuccess,1)
  eq(row.armor,"leather mail");eq(row.shield,"light leather buckler")
  eq(r.sessionCosts["righteous globe"].ticks,2);eq(r.intervalCosts["dragon vigor"].cost,5)
  r.saved[1].upkeep=999
  assert(h:restartPractice())
  r=h:snapshot().records
  eq(r.interval.upkeep,0);eq(next(r.intervalCosts),nil);eq(r.session.upkeep,8);eq(r.saved[1].upkeep,8)
  h:onInventory({{section="equipped",location="body armor",name="A ring mail"}})
  eq(h:snapshot().records.session.armor,"Mixed")
  assert(h:restartPractice());eq(h:snapshot().records.interval.armor,"ring mail")
  assert(h:stop());assert(h:start("Bravo"));eq(#h:snapshot().records.saved,0)
  assert(h:stop());h=f:new();assert(h:start("Alpha"))
  r=h:snapshot().records;eq(#r.saved,1);eq(r.saved[1].upkeep,8);eq(r.session.upkeep,0)
  local bytes=assert(f.files[f.base.."/practice-616c706861.tsv"])
  assert(not bytes:find("globe") and not bytes:find("tend your wounds"))
end)

test("gear history times only matching equipped slots and discards stale or ambiguous observations",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function sample(at,name,dup)
    f.t=at
    local item={section="equipped",location="body armor",name=name}
    h:onInventory({item,dup and item or nil})
  end
  sample(100,"A leather mail");sample(200,"A leather mail");sample(320,"A damaged leather mail")
  sample(360,"A damaged leather mail");sample(390,"A broken leather mail")
  sample(400,"A leather mail");sample(401,"A damaged ring mail")
  sample(702,"A broken ring mail");sample(705,"A ring mail",true);sample(706,"A damaged ring mail")
  h:onInventory({});sample(800,"A broken ring mail")
  local wear=h:snapshot().records.wear
  eq(#wear,2);eq(wear[1].from,"damaged");eq(wear[1].to,"broken");eq(wear[1].seconds,70)
  eq(wear[2].seconds,220);eq(wear[2].name,"leather mail")
  assert(h:stop());h=f:new();assert(h:start("Alpha"));eq(#h:snapshot().records.wear,2)
  sample(900,"A damaged leather mail");eq(#h:snapshot().records.wear,2)
end)

test("personal goals are per skill, respect history preferences and survive a newer level",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function level(n) h:onSkills({{name="First Aid",level=n,remain=12}}) end
  local function goal() return h:snapshot().records.goals["First Aid"] end
  local function change(action) assert(h:practiceAction(action,"First Aid")) end
  assert(not h:practiceAction("goal_up","First Aid"))
  level(4);change("goal_up");change("goal_up");eq(goal(),6)
  change("goal_down");eq(goal(),5)
  assert(h:stop());h=f:new();assert(h:start("Alpha"));eq(goal(),5)
  level(5);eq(goal(),5);change("goal_up");eq(goal(),6);change("goal_down");eq(goal(),nil)
  assert(h:setEnabled(false));change("goal_up");eq(goal(),6)
  h:onLine("You expend 1 fatigue keeping up the dragon vigor on yourself.")
  f.t=130;assert(h:practiceAction("practice_save","session"));eq(#h:snapshot().records.saved,1)
  assert(h:stop());h=f:new();assert(h:start("Alpha"));eq(goal(),nil);eq(#h:snapshot().records.saved,0)
  assert(h:setEnabled(true));eq(goal(),nil);eq(#h:snapshot().records.saved,0)
end)

test("practice saves rotate, refuse a competing writer and preserve malformed files",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onLine("You expend 1 fatigue keeping up the dragon vigor on yourself.")
  for t=101,112 do f.t=t;assert(h:practiceAction("practice_save","session")) end
  local rows=h:snapshot().records.saved
  eq(#rows,10);eq(rows[1].seconds,12);eq(rows[10].at,103)
  local path=f.base.."/practice-616c706861.tsv"
  f.files[path]="changed"
  assert(not h:practiceAction("practice_save","session"));eq(f.files[path],"changed")
  h:stop();h=f:new();assert(h:start("Alpha"));assert(h:snapshot().records.error)
  assert(not h:practiceAction("practice_save","session"));h:stop();eq(f.files[path],"changed")
end)


test("capped gains never enter HP per success or delay by skill, level or stance after restart",function()
  for _,kind in ipairs({"aid","hands"}) do
    local f=fixture();local h=f:new();assert(h:start("Alpha"))
    h:onStance("Defensive")
    h:onSkills({{name="First Aid",level=7,remain=30},{name="Channeling",level=7,remain=50}})
    h:onVitals({hp=90,hp_max=110})
    for _,n in ipairs({102,110}) do
      h:onOutgoing(kind=="aid" and "treat Alpha" or "lay hands on Alpha")
      if kind=="aid" then h:onLine("You tend your wounds.");h:onLine("You feel a little better.")
      else
        h:onLine("You place your hands upon your chest and pray for a moment.")
        h:onLine("You feel the healing power of your deity channel through you!")
        h:onLine("You suddenly feel better.")
      end
      h:onLine("[5 sec. delay]");h:onVitals({hp=n,hp_max=110});f.t=f.t+6;h:tickHealing()
    end
    local snap=h:snapshot()
    eq(snap.practice.session[kind.."Capped"],1)
    assert(h:stop()); h=f:new();assert(h:start("Alpha"))
    for _,a in ipairs({snap.outcomes.session,snap.outcomes.interval,h:snapshot().outcomes.lifetime}) do
      for _,r in ipairs({a[kind][7],a.byStance["Defensive "..kind.." 7"]}) do
        eq(r.success,2);eq(r.measured,1);eq(r.hp,12)
        eq(r.paired,1);eq(r.pairedHP,12);eq(r.pairedSeconds,5)
      end
    end
    h:stop()
  end
end)

test("level history binds results to the earlier SKILLS reading and never backfills unknown attempts",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function level(n)
    h:onSkills({{name="First Aid",level=n,remain=12},{name="Turn Undead",level=8,remain=30},
      {name="Channeling",level=10,remain=23}})
  end
  h:onLine("You tend your wounds.");h:onLine("You feel a little better.")
  f.t=f.t+7;level(7)
  h:onVitals({hp=90,hp_max=150})
  h:onLine("You tend your wounds.");level(10)
  h:onLine("You feel a little better.");h:onLine("[7 sec. delay]")
  h:onVitals({hp=104,hp_max=150});f.t=f.t+4;h:tickHealing()
  h:onLine("You tend your wounds.");h:onLine("More bandages down the drain...")
  level(15)
  h:onLine("You tend your wounds. You feel a little better.")
  h:onLine("You place your hands upon your chest and pray for a moment.")
  h:onLine("You feel the healing power of your deity channel through you!")
  h:onLine("You suddenly feel better.");h:onLine("[5 sec. delay]")
  h:onLine(accepted("First Aid"))
  h:onLine("You tend your wounds.");h:onLine("More bandages down the drain...")
  local d=h:snapshot().outcomes
  eq(d.levels.aid,nil);eq(d.levels.hands,10);eq(d.levels.turn,8)
  eq(d.session.aid[-1].attempts,2);eq(d.lifetime.aid[-1],nil)
  eq(d.session.aid[7].pairedSeconds,7);eq(d.session.aid[7].pairedHP,14)
  eq(d.session.hands[10].timed,1);eq(d.session.hands[10].seconds,5)
  assert(h:restartPractice());eq(next(h:snapshot().outcomes.interval.aid),nil)
  assert(h:stop());h=f:new();assert(h:start("Alpha"))
  d=h:snapshot().outcomes
  eq(d.lifetime.aid[7].success,1);eq(d.lifetime.aid[10].fails,1);eq(d.lifetime.aid[15].success,1)
  eq(d.lifetime.hands[10].success,1);eq(d.levels.aid,nil);eq(next(d.session.aid),nil)
  assert(h:stop());assert(h:start("Beta"));eq(next(h:snapshot().outcomes.lifetime.aid),nil)
end)

test("turn results need the matching target, allow prompt before effect, and expire",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onSkills({{name="Turn Undead",level=7,remain=12}})
  local start="You call out the name of your deity and point to the 1st skeleton!"
  local effect="The 1st skeleton is suddenly immobilized!"
  h:onLine(start);h:onLine("[5 sec. delay]");h:onLine(">");h:onLine(effect);h:onLine(effect)
  h:onLine(start);h:onLine("The 1st skeleton seems unaffected by the attempt to turn it!")
  h:onLine(start);h:onLine("The 2nd skeleton writhes in great agony and is turned to dust!");h:onLine(effect)
  h:onLine(start);f.t=107;h:onLine(effect)
  h:onLine(start);h:onLine("The 1st skeleton suddenly takes on a very wild-eyed look!")
  h:onLine(start);h:onLine("The 1st skeleton writhes in great agony and is turned to dust!")
  h:onLine("You call out the name of your deity and point to the Privatechar!")
  local d=h:snapshot().outcomes.lifetime
  local r=d.turn[7];eq(r.attempts,7);eq(r.success,3);eq(r.frozen,1);eq(r.fear,1);eq(r.dust,1);eq(r.fails,1)
  eq(d.targets.skeleton.attempts,6);eq(d.targets.other.attempts,1)
  assert(h:stop())
  for _,data in pairs(f.files) do assert(not data:lower():find("privatechar")) end
end)

test("disabled or damaged level storage cannot record or overwrite a lifetime",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function aid()
    h:onSkills({{name="First Aid",level=7,remain=5}})
    h:onLine("You tend your wounds.");h:onLine("You feel a little better.")
  end
  aid();assert(h:checkpoint())
  local path=f.base.."/"..Storage.filename("alpha","levels-")
  local bytes=assert(f.files[path]);assert(h:setEnabled(false));aid()
  eq(h:snapshot().outcomes.lifetime,nil);assert(h:stop());eq(f.files[path],bytes)
  assert(h:setEnabled(true));f.files[path]=bytes.."bad";h=f:new();assert(h:start("Alpha"))
  aid();assert(h:snapshot().outcomes.error);assert(h:stop());eq(f.files[path],bytes.."bad")
end)

test("gear damage and paid casts use observed names with unmatched costs separate",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onInventory({{section="equipped",location="body armor",name="A damaged leather mail"}})
  h:onLine("Your natural protection absorbs a bit of the damage.")
  h:onLine("Your torso takes 9 points of slash damage!")
  h:onOutgoing("invoke 2",{{number=2,name="Glow",alias="gl"}})
  h:onLine("Weaving those runes cost you 3 FPs.")
  h:onLine("Weaving those runes cost you 4 FPs.")
  local d=h:snapshot().records.details.session
  eq(d.natural,1);eq(d.locations.torso.total,9);eq(d.armor["damaged leather mail"].count,1)
  eq(d.casts.glow.total,3);eq(d.casts.Unmatched.total,4)
  assert(h:restartPractice());eq(next(h:snapshot().records.details.interval.casts),nil)
end)

test("a hunt measures skill uses and equipment wear only between active samples",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function observe(n,name)
    h:onSkills({{name="First Aid",level=7,remain=n}})
    h:onInventory({{section="equipped",location="body armor",name=name}})
  end
  observe(10,"A leather mail");h:controlHunt("on")
  observe(9,"A damaged leather mail");observe(7,"A broken leather mail")
  h:controlHunt("off");observe(6,"A leather mail")
  h:controlHunt("on");observe(4,"A damaged leather mail");observe(3,"A damaged leather mail")
  f.t=120;assert(h:controlHunt("finish"))
  local saved=h:snapshot().hunt_history.entries[1];eq(saved.skillUses,3);eq(saved.gearChanges,1)
end)

test("intervening actions cannot donate delays and vitals can precede an undead effect",function()
  local h=fixture():new();assert(h:start("Alpha"))
  h:onSkills({{name="First Aid",level=3,remain=70},{name="Turn Undead",level=4,remain=80}})
  h:onLine("You tend your wounds.");h:onLine("You feel a little better.")
  h:onLine("You strip the skeleton's body.");h:onLine("[8 sec. delay]")
  h:onLine("You call out the name of your deity and point to the skeleton!")
  h:onLine("[5 sec. delay]");h:onLine("  ** Current fatigue: 46 out of 70")
  h:onLine("The skeleton is suddenly immobilized!")
  local r=h:snapshot().outcomes.session
  eq(r.turn[4].frozen,1);eq(r.aid[3].timed,0)
end)

test("dust drop and local trigger echo keep the roundtime without recording trigger text",function()
  local h=fixture():new();assert(h:start("Alpha"))
  h:onSkills({{name="Turn Undead",level=4,remain=8}})
  for _,line in ipairs({"You call out the name of your deity and point to the skeleton!",
      "The skeleton writhes in great agony and is turned to dust!","echoedalias",
      "With a crash, everything it was carrying falls to the ground before you.",
      "You feel more tired.","[5 sec. delay]"}) do h:onLine(line) end
  local r=h:snapshot().outcomes.session.turn[4];eq(r.dust,1);eq(r.timed,1);eq(r.seconds,5)
end)

test("Berserk combat and skill use stay separate from Frenzied after reopen",function()
  local h0=fixture();local h=h0:new();assert(h:start("Alpha"))
  h:onStance("Frenzied");h:onLine("You claw at the practice target!");h:onLine("The attack misses.")
  h:onStance(require("command_parser").parseStance("Stance: BERSERK!"))
  h:onSkills({{name="First Aid",level=7,remain=4}})
  h:onLine("You claw at the practice target!");h:onLine("The attack is a good slash to the torso.")
  h:onSkills({{name="First Aid",level=7,remain=3}})
  eq(h:snapshot().stances.current,"Berserk")
  assert(h:stop());h=h0:new();assert(h:start("Alpha"))
  local lifetime=h:snapshot().stances.lifetime
  eq(lifetime.Berserk.hits,1);eq(lifetime.Berserk.uses["First Aid"],1)
  eq(lifetime.Frenzied.misses,1);eq(lifetime.Frenzied.hits,0)
end)

test("stance clocks, outcomes by starting level, and per-character combat survive reload",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local Parser=require("command_parser")
  local function read(stance)
    h:onStance(Parser.parseStatCombat({"OR: 13 DR: 74 Move Rate: 9/9 UDs Dam Bonus: Good/None Stance: "..stance}).stance)
  end
  h:onOutgoing("stance aggressive")
  eq(h:snapshot().stances.current,"Unknown")
  read("Normal")
  h:onSkills({{name="First Aid",level=7,remain=4}})
  h:onLine("You claw at the practice target!");h:onLine("The attack is a good slash to the torso.")
  f.t=109;h:onLine("You tend your wounds.")
  f.t=110;h:onStance(Parser.parseStance("Attack strategy set to: Frenzied -- Test."))
  h:onLine("You feel a little better.")
  h:onLine("You claw at the practice target!");h:onLine("The attack misses.")
  f.t=125;read("Frenzied")
  local a=h:snapshot()
  eq(a.stances.current,"Frenzied");eq(a.stances.session.Normal.seconds,10)
  eq(a.stances.session.Normal.hits,1);eq(a.stances.session.Frenzied.misses,1)
  eq(a.stances.session.Frenzied.seconds,15)
  eq(a.outcomes.session.byStance["Normal aid 7"].success,1)
  eq(a.outcomes.session.byStance["Frenzied aid 7"],nil)
  a.stances.session.Normal.hits=50;eq(h:snapshot().stances.session.Normal.hits,1)
  assert(h:restartPractice());f.t=127;eq(h:snapshot().stances.interval.Frenzied.seconds,2)
  assert(h:stop());f.t=9000;h=f:new();assert(h:start("Alpha"))
  a=h:snapshot();eq(a.stances.current,"Unknown")
  eq(a.stances.lifetime.Frenzied.seconds,17);eq(a.stances.lifetime.Normal.hits,1)
  eq(a.outcomes.lifetime.byStance["Normal aid 7"].success,1)
  eq(next(a.stances.session),nil)
  assert(h:start("Beta"));eq(next(h:snapshot().stances.lifetime),nil)
end)

test("stance uses split uncertain intervals, refresh and reset baselines independently",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function read(n,lv) h:onSkills({{name="First Aid",level=lv or 5,remain=n}}) end
  read(22);h:onStance("Careful");read(20)
  h:onStance("Careful");read(18)
  h:onStance("Aggressive");h:onStance("Careful");read(17)
  h:onStance("Defensive");read(17);read(13)
  assert(h:restartPractice());read(11);read(10)
  read(100,6);read(99,6);read(4,5)
  local d=h:snapshot().stances
  eq(d.session.Careful.uses["First Aid"],2);eq(d.session.Unknown.uses["First Aid"],3)
  eq(d.session.Defensive.uses["First Aid"],8);eq(d.interval.Defensive.uses["First Aid"],2)
  eq(d.interval.Unknown,nil);eq(d.session.Aggressive,nil)
  eq(d.lifetime.Defensive.uses["First Aid"],8)
  assert(h:checkpoint());assert(h:setEnabled(false));local writes=f.writes
  read(93,6);assert(h:checkpoint());eq(f.writes,writes)
  assert(h:setEnabled(true));read(89,6);read(88,6)
  eq(h:snapshot().stances.lifetime.Defensive.uses["First Aid"],9)
  assert(h:stop());h=f:new();assert(h:start("Alpha"))
  eq(h:snapshot().stances.lifetime.Defensive.uses["First Aid"],9)
end)

test("stance history fails closed on damaged or concurrently replaced data",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onStance("Normal");f.t=113;assert(h:checkpoint())
  local path=f.base.."/"..Storage.filename("alpha","stances-")
  local damaged=f.files[path].."bad"
  f.files[path]=damaged;f.t=115;eq(h:checkpoint(),nil)
  eq(f.files[path],damaged);assert(h:snapshot().stances.error)
  h:stop();h=f:new();assert(h:start("Alpha"));assert(h:snapshot().stances.error)
  h:onStance("something");eq(h:snapshot().stances.current,"Unknown")
  h:onStance("Defensive");f.t=120;assert(h:stop());eq(f.files[path],damaged)
end)

test("shield contacts keep the observed Shield Use level and stance through resets and load",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function swing(text)
    h:onLine("The novice mercenary swings a short wooden sword at you!")
    h:onLine("The swing "..text)
  end
  local function level(n) h:onSkills({{name="Shield Use",level=n,remain=100}}) end
  local hit="is a decent blow to the left arm."
  local full="is a good blow to the head, but is totally parried by your bone shield!"
  local partial="is a strong blow to the torso, but is barely deflected by your light leather buckler!"
  swing(full);level(7);h:onStance("Normal")
  swing("misses.");swing(full);swing(partial)
  h:onLine("Your torso takes 3 points of impact damage!")
  swing(hit);h:onStance("Careful");swing(hit)
  f.t=114;assert(h:practiceAction("practice_save","session"))
  local sample=h:snapshot().records.saved[1]
  eq(sample.blockHits,5);eq(sample.blocks,3)
  assert(h:restartPractice());level(9);swing(partial)
  local group=h:snapshot().outcomes
  eq(group.session.shield["Normal 7"].hits,3)
  eq(group.session.shield["Normal 7"].full,1)
  eq(group.session.shield["Normal 7"].partial,1)
  eq(group.session.shield["Unknown ?"].full,1)
  eq(group.session.shield["Careful 7"].hits,1)
  eq(group.interval.shield["Normal 7"],nil)
  eq(group.interval.shield["Careful 9"].partial,1)
  assert(h:stop());h=f:new();assert(h:start("Alpha"))
  local x=h:snapshot()
  eq(next(x.outcomes.session.shield),nil)
  eq(x.outcomes.lifetime.shield["Normal 7"].hits,3)
  eq(x.outcomes.lifetime.shield["Careful 9"].hits,1)
  eq(x.records.saved[1].blockHits,5);eq(x.records.saved[1].blocks,3)
  assert(h:setEnabled(false));local writes=f.writes
  level(9);h:onStance("Careful");swing(full);assert(h:checkpoint());eq(f.writes,writes)
  assert(h:setEnabled(true));eq(h:snapshot().outcomes.lifetime.shield["Careful 9"].hits,1)
  assert(h:start("Beta"));eq(next(h:snapshot().outcomes.lifetime.shield),nil)
end)

test("personal disarms keep the starting skill and stance, isolate other players and survive history reload",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  assert(h:setEnabled(true))
  local win="You successfully disarm the 2nd practice target and its short wooden stick falls to the ground!"
  local fail="You fail to disarm the practice target!"
  local unarmed="But the target is not armed!"
  h:onLine(unarmed);h:onLine('Lira says, "'..win..'"')
  h:onLine("The practice target was just disarmed by Lira and its stick falls to the ground!")
  h:onLine("Lira fails to disarm the 3rd practice target.")
  eq(next(h:snapshot().outcomes.session.disarm),nil)
  h:onLine(fail)
  h:onSkills({{name="Disarming",level=3,remain=100}});h:onStance("Normal")
  h:onOutgoing("disarm 2nd target");h:onStance("Frenzied");h:onLine(win)
  h:onOutgoing("disarm target");h:onLine(fail)
  h:onOutgoing("disarm target");h:onLine(unarmed)
  h:onOutgoing("disarm target");f.t=f.t+11;h:onLine(unarmed)
  local x=h:snapshot().outcomes
  local d=x.interval.disarm[3]
  eq(d.attempts,4);eq(d.success,1);eq(d.fails,1);eq(d.unarmed,1)
  eq(x.session.disarm[-1].fails,1)
  eq(x.session.byStance["Normal disarm 3"].success,1)
  eq(x.session.byStance["Frenzied disarm 3"].fails,1)
  eq(x.lifetime.opponents["practice target"].attempts,2)
  assert(h:restartPractice());eq(next(h:snapshot().outcomes.interval.disarm),nil)
  h:onLine("You fail to disarm the private opponent!")
  assert(h:checkpoint());assert(h:stop())
  local bytes=f.files[f.base.."/"..Storage.filename("alpha","levels-")]
  assert(bytes and not bytes:find("private opponent",1,true))
  h=f:new();assert(h:start("Alpha"))
  x=h:snapshot().outcomes
  eq(next(x.session.disarm),nil);eq(x.lifetime.disarm[3].attempts,5)
  eq(x.lifetime.disarm[3].unarmed,1);eq(x.lifetime.opponents.other.fails,1)
  eq(x.lifetime.byStance["Normal disarm 3"].success,1)
  assert(h:start("Beta"));eq(next(h:snapshot().outcomes.lifetime.disarm),nil)
end)

test("training pace follows long intervals and measures fatigue only across nearby valid readings",function()
  for _,period in ipairs({120,240}) do
    local f=fixture();local h=f:new();assert(h:start("Alpha"))
    h.trainingPeriod=function() return period end
    local function ftg(n,cap) h:onVitals({fatigue=n,fatigue_max=cap or 80}) end
    ftg(80);f.t=102;ftg(73);ftg(73);ftg(76);ftg(45,70);ftg(nil);ftg(3)
    f.t=120;ftg(0)
    for i=0,2 do
      f.t=120+i*period
      h:onSkills({{name="Disarming",level=3,remain=30-5*i}})
    end
    local t=h:snapshot().training
    eq(t.fatigue.spent,7);eq(t.fatigue.recovered,3);eq(t.fatigue.drops,1)
    eq(t.used,10);eq(t.rows[1].used,10);eq(t.rows[1].minutes,period/15)
    f.t=f.t+period+21;eq(h:snapshot().training.rows[1].minutes,nil)
    assert(h:restartPractice());ftg(1)
    eq(h:snapshot().training.fatigue,nil);eq(h:snapshot().training.used,0)
  end
end)

test("practice panel is read only and scoped to the active character",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  observe(h,13,12);assert(h:pin("First Aid"))
  f.t=f.t+30;observe(h,11,10)
  f.t=f.t+30;observe(h,10,8)
  local d=h:practicePanel()
  eq(d.seconds,60);eq(d.rows[1].name,"First Aid");eq(d.rows[1].minutes,2)
  eq(d.rows[1].used,4);eq(d.rows[1].pinned,true)
  eq(h:practicePanel().seconds,60)
  assert(h:stop());eq(h:practicePanel(),nil)
  assert(h:start("Beta"));observe(h,11,1)
  eq(h:practicePanel().rows[1].pinned,false)
end)

test("roster indexes only valid names in regular profile history files",function()
  local f=fixture()
  f.modes[f.base]="directory"
  f.files[f.path]="sample"
  f.modes[f.base.."/character-626565.tsv"]="link"
  function f.dir(dir)
    eq(dir,f.base)
    local names={"character-616c706861.tsv","character-626565.tsv","character-ff.tsv","character-12.tsv","levels-616c706861.tsv"}
    local i=0
    return function()i=i+1;return names[i]end
  end
  local store=Storage.new({fs=f})
  local out=store:characterNames()
  eq(#out,1);eq(out[1],"alpha");eq(f.opens,0)
end)

local Journal=require("journal")
test("psi command results keep skill and stance, avoid target data and never manufacture damage",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onSkills({{name="Psionics",level=6,remain=90}})
  h:onStance("Frenzied")
  local function cast(reply)
    h:onOutgoing("PSI DART AT secretname")
    h:onLine(reply)
  end
  cast("You expend 4 psi points.")
  cast("The dead make poor targets.")
  cast("You fail to focus your concentration properly.")
  cast('Anyone says, "You expend 4 psi points."')
  f.t=f.t+8;h:onLine("You expend 4 psi points.")
  h:onOutgoing("psi dart at target");h:onOutgoing("psi conf at target");h:onLine("You expend 2 psi points.")
  local key="DART · Lv 6 · Frenzied"
  local snap=h:snapshot()
  local a=snap.journal.session.psi[key]
  eq(a.tries,5);eq(a.paid,1);eq(a.cost,4);eq(a.fail,1);eq(a.dead,1)
  eq(snap.practice.session.damage,0);eq(snap.practice.session.hits,0)
  assert(h:restartPractice());eq(next(h:snapshot().journal.interval.psi),nil)
  assert(h:stop())
  for _,bytes in pairs(f.files) do assert(not bytes:find("secretname",1,true)) end
  assert(h:start("Alpha"));eq(h:snapshot().journal.lifetime.psi[key].cost,4)
  assert(h:start("Other"));eq(next(h:snapshot().journal.lifetime.psi),nil)
end)
test("paired damage, matched fatigue and roundtime overlap count once and keep anonymous matchups",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onStance("Normal")
  h:onVitals({fatigue=50,fatigue_max=50})
  h:onLine("You swing your tin mace at the ork!")
  h:onLine("The swing is a good blow to the head for 16 damage!")
  h:onLine("[4 sec. delay]")
  h:onVitals({fatigue=48,fatigue_max=50})
  h:onRoundtime(4);f.t=101;h:onRoundtime(3);f.t=106;h:onRoundtime(0)
  h:onLine("You swing your tin mace at Secretname!")
  h:onLine("The swing misses.")
  h:onLine("[2 sec. delay]")
  local snap=h:snapshot()
  local a=snap.journal.session
  eq(a.match["tin mace · Normal · ork"].damage,16)
  eq(a.match["tin mace · Normal · Other"].misses,1)
  eq(a.efficiency.all.timed,16);eq(a.efficiency.all.seconds,6);eq(a.efficiency.all.wait,4)
  eq(a.efficiency.all.paired,16);eq(a.efficiency.all.fatigue,2);eq(snap.journal.best.damage,16)
  for _,metric in ipairs({"psi","records","efficiency","wear"}) do
    for _,scope in ipairs({"session","lifetime","interval"}) do
      local result={}
      local function add(...) result[#result+1]={...};return result[#result] end
      assert(require("journal_view").draw(snap,{metric=metric,scope=scope},add,function(...) return {...} end))
      assert(#result>2)
    end
  end
  assert(h:stop())
  assert(not f.files[f.base.."/journal-616c706861.tsv"]:lower():find("secretname",1,true))
end)
test("finished sessions survive reloads with personal records, net receipts and thresholded comparisons",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onSkills({{name="First Aid",remain=12,level=2}})
  f.t=180;h:onSkills({{name="First Aid",remain=4,level=2}})
  Journal.event(h.run,{shieldHits=24,shieldPartial=10,shieldFull=5,aidTotal=12,aidSuccess=1,aidMax=12})
  eq(h:snapshot().journal.best.contacts,nil)
  Journal.event(h.run,{shieldHits=1,shieldPartial=1})
  h:onLine("You pick up 4 silver coins.")
  h:onLine("Your intelligence has increased!")
  h:onLine("You just died!")
  Journal.money(h.run,"sell",1,0);Journal.money(h.run,"buy",0,13)
  Journal.repair(h.run,{name="Leather Mail",fee=7})
  Journal.hunt(h.run,{gold=0,silver=10,sold=2,spent=40})
  local token=h:handoff()
  assert(h:stop())
  local b=f:new(token);assert(b:start("Alpha"))
  eq(#Journal.saved(b.store,"alpha"),0)
  assert(b:stop());assert(b:stop())
  local previous=Journal.saved(b.store,"alpha")
  eq(#previous,1)
  local row=previous[1]
  eq(row.seconds,80);eq(row.uses,8);eq(row.gross,104);eq(row.spent,20);eq(row.hp,12)
  eq(row.healed,1);eq(row.raises,1);eq(row.deaths,1)
  assert(b:start("Alpha"))
  local record=b:snapshot().journal.best
  eq(record.blocks,16);eq(record.contacts,25);eq(record.paceID,42)
  eq(record.streak,80);eq(record.current,0);eq(record.heal,12);eq(record.loss,28)
  local lines={}
  require("journal_view").sessions({key="alpha",tools={store=b.store,h={insights=b}}},function(k,v) lines[#lines+1]=k..tostring(v) end,{})
  assert(table.concat(lines," "):find("Net 84 sp"))
end)
test("wear estimates require repeated intact-to-damaged observations for the same equipped slot",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local function gear(cond)
    h:onInventory({{section="equipped",name="A "..cond.."leather mail",location="body armor"}})
  end
  gear("")
  for cycle=1,3 do
    f.t=f.t+10;h.run.session.practice.takenHits=cycle*5;gear("damaged ");gear("damaged ");gear("")
  end
  local snap=h:snapshot()
  local g=snap.journal.session.gear["leather mail"]
  eq(g.cycles,3);eq(g.hits,15);eq(g.seconds,30)
  local hits
  require("journal_view").draw(snap,{metric="wear",scope="session"},function(k,val)
    if k=="Estimated hits left" then hits=val end
    return {}
  end,function()return {}end)
  eq(hits,"~5")
  f.t=f.t+301;gear("broken ")
  eq(h:snapshot().journal.summary.damaged,3)
end)
test("journal history is bounded, skips opt-out time and never replaces an unreadable file",function()
  local f=fixture();local h=f:new();local path=f.base.."/journal-616c706861.tsv"
  assert(h:start("Alpha"));assert(h:setEnabled(false))
  h:onLine("Your strength has increased!")
  h:onLine("You pick up 99 gold coins.")
  h:onSkills({{name="First Aid",level=4,remain=50}})
  f.t=300;assert(h:setEnabled(true))
  h:onSkills({{name="First Aid",level=4,remain=10}})
  f.t=310;assert(h:stop())
  local row=Journal.saved(h.store,"alpha")[1]
  eq(row.raises,0);eq(row.gross,0);eq(row.seconds,10);eq(row.uses,0)
  for i=1,21 do assert(h:start("Alpha"));f.t=f.t+1;assert(h:stop()) end
  local list=Journal.saved(h.store,"alpha");eq(#list,20);eq(list[1].ended,331);eq(list[20].ended,312)
  f.files[path]="truncated"
  assert(h:start("Alpha"));f.t=400;assert(h:snapshot().journal.error);assert(h:stop())
  eq(f.files[path],"truncated")
end)

test("confirmed low-energy recovery counts elapsed time once and discards interrupted or stale waits",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  local warning="You try, but find you don't have enough energy to do that!"
  local function read(n) h:onVitals({fatigue=n,fatigue_max=80}) end
  read(2);h:onLine(warning);f.t=104;h:onLine(warning);f.t=106;read(7);read(10)
  h:onLine(warning);f.t=210;read(12)
  h:onLine(warning);f.t=212;read(10);read(12)
  local r=h:snapshot().journal.session.efficiency.all
  eq(r.waits,1);eq(r.recovery,6)
end)

test("character history saves skill rates with no map on Windows builds that return textual errno",function()
  for _,case in ipairs({"number","path","alternate"}) do
    local f=fixture(true)
    local inspect=f.symlinkattributes
    function f.symlinkattributes(path,key)
      local value,why,code=inspect(path,key)
      if code==2 and case=="number" then return nil,"missing","2" end
      if code==2 and case=="path" then return nil,"The system cannot find the path specified. " end
      if case=="alternate" and key~="mode" then return nil,"unsupported" end
      return value,why,code
    end
    function f.attributes(path,key) return inspect(path,key) end
    local h=f:new()
    assert(h:start("Alpha"))
    h:onSkills({{name="First Aid",level=3,remain=8}})
    f.t=220;h:onSkills({{name="First Aid",level=3,remain=2}})
    assert(h:stop())
    local nextHUD=f:new();assert(nextHUD:start("Alpha"))
    local p=nextHUD:snapshot().practice.lifetime
    eq(p.seconds,120);eq(p.uses["First Aid"],6)
    if case=="alternate" then
      f.links[f.path]=2
      local a=f:new()
      local ok,msg=a:start("Alpha");eq(ok,nil);assert(msg:find("file"))
      a:onLine(gain);local writes=f.writes;eq(a:checkpoint(),nil);eq(f.writes,writes)
    end
  end
end)
test("character history resolves a module-only LuaFileSystem without starting a mapper",function()
  local f=fixture()
  local lfs,module,home=_G.lfs,package.loaded.lfs,_G.getMudletHomeDir
  _G.lfs,package.loaded.lfs,_G.getMudletHomeDir=nil,f,f.getHome
  local ok,value=pcall(Storage.new,{})
  _G.lfs,package.loaded.lfs,_G.getMudletHomeDir=lfs,module,home
  assert(ok and value.fs.symlinkattributes==f.symlinkattributes)
  assert(value:preference())
end)
test("unverifiable history files and opt-outs stay protected with explicit local advice",function()
  for _,case in ipairs({"denied","backup","link","mode","unknown"}) do
    local f=fixture();f.modes[f.base]="directory"
    f.files[f.pref]="off\n"
    local inspect=f.symlinkattributes
    function f.symlinkattributes(path,key)
      if case=="denied" and path==f.pref then return nil,"cannot find the path specified.",13 end
      if case=="mode" then error("unsupported") end
      if case=="unknown" and path==f.pref then return nil end
      return inspect(path,key)
    end
    f.attributes=inspect
    if case=="backup" then f.files[f.pref..".bak"]="on\n" end
    if case=="link" then f.modes[f.pref]="link" end
    local h=f:new();local ok,msg=h:start("Alpha")
    eq(ok,nil);assert(msg and not msg:find(f.home,1,true))
    eq(h:setEnabled(true),nil)
    f.t=f.t+60;h:onSkills({{name="First Aid",level=3,remain=2}});h:stop()
    eq(f.files[f.pref],"off\n");eq(f.writes,0)
  end
end)

test("History pinpoints ambiguous folder and work-file checks and retries loaded progress once",function()
  for _,where in ipairs({"folder","settings backup","settings temporary file","history backup","history temporary file"}) do
    local f=fixture(true)
    local h=f:new();assert(h:start("Alpha"))
    local function skills(n) h:onSkills({{name="First Aid",level=4,remain=n}}) end
    skills(42);f.t=160;skills(40);assert(h:checkpoint())
    local original=assert(f.files[f.path])
    f.denied=where=="folder" and f.base or (where:match("^settings") and f.pref or f.path)
      ..(where:match("backup$") and ".bak" or ".tmp")
    f.t=220;skills(36)
    local ok,why=h:checkpoint()
    eq(ok,nil);assert(why:find(where,1,true) and not why:find(f.home,1,true),why)
    eq(f.files[f.path],original);eq(h:snapshot().practice.lifetime.uses["First Aid"],6)
    f.denied=nil;f.t=280;assert(h:checkpoint());eq(h:snapshot().error,nil)
    assert(h:stop());h=f:new();assert(h:start("Alpha"))
    eq(h:snapshot().practice.lifetime.uses["First Aid"],6)
  end
end)

test("History recovers a blocked initial read without reloading or backfilling the paused interval",function()
  for _,where in ipairs({"folder","settings","primary backup","primary temporary"}) do
    local f=fixture()
    local original=seed(f)
    f.denied=({folder=f.base,settings=f.pref..".bak",["primary backup"]=f.path..".bak",
      ["primary temporary"]=f.path..".tmp"})[where]
    local h=f:new();eq(h:start("Alpha"),nil)
    local function skills(n) h:onSkills({{name="First Aid",level=4,remain=n}}) end
    skills(42);f.t=165;skills(36);assert(h:onLine(ready));eq(h:checkpoint(),nil)
    eq(h:snapshot().practice.lifetime,nil);eq(f.files[f.path],original)
    f.denied=nil;f.t=225;assert(h:checkpoint())
    local x=h:snapshot()
    eq(x.error,nil);eq(x.enabled,true);eq(x.session.train_ready,1);eq(x.lifetime.train_ready,0)
    eq(x.lifetime.skill_gains,1);eq(x.practice.session.uses["First Aid"],6)
    eq(x.practice.lifetime.uses["First Aid"],nil);eq(f.files[f.path],original)
    skills(35);f.t=285;skills(32)
    assert(h:checkpoint());assert(h:stop())
    h=f:new();assert(h:start("Alpha"));x=h:snapshot()
    eq(x.lifetime.skill_gains,1);eq(x.practice.lifetime.uses["First Aid"],3)
    eq(x.lifetime.seconds,65);eq(x.journal.lifetime.session[1].uses,3)
  end
end)

test("History recovery cannot undo an opt-out or ignore a replacement backup",function()
  for _,case in ipairs({"existing","later","explicit","failed off","backup","link"}) do
    local f=fixture();local original=seed(f)
    if case=="existing" then f.files[f.pref]="off\n" end
    f.denied=f.base
    local h=f:new();eq(h:start("Alpha"),nil);eq(h.enabled,false)
    if case=="failed off" then eq(h:setEnabled(false),nil) end
    f.denied=nil
    if case=="explicit" then assert(h:setEnabled(false))
    elseif case=="later" then f.files[f.pref]="off\n"
    elseif case=="backup" then f.files[f.pref..".bak"]="off\n"
    elseif case=="link" then f.modes[f.base]="link" end
    local writes=f.changes
    f.t=165;assert(h:onLine(ready));h:checkpoint();f.t=225;h:checkpoint()
    eq(h.enabled,false);eq(h:snapshot().practice.lifetime,nil);eq(f.changes,writes)
    eq(f.files[f.path],original)
  end
end)

test("numbered mercenary swings credit every iron shield defense in all statistics once",function()
  local f=fixture();local h=f:new();assert(h:start("Alpha"))
  h:onStance("Defensive")
  h:onSkills({{name="Shield Use",level=10,remain=50}})
  local opener="The 3rd novice mercenary swings a short wooden sword at you!"
  local hit="The swing is a good blow to the left arm"
  for _,degree in ipairs({"barely","partially","almost completely","totally"}) do
    for _,verb in ipairs({"stopped","deflected","parried","blocked"}) do
      h:onLine(opener)
      h:onLine(hit..", but is "..degree.." "..verb.." by your iron shield!")
      if degree~="totally" then
        h:onLine("Your plate armor absorbs about half of the damage!")
        h:onLine("Your left arm takes 2 points of slash damage!")
      end
    end
  end
  for _,line in ipairs({"The swing misses.","The swing fumbles.",hit.."."}) do
    h:onLine(opener);h:onLine(line)
  end
  f.t=130;assert(h:practiceAction("practice_save","session"))
  local snap=h:snapshot()
  for _,scope in ipairs({"session","interval","lifetime"}) do
    local a=snap.outcomes[scope].shield["Defensive 10"]
    eq(a.hits,17);eq(a.full,4);eq(a.partial,12)
    local b=snap.practice[scope]
    eq(b.shieldFull,4);eq(b.shieldPartial,12);eq(b.takenDamage,24)
    local c=snap.stances[scope].Defensive
    eq(c.shieldFull,4);eq(c.shieldPartial,12)
  end
  eq(snap.journal.summary.blocks,16);eq(snap.journal.summary.contacts,17)
  eq(snap.records.saved[1].blocks,16);eq(snap.records.saved[1].blockHits,17)
  assert(h:stop());h=f:new();assert(h:start("Alpha"))
  local saved=h:snapshot().outcomes.lifetime.shield["Defensive 10"]
  eq(saved.hits,17);eq(saved.full,4);eq(saved.partial,12)
end)

test("All clerics see Lay Hands immediately and other classes cannot inherit it from skill data",function()
  local f=fixture()
  local h=f:new()
  local status={name="Alpha",class="Cleric"}
  h.adapter={getGMCP=function() return {Char={Status=status}} end}
  eq(h:report().showLayHands,false)
  assert(h:start("Alpha"))
  assert(h:setEnabled(true))
  eq(h:report().showLayHands,true)
  for _,class in ipairs({"Heart Cleric"," sword  CLERIC ","Hand Cleric","Order of the Heart",
      "Cleric of the Sword","Cleric of the Hand","Order of the Hand","  CLERIC "}) do
    status.class=class;eq(h:report().showLayHands,true)
  end
  status.class="Cleric"
  status.order="Hand";eq(h:report().showLayHands,true)
  status.order=nil
  local aid={name="First Aid",level=3,remain=0}
  local channel={name="Channeling",level=5,remain=3}
  local skills={aid,channel}
  h:onSkills(skills)
  channel.remain=0;h:onSkills(skills)
  local main=require("main")
  local hud={insights=h,collector={snapshot={skills={items=skills}}}}
  local report=main.characterReport(hud)
  eq(report.showLayHands,true);eq(#report.ready_now,2)
  eq(report.practice.session.uses.Channeling,3)
  h:onLine("You now feel prepared to train further in Channeling.")
  assert(h:report().session.ready.Channeling)
  status.class=nil;eq(h:report().showLayHands,false)
  for _,class in ipairs({"Fighter","Swordmaster","Clerical","Psion","","Unknown"}) do
    status.class=class;eq(h:report().showLayHands,false)
  end
  report=main.characterReport(hud)
  eq(#report.ready_now,1);eq(report.ready_now[1].name,"First Aid")
  eq(report.practice.session.uses.Channeling,nil)
  eq(report.practice.lifetime.uses.Channeling,nil)
  eq(report.session.ready.Channeling,nil)
  for _,name in ipairs(report.ready_alerts) do assert(name~="Channeling") end
  for _,row in ipairs(report.skill_changes) do assert(row.name~="Channeling") end
  for _,row in pairs(report.stances.session) do eq(row.uses.Channeling,nil) end
  eq(#report.training.rows,1);eq(#h:practicePanel().rows,1)
  eq(report.training.rows[1].name,"First Aid")
  eq(h:snapshot().practice.session.uses.Channeling,3)
  status.class="Cleric"
  eq(h:report().practice.session.uses.Channeling,3)
  status.name="Beta";eq(h:report().showLayHands,false)
  status.class="Fighter"
  assert(h:start("Beta"));eq(h:report().showLayHands,false)
  status.class="Sword Cleric";eq(h:report().showLayHands,true)
  status.name="Alpha";status.class="Cleric"
  assert(h:start("Alpha"));eq(h:report().showLayHands,true)
  eq(h:snapshot().practice.lifetime.uses.Channeling,3)
  h:onSkills(skills);eq(h:report().showLayHands,true)
  h:onSkills({aid});eq(h:report().showLayHands,true)
  status.class="Heart Cleric";status.name="Beta"
  eq(h:report().showLayHands,false)
end)

test("A lay hands command records one cleric result at the Channeling level",function()
  local f=fixture()
  local h=f:new()
  h.adapter={getGMCP=function() return {Char={Status={name="Alpha",class="Cleric"}}} end}
  assert(h:start("Alpha"))
  h:onSkills({{name="First Aid",level=7,remain=30},{name="Channeling",level=4,remain=50}})
  h:onOutgoing("lay hands on Alpha")
  h:onLine("You place your hands upon your chest and pray for a moment.")
  h:onLine("You feel the healing power of your deity channel through you!")
  h:onLine("You suddenly feel better.")
  local report=h:report()
  eq(report.showLayHands,true)
  eq(report.outcomes.levels.hands,4)
  local results=report.outcomes.session
  eq(results.hands[4].attempts,1);eq(results.hands[4].success,1)
  eq(next(results.aid),nil);eq(results.hands[7],nil)
  eq(report.practice.session.handsAttempts,1);eq(report.practice.session.handsSuccess,1)
  eq(#report.training.rows,2)
end)
