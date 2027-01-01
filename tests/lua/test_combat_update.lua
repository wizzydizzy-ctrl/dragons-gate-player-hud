local Tactical=require("tactical")
local Posture=require("posture_tracker")
local Chat=require("chat_parser")
local View=require("view")
local Layout=require("layout")
local State=require("state")

local function tracker()
  local adapter={clock=100,notices=0}
  function adapter:epoch() return self.clock end
  function adapter:sendCommand() error("tracking must never send a game command") end
  local t=Tactical.new(adapter,function() adapter.notices=adapter.notices+1 end)
  t:onRoom(100)
  return t,adapter
end
local function report(t)
  t:onOutgoing("tac")
  for _,s in ipairs({"Standing in front of you at 2 UDs, is:","  Practice target",
      "Standing in front of you at 1 UD, is:","Practice target, practice target, Practice target and Practice target.",
      "Standing in this rank is:","You","Standing behind you at 1 UD, is:","A guard",
      "[9] 100/120 hp, 8/80 ftg >"}) do t:onLine(s) end
end

test("tactical groups within each rank only and publishes complete prompted snapshots",function()
  local t=tracker()
  t:onLine("Standing in this rank is:"); t:onLine("You"); t:onLine(">")
  eq(#t:status().ranks,0)
  report(t)
  local s=t:status()
  eq(s.stale,false); eq(s.age,0); eq(s.pending,false); eq(#s.ranks,4)
  eq(s.ranks[1].offset,2); eq(s.ranks[1].groups[1].count,1)
  eq(s.ranks[2].offset,1); eq(s.ranks[2].groups[1].count,4)
  eq(s.ranks[3].offset,0); eq(s.ranks[3].groups[1].name,"You")
  eq(s.ranks[4].offset,-1)
  s.ranks[1].groups[1].name="mutated"
  eq(t:status().ranks[1].groups[1].name,"Practice target")
  t:onOutgoing(" TAC "); t:onLine("\27[1mStanding in this rank is:\27[0m")
  t:onLine("You"); eq(#t:status().ranks,4)
  t:onLine(">"); eq(#t:status().ranks,1)
end)

test("tactical ignores unsolicited, malformed, interrupted, oversized and incomplete rosters",function()
  local t,a=tracker()
  report(t)
  for _,lines in ipairs({
    {"Standing in front of you at 2 UDs, is:","One",">"},
    {"Standing in this rank is:",">"},
    {"Standing in this rank is:","You","Standing in this rank is:","Duplicate",">"},
    {"Standing in this rank is:",'Someone says, "A guard"',">"},
    {"Standing in this rank is:","<bad>",">"},
    {"Standing in this rank is:",string.rep("x",2050),">"},
  }) do
    t:onOutgoing("tac")
    for _,line in ipairs(lines) do t:onLine(line) end
    eq(#t:status().ranks,4); eq(t:status().stale,true); eq(t:status().pending,false)
  end
  t:onOutgoing("tac"); t:onLine("Standing in this rank is:"); t:onLine("You")
  a.clock=a.clock+11; t:tick(); t:onLine(">")
  eq(t:status().pending,false); eq(#t:status().ranks,4); assert(t:status().failure)
  t:onOutgoing("tac"); t:onOutgoing("skill"); t:onLine("Standing in this rank is:"); t:onLine("You"); t:onLine(">")
  eq(#t:status().ranks,4)
end)

test("an empty manual TAC expires early without inventing a roster or refreshing old data",function()
  for _,prompt in ipairs({">","[9] 100/120 hp, 8/80 ftg >"}) do
    local t,a=tracker()
    report(t);a.clock=110;t:onOutgoing("tac");t:onLine(prompt)
    eq(t.pending,nil);eq(t.recorded,100);assert(t:status().stale)
    eq(t:status().failure,"No ranks returned")
    t:onLine("");t:onLine(prompt);t:onLine("");t:onLine(prompt)
    a.clock=113;t:tick()
    t:onLine("Standing in this rank is:");t:onLine("You");t:onLine(">")
    eq(t.recorded,113);eq(t:status().failure,nil);eq(#t:status().ranks,1)
    t:onOutgoing("tac");t:onLine("");t:onLine(">look");a.clock=116;t:tick()
    assert(t.pending)
  end
end)

test("late TAC headings cannot revive a read across a timeout, movement, combat or a new command",function()
  for _,case in ipairs({"timeout","movement","combat","command","reset"}) do
    local t,a=tracker()
    t:onOutgoing("tac");t:onLine(">")
    if case=="timeout" then a.clock=110
    elseif case=="movement" then t:onRoom(101)
    elseif case=="combat" then t:onLine("The guard attacks you!")
    elseif case=="command" then t:onOutgoing("look")
    else t:reset() end
    t:onLine("Standing in this rank is:");t:onLine("You");t:onLine(">")
    eq(t.ranks,nil);eq(t.pending,nil)
  end
end)

test("tactical freshness expires on time, movement and combat, clearing across rooms and sessions",function()
  local t,a=tracker()
  report(t); t:onRoom("100"); eq(t:status().stale,false)
  a.clock=129; eq(t:tick(),false); a.clock=130; eq(t:tick(),true)
  eq(t:status().stale,true); eq(t:tick(),false)
  for _,command in ipairs({"approach","retreat","north","attack target"}) do
    report(t); t:onOutgoing(command); eq(t:status().stale,true)
  end
  for _,line in ipairs({"You are knocked back!","You advance one rank.","The guard attacks you!"}) do
    report(t); t:onLine(line); eq(t:status().stale,true)
  end
  report(t); t:onLine("You begin concentrating on all your attacks!")
  t:onOutgoing("tac"); t:onLine("Standing in this rank is:"); t:onRoom({num=101})
  t:onLine("You"); t:onLine(">")
  eq(#t:status().ranks,0); eq(t:status().pending,false); eq(t:status().focus,true)
  t:reset(); eq(t:status().focus,nil); eq(t:status().hint,nil); eq(t:status().stale,false)
end)

test("tactical failure hints are brief and focus follows confirmed messages only",function()
  local t,a=tracker()
  t:onOutgoing("focus"); eq(t:status().focus,nil)
  t:onLine('Someone says, "You begin concentrating on all your attacks!"'); eq(t:status().focus,nil)
  t:onLine("\27[0m> You begin concentrating on all your attacks!"); eq(t:status().focus,true)
  for _,case in ipairs({
    {"You must move closer to your opponent's rank to engage in combat.","Approach"},
    {"You must retreat to that target.","Retreat"},
    {"You try, but find you don't have enough energy to do that!","No energy"},
    {"You cannot use your claws when both your hands are full.","Hands full"},
    {"You can't use your claws when both your hands are full.","Hands full"},
    {"You must stand up first!","Stand"},
  }) do
    t:onLine('Someone says, "'..case[1]..'"'); eq(t:status().hint,nil)
    t:onLine("[1] 10/20 hp, 0/20 ftg > "..case[1]); assert(t:status().hint:find(case[2],1,true))
    a.clock=a.clock+13; t:tick(); eq(t:status().hint,nil)
  end
  t:onLine("You must stand up first!"); t:onLine("You stand up."); eq(t:status().hint,nil)
  t:onLine("You no longer concentrate on all your attacks!"); eq(t:status().focus,false)
end)

test("combat prioritizes unconscious, confirms novice only, and keeps stance independent of recovery",function()
  local a={}
  function a:setPostureVariables(s) self.state=s end
  local p=Posture.new(a)
  p:onLine("You lose consciousness."); eq(a.state.sitting,true)
  p:onLine('Someone says, "You stand up."'); p:onLine("You must stand up first!")
  eq(p:status().unconscious,true)
  for _,cols in ipairs({1,2}) do
    local combat={stance="Frenzied",body_armor=4,dr=10,or_rating=20,novice_protected=true}
    local function render() return View.detailsContent(combat,{}, {accent="#fff"}, {details_columns=cols},p:status()) end
    local html=render()
    for _,v in ipairs({"Frenzied","Unconscious","Novice","4%","10","20"}) do assert(html:find(v,1,true),v) end
    eq(html:find("Sitting",1,true),nil)
    combat.novice_protected=false; eq(render():find("Novice",1,true),nil)
    combat.novice_protected=nil; eq(render():find("Novice",1,true),nil)
  end
  p:onLine("You regain consciousness."); eq(p:status().standing,false); eq(p:status().unconscious,false)
  for _,line in ipairs({"You stand up.","You are already standing!"}) do
    p:onLine("You pass out!"); eq(p:status().unconscious,true)
    p:onLine("> "..line); eq(a.state.unconscious,false); eq(a.state.standing,true); eq(a.state.sitting,false)
  end
  p:onLine("You lose consciousness."); p:reset()
  eq(a.state.sitting,nil); eq(a.state.standing,nil); eq(a.state.unconscious,nil)
end)

test("combat fumbles and alternate skill notices are anchored and keep chat categories",function()
  for _,line in ipairs({"The swing fumbles!","The attack fumbles.","The attack badly fumbles."}) do
    eq(assert(Chat.parse(line)).category,"COMBAT")
  end
  for _,line in ipairs({"You have improved your skill at the Martial Arts!",
      "You have improved your skill with your primary weapon!",
      "You are ready to train your skill in Blunt Weapons","You are ready to train your skill in First Aid.",
      "You now feel prepared to train further in Sharp Weapons."}) do
    eq(assert(Chat.parse(line)).category,"ALL")
    eq(assert(Chat.parse('Someone says, "'..line..'"')).category,"ROOM")
  end
  eq(Chat.parse("The sign reads: The swing fumbles!"),nil)
  eq(Chat.parse("You have improved your skill at !"),nil)
  eq(Chat.parse("You are ready to train your skill in "),nil)
end)

-- In-memory labels only. Exercise actual View layout, update and reload code.
local function combatView(tab,combined)
  local function noop() end
  local function widget(_,spec,parent)
    local w={container=parent,name=spec.name,hide=function(self) self.hidden=true end,
      show=function(self) self.hidden=false end,raise=function(self) self.raised=true end,
      move=function(self,x,y) self.x=x; self.y=y end,resize=function(self,x,y) self.width=x; self.height=y end,
      setClickCallback=function(self,f) self.click=f end,echo=function(self,s) self.message=s end,
      setToolTip=function(self,s) self.tooltip=s end,getText=function() return "" end,
      getSizeHint=function() return 80,100 end}
    for _,key in ipairs({"delete","setReleaseCallback","setStyleSheet","setFont","setFontSize","setAction",
      "print","clear","hecho","setWrap","setValue","enableScrollBar","disableHorizontalScrollBar"}) do w[key]=noop end
    return w
  end
  local fake={}
  for _,key in ipairs({"Label","ScrollBox","MiniConsole","Container","Mapper","CommandLine"}) do fake[key]={new=widget} end
  fake.Gauge={new=function(...)
    local g=widget(...); g.front=widget(...); g.back=widget(...); g.text=widget(...); return g
  end}
  local old=Geyser; Geyser=fake
  local ok,view=pcall(View.new,{version="test",view_contract=string.rep("a",64),view_settings_contract=string.rep("b",64),
    theme=require("defaults").theme,chat={visible=true},display={skills_runes_tab=tab,combine_skills_runes=combined}})
  Geyser=old
  assert(ok,view)
  return view
end

test("Tactical switches without sending and stays reachable in combined, stacked and narrow panes",function()
  local t=tracker(); report(t)
  local state=State.normalize({},{stat={novice_protected=true}})
  state.tactical=t:status(); state.tactical.hint="Stand up first"
  local v=combatView("runes",true); local refresh=0
  v:setOptionsActionCallback(function(action,key)
    if action=="skills_runes_tab" then return v:setSkillsRunesTab(key) end
    eq(action,"tactical_refresh"); refresh=refresh+1; return true
  end)
  v:applyLayout(Layout.compute(1920,1080)); v:update(state)
  assert(v.details.tooltip:find("Novice",1,true))
  state.combat.novice_protected=nil; v:update(state); eq(v.details.tooltip,"")
  eq(v.skills_runes_active,"runes"); eq(v.tactical.hidden,true)
  eq(v.tactical_refresh.click(),nil)
  local tab=v.right_list_tabs.tactical
  eq(tab.click(),"tactical"); eq(refresh,0)
  for _,size in ipairs({{1920,1080,true,"combined"},{1920,1080,false,"stacked"},
      {800,501,false,"tabbed"},{760,700,true,"compact-tabs"},{320,260,false,"compact-tabs"},{960,1000,true,"combined"}}) do
    v:setCombinedSkillsRunes(size[3]); v:applyLayout(Layout.compute(size[1],size[2])); v:update(state)
    eq(v.right_lists_presentation,size[4]); eq(v.right_list_tabs.tactical,tab)
    eq(tab.hidden,false); eq(tab.raised,true); eq(v.tactical.hidden,false); eq(v.tactical_output.hidden,false)
    eq(v.runes_output.hidden,true); eq(v.skills_output.hidden,size[4]~="stacked")
    eq(v.tactical_refresh.hidden,false); eq(v.tactical_content.hidden,false)
    assert(v.tactical_refresh.y+v.tactical_refresh.height<=v.tactical_content.y)
    assert(v.tactical_output.height>0 and v.tactical_output.y+v.tactical_output.height<=v.tactical.y+v.tactical.height)
    assert(v.tactical_content.message:find("×4",1,true))
    eq(v.settings.display.skills_runes_tab,"tactical")
  end
  eq(refresh,0); eq(v.tactical_refresh.click(),true); eq(refresh,1)
  state.tactical.pending=true; v:update(state); eq(v.tactical_refresh.click(),nil); eq(refresh,1)
  state.tactical={ranks={},focus=false}; v:update(state)
  eq(v.tactical_content.message:find("target",1,true),nil)
  eq(v.skills_runes_tabs.skills.click(),"skills"); eq(v.tactical.hidden,true); eq(refresh,1)
end)

test("tactical settings survive view reuse and a failed tab save leaves prior choices intact",function()
  for _,key in ipairs({"skills","runes","tactical"}) do
    local v=combatView(key,true)
    local t=tracker(); report(t)
    local state=State.normalize(); state.tactical=t:status()
    v:applyLayout(Layout.compute(1920,1080)); v:update(state)
    v:setOptionsActionCallback(function() return nil,"save failed" end)
    eq(v.right_list_tabs.tactical.click(),nil); eq(v.skills_runes_active,key)
    v.right_list_tabs.tactical:setClickCallback(function() error("old tab") end)
    v.tactical_refresh:setClickCallback(function() error("old refresh") end)
    assert(v:prepareForReuse(v.settings)); eq(v.skills_runes_active,key)
    eq(v.settings.display.skills_runes_tab,key); eq(v.tactical.hidden,key~="tactical")
    eq(v.right_list_tabs.tactical.click(),"tactical")
    eq(v.tactical_content.message:find("target",1,true),nil); eq(#state.tactical.ranks,4)
    eq(v.tactical_refresh.click(),nil)
    eq(v.skills_runes_tabs.runes.click(),"runes")
  end
end)

test("Tactical shows stale and declined requests, escapes labels and hides in impossibly short rails",function()
  local v=combatView("tactical",true)
  local state=State.normalize()
  state.tactical={ranks={{offset=0,groups={{name="<test>",count=1}}}},stale=true,reason="Movement",focus=false}
  v:applyLayout(Layout.compute(1920,1080)); v:update(state)
  for _,value in ipairs({"Stale","Movement","Focus","Off","&lt;test&gt;"}) do assert(v.tactical_content.message:find(value,1,true),value) end
  v:setOptionsActionCallback(function() return nil,"Busy" end)
  eq(v.tactical_refresh.click(),nil); assert(v.tactical_content.message:find("Busy",1,true))
  v:applyLayout(Layout.compute(960,260))
  eq(v.tactical.hidden,false); eq(v.tactical_output.hidden,false); eq(v.tactical_refresh.hidden,false)
  assert(v.tactical_output.height>0 and v.tactical_output.y+v.tactical_output.height<=260)
  v:applyLayout(Layout.compute(960,150))
  eq(v.tactical.hidden,true); eq(v.tactical_output.hidden,true); eq(v.tactical_refresh.hidden,true)
  v:applyLayout(Layout.compute(1920,1080))
  eq(v.tactical.hidden,false); eq(v.tactical_refresh.hidden,false)
end)

test("tac keeps the current rank when a target lookup error arrives before the prompt",function()
  for _,err in ipairs({"I don't see what you are referring to.",
      "\27[31mI don't see what you are referring to.\27[0m","I don't see what you are refering too"}) do
    local t=tracker()
    t:onOutgoing("tac")
    for _,line in ipairs({"Standing in this rank is:","Dace",err,">"}) do t:onLine(line) end
    local s=t:status()
    eq(#s.ranks,1); eq(#s.ranks[1].groups,1); eq(s.ranks[1].groups[1].name,"Dace")
    eq(s.pending,false); eq(s.stale,false); eq(s.failure,nil)
    t:onOutgoing("tac"); t:onLine("Standing in this rank is:"); t:onLine(err); t:onLine(">")
    s=t:status(); eq(s.stale,true); eq(s.ranks[1].groups[1].name,"Dace")
  end
end)

test("tac wraps long lists but never adds trailing notices, commands or combat prose to the roster",function()
  local t=tracker()
  t:onOutgoing("tac")
  for _,line in ipairs({"Standing in front of you at 3 UDs, is:",
      "practice target, practice target, practice","target, practice target,","practice target",
      "Standing in this rank is:","Dace","", "The practice target stands up.",
      "The 2nd practice target returns to center rank."," ** You are fully rested.","tac",">"}) do
    t:onLine(line)
  end
  local s=t:status()
  eq(#s.ranks,2); eq(#s.ranks[1].groups,1); eq(s.ranks[1].groups[1].count,5)
  eq(#s.ranks[2].groups,1); eq(s.ranks[2].groups[1].name,"Dace")
end)

local function practice(t,n)
  t:onLine("Standing in front of you at 5 UDs, is:")
  t:onLine(string.rep("practice target, ",n-1).."practice target")
  t:onLine("Standing in this rank is:")
  t:onLine("Dace")
end

test("tac in the practice room survives repeated tac and a combat queue before any prompt",function()
  local t=tracker()
  t:onOutgoing("tac")
  for _,count in ipairs({7,7,6}) do
    practice(t,count)
    t:onOutgoing("tac")
    local s=t:status()
    eq(#s.ranks,2); eq(s.pending,true); eq(s.ranks[1].offset,5)
    eq(s.ranks[1].groups[1].name,"practice target"); eq(s.ranks[1].groups[1].count,count)
    eq(s.ranks[2].groups[1].name,"Dace")
  end
  practice(t,6); t:onLine("")
  eq(t:status().pending,false)
  t:onLine("You throw your damaged simple wooden boomerang at the practice target!")
  for _,cmd in ipairs({"q c","attackmob","km","kill target","look"}) do t:onOutgoing(cmd) end
  t:onLine(">")
  local s=t:status()
  eq(s.stale,true); eq(s.reason,"Combat"); eq(s.failure,nil)
  eq(#s.ranks[2].groups,1); eq(s.ranks[1].groups[1].count,6)
end)

test("complete tac is kept when another command or combat arrives with no separator",function()
  for _,event in ipairs({"q c","kill target","north","You attack the practice target!"}) do
    local t=tracker()
    t:onOutgoing("tac"); practice(t,7)
    if event:match("^You") then t:onLine(event) else t:onOutgoing(event) end
    local s=t:status()
    eq(s.pending,false); eq(#s.ranks,2); eq(s.ranks[1].groups[1].count,7)
    eq(s.stale,event~="q c")
    if event=="north" then t:onRoom(101); eq(#t:status().ranks,0) end
  end
end)

test("promptless tac settles on the clock with trailing ranks and wrapped occupants",function()
  local t,a=tracker()
  t:onOutgoing("tac"); t:onLine(">"); practice(t,6)
  t:onLine("Standing behind you at 1 UD, are:")
  t:onLine("A guard,"); a.clock=101; t:tick()
  eq(t:status().pending,true); eq(#t:status().ranks,0)
  t:onLine("A guard"); t:tick(); eq(t:status().pending,true)
  a.clock=102; t:tick()
  local s=t:status()
  eq(s.pending,false); eq(s.failure,nil); eq(#s.ranks,3)
  eq(s.ranks[3].offset,-1); eq(s.ranks[3].groups[1].count,2)
  local n=a.notices
  t:onLine(">"); a.clock=103; t:tick(); eq(a.notices,n)
end)

test("an incomplete, expired or abandoned tac cannot replace saved ranks at a new boundary",function()
  for _,bad in ipairs({"","I don't see what you are referring to.","practice target,","<bad>"}) do
    local t,a=tracker()
    report(t); t:onOutgoing("tac")
    t:onLine("Standing in this rank is:"); t:onLine(bad); t:onLine("")
    a.clock=101; t:tick(); t:onOutgoing("q c")
    eq(#t:status().ranks,4)
    t:onOutgoing("tac"); practice(t,7); t:onLine("Standing behind you at 3 UDs, is:")
    t:onOutgoing("tac"); eq(#t:status().ranks,4)
    practice(t,6); a.clock=120; t:onOutgoing("tac"); eq(#t:status().ranks,4)
    practice(t,7); t:reset(); a.clock=121; t:tick(); eq(#t:status().ranks,0)
  end
end)

test("Tactical renders the last completed ranks while a new tac is waiting and after combat",function()
  local v=combatView("tactical",true)
  v:applyLayout(Layout.compute(1920,1080))
  local state=State.normalize({},{})
  local t=Tactical.new({epoch=function() return 42 end},function(snapshot)
    state.tactical=snapshot
    v:update(state)
  end)
  t:onOutgoing("tac"); practice(t,7); t:onOutgoing("tac")
  assert(v.tactical_refresh.message:find("WAITING",1,true))
  assert(v.tactical_content.message:find("×7",1,true))
  assert(v.tactical_content.message:find("Dace",1,true))
  practice(t,6); t:onOutgoing("kill target")
  assert(v.tactical_content.message:find("×6",1,true))
  assert(v.tactical_content.message:find("Stale",1,true))
  assert(v.tactical_refresh.message:find("REFRESH",1,true))
  assert(not v.tactical_content.message:find("×7",1,true))
end)

test("tactical summary compares confirmed same-room reports and keeps stale counts intact",function()
  local t=tracker()
  report(t)
  local s=t:status().summary
  eq(s.total,5);eq(s.nearest,1);eq(s.delta,nil)
  s.total=999
  t:onLine('Lira says, "The practice target falls into several pieces."')
  eq(t:status().stale,false)
  t:onLine("2 practice targets just wandered in behind you at 3 UDs!")
  eq(t:status().reason,"Targets changed");eq(t:status().summary.total,5)
  t:onOutgoing("tac")
  for _,l in ipairs({"Standing in this rank is:","Lira, practice target, practice target",">"}) do t:onLine(l) end
  s=t:status().summary;eq(s.total,2);eq(s.nearest,0);eq(s.delta,-3);eq(t:status().stale,false)
  t:onLine("The 2nd practice target falls into several pieces.");eq(t:status().stale,true)
  t:onRoom(200);eq(t:status().summary,nil)
  t:onOutgoing("tac")
  for _,l in ipairs({"Standing in this rank is:","Lira, goblin",">"}) do t:onLine(l) end
  s=t:status().summary;eq(s.total,2);eq(s.delta,nil);eq(s.practice,false)
end)

test("countdown updates the bar, footer and combat text without laying out the HUD",function()
  local v=combatView("skills",true)
  local state=State.normalize({},{})
  v:applyLayout(Layout.compute(1440,900));v:update(state)
  local function never() error("unrelated redraw") end
  v.applyLayout,v.renderSkills,v.renderInventory,v.updateClock=never,never,never,never
  v.room.echo,v.hp.setValue=never,never
  for n=9,0,-1 do
    assert(v:updateCountdown(n));eq(state.vitals.roundtime,n);eq(v.roundtime_remaining,n)
  end
  assert(v.bottom.message:find("READY",1,true))
  assert(v.details.message:find("READY",1,true))
end)
