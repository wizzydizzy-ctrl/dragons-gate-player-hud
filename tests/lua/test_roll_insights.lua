local Roller=require("autoroller")
local Insights=require("roll_insights")
local function actor(minimums)
  local adapter={messages={},sent={}}
  function adapter:reportRoller(message) self.messages[#self.messages+1]=message end
  function adapter:schedule(_,fn) self.tick=fn; return 1 end
  function adapter:cancelTimer() self.tick=nil end
  function adapter:sendCommand(value) self.sent[#self.sent+1]=value end
  local r=Roller.new(adapter,{min_stats=minimums or {},target_total=99,use_min_stats=true,show_every_roll=false})
  local saved={}
  r.insights.store={
    append=function(_,row) saved[#saved+1]=row; return true end,
    load=function() return saved end
  }
  return r,adapter,saved
end
local function capture(r,digits,pool)
  local values={}
  for i,name in ipairs(Roller.order) do values[pool and i or name]=tonumber(digits:sub(i,i)) end
  if pool then assert(r:recordPool(values)) else assert(r:record(values,"creator",Roller.order)) end
  r.state.observation_transaction=r.state.observation_transaction+1
  assert(r:confirmSessionRoll(pool and "arrange" or "creator"))
end
local function feed(r,a,b)
  for _,line in ipairs({"STR INT WIS DEX AGI CON",a,"CHA WIL PRE PER LUK",b,
    "Fit for a RuneMage: Awful    primes: INT CON WIL","reroll  done  ? help"}) do r:onLine(line) end
end

test("roll insights replay all three RuneMage rolls without changing the live roller",function()
  local r,f,saved=actor({INT=4,CON=6,WIL=4})
  r:onLine("Usil Elf: Elves that worship knowledge")
  r:start()
  feed(r,"Aver Low Aver Great Good Good","Good Aver Good Low Aver")
  eq(#saved,1); eq(saved[1].race,"Usil Elf"); eq(saved[1].class,"RuneMage")
  r:onLine("reroll  done  ? help"); eq(#saved,1)
  f.tick(); feed(r,"Awful Poor Aver Superb Aver Good","Fair Low Aver Good Low")
  f.tick(); feed(r,"Poor Aver Poor Great Great Good","Aver Low Low Good Good")
  local report=r:insightReport()
  eq(report.count,3); eq(report.average,50); eq(report.best,53); eq(report.required,22)
  eq(report.rows[4].mode,"Great"); eq(report.rows[4].high,9); eq(report.rows[4].first,2)
  eq(report.rows[1].mode,"Tie"); eq(report.rows[2].prime,true); eq(report.rows[2].hits,1)
  eq(report.rows[6].hits,3); eq(report.rows[8].hits,1); eq(report.matches,0)
  eq(report.closest.number,1); eq(report.closest.short,1); eq(report.closest.misses,1)
  eq(#report.changes,2); eq(report.changes[1].name,"INT"); eq(report.changes[2].name,"WIL")
  local targets=report.targets; targets[2]=3; report.rows[2].high=99
  eq(r:insightReport({targets=targets}).matches,1); targets[8]=3
  eq(r:insightReport({targets=targets}).matches,2); eq(r:insightReport().rows[2].high,4)
  eq(r.cfg.min_stats.INT,4); eq(r.cfg.min_stats.WIL,4); eq(#f.sent,2); eq(#saved,3)
  assert(r:command("stats")); assert(f.messages[#f.messages]:find("All together 0/3",1,true))
  eq(r.state.active,true); f.tick(); eq(#f.sent,3); eq(f.sent[3],"reroll")
end)

test("417 roll example distinguishes separate highs from a joint hit and keeps the original target",function()
  local goals={3,7,6,8,8,8,5,7,5,4,7}; local highs={5,7,7,9,9,9,7,7,7,7,7}
  local first={354,48,74,7,10,27,22,67,17,11,209}
  local minima={}; for i,k in ipairs(Roller.order) do minima[k]=goals[i] end
  local r,f=actor(minima); r:start()
  -- Synthetic rows constrained to the screenshot's reported highs.
  for n=1,417 do
    local values={3,5,5,6,6,6,5,5,5,4,5}
    for i,roll in ipairs(first) do if roll==n then values[i]=highs[i] end end
    capture(r,table.concat(values))
  end
  local a=r:insightReport()
  eq(a.required,68); eq(a.count,417); eq(a.best,58); eq(a.matches,0)
  assert(Insights.headline(a):find("10 points short",1,true))
  for i,v in ipairs(a.rows) do eq(v.first,first[i]); eq(v.high,highs[i]); assert(v.hits>0) end
  assert(table.concat(f.messages," "):find("Each minimum has appeared separately",1,true))
  eq(r.cfg.min_stats.DEX,8); eq(r.state.active,true); eq(#f.sent,0)
end)

test("session only counts confirmed current rolls and resets across formats",function()
  local r,_,saved=actor(); r:start()
  r:onLine("STR INT WIS DEX AGI CON"); r:onLine("Poor Aver Poor Great Great Good")
  r:onLine("reroll  done  ? help"); eq(r:insightReport().count,0)
  r:onLine("CHA WIL PRE PER LUK"); eq(r:insightReport().count,0)
  local values={}; local names={"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","VOI","PER","APP"}
  for _,name in ipairs(names) do values[name]=4 end
  r:record(values,"creator",names); r:confirmSessionRoll("creator")
  eq(r:insightReport().count,0); eq(#saved,0)
  capture(r,"11111111111"); eq(r:insightReport().enabled,0); eq(#saved,0)
  r:reset(); eq(r:insightReport().count,0)
end)

test("pool slots are distinct from assigned stats in session and across restarts",function()
  local r,_,saved=actor({WIL=8,INT=9}); assert(r:command("build Usil Elf / RuneMage")); r:start()
  capture(r,"11111111119",true); capture(r,"11181111119",true); capture(r,"11111111119")
  local pool=r:insightReport({kind="pool"}); eq(pool.count,2); eq(pool.rows[1].name,"#1")
  eq(pool.rows[1].high,9); eq(pool.rows[2].hits,1); eq(pool.matches,1); eq(pool.rows[1].prime,false)
  local a=r:insightReport(); eq(a.count,1); eq(a.rows[1].high,1); eq(a.rows[11].high,9)
  local second=actor({WIL=8,INT=9}); second.insights.store=r.insights.store
  eq(second:insightReport({history=true,kind="pool"}).count,2)
  eq(second:insightReport({history=true,kind="stats"}).count,1)
  second:start(); assert(second:command("build Human / Fighter")); capture(second,"55555555555")
  local h=second:insightReport({history=true}); eq(h.groups,2); eq(h.class,"Fighter"); eq(h.count,1)
  local prev=second:insightReport({history=true,key=h.key,step=-1})
  eq(prev.class,"RuneMage"); eq(prev.count,1)
  second.cfg.logging_enabled=false; capture(second,"66666666666")
  eq(second:insightReport().count,2); eq(#saved,4)
  second:onDisconnect(); eq(second.context.class,nil); eq(second.context.race,nil)
end)

test("build suggestions only use real simultaneous outcomes, with enough observations",function()
  local r=actor({STR=7}); r:start()
  r:onLine("Fit for a RuneMage: Awful    primes: INT CON WIL")
  for i=1,99 do capture(r,i%2==1 and "32222929322" or "39222322322") end
  assert(r:insightReport({preset="balanced"}).notice)
  capture(r,"62222929322")
  for style,minimum in pairs({class=5,balanced=5,realistic=10,exceptional=1}) do
    local a=r:insightReport({preset=style}); eq(a.notice,nil); assert(a.matches>=minimum); assert(a.enabled>0)
    if style=="class" then eq(a.targets[1],0); eq(a.enabled,3) end
    eq(a.matches,r:insightReport({targets=a.targets}).matches)
  end
  eq(r.cfg.min_stats.STR,7); eq(r.cfg.min_stats.INT,nil)
end)

test("a broken local store cannot cancel a reroll or advertise saved observations",function()
  local r,f=actor()
  r.insights.store={load=function() error("unsafe path") end,append=function() error("write failure") end}
  assert(r:command("build Human / RuneMage")); r:start()
  feed(r,"Aver Low Aver Great Good Good","Good Aver Good Low Aver")
  eq(r:insightReport().count,1); eq(r:insightReport().storageError,true)
  eq(r:insightReport({history=true}).count,0); f.tick(); eq(f.sent[1],"reroll")
end)
