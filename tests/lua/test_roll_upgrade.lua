-- Offline creator output and a memory-only history. No Mudlet or profile.
local Roller=require("autoroller")
local Insights=require("roll_insights")
local prompt="reroll  done  ? help"
local arrange="<stat> <label> auto reset reroll done ? help"
local function actor(cfg)
  local io={messages={},sent={},results={},rows={}}
  function io:reportRoller(msg) self.messages[#self.messages+1]=msg end
  function io:schedule(_,fn) assert(not self.tick); self.tick=fn; return 1 end
  function io:cancelTimer() self.tick=nil end
  function io:fire() local f=assert(self.tick); self.tick=nil; f() end
  function io:sendCommand(cmd)
    self.sent[#self.sent+1]=cmd
    assert(cmd~="done" and cmd~="y")
    return true
  end
  local r=Roller.new(io,cfg or {target_total=99},nil,nil,nil,function(result)
    io.results[#io.results+1]=result
  end)
  r.insights.store={append=function(_,row) io.rows[#io.rows+1]=row; return true end,load=function() return io.rows end}
  assert(r:command("build Psycian / Psion"))
  return r,io
end

local function board(r,digits)
  local words={}
  for i=1,11 do words[i]=Roller.labels[tonumber(digits:sub(i,i))] end
  r:onLine("STR INT WIS DEX AGI CON"); r:onLine(table.concat(words," ",1,6))
  r:onLine("CHA WIL PRE PER LUK"); r:onLine(table.concat(words," ",7))
end
local function fit(r,rank)
  r:onLine("  \27[33mFit for a Psion: "..rank.."\27[0m    primes: INT WIS WIL ")
end
local function offer(r,digits,rank)
  board(r,digits)
  if rank then fit(r,rank) end
  assert(r:onLine(prompt))
end

test("confirmed game Fit belongs to exactly one offer including auto-start and redraws",function()
  for _,active in ipairs({false,true}) do
    local r,a=actor()
    if active then assert(r:start()) end
    fit(r,"Superb"); board(r,"66666666666"); fit(r,"Average")
    eq(#a.rows,0); eq(r:insightReport().bestFit,nil)
    if active then eq(r.state.last.fit,nil) end
    assert(r:onLine(prompt)); eq(r.state.last.fit,4); eq(a.rows[1].fit,4)
    fit(r,"Superb"); r:onLine(prompt); eq(#a.rows,1)
    a:fire(); offer(r,"55555555555")
    eq(a.rows[2].fit,nil); eq(r.state.last.fit,nil)
    a:fire(); offer(r,"55555555555","Good")
    local b=r:insightReport()
    eq(b.count,3); eq(b.best,66); eq(b.bestNumber,1); eq(b.bestTotalFit,4)
    eq(b.bestFit,6); eq(b.bestFitNumber,3); eq(b.bestFitTotal,55); eq(b.fitCount,2)
    local s=r:sessionSummary()
    eq(s.best_fit,6); eq(s.best_fit_roll,3); eq(s.best_fit_total,55); eq(s.best_total_fit,4)
    eq(#a.sent,2); eq(#a.results,0); eq(r.context.fit,nil)
    local h=r:insightReport({history=true})
    eq(h.bestFit,6); eq(h.sessions,1); eq(h.unknownSessions,0)
    assert(table.concat(Insights.lines(h,Roller.labels)," "):find("Best Fit #3",1,true))
  end
end)

test("Fit is discarded on interrupted, replaced, expired and non-matching boards",function()
  for _,active in ipairs({false,true}) do
    for _,interrupt in ipairs({"weak","reroll","timeout","replace","wrong prompt","switch","Assign","disconnect"}) do
      local r,a=actor()
      if active then r:start() end
      board(r,"77777777777"); fit(r,"Superb")
      if interrupt=="weak" then r:onLine("That set was too weak to offer -- rolling again.")
      elseif interrupt=="reroll" then r:onOutgoing("reroll")
      elseif interrupt=="timeout" then for _=1,9 do r:onLine("unrelated") end
      elseif interrupt=="wrong prompt" then r:onLine(arrange)
      elseif interrupt=="switch" then r:onLine("Fighter favors Strength, Manual Dexterity.")
      elseif interrupt=="Assign" then r:onLine("Potential [########........] Fit for a Psion: Superb primes: INT WIS WIL")
      elseif interrupt=="disconnect" then r:onDisconnect(); r:command("build Psycian / Psion") end
      if interrupt~="replace" then r:onLine(prompt) end
      eq(#a.rows,0)
      offer(r,"44444444444"); eq(#a.rows,1); eq(a.rows[1].fit,nil); eq(a.rows[1].values,"44444444444")
      eq(r:insightReport().bestFit,nil); eq(#a.sent,0)
    end
  end
end)

test("minimum Fit rejects known low grades, pauses on uncertainty, and never auto-accepts",function()
  for _,variant in ipairs({"absent","duplicate","malformed","wrong class","manual build","conflict"}) do
    local r,a=actor({target_total=65,minimum_fit=6})
    offer(r,"66666666666","Fair"); a:fire()
    board(r,"22222222222")
    if variant=="duplicate" then fit(r,"Good"); fit(r,"Good")
    elseif variant=="malformed" then fit(r,"Good"); fit(r,"Mystery")
    elseif variant=="wrong class" then r:onLine("Fit for a Fighter: Good primes: STR DEX")
    elseif variant=="manual build" then fit(r,"Great"); r:command("build Human / Fighter")
    elseif variant=="conflict" then fit(r,"Good"); fit(r,"Poor") end
    assert(r:onLine(prompt)); eq(r.state.active,false); eq(r.state.result_held,true)
    eq(a.tick,nil); eq(#a.sent,1); eq(a.sent[1],"reroll"); eq(#a.results,0)
    eq(r.state.last.fit,nil); eq(r:insightReport().firstStop.kind,"review")
    assert(r:waitReason():find("manual review",1,true)); eq(r:sessionSummary().phase,"Review Fit")
    assert(table.concat(a.messages," "):find("manual review",1,true))
    assert(r:onOutgoing("reroll")); r:command("build Psycian / Psion")
    offer(r,"66666666666","Good"); eq(#a.results,1); eq(a.results[1].roll.fit,6); eq(#a.sent,1)
  end
end)

test("an unoffered table replacement spends only one roll of the cap",function()
  local r,a=actor({target_total=99,max_rolls=2})
  r:start(); board(r,"77777777777"); fit(r,"Superb")
  offer(r,"44444444444","Fair")
  eq(r.state.rolls,1); eq(r.state.best.total,44); eq(r.state.sum,44); eq(r.state.last.fit,5)
  eq(r:insightReport().firstStop,nil)
  a:fire(); offer(r,"66666666666","Good")
  eq(r.state.rolls,2); eq(r.state.active,false); eq(#a.sent,1)
  eq(r:insightReport().firstStop.kind,"cap")
end)

test("Fit setting validation, cap before override and manual Assign guard",function()
  local r,a=actor({target_total=77,hard_stop=55,max_rolls=1})
  r.inAssign=function() return true end
  local ok,err=r:start(); eq(ok,nil); eq(err,"Assign is manual."); eq(r.state.active,false)
  eq(a.messages[#a.messages],"Assign is manual. Choose a rolling method first.")
  r.inAssign=function() return false end
  assert(r:command("set fit 6")); eq(r.cfg.minimum_fit,6)
  for _,v in ipairs({0,10,3.5,"no"}) do eq(r:configure({minimum_fit=v}),nil); eq(r.cfg.minimum_fit,6) end
  offer(r,"55555555555"); eq(#a.results,0); eq(a.tick,nil); eq(r.state.result_held,false)
  local b=r:insightReport()
  eq(b.hard,1); eq(b.normal,0); eq(b.reviews,0); eq(b.first.kind,"hard"); eq(b.firstHold,nil); eq(b.firstStop.kind,"cap")
  assert(r:configure({max_rolls="off"})); r:start(); offer(r,"55555555555")
  eq(#a.results,1); eq(a.results[1].reason,"hard stop 55")
  assert(r:command("set fit off")); eq(r.cfg.minimum_fit,nil); eq(Roller.minimumsOnlyPreset().minimum_fit,"off")
  eq(#a.sent,0)
end)

test("Fit and rule replay count independent offers separately from the first safety stop",function()
  local r,a=actor()
  offer(r,"44444444444"); a:fire()
  offer(r,"56666666666","Good"); a:fire()
  offer(r,"67777777777","Low")
  local rules={target_total=60,hard_stop=75,minimum_fit=6}
  local q={targets={5,6,0,0,0,0,0,0,0,0,0},rules=rules}
  local b=r:insightReport(q)
  eq(b.matches,2); eq(b.qualified,2); eq(b.hard,1); eq(b.normal,1); eq(b.first.number,2)
  eq(b.firstStop.kind,"review"); eq(b.firstHold,nil); eq(b.qualifiedGood,1); eq(b.qualifiedFit,2)
  eq(b.saved.qualified,0); eq(b.saved.first,nil); eq(r.cfg.minimum_fit,nil)
  rules.minimum_fit=0; rules.max_rolls=2
  b=r:insightReport(q); eq(b.firstStop.kind,"cap"); eq(b.firstHold,nil); eq(b.qualified,2)
  rules.max_rolls=0; q.targets[1]=7
  b=r:insightReport(q); eq(b.matches,0); eq(b.qualified,1); eq(b.firstHold.number,3)
  eq(b.blocked.total,1); eq(b.blocked.stats,1); eq(b.blocked.fit,0)
  assert(b.firstHold.reason:find("STR missed Great",1,true))
  rules.require_min_stats_to_stop=false
  b=r:insightReport(q); eq(b.qualified,2); eq(b.firstHold.number,2)
  rules.target_total=0
  b=r:insightReport(q); eq(b.normal,0); eq(b.hard,1)
  rules.hard_stop=0
  b=r:insightReport(q); eq(b.qualified,0); eq(b.firstStop.kind,"unreachable")
  eq(#a.sent,2); eq(#a.results,0)
end)

test("pool qualification ignores Fit and respects placement mode, counts and overrides",function()
  local r,a=actor({target_total=99,minimum_fit=9,use_min_stats=true,min_stats={STR=7,INT=7},arrange_mode="minimums"})
  for i=1,2 do
    if i==2 then a:fire() end
    r:onLine(i==1 and "Pool: Great Good Fair Fair Fair Fair Fair Fair Fair Fair Fair" or
      "Pool: Great Great Fair Fair Fair Fair Fair Fair Fair Fair Fair")
    fit(r,"Awful"); assert(r:onLine(arrange)); eq(a.rows[i].fit,nil)
  end
  local q={draft={target_total=1,minimum_fit=9,min_stats={STR=7,INT=7},use_min_stats=true,arrange_mode="minimums",require_min_stats_to_stop=false}}
  local b=r:insightReport(q)
  eq(b.bestFit,nil); eq(b.fitCount,0); eq(b.reviews,0); eq(b.matches,1); eq(b.qualified,1)
  eq(b.firstHold.number,2); eq(#b.placement.plan,2); eq(#b.placement.remaining,9)
  q.draft.arrange_mode="game_auto"; eq(r:insightReport(q).qualified,2)
  q.draft.minimum_greats=2; eq(r:insightReport(q).qualified,1)
  q.draft.minimum_good_plus=3; eq(r:insightReport(q).qualified,0)
  q.draft.hard_stop=58; eq(r:insightReport(q).hard,2)
  eq(#a.sent,1); eq(a.sent[1],"reroll")
end)

test("locked priorities constrain joint suggestions, presets and sample comparisons",function()
  local r,a=actor({target_total=99,use_min_stats=true,min_stats={STR=5,INT=6,CON=5,WIL=6,LUK=5}})
  offer(r,"55555556555","Fair"); a:fire()
  offer(r,"46655456554","Good"); a:fire()
  offer(r,"46755457554","Great")
  local q={locks={INT=true,WIL=true},rules={target_total=53}}
  local b=r:insightReport(q)
  eq(b.qualified,0); eq(#b.changes,0)
  local s=b.suggestion
  eq(s.number,3); eq(#s.changes,3); eq(s.extra,2); eq(s.extraQualified,2); eq(s.extraGood,2)
  eq(s.targets[2],6); eq(s.targets[8],6)
  q.locks.STR=true; eq(r:insightReport(q).suggestion,nil)
  q.locks.STR=nil
  for i=4,100 do a:fire(); offer(r,"46655456554","Good") end
  q.preset="balanced"; b=r:insightReport(q)
  eq(b.targets[2],6); eq(b.targets[8],6); assert(b.matches>=5)
  q.locks.STR=true; q.preset="class"
  b=r:insightReport(q); assert(b.notice); eq(b.targets[1],5)
  eq(r.cfg.min_stats.STR,5); eq(r.cfg.target_total,99)
  r:command("stop"); r:start(); r:command("build Human / Psion"); offer(r,"66666666666","Good")
  a.rows[#a.rows+1]={race="Human",class="Psion",kind="stats",values="66666666666",primes=""}
  b=r:insightReport({history=true,rules={target_total=53}})
  eq(#b.comparisons,2); eq(b.count,2); eq(b.sessions,1); eq(b.unknownSessions,1); eq(b.fitCount,1)
  eq(b.comparisons[1].qualified,2); eq(b.comparisons[2].count,100); eq(b.comparisons[2].qualified,0)
  b.comparisons[1].first.number=99; eq(r:insightReport({history=true,rules={target_total=53}}).first.number,1)
end)

-- Attach the real panel to tiny label/input doubles so the callback and
-- lifecycle checks run even when no native UI or full HUD is available.
local function panel(r,width)
  local View={}
  local function widget()
    local w={}
    function w:setClickCallback(cb) self.click=cb end
    function w:hide() self.visible=false end
    function w:raise() end
    function w:setStyleSheet(style) self.style=style end
    function w:echo(html) self.html=html end
    function w:print(text) self.text=text end
    function w:getText() return self.text end
    return w
  end
  require("roll_insights_view").attach(View,{
    label=widget,
    safeText=function(s) return (s:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;")) end,
    place=function(item,x,y,w,h) item.visible=true; item.x=x; item.y=y; item.width=w; item.height=h end
  })
  function View.withFont(text) return text end
  function View.raiseCards() end
  function View:stopRollerAlertPreview() end
  function View:layoutRollerSettings()
    if self.roller_insight_request then return self:layoutRollInsights(width,400,12) end
    return true
  end
  local v=setmetatable({roller_settings_visible=true,layout={},roller_panel={},roller_fields={},roller_status=widget(),
    geyser={ScrollBox={new=widget}},settings={theme={text="white",accent="gold",jade="green",muted="grey",border="black"}},
    roller_draft={min_stats={},use_min_stats=true,require_min_stats_to_stop=true,arrange_mode="manual"}},{__index=View})
  for _,k in ipairs(Roller.order) do
    v.roller_fields[k]={input=widget()}
    v.roller_fields[k].input:print(tostring(r.cfg.min_stats[k] or "off"))
  end
  for k,value in pairs({target_total=53,hard_stop="off",minimum_fit="off",max_rolls="off",log_folder="untouched"}) do
    v.roller_fields[k]={input=widget()}; v.roller_fields[k].input:print(tostring(value))
  end
  v.options_action_callback=function(action,q)
    if action=="roller_builds" then
      v.buildReads=(v.buildReads or 0)+1
      return v.builds
    end
    eq(action,"roller_insights")
    local report=r:insightReport(q)
    report.assign_lines=v.lines
    return report
  end
  v:createRollInsights()
  return v
end

test("Roll Insights renders escaped Assign lines, protects locked targets and copies only to draft",function()
  for _,width in ipairs({320,420,620,820}) do
    local r,a=actor({target_total=99,use_min_stats=true,min_stats={INT=6,WIL=6,STR=5,CON=5,LUK=5}})
    offer(r,"46655456554","Good")
    local v=panel(r,width)
    v.lines={"Assign <manual> & help","INT Great"}
    assert(v.roller_insight_tab.click())
    local items=v.roller_insight_items
    assert(items.assign1.html:find("&lt;manual&gt; &amp; help",1,true)); assert(items.assign2.y<items.session.y)
    assert(items.saved.html:find("99",1,true)); assert(items.rules.html:find("53",1,true))
    assert(items.fit.html:find("Good",1,true))
    v.lines={}
    assert(items.lock2.click()); eq(items.assign1.visible,false); eq(items.down2.click(),false)
    eq(v.roller_insight_result.targets[2],6); assert(items.pin.click())
    assert(items.suggest.click()); eq(v.roller_insight_result.qualified,1)
    assert(items.recall.click()); eq(v.roller_insight_result.qualified,0)
    assert(items.suggest.click()); assert(items.minimum_fitToggle.click())
    eq(v.roller_insight_result.rules.minimum_fit,6)
    assert(items.minimum_fitMore.click()); eq(v.roller_insight_result.qualified,0)
    eq(v.roller_insight_result.blocked.fit,1)
    assert(items.minimum_fitLess.click()); assert(items.require.click())
    assert(items.pool.click()); eq(items.fit.visible,false); eq(items.minimum_fitToggle.visible,false)
    assert(items.stats.click()); eq(v.roller_insight_result.rows[2].locked,true)
    eq(v.roller_insight_result.targets[1],4)
    assert(items.history.click()); eq(v.roller_insight_result.qualified,1)
    assert(items.session.click()); eq(v.roller_insight_result.qualified,1)
    for _,item in pairs(items) do
      if item.visible then
        assert(item.x>=0 and item.y>=0 and item.width>0 and item.x+item.width<=width)
      end
    end
    assert(items.copy.click()); eq(v.roller_insight_request,nil); eq(items.assign1.visible,false)
    eq(v.roller_fields.target_total.input:getText(),"53"); eq(v.roller_fields.log_folder.input:getText(),"untouched")
    eq(v.roller_fields.minimum_fit.input:getText(),"6"); eq(v.roller_draft.require_min_stats_to_stop,false)
    eq(v.roller_draft.min_stats.STR,4); eq(v.roller_draft.min_stats.INT,6)
    eq(r.cfg.min_stats.STR,5); eq(r.cfg.minimum_fit,nil); eq(r.cfg.target_total,99); eq(#a.sent,0)
    assert(v.roller_insight_tab.click()); assert(items.target_totalMore.click()); assert(items.back.click())
    eq(v.roller_fields.target_total.input:getText(),"53")
    v.roller_fields.target_total.input:print("not a number"); assert(v.roller_insight_tab.click())
    assert(items.warning.visible); eq(items.copy.visible,false); eq(v.roller_insight_result.rules.target_total,99)
  end
end)

test("sample frequency never treats a sparse run or missing Fit as the game's odds",function()
  local frequency=require("roll_insights").frequencyText
  eq(frequency({count=0}),nil)
  assert(frequency({count=101,reviews=0,qualified=7}):find("1 in 14.4",1,true))
  assert(frequency({count=101,reviews=0,qualified=0}):find("limit",1,true))
  assert(frequency({count=20,reviews=0,qualified=7}):find("Too few",1,true))
  assert(frequency({count=120,reviews=2,qualified=7}):find("unavailable",1,true))
end)

local function sampleRace(io,n,race,class,fit,primes,session,kind)
  for _=1,n do
    io.rows[#io.rows+1]={kind=kind or "stats",race=race,class=class,
      values="66666666666",session=session,primes=primes,fit=fit}
  end
end

test("target estimates use joint criteria, measured reroll intervals and the current preview only",function()
  local r,a=actor({target_total=99,use_min_stats=true,min_stats={INT=7,WIS=7}})
  local now=100
  function a:chatSoundTime() return now end
  local q={rules={target_total=53,hard_stop=58,minimum_fit=6}}
  for i=1,100 do
    if i>1 then a:fire(); now=now+.25 end
    -- Five joint hits also meet the hard stop. The sixth misses Fit.
    offer(r,i<=6 and "57755555555" or i%2==0 and "67666666666" or "55755555555",i==6 and "Fair" or "Good")
    if i==99 then
      local small=r:insightReport(q)
      eq(small.prediction.rolls,nil); assert(Insights.predictionText(small):find("Small sample",1,true))
    end
  end
  local report=r:insightReport(q)
  local p=report.prediction
  eq(report.overrideOnly,48); eq(report.matches,6); eq(p.count,100); eq(p.hits,5)
  eq(p.rolls,20); eq(p.intervals,99); eq(p.perMinute,240); eq(p.seconds,5)
  assert(table.concat(Insights.lines(report,Roller.labels)," "):find("5/100 comparable rolls",1,true))
  p.hits=99; q.rules.require_min_stats_to_stop=false
  eq(r:insightReport(q).prediction.hits,5)
  local v=panel(r,320)
  v.roller_fields.minimum_fit.input:print("6"); v.roller_fields.hard_stop.input:print("58")
  assert(v:openRollInsights(false))
  local items=v.roller_insight_items
  assert(items.prediction.html:find("INT 7+, WIS 7+",1,true))
  local function prediction() return (items.prediction.html:gsub("<br>"," ")) end
  assert(prediction():find("20.0 rolls · 5 s at 240.0 rolls/min",1,true))
  assert(items.prediction.html:find("<br>",1,true))
  assert(items.prediction.y+items.prediction.height<=items.qualify.y)
  assert(items.up2.click()); assert(prediction():find("No hits yet",1,true))
  eq(v.roller_insight_result.prediction.seconds,nil)
  assert(items.pool.click()); eq(items.prediction.visible,false)
  eq(r.cfg.target_total,99); eq(r.cfg.min_stats.INT,7); eq(#a.sent,99); eq(#a.results,0)
  assert(a.tick); eq(r.state.active,true)
end)

test("estimates filter history by build, primes, method and Fit and never borrow another race's pace",function()
  local r,a=actor({target_total=99,use_min_stats=true,min_stats={INT=6,WIS=6}})
  local now=0
  function a:epoch() return now end
  for i=1,6 do
    if i>1 then a:fire(); assert(r:onOutgoing("reroll")); now=now+2 end
    offer(r,"66666666666","Good")
  end
  sampleRace(a,100,"Human","Psion",6,"INT WIS WIL","1")
  sampleRace(a,100,"Psycian","Fighter",6,"STR DEX","2")
  sampleRace(a,100,"Psycian","Psion",nil,"INT WIS WIL","3","pool")
  sampleRace(a,1,"Psycian","Psion",6,"STR DEX","4")
  sampleRace(a,1,"Psycian","Psion",6,"","4")
  sampleRace(a,1,"Psycian","Psion",6,"INT WIS WIL",nil)
  sampleRace(a,1,"Psycian","Psion",nil,"INT WIS WIL","4")
  sampleRace(a,94,"Psycian","Psion",6,"WIL INT WIS","5")
  sampleRace(a,1,"Psycian","Psion",nil,"STR DEX","6","pool")
  local q={history=true,key="psycian/psion",rules={target_total=50,minimum_fit=6}}
  local p=r:insightReport(q).prediction
  eq(p.count,100); eq(p.excluded,4); eq(p.hits,100); eq(p.seconds,2)
  local other=r:insightReport({history=true,key="human/psion",rules=q.rules})
  eq(other.prediction.count,100); eq(other.prediction.rolls,1); eq(other.prediction.seconds,nil)
  assert(Insights.predictionText(other):find("time unavailable",1,true))
  assert(r:onOutgoing("reroll")); now=now+3600; offer(r,"66666666666","Good")
  p=r:insightReport(q).prediction; eq(p.count,101); eq(p.seconds,nil)
  r:reset(); eq(r:insightReport(q).prediction.seconds,nil)
  q.kind="pool"; eq(r:insightReport(q).prediction,nil)
end)

test("estimates stay unavailable for sparse hits, disabled targets and unmeasurable pace",function()
  local r,a=actor({target_total=99,use_min_stats=true,min_stats={INT=7,WIS=7}})
  function a:epoch() return 123 end
  local q={rules={target_total=53}}
  for i=1,100 do
    if i>1 then a:fire() end
    offer(r,i<=4 and "57755555555" or "55755555555","Good")
  end
  local sparse=r:insightReport(q)
  eq(sparse.prediction.hits,4); eq(sparse.prediction.rolls,nil)
  assert(Insights.predictionText(sparse):find("Small sample",1,true))
  function a:epoch() error("clock unavailable") end
  a:fire(); offer(r,"57755555555","Good")
  local p=r:insightReport(q).prediction
  eq(p.count,101); eq(p.rolls,101/5); eq(p.seconds,nil); eq(#a.rows,101)
  q.rules.target_total=0
  assert(Insights.predictionText(r:insightReport(q)):find("unavailable",1,true))
  q.targets={}; eq(Insights.predictionText(r:insightReport(q)),nil)
end)

test("Race comparison needs 100 comparable in-place offers per race, ignoring other classes and unknowns",function()
  local r,io=actor({target_total=60})
  sampleRace(io,99,"Human","Psion",7,"INT WIS WIL","1")
  sampleRace(io,1,"Human","Psion",7,"INT WIS WIL",nil)
  sampleRace(io,1,"Human","Psion",7,"STR DEX","1")
  sampleRace(io,1,"Human","Psion",7,"","1")
  sampleRace(io,100,"Human","Fighter",6,"STR DEX","2")
  sampleRace(io,100,"Human","Psion",nil,"INT WIS WIL","2","pool")
  sampleRace(io,100,"Psycian","Psion",5,"WIS INT WIL","3")
  local q={history=true,sameClass=true,key="psycian/psion"}
  local comparison=r:insightReport(q).raceComparison
  eq(#comparison.rows,2); eq(comparison.ready,false); eq(comparison.eligible,1)
  eq(comparison.rows[1].count,99); eq(comparison.rows[1].excluded,3)
  eq(comparison.rows[2].qualified,nil)
  local stats={}
  for _,name in ipairs(Roller.order) do stats[name]=6 end
  stats.INT=8
  r.insights:record({order=Roller.order,stats=stats,fit=6},1,{race="Human",class="Psion",primes="WIS WIL INT"},true)
  comparison=r:insightReport(q).raceComparison
  eq(comparison.ready,true); eq(comparison.rows[1].sessions,2)
  eq(comparison.rows[1].qualified,100); eq(comparison.rows[1].goodFit,100)
  eq(comparison.rows[1].averages[1].name,"INT"); eq(comparison.rows[1].averages[1].value,6.02)
  eq(comparison.rows[2].goodFit,0)
  q.targets={0,8}; q.rules={minimum_fit=6,require_min_stats_to_stop=true}
  comparison=r:insightReport(q).raceComparison
  eq(comparison.rows[1].matches,1); eq(comparison.rows[1].qualified,1)
  eq(comparison.rows[2].qualified,0); eq(r.cfg.min_stats.INT,nil)
  eq(r:insightReport(q).raceComparison.rows[1].count,100)
  eq(#io.sent,0); eq(#io.rows,403)
  eq(r:insightReport({sameClass=true}).raceComparison,nil)
  eq(r:insightReport({history=true,sameClass=true,kind="pool"}).raceComparison,nil)
end)

test("Class spelling aliases count once, Fit gates and history replacement reset comparable samples",function()
  local r,io=actor({target_total=60})
  sampleRace(io,50,"Human","Rune Mage",7,"WIL INT","1")
  sampleRace(io,50,"Human","RuneMage",nil,"INT WIL","1")
  sampleRace(io,100,"Psycian","RuneMage",7,"INT WIL","2")
  local q={history=true,sameClass=true,key="human/runemage"}
  local comparison=r:insightReport(q).raceComparison
  eq(#comparison.rows,2); eq(comparison.ready,true)
  eq(comparison.rows[1].fitCount,50); eq(comparison.rows[1].sessions,1)
  q.rules={minimum_fit=6}
  comparison=r:insightReport(q).raceComparison
  eq(comparison.rows[1].count,50); eq(comparison.ready,false)
  io.rows={}; r.insights.history=nil
  sampleRace(io,3,"Human","RuneMage",7,"INT WIL","1")
  comparison=r:insightReport(q).raceComparison
  eq(comparison.rows[1].count,3)
  io.rows={}; r.insights.history=nil
  sampleRace(io,3,"Human","RuneMage",7,"","1")
  eq(#r:insightReport(q).raceComparison.rows,0)
end)

test("Compare races is confined to History in-place mode and hides stale rows at compact widths",function()
  for _,width in ipairs({320,620}) do
    local r,io=actor({target_total=60})
    sampleRace(io,100,"Human","Psion",7,"INT WIS WIL","1")
    sampleRace(io,100,"Psycian","Psion",5,"INT WIS WIL","2")
    local v=panel(r,width)
    assert(v:openRollInsights(true))
    local items=v.roller_insight_items
    assert(items.sameClass.click()); eq(items.raceRow1.visible,true)
    eq(items.sample1.visible,false); assert(items.raceHits1.html:find("100/100",1,true))
    assert(items.raceMeans2.html:find("INT 6.0",1,true))
    assert(items.pool.click()); eq(items.raceRow1.visible,false); eq(items.sameClass.visible,false)
    assert(items.stats.click()); assert(items.allBuilds.click())
    eq(items.sample1.visible,true); eq(items.raceRow1.visible,false)
    assert(items.session.click()); eq(items.sameClass.visible,false); eq(#io.sent,0)
  end
end)

test("Fit breakdown replays stop rules, includes unknowns and shows a single real qualifying offer",function()
  local r,io=actor({target_total=60,hard_stop=80,minimum_fit=5})
  local function row(digits,grade)
    io.rows[#io.rows+1]={values=digits,fit=grade,session="5",kind="stats",primes="WIS INT WIL",race="Psycian",class="Psion"}
  end
  row("99999999999",nil)
  row("44444444444",9)
  row("68666664666",6)
  row("66666668666",6)
  row("66666666666",nil)
  row("66666666666",4)
  local q={history=true}
  local s=r:insightReport(q)
  local grades,example=Insights.fitDetails(s,Roller.labels)
  eq(grades,"Superb 0/1 · Good 2/2 · Aver 0/1 · Unknown 1/2")
  eq(s.bestQualifiedFit.number,4); eq(s.bestQualifiedFit.total,68)
  assert(example:find("INT Good · WIS Good · WIL Excel",1,true))
  eq(s.qualified,3); eq(s.reviews,1)
  s.fitGrades[6].qualified=100; s.bestQualifiedFit.grade=2
  local second=r:insightReport(q);eq(second.fitGrades[6].qualified,2); eq(second.bestQualifiedFit.grade,6)
  q.rules={target_total=99,hard_stop=65,minimum_fit=9}
  local changed=r:insightReport(q)
  local text,best=Insights.fitDetails(changed,Roller.labels)
  assert(text:find("Aver 1/1",1,true)); assert(best:find("total override",1,true))
  eq(r.cfg.hard_stop,80); eq(#io.sent,0)
end)

test("Fit details do not leak between pools, summary, session and eligible comparisons",function()
  local r,io=actor({target_total=60})
  sampleRace(io,100,"Psycian","Psion",6,"WIS INT WIL","2")
  sampleRace(io,99,"Human","Psion",7,"INT WIS WIL","1")
  sampleRace(io,1,"Human","Psion",nil,"INT WIS WIL","3","pool")
  local v=panel(r,320); assert(v:openRollInsights(true))
  local items=v.roller_insight_items
  assert(items.fitBreakdown.click()); assert(items.fitGrades.html:find("Good 100/100",1,true))
  assert(items.sameClass.click());eq(items.race1Grades,nil);eq(items.race2Grades,nil)
  sampleRace(io,1,"Human","Psion",7,"INT WIS WIL","1")
  r.insights.history=nil; assert(v:refreshRollInsights())
  assert(items.race1Grades.html:find("Great 100/100",1,true))
  assert(items.race2Grades.html:find("Good 100/100",1,true))
  assert(items.race1Example.html:find("Best qualifying Fit Great",1,true))
  assert(items.pool.click()); eq(items.fitBreakdown.visible,false); eq(items.race1Grades.visible,false)
  eq(items.fitGrades.visible,false);eq(items.fitExample.visible,false)
  assert(items.stats.click()); assert(items.fitSummary.click());eq(items.race1Example.visible,false)
  assert(items.session.click()); eq(items.fitBreakdown.visible,false); eq(#io.sent,0)
end)

test("arranged Fit is only visible in the current pool session",function()
  local r=actor({target_total=99})
  r.state.placement={roll=5,fit=8,complete=true}
  local v=panel(r,320); assert(v:openRollInsights(false))
  local items=v.roller_insight_items
  assert(items.pool.click()); assert(items.finalPlacement.html:find("arranged pool #5",1,true))
  assert(items.history.click()); eq(items.finalPlacement.visible,false)
  assert(items.session.click()); eq(items.finalPlacement.visible,true)
  assert(items.stats.click()); eq(items.finalPlacement.visible,false)
  r.state.placement=nil
  assert(items.pool.click()); eq(items.finalPlacement.visible,false)
end)

test("named builds share the same sample and ignore preview edits without loading a draft",function()
  for _,width in ipairs({320,820}) do
    local r,io=actor({target_total=99,minimum_fit=9,use_min_stats=true,min_stats={INT=9}})
    sampleRace(io,2,"Psycian","Psion",6,"INT WIS WIL","1")
    sampleRace(io,1,"Psycian","Psion",nil,"INT WIS WIL","1")
    sampleRace(io,1,"Psycian","Psion",nil,"INT WIS WIL","2","pool")
    sampleRace(io,1,"Human","Psion",7,"INT WIS WIL","3")
    local v=panel(r,width)
    v.builds={
      {label="Both",config={target_total=64,hard_stop=65,minimum_fit=6,require_min_stats_to_stop=false,
        use_min_stats=true,min_stats={INT=9},arrange_mode="manual"}},
      {label="Hard only",config={hard_stop=66,use_min_stats=false,min_stats={},arrange_mode="manual"}},
      {label=string.rep("M",40),config={target_total=1,max_rolls=1,use_min_stats=true,min_stats={INT=6},
        arrange_mode="minimums",require_min_stats_to_stop=true}}
    }
    assert(v:openRollInsights(true))
    local items=v.roller_insight_items
    eq(v.buildReads,nil); assert(items.compareBuilds.click()); eq(v.buildReads,1)
    local function pair()
      local comparison=v.roller_insight_result.buildComparison
      return comparison[1],comparison[2]
    end
    local a,b=pair()
    eq(a.label,"Both"); eq(b.label,"Hard only"); eq(a.count,3); eq(b.count,3)
    eq(a.criteria,2); eq(a.overrideOnly,1); eq(b.criteria,0); eq(b.overrideOnly,3)
    eq(a.matches,0); eq(b.rules.minimum_fit,nil); eq(b.rules.target_total,nil)
    eq(items.buildNameA.y,items.buildNameB.y); assert(items.buildNameA.x+items.buildNameA.width<items.buildNameB.x)
    assert(items.buildMetric2A.html:find("Criteria 2",1,true)); assert(items.buildMetric3B.html:find("Override only 3",1,true))
    a.rules.min_stats.INT=1; b.firstStop.kind="bad"
    assert(items.down2.click()); assert(items.target_totalMore.click())
    a,b=pair(); eq(a.rules.min_stats.INT,9); eq(b.firstStop.kind,"hard")
    eq(a.criteria,2); eq(b.criteria,0); eq(v.buildReads,1)
    assert(items.buildANext.click()); a,b=pair()
    eq(a.index,3); eq(b.index,2); eq(a.criteria,3); eq(a.firstStop.kind,"cap")
    assert(items.buildBPrev.click()); a,b=pair()
    eq(a.index,3); eq(b.index,1); eq(b.criteria,2)
    assert(items.pool.click()); a,b=pair()
    eq(a.count,1); eq(b.count,1); eq(b.criteria,1); eq(b.reviews,0)
    assert(items.stats.click()); assert(items.next.click()); a,b=pair()
    eq(a.count,1); eq(b.count,1); eq(b.criteria,1)
    assert(items.session.click()); a,b=pair(); eq(a.count,0); eq(b.count,0)
    assert(items.compareBuilds.click()); eq(items.buildNameA.visible,false); eq(items.buildMetric1B.visible,false)
    assert(items.back.click()); eq(v.roller_fields.INT.input:getText(),"9"); eq(v.roller_fields.target_total.input:getText(),"53")
    eq(r.cfg.min_stats.INT,9); eq(r.cfg.target_total,99); eq(v.builds[1].config.min_stats.INT,9); eq(#io.sent,0)
  end
end)

test("saved build comparison handles unavailable, empty and single build snapshots",function()
  local r=actor({target_total=99})
  local v=panel(r,320); assert(v:openRollInsights(true))
  local items=v.roller_insight_items
  assert(items.compareBuilds.click()); eq(items.buildError.visible,true)
  v.builds={}; assert(items.compareBuilds.click()); eq(items.buildError.visible,false); eq(items.buildNeed.visible,true)
  assert(items.compareBuilds.click()); eq(items.buildNeed.visible,false)
  v.builds={{label="First",config={target_total=60}}}
  assert(items.compareBuilds.click()); eq(items.buildNeed.visible,true); eq(v.roller_insight_result.buildComparison,nil)
  assert(items.compareBuilds.click()); v.builds[2]={label="Second",config={target_total=70}}
  assert(items.compareBuilds.click()); eq(items.buildNameA.visible,true); eq(items.buildANext,nil)
  assert(items.back.click()); eq(items.buildNameA.visible,false)
end)

test("minimum edits and realistic total preview show criteria separately and do not change the draft",function()
  local r,io=actor({target_total=99,hard_stop=65,use_min_stats=true,min_stats={INT=7}})
  sampleRace(io,100,"Psycian","Psion",6,"INT WIS WIL","1")
  local v=panel(r,320)
  v.roller_fields.hard_stop.input:print("65")
  assert(v:openRollInsights(true))
  local items=v.roller_insight_items
  assert(items.change1.html:find("0 → 100 meet criteria",1,true))
  assert(items.down2.click()); assert(items.minimumChange.html:find("Override only 100 → 0",1,true))
  assert(items.minimumChange.html:find("Qualify 100 → 100",1,true))
  assert(items.goalAdvice.html:find("Suggested total 66",1,true)); assert(items.suggestGoal.click())
  eq(v.roller_insight_result.rules.target_total,66); eq(items.suggestGoal.visible,false)
  assert(items.up2.click()); assert(items.minimumChange.html:find("Criteria 100 → 0",1,true))
  assert(items.reset.click()); eq(items.minimumChange.visible,false)
  assert(items.down2.click()); assert(items.pool.click()); eq(items.minimumChange.visible,false)
  assert(items.stats.click()); eq(items.minimumChange.visible,false)
  assert(items.back.click()); eq(v.roller_fields.INT.input:getText(),"7"); eq(v.roller_fields.target_total.input:getText(),"53")
  eq(r.cfg.target_total,99); eq(r.cfg.min_stats.INT,7); eq(#io.sent,0)
end)
