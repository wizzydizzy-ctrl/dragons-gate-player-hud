local Roller=require("autoroller")
local function fake()
  local f={messages={},sent={},timers={},next=0}
  function f:reportRoller(value) self.messages[#self.messages+1]=value end
  function f:schedule(delay,fn) self.next=self.next+1; self.timers[self.next]={delay=delay,fn=fn}; return self.next end
  function f:cancelTimer(id) self.timers[id]=nil end
  function f:sendCommand(value) self.sent[#self.sent+1]=value end
  return f
end
local legacyHeader=" Str   Int   Wis   Dex   Agi   Con   Cha   Wil   Voi   Per   App"
local legacyPrompt="Use this body ? Y,n"
local firstHeader="  STR         INT         WIS         DEX         AGI         CON"
local secondHeader="  CHA         WIL         VOI         PER         APP         MP"
local currentSecondHeader="  CHA         WIL         VOI         PER         APP"
local updatedSecondHeader="  CHA         WIL         PRE         PER         LUK"
local creatorPrompt="reroll  done  ? help"
local arrangePrompt="<stat> <label>  auto  clear  reroll  done  ? help"
local arrangeResetPrompt="<stat> <label>  auto  reset  reroll  done  ? help"
local function poolLine(labels) return #labels==0 and "Pool: (empty)" or "Pool: "..table.concat(labels," ") end
local function removeLabel(labels,label)
  for index,value in ipairs(labels) do if value:lower()==label:lower() then table.remove(labels,index); return true end end
  return false
end
local function newRoll(r,first,second)
  assert(r:onLine(firstHeader)); assert(r:onLine(first)); r:onLine(""); assert(r:onLine(secondHeader)); assert(r:onLine(second))
end
local function currentRoll(r,first,second)
  assert(r:onLine(firstHeader)); assert(r:onLine(first)); r:onLine(""); assert(r:onLine(currentSecondHeader)); assert(r:onLine(second))
end
local function updatedRoll(r,first,second)
  assert(r:onLine(firstHeader)); assert(r:onLine(first)); r:onLine(""); assert(r:onLine(updatedSecondHeader)); assert(r:onLine(second))
end

test("RuneMage rolls 123-125 distinguish Great from Superb DEX in totals and session highs",function()
  local f=fake(); local r=Roller.new(f,{target_total=99,reroll_delay=0})
  assert(r:start())
  local samples={
    {"Aver Low Aver Great Good Good","Good Aver Good Low Aver",7,53},
    {"Awful Poor Aver Superb Aver Good","Fair Low Aver Good Low",9,47},
    {"Poor Aver Poor Great Great Good","Aver Low Low Good Good",7,50},
  }
  for index,sample in ipairs(samples) do
    updatedRoll(r,sample[1],sample[2])
    r:onLine("Fit for a RuneMage: Awful    primes: INT CON WIL")
    assert(r:onLine(creatorPrompt))
    local roll=r.state.last
    eq(roll.stats.DEX,sample[3]); eq(roll.total,sample[4])
    assert(r:rollText(roll):find("Total="..sample[4].."/99",1,true))
    assert(r:rollText(roll):find("DEX "..sample[3],1,true))
    if index<#samples then f.timers[r.state.timer].fn(); eq(f.sent[index],"reroll") end
  end
  local summary=r:sessionSummary()
  eq(summary.stats[4].label,"Superb"); eq(summary.stats[4].roll,2)
  eq(summary.best_total,53); eq(summary.average,50); eq(#f.sent,2)
end)

test("DEX minimums, normal targets and hard stops use the higher ranks",function()
  for _,sample in ipairs({{"Great",7},{"Excel",8},{"Excellent",8},{"Superb",9},{"Super",9}}) do
    local label,score=sample[1],sample[2]
    local f=fake(); local result
    local r=Roller.new(f,{target_total=68,use_min_stats=true,min_stats={DEX=8}},nil,nil,nil,function(event) result=event end)
    updatedRoll(r,"Good Good Good "..label.." Good Good","Good Good Good Good Good")
    assert(r:onLine(creatorPrompt)); eq(r.state.last.total,60+score)
    eq(r.state.result_held,score>=8); eq(#f.sent,0)
    if score>=8 then eq(result.roll.total,60+score); eq(result.roll.maximum,99) end
    assert(r:configure({target_total=1,min_stats={DEX=9}}))
    eq(r:qualified(r.state.last),score==9)
    assert(r:configure({target_total=99,hard_stop=68}))
    eq(r:qualified(r.state.last),score>=8)
  end
end)

test("minimum placements use Superb and Excel and verify the remaining pool",function()
  local f=fake(); local r=Roller.new(f,{target_total=72,arrange_mode="minimums",use_min_stats=true,
    min_stats={DEX=9,INT=8},minimum_greats=3,minimum_good_plus=11})
  assert(r:onLine("Pool: Superb Excel Great Good Good Good Good Good Good Good Good"))
  assert(r:onLine(arrangeResetPrompt)); eq(r.state.last.total,72); eq(r.state.last.maximum,99)
  eq(f.sent[1],"dex superb")
  assert(r:onLine("DEX placed: Superb.")); assert(r:onLine("Pool: Excel Great Good Good Good Good Good Good Good Good"))
  assert(r:onLine(arrangeResetPrompt)); eq(f.sent[2],"int excel")
  assert(r:onLine("INT placed: Excellent.")); assert(r:onLine("Pool: Great Good Good Good Good Good Good Good Good"))
  assert(r:onLine(arrangeResetPrompt)); eq(f.sent[3],"auto")
  updatedRoll(r,"Good Excel Good Superb Good Good","Great Good Good Good Good")
  assert(r:onLine("Pool: (empty)")); assert(r:onLine(arrangeResetPrompt))
  eq(r.state.active,false); eq(r.state.result_notified,true); eq(#f.sent,3)
end)

test("updated roll in place captures PRE and LUK and sends only one confirmed reroll",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,reroll_delay=0,auto_start_on_name=true})
  updatedRoll(r,"Good Excel Fair Aver Fair Fair","Low Fair Fair Aver Awful")
  assert(r:onLine(creatorPrompt)); eq(r.state.rolls,1); eq(r.state.last.total,51)
  eq(r.state.last.stats.PRE,5); eq(r.state.last.stats.LUK,1)
  eq(r.state.last.stats.VOI,nil); eq(r.state.last.stats.APP,nil)
  local timer=r.state.timer; assert(timer and f.timers[timer]); eq(r:onLine(creatorPrompt),false)
  f.timers[timer].fn(); eq(#f.sent,1); eq(f.sent[1],"reroll")
  r:onLine("> reroll"); r:onLine("That set was too weak to offer -- rolling again.")
  updatedRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great")
  assert(r:onLine(creatorPrompt)); eq(r.state.rolls,2); eq(r.state.active,false); eq(#f.sent,1)
  assert(r.state.result_held); assert(f.messages[#f.messages-1]:find("manual done",1,true))
end)

test("updated arranged pool assigns PRE and LUK before asking the game to fill",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,auto_start_on_name=true,use_min_stats=true,arrange_mode="minimums",min_stats={PRE=7,LUK=6}})
  assert(r:onLine(firstHeader)); r:onLine("-- -- -- -- -- --"); r:onLine(updatedSecondHeader); r:onLine("-- -- -- -- --")
  assert(r:onLine("Pool: Great Good Good Good Good Good Fair Fair Fair Fair Fair"))
  assert(r:onLine(arrangeResetPrompt)); eq(r.state.last.order[9],"PRE"); eq(r.state.last.order[11],"LUK")
  eq(f.sent[1],"pre great")
  assert(r:onLine("PRE placed: Great.")); assert(r:onLine("Pool: Good Good Good Good Good Fair Fair Fair Fair Fair"))
  assert(r:onLine(arrangeResetPrompt)); eq(f.sent[2],"luk good")
  assert(r:onLine("LUK placed: Good.")); assert(r:onLine("Pool: Good Good Good Good Fair Fair Fair Fair Fair"))
  assert(r:onLine(arrangeResetPrompt)); eq(f.sent[3],"auto")
  for _,command in ipairs(f.sent) do assert(command~="done") end
end)

test("assign method never sends a reroll without the exact rolling prompt",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,auto_start_on_name=true})
  r:onLine("Step 7 of 10 - Characteristics")
  updatedRoll(r,"Poor Poor Awful Awful Awful Awful","Awful Awful Awful Awful Awful")
  eq(r:onLine("raise <stat>  lower <stat>  reset  done  ? help"),false)
  eq(r.state.active,false); eq(#f.sent,0)
end)

test("manual start survives a creator choice of either rolling method",function()
  for _,method in ipairs({"2","3"}) do
    local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false})
    r:onLine("Step 7 of 10 - Characteristics"); assert(r:start())
    eq(r:onOutgoing(method),false); eq(r.state.active,true); eq(r.state.result_held,false)
    if method=="2" then
      assert(r:onLine("Pool: Good Good Good Good Good Good Good Good Good Good Good"))
    else
      updatedRoll(r,"Good Good Good Good Good Good","Good Good Good Good Good")
    end
    eq(r.state.rolls,1); eq(#f.sent,0)
  end
end)

test("legacy stat labels honor current slot minimums",function()
  local f=fake(); local r=Roller.new(f,{target_total=53,hard_stop=62,auto_start_on_name=true,
    use_min_stats=true,require_min_stats_to_stop=true,min_stats={PRE=5,LUK=5}})
  currentRoll(r,"Good Good Good Good Good Good","Good Good Awful Good Awful")
  assert(r:onLine(creatorPrompt)); eq(r.state.last.total,56)
  eq(r.state.active,true); eq(r.state.result_held,false)
  assert(r.state.timer); eq(#f.sent,0)
end)

test("old minimum commands update the renamed current stat slots",function()
  local f=fake(); local r=Roller.new(f,{target_total=53,use_min_stats=true,min_stats={PRE=5,LUK=5}})
  assert(r:set("VOI","7")); eq(r.cfg.min_stats.PRE,7); eq(r.cfg.min_stats.VOI,7)
  assert(f.messages[#f.messages]:find("formerly VOI",1,true))
  assert(r:set("APP","6")); eq(r.cfg.min_stats.LUK,6); eq(r.cfg.min_stats.APP,6)
  assert(r:set("PRE","off")); eq(r.cfg.min_stats.PRE,nil); eq(r.cfg.min_stats.VOI,nil)
end)

test("eleven-stat roll in place auto-starts and scores above 77",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=true})
  currentRoll(r,"Great Great Excel Superb Great Great","Great Great Great Great Great")
  assert(r:onLine(creatorPrompt)); eq(r.state.rolls,1); eq(r.state.last.total,80); eq(r.state.last.maximum,99); eq(r.state.last.stats.APP,7); eq(r.state.last.stats.MP,nil); eq(r.state.active,false); eq(#f.sent,0)
end)

test("manual start captures the current eleven-stat roll in place",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,reroll_delay=0,auto_start_on_name=false}); assert(r:start())
  currentRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low"); eq(r.state.rolls,1); assert(r:onLine(creatorPrompt)); f.timers[1].fn(); eq(#f.sent,1); eq(f.sent[1],"reroll")
end)

test("step seven banner does not cancel an explicit manual start",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,reroll_delay=0,auto_start_on_name=false}); assert(r:start())
  eq(r:onLine("Step 7 of 10 - Characteristics"),false); eq(r.state.active,true); eq(r.state.rolls,0); eq(r.state.phase,"observing")
  currentRoll(r,"Great Fair Good Aver Good Aver","Fair Fair Aver Low Aver")
  eq(r.state.rolls,1); eq(r.state.last.maximum,99)
end)

test("manual reroll redetects roll in place after a stale arrange protocol",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,reroll_delay=0,auto_start_on_name=false}); assert(r:start())
  r.state.protocol="arrange"; r.state.phase="waiting_new_roll"; r.state.awaiting_new_roll=true
  assert(r:onOutgoing("reroll")); eq(r.state.protocol,nil)
  currentRoll(r,"Great Fair Good Aver Good Aver","Fair Fair Aver Low Aver")
  eq(r.state.rolls,1); eq(r.state.last.protocol,"creator"); eq(r.state.last.maximum,99)
  assert(r:onLine(creatorPrompt)); local timer=r.state.timer; assert(timer and f.timers[timer]); f.timers[timer].fn(); eq(f.sent[1],"reroll")
end)

test("split characteristic header resynchronizes an active stale arrange protocol",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,reroll_delay=0,auto_start_on_name=false}); assert(r:start())
  r.state.protocol="arrange"; r.state.phase="waiting_new_roll"; r.state.awaiting_new_roll=true
  currentRoll(r,"Great Fair Good Aver Good Aver","Fair Fair Aver Low Aver")
  eq(r.state.rolls,1); eq(r.state.last.protocol,"creator"); eq(r.state.last.stats.STR,7); eq(r.state.last.stats.APP,4)
end)

test("current roll in place continues for fifty rejected rolls without duplicates",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,reroll_delay=0,auto_start_on_name=true})
  for index=1,50 do
    currentRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low")
    assert(r:onLine(creatorPrompt)); eq(r.state.rolls,index)
    local timer=r.state.timer; local pending=timer and f.timers[timer]; assert(pending); f.timers[timer]=nil; pending.fn(); eq(#f.sent,index); eq(f.sent[index],"reroll")
    assert(r:onLine("> reroll")); assert(r:onLine("reroll")); r:onLine(">"); if index%3==0 then r:onLine("That set was too weak to offer -- rolling again.") end; eq(#f.sent,index)
  end
end)

test("current roll and arrange accepts reset prompt and continues for fifty rejected pools",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,reroll_delay=0,auto_start_on_name=true,use_min_stats=false,arrange_mode="manual"})
  local pool="Pool: Good Good Fair Fair Fair Aver Aver Aver Low Low Poor"
  for index=1,50 do
    assert(r:onLine(pool)); assert(r:onLine(arrangeResetPrompt)); eq(r.state.rolls,index)
    local timer=r.state.timer; local pending=timer and f.timers[timer]; assert(pending); f.timers[timer]=nil; pending.fn(); eq(#f.sent,index); eq(f.sent[index],"reroll")
    assert(r:onLine("> reroll")); assert(r:onLine("reroll")); r:onLine(">"); if index%3==0 then r:onLine("That set was too weak to offer -- rolling again.") end; eq(#f.sent,index)
  end
end)

test("current pool capture ignores the placeholder assignment board",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,reroll_delay=0,auto_start_on_name=true,use_min_stats=false,arrange_mode="manual"})
  assert(r:onLine(firstHeader)); eq(r:onLine("-- -- -- -- -- --"),false); r:onLine(""); eq(r:onLine(currentSecondHeader),false); eq(r:onLine("-- -- -- -- --"),false)
  assert(r:onLine("Pool: Superb Excel Good Fair Aver Low Poor Good Fair Aver Low")); r:onLine("Fit for a Fighter: Awful    primes: STR DEX")
  assert(r:onLine(arrangeResetPrompt)); eq(r.state.rolls,1); eq(r.state.last.maximum,99); eq(r.state.last.total,55); eq(r.state.active,true); eq(r.state.timer~=nil,true)
end)

test("new creator buffers twelve ranks and auto-starts only at its decision prompt",function()
  local f=fake(); local r=Roller.new(f,{target_total=84,reroll_delay=.5,auto_start_on_name=true})
  newRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great Great")
  eq(r.state.active,false); eq(r.state.rolls,0); eq(r:onLine("Fit for a RuneMage: Great    primes: INT WIL MP"),false); eq(r.state.active,false)
  assert(r:onLine(creatorPrompt)); eq(r.state.active,false); eq(r.state.rolls,1); eq(r.state.last.total,84); eq(r.state.last.maximum,108); eq(r.state.last.stats.MP,7); eq(#f.sent,0)
  assert(f.messages[#f.messages-1]:find("manual done",1,true)); assert(f.messages[#f.messages]:find("MP 7",1,true))
end)

test("new creator accepts every rank from Awful through Great",function()
  local f=fake(); local r=Roller.new(f,{target_total=84,reroll_delay=0,auto_start_on_name=true})
  newRoll(r,"Awful Poor Low Aver Fair Good","Great Good Fair Aver Low Poor")
  assert(r:onLine(creatorPrompt)); eq(r.state.last.total,48); eq(r.state.last.stats.STR,1); eq(r.state.last.stats.MP,2)
  f.timers[1].fn(); eq(f.sent[1],"reroll")
end)

test("new creator requires the exact decision prompt before taking control",function()
  local f=fake(); local r=Roller.new(f,{target_total=84,auto_start_on_name=true})
  newRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great Great")
  eq(r:onLine([[A guide says, "reroll done ? help"]]),false); eq(r.state.active,false); eq(r.state.rolls,0)
  assert(r:onLine(">  reroll  done  ? help")); eq(r.state.last.total,84); eq(r.state.active,false)
end)

test("an abandoned passive creator capture expires before a later prompt",function()
  local r=Roller.new(fake(),{target_total=84,auto_start_on_name=true})
  newRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great Great")
  for index=1,9 do r:onLine("unrelated line "..index) end
  eq(r.state.pending_stats,nil); eq(r:onLine(creatorPrompt),false); eq(r.state.rolls,0); eq(r.state.active,false)
end)

test("new creator sends reroll once for a rejected split roll",function()
  local f=fake(); local r=Roller.new(f,{target_total=61,reroll_delay=.25,auto_start_on_name=true})
  newRoll(r,"Low Good Good Great Great Low","Fair Fair Good Aver Aver Aver")
  assert(r:onLine(creatorPrompt)); eq(r.state.active,true); eq(r.state.last.total,60); eq(f.timers[1].delay,.25); eq(#f.sent,0)
  eq(r:onLine(creatorPrompt),false); eq(f.next,1); f.timers[1].fn(); eq(f.sent[1],"reroll")
  r:onLine("> reroll"); r:onLine("reroll"); r:onLine(">"); eq(r.state.rolls,1); eq(#f.sent,1)
end)

test("new prompt honors MP minimum and leaves done waiting",function()
  local f=fake(); local r=Roller.new(f,{target_total=50,reroll_delay=0,auto_start_on_name=true,use_min_stats=true,require_min_stats_to_stop=true,min_stats={MP=5}})
  newRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great Aver")
  assert(r:onLine(creatorPrompt)); f.timers[1].fn(); eq(f.sent[1],"reroll"); eq(r.state.active,true)
  newRoll(r,"Good Good Good Good Good Good","Good Good Good Good Good Fair")
  assert(r:onLine(creatorPrompt)); eq(r.state.active,false); eq(#f.sent,1); eq(r.state.last.stats.MP,5)
end)

test("current totals and hard stops validate through 99",function()
  local r=Roller.new(fake(),{target_total=53,min_stats={}})
  for _,key in ipairs({"total","hard"}) do
    assert(r:command("set "..key.." 78")); assert(r:command("set "..key.." 99"))
    local ok,err=r:command("set "..key.." 100"); eq(ok,nil); assert(err:find("invalid",1,true))
  end
  eq(r.cfg.target_total,99); eq(r.cfg.hard_stop,99)
  assert(r:start())
  updatedRoll(r,"Superb Superb Superb Superb Superb Superb","Superb Superb Superb Superb Superb")
  assert(r:onLine(creatorPrompt)); eq(r.state.last.total,99); eq(r.state.result_held,true)
end)

test("rr show reports every setting in clear groups without changing state",function()
  local f=fake(); local saves=0
  local r=Roller.new(f,{
    target_total=55,hard_stop=false,max_rolls=5000,reroll_delay=.25,reroll_command="reroll",
    arrange_mode="minimums",minimum_greats=2,minimum_good_plus=5,
    auto_start_on_name=false,use_min_stats=true,require_min_stats_to_stop=false,
    show_every_roll=false,logging_enabled=false,log_folder="private_rolls",master_file="summary.txt",
    min_stats={STR=5,INT=7,LUK=false,MP=6},
  },function() saves=saves+1; return true end)
  local state=r.state
  assert(r:command("show")); eq(r.state,state); eq(r.state.active,false); eq(saves,0); eq(#f.sent,0)
  local output=f.messages[#f.messages]
  for _,expected in ipairs({
    "Autoroller status","State: INACTIVE","Protocol: Not detected yet","Auto-start is off",
    "[Roll rules]","Target total: 55 / 99","Hard stop: off","Maximum rolls: 5000",
    "Reroll delay: 0.25 seconds","Reroll command: reroll (fixed)",
    "[Characteristic minimums]","Minimums enabled: ON","Require minimums to stop: OFF",
    "STR: 5 (Fair)","INT: 7 (Great)","LUK: off","Legacy MP: 6 (Good)",
    "[Roll-and-arrange only]","MY MINIMUMS + AUTO (minimums)","Minimum Great or better: 2",
    "Minimum Good or better: 5","apply only to Roll-and-arrange pools",
    "[Startup, output, and logs]","Print every roll: OFF","Roll logging: OFF",
    "Log folder: private_rolls (profile-local name)","Master log: summary.txt (profile-local name)",
  }) do assert(output:find(expected,1,true),"missing from rr show: "..expected.."\n"..output) end
end)

test("rr status explains inactive observing capturing prompt and reroll wait states",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,reroll_delay=.2,auto_start_on_name=false})
  assert(r:command("status")); local output=f.messages[#f.messages]
  assert(output:find("State: INACTIVE",1,true)); assert(output:find("Protocol: Not detected yet",1,true)); assert(output:find("Phase: Idle",1,true)); assert(output:find("Auto-start is off",1,true))

  assert(r:start()); assert(r:command("status")); output=f.messages[#f.messages]
  assert(output:find("State: ACTIVE",1,true)); assert(output:find("Phase: Observing",1,true)); assert(output:find("Waiting for a complete supported roll",1,true))

  assert(r:onLine(firstHeader)); assert(r:command("status")); output=f.messages[#f.messages]
  assert(output:find("Protocol: Roll in place",1,true)); assert(output:find("Phase: Capturing roll",1,true)); assert(output:find("Reading the characteristic values",1,true))

  assert(r:onLine("Low Low Low Low Low Low")); r:onLine(""); assert(r:onLine(currentSecondHeader)); assert(r:onLine("Low Low Low Low Low")); assert(r:command("status")); output=f.messages[#f.messages]
  assert(output:find("Phase: Waiting for prompt",1,true)); assert(output:find("Roll captured; waiting for the exact decision prompt",1,true))

  assert(r:onLine(creatorPrompt)); assert(r:command("status")); output=f.messages[#f.messages]
  assert(output:find("Phase: Reroll delay",1,true)); assert(output:find("waiting for the configured reroll delay",1,true))
  local timer=r.state.timer; f.timers[timer].fn(); assert(r:command("status")); output=f.messages[#f.messages]
  assert(output:find("Phase: Waiting for next roll",1,true)); assert(output:find("Reroll sent or observed",1,true)); eq(#f.sent,1)
end)

test("rr status identifies a held qualifying result and its protocol",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=true})
  currentRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great"); assert(r:onLine(creatorPrompt)); assert(r:command("status"))
  local output=f.messages[#f.messages]
  assert(output:find("State: INACTIVE",1,true)); assert(output:find("Protocol: Roll in place",1,true)); assert(output:find("Phase: Result held",1,true)); assert(output:find("manual done or reroll",1,true)); assert(output:find("never sends done",1,true)); eq(#f.sent,0)
end)

test("rr status explains arranged-pool auto confirmation wait",function()
  local f=fake(); local r=Roller.new(f,{target_total=50,auto_start_on_name=true,use_min_stats=false,arrange_mode="game_auto"})
  assert(r:onLine("Pool: Great Good Good Good Fair Fair Fair Aver Aver Low Low")); assert(r:onLine(arrangePrompt)); assert(r:command("status"))
  local output=f.messages[#f.messages]
  assert(output:find("State: ACTIVE",1,true)); assert(output:find("Protocol: Roll and arrange",1,true)); assert(output:find("Phase: Arranging pool",1,true)); assert(output:find("complete assignment board and an empty pool",1,true)); eq(f.sent[1],"auto")
end)

test("rr status explains passive prompt detection and manual-stop suppression",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=true})
  currentRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great"); assert(r:command("status"))
  local output=f.messages[#f.messages]
  assert(output:find("State: INACTIVE",1,true)); assert(output:find("Protocol: Roll in place",1,true)); assert(output:find("Phase: Checking decision prompt",1,true)); assert(output:find("complete roll was seen",1,true))

  assert(r:command("stop")); assert(r:command("status")); output=f.messages[#f.messages]
  assert(output:find("State: INACTIVE",1,true)); assert(output:find("Phase: Idle",1,true)); assert(output:find("Manual stop is holding automatic rolling off",1,true)); assert(output:find("Auto-start: ON",1,true))
end)

test("rr status explains the next confirmed minimum placement wait",function()
  local f=fake(); local r=Roller.new(f,{target_total=50,auto_start_on_name=true,use_min_stats=true,arrange_mode="minimums",min_stats={INT=6}})
  assert(r:onLine("Pool: Great Good Good Good Fair Fair Fair Aver Aver Low Low")); assert(r:onLine(arrangePrompt)); assert(r:command("status"))
  local output=f.messages[#f.messages]
  assert(output:find("Protocol: Roll and arrange",1,true)); assert(output:find("Phase: Arranging pool",1,true)); assert(output:find("next minimum placement and updated pool",1,true)); eq(f.sent[1],"int great")
end)

test("rr config and settings alias rr show while help advertises status and show",function()
  local f=fake(); local r=Roller.new(f,{target_total=53,min_stats={}})
  assert(r:command("config")); local config=f.messages[#f.messages]; assert(config:find("[Roll rules]",1,true))
  assert(r:command("settings")); eq(f.messages[#f.messages],config)
  assert(r:command("help")); local help=f.messages[#f.messages]
  assert(help:find("rr start|stop|status|show|stats|last|reset|help",1,true)); assert(help:find("rr status to see what the roller is waiting for",1,true)); assert(help:find("rr show to display every saved setting",1,true))
end)

test("rr reports never expose legacy log paths",function()
  local f=fake(); local r=Roller.new(f,{target_total=53,log_folder="/Users/example/private",master_file="C:\\private\\rolls.txt",min_stats={}})
  assert(r:command("show")); local output=f.messages[#f.messages]
  assert(output:find("Log folder: custom name hidden",1,true)); assert(output:find("Master log: custom name hidden",1,true))
  assert(not output:find("/Users/example",1,true)); assert(not output:find("C:\\private",1,true))
  assert(r:command("status")); output=f.messages[#f.messages]
  assert(not output:find("private",1,true)); assert(not output:find("rolls.txt",1,true))
end)

test("malformed or incomplete new rows never reuse a previous roll",function()
  local f=fake(); local r=Roller.new(f,{target_total=84,reroll_delay=0,auto_start_on_name=true})
  newRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great Great"); assert(r:onLine(creatorPrompt)); eq(r.state.rolls,1)
  assert(r:onLine("> reroll"))
  assert(r:onLine(firstHeader)); eq(r:onLine("Low Low Low"),false); eq(r:onLine(secondHeader),false); eq(r:onLine("Low Low Low Low Low Low"),false); eq(r:onLine(creatorPrompt),false); eq(r.state.rolls,1); eq(#f.sent,0)
  r:onLine("That set was too weak to offer -- rolling again."); r:onLine("Fit for a RuneMage: Poor primes: INT WIL MP"); eq(r.state.rolls,1)
end)

test("auto-start can be disabled for the new creator",function()
  local r=Roller.new(fake(),{target_total=60,auto_start_on_name=false})
  eq(r:onLine(firstHeader),false); eq(r:onLine("Great Great Great Great Great Great"),false); eq(r:onLine(secondHeader),false); eq(r:onLine("Great Great Great Great Great Great"),false); eq(r:onLine(creatorPrompt),false); eq(r.state.active,false); eq(r.state.rolls,0)
end)

test("new creator accepts ANSI-colored headers values and prompt",function()
  local f=fake(); local r=Roller.new(f,{target_total=84,auto_start_on_name=true})
  assert(r:onLine("\27[36mSTR INT WIS DEX AGI CON\27[0m")); assert(r:onLine("\27[32mGreat Great Great Great Great Great\27[0m")); assert(r:onLine("\27[36mCHA WIL VOI PER APP MP\27[0m")); assert(r:onLine("\27[32mGreat Great Great Great Great Great\27[0m"))
  assert(r:onLine("\27[33mreroll  done  ? help\27[0m")); eq(r.state.last.total,84); eq(r.state.active,false); eq(#f.sent,0)
end)

test("a manually requested next roll cancels a stale scheduled reroll",function()
  local f=fake(); local r=Roller.new(f,{target_total=70,reroll_delay=1,auto_start_on_name=false}); assert(r:start())
  newRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low Low"); assert(r:onLine(creatorPrompt)); eq(f.timers[1]~=nil,true)
  assert(r:onOutgoing("reroll")); assert(r:onLine(firstHeader)); eq(f.timers[1],nil); eq(r.state.timer,nil)
end)

test("manual done cancels the first auto-started reroll including stale callbacks",function()
  local f=fake(); local r=Roller.new(f,{target_total=70,reroll_delay=1,auto_start_on_name=true})
  newRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low Low"); assert(r:onLine(creatorPrompt)); local stale=f.timers[1].fn
  assert(r:onLine("> done")); eq(r.state.active,false); eq(r.state.timer,nil); stale(); eq(#f.sent,0)
end)

test("manual reroll cancels a queued automatic reroll including stale callbacks",function()
  local f=fake(); local r=Roller.new(f,{target_total=70,reroll_delay=1,auto_start_on_name=true})
  newRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low Low"); assert(r:onLine(creatorPrompt)); local stale=f.timers[1].fn
  assert(r:onLine("> reroll")); eq(r.state.active,true); eq(r.state.timer,nil); stale(); eq(#f.sent,0)
  newRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great Great"); assert(r:onLine(creatorPrompt)); eq(r.state.active,false); eq(r.state.rolls,2)
end)

test("stale timer generations remain invalid after stopping and restarting",function()
  local f=fake(); local r=Roller.new(f,{target_total=70,reroll_delay=1,auto_start_on_name=false}); assert(r:start())
  newRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low Low"); assert(r:onLine(creatorPrompt)); local stale=f.timers[1].fn
  assert(r:command("stop")); assert(r:command("start")); newRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low Low"); assert(r:onLine(creatorPrompt)); local current
  for _,timer in pairs(f.timers) do current=timer.fn end
  stale(); eq(#f.sent,0); current(); eq(#f.sent,1); eq(f.sent[1],"reroll")
end)

test("manual stop clears a partial roll and suppresses automatic restart",function()
  local f=fake(); local r=Roller.new(f,{target_total=70,auto_start_on_name=true}); assert(r:start())
  assert(r:onLine(firstHeader)); assert(r:onLine("Great Great Great Great Great Great")); assert(r:command("stop"))
  eq(r.state.partial,nil); eq(r.state.protocol,nil); eq(r:onLine(secondHeader),false); eq(r:onLine("Great Great Great Great Great Great"),false); eq(r:onLine(creatorPrompt),false); eq(r.state.rolls,0)
  eq(r:onLine(firstHeader),false); eq(r:onLine("Great Great Great Great Great Great"),false); eq(r:onLine(secondHeader),false); eq(r:onLine("Great Great Great Great Great Great"),false); eq(r:onLine(creatorPrompt),false); eq(r.state.active,false)
  assert(r:command("start")); eq(r.state.active,true)
end)

test("an active or passive first-half capture expires instead of combining later rows",function()
  for _,autoStart in ipairs({false,true}) do
    local f=fake(); local r=Roller.new(f,{target_total=84,auto_start_on_name=autoStart}); if not autoStart then assert(r:start()) end
    assert(r:onLine(firstHeader)); assert(r:onLine("Great Great Great Great Great Great")); for index=1,9 do r:onLine("unrelated line "..index) end
    eq(r.state.partial,nil); r:onLine(secondHeader); r:onLine("Great Great Great Great Great Great"); eq(r:onLine(creatorPrompt),false); eq(r.state.rolls,0)
  end
end)

test("manual start captures the new split layout immediately",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,reroll_delay=0,auto_start_on_name=false}); assert(r:start())
  newRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low Low"); eq(r.state.rolls,1); assert(r:onLine(creatorPrompt)); f.timers[1].fn(); eq(f.sent[1],"reroll")
end)

test("roll and arrange passively captures a pool and leaves manual placement untouched",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,auto_start_on_name=true,use_min_stats=false,arrange_mode="manual"})
  assert(r:onLine("Pool: Great Good Good Good Good Good Fair Fair Aver Low Low Low")); eq(r.state.active,false)
  r:onLine("Fit for a RuneMage: Awful    primes: INT WIL MP")
  assert(r:onLine(arrangePrompt)); eq(r.state.rolls,1); eq(r.state.last.total,60); eq(r.state.active,false); eq(#f.sent,0)
  assert(f.messages[#f.messages-1]:find("pool left waiting",1,true)); assert(f.messages[#f.messages]:find("Pool: Great Good",1,true))
end)

test("roll and arrange rejection sends exactly one reroll",function()
  local f=fake(); local r=Roller.new(f,{target_total=64,reroll_delay=.2,auto_start_on_name=true,use_min_stats=false,arrange_mode="manual"})
  assert(r:onLine("Pool: Great Good Good Good Good Good Fair Fair Aver Low Low Low")); assert(r:onLine(arrangePrompt)); eq(r.state.active,true); eq(f.timers[1].delay,.2)
  eq(r:onLine(arrangePrompt),false); f.timers[1].fn(); eq(#f.sent,1); eq(f.sent[1],"reroll")
end)

test("each reroll transaction counts an identical pool once while redraws count zero",function()
  local offered="Pool: Good Good Good Good Good Good Fair Fair Aver Low Low Low"
  local f=fake(); local r=Roller.new(f,{target_total=84,max_rolls=100,reroll_delay=0,auto_start_on_name=true,use_min_stats=false,arrange_mode="manual"})
  for index=1,41 do
    if index>1 then local pending; for _,timer in pairs(f.timers) do pending=timer end; assert(pending); pending.fn() end
    assert(r:onLine(offered)); assert(r:onLine(arrangePrompt))
  end
  eq(r.state.rolls,41); eq(#f.sent,40); local stale; for _,timer in pairs(f.timers) do stale=timer.fn end
  assert(r:onOutgoing("int good")); stale(); eq(#f.sent,40); eq(r:onLine("Pool: Good Good Good Good Good Fair Fair Aver Low Low Low"),false); eq(r:onLine(offered),false); eq(r.state.rolls,41)
end)

test("partial and malformed pools invalidate a stale passive candidate",function()
  local offered="Pool: Great Good Good Good Good Good Fair Fair Aver Low Low Low"
  for _,replacement in ipairs({"Pool: Good Good Fair","Pool: Good Excellent Fair"}) do
    local r=Roller.new(fake(),{target_total=60,auto_start_on_name=true,use_min_stats=false,arrange_mode="manual"})
    assert(r:onLine(offered)); eq(r:onLine(replacement),false); eq(r:onLine(arrangePrompt),false); eq(r.state.rolls,0)
  end
end)

test("game auto mode assigns a qualifying pool but never sends done",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,auto_start_on_name=true,use_min_stats=false,arrange_mode="game_auto"})
  assert(r:onLine("Pool: Great Good Good Good Good Good Fair Fair Aver Low Low Low")); assert(r:onLine(arrangePrompt)); eq(f.sent[1],"auto"); eq(r.state.active,true)
  r:onLine(firstHeader); r:onLine("Aver Great Great Great Great Good"); r:onLine(secondHeader); r:onLine("Aver Good Low Low Low Good"); r:onLine("Pool: (empty)")
  assert(r:onLine(arrangePrompt)); eq(r.state.active,false); eq(#f.sent,1); eq(f.sent[1],"auto")
end)

test("game auto relies on pool counts rather than promising positional minimums",function()
  local f=fake(); local r=Roller.new(f,{target_total=50,auto_start_on_name=true,use_min_stats=true,require_min_stats_to_stop=true,arrange_mode="game_auto",min_stats={INT=7,WIL=7},minimum_greats=1})
  assert(r:onLine("Pool: Great Good Fair Fair Fair Fair Fair Aver Aver Low Low Poor")); assert(r:onLine(arrangePrompt)); eq(f.sent[1],"auto")
end)

test("minimum mode places configured stats in priority order then auto fills",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,auto_start_on_name=true,use_min_stats=true,require_min_stats_to_stop=true,arrange_mode="minimums",min_stats={INT=7,WIL=6,MP=6}})
  assert(r:onLine("Pool: Great Good Good Good Good Good Fair Fair Aver Low Low Low")); assert(r:onLine(arrangePrompt)); eq(f.sent[1],"int great")
  assert(r:onLine("INT placed: Great.")); assert(r:onLine("Pool: Good Good Good Good Good Fair Fair Aver Low Low Low")); assert(r:onLine(arrangePrompt)); eq(f.sent[2],"wil good")
  assert(r:onLine("WIL placed: Good.")); assert(r:onLine("Pool: Good Good Good Good Fair Fair Aver Low Low Low")); assert(r:onLine(arrangePrompt)); eq(f.sent[3],"mp good")
  assert(r:onLine("MP placed: Good.")); assert(r:onLine("Pool: Good Good Good Fair Fair Aver Low Low Low")); assert(r:onLine(arrangePrompt)); eq(f.sent[4],"auto")
  assert(r:onLine(firstHeader)); assert(r:onLine("Aver Great Great Great Great Good")); assert(r:onLine(secondHeader)); assert(r:onLine("Aver Good Low Low Low Good")); assert(r:onLine("Pool: (empty)"))
  assert(r:onLine(arrangePrompt)); eq(r.state.active,false); eq(#f.sent,4)
  for _,command in ipairs(f.sent) do assert(command~="done") end
end)

test("minimum mode with all stats configured does not send auto into an empty pool",function()
  local f=fake(); local mins={}; for _,name in ipairs(Roller.order) do mins[name]=1 end
  local r=Roller.new(f,{target_total=12,auto_start_on_name=true,use_min_stats=true,arrange_mode="minimums",min_stats=mins})
  assert(r:onLine("Pool: Great Good Good Good Good Good Fair Fair Aver Low Low")); assert(r:onLine(arrangePrompt))
  local labels={"Great","Good","Good","Good","Good","Good","Fair","Fair","Aver","Low","Low"}
  for index=1,#Roller.order do local command=f.sent[index]
    local stat,label=command:match("^(%a+)%s+(%a+)$"); assert(stat and label); assert(r:onLine(stat:upper().." placed: "..label:sub(1,1):upper()..label:sub(2).."."))
    assert(removeLabel(labels,label)); assert(r:onLine(poolLine(labels))); assert(r:onLine(arrangePrompt))
  end
  eq(#f.sent,11); eq(r.state.active,false)
end)

test("pool thresholds count Great separately and Good or better together",function()
  local f=fake(); local r=Roller.new(f,{target_total=50,minimum_greats=2,minimum_good_plus=4,auto_start_on_name=true,use_min_stats=false,arrange_mode="manual",reroll_delay=0})
  assert(r:onLine("Pool: Great Good Good Good Fair Fair Fair Aver Aver Low Low Poor")); assert(r:onLine(arrangePrompt)); f.timers[1].fn(); eq(f.sent[1],"reroll")
  r:onLine("> reroll"); assert(r:onLine("Pool: Great Great Good Good Fair Fair Fair Aver Aver Low Low Poor")); assert(r:onLine(arrangePrompt)); eq(r.state.active,false); eq(#f.sent,1)
end)

test("an impossible custom placement rejects normally and hard stop leaves it safe",function()
  local pool="Pool: Great Good Fair Fair Fair Fair Fair Aver Aver Low Low Poor"
  local f=fake(); local r=Roller.new(f,{target_total=50,auto_start_on_name=true,use_min_stats=true,require_min_stats_to_stop=true,arrange_mode="minimums",min_stats={INT=7,WIL=7},reroll_delay=0})
  assert(r:onLine(pool)); assert(r:onLine(arrangePrompt)); f.timers[1].fn(); eq(f.sent[1],"reroll")
  local safe=fake(); local hard=Roller.new(safe,{target_total=50,hard_stop=50,auto_start_on_name=true,use_min_stats=true,arrange_mode="minimums",min_stats={INT=7,WIL=7}})
  assert(hard:onLine(pool)); assert(hard:onLine(arrangePrompt)); eq(hard.state.active,false); eq(#safe.sent,0); assert(safe.messages[#safe.messages-1]:find("cannot be placed",1,true))
end)

test("unconfirmed placement stops instead of sending the rest of the sequence",function()
  local f=fake(); local r=Roller.new(f,{target_total=50,auto_start_on_name=true,use_min_stats=true,arrange_mode="minimums",min_stats={INT=6,WIL=6}})
  assert(r:onLine("Pool: Great Good Good Good Fair Fair Fair Aver Aver Low Low Poor")); assert(r:onLine(arrangePrompt)); eq(#f.sent,1)
  assert(r:onLine(arrangePrompt)); eq(r.state.active,false); eq(#f.sent,1); assert(f.messages[#f.messages]:find("Placement was not fully confirmed",1,true))
end)

test("manual result remains held through clear redraws until an explicit reroll",function()
  local offered="Pool: Great Good Good Good Good Good Fair Fair Aver Low Low Low"
  local f=fake(); local r=Roller.new(f,{target_total=60,auto_start_on_name=true,use_min_stats=false,arrange_mode="manual"})
  assert(r:onLine(offered)); assert(r:onLine(arrangePrompt)); eq(r.state.rolls,1); eq(r.state.result_held,true)
  eq(r:onLine("> clear"),false); eq(r:onLine(offered),false); eq(r:onLine(arrangePrompt),false); eq(r.state.rolls,1); eq(#f.sent,0)
  assert(r:onOutgoing("reroll")); assert(r:onLine("> reroll")); eq(#f.sent,0); assert(r:onLine(offered)); assert(r:onLine(arrangePrompt)); eq(r.state.rolls,2); eq(#f.sent,0)
end)

test("any player command cancels a queued reroll and invalidates its callback",function()
  local f=fake(); local r=Roller.new(f,{target_total=70,reroll_delay=1,auto_start_on_name=true,use_min_stats=false,arrange_mode="manual"})
  assert(r:onLine("Pool: Good Good Good Good Good Good Fair Fair Aver Low Low Low")); assert(r:onLine(arrangePrompt)); local stale=f.timers[1].fn
  assert(r:onOutgoing("auto")); eq(r.state.active,false); eq(r.state.result_held,true); stale(); eq(#f.sent,0)
end)

test("HUD-owned outgoing commands do not cancel their own transaction",function()
  local f=fake(); local r
  function f:sendCommand(value) self.sent[#self.sent+1]=value; r:onOutgoing(value) end
  r=Roller.new(f,{target_total=70,reroll_delay=0,auto_start_on_name=true,use_min_stats=false,arrange_mode="game_auto"})
  assert(r:onLine("Pool: Good Good Good Good Good Good Fair Fair Aver Low Low Low")); assert(r:onLine(arrangePrompt)); f.timers[1].fn()
  eq(f.sent[1],"reroll"); eq(r.state.active,true); eq(r.state.phase,"waiting_new_roll")
  assert(r:onLine("Pool: Great Great Great Great Great Great Great Great Great Great Great Great")); assert(r:onLine(arrangePrompt)); eq(f.sent[2],"auto"); eq(r.state.active,true); eq(r.state.phase,"assigning")
end)

test("automatic placement requires both a complete board and an empty pool",function()
  local offered="Pool: Great Good Good Good Good Good Fair Fair Aver Low Low Low"
  local f=fake(); local r=Roller.new(f,{target_total=60,auto_start_on_name=true,use_min_stats=false,arrange_mode="game_auto"})
  assert(r:onLine(offered)); assert(r:onLine(arrangePrompt)); eq(f.sent[1],"auto")
  assert(r:onLine("Pool: (empty)")); assert(r:onLine(arrangePrompt)); eq(r.state.active,false); eq(r.state.result_held,true); eq(#f.sent,1)
  assert(f.messages[#f.messages]:find("not fully confirmed",1,true))
end)

test("completed automatic placement stays held through clear and full-pool redraws",function()
  local offered="Pool: Great Good Good Good Good Good Fair Fair Aver Low Low Low"
  local f=fake(); local r=Roller.new(f,{target_total=60,auto_start_on_name=true,use_min_stats=false,arrange_mode="game_auto"})
  assert(r:onLine(offered)); assert(r:onLine(arrangePrompt)); assert(r:onLine(firstHeader)); assert(r:onLine("Aver Great Great Great Great Good")); assert(r:onLine(secondHeader)); assert(r:onLine("Aver Good Low Low Low Good")); assert(r:onLine("Pool: (empty)")); assert(r:onLine(arrangePrompt))
  eq(r.state.result_held,true); eq(#f.sent,1); eq(r:onLine("> clear"),false); eq(r:onLine(offered),false); eq(r:onLine(arrangePrompt),false); eq(#f.sent,1); eq(r.state.rolls,1)
end)

test("minimum placement requires its matching pool decrement",function()
  local f=fake(); local r=Roller.new(f,{target_total=50,auto_start_on_name=true,use_min_stats=true,arrange_mode="minimums",min_stats={INT=6}})
  assert(r:onLine("Pool: Great Good Good Good Fair Fair Fair Aver Aver Low Low Poor")); assert(r:onLine(arrangePrompt)); eq(f.sent[1],"int great")
  assert(r:onLine("INT placed: Great.")); assert(r:onLine(arrangePrompt)); eq(r.state.active,false); eq(#f.sent,1); assert(f.messages[#f.messages]:find("not fully confirmed",1,true))
end)

test("minimum placement rejects a same-size pool with the wrong rank removed",function()
  local f=fake(); local r=Roller.new(f,{target_total=50,auto_start_on_name=true,use_min_stats=true,arrange_mode="minimums",min_stats={INT=6,WIL=6}})
  assert(r:onLine("Pool: Great Good Good Good Fair Fair Fair Aver Aver Low Low Poor")); assert(r:onLine(arrangePrompt)); eq(f.sent[1],"int great")
  assert(r:onLine("INT placed: Great.")); assert(r:onLine("Pool: Great Good Good Good Fair Fair Fair Aver Aver Low Low")); assert(r:onLine(arrangePrompt))
  eq(r.state.active,false); eq(#f.sent,1); assert(f.messages[#f.messages]:find("not fully confirmed",1,true))
end)

test("roll and arrange settings validate modes and pool counts",function()
  local r=Roller.new(fake(),{target_total=53,min_stats={}})
  assert(r:command("set arrange auto")); eq(r.cfg.arrange_mode,"game_auto")
  assert(r:command("set arrange minimums")); eq(r.cfg.arrange_mode,"minimums")
  assert(r:command("set greats 3")); eq(r.cfg.minimum_greats,3)
  assert(r:command("set goodplus 6")); eq(r.cfg.minimum_good_plus,6)
  local ok,err=r:command("set greats 13"); eq(ok,nil); assert(err:find("invalid",1,true))
  ok,err=r:command("set arrange unsafe"); eq(ok,nil); assert(err:find("arrange mode",1,true))
end)

test("ANSI roll and arrange pool and prompt are accepted",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,auto_start_on_name=true,use_min_stats=false,arrange_mode="game_auto"})
  assert(r:onLine("\27[32mPool: Great Good Good Good Good Good Fair Fair Aver Low Low Low\27[0m")); assert(r:onLine("\27[33m<stat> <label>  auto  clear  reroll  done  ? help\27[0m")); eq(f.sent[1],"auto")
end)

test("legacy body roller remains compatible and leaves qualifying prompt untouched",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,reroll_command="n",reroll_delay=.5,auto_start_on_name=true,use_min_stats=true,min_stats={MP=7}})
  assert(r:onLine("Name : Dace Alterac  Race : Monitanian")); assert(r:onLine(legacyHeader)); assert(r:onLine("Great Great Great Great Great Great Great Great Great Great Great"))
  eq(r.state.last.total,77); eq(r.state.last.maximum,99); assert(r:onLine(legacyPrompt)); eq(r.state.active,false); eq(#f.sent,0); eq(r.state.last.stats.APP,7); eq(r.state.last.stats.MP,nil)
end)

test("legacy body roller still sends n after a failed prompt",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,reroll_delay=.25,auto_start_on_name=true})
  r:onLine("Name : Test Tester Race : Human"); r:onLine(legacyHeader); r:onLine("Low Low Low Low Low Low Low Low Low Low Low"); assert(r:onLine(legacyPrompt))
  eq(#f.sent,0); eq(f.timers[1].delay,.25); f.timers[1].fn(); eq(f.sent[1],"n"); eq(r.state.active,true)
end)

test("legacy manual y and n cancel queued automatic rejection",function()
  for _,choice in ipairs({"y","n"}) do
    local f=fake(); local r=Roller.new(f,{target_total=70,reroll_delay=1,auto_start_on_name=true})
    r:onLine("Name : Test Tester Race : Human"); r:onLine(legacyHeader); r:onLine("Low Low Low Low Low Low Low Low Low Low Low"); assert(r:onLine(legacyPrompt)); local stale=f.timers[1].fn
    assert(r:onLine("> "..choice)); eq(r.state.timer,nil); stale(); eq(#f.sent,0); eq(r.state.active,choice=="n")
  end
end)

test("legacy mode stops instead of looping forever on an impossible uncapped target",function()
  local f=fake(); local r=Roller.new(f,{target_total=100,hard_stop=nil,max_rolls=nil,reroll_delay=0,auto_start_on_name=true})
  r:onLine("Name : Test Tester Race : Human"); r:onLine(legacyHeader); r:onLine("Great Great Great Great Great Great Great Great Great Great Great"); assert(r:onLine(legacyPrompt))
  eq(r.state.active,false); eq(r.state.last.maximum,99); eq(#f.sent,0); eq(next(f.timers),nil); assert(f.messages[#f.messages]:find("cannot be reached",1,true))
end)

test("roller settings and per-stat minimums persist through callback",function()
  local f=fake(); local saved; local r=Roller.new(f,{target_total=60,min_stats={}},function(value) saved=value; return true end)
  assert(r:command("set total 65")); eq(r.cfg.target_total,65); eq(saved.target_total,65)
  assert(r:command("set STR 5")); eq(r.cfg.min_stats.STR,5); eq(r.cfg.use_min_stats,true); eq(saved.min_stats.STR,5)
  assert(r:command("set STR off")); eq(r.cfg.min_stats.STR,nil)
end)

test("roller rejects impossible score settings",function()
  local r=Roller.new(fake(),{min_stats={}})
  local ok,err=r:command("set total 100"); eq(ok,nil); assert(err:find("invalid",1,true))
  ok,err=r:command("set STR 10"); eq(ok,nil); assert(err:find("1%-9"))
  ok,err=r:command("set total 53.9"); eq(ok,nil); eq(r.cfg.target_total,nil)
  local guarded=Roller.new(fake(),{target_total=53,hard_stop=nil,max_rolls=nil,min_stats={}}); ok,err=guarded:command("set total off"); eq(ok,nil); eq(guarded.cfg.target_total,53)
  ok,err=guarded:command("set delay 1e999"); eq(ok,nil); eq(guarded.cfg.reroll_delay,nil)
end)

test("minimums only preset enables both guards and preserves unrelated settings",function()
  local f=fake(); local saved,saves=nil,0
  local r=Roller.new(f,{target_total=70,hard_stop=62,minimum_greats=11,minimum_good_plus=11,
    use_min_stats=false,require_min_stats_to_stop=false,arrange_mode="game_auto",min_stats={STR=7,INT=6},
    max_rolls=900,reroll_delay=.4,auto_start_on_name=false,logging_enabled=false,
    log_folder="kept_rolls",master_file="kept.txt",alerts={enabled=false,sound="alarm",volume=31}},
    function(config) saves=saves+1; saved=config; return true end)
  local preset=Roller.minimumsOnlyPreset(); local second=Roller.minimumsOnlyPreset()
  preset.target_total=2; eq(second.target_total,1)
  assert(r:configure(second)); eq(saves,1); eq(saved.target_total,1)
  eq(r.cfg.hard_stop,nil); eq(r.cfg.minimum_greats,nil); eq(r.cfg.minimum_good_plus,nil)
  eq(r.cfg.use_min_stats,true); eq(r.cfg.require_min_stats_to_stop,true); eq(r.cfg.arrange_mode,"minimums")
  eq(r.cfg.min_stats.STR,7); eq(r.cfg.min_stats.INT,6); eq(r.cfg.max_rolls,900); eq(r.cfg.reroll_delay,.4)
  eq(r.cfg.auto_start_on_name,false); eq(r.cfg.logging_enabled,false)
  eq(r.cfg.log_folder,"kept_rolls"); eq(r.cfg.master_file,"kept.txt")
  eq(r.cfg.alerts.enabled,false); eq(r.cfg.alerts.sound,"alarm"); eq(r.cfg.alerts.volume,31)
  eq(r.state.active,false); eq(#f.sent,0); eq(next(f.timers),nil)
end)

test("minimums only preset qualifies exact stat and pool minimums without a high total bypass",function()
  local r=Roller.new(fake(),{target_total=70,hard_stop=62,use_min_stats=false,require_min_stats_to_stop=false,
    minimum_greats=11,minimum_good_plus=11,min_stats={STR=7,INT=6}})
  assert(r:configure(Roller.minimumsOnlyPreset()))
  local stats,pool,total={},{},0
  for index,name in ipairs(Roller.order) do local value=index==1 and 7 or index==2 and 6 or 1; stats[name]=value; pool[index]=value; total=total+value end
  eq(total,22); eq(r:qualified({total=total,stats=stats,order=Roller.order}),true)
  eq(r:qualified({total=total,pool=pool,order=Roller.order}),true)
  for _,name in ipairs(Roller.order) do stats[name]=7 end; stats.STR=6
  local ok,reason=r:qualified({total=76,stats=stats,order=Roller.order})
  eq(ok,false); assert(reason:find("STR 6<7",1,true))
  for index=1,11 do pool[index]=6 end
  ok,reason=r:qualified({total=66,pool=pool,order=Roller.order})
  eq(ok,false); assert(reason:find("cannot reach",1,true))
  assert(r:configure({target_total="off",max_rolls=900}))
  ok,reason=r:qualified({total=22,pool={7,6,1,1,1,1,1,1,1,1,1},order=Roller.order})
  eq(ok,false); eq(reason,"below target disabled")
end)

test("minimums only preset rejects absent minimums without saving or starting",function()
  local f=fake(); local saves=0
  local r=Roller.new(f,{target_total=53,hard_stop=62,use_min_stats=false,min_stats={}},function() saves=saves+1; return true end)
  local previous=r.cfg; local ok,err=r:configure(Roller.minimumsOnlyPreset())
  eq(ok,nil); assert(err:find("at least one stat minimum",1,true)); eq(r.cfg,previous); eq(saves,0)
  eq(r.cfg.target_total,53); eq(r.cfg.hard_stop,62); eq(r.state.active,false); eq(#f.sent,0); eq(next(f.timers),nil)
end)

test("minimums only preset preserves the safety cap before qualification",function()
  local f=fake(); local r=Roller.new(f,{target_total=53,max_rolls=1,min_stats={STR=7},auto_start_on_name=false})
  assert(r:configure(Roller.minimumsOnlyPreset())); assert(r:start())
  assert(r:onLine("Pool: Great Good Awful Awful Awful Awful Awful Awful Awful Awful Awful")); assert(r:onLine(arrangePrompt))
  eq(r.state.active,false); eq(r.state.result_held,false); eq(#f.sent,0); eq(next(f.timers),nil)
  assert(f.messages[#f.messages]:find("Reached max rolls 1",1,true))
end)

test("standalone roller conflict prevents automatic creator startup",function()
  local f=fake(); function f:standaloneRollerPresent() return true end
  local r=Roller.new(f,{target_total=84,auto_start_on_name=true}); newRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great Great")
  local ok,err=r:onLine(creatorPrompt); eq(ok,nil); eq(err,"standalone roller conflict"); eq(r.state.active,false); eq(r.state.rolls,0)
end)

test("reroll send failure stops safely",function()
  local f=fake(); function f:sendCommand() error("send failed") end
  local r=Roller.new(f,{target_total=60,reroll_delay=.1}); r:start(); newRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low Low"); r:onLine(creatorPrompt)
  f.timers[1].fn(); eq(r.state.active,false); assert(f.messages[#f.messages]:find("Could not send reroll",1,true))
end)

test("non-throwing reroll send failure stops safely",function()
  local f=fake(); function f:sendCommand() return nil,"send failed" end
  local r=Roller.new(f,{target_total=60,reroll_delay=.1}); r:start(); newRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low Low"); r:onLine(creatorPrompt)
  f.timers[1].fn(); eq(r.state.active,false)
end)

test("bulk settings validate and persist atomically while migrating old command",function()
  local f=fake(); local saves=0; local saved
  local r=Roller.new(f,{target_total=53,hard_stop=62,reroll_delay=.1,reroll_command="n",use_min_stats=true,min_stats={STR=5}},function(value) saves=saves+1; saved=value; return true end)
  eq(r.cfg.reroll_command,"reroll")
  local ok,err=r:configure({target_total="70",hard_stop="off",max_rolls="1000",reroll_delay="0.2",reroll_command="reroll",auto_start_on_name=false,use_min_stats=true,require_min_stats_to_stop=true,logging_enabled=true,log_folder="rolls",master_file="master.txt",min_stats={STR="6",INT="off",MP="5"}})
  assert(ok,err); eq(saves,1); eq(r.cfg.target_total,70); eq(r.cfg.hard_stop,nil); eq(r.cfg.min_stats.MP,5); eq(saved.max_rolls,1000)
  ok,err=r:configure({target_total="banana"}); eq(ok,nil); eq(r.cfg.target_total,70); eq(saves,1)
  ok,err=r:configure({reroll_command="n"}); eq(ok,nil); assert(err:find("must remain reroll",1,true)); eq(r.cfg.reroll_command,"reroll")
end)

test("bulk settings leave live config unchanged when persistence fails",function()
  local r=Roller.new(fake(),{target_total=53,hard_stop=62,reroll_command="n",min_stats={STR=5}},function() return nil,"disk full" end)
  local ok,err=r:configure({target_total="70"}); eq(ok,nil); eq(err,"disk full"); eq(r.cfg.target_total,53); eq(r.cfg.reroll_command,"reroll")
end)

-- PRE/VOI and LUK/APP share targets across current and legacy creator screens.
local minimumPairs={{"PRE","VOI"},{"LUK","APP"}}
local function pairedMinimumRoller(onConfig)
  return Roller.new(fake(),{target_total=53,hard_stop=62,max_rolls=1000,
    use_min_stats=true,require_min_stats_to_stop=true,
    min_stats={STR=5,PRE=7,VOI=7,LUK=7,APP=7}},onConfig)
end
local function pairedMinimumIs(r,pair,value)
  eq(r.cfg.min_stats[pair[1]],value); eq(r.cfg.min_stats[pair[2]],value)
  local failures=r:minimumFailures({[pair[1]]=1,[pair[2]]=1},pair)
  eq(#failures,(r.cfg.use_min_stats==true and value and value>1) and 2 or 0)
end

for _,pair in ipairs(minimumPairs) do
  local current,legacy=pair[1],pair[2]
  test(current.." GUI OFF and blank values clear the stale "..legacy.." minimum",function()
    for _,off in ipairs({"off","OFF","oFf",""," \t ",false}) do
      local saved; local r=pairedMinimumRoller(function(value) saved=value; return true end)
      assert(r:configure({min_stats={[current]=off}})); pairedMinimumIs(r,pair,nil)
      eq(saved.min_stats[current],nil); eq(saved.min_stats[legacy],nil)
      eq(r.cfg.target_total,53); eq(r.cfg.use_min_stats,true); eq(r.cfg.require_min_stats_to_stop,true)
      eq(r.cfg.min_stats.STR,5)
      local other=minimumPairs[current=="PRE" and 2 or 1]; pairedMinimumIs(r,other,7)
    end
  end)

  test(current.." configure treats one as Awful and synchronizes numeric updates through either name",function()
    local saved; local r=pairedMinimumRoller(function(value) saved=value; return true end)
    for _,name in ipairs(pair) do
      for _,value in ipairs({1,"1","5",6}) do
        assert(r:configure({min_stats={[name]=value}})); pairedMinimumIs(r,pair,tonumber(value))
        eq(saved.min_stats[current],tonumber(value)); eq(saved.min_stats[legacy],tonumber(value))
        eq(r.cfg.target_total,53); eq(r.cfg.use_min_stats,true)
      end
    end
  end)

  test(current.." configure wins conflicting explicit "..legacy.." values including false",function()
    for _,case in ipairs({
      {current="4",legacy="7",expected=4},{current=1,legacy=7,expected=1},
      {current=false,legacy=7},{current="OFF",legacy=7},{current="",legacy=7},
      {current=7,legacy="off",expected=7},
    }) do
      local r=pairedMinimumRoller()
      assert(r:configure({min_stats={[current]=case.current,[legacy]=case.legacy}}))
      pairedMinimumIs(r,pair,case.expected)
    end
  end)

  test(current.." constructor false clears both names despite saved "..legacy.." seven",function()
    local settings={target_total=53,use_min_stats=true,min_stats={STR=5,[current]=false,[legacy]=7}}
    local r=Roller.new(fake(),settings); pairedMinimumIs(r,pair,nil)
    eq(settings.min_stats[current],false); eq(settings.min_stats[legacy],7)
    eq(r.cfg.target_total,53); eq(r.cfg.use_min_stats,true)
  end)

  test(legacy.." only constructor minimum still migrates to "..current,function()
    local settings={target_total=53,use_min_stats=true,min_stats={[legacy]=7}}
    local r=Roller.new(fake(),settings); pairedMinimumIs(r,pair,7)
    eq(settings.min_stats[current],nil); eq(settings.min_stats[legacy],7)
  end)

  test(current.." constructor numeric value wins conflicting saved "..legacy.." minimum",function()
    for _,value in ipairs({1,5}) do
      local r=Roller.new(fake(),{target_total=53,use_min_stats=true,min_stats={[current]=value,[legacy]=7}})
      pairedMinimumIs(r,pair,value)
    end
  end)

  test(current.." and "..legacy.." commands synchronize numeric and case insensitive OFF updates",function()
    local saved; local r=pairedMinimumRoller(function(value) saved=value; return true end)
    for _,name in ipairs(pair) do
      for _,value in ipairs({"1","6","oFf"}) do
        assert(r:command("SeT "..name:lower().." "..value))
        local expected=tonumber(value); pairedMinimumIs(r,pair,expected)
        eq(saved.min_stats[current],expected); eq(saved.min_stats[legacy],expected)
        eq(r.cfg.target_total,53); eq(r.cfg.use_min_stats,true); eq(r.cfg.min_stats.STR,5)
      end
    end
  end)

  test(current.." OFF preserves the last minimum and total configuration guards",function()
    local saves=0
    local r=Roller.new(fake(),{target_total=53,use_min_stats=true,min_stats={[current]=7,[legacy]=7}},
      function() saves=saves+1; return true end)
    local config=r.cfg
    local ok,err=r:configure({min_stats={[current]="off"}})
    eq(ok,nil); assert(err:find("at least one stat minimum",1,true))
    eq(r.cfg,config); pairedMinimumIs(r,pair,7); eq(saves,0)
    ok,err=r:configure({target_total="off",use_min_stats=false,min_stats={[current]="off"}})
    eq(ok,nil); assert(err:find("target, hard stop, or maximum rolls",1,true))
    eq(r.cfg,config); pairedMinimumIs(r,pair,7); eq(saves,0)
    assert(r:configure({use_min_stats=false,min_stats={[current]="off"}}))
    pairedMinimumIs(r,pair,nil); eq(r.cfg.target_total,53); eq(r.cfg.use_min_stats,false); eq(saves,1)
  end)

  test(current.." and "..legacy.." OFF commands disable minimums when the shared target is last",function()
    for _,name in ipairs(pair) do
      local r=Roller.new(fake(),{target_total=53,use_min_stats=true,min_stats={[current]=7,[legacy]=7}})
      assert(r:command("set "..name.." OFF")); pairedMinimumIs(r,pair,nil)
      eq(r.cfg.use_min_stats,false); eq(r.cfg.target_total,53)
      assert(r:command("set "..name.." 1")); pairedMinimumIs(r,pair,1); eq(r.cfg.use_min_stats,true)
    end
  end)
end

test("paired minimum snapshots save and reload OFF blank and numeric targets in memory",function()
  local Adapter=require("mudlet_adapter")
  local previous={io=io,os=os,lfs=lfs,getMudletHomeDir=getMudletHomeDir,loadfile=loadfile}
  local files={}; local home="/paired-minimum-test-profile"; local destination=home.."/DGHUDData/roller-settings.lua"
  local ok,err=xpcall(function()
    io={open=function(name,mode)
      assert(name==destination or name==destination..".tmp" or name==destination..".bak")
      if mode=="rb" then
        if not files[name] then return nil,"missing" end
        return {read=function(_,format) eq(format,"*a"); return files[name] end,close=function() return true end}
      end
      eq(name,destination..".tmp"); eq(mode,"wb")
      return {write=function(self,source) files[name]=source; return self end,close=function() return true end}
    end}
    os={remove=function(name) files[name]=nil; return true end,rename=function(from,to)
      if not files[from] then return nil,"missing" end
      files[to]=files[from]; files[from]=nil; return true
    end}
    lfs={mkdir=function(base) eq(base,home.."/DGHUDData"); return true end}
    getMudletHomeDir=function() return home end
    loadfile=function(name)
      eq(name,destination); if not files[name] then return nil,"missing" end
      return loadstring(files[name])
    end
    local adapter=Adapter.new()
    for _,pair in ipairs(minimumPairs) do
      for _,value in ipairs({"OFF","",false,1,"5"}) do
        local r=pairedMinimumRoller(function(config) return adapter:saveRollerSettings(config) end)
        assert(r:configure({min_stats={[pair[1]]=value}})); pairedMinimumIs(r,pair,tonumber(value))
        local expected=tonumber(value) or false
        local snapshot=assert(Adapter.rollerSettingsSnapshot(r.cfg))
        eq(snapshot.min_stats[pair[1]],expected); eq(snapshot.min_stats[pair[2]],expected)
        local loaded=assert(Adapter.loadRollerSettings())
        eq(loaded.min_stats[pair[1]],expected); eq(loaded.min_stats[pair[2]],expected)
        eq(loaded.target_total,53); eq(loaded.use_min_stats,true); eq(loaded.min_stats.STR,5)
        local reloaded=Roller.new(fake(),loaded); pairedMinimumIs(reloaded,pair,tonumber(value))
        eq(reloaded.cfg.target_total,53); eq(reloaded.cfg.use_min_stats,true)
        local other=minimumPairs[pair[1]=="PRE" and 2 or 1]; pairedMinimumIs(reloaded,other,7)
      end
    end
  end,debug.traceback)
  io=previous.io; os=previous.os; lfs=previous.lfs; getMudletHomeDir=previous.getMudletHomeDir; loadfile=previous.loadfile
  if not ok then error(err,0) end
end)


test("protocol controls reroll commands even if live config is tampered",function()
  local f=fake(); local r=Roller.new(f,{target_total=60,reroll_command="anything",reroll_delay=0}); r:start(); newRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low Low"); r:onLine(creatorPrompt); r.cfg.reroll_command="n"; f.timers[1].fn(); eq(f.sent[1],"reroll")
end)

test("latent psion discovery cancels a queued reroll before alerting",function()
  local f=fake(); local alerts={}; local r=Roller.new(f,{target_total=77,reroll_delay=1,auto_start_on_name=false},nil,function(message) alerts[#alerts+1]=message end)
  assert(r:start()); currentRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low"); assert(r:onLine(creatorPrompt))
  local timerId=r.state.timer; local stale=f.timers[timerId].fn
  assert(r:onLine("\27[35mSomething stirs behind your eyes. You have a latent psionic gift.\27[0m"))
  eq(r.state.active,false); eq(r.state.latent_psion,true); eq(r.state.auto_suppressed,true); eq(r.state.timer,nil); eq(f.timers[timerId],nil)
  eq(#alerts,1); assert(alerts[1]:find("LATENT PSION DETECTED",1,true)); eq(r:phaseText(),"LATENT PSION FOUND")
  stale(); eq(#f.sent,0)
  assert(r:onLine("Something stirs behind your eyes. You have a latent psionic gift.")); eq(#alerts,1); eq(#f.sent,0)
end)

test("latent psion discovery is detected while inactive and across wrapped output",function()
  local alerts=0; local r=Roller.new(fake(),{auto_start_on_name=false},nil,function() alerts=alerts+1 end)
  assert(r:onLine("[123] 20/20 hp > Something stirs behind your eyes.")); eq(alerts,0)
  assert(r:onLine("You have a latent psionic gift.")); eq(alerts,1); eq(r.state.latent_psion,true); eq(r.state.active,false)
  assert(r:waitReason():find("Automatic input is disabled",1,true))
end)

test("latent psion detector ignores quoted speech and resets on disconnect",function()
  local alerts=0; local r=Roller.new(fake(),{},nil,function() alerts=alerts+1 end)
  eq(r:onLine([[Gia says, "Something stirs behind your eyes. You have a latent psionic gift."]]),false); eq(alerts,0)
  assert(r:onLine("Something stirs behind your eyes. You have a latent psionic gift.")); eq(alerts,1)
  assert(r:onDisconnect()); eq(r.state.latent_psion,false); eq(r.state.auto_suppressed,false); eq(r:phaseText(),"Idle")
end)

test("latent psion alert callback failures cannot resume automatic input",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,reroll_delay=1,auto_start_on_name=false},nil,function() error("audio unavailable") end)
  assert(r:start()); currentRoll(r,"Low Low Low Low Low Low","Low Low Low Low Low"); assert(r:onLine(creatorPrompt)); local stale=f.timers[1].fn
  assert(r:onLine("Something stirs behind your eyes. You have a latent psionic gift.")); stale()
  eq(r.state.active,false); eq(r.state.latent_psion,true); eq(#f.sent,0)
end)

-- Session-high expectations are computed from synthetic captures, independently
-- of Roller.order, Roller.ranks, and the implementation's running aggregates.
local sessionNames={"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","PRE","PER","LUK"}
local sessionLegacyNames={"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","VOI","PER","APP"}
local sessionOldNames={"STR","INT","WIS","DEX","AGI","CON","CHA","WIL","VOI","PER","APP","MP"}
local sessionLabels={"Awful","Poor","Low","Aver","Fair","Good","Great","Excel","Superb"}
local function sessionStats(value,names)
  local out={}; for _,name in ipairs(names or sessionNames) do out[name]=value end; return out
end
local function confirmSession(r,protocol)
  assert(type(r.confirmSessionRoll)=="function","planned Roller:confirmSessionRoll(protocol) API is missing")
  assert(r:confirmSessionRoll(protocol),"complete capture must be confirmed by its matching protocol")
end
local function recordSessionStats(r,stats,protocol,names)
  -- Direct API fixtures represent distinct game reroll transactions.
  assert(r:prepareForReroll(protocol))
  assert(r:record(stats,protocol,names)); confirmSession(r,protocol)
end
local function recordSessionPool(r,pool)
  assert(r:prepareForReroll("arrange"))
  assert(r:recordPool(pool)); confirmSession(r,"arrange")
end
local function sessionRow(rows,name)
  for _,row in ipairs(rows) do if row.name==name then return row end end
  error("missing session row for "..name,2)
end
local function scalarRow(row,allowed)
  assert(type(row)=="table"); eq(getmetatable(row),nil)
  for key,value in pairs(row) do
    assert(allowed[key],"unexpected session row field: "..tostring(key))
    assert(type(value)=="string" or type(value)=="number" or type(value)=="boolean","session row exposes a non-scalar "..tostring(key))
  end
end
local function sessionSnapshot(r)
  assert(type(r.sessionSummary)=="function","planned Roller:sessionSummary() API is missing")
  local summary=r:sessionSummary(); assert(type(summary)=="table"); eq(getmetatable(summary),nil)
  local allowed={active=true,rolls=true,stat_rolls=true,pool_rolls=true,best_total=true,average=true,maximum=true,phase=true,stats=true,pool=true,warning=true,unmet=true,arranged_fit=true,arranged_roll=true}
  for key,value in pairs(summary) do
    assert(allowed[key],"snapshot exposes an internal field: "..tostring(key))
    if key~="stats" and key~="pool" and key~="unmet" then
      assert(type(value)=="string" or type(value)=="number" or type(value)=="boolean","snapshot exposes a non-scalar "..tostring(key))
    end
  end
  eq(type(summary.active),"boolean"); eq(type(summary.phase),"string")
  for _,key in ipairs({"rolls","stat_rolls","pool_rolls","average","maximum"}) do eq(type(summary[key]),"number") end
  eq(type(summary.stats),"table"); eq(type(summary.pool),"table"); eq(type(summary.unmet),"table")
  local fields={name=true,value=true,label=true,roll=true,target=true,target_label=true}
  for _,row in ipairs(summary.stats) do
    scalarRow(row,fields); eq(type(row.name),"string")
    if row.value~=nil then eq(row.label,sessionLabels[row.value]); assert(row.roll>=1) end
    if row.target~=nil then eq(row.target_label,sessionLabels[row.target]) end
  end
  for index,row in ipairs(summary.pool) do
    scalarRow(row,{slot=true,value=true,label=true,roll=true}); eq(row.slot,index)
    eq(row.label,sessionLabels[row.value]); assert(row.roll>=1)
  end
  return summary
end
local function sessionOrderIs(summary,names)
  eq(#summary.stats,#names)
  for index,name in ipairs(names) do eq(summary.stats[index].name,name) end
end
local function sessionPhaseIs(summary,raw,display)
  assert(summary.phase==raw or summary.phase==display,"unexpected session phase: "..tostring(summary.phase))
end
local function fireSessionTimer(f,r)
  local id=r.state.timer; local pending=id and f.timers[id]; assert(pending,"expected one scheduled reroll")
  f.timers[id]=nil; pending.fn(); return pending.delay
end
local function observedNotice(message)
  local text=message:lower()
  return (text:find("observ",1,true) or text:find("best seen",1,true))
    and text:find("not",1,true) and text:find("confirm",1,true)
    and (text:find("cap",1,true) or text:find("limit",1,true))
end
local function noticeCount(messages)
  local count=0
  for _,message in ipairs(messages) do
    if message:find("MINIMUMS NOT YET SEEN",1,true) then
      assert(observedNotice(message),"minimum notice must distinguish observed highs from confirmed caps")
      count=count+1
    end
  end
  return count
end

test("session summary starts empty and exposes only defensive scalar data",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false})
  local first=sessionSnapshot(r); local second=sessionSnapshot(r)
  assert(first~=second); assert(first.stats~=second.stats); assert(first.pool~=second.pool); assert(first.unmet~=second.unmet)
  eq(first.active,false); eq(first.rolls,0); eq(first.stat_rolls,0); eq(first.pool_rolls,0)
  eq(first.average,0); eq(first.maximum,99); sessionPhaseIs(first,"idle","Idle"); eq(#first.pool,0); eq(#first.unmet,0)
  for _,row in ipairs(first.stats) do eq(row.value,nil); eq(row.roll,nil); eq(row.target,nil); eq(row.target_label,nil) end
  first.active=true; first.rolls=999; first.stats[1]={name="INJECTED",value=7}; first.pool[1]={slot=1,value=7}
  local fresh=sessionSnapshot(r); eq(fresh.active,false); eq(fresh.rolls,0); eq(#fresh.pool,0)
  for _,row in ipairs(fresh.stats) do assert(row.name~="INJECTED"); eq(row.value,nil) end
  eq(#f.sent,0); eq(f.next,0)
end)

test("record tracks independent named highs on rejected totals and retains first tied roll",function()
  local r=Roller.new(fake(),{target_total=77,auto_start_on_name=false,use_min_stats=true,min_stats={INT=7,PRE=7,LUK=6}})
  assert(r:start())
  local first=sessionStats(5); first.STR=6; first.INT=4
  local second=sessionStats(1); second.STR=6; second.INT=6; second.PRE=6; second.LUK=5
  recordSessionStats(r,first,"creator",sessionNames); recordSessionStats(r,second,"creator",sessionNames)
  eq(r:qualified(r.state.last),false)
  local summary=sessionSnapshot(r); sessionOrderIs(summary,sessionNames)
  eq(summary.active,true); eq(summary.rolls,2); eq(summary.stat_rolls,2); eq(summary.pool_rolls,0)
  eq(summary.best_total,55); eq(summary.average,42.5); eq(summary.maximum,99); sessionPhaseIs(summary,"awaiting_prompt","Waiting for prompt")
  for _,name in ipairs(sessionNames) do
    local row=sessionRow(summary.stats,name)
    local improved=name=="INT" or name=="PRE"
    eq(row.value,(improved or name=="STR") and 6 or 5); eq(row.roll,improved and 2 or 1)
    eq(r.state.stat_highs[name].value,row.value); eq(r.state.stat_highs[name].roll,row.roll)
  end
  eq(sessionRow(summary.stats,"INT").target,7); eq(sessionRow(summary.stats,"INT").target_label,"Great")
  eq(sessionRow(summary.stats,"LUK").target,6); eq(sessionRow(summary.stats,"STR").target,nil)
  recordSessionStats(r,second,"creator",sessionNames); eq(sessionRow(sessionSnapshot(r).stats,"INT").roll,2)
  eq(sessionRow(summary.stats,"INT").roll,2); eq(summary.rolls,2)
end)

test("mixed current and legacy formats reset evidence and preserve actual screen labels",function()
  local r=Roller.new(fake(),{target_total=77,auto_start_on_name=false,use_min_stats=true,min_stats={PRE=7,LUK=6}})
  assert(r:start())
  updatedRoll(r,"Poor Poor Poor Poor Poor Poor","Poor Poor Good Poor Fair")
  confirmSession(r,"creator")
  assert(r:onOutgoing("reroll"))
  currentRoll(r,"Low Low Low Low Low Low","Low Low Aver Low Great")
  confirmSession(r,"creator")
  local legacy=sessionSnapshot(r); sessionOrderIs(legacy,sessionLegacyNames)
  eq(sessionRow(legacy.stats,"VOI").value,4); eq(sessionRow(legacy.stats,"VOI").target,7)
  eq(sessionRow(legacy.stats,"APP").value,7); eq(sessionRow(legacy.stats,"APP").target,6)
  eq(legacy.stat_rolls,1); eq(legacy.rolls,2)
  eq(r.state.stat_highs.PRE,nil)
  eq(r.state.stat_highs.VOI.value,4); eq(r.state.stat_highs.VOI.roll,2)
  eq(r.state.stat_highs.LUK,nil)
  eq(r.state.stat_highs.APP.value,7); eq(r.state.stat_highs.APP.roll,2)
  assert(r:onOutgoing("reroll")); newRoll(r,"Aver Aver Aver Aver Aver Aver","Aver Aver Aver Aver Aver Good")
  confirmSession(r,"creator")
  local old=sessionSnapshot(r); sessionOrderIs(old,sessionOldNames); eq(old.maximum,108)
  eq(sessionRow(old.stats,"MP").value,6); eq(sessionRow(old.stats,"MP").roll,3)
  eq(old.stat_rolls,1); eq(sessionRow(old.stats,"VOI").roll,3); eq(sessionRow(old.stats,"APP").value,4)
  assert(r:onOutgoing("reroll")); updatedRoll(r,"Low Low Low Low Low Low","Low Low Low Low Aver")
  confirmSession(r,"creator")
  local current=sessionSnapshot(r); sessionOrderIs(current,sessionNames); eq(current.maximum,108); eq(current.best_total,50)
  eq(current.stat_rolls,1); eq(current.pool_rolls,0); eq(current.rolls,4)
  eq(sessionRow(current.stats,"PRE").value,3); eq(sessionRow(current.stats,"PRE").roll,4)
  eq(sessionRow(current.stats,"LUK").value,4); eq(sessionRow(current.stats,"LUK").roll,4)
  eq(r.state.stat_highs.MP,nil); eq(r.state.stat_highs.VOI,nil); eq(r.state.stat_highs.APP,nil)
  for index,name in ipairs(sessionNames) do eq(r.state.stat_order[index],name) end
end)

test("rank aliases and ANSI captures produce canonical observed labels",function()
  local r=Roller.new(fake(),{target_total=77,auto_start_on_name=false}); assert(r:start())
  assert(r:onLine("\27[36m"..firstHeader.."\27[0m"))
  assert(r:onLine("\27[32mAwful Poor Low Average Fair Good\27[0m"))
  assert(r:onLine("\27[36m"..updatedSecondHeader.."\27[0m"))
  assert(r:onLine("\27[32mExcel Superb Aver Great Good\27[0m"))
  confirmSession(r,"creator")
  local expected={1,2,3,4,5,6,8,9,4,7,6}; local summary=sessionSnapshot(r)
  for index,name in ipairs(sessionNames) do local row=sessionRow(summary.stats,name); eq(row.value,expected[index]); eq(row.label,sessionLabels[expected[index]]); eq(row.roll,1) end
  eq(summary.stat_rolls,1); eq(summary.best_total,55)
  assert(r:onOutgoing("reroll")); assert(r:onLine("Pool: Excel Superb Great Good Fair Average Aver Low Poor Awful Good"))
  confirmSession(r,"arrange")
  summary=sessionSnapshot(r); eq(summary.pool_rolls,1); eq(summary.stat_rolls,1)
  eq(summary.pool[1].label,"Superb"); eq(summary.pool[2].label,"Excel"); eq(summary.pool[3].label,"Great")
  eq(sessionRow(summary.stats,"STR").value,1)
end)

test("sorted pool slots keep first highs and global roll indices without assigning named stats",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false}); assert(r:start())
  local first={3,7,2,6,4,6,1,5,2,4,5}; local original={3,7,2,6,4,6,1,5,2,4,5}
  recordSessionPool(r,first); local poolOnly=sessionSnapshot(r)
  eq(poolOnly.rolls,1); eq(poolOnly.stat_rolls,0); eq(poolOnly.pool_rolls,1)
  for _,row in ipairs(poolOnly.stats) do eq(row.value,nil); eq(row.roll,nil) end
  eq(next(r.state.stat_highs),nil)
  for index,value in ipairs(original) do eq(first[index],value); eq(r.state.last.pool[index],value) end
  recordSessionStats(r,sessionStats(4),"creator",sessionNames)
  recordSessionPool(r,{6,3,5,4,5,6,3,4,3,6,3})
  local summary=sessionSnapshot(r); local expected={7,6,6,5,5,4,4,3,3,3,3}
  eq(summary.rolls,3); eq(summary.stat_rolls,1); eq(summary.pool_rolls,2); eq(#summary.pool,11)
  for index,value in ipairs(expected) do
    local row=summary.pool[index]; eq(row.slot,index); eq(row.value,value); eq(row.roll,index>=9 and 3 or 1)
    eq(r.state.pool_highs[index].value,value); eq(r.state.pool_highs[index].roll,row.roll)
  end
  for _,row in ipairs(summary.stats) do eq(row.value,4); eq(row.roll,2) end
  eq(poolOnly.pool[9].value,2); eq(poolOnly.pool[9].roll,1)
  eq(#f.sent,0); eq(f.next,0)
end)

test("twelve to eleven pool slots reset highs and retain the confirmed best denominator",function()
  local r=Roller.new(fake(),{target_total=77,auto_start_on_name=false}); assert(r:start())
  recordSessionPool(r,{7,7,7,7,7,7,7,7,7,7,7,7}); local twelve=sessionSnapshot(r)
  eq(twelve.maximum,108); eq(twelve.best_total,84); eq(#twelve.pool,12); eq(twelve.pool[12].value,7); eq(twelve.pool[12].roll,1)
  recordSessionPool(r,{6,6,6,6,6,6,6,6,6,6,6}); local eleven=sessionSnapshot(r)
  eq(eleven.maximum,108); eq(eleven.best_total,84); eq(eleven.average,75); eq(eleven.pool_rolls,1); eq(eleven.rolls,2); eq(#eleven.pool,11)
  for index=1,11 do eq(eleven.pool[index].value,6); eq(eleven.pool[index].roll,2) end
  eq(r.state.pool_highs[12],nil)
  eq(eleven.stat_rolls,0); eq(next(r.state.stat_highs),nil)
end)

test("original settings stats order and pool mutations cannot rewrite observed history",function()
  local settings={target_total=77,auto_start_on_name=false,use_min_stats=true,min_stats={INT=7}}
  local r=Roller.new(fake(),settings); settings.min_stats.INT=1; settings.target_total=1
  assert(r:start()); local stats=sessionStats(5); local names={}
  for index,name in ipairs(sessionNames) do names[index]=name end
  assert(r:record(stats,"creator",names)); stats.INT=7; stats.STR=nil; names[1]="INJECTED"; names[12]="MP"
  confirmSession(r,"creator")
  assert(r:prepareForReroll("arrange"))
  local pool={1,2,3,4,5,6,7,1,2,3,4}; assert(r:recordPool(pool)); pool[1]=7; pool[7]=1; pool[12]=7
  confirmSession(r,"arrange")
  local summary=sessionSnapshot(r); sessionOrderIs(summary,sessionNames)
  eq(sessionRow(summary.stats,"INT").value,5); eq(sessionRow(summary.stats,"INT").target,7)
  eq(sessionRow(summary.stats,"STR").value,5); eq(r.cfg.target_total,77)
  eq(r.state.stat_order[1],"STR"); eq(#r.state.stat_order,11); eq(#r.state.last.pool,11)
  eq(r.state.last.pool[1],1); eq(r.state.last.pool[7],7); eq(summary.pool[1].value,7)
  summary.stats[1].value=99; summary.stats[1].roll=999; summary.stats[2].target=1
  summary.pool[1].value=99; summary.pool[1].roll=999; summary.rolls=999; summary.stats[1]=nil
  summary.unmet[1].value=99; summary.unmet[1].roll=999; summary.unmet[1].target=1
  local fresh=sessionSnapshot(r); eq(fresh.rolls,2); eq(sessionRow(fresh.stats,"STR").value,5)
  eq(sessionRow(fresh.stats,"STR").roll,1); eq(sessionRow(fresh.stats,"INT").target,7)
  eq(sessionRow(fresh.unmet,"INT").value,5); eq(sessionRow(fresh.unmet,"INT").target,7)
  eq(fresh.pool[1].value,7); eq(fresh.pool[1].roll,2)
end)

test("partial malformed expired and informational stat captures do not advance session highs",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false}); assert(r:start())
  local invalid={
    {firstHeader,"Good Good Good",updatedSecondHeader,"Good Good Good Good Good",creatorPrompt},
    {firstHeader,"Good Good Good Good Good Mystery",updatedSecondHeader,"Good Good Good Good Good",creatorPrompt},
    {firstHeader,"Good Good Good Good Good Good",updatedSecondHeader,"Good Good Good Good",creatorPrompt},
    {"Fit for a Fighter: Great    primes: STR DEX","A guide says Great Great Great Great Great Great",creatorPrompt},
  }
  for _,lines in ipairs(invalid) do for _,line in ipairs(lines) do r:onLine(line) end end
  assert(r:onLine(firstHeader)); assert(r:onLine("Good Good Good Good Good Good"))
  for index=1,9 do r:onLine("unrelated line "..index) end
  r:onLine(updatedSecondHeader); r:onLine("Great Great Great Great Great"); r:onLine(creatorPrompt)
  local summary=sessionSnapshot(r); eq(summary.rolls,0); eq(summary.stat_rolls,0); eq(next(r.state.stat_highs),nil)
  eq(#f.sent,0); eq(f.next,0)
  updatedRoll(r,"Fair Fair Fair Fair Fair Fair","Fair Fair Fair Fair Fair"); assert(r:onLine(creatorPrompt))
  local first=sessionSnapshot(r); eq(first.rolls,1); eq(first.stat_rolls,1)
  eq(r:onLine(creatorPrompt),false); r:onLine("Fit for a Fighter: Great    primes: STR DEX")
  local repeated=sessionSnapshot(r); eq(repeated.rolls,1); eq(sessionRow(repeated.stats,"STR").value,5); eq(sessionRow(repeated.stats,"STR").roll,1)
  eq(f.next,1); eq(#f.sent,0)
end)

test("passive complete captures count only at a supported prompt and never duplicate redraws",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=true,reroll_delay=.25})
  updatedRoll(r,"Good Good Good Good Good Good","Good Good Good Good Good")
  eq(sessionSnapshot(r).stat_rolls,0)
  eq(r:onLine([[A guide says, "reroll done ? help"]]),false); eq(sessionSnapshot(r).rolls,0)
  assert(r:onLine(creatorPrompt)); eq(sessionSnapshot(r).stat_rolls,1)
  eq(r:onLine(creatorPrompt),false); eq(sessionSnapshot(r).rolls,1); eq(f.next,1)
  eq(fireSessionTimer(f,r),.25); eq(#f.sent,1); eq(f.sent[1],"reroll")
  assert(r:onLine("> reroll")); r:onLine("That set was too weak to offer -- rolling again.")
  assert(r:onLine("Pool: Good Good Good Good Good Good Good Good Good Good Good")); assert(r:onLine(arrangeResetPrompt))
  eq(sessionSnapshot(r).rolls,2); eq(sessionSnapshot(r).stat_rolls,1); eq(sessionSnapshot(r).pool_rolls,1)
  eq(r:onLine(arrangeResetPrompt),false); eq(r:onLine("Pool: Good Good Good Good Good Good Good Good Good Good Good"),false)
  eq(sessionSnapshot(r).pool_rolls,1); eq(#f.sent,1); eq(f.next,2)
end)

test("partial malformed and empty pools never become session slot highs",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=true})
  for _,line in ipairs({"Pool: Good Good Fair","Pool: Good Mystery Fair","Pool: (empty)","Pool: Good Good Good Good Good Good Good Good Good Good Good Good Good"}) do
    r:onLine(line); r:onLine(arrangePrompt)
  end
  local summary=sessionSnapshot(r); eq(summary.rolls,0); eq(summary.pool_rolls,0); eq(#summary.pool,0)
  eq(#f.sent,0); eq(f.next,0)
  assert(r:onLine("Pool: Good Good Good Good Good Good Good Good Good Good Good"))
  eq(sessionSnapshot(r).pool_rolls,0); r:onLine("Pool: Good Good Fair"); eq(r:onLine(arrangePrompt),false)
  eq(sessionSnapshot(r).pool_rolls,0)
end)

test("stop and manual reroll preserve highs while reset and a new start clear them",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false,reroll_delay=1}); assert(r:start())
  updatedRoll(r,"Good Good Good Good Good Good","Good Good Good Good Good"); assert(r:onLine(creatorPrompt))
  local stale=f.timers[r.state.timer].fn
  assert(r:onOutgoing("reroll")); stale(); eq(#f.sent,0)
  local rerolled=sessionSnapshot(r); eq(rerolled.rolls,1); eq(sessionRow(rerolled.stats,"INT").value,6)
  updatedRoll(r,"Fair Fair Fair Fair Fair Fair","Fair Fair Fair Fair Fair"); confirmSession(r,"creator"); eq(sessionSnapshot(r).rolls,2)
  eq(sessionRow(sessionSnapshot(r).stats,"INT").value,6); eq(sessionRow(sessionSnapshot(r).stats,"INT").roll,1)
  assert(r:command("stop")); local stopped=sessionSnapshot(r)
  eq(stopped.active,false); sessionPhaseIs(stopped,"idle","Idle"); eq(stopped.stat_rolls,2); eq(stopped.rolls,2)
  eq(sessionRow(stopped.stats,"INT").value,6); eq(sessionRow(stopped.stats,"INT").roll,1)
  assert(r:reset()); local reset=sessionSnapshot(r)
  eq(reset.rolls,0); eq(reset.stat_rolls,0); eq(reset.pool_rolls,0); eq(#reset.pool,0)
  assert(not reset.warning); eq(#reset.unmet,0)
  eq(next(r.state.stat_highs),nil); eq(next(r.state.pool_highs),nil)
  assert(r:start()); recordSessionPool(r,{7,6,5,4,3,2,1,6,5,4,3}); assert(r:stop())
  eq(sessionSnapshot(r).pool_rolls,1); eq(sessionSnapshot(r).pool[1].value,7)
  assert(r:start()); local restarted=sessionSnapshot(r)
  eq(restarted.active,true); eq(restarted.rolls,0); eq(restarted.stat_rolls,0); eq(restarted.pool_rolls,0)
  eq(#restarted.pool,0); eq(next(r.state.stat_highs),nil); eq(next(r.state.pool_highs),nil)
  eq(stopped.rolls,2); eq(sessionRow(stopped.stats,"INT").value,6)
end)

test("fifth constructor callback receives reset start record pool configure and stop snapshots",function()
  local f=fake(); local events={}; local saves=0; local alerts=0
  local r=Roller.new(f,{target_total=77,auto_start_on_name=false,min_stats={INT=7}},
    function() saves=saves+1; return true end,function() alerts=alerts+1 end,
    function(summary) events[#events+1]=summary end)
  eq(#events,1); eq(events[1].active,false); eq(events[1].rolls,0); sessionPhaseIs(events[1],"idle","Idle")
  assert(r:start()); eq(events[#events].active,true); eq(events[#events].rolls,0)
  local before=#events; assert(r:record(sessionStats(6),"creator",sessionNames)); eq(#events,before+1)
  eq(events[#events].stat_rolls,0); eq(events[#events].rolls,0)
  before=#events; confirmSession(r,"creator"); eq(#events,before+1)
  eq(events[#events].stat_rolls,1); sessionPhaseIs(events[#events],"awaiting_prompt","Waiting for prompt")
  assert(r:prepareForReroll("arrange"))
  before=#events; assert(r:recordPool({7,6,5,4,3,2,1,6,5,4,3})); eq(#events,before+1)
  eq(events[#events].pool_rolls,0); eq(events[#events].rolls,1)
  before=#events; confirmSession(r,"arrange"); eq(#events,before+1)
  eq(events[#events].pool_rolls,1); eq(events[#events].rolls,2)
  before=#events; assert(r:configure({use_min_stats=true,min_stats={INT=7}})); eq(#events,before+1)
  eq(sessionRow(events[#events].stats,"INT").target,7); eq(saves,1); eq(alerts,0)
  before=#events; assert(r:stop()); eq(#events,before+1); eq(events[#events].active,false); eq(events[#events].rolls,2)
  before=#events; assert(r:reset()); eq(#events,before+1); eq(events[#events].rolls,0)
  for index,event in ipairs(events) do
    for other=1,index-1 do assert(event~=events[other]); assert(event.stats~=events[other].stats); assert(event.pool~=events[other].pool) end
  end
  eq(events[1].rolls,0); eq(events[1].active,false); eq(#f.sent,0); eq(f.next,0)
end)

test("session callback mutations are isolated from config highs and later callbacks",function()
  local f=fake(); local calls=0
  local r=Roller.new(f,{target_total=77,auto_start_on_name=false,use_min_stats=true,min_stats={INT=7}},nil,nil,function(summary)
    calls=calls+1; summary.active=false; summary.rolls=999
    for _,row in ipairs(summary.stats) do row.value=1; row.roll=999; row.target=1 end
    for _,row in ipairs(summary.pool) do row.value=1; row.roll=999 end
    for _,row in ipairs(summary.unmet) do row.value=1; row.roll=999; row.target=1 end
    summary.stats={}; summary.pool={}; summary.unmet={}
  end)
  assert(r:start()); recordSessionStats(r,sessionStats(6),"creator",sessionNames)
  recordSessionPool(r,{7,6,5,4,3,2,1,6,5,4,3})
  local summary=sessionSnapshot(r); assert(calls>=4); eq(summary.active,true); eq(summary.rolls,2)
  eq(sessionRow(summary.stats,"INT").value,6); eq(sessionRow(summary.stats,"INT").roll,1)
  eq(sessionRow(summary.stats,"INT").target,7); eq(r.cfg.min_stats.INT,7)
  eq(summary.pool[1].value,7); eq(summary.pool[1].roll,2); eq(#f.sent,0); eq(f.next,0)
end)

test("throwing session callbacks never break recording configuration or reroll timers",function()
  local f=fake(); local calls=0; local saves=0
  local r=Roller.new(f,{target_total=77,auto_start_on_name=false,reroll_delay=.5},function() saves=saves+1; return true end,nil,function()
    calls=calls+1; error("synthetic session renderer failure")
  end)
  assert(r:start()); updatedRoll(r,"Good Good Good Good Good Good","Good Good Good Good Good")
  assert(r:onLine(creatorPrompt)); eq(#f.sent,0); eq(f.next,1); eq(fireSessionTimer(f,r),.5)
  eq(#f.sent,1); eq(f.sent[1],"reroll"); eq(r.state.active,true)
  assert(r:configure({show_every_roll=false})); eq(saves,1)
  recordSessionPool(r,{7,6,5,4,3,2,1,6,5,4,3}); assert(r:stop()); assert(r:reset())
  assert(calls>=7,"every session publication must safely invoke the callback")
  eq(r.state.rolls,0); eq(r.state.active,false); eq(#f.sent,1)
end)

test("invalid captures and failed configure do not publish a changed session",function()
  local events={}; local r=Roller.new(fake(),{target_total=77,auto_start_on_name=false},function() return nil,"synthetic save failure" end,nil,function(summary) events[#events+1]=summary end)
  assert(r:start()); local before=#events
  eq(r:record({STR=7},"creator",sessionNames),false)
  for _,bad in ipairs({0,10,"Good",math.huge,0/0}) do
    local stats=sessionStats(6); stats.INT=bad; eq(r:record(stats,"creator",sessionNames),false)
  end
  eq(r:recordPool({7,6,5}),false); eq(r:recordPool({7,6,5,4,3,2,1,6,5,4,10}),false)
  local ok=r:configure({target_total="invalid"}); eq(ok,nil)
  local saved,err=r:configure({target_total=60}); eq(saved,nil); eq(err,"synthetic save failure")
  eq(#events,before); eq(r.cfg.target_total,77); eq(sessionSnapshot(r).rolls,0)
end)

test("disabled or achieved stat minimums have no unmet warning or inferred targets",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false,show_every_roll=false,use_min_stats=false,min_stats={INT=7}})
  assert(r:start()); for index=1,100 do recordSessionStats(r,sessionStats(6),"creator",sessionNames) end
  local disabled=sessionSnapshot(r); eq(disabled.stat_rolls,100); assert(not disabled.warning); eq(#disabled.unmet,0)
  for _,row in ipairs(disabled.stats) do eq(row.target,nil); eq(row.target_label,nil) end
  eq(noticeCount(f.messages),0)
  assert(r:configure({use_min_stats=true,min_stats={INT=6}}))
  local achieved=sessionSnapshot(r); eq(sessionRow(achieved.stats,"INT").target,6)
  eq(sessionRow(achieved.stats,"INT").target_label,"Good"); assert(not achieved.warning); eq(#achieved.unmet,0)
  assert(r:configure({use_min_stats=false})); eq(sessionRow(sessionSnapshot(r).stats,"INT").target,nil)
  eq(r.state.stat_highs.INT.value,6); eq(r.state.stat_highs.INT.roll,1); eq(#f.sent,0); eq(f.next,0)
end)

test("warning checkpoints count only complete named stat rolls and never pool slots",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false,show_every_roll=false,use_min_stats=true,min_stats={INT=7}})
  assert(r:start()); for index=1,99 do recordSessionStats(r,sessionStats(6),"creator",sessionNames) end
  for index=1,3 do recordSessionPool(r,{7,7,7,7,7,7,7,7,7,7,7}) end
  local before=sessionSnapshot(r); eq(before.rolls,102); eq(before.stat_rolls,99); eq(before.pool_rolls,3)
  assert(not before.warning); eq(noticeCount(f.messages),0); eq(sessionRow(before.stats,"INT").value,6)
  recordSessionStats(r,sessionStats(6),"creator",sessionNames); local at=sessionSnapshot(r)
  eq(at.stat_rolls,100); assert(at.warning); eq(noticeCount(f.messages),1)
  eq(sessionRow(at.unmet,"INT").target,7)
  for index=1,3 do recordSessionPool(r,{7,7,7,7,7,7,7,7,7,7,7}) end
  recordSessionStats(r,sessionStats(5),"creator",sessionNames); eq(noticeCount(f.messages),1)
  eq(sessionRow(sessionSnapshot(r).stats,"INT").value,6); eq(#f.sent,0); eq(f.next,0)
end)

test("425 synthetic valid rolls report target Great versus observed Good without changing commands",function()
  local f=fake(); local saves=0; local publications={}; local checkpoints={}
  local r=Roller.new(f,{target_total=53,auto_start_on_name=false,reroll_delay=.125,show_every_roll=false,
    use_min_stats=true,require_min_stats_to_stop=true,min_stats={INT=7,PRE=7,LUK=7}},
    function() saves=saves+1; return true end,nil,function(summary) publications[#publications+1]=summary end)
  assert(r:start()); local expectedHighs={}; local expectedSum=0; local expectedBest=0
  for index=1,425 do
    local labels={}; local total=0
    for slot,name in ipairs(sessionNames) do
      local value=1+((index*5+slot*3)%6); labels[slot]=sessionLabels[value]; total=total+value
      if not expectedHighs[name] or value>expectedHighs[name].value then expectedHighs[name]={value=value,roll=index} end
    end
    expectedSum=expectedSum+total; expectedBest=math.max(expectedBest,total)
    local before=#f.messages
    updatedRoll(r,table.concat(labels," ",1,6),table.concat(labels," ",7,11))
    assert(r:onLine(creatorPrompt)); eq(r:onLine(creatorPrompt),false); eq(r.state.rolls,index)
    for message=before+1,#f.messages do
      if f.messages[message]:find("MINIMUMS NOT YET SEEN",1,true) then assert(observedNotice(f.messages[message])); checkpoints[#checkpoints+1]=index end
    end
    eq(fireSessionTimer(f,r),.125); eq(#f.sent,index); eq(f.sent[index],"reroll")
    eq(r:onLine(creatorPrompt),false); assert(r:onLine("> reroll")); r:onLine("That set was too weak to offer -- rolling again.")
  end
  local summary=sessionSnapshot(r); sessionOrderIs(summary,sessionNames)
  eq(summary.rolls,425); eq(summary.stat_rolls,425); eq(summary.pool_rolls,0); eq(summary.maximum,99)
  eq(summary.best_total,expectedBest); eq(summary.average,expectedSum/425); eq(summary.active,true)
  for _,name in ipairs(sessionNames) do
    local row=sessionRow(summary.stats,name); eq(row.value,expectedHighs[name].value); eq(row.value,6)
    eq(row.label,"Good"); eq(row.roll,expectedHighs[name].roll)
  end
  assert(summary.warning); eq(#summary.unmet,3)
  for _,name in ipairs({"INT","PRE","LUK"}) do
    eq(sessionRow(summary.stats,name).target,7); eq(sessionRow(summary.stats,name).target_label,"Great")
    eq(sessionRow(summary.unmet,name).target,7); eq(r.cfg.min_stats[name],7)
  end
  eq(#checkpoints,4); for index,roll in ipairs({100,200,300,400}) do eq(checkpoints[index],roll) end
  eq(saves,0); eq(r.cfg.target_total,53); eq(f.next,425); eq(next(f.timers),nil)
  assert(#publications>=427); eq(publications[#publications].stat_rolls,425)
  assert(r:command("stats")); local report=f.messages[#f.messages]
  assert(observedNotice(report),"report must identify observed highs as not a confirmed cap")
  for _,name in ipairs(sessionNames) do assert(report:find(name,1,true),"report table is missing "..name) end
  for _,name in ipairs({"INT","PRE","LUK"}) do
    local found=false
    for line in report:gmatch("[^\n]+") do if line:find(name,1,true) and line:find("Great",1,true) and line:find("Good",1,true) then found=true end end
    assert(found,"report must show target Great and observed Good for "..name)
  end
  eq(#f.sent,425); eq(saves,0)
end)

test("session publishing preserves modern and legacy manual acceptance and stale timer safety",function()
  for _,legacy in ipairs({false,true}) do
    local f=fake(); local events={}; local r=Roller.new(f,{target_total=77,auto_start_on_name=false,reroll_delay=.25},nil,nil,function(summary) events[#events+1]=summary end)
    assert(r:start())
    local function capture(label)
      if legacy then assert(r:onLine(legacyHeader)); assert(r:onLine(table.concat({label,label,label,label,label,label,label,label,label,label,label}," ")))
      else updatedRoll(r,table.concat({label,label,label,label,label,label}," "),table.concat({label,label,label,label,label}," ")) end
      assert(r:onLine(legacy and legacyPrompt or creatorPrompt))
    end
    capture("Good"); local stale=f.timers[r.state.timer].fn
    assert(r:onOutgoing(legacy and "n" or "reroll")); stale(); eq(#f.sent,0)
    capture("Fair"); eq(fireSessionTimer(f,r),.25); eq(#f.sent,1); eq(f.sent[1],legacy and "n" or "reroll")
    capture("Great"); local summary=sessionSnapshot(r)
  eq(summary.active,false); sessionPhaseIs(summary,"held","Result held"); eq(summary.stat_rolls,3); eq(summary.rolls,3)
    eq(sessionRow(summary.stats,"INT").value,7); eq(sessionRow(summary.stats,"INT").roll,3)
    eq(#f.sent,1); assert(r.state.result_held); assert(#events>0)
    eq(r:onLine(legacy and legacyPrompt or creatorPrompt),false); stale(); eq(#f.sent,1)
    assert(r:onOutgoing(legacy and "y" or "done")); eq(sessionSnapshot(r).stat_rolls,3); eq(#f.sent,1)
    for _,command in ipairs(f.sent) do assert(command~="done" and command~="y") end
  end
end)

test("a checkpoint notice leaves normal qualification at the next prompt intact",function()
  local f=fake(); local r=Roller.new(f,{target_total=66,auto_start_on_name=false,show_every_roll=false,
    use_min_stats=true,require_min_stats_to_stop=false,min_stats={INT=7}})
  assert(r:start()); for index=1,99 do recordSessionStats(r,sessionStats(6),"creator",sessionNames) end
  assert(r:onOutgoing("reroll")); updatedRoll(r,"Good Good Good Good Good Good","Good Good Good Good Good")
  local captured=sessionSnapshot(r); eq(captured.stat_rolls,99); eq(captured.active,true); assert(not captured.warning)
  eq(noticeCount(f.messages),0); eq(#f.sent,0); eq(f.next,0); eq(r.cfg.min_stats.INT,7)
  assert(r:onLine(creatorPrompt)); local held=sessionSnapshot(r)
  eq(held.active,false); eq(held.rolls,100); sessionPhaseIs(held,"held","Result held")
  eq(held.stat_rolls,100); eq(noticeCount(f.messages),1)
  assert(r.state.result_held); eq(#f.sent,0); eq(f.next,0); eq(r.cfg.target_total,66); eq(r.cfg.min_stats.INT,7)
end)

test("assignment method and quoted decision prompts leave complete captures provisional",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false,show_every_roll=false}); assert(r:start())
  r:onLine("Step 7 of 10 - Characteristics")
  updatedRoll(r,"Great Great Great Great Great Great","Great Great Great Great Great")
  eq(r.state.rolls,1); eq(r.state.last.total,77)
  eq(r:onLine("raise <stat>  lower <stat>  reset  done  ? help"),false)
  eq(r:onLine([[A guide says, "reroll done ? help"]]),false)
  local summary=sessionSnapshot(r); eq(summary.rolls,0); eq(summary.stat_rolls,0); eq(summary.pool_rolls,0)
  eq(summary.best_total,nil); eq(summary.average,0); eq(next(r.state.stat_highs),nil); eq(r.state.stat_order,nil)
  for _,row in ipairs(summary.stats) do eq(row.value,nil); eq(row.roll,nil) end
  assert(r:command("stats")); local report=f.messages[#f.messages]
  assert(report:find("Confirmed rolls: 0",1,true)); assert(not report:find("Best:",1,true)); assert(not report:find("Worst:",1,true))
  eq(#f.sent,0); eq(f.next,0)
end)

test("one hundred legacy redraws before a decision prompt produce one confirmed observation",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false,show_every_roll=false,use_min_stats=true,min_stats={PRE=7}})
  assert(r:start())
  for index=1,100 do
    local labels={}; for slot=1,11 do labels[slot]=index==1 and "Great" or "Good" end
    assert(r:onLine(legacyHeader)); assert(r:onLine(table.concat(labels," ")))
  end
  local provisional=sessionSnapshot(r); eq(r.state.rolls,100); eq(provisional.rolls,0); eq(provisional.stat_rolls,0)
  eq(provisional.best_total,nil); eq(provisional.average,0); eq(next(r.state.stat_highs),nil); eq(noticeCount(f.messages),0)
  assert(r:onLine(legacyPrompt)); local confirmed=sessionSnapshot(r)
  eq(r.state.rolls,100); eq(confirmed.rolls,1); eq(confirmed.stat_rolls,1); eq(confirmed.best_total,66); eq(confirmed.average,66)
  sessionOrderIs(confirmed,sessionLegacyNames)
  for _,row in ipairs(confirmed.stats) do eq(row.value,6); eq(row.label,"Good"); eq(row.roll,1) end
  eq(r:onLine(legacyPrompt),false); eq(r:onLine(legacyPrompt),false); eq(sessionSnapshot(r).rolls,1)
  eq(noticeCount(f.messages),0); eq(#f.sent,0); eq(f.next,1)
  assert(r:command("stats")); local report=f.messages[#f.messages]
  assert(report:find("Confirmed rolls: 1",1,true)); assert(report:find("Total=66/99",1,true)); assert(not report:find("Total=77/99",1,true))
end)

test("ninety nine legacy observations plus one current format do not trigger a hundred roll warning",function()
  local f=fake(); local r=Roller.new(f,{target_total=77,auto_start_on_name=false,show_every_roll=false,use_min_stats=true,min_stats={PRE=7}})
  assert(r:start()); for index=1,99 do recordSessionStats(r,sessionStats(6,sessionLegacyNames),"legacy",sessionLegacyNames) end
  eq(sessionSnapshot(r).stat_rolls,99); eq(noticeCount(f.messages),0)
  recordSessionStats(r,sessionStats(5),"creator",sessionNames)
  local changed=sessionSnapshot(r); eq(changed.rolls,100); eq(changed.stat_rolls,1); eq(changed.best_total,66)
  eq(changed.maximum,99); sessionOrderIs(changed,sessionNames); assert(not changed.warning); eq(noticeCount(f.messages),0)
  eq(r.state.stat_highs.VOI,nil); eq(r.state.stat_highs.APP,nil); eq(r.state.stat_highs.MP,nil)
  for _,row in ipairs(changed.stats) do eq(row.value,5); eq(row.roll,100) end
  for index=1,99 do recordSessionStats(r,sessionStats(5),"creator",sessionNames) end
  local checkpoint=sessionSnapshot(r); eq(checkpoint.rolls,199); eq(checkpoint.stat_rolls,100); assert(checkpoint.warning)
  eq(noticeCount(f.messages),1); eq(#f.sent,0); eq(f.next,0)
end)

test("confirmation requires an active fresh matching capture and publishes each capture once",function()
  local f=fake(); local events={}; local r=Roller.new(f,{target_total=77,auto_start_on_name=false},nil,nil,function(summary) events[#events+1]=summary end)
  assert(r:record(sessionStats(7),"creator",sessionNames)); eq(r:confirmSessionRoll("creator"),false)
  eq(sessionSnapshot(r).rolls,0)
  assert(r:start()); assert(r:record(sessionStats(6),"creator",sessionNames)); local before=#events
  eq(r:confirmSessionRoll("legacy"),false); eq(r:confirmSessionRoll("arrange"),false)
  eq(#events,before); eq(sessionSnapshot(r).rolls,0); eq(next(r.state.stat_highs),nil)
  confirmSession(r,"creator"); eq(#events,before+1); eq(sessionSnapshot(r).rolls,1)
  eq(r:confirmSessionRoll("creator"),false); eq(#events,before+1); eq(sessionSnapshot(r).stat_rolls,1)
  assert(r:onOutgoing("reroll")); before=#events; eq(r:confirmSessionRoll("creator"),false); eq(#events,before)
  assert(r:stop()); eq(r:confirmSessionRoll("creator"),false); eq(sessionSnapshot(r).rolls,1)
  eq(#f.sent,0); eq(f.next,0)
end)

test("full legacy redraw while reroll is pending confirms once until the timer sends n",function()
  local f=fake(); local events={}
  local r=Roller.new(f,{target_total=77,auto_start_on_name=false,show_every_roll=false,reroll_delay=.5},nil,nil,function(summary) events[#events+1]=summary end)
  assert(r:start())
  local function block()
    assert(r:onLine(legacyHeader)); assert(r:onLine("Good Good Good Good Good Good Good Good Good Good Good"))
    assert(r:onLine(legacyPrompt))
  end
  block(); local first=sessionSnapshot(r); eq(first.rolls,1); eq(first.stat_rolls,1); eq(r.state.rolls,1)
  local stale=f.timers[r.state.timer].fn; eq(#f.sent,0)
  block(); local redraw=sessionSnapshot(r)
  eq(r.state.rolls,2); eq(redraw.rolls,1); eq(redraw.stat_rolls,1); eq(redraw.average,66); eq(redraw.best_total,66)
  eq(#f.sent,0); assert(r.state.timer and f.timers[r.state.timer])
  for _,row in ipairs(redraw.stats) do eq(row.value,6); eq(row.roll,1) end
  stale(); eq(#f.sent,0)
  eq(fireSessionTimer(f,r),.5); eq(#f.sent,1); eq(f.sent[1],"n")
  block(); local after=sessionSnapshot(r)
  eq(r.state.rolls,3); eq(after.rolls,2); eq(after.stat_rolls,2); eq(after.average,66); eq(after.best_total,66)
  eq(#f.sent,1); eq(events[#events].rolls,2); eq(events[#events].stat_rolls,2)
  for _,row in ipairs(after.stats) do eq(row.value,6); eq(row.roll,1) end
  eq(r:onLine(legacyPrompt),false); eq(sessionSnapshot(r).rolls,2); eq(#f.sent,1)
  eq(first.rolls,1); eq(first.stat_rolls,1)
  for _,command in ipairs(f.sent) do assert(command~="y" and command~="done") end
end)

local function repeatedRank(label,count)
  local values={}; for index=1,count do values[index]=label end; return table.concat(values," ")
end
local function resultFixture(settings)
  local f=fake(); local results,cleared,atResult={},{},{}
  local r
  r=Roller.new(f,settings or {target_total=66,auto_start_on_name=false},nil,nil,nil,
    function(result)
      results[#results+1]=result
      atResult[#atResult+1]={active=r.state.active,held=r.state.result_held,phase=r.state.phase,
        protocol=r.state.held_protocol,timer=r.state.timer,arrangement=r.state.arrangement}
    end,
    function() cleared[#cleared+1]=true end)
  return r,f,results,cleared,atResult
end
local function noAcceptance(f)
  for _,command in ipairs(f.sent) do assert(command~="done" and command~="y","result callbacks must never accept a character") end
end
local function defensiveResult(actual,expected)
  if type(expected)~="table" then eq(actual,expected); return end
  eq(type(actual),"table"); assert(actual~=expected,"callback roll must be a defensive copy")
  for key,value in pairs(expected) do defensiveResult(actual[key],value) end
  for key in pairs(actual) do assert(expected[key]~=nil,"unexpected copied roll field: "..tostring(key)) end
end
local function checkResult(r,result,placement,protocol,rolls)
  local allowed={kind=true,reason=true,roll=true,rolls=true,protocol=true,placement=true}
  for key in pairs(result) do assert(allowed[key],"unexpected result field: "..tostring(key)) end
  eq(result.kind,"target_hit"); eq(type(result.reason),"string"); assert(#result.reason>0)
  eq(result.rolls,rolls or r.state.rolls); eq(result.protocol,protocol); eq(result.placement,placement)
  defensiveResult(result.roll,r.state.last)
  eq(r.state.active,false); eq(r.state.result_held,true); eq(r.state.held_protocol,protocol)
  eq(r.state.phase,"held"); eq(r.state.timer,nil); eq(r.state.arrangement,nil)
end
local function resultBoard(r,count,label)
  assert(r:onLine(firstHeader)); assert(r:onLine(repeatedRank(label or "Good",6)))
  assert(r:onLine(count==12 and secondHeader or updatedSecondHeader))
  assert(r:onLine(repeatedRank(label or "Good",count==12 and 6 or 5)))
end

-- The last audited Anthian Fighter pool. The completed boards below are
-- simulated replies: game adjustments need not preserve the raw labels.
local function fighterPool(mode,mins)
  local r,f,results=resultFixture({target_total=56,minimum_fit=9,arrange_mode=mode,
    use_min_stats=mins~=nil,min_stats=mins,show_every_roll=false})
  local rows={}
  r.insights.store={append=function(_,row) rows[#rows+1]=row; return true end}
  assert(r:command("build Anthian / Fighter"))
  for _,line in ipairs({firstHeader,"-- -- -- -- -- --",updatedSecondHeader,"-- -- -- -- --",
    "Pool: Great Great Good Good Fair Fair Aver Aver Aver Aver Aver",
    "Fit for a Fighter: Awful    primes: STR DEX",arrangeResetPrompt}) do r:onLine(line) end
  eq(r.state.last.total,56); eq(r.state.last.fit,nil); eq(r:sessionSummary().arranged_fit,nil)
  return r,f,results,rows
end
local function placedBoard(r,last)
  for _,line in ipairs({firstHeader,"Great Fair Aver Superb Good Good","",updatedSecondHeader,
    last or "Fair Good Good Fair Good"}) do r:onLine(line) end
end
local fighterFit="  \27[32mFit for a Fighter: Good\27[0m    primes: STR DEX "

test("final arranged Fit is informational in all placement modes and never an in-place observation",function()
  for _,mode in ipairs({"manual","game_auto","minimums"}) do
    local r,f,results,rows=fighterPool(mode,mode=="minimums" and {STR=7} or nil)
    if mode=="manual" then
      eq(#results,1); assert(r:onOutgoing("auto")); r:onLine("> auto")
    elseif mode=="minimums" then
      eq(f.sent[1],"str great"); r:onLine("STR placed: Great.")
      placedBoard(r,"Fair Good Good Fair --")
      r:onLine("Pool: Great Good Good Fair Fair Aver Aver Aver Aver Aver")
      r:onLine("Fit for a Fighter: Superb primes: STR DEX"); r:onLine(arrangeResetPrompt)
      eq(f.sent[2],"auto"); eq(r:sessionSummary().arranged_fit,nil)
    end
    if mode=="game_auto" then r:onLine("Pool: (empty)") end
    placedBoard(r)
    if mode~="game_auto" then r:onLine("Pool: (empty)") end
    r:onLine(fighterFit)
    eq(r:sessionSummary().arranged_fit,nil)
    assert(not table.concat(f.messages,"\n"):find("Final Fit",1,true))
    r:onLine(arrangeResetPrompt)
    local summary=sessionSnapshot(r)
    eq(summary.arranged_fit,6); eq(summary.arranged_roll,1); eq(summary.best_fit,nil)
    eq(summary.rolls,1); eq(summary.pool_rolls,1); eq(summary.stat_rolls,0)
    eq(summary.stats[1].value,nil); eq(r.state.last.fit,nil); eq(r.state.last.stats,nil)
    eq(#rows,1); eq(rows[1].kind,"pool"); eq(rows[1].fit,nil); eq(rows[1].values,"77665544444")
    eq(r:insightReport({kind="stats"}).count,0); eq(r:insightReport({kind="pool"}).fitCount,0)
    eq(r:insightReport({kind="pool"}).finalPlacement,"Final Fit: Good · arranged pool #1")
    eq(r:insightReport({kind="pool",history=true}).finalPlacement,nil)
    eq(r:insightReport({kind="stats"}).finalPlacement,nil)
    assert(f.messages[#f.messages]:find("Final Fit: Good",1,true))
    eq(#results,1); eq(results[1].roll.fit,nil)
    if mode~="manual" then assert(results[1].reason:find("Final Fit: Good",1,true)) end
    local before=#f.messages; r:onLine(arrangeResetPrompt); eq(#f.messages,before)
    for _,command in ipairs({"last","stats","status"}) do
      assert(r:command(command)); assert(f.messages[#f.messages]:find("Final Fit: Good",1,true))
    end
    eq(table.concat(f.sent,","),mode=="manual" and "" or mode=="game_auto" and "auto" or "str great,auto")
    eq(f.next,0); eq(r.state.result_held,true); noAcceptance(f)
  end
end)

test("missing, ambiguous and stale placement Fit stay unknown without changing automatic success",function()
  for _,variant in ipairs({"absent","malformed","duplicate","wrong class","before board","redraw","expired"}) do
    local r,f,results=fighterPool("game_auto")
    if variant=="before board" then r:onLine(fighterFit) end
    placedBoard(r); r:onLine("Pool: (empty)")
    if variant=="malformed" then r:onLine("Fit for a Fighter: Good")
    elseif variant=="wrong class" then r:onLine("Fit for a Psion: Great primes: INT WIS WIL")
    elseif variant=="duplicate" then r:onLine(fighterFit); r:onLine(fighterFit)
    elseif variant=="redraw" then r:onLine(fighterFit); placedBoard(r); r:onLine("Pool: (empty)")
    elseif variant=="expired" then r:onLine(fighterFit); for i=1,9 do r:onLine("unrelated") end end
    assert(r:onLine(arrangePrompt)); eq(#results,1); checkResult(r,results[1],"complete","arrange")
    eq(r:sessionSummary().arranged_fit,nil); eq(r.context.class,"Fighter")
    assert(f.messages[#f.messages]:find("Final Fit: unknown",1,true))
    eq(#f.sent,1); eq(f.sent[1],"auto"); eq(f.next,0)
  end
end)

test("held placement needs fresh rows, empty pool and matching prompt and clears on reuse",function()
  local r,f,results,rows=fighterPool("manual")
  for _,variant in ipairs({"partial","nonempty","missing pool","wrong prompt","no board","wrong layout","interrupted"}) do
    if variant=="wrong layout" then
      r:onLine(firstHeader); r:onLine(repeatedRank("Good",6)); r:onLine(currentSecondHeader); r:onLine(repeatedRank("Good",5))
    elseif variant~="no board" then placedBoard(r,variant=="partial" and "Fair Good Good Fair --" or nil) end
    if variant~="missing pool" then r:onLine(variant=="nonempty" and "Pool: Good" or "Pool: (empty)") end
    r:onLine(fighterFit)
    if variant=="wrong prompt" then r:onLine(creatorPrompt) end
    if variant=="interrupted" then r:onOutgoing("help") end
    r:onLine(arrangePrompt); eq(r:sessionSummary().arranged_roll,nil)
  end
  assert(not table.concat(f.messages,"\n"):find("Final Fit",1,true))
  placedBoard(r); r:onLine("Pool: (empty)"); r:onLine(fighterFit); r:onLine(arrangePrompt)
  eq(r:sessionSummary().arranged_fit,6)
  r:onOutgoing("reset"); eq(r:sessionSummary().arranged_roll,nil)
  placedBoard(r); r:onLine("Pool: (empty)"); r:onLine(arrangePrompt)
  assert(f.messages[#f.messages]:find("Final Fit: unknown",1,true))
  r:onLine("> clear"); eq(r:sessionSummary().arranged_roll,nil)
  placedBoard(r); r:onLine("Pool: (empty)"); r:onLine(fighterFit); r:onLine(arrangePrompt)
  assert(r:onOutgoing("reroll")); eq(r:sessionSummary().arranged_roll,nil)
  placedBoard(r); r:onLine("Fit for a Fighter: Superb primes: STR DEX"); r:onLine(creatorPrompt)
  eq(#rows,2); eq(rows[2].kind,"stats"); eq(rows[2].fit,9); eq(r:sessionSummary().stat_rolls,1)
  eq(#results,2); eq(#f.sent,0); eq(f.next,0)
end)

test("the last named minimum requires its own acknowledgement even with a complete Fit display",function()
  local mins={}; for _,name in ipairs(sessionNames) do mins[name]=1 end
  for _,confirmed in ipairs({false,true}) do
    local r,f,results,rows=fighterPool("minimums",mins)
    local labels={"Great","Great","Good","Good","Fair","Fair","Aver","Aver","Aver","Aver","Aver"}
    for index,name in ipairs(sessionNames) do
      local label=table.remove(labels,1)
      eq(f.sent[index],name:lower().." "..label:lower())
      if index<11 or confirmed then r:onLine(name.." placed: "..label..".") end
      if index==11 then placedBoard(r) end
      r:onLine(poolLine(labels)); r:onLine(fighterFit); r:onLine(arrangePrompt)
    end
    eq(#f.sent,11); eq(#results,confirmed and 1 or 0); eq(#rows,1); eq(rows[1].fit,nil)
    eq(r:sessionSummary().arranged_fit,confirmed and 6 or nil); eq(r.state.result_held,true)
    if not confirmed then assert(not table.concat(f.messages,"\n"):find("Final Fit",1,true)) end
  end
end)

test("held placement evidence cannot cross a creator, build or session boundary",function()
  for _,change in ipairs({"Assign","method","build","disconnect","stop","done","step"}) do
    local r,f,results=fighterPool("manual")
    placedBoard(r); r:onLine("Pool: (empty)"); r:onLine(fighterFit)
    if change=="Assign" then r:onLine("Potential [########........] Fit for a Fighter: Good primes: STR DEX")
    elseif change=="method" then r:onLine("Method (1-3) [1] ? 2")
    elseif change=="build" then r:command("build Psycian / Psion")
    elseif change=="disconnect" then r:onDisconnect()
    elseif change=="stop" then r:command("stop")
    elseif change=="done" then r:onOutgoing("done")
    else r:onLine("Step 8 of 10 - Appearance") end
    r:onLine(arrangeResetPrompt)
    eq(r:sessionSummary().arranged_roll,nil); eq(#results,1); eq(#f.sent,0); eq(f.next,0)
    assert(not table.concat(f.messages,"\n"):find("Final Fit",1,true))
  end
end)

local function resultCapture(r,route,label)
  label=label or "Good"
  if route=="legacy" then
    assert(r:onLine(legacyHeader)); assert(r:onLine(repeatedRank(label,11)))
  elseif route=="old" then newRoll(r,repeatedRank(label,6),repeatedRank(label,6))
  elseif route=="current" then currentRoll(r,repeatedRank(label,6),repeatedRank(label,5))
  else updatedRoll(r,repeatedRank(label,6),repeatedRank(label,5)) end
end

test("all full stat formats emit one success only at holding with existing callbacks intact",function()
  for _,route in ipairs({"updated","current","old","legacy"}) do
    for _,autoStart in ipairs({false,true}) do
      local r,f,results,cleared,atResult=resultFixture({target_total=66,auto_start_on_name=autoStart})
      eq(#cleared,1)
      if not autoStart then assert(r:start()) elseif route=="legacy" then assert(r:onLine("Name : Test Tester Race : Human")) end
      resultCapture(r,route); eq(#results,0)
      local prompt=route=="legacy" and legacyPrompt or creatorPrompt
      assert(r:onLine(prompt)); eq(#results,1)
      local protocol=route=="legacy" and "legacy" or "creator"
      checkResult(r,results[1],"manual",protocol,1); eq(results[1].reason,"target 66")
      eq(results[1].roll.total,route=="old" and 72 or 66)
      eq(atResult[1].active,false); eq(atResult[1].held,true); eq(atResult[1].phase,"held")
      eq(atResult[1].protocol,protocol); eq(atResult[1].timer,nil); eq(atResult[1].arrangement,nil)
      local before=#cleared
      for index=1,5 do eq(r:onLine(prompt),false); r:onLine("Fit for a Fighter: Great"); r:onLine(firstHeader) end
      eq(#results,1); eq(#cleared,before); eq(#f.sent,0); noAcceptance(f)
    end
  end
end)

test("manual arranged success immediately holds both eleven and twelve value pools",function()
  for _,count in ipairs({11,12}) do
    for _,autoStart in ipairs({false,true}) do
      local r,f,results,cleared=resultFixture({target_total=66,auto_start_on_name=autoStart,arrange_mode="manual"})
      if not autoStart then assert(r:start()) end
      local offered="Pool: "..repeatedRank("Good",count)
      assert(r:onLine(offered)); eq(#results,0)
      assert(r:onLine(count==11 and arrangeResetPrompt or arrangePrompt)); eq(#results,1)
      checkResult(r,results[1],"manual","arrange",1); eq(results[1].roll.total,count*6)
      local before=#cleared
      for _,line in ipairs({"> clear","> reset",offered,arrangePrompt,arrangeResetPrompt}) do r:onLine(line) end
      eq(#results,1); eq(#cleared,before); eq(r.state.rolls,1); eq(#f.sent,0); noAcceptance(f)
    end
  end
end)

test("game auto emits success only after a complete board empty pool and confirming prompt",function()
  for _,count in ipairs({11,12}) do
    for _,poolFirst in ipairs({false,true}) do
      local r,f,results,cleared=resultFixture({target_total=66,auto_start_on_name=true,arrange_mode="game_auto"})
      assert(r:onLine("Pool: "..repeatedRank("Good",count))); assert(r:onLine(arrangePrompt))
      eq(#results,0); eq(r.state.phase,"assigning"); eq(f.sent[1],"auto")
      assert(f.messages[#f.messages]:find("TARGET HIT",1,true))
      assert(r:onLine("> auto")); eq(#results,0)
      if poolFirst then assert(r:onLine("Pool: (empty)")) end
      resultBoard(r,count); eq(#results,0)
      if not poolFirst then assert(r:onLine("Pool: (empty)")) end
      eq(#results,0); assert(r:onLine(arrangeResetPrompt)); eq(#results,1)
      checkResult(r,results[1],"complete","arrange",1)
      local before=#cleared
      r:onLine(arrangePrompt); r:onLine("Pool: (empty)"); r:onLine("Pool: "..repeatedRank("Good",count))
      eq(#results,1); eq(#cleared,before); eq(#f.sent,1); noAcceptance(f)
    end
  end
end)

test("minimums plus auto announce success only after the final game confirmation",function()
  local r,f,results=resultFixture({target_total=66,auto_start_on_name=true,arrange_mode="minimums",use_min_stats=true,min_stats={INT=6,WIL=6}})
  assert(r:onLine("Pool: "..repeatedRank("Good",11))); assert(r:onLine(arrangePrompt))
  eq(f.sent[1],"int good"); eq(#results,0)
  assert(r:onLine("INT placed: Good.")); assert(r:onLine("Pool: "..repeatedRank("Good",10)))
  assert(r:onLine(arrangePrompt)); eq(f.sent[2],"wil good"); eq(#results,0)
  assert(r:onLine("WIL placed: Good.")); assert(r:onLine("Pool: "..repeatedRank("Good",9)))
  assert(r:onLine(arrangePrompt)); eq(f.sent[3],"auto"); eq(#results,0)
  resultBoard(r,11); assert(r:onLine("Pool: (empty)")); eq(#results,0)
  assert(r:onLine(arrangePrompt)); eq(#results,1); checkResult(r,results[1],"complete","arrange")
  r:onLine(arrangePrompt); eq(#results,1); eq(#f.sent,3); noAcceptance(f)
end)

test("minimum placement of every stat succeeds once with no auto or acceptance command",function()
  local mins={}; for _,name in ipairs(sessionNames) do mins[name]=6 end
  local r,f,results=resultFixture({target_total=66,auto_start_on_name=true,arrange_mode="minimums",use_min_stats=true,min_stats=mins})
  assert(r:onLine("Pool: "..repeatedRank("Good",11))); assert(r:onLine(arrangePrompt))
  for index,name in ipairs(sessionNames) do
    eq(f.sent[index],name:lower().." good"); eq(#results,0)
    assert(r:onLine(name.." placed: Good."))
    assert(r:onLine(index==11 and "Pool: (empty)" or "Pool: "..repeatedRank("Good",11-index)))
    eq(#results,0); assert(r:onLine(arrangePrompt))
  end
  eq(#results,1); checkResult(r,results[1],"complete","arrange")
  eq(#f.sent,11); noAcceptance(f)
end)

test("hard stop full legacy and manual pool successes bypass normal filters",function()
  for _,route in ipairs({"updated","legacy","pool"}) do
    local r,f,results=resultFixture({target_total=77,hard_stop=55,auto_start_on_name=false,
      arrange_mode="manual",use_min_stats=true,min_stats={STR=7},minimum_greats=11})
    assert(r:start())
    if route=="pool" then assert(r:onLine("Pool: "..repeatedRank("Fair",11))) else resultCapture(r,route,"Fair") end
    assert(r:onLine(route=="legacy" and legacyPrompt or route=="pool" and arrangePrompt or creatorPrompt))
    eq(#results,1); eq(results[1].reason,"hard stop 55"); eq(results[1].roll.total,55)
    checkResult(r,results[1],"manual",route=="legacy" and "legacy" or route=="pool" and "arrange" or "creator")
    eq(#f.sent,0); noAcceptance(f)
  end
end)

test("hard stop automatic pool success still requires complete placement",function()
  local r,f,results=resultFixture({target_total=77,hard_stop=66,auto_start_on_name=true,arrange_mode="game_auto",minimum_greats=11})
  assert(r:onLine("Pool: "..repeatedRank("Good",11))); assert(r:onLine(arrangePrompt)); eq(#results,0)
  resultBoard(r,11); assert(r:onLine("Pool: (empty)")); eq(#results,0)
  assert(r:onLine(arrangePrompt)); eq(#results,1); checkResult(r,results[1],"complete","arrange"); noAcceptance(f)
end)

test("incomplete automatic placement never emits success despite the TARGET HIT echo",function()
  for _,confirmation in ipairs({"neither","empty_only","board_only","partial_board","nonempty_pool"}) do
    local r,f,results=resultFixture({target_total=66,auto_start_on_name=true,arrange_mode="game_auto"})
    assert(r:onLine("Pool: "..repeatedRank("Good",11))); assert(r:onLine(arrangePrompt))
    assert(f.messages[#f.messages]:find("TARGET HIT",1,true)); eq(#results,0)
    if confirmation=="empty_only" then assert(r:onLine("Pool: (empty)"))
    elseif confirmation=="board_only" then resultBoard(r,11)
    elseif confirmation=="partial_board" then
      r:onLine(firstHeader); r:onLine(repeatedRank("Good",6)); r:onLine(updatedSecondHeader); r:onLine("Good Good -- Good Good"); r:onLine("Pool: (empty)")
    elseif confirmation=="nonempty_pool" then resultBoard(r,11); r:onLine("Pool: Good") end
    assert(r:onLine(arrangePrompt)); eq(#results,0); eq(r.state.result_held,true); eq(r.state.active,false)
    r:onLine(arrangePrompt); eq(#results,0); eq(#f.sent,1); noAcceptance(f)
  end
end)

test("missing mismatched or incomplete minimum confirmation never emits success",function()
  for _,confirmation in ipairs({"neither","placement_only","pool_only","wrong_stat","wrong_rank","wrong_pool"}) do
    local r,f,results=resultFixture({target_total=66,auto_start_on_name=true,arrange_mode="minimums",use_min_stats=true,min_stats={INT=6,WIL=6}})
    assert(r:onLine("Pool: Great "..repeatedRank("Good",10))); assert(r:onLine(arrangePrompt)); eq(f.sent[1],"int great")
    if confirmation=="placement_only" or confirmation=="wrong_pool" then r:onLine("INT placed: Great.")
    elseif confirmation=="wrong_stat" then r:onLine("WIL placed: Great.")
    elseif confirmation=="wrong_rank" then r:onLine("INT placed: Good.") end
    if confirmation=="pool_only" or confirmation=="wrong_stat" or confirmation=="wrong_rank" then r:onLine("Pool: "..repeatedRank("Good",10))
    elseif confirmation=="wrong_pool" then r:onLine("Pool: Great "..repeatedRank("Good",9)) end
    assert(r:onLine(arrangePrompt)); eq(#results,0); eq(r.state.result_held,true); eq(#f.sent,1); noAcceptance(f)
  end
end)

test("hard stop with an impossible minimum plan holds safely without a success event",function()
  local r,f,results=resultFixture({target_total=77,hard_stop=66,auto_start_on_name=true,
    arrange_mode="minimums",use_min_stats=true,min_stats={INT=7,WIL=7}})
  assert(r:onLine("Pool: Great "..repeatedRank("Good",10))); assert(r:onLine(arrangePrompt))
  eq(#results,0); eq(r.state.result_held,true); eq(r.state.active,false); eq(#f.sent,0)
  assert(f.messages[#f.messages-1]:find("cannot be placed",1,true)); noAcceptance(f)
end)

test("a stale minimum placement plan never emits a successful result",function()
  local r,f,results=resultFixture({target_total=66,auto_start_on_name=true,arrange_mode="minimums",use_min_stats=true,min_stats={INT=6}})
  function r:assignmentPlan() return {{stat="INT",value=7,label="Great"}},{} end
  assert(r:onLine("Pool: "..repeatedRank("Good",11))); assert(r:onLine(arrangePrompt))
  eq(#results,0); eq(r.state.result_held,true); eq(#f.sent,0)
  assert(f.messages[#f.messages-1]:find("no longer matches",1,true)); noAcceptance(f)
end)

test("a max roll cap takes priority over full legacy and pool success",function()
  for _,route in ipairs({"updated","legacy","pool"}) do
    local r,f,results=resultFixture({target_total=66,hard_stop=66,max_rolls=1,auto_start_on_name=false,arrange_mode="game_auto"})
    assert(r:start())
    if route=="pool" then assert(r:onLine("Pool: "..repeatedRank("Good",11))) else resultCapture(r,route) end
    assert(r:onLine(route=="legacy" and legacyPrompt or route=="pool" and arrangePrompt or creatorPrompt))
    eq(#results,0); eq(r.state.active,false); eq(r.state.result_held,false); eq(#f.sent,0); noAcceptance(f)
  end
end)

test("malformed passive captures quoted prompts and console text are never success events",function()
  for _,lines in ipairs({
    {firstHeader,"Good Good Good",updatedSecondHeader,repeatedRank("Good",5),creatorPrompt},
    {firstHeader,"Good Good Good Good Good Mystery",updatedSecondHeader,repeatedRank("Good",5),creatorPrompt},
    {"Pool: Good Mystery Good",arrangePrompt},
    {"Pool: Good Good Good",arrangePrompt},
    {"Pool: (empty)",arrangePrompt},
    {"TARGET HIT — prompt left waiting for manual done.",creatorPrompt},
    {"Fit for a Fighter: Great",creatorPrompt},
  }) do
    local r,f,results=resultFixture({target_total=1,auto_start_on_name=true})
    for _,line in ipairs(lines) do r:onLine(line) end
    eq(#results,0); eq(#f.sent,0); noAcceptance(f)
  end
  local r,f,results=resultFixture({target_total=66,auto_start_on_name=true})
  resultCapture(r,"updated"); eq(r:onLine([[A guide says, "reroll done ? help"]]),false)
  r:onLine("raise <stat> lower <stat> reset done ? help"); eq(#results,0); eq(r.state.active,false)
  for index=1,9 do r:onLine("unrelated line "..index) end
  eq(r:onLine(creatorPrompt),false); eq(#results,0); eq(#f.sent,0)
end)

test("manual stop disconnect and shutdown before the decision prompt cannot announce success",function()
  for _,action in ipairs({"stop","disconnect","shutdown"}) do
    local r,f,results,cleared=resultFixture()
    assert(r:start()); resultCapture(r,"updated"); eq(#results,0)
    local before=#cleared
    if action=="stop" then assert(r:command("stop")) elseif action=="disconnect" then assert(r:onDisconnect()) else assert(r:shutdown()) end
    eq(#cleared,before+1); r:onLine(creatorPrompt); eq(#results,0); eq(r.state.active,false); eq(#f.sent,0); noAcceptance(f)
  end
end)

test("placement takeover send failure and timer failure are not successful results",function()
  for _,failure in ipairs({"outgoing","incoming","send_throw","send_false","send_nil"}) do
    local r,f,results=resultFixture({target_total=66,auto_start_on_name=true,arrange_mode="game_auto"})
    if failure=="send_throw" then function f:sendCommand() error("synthetic send failure") end
    elseif failure=="send_false" then function f:sendCommand() return false,"synthetic send failure" end
    elseif failure=="send_nil" then function f:sendCommand() return nil,"synthetic send failure" end end
    assert(r:onLine("Pool: "..repeatedRank("Good",11))); assert(r:onLine(arrangePrompt))
    if failure=="outgoing" then assert(r:onOutgoing("int good"))
    elseif failure=="incoming" then assert(r:onLine("> clear")) end
    eq(#results,0); eq(r.state.active,false); eq(r.state.result_held,true); noAcceptance(f)
  end
  local r,f,results=resultFixture({target_total=77,auto_start_on_name=false})
  function f:schedule() error("synthetic timer failure") end
  assert(r:start()); resultCapture(r,"updated"); eq(r:onLine(creatorPrompt),nil)
  eq(#results,0); eq(r.state.active,false); noAcceptance(f)
end)

test("generic held stops never imply successful qualification",function()
  local r,f,results=resultFixture()
  assert(r:start()); resultCapture(r,"updated")
  assert(r:stop("Player took control",true)); eq(#results,0); eq(r.state.result_held,true)
  eq(r:onLine(creatorPrompt),false); eq(#results,0); noAcceptance(f)
end)

test("success payload mutations cannot rewrite held named stats pool order or history",function()
  for _,pool in ipairs({false,true}) do
    local f=fake(); local result
    local r=Roller.new(f,{target_total=66,auto_start_on_name=false,arrange_mode="manual"},nil,nil,nil,function(value)
      result=value; value.roll.total=0; value.roll.roll=999; value.roll.order[1]="INJECTED"
      if value.roll.pool then value.roll.pool[1]=1 else value.roll.stats.STR=1 end
      value.kind="changed"; value.rolls=999; value.protocol="changed"
    end)
    assert(r:start())
    if pool then assert(r:onLine("Pool: "..repeatedRank("Good",11))) else resultCapture(r,"updated") end
    assert(r:onLine(pool and arrangePrompt or creatorPrompt)); assert(result)
    eq(r.state.last.total,66); eq(r.state.last.roll,1); eq(r.state.last.order[1],"STR")
    eq(r.state.best.total,66); eq(r.state.worst.total,66); eq(r.state.observed_best.total,66)
    eq(r.state.last.protocol,pool and "arrange" or "creator"); eq(r.state.result_held,true)
    if pool then eq(r.state.last.pool[1],6) else eq(r.state.last.stats.STR,6) end
    eq(#f.sent,0); noAcceptance(f)
  end
end)

test("throwing result callbacks cannot break any successful holding route or repeat success",function()
  for _,route in ipairs({"updated","legacy","manual","auto","minimums"}) do
    local f=fake(); local calls=0
    local r=Roller.new(f,{target_total=66,auto_start_on_name=false,
      arrange_mode=route=="auto" and "game_auto" or route=="minimums" and "minimums" or "manual"},nil,nil,nil,function()
      calls=calls+1; error("synthetic audio failure")
    end)
    assert(r:start())
    local arranged=route=="manual" or route=="auto" or route=="minimums"
    if arranged then assert(r:onLine("Pool: "..repeatedRank("Good",11))) else resultCapture(r,route) end
    local prompt=route=="legacy" and legacyPrompt or arranged and arrangePrompt or creatorPrompt
    assert(r:onLine(prompt))
    if route=="auto" or route=="minimums" then eq(calls,0); resultBoard(r,11); assert(r:onLine("Pool: (empty)")); assert(r:onLine(prompt)) end
    eq(calls,1); eq(r.state.active,false); eq(r.state.result_held,true); eq(r.state.last.total,66)
    eq(r:onLine(prompt),false); eq(calls,1); noAcceptance(f)
    assert(r:onOutgoing(route=="legacy" and "n" or "reroll")); eq(r.state.active,true)
    eq(r.state.result_held,false); eq(calls,1); noAcceptance(f)
  end
end)

test("reset start stop disconnect shutdown and Step seven clear a held result once",function()
  for _,action in ipairs({"reset","start","stop","disconnect","shutdown","step7"}) do
    local r,f,results,cleared=resultFixture()
    assert(r:start()); resultCapture(r,"updated"); assert(r:onLine(creatorPrompt)); eq(#results,1)
    local before=#cleared
    if action=="reset" then assert(r:command("reset")) elseif action=="start" then assert(r:start())
    elseif action=="stop" then assert(r:command("stop")) elseif action=="disconnect" then assert(r:onDisconnect())
    elseif action=="shutdown" then assert(r:shutdown()) else eq(r:onLine("Step 7 of 10 - Characteristics"),false) end
    eq(#cleared,before+1); eq(#results,1); eq(r.state.active,action=="start"); noAcceptance(f)
  end
end)

test("manual modern and legacy rerolls clear once despite outgoing and echoed duplicates",function()
  for _,route in ipairs({"updated","legacy","pool"}) do
    for _,outgoing in ipairs({false,true}) do
      local r,f,results,cleared=resultFixture({target_total=66,auto_start_on_name=false,arrange_mode="manual"})
      assert(r:start())
      local function capture()
        if route=="pool" then assert(r:onLine("Pool: "..repeatedRank("Good",11))) else resultCapture(r,route) end
        assert(r:onLine(route=="legacy" and legacyPrompt or route=="pool" and arrangePrompt or creatorPrompt))
      end
      capture(); eq(#results,1)
      local command=route=="legacy" and "n" or "reroll"; local before=#cleared
      if outgoing then assert(r:onOutgoing(command)) else assert(r:onLine("> "..command)) end
      eq(#cleared,before+1); eq(r.state.active,true); eq(r.state.result_held,false)
      assert(r:onLine("> "..command)); assert(r:onLine(command)); eq(#cleared,before+1)
      capture(); eq(#results,2); eq(results[1].rolls,1); eq(results[2].rolls,2)
      checkResult(r,results[2],"manual",route=="legacy" and "legacy" or route=="pool" and "arrange" or "creator",2)
      eq(#f.sent,0); noAcceptance(f)
    end
  end
end)

test("creation continued clears once for manual done y and navigation commands",function()
  for _,command in ipairs({"done","y","<","back","q","quit"}) do
    for _,outgoing in ipairs({false,true}) do
      local r,f,results,cleared=resultFixture()
      assert(r:start()); resultCapture(r,"updated"); assert(r:onLine(creatorPrompt))
      local before=#cleared
      if outgoing then assert(r:onOutgoing(command)) else assert(r:onLine("> "..command)) end
      eq(#cleared,before+1); eq(r.state.result_held,false); eq(r.state.active,false)
      eq(r:onLine("> "..command),false); r:onLine(creatorPrompt); eq(#cleared,before+1)
      eq(#results,1); eq(#f.sent,0); noAcceptance(f)
    end
  end
end)

test("Steps eight and nine clear held active legacy and passive creator results",function()
  for _,step in ipairs({8,9}) do
    for _,phase in ipairs({"held","active","legacy","passive","assigning"}) do
      local r,f,results,cleared=resultFixture({target_total=66,auto_start_on_name=phase=="passive",arrange_mode="game_auto"})
      if phase~="passive" then assert(r:start()) end
      if phase=="assigning" then assert(r:onLine("Pool: "..repeatedRank("Good",11))); assert(r:onLine(arrangePrompt))
      else resultCapture(r,phase=="legacy" and "legacy" or "updated") end
      if phase=="held" then assert(r:onLine(creatorPrompt)) end
      local before=#cleared; assert(r:onLine("Step "..step.." of 10 - Profession"))
      eq(#cleared,before+1); eq(r.state.active,false); eq(r.state.result_held,false); eq(r.state.arrangement,nil)
      eq(r.state.pending_stats,nil); eq(r.state.protocol,nil)
      r:onLine("Step "..step.." of 10 - Profession"); r:onLine(creatorPrompt); r:onLine(arrangePrompt)
      eq(#cleared,before+1); eq(#results,phase=="held" and 1 or 0); noAcceptance(f)
    end
  end
end)

test("throwing clear callbacks cannot prevent capture cancellation reroll or cleanup",function()
  local f=fake(); local clears,results=0,0
  local r=Roller.new(f,{target_total=77,auto_start_on_name=false,reroll_delay=1},nil,nil,nil,
    function() results=results+1 end,function() clears=clears+1; error("synthetic clear failure") end)
  eq(clears,1); assert(r:start()); eq(clears,2)
  resultCapture(r,"updated"); assert(r:onLine(creatorPrompt)); local stale=f.timers[r.state.timer].fn
  assert(r:command("stop")); stale(); eq(#f.sent,0); eq(r.state.active,false); eq(r.state.partial,nil)
  assert(r:start()); resultCapture(r,"updated","Great"); assert(r:onLine(creatorPrompt)); eq(results,1)
  assert(r:onOutgoing("reroll")); resultCapture(r,"updated","Great"); assert(r:onLine(creatorPrompt)); eq(results,2)
  assert(r:onDisconnect()); eq(r.state.result_held,false); assert(r:reset()); assert(r:shutdown()); noAcceptance(f)
end)

test("nonfunction result callbacks are ignored without changing old callback positions",function()
  local saves,alerts,sessions=0,0,0; local f=fake()
  local r=Roller.new(f,{target_total=66,auto_start_on_name=false},function() saves=saves+1; return true end,
    function() alerts=alerts+1 end,function() sessions=sessions+1 end,true,{})
  assert(r:start()); resultCapture(r,"updated"); assert(r:onLine(creatorPrompt))
  eq(r.state.result_held,true); assert(r:configure({show_every_roll=false})); eq(saves,1); assert(sessions>0); eq(alerts,0)
  assert(r:onLine("Something stirs behind your eyes. You have a latent psionic gift.")); eq(alerts,1)
  assert(r:onDisconnect()); noAcceptance(f)
end)

test("rare latent psion alert clears prior target success without announcing a second success",function()
  local r,f,results,cleared=resultFixture()
  assert(r:start()); resultCapture(r,"updated"); assert(r:onLine(creatorPrompt)); eq(#results,1)
  local before=#cleared
  assert(r:onLine("Something stirs behind your eyes. You have a latent psionic gift."))
  eq(#cleared,before+1); eq(#results,1); eq(r.state.latent_psion,true); eq(r.state.result_held,false)
  r:onLine("Something stirs behind your eyes. You have a latent psionic gift."); eq(#cleared,before+1); noAcceptance(f)
end)

test("constructor normalizes absent old alert settings to ON 75 and repeat OFF without schema migration",function()
  for _,settings in ipairs({{},{schema=4,target_total=53,min_stats={STR=5}},{schema=3,target_total=65,hard_stop=70}}) do
    local r=Roller.new(fake(),settings)
    eq(r.cfg.alerts.enabled,true); eq(r.cfg.alerts.volume,75); eq(r.cfg.alerts.repeat_enabled,false)
    eq(r.cfg.alerts.sound,"three_tone"); eq(r.cfg.schema,settings.schema)
    eq(r.cfg.target_total,settings.target_total); eq(r.cfg.hard_stop,settings.hard_stop); eq(settings.alerts,nil)
    assert(r.cfg.alerts~=Roller.new(fake(),settings).cfg.alerts)
  end
end)

test("constructor validates saved alerts preserves OFF and owns its normalized settings",function()
  local settings={schema=4,target_total=53,min_stats={STR=5},alerts={enabled=false,sound="custom",volume=100,
    repeat_enabled=true,custom_file=string.rep("a",64)..".wav",custom_name="roll_alert.wav"}}
  local r=Roller.new(fake(),settings); eq(r.cfg.schema,4)
  defensiveResult(r.cfg.alerts,settings.alerts)
  settings.alerts.enabled=true; settings.alerts.volume=1; settings.alerts.custom_file="changed.wav"
  eq(r.cfg.alerts.enabled,false); eq(r.cfg.alerts.volume,100)
  eq(r.cfg.alerts.custom_file,string.rep("a",64)..".wav"); eq(r.cfg.alerts.repeat_enabled,true)
  local partial=Roller.new(fake(),{alerts={enabled=false}})
  eq(partial.cfg.alerts.enabled,false); eq(partial.cfg.alerts.volume,75); eq(partial.cfg.alerts.repeat_enabled,false)
end)

local invalidResultAlerts={
  false,"on",1,{enabled="yes"},{repeat_enabled=1},{sound="unknown"},
  {sound="https://invalid.example/tone.wav"},{volume=0},{volume=101},{volume=75.5},{volume="75"},
  {volume=math.huge},{volume=-math.huge},{volume=0/0},
  {custom_file="../outside.wav"},{custom_file="/tmp/other.wav"},{custom_file="$(command).wav"},
  {custom_name="../outside.wav"},{custom_name="/tmp/other.wav"},{custom_name=""},
}
test("constructor falls back to safe defaults for invalid saved alert settings",function()
  for _,alerts in ipairs(invalidResultAlerts) do
    local r=Roller.new(fake(),{schema=4,target_total=66,alerts=alerts})
    eq(r.cfg.alerts.enabled,true); eq(r.cfg.alerts.sound,"three_tone"); eq(r.cfg.alerts.volume,75)
    eq(r.cfg.alerts.repeat_enabled,false); eq(r.cfg.alerts.custom_file,nil); eq(r.cfg.alerts.custom_name,nil)
    eq(r.cfg.target_total,66); eq(r.cfg.schema,4)
  end
end)

test("configure validates alert settings before onConfig and saves a defensive schema four candidate",function()
  local f=fake(); local saved,saves,sessions=nil,0,0
  local r=Roller.new(f,{schema=4,target_total=53,min_stats={STR=5}},function(value)
    saves=saves+1; saved=value; return true
  end,nil,function() sessions=sessions+1 end)
  local alerts={enabled=false,sound="horn",volume=40,repeat_enabled=true}
  assert(r:configure({target_total=65,alerts=alerts},true)); eq(saves,1)
  eq(saved.schema,4); eq(saved.target_total,65); eq(saved.alerts.enabled,false)
  eq(saved.alerts.sound,"horn"); eq(saved.alerts.volume,40); eq(saved.alerts.repeat_enabled,true)
  defensiveResult(r.cfg.alerts,alerts); defensiveResult(saved.alerts,r.cfg.alerts)
  alerts.volume=1; saved.alerts.volume=2; eq(r.cfg.alerts.volume,40)
  local before=sessions; local config=r.cfg
  for _,invalid in ipairs(invalidResultAlerts) do
    local ok,err=r:configure({target_total=70,alerts=invalid},true)
    eq(ok,nil); eq(type(err),"string"); assert(#err>0)
    eq(saves,1); eq(r.cfg,config); eq(r.cfg.target_total,65); eq(r.cfg.alerts.volume,40); eq(sessions,before)
  end
  eq(#f.sent,0); noAcceptance(f)
end)

test("unrelated rr set and configure preserve the complete saved alert selection",function()
  local alerts={enabled=false,sound="custom",volume=95,repeat_enabled=true,
    custom_file=string.rep("b",64)..".wav",custom_name="held_roll.wav"}
  local saved,saves=nil,0
  local r=Roller.new(fake(),{schema=4,target_total=53,alerts=alerts,min_stats={}},function(value) saved=value; saves=saves+1; return true end)
  for _,action in ipairs({"set total 65","set delay .25","set INT 6","set arrange minimums","set greats 2"}) do
    assert(r:command(action)); defensiveResult(r.cfg.alerts,alerts); defensiveResult(saved.alerts,r.cfg.alerts)
    eq(r.cfg.schema,4); eq(saved.schema,4)
  end
  assert(r:configure({show_every_roll=false,logging_enabled=false})); defensiveResult(r.cfg.alerts,alerts)
  eq(saves,6); eq(r.cfg.target_total,65); eq(r.cfg.min_stats.INT,6)
end)

test("a failed persistence callback leaves alert settings and other config unchanged",function()
  local saves=0; local r=Roller.new(fake(),{schema=4,target_total=53,alerts={enabled=false,sound="horn",volume=40}},function(value)
    saves=saves+1; eq(value.alerts.enabled,true); eq(value.alerts.volume,90); return nil,"synthetic save failure"
  end)
  local config=r.cfg; local alerts=r.cfg.alerts
  local ok,err=r:configure({target_total=65,alerts={enabled=true,sound="alarm",volume=90}})
  eq(ok,nil); eq(err,"synthetic save failure"); eq(saves,1); eq(r.cfg,config); eq(r.cfg.alerts,alerts)
  eq(r.cfg.alerts.enabled,false); eq(r.cfg.alerts.sound,"horn"); eq(r.cfg.alerts.volume,40); eq(r.cfg.target_total,53)
end)

test("alert configuration during a held result cannot emit or clear a result event",function()
  local f=fake(); local results,clears=0,0
  local r=Roller.new(f,{schema=4,target_total=66,auto_start_on_name=false},function() return true end,nil,nil,
    function() results=results+1 end,function() clears=clears+1 end)
  assert(r:start()); resultCapture(r,"updated"); assert(r:onLine(creatorPrompt))
  eq(results,1); local before=clears
  assert(r:configure({alerts={enabled=false,volume=10,repeat_enabled=true,sound="alarm"}}))
  eq(results,1); eq(clears,before); eq(r.state.result_held,true); eq(r.state.last.total,66)
  eq(r:onLine(creatorPrompt),false); eq(results,1); eq(clears,before); eq(#f.sent,0); noAcceptance(f)
end)

test("held arranged placement dismisses completion once while preserving hold suppression and roll",function()
  for _,command in ipairs({"auto","str great","INT Good","pre fair","luk poor","voi great","app aver","mp superb"}) do
    for _,outgoing in ipairs({false,true}) do
      local r,f,results,cleared=resultFixture({target_total=66,auto_start_on_name=true,arrange_mode="manual"})
      local offered="Pool: "..repeatedRank("Good",11)
      assert(r:onLine(offered)); assert(r:onLine(arrangePrompt)); eq(#results,1)
      local before=#cleared; local roll=r.state.last; r.state.auto_suppressed=true
      if outgoing then assert(r:onOutgoing(command)) else assert(r:onLine("> "..command)) end
      eq(#cleared,before+1); eq(r.state.result_held,true); eq(r.state.held_protocol,"arrange")
      eq(r.state.active,false); eq(r.state.auto_suppressed,true); eq(r.state.phase,"held"); eq(r.state.last,roll)
      eq(r:onLine("> "..command),false); eq(r:onOutgoing(command),false)
      r:onLine(firstHeader); r:onLine(repeatedRank("Good",6)); r:onLine(updatedSecondHeader); r:onLine(repeatedRank("Good",5))
      r:onLine(offered); r:onLine(arrangePrompt); eq(#cleared,before+1); eq(#results,1)
      eq(r.state.rolls,1); eq(#f.sent,0); noAcceptance(f)
    end
  end
end)

test("held creator clear reset and malformed placement commands preserve the completion alert",function()
  local r,f,results,cleared=resultFixture({target_total=66,auto_start_on_name=true,arrange_mode="manual"})
  assert(r:onLine("Pool: "..repeatedRank("Good",11))); assert(r:onLine(arrangePrompt))
  local before=#cleared
  for _,command in ipairs({"clear","reset","int mystery","unknown great","auto now","rr status","dghud options"}) do
    eq(r:onOutgoing(command),false); eq(r:onLine("> "..command),false)
  end
  r:onLine("INT placed: Good."); r:onLine("Pool: "..repeatedRank("Good",10)); r:onLine(arrangePrompt)
  eq(#cleared,before); eq(#results,1); eq(r.state.result_held,true); eq(r.state.rolls,1); eq(#f.sent,0)
  local full,fullFake,fullResults,fullCleared=resultFixture()
  assert(full:start()); resultCapture(full,"updated"); assert(full:onLine(creatorPrompt)); before=#fullCleared
  eq(full:onOutgoing("auto"),false); eq(full:onLine("> str great"),false)
  eq(#fullCleared,before); eq(#fullResults,1); eq(full.state.result_held,true); noAcceptance(fullFake)
end)

local function controllerResultFixture(settings)
  local Alerts=require("autoroller_alerts")
  local f=fake(); f.shown={}; f.played={}; f.stops={}; f.hidden=0
  function f:chatSoundTime() return 100 end
  local audio={play=function(_,config) f.played[#f.played+1]=config; return true,nil,1 end,
    stop=function(_,preview) f.stops[#f.stops+1]=preview; return true end}
  local view={showRollerResultAlert=function(_,event) f.shown[#f.shown+1]=event end,
    hideRollerResultAlert=function() f.hidden=f.hidden+1 end}
  local r; local alerts=Alerts.new(f,audio,view,function() return r.cfg.alerts end)
  r=Roller.new(f,settings,nil,nil,nil,function(event) alerts:result(event) end,function() alerts:clear() end)
  return r,f,alerts
end

test("real alert controller keeps OFF visual notice through held redraws until placement or reroll",function()
  local r,f,alerts=controllerResultFixture({target_total=66,auto_start_on_name=true,arrange_mode="manual",alerts={enabled=false}})
  local offered="Pool: "..repeatedRank("Good",11)
  assert(r:onLine(offered)); assert(r:onLine(arrangePrompt)); eq(#f.shown,1); eq(#f.played,0)
  local event=alerts.event; assert(event); local stops=#f.stops; local hidden=f.hidden
  for _,command in ipairs({"clear","reset"}) do eq(r:onOutgoing(command),false); eq(r:onLine("> "..command),false) end
  r:onLine(firstHeader); r:onLine(repeatedRank("Good",6)); r:onLine(updatedSecondHeader); r:onLine(repeatedRank("Good",5))
  r:onLine(offered); r:onLine(arrangePrompt); eq(alerts.event,event)
  eq(#f.shown,1); eq(#f.played,0); eq(#f.stops,stops); eq(f.hidden,hidden)
  assert(r:onOutgoing("int good")); eq(alerts.event,nil); eq(f.hidden,hidden+1)
  eq(r.state.result_held,true); eq(r.state.active,false); eq(#f.sent,0)
  r:onLine("> int good"); r:onLine(arrangePrompt); eq(#f.shown,1); eq(f.hidden,hidden+1)
  assert(r:onOutgoing("reroll")); assert(r:onLine(offered)); assert(r:onLine(arrangePrompt))
  eq(#f.shown,2); eq(#f.played,0); assert(alerts.event~=event); eq(alerts.event.rolls,2); noAcceptance(f)
end)

test("real alert controller receives automatic success only on final placement confirmation",function()
  local r,f,alerts=controllerResultFixture({target_total=66,auto_start_on_name=true,arrange_mode="game_auto"})
  assert(r:onLine("Pool: "..repeatedRank("Good",11))); assert(r:onLine(arrangePrompt))
  eq(#f.shown,0); eq(#f.played,0); eq(alerts.event,nil); eq(f.sent[1],"auto")
  resultBoard(r,11); assert(r:onLine("Pool: (empty)")); eq(#f.shown,0); eq(#f.played,0)
  assert(r:onLine(arrangePrompt)); eq(#f.shown,1); eq(#f.played,1); eq(alerts.event.placement,"complete")
  eq(f.played[1].enabled,true); eq(f.played[1].volume,75); eq(f.played[1].repeat_enabled,false)
  r:onLine(arrangePrompt); eq(#f.shown,1); eq(#f.played,1)
  assert(r:onOutgoing("done")); eq(alerts.event,nil); eq(r.state.result_held,false); eq(#f.sent,1); noAcceptance(f)
end)
