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

local function history(cfg)
  local r=Roller.new({},cfg)
  local rows={}
  r.insights.store={load=function() return rows end}
  local function add(digits,fit,kind)
    rows[#rows+1]={kind=kind or "stats",race="Human",class="Fighter",session="1",
      values=digits,fit=fit,primes="STR DEX"}
  end
  return r,add
end

local function counts(report,criteria,overrideOnly)
  eq(report.criteria,criteria); eq(report.overrideOnly,overrideOnly)
  eq(report.qualified,criteria+overrideOnly)
end

test("criteria take precedence in historical counts while a real hard stop still wins",function()
  local r,add=history({target_total=60,hard_stop=67,minimum_fit=6,use_min_stats=true,min_stats={STR=7}})
  add("77666666666",6) -- both
  add("76666555555",6) -- criteria alone
  add("67777777777",7) -- hard, missing STR
  add("66666666666",6) -- missing STR, below hard
  add("71111111111",6) -- meets STR, below goal
  add("79999999999",5) -- hard, low Fit
  add("78888888888")   -- hard, unknown Fit
  add("76666555555")   -- unknown Fit, no hard stop
  add("66666666666",5) -- low Fit as well as missing STR
  local a=r:insightReport({history=true})
  counts(a,2,3); eq(a.matches,6); eq(a.normal,2); eq(a.hard,3)
  eq(a.firstStop.kind,"hard"); eq(a.firstHold.number,1); eq(a.reviews,1)
  assert(Insights.stopText(a,Roller.labels):find("also meets criteria",1,true))
  eq(a.blocked.total,1); eq(a.blocked.fit,1); eq(a.blocked.stats,1)
  eq(a.fitGrades[6].normal,2); eq(a.fitGrades[6].hard,0); eq(a.fitGrades[0].hard,1)
  local _,_,overrides=Insights.fitDetails(a,Roller.labels)
  eq(overrides,"Great 1 · Fair 1 · Unknown 1")
  counts(a.comparisons[1],2,3)
  eq(#a.changes,1); counts(a.changes[1],4,2); eq(a.changes[1].matches,9)
  eq(a.suggestion.extraCriteria,2); eq(a.suggestion.extraQualified,1)
  eq(a.suggestion.overrideOnly,2)
  local b=r:insightReport({history=true,targets={6},minimumEdit={index=1,from=7}})
  counts(b,4,2); counts(b.minimumChange.before,2,3); counts(b.saved,2,3)
  local optional=r:insightReport({history=true,rules={require_min_stats_to_stop=false}})
  counts(optional,4,2); counts(optional.changes[1],4,2)
  local hard=r:insightReport({history=true,rules={target_total=0}})
  counts(hard,0,4); counts(hard.changes[1],0,4)
  local preset=Roller.minimumsOnlyPreset()
  preset.min_stats={STR=7}; preset.max_rolls=1
  local minimums=r:insightReport({history=true,draft=preset})
  counts(minimums,6,0); eq(minimums.firstStop.kind,"cap"); eq(minimums.firstHold,nil)
  eq(r.cfg.min_stats.STR,7); eq(r.cfg.target_total,60); eq(r.cfg.hard_stop,67)
end)

test("one lower minimum can turn an override into a criteria pass with zero new qualifiers",function()
  local r,add=history({target_total=60,hard_stop=67,use_min_stats=true,min_stats={STR=7}})
  add("67777777777",9)
  local a=r:insightReport({history=true})
  counts(a,0,1); counts(a.changes[1],1,0); eq(a.suggestion.extraQualified,0)
  eq(a.suggestion.extraCriteria,1); eq(a.suggestion.extraFit,0)
  local locked=r:insightReport({history=true,locks={STR=true}})
  eq(#locked.changes,0); eq(locked.suggestion,nil)
  local b=r:insightReport({history=true,targets={6}})
  counts(b,1,0); eq(b.firstStop.kind,"hard"); eq(b.bestQualifiedFit.kind,"normal")
  local _,detail=Insights.fitDetails(b,Roller.labels)
  eq(detail:find("total override",1,true),nil)
end)

test("sorted pool changes check count thresholds and placement, ignoring unconfirmed Fit",function()
  local r,add=history({target_total=60,hard_stop=67,minimum_fit=9,use_min_stats=true,
    min_stats={STR=7,INT=7},arrange_mode="minimums",require_min_stats_to_stop=false})
  add("77666666666",nil,"pool"); add("76666666666",nil,"pool"); add("66666666666",nil,"pool")
  local q={history=true,kind="pool"}
  local a=r:insightReport(q)
  counts(a,1,1); eq(a.reviews,0); eq(#a.changes,1); eq(a.changes[1].index,2)
  counts(a.changes[1],2,0)
  q.rules={minimum_greats=2}; counts(r:insightReport(q).changes[1],1,1)
  q.draft=Roller.minimumsOnlyPreset(); q.draft.min_stats={STR=7,INT=7}; q.rules=nil
  counts(r:insightReport(q),1,0)
  q.draft.arrange_mode="game_auto"; counts(r:insightReport(q),3,0)
end)

test("switching between builds with identical pool floors refreshes named placement failures",function()
  local r,add=history({target_total=99})
  add("66666666666",nil,"pool")
  local q={history=true,kind="pool",builds={
    {label="Strength",config={target_total=1,hard_stop=66,use_min_stats=true,min_stats={STR=7}}},
    {label="Goal",config={target_total=66}},
    {label="Intellect",config={target_total=1,hard_stop=66,use_min_stats=true,min_stats={INT=7}}}
  }}
  local a=r:insightReport(q).buildComparison[1]
  assert(a.firstStop.reason:find("STR cannot reach",1,true)); counts(a,0,1)
  q.buildA=3
  local b=r:insightReport(q).buildComparison[1]
  assert(b.firstStop.reason:find("INT cannot reach",1,true)); counts(b,0,1)
end)

test("realistic goals use joint observed support with current Fit and minimums, never override totals alone",function()
  local r,add=history({target_total=90,hard_stop=80,minimum_fit=6,use_min_stats=true,min_stats={STR=7}})
  for _=1,8 do add("77777777777",6) end
  for _=1,2 do add("76666666666",7) end
  for _=1,40 do add("99999999999") end
  for _=1,49 do add("69999999999",9) end
  eq(r:insightReport({history=true}).suggestedGoal,nil)
  add("69999999999",9); r.insights.history=nil
  local a=r:insightReport({history=true})
  counts(a,0,90); eq(a.suggestedGoal.target,67); eq(a.suggestedGoal.criteria,10)
  local b=r:insightReport({history=true,rules={target_total=a.suggestedGoal.target}})
  counts(b,10,90)
  local c=r:insightReport({history=true,rules={minimum_fit=7}})
  eq(c.suggestedGoal.target,nil); eq(c.suggestedGoal.criteria,2)
  eq(r:insightReport({history=true,rules={target_total=1}}).suggestedGoal,nil)
  eq(r:insightReport({history=true,rules={target_total=0}}).suggestedGoal,nil)
  eq(r.cfg.target_total,90); eq(r.cfg.min_stats.STR,7)
end)

test("growing samples replay both sides of a minimum edit and keep named builds detached",function()
  local r=Roller.new({},{target_total=60,hard_stop=65,use_min_stats=true,min_stats={STR=7}})
  local q={targets={6},minimumEdit={index=1,from=7},builds={
    {label="One",config=r.cfg},{label="Two",config={target_total=1,use_min_stats=true,min_stats={STR=6}}}
  }}
  local stats={}
  for _,name in ipairs(Roller.order) do stats[name]=6 end
  local context={race="Human",class="Fighter"}
  r.insights:record({order=Roller.order,stats=stats},1,context,false)
  local a=r:insightReport(q)
  counts(a,1,0); counts(a.minimumChange.before,0,1)
  a.rules.min_stats.STR=9; a.buildComparison[1].rules.min_stats.STR=1
  r.insights:record({order=Roller.order,stats=stats},2,context,false)
  local b=r:insightReport(q)
  counts(b,2,0); counts(b.minimumChange.before,0,2)
  counts(b.buildComparison[1],0,2); counts(b.buildComparison[2],2,0)
  eq(b.buildComparison[1].rules.min_stats.STR,7); eq(r.cfg.min_stats.STR,7)
end)
