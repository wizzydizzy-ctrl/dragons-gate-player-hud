local standalone=type(test)~="function"
if standalone then package.path="src/?.lua;"..package.path end
local count=0
local test=test or function(name,fn)
  fn(); count=count+1; print("ok "..count.." - "..name)
end
local eq=eq or function(a,b)
  if a~=b then error("expected "..tostring(b)..", got "..tostring(a),2) end
end
local Builds=require("roll_builds")
local home="/profiles/Test Player"
local base=home.."/DGHUDData"
local path=base.."/roll-builds.tsv"
local tmp,bak=path..".tmp",path..".bak"
local function config()
  return {target_total=63,hard_stop=77,max_rolls=500,minimum_fit=7,minimum_greats=3,
    arrange_mode="minimums",use_min_stats=true,require_min_stats_to_stop=false,
    min_stats={INT=8,CON=6,WIL=7,PRE=5},reroll_delay=0.123,logging_enabled=true,
    show_every_roll=true,auto_start_on_name=true,master_file="private_log",log_folder="private_folder",
    alerts={custom_file="private_alert"},reroll_command="reroll"}
end

-- Synthetic profile, including Windows-style non-overwriting rename.
local function fixture(run)
  local oldLfs,oldHome,oldIo,oldOs,sep=lfs,getMudletHomeDir,io,os,package.config
  local f={files={},modes={["/profiles"]="directory",[home]="directory"},opens=0,writes=0,shown=0}
  package.config=nil
  getMudletHomeDir=function() return f.home or home end
  lfs={}
  function lfs.symlinkattributes(p,key)
    if f.denied==p then return nil,"No such file or directory",13 end
    local kind=f.modes[p] or (f.files[p] and "file")
    if not kind then return nil,"missing",2 end
    if key=="mode" then return kind end
    if key=="nlink" then return p==f.link and 2 or 1 end
    if key=="size" then return #f.files[p] end
  end
  function lfs.mkdir(p) eq(p,base); f.modes[base]="directory"; return true end
  io={}
  function io.open(p,how)
    f.opens=f.opens+1
    assert(p==path or p==tmp or p==bak)
    if how=="wb" then eq(p,tmp); eq(f.files[p],nil); f.files[p]=""
    else eq(how,"rb"); assert(f.files[p]) end
    return {
      read=function(_,limit)
        assert(type(limit)=="number" and limit<=8193)
        if f.fault=="read" then error(home) end
        return f.files[p]:sub(1,limit)
      end,
      write=function(_,data)
        f.writes=f.writes+1
        if f.fault=="write" then error(home) end
        f.files[p]=f.fault=="partial" and data:sub(1,4) or data
        if f.fault=="change" then f.files[path]="concurrent edit" end
        return true
      end,
      flush=function() return f.fault~="flush" end,
      close=function() return how=="rb" or f.fault~="close" end,
    }
  end
  os={}
  function os.rename(a,b)
    if f.files[b] or not f.files[a] or (f.fault=="install" and a==tmp)
      or (f.fault=="backup" and b==bak) then return nil end
    f.files[b],f.files[a]=f.files[a],nil
    return true
  end
  function os.remove(p) assert(p==tmp or p==bak); f.files[p]=nil; return true end
  local hud={adapter={dataBase=function() return base end},roller={cfg=config(),state={active=false}},view={}}
  function hud.roller:echo(text) f.text=text end
  function hud.view:showRollerSettings(cfg) f.draft=cfg; f.shown=f.shown+1; return true end
  function f:cmd(command) return Builds.command(hud,command) end
  local ok,err=pcall(run,f,hud)
  lfs,getMudletHomeDir,io,os,package.config=oldLfs,oldHome,oldIo,oldOs,sep
  if not ok then error(err,0) end
end

test("build commands preserve the race/class alias and list without creating storage",function()
  fixture(function(f,hud)
    local delegated=0
    function hud.roller:command(text)
      eq(text,"build Usil Elf / RuneMage"); delegated=delegated+1; return true
    end
    eq(f:cmd("build Usil Elf / RuneMage"),true); eq(f:cmd("start"),nil)
    eq(f:cmd("build"),false); eq(f:cmd("build save A / B"),false)
    eq(f:cmd("build start"),false); eq(delegated,1)
    eq(f:cmd("build list"),true); assert(f.text:find("No saved"))
    eq(f.modes[base],nil); eq(f.opens,0)
  end)
end)

test("only qualification fields persist and load opens a detached unsaved draft",function()
  fixture(function(f,hud)
    eq(f:cmd("build save Rune Mage-1"),true)
    local bytes=f.files[path]
    for _,text in ipairs({"private","reroll","0.123","alerts","logging","show_every","auto_start"}) do
      assert(not bytes:find(text,1,true))
    end
    local cfg=config(); hud.roller.cfg=cfg
    cfg.target_total=21; cfg.hard_stop=nil; cfg.max_rolls=nil; cfg.arrange_mode="manual"
    cfg.minimum_fit=nil; cfg.minimum_good_plus=8; cfg.minimum_greats=nil
    cfg.use_min_stats=false; cfg.require_min_stats_to_stop=true; cfg.min_stats={STR=9,LUK=7,APP=7}
    cfg.reroll_delay=2; cfg.logging_enabled=false; cfg.alerts.custom_file="current"; cfg.show_every_roll=false
    eq(f:cmd("BUILD LOAD rune mage-1"),true); eq(f.shown,1); assert(f.text:find("unsaved"))
    local d=f.draft
    eq(d.target_total,63); eq(d.hard_stop,77); eq(d.max_rolls,500); eq(d.minimum_fit,7)
    eq(d.minimum_good_plus,nil); eq(d.minimum_greats,3); eq(d.arrange_mode,"minimums")
    eq(d.use_min_stats,true); eq(d.require_min_stats_to_stop,false)
    eq(d.min_stats.INT,8); eq(d.min_stats.STR,nil); eq(d.min_stats.VOI,5); eq(d.min_stats.APP,nil)
    eq(d.reroll_delay,2); eq(d.logging_enabled,false); eq(d.show_every_roll,false)
    eq(d.alerts.custom_file,"current"); d.alerts.custom_file="draft"; d.min_stats.STR=1
    eq(cfg.alerts.custom_file,"current"); eq(cfg.min_stats.STR,9); eq(cfg.target_total,21)
    eq(f.files[path],bytes); eq(f.writes,1)
  end)
end)

test("build list, case-insensitive updates, off values and removal survive a fresh command",function()
  fixture(function(f,hud)
    assert(f:cmd("build save Zulu")); assert(f:cmd("build save Alpha"))
    local snapshot=assert(Builds.list(hud))
    eq(#snapshot,2);eq(snapshot[1].label,"Alpha");eq(snapshot[2].label,"Zulu")
    snapshot[1].label="Temporary"
    eq(Builds.list(hud)[1].label,"Alpha")
    eq(f.shown,0)
    assert(f:cmd("build list")); assert(f.text:find("Alpha, Zulu",1,true))
    local c=hud.roller.cfg
    c.hard_stop=false; c.target_total=nil; c.minimum_fit=nil; c.use_min_stats=false; c.min_stats={}
    assert(f:cmd("build save zulu")); assert(f:cmd("build list")); assert(f.text:find("Alpha, zulu",1,true))
    hud.roller.cfg=config()
    assert(f:cmd("build load ZULU")); eq(f.draft.hard_stop,nil); eq(f.draft.target_total,nil)
    eq(f.draft.minimum_fit,nil); eq(f.draft.min_stats.INT,nil)
    assert(f:cmd("build remove zulu")); eq(f:cmd("build load zulu"),false)
    eq(f:cmd("build remove missing"),false); assert(f:cmd("build load alpha"))
    assert(f:cmd("build remove alpha")); assert(f:cmd("build list")); assert(f.text:find("No saved"))
  end)
end)

test("capacity allows updating an existing label without discarding other builds",function()
  fixture(function(f,hud)
    for i=1,64 do assert(f:cmd("build save Preset "..i)) end
    local before=f.files[path]
    eq(f:cmd("build save One too many"),false); eq(f.files[path],before)
    hud.roller.cfg.target_total=70
    assert(f:cmd("build save preset 1")); assert(f:cmd("build load Preset 1")); eq(f.draft.target_total,70)
    assert(f:cmd("build load Preset 64")); eq(f.draft.target_total,63)
  end)
end)

test("active and unavailable views cannot load builds",function()
  fixture(function(f,hud)
    assert(f:cmd("build save Test")); local opens=f.opens
    hud.roller.state.active=true
    eq(f:cmd("build load Test"),false); eq(f.opens,opens); eq(f.shown,0)
    hud.roller.state.active=false; hud.view.showRollerSettings=function() error(home) end
    eq(f:cmd("build load Test"),false); assert(not f.text:find(home,1,true))
    eq(f.writes,1)
  end)
end)

test("invalid labels, limits, switches and thresholds never reach disk",function()
  fixture(function(f,hud)
    for _,s in ipairs({"","../escape","/tmp/x","a\\b","a\nb","a\tb","a\0b","<red>","a;b",string.rep("X",41)}) do
      eq(f:cmd("build save "..s),false)
    end
    for key,value in pairs({target_total=100,hard_stop=-1,max_rolls=0,minimum_fit=10,
      minimum_good_plus=12,minimum_greats=1.5,arrange_mode="send",use_min_stats="yes",
      require_min_stats_to_stop=1,min_stats={INT=10}}) do
      hud.roller.cfg=config(); hud.roller.cfg[key]=value
      eq(f:cmd("build save bad"),false)
    end
    local c=config(); hud.roller.cfg=c; c.target_total=nil; c.hard_stop=nil; c.max_rolls=nil
    eq(f:cmd("build save bad"),false); eq(f.opens,0)
  end)
end)

test("corrupt, oversized and executable-looking data is rejected and preserved",function()
  fixture(function(f)
    assert(f:cmd("build save Good"))
    local original=f.files[path]
    for _,bad in ipairs({"","return os.execute('bad')\n",string.rep("x",8193),original:sub(1,-2),
      original:gsub("minimums","unknown"),original:gsub("\t63\t","\t123\t"),original.."junk\n"}) do
      f.files[path]=bad
      eq(f:cmd("build load Good"),false); eq(f:cmd("build save Test"),false)
      eq(f:cmd("build remove Good"),false); eq(f.files[path],bad)
    end
    eq(f.shown,0); eq(f.writes,1)
  end)
end)

test("builds refuse links, unsafe profiles and failed inspection",function()
  fixture(function(f)
    assert(f:cmd("build save Safe")); local opens=f.opens
    for _,p in ipairs({"/profiles",home,base,path,tmp,bak}) do
      local old=f.modes[p]; f.modes[p]="link"
      eq(f:cmd("build remove Safe"),false); eq(f:cmd("build load Safe"),false)
      f.modes[p]=old
    end
    f.link=path; eq(f:cmd("build list"),false); f.link=nil
    f.denied=path; eq(f:cmd("build save Bad"),false); f.denied=nil
    f.home="/other"; eq(f:cmd("build save Bad"),false)
    eq(f.opens,opens)
  end)
end)

test("failed writes and replacement restore the original and concurrent changes win",function()
  fixture(function(f)
    assert(f:cmd("build save Safe")); local old=f.files[path]
    for _,fault in ipairs({"read","write","partial","flush","close","backup","install"}) do
      f.fault=fault; eq(f:cmd("build remove Safe"),false)
      eq(f.files[path],old); eq(f.files[tmp],nil); eq(f.files[bak],nil)
    end
    f.fault="change"; eq(f:cmd("build save Other"),false)
    eq(f.files[path],"concurrent edit")
  end)
end)

if standalone then print(count.." tests, 0 failures") end
