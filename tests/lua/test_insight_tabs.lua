local View=require("view")
local Storage=require("character_storage")

-- Only the widgets are doubles. Use the HUD's panel, text escaping and placement.
local Widget={}
function Widget:new(_,parent) return setmetatable({parent=parent},{__index=Widget}) end
function Widget:setClickCallback(fn) self.click=fn end
function Widget:setStyleSheet(style) self.style=style end
function Widget:setToolTip(value) self.tip=value end
function Widget:echo(html) self.html=html end
function Widget:show() self.visible=true end
function Widget:hide() self.visible=false end
function Widget:move(x,y) self.x,self.y=x,y end
function Widget:resize(w,h) self.width,self.height=w,h end

local function fixture(page,showLayHands)
  local data={showLayHands=showLayHands==true,active=true,enabled=true,name="Dace",session=Storage.empty(),lifetime=Storage.empty(),
    skills_known=true,ready_now={},shopping=Storage.emptyShopping(),practice={
    session={seconds=1800,hits=6,misses=2,damage=42,damagingHits=4,fumbles=3,
      takenHits=2,takenMisses=3,takenDamage=19,takenAmounts=1,
      uses={["Shield Use"]=9,["First Aid"]=2,Clawing=2,Biting=0}},
    lifetime={seconds=7200,hits=15,uses={["First Aid"]=25}},
    interval={seconds=60,hits=1,uses={["First Aid"]=1}}
  }}
  data.shopping.wanted={}
  local v=setmetatable({root={},character_insights_visible=true,character_page=page or "combat",
    layout={window_width=360,window_height=300},
    geyser={Container=Widget,ScrollBox=Widget,Label=Widget},
    settings={theme={text="white",accent="gold",panel="black",jade="green",border="grey"}}},View)
  v.resets=0
  v.huntCommands={}
  v.changes={}
  v.options_action_callback=function(action,command)
    if action=="character_insights" then return data end
    if action=="shopping" then eq(command,"reset"); return true end
    if action=="pin_skill" or action=="alert_mode" or action=="alert_threshold" then
      v.changes[#v.changes+1]=action.."/"..command
      if v.failure then return nil,v.failure end
      if action=="pin_skill" then
        local rows=data.training.rows
        for _,row in ipairs(rows) do if row.name==command then row.pinned=not row.pinned end end
        table.sort(rows,function(a,b)
          if a.pinned~=b.pinned then return a.pinned end
          return a.name<b.name
        end)
      elseif action=="alert_mode" then
        local modes=data.alerts.modes
        modes[command]=({off="visual",visual="sound",sound="off"})[modes[command]]
      else
        local limits=data.alerts.thresholds
        limits[command]=limits[command]+5
      end
      return true
    end
    if action=="hunt" then
      v.huntCommands[#v.huntCommands+1]=command
      if v.failure then return nil,v.failure end
      local hunt=data.hunt or {}
      if command=="finish" then
        data.hunt_history=v.finished
        data.hunt={running=false}
      elseif command=="clear" then data.hunt_history={entries={},bestKills=0,bestRate=0,bestSilverRate=0}
      elseif command=="reset" then data.hunt={running=hunt.running}
      else
        assert(command=="on" or command=="off")
        hunt.running=command=="on"
        data.hunt=hunt
      end
      return true
    end
    eq(action,"practice_reset")
    v.resets=v.resets+1
    if v.failure then return nil,v.failure end
    data.practice.interval={seconds=0,uses={}}
    data.practice.waiting=true
    return true
  end
  v:layoutCharacterInsights(v.layout)
  return v,v.character_panel,data
end

local function text(item) return (item.html:gsub("<.->",""):gsub("&nbsp;","")) end
local function checkRow(p,name,a,b,after)
  for i=(after or 0)+1,#p.cells do
    local row=p.cells[i]
    if row[1].visible and text(row[1])==name then
      eq(text(row[2]),a)
      eq(text(row[3]),b)
      return i
    end
  end
  error("Missing row "..name)
end

test("Combat separates outgoing and incoming hits and averages only measured damage",function()
  local v,p,data=fixture()
  assert(text(p.note):find("0h 30m 00s") and text(p.note):find("defense and healing"))
  checkRow(p,"Hits","6","2")
  checkRow(p,"Misses","2","3")
  checkRow(p,"Hit rate","75.0%","40.0%")
  checkRow(p,"Hits/hour","12.0","4.0")
  checkRow(p,"Misses/hour","4.0","6.0")
  checkRow(p,"Avg dmg / measured hit","10.5","19.0")
  checkRow(p,"Fumbles","3","0")
  data.practice.session={seconds=0,uses={Clawing=0}}
  v:renderCharacterInsights()
  checkRow(p,"Hit rate","—","—")
  checkRow(p,"Hits/hour","—","—")
  checkRow(p,"Avg dmg / measured hit","—","—")
  p.skills.click()
  checkRow(p,"Clawing","0","—")
end)

test("Skills sorts all uses, breaks ties by name and keeps zero-use skills in the scroll box",function()
  local v,p,data=fixture()
  for i=1,120 do data.practice.session.uses[string.format("Skill %03d",i)]=0 end
  p.skills.click()
  eq(checkRow(p,"Shield Use","9","18.0"),2)
  eq(checkRow(p,"Clawing","2","4.0"),3)
  eq(checkRow(p,"First Aid","2","4.0"),4)
  eq(checkRow(p,"Biting","0","0.0"),5)
  eq(checkRow(p,"Skill 120","0","0.0"),125)
  eq(p.cells[125][1].parent,p.list)
  p.lifetime.click()
  checkRow(p,"First Aid","25","12.5")
  eq(p.cells[125][1].visible,false)
  p.combat.click()
  checkRow(p,"Hits","15","0")
  p.interval.click()
  checkRow(p,"Hits/hour","60.0","0.0")
  eq(v.resets,0)
end)

test("Restart on either tab selects the shared interval and leaves the other scopes intact",function()
  local v,p,data=fixture()
  p.restart.click()
  eq(v.resets,1)
  checkRow(p,"Hits","0","0")
  assert(text(p.note):find("Waiting for SKILLS…",1,true))
  p.skills.click()
  eq(text(p.cells[2][1]),"No skills recorded")
  data.practice.waiting=false
  data.practice.interval.uses.Biting=0
  v:renderCharacterInsights()
  assert(not text(p.note):find("Waiting"))
  checkRow(p,"Biting","0","—")
  p.session.click()
  checkRow(p,"Shield Use","9","18.0")
  p.restart.click()
  eq(v.resets,2)
  eq(text(p.cells[2][1]),"No skills recorded")
  p.lifetime.click()
  checkRow(p,"First Aid","25","12.5")
  v.failure="Restart failed"
  p.restart.click()
  assert(text(p.note):find(v.failure))
  checkRow(p,"First Aid","25","12.5")
  p.ready.click()
  eq(p.restart.visible,false)
  p.restart.click()
  p.combat.click()
  p.close.click()
  p.restart.click()
  eq(v.resets,3)
end)

test("Unavailable history and absent practice data never substitute session totals",function()
  local v,p,data=fixture()
  data.practice.lifetime=nil
  p.lifetime.click()
  eq(text(p.cells[1][1]),"Lifetime unavailable")
  eq(p.cells[2][1].visible,false)
  data.enabled=false
  p.skills.click()
  assert(text(p.note):find("Turn History on"))
  data.practice=nil
  p.session.click()
  eq(text(p.cells[1][1]),"No data yet")
  p.combat.click()
  eq(text(p.cells[1][1]),"No data yet")
  eq(v.resets,0)
end)

test("All eight tabs leave space for scrolling and show only their own controls",function()
  local v,p,data=fixture()
  data.hunt={inferred=1,kills=1,practiceTargets=2,targets={wolf=1}}
  local pages={"summary","gains","ready","shopping","combat","skills","hunting","alerts"}
  local groups={
    shopping={"newer","older","preview","finish","bags","weaves","remember","forget"},
    practice={"session","lifetime","interval","restart"},
    hunting={"huntToggle","huntTime","huntReset","huntFinish","huntHistory"},
    summary={"overview","dashboard"}
  }
  for _,size in ipairs({{320,240},{360,300},{551,361},{552,362},{651,400},{652,400},{900,650}}) do
    v:layoutCharacterInsights({window_width=size[1],window_height=size[2]})
    for _,page in ipairs(pages) do
      p[page].click()
      eq(v.character_page,page)
      local controls={p.title,p.close,p.list,p.note}
      for _,key in ipairs(pages) do controls[#controls+1]=p[key] end
      local active=(page=="combat" or page=="skills") and "practice" or page
      for group,keys in pairs(groups) do
        for _,key in ipairs(keys) do
          eq(p[key].visible,group==active)
          if p[key].visible then controls[#controls+1]=p[key] end
        end
      end
      for _,key in ipairs({"training","skillUses"}) do
        eq(p[key].visible,page=="skills")
        if p[key].visible then controls[#controls+1]=p[key] end
      end
      eq(p.history.visible,page~="hunting" and page~="alerts")
      if p.history.visible then controls[#controls+1]=p.history end
      for i,a in ipairs(controls) do
        assert(a.visible and a.width>0 and a.height>0)
        assert(a.x>=0 and a.y>=0 and a.x+a.width<=p.width and a.y+a.height<=p.height)
        for j=1,i-1 do
          local b=controls[j]
          assert(a.x+a.width<=b.x or b.x+b.width<=a.x or a.y+a.height<=b.y or b.y+b.height<=a.y)
        end
      end
      assert(p.list.height>=56)
      local bottom=0
      for _,row in ipairs(p.cells) do
        local right=0
        for _,cell in ipairs(row) do
          if cell.visible then
            eq(cell.parent,p.list)
            assert(cell.y>=bottom and cell.x>=right and cell.x+cell.width<=p.list.width-24)
            right=cell.x+cell.width
          end
        end
        if row[1].visible then bottom=row[1].y+row[1].height end
      end
      if page=="hunting" then assert(bottom>p.list.height) end
    end
  end
  eq(#v.huntCommands,0)
end)

test("Hunting starts off and resumes the paused hunt independently of practice",function()
  local v,p,data=fixture("hunting")
  eq(text(p.hunting),"HUNTING")
  eq(text(p.huntToggle),"HUNT OFF")
  eq(text(p.huntTime),"0h 00m 00s")
  eq(p.history.visible,false)
  assert(text(p.note):find("Off pauses") and text(p.note):find("Finish &amp; save"))
  checkRow(p,"Kills","0","—")
  checkRow(p,"Value in silver","0","—")
  checkRow(p,"Avg silver / kill","—","")
  p.history.click();p.restart.click()
  eq(#v.huntCommands,0);eq(v.resets,0)
  p.huntToggle.click()
  eq(text(p.huntToggle),"HUNT ON")
  data.hunt.seconds,data.hunt.kills=1800,4
  v:renderCharacterInsights()
  p.huntReset.click();p.huntToggle.click()
  eq(text(p.huntReset),"RESET")
  eq(text(p.huntToggle),"HUNT OFF")
  eq(text(p.huntTime),"0h 30m 00s")
  checkRow(p,"Kills","4","8.0")
  p.combat.click();p.lifetime.click()
  checkRow(p,"Hits","15","0")
  p.huntToggle.click();p.huntReset.click()
  p.hunting.click();p.huntToggle.click()
  eq(table.concat(v.huntCommands,","),"on,off,on")
  checkRow(p,"Kills","4","8.0")
  p.skills.click();checkRow(p,"First Aid","25","12.5")
  p.restart.click();p.hunting.click()
  eq(text(p.huntToggle),"HUNT ON")
  checkRow(p,"Kills","4","8.0")
end)

test("Hunt reset needs two clicks on the same tab and character and preserves ON or OFF",function()
  local v,p,data=fixture()
  data.hunt={running=true,seconds=240,kills=12}
  p.hunting.click();p.huntReset.click()
  eq(text(p.huntReset),"CONFIRM")
  assert(text(p.note):find("Click again"))
  p.ready.click();p.hunting.click()
  eq(text(p.huntReset),"RESET")
  p.huntReset.click()
  data.name="Bram"
  v:renderCharacterInsights()
  eq(text(p.huntReset),"RESET")
  p.huntReset.click()
  data.hunt.seconds=241
  v:renderCharacterInsights()
  v:layoutCharacterInsights({window_width=900,window_height=650})
  eq(text(p.huntReset),"CONFIRM")
  eq(#v.huntCommands,0)
  p.huntReset.click()
  eq(text(p.huntToggle),"HUNT ON")
  eq(text(p.huntTime),"Elapsed 0h 00m 00s")
  checkRow(p,"Kills","0","—")
  p.huntToggle.click()
  p.huntReset.click();p.huntReset.click()
  eq(text(p.huntToggle),"HUNT OFF")
  eq(table.concat(v.huntCommands,","),"reset,off,reset")
  eq(v.resets,0)
  p.combat.click();checkRow(p,"Hits","6","2")
  p.hunting.click();p.huntReset.click();p.close.click()
  p.huntReset.click();p.huntToggle.click()
  eq(#v.huntCommands,3)
end)

test("Hunt errors are escaped and failed actions do not change state or leave reset armed",function()
  local v,p,data=fixture("hunting")
  data.enabled=false
  data.error="History unavailable"
  data.hunt={kills=2,seconds=60}
  v.failure="<Failed> & retry"
  p.huntToggle.click()
  eq(text(p.note),"&lt;Failed&gt; &amp; retry")
  eq(text(p.huntToggle),"HUNT OFF")
  p.huntReset.click();p.huntReset.click()
  eq(text(p.note),"&lt;Failed&gt; &amp; retry")
  eq(text(p.huntReset),"RESET")
  checkRow(p,"Kills","2","120.0")
  v.failure=nil
  p.huntToggle.click()
  assert(text(p.note):find("Turn History on"))
  eq(table.concat(v.huntCommands,","),"on,reset,on")
end)

test("Hunt totals count bag coins and estimated kills once, excluding practice targets",function()
  local v,p,data=fixture(nil,true)
  data.hunt={seconds=1800,kills=4,inferred=1,practiceTargets=3,gold=2,silver=50,
    bagGold=1,bagSilver=7,loot=3,hits=18,misses=2,takenDamage=41,deaths=1,
    rooms=21,aidSuccess=5,handsSuccess=2,targets={Wolf=2,Boar=1}}
  p.hunting.click()
  checkRow(p,"Kills","4","8.0")
  local estimates=checkRow(p,"Estimates included","1","2.0")
  assert(text(p.cells[estimates+1][1]):find("death message after your hit"))
  checkRow(p,"Corpses stripped","3","6.0")
  checkRow(p,"Rooms entered","21","42.0")
  checkRow(p,"Coins (1gp = 100sp)","Total","Per hour")
  v:layoutCharacterInsights({window_width=900,window_height=650})
  checkRow(p,"Coins (1 gold = 100 silver)","Total","Per hour")
  checkRow(p,"Gold","2","4.0")
  checkRow(p,"Silver","50","100.0")
  checkRow(p,"Value in silver","250","500.0")
  checkRow(p,"Avg silver / kill","62.5","")
  local bags=checkRow(p,"Hunt bags (included)","Total","Per hour")
  checkRow(p,"Bag gold","1","2.0",bags)
  checkRow(p,"Bag silver","7","14.0",bags)
  checkRow(p,"Hits","18","36.0")
  checkRow(p,"Misses","2","4.0")
  checkRow(p,"Damage taken","41","82.0")
  checkRow(p,"Deaths","1","2.0")
  checkRow(p,"First Aid successes","5","10.0")
  checkRow(p,"Lay Hands successes","2","4.0")
  local practice=checkRow(p,"Practice targets","3","6.0")
  data.hunt={silver=5}
  v:renderCharacterInsights()
  checkRow(p,"Value in silver","5","—")
  checkRow(p,"Avg silver / kill","—","")
  eq(checkRow(p,"Corpses stripped","0","—"),estimates+1)
  for _,cell in ipairs(p.cells[estimates+1]) do assert(cell.visible) end
  eq(checkRow(p,"Known creatures","Kills","Per hour"),practice-1)
end)

test("Known creatures scroll in descending order with safe names and no invented kills",function()
  local v,p,data=fixture("hunting")
  local targets={Wolf=3,Boar=3,["<Rat> & bat"]=6,other=18}
  for i=1,100 do targets[string.format("Snake %03d",i)]=1 end
  data.hunt={seconds=3600,kills=130,targets=targets}
  v:renderCharacterInsights()
  checkRow(p,"Kills","130","130.0")
  local heading=checkRow(p,"Known creatures","Kills","Per hour")
  eq(checkRow(p,"&lt;Rat&gt; &amp; bat","6","6.0"),heading+1)
  eq(p.cells[heading+1][1].tip,"&lt;Rat&gt; &amp; bat")
  eq(checkRow(p,"Boar","3","3.0"),heading+2)
  eq(checkRow(p,"Wolf","3","3.0"),heading+3)
  local last=checkRow(p,"Snake 100","1","1.0")
  eq(last,heading+103)
  eq(#p.cells,last)
  eq(p.cells[last][1].parent,p.list)
  assert(p.cells[last][1].y>p.list.height)
  data.hunt.targets={other=18}
  v:renderCharacterInsights()
  eq(text(p.cells[heading+1][1]),"No creatures identified yet.")
  eq(p.cells[last][1].visible,false)
  eq(p.cells[heading+1][2].visible,false)
  data.hunt.targets={Boar=1}
  v:renderCharacterInsights()
  eq(checkRow(p,"Boar","1","1.0"),heading+1)
  eq(p.cells[heading+1][2].visible,true)
end)

test("a geometry-only container raises all native controls above the shade after open and resize",function()
  local v,p=fixture()
  local order={}
  function p.shade:raise() order[#order+1]="shade" end
  function p.box:raise() error("raising a virtual container leaves its children behind") end
  function p.box:raiseAll() order[#order+1]="controls" end
  for _,width in ipairs({1280,360}) do
    v:layoutCharacterInsights({window_width=width,window_height=640})
    eq(order[#order-1],"shade"); eq(order[#order],"controls")
    p.shade.click();eq(v.character_insights_visible,true)
    p.skills.click();eq(v.character_page,"skills")
    p.combat.click();eq(v.character_page,"combat")
  end
  p.close.click();eq(v.character_insights_visible,false)
end)

test("Combat displays damage, separate defenses, confirmed treatment rate and measured healing",function()
  local v,p,data=fixture()
  local stats=data.practice.session
  stats.detailSeconds=1800
  stats.takenPeak=19;stats.takenPeaks=1
  stats.shieldFull=5;stats.shieldPartial=3
  stats.aidAttempts=5;stats.aidSuccess=3;stats.aidFailures=1
  stats.locations={torso=12,head=7};stats.types={impact=19}
  v:renderCharacterInsights()
  checkRow(p,"Damage total","42","19")
  checkRow(p,"Damage/hour","84.0","38.0")
  checkRow(p,"Largest hit","—","19")
  checkRow(p,"Shield defenses","5","3")
  checkRow(p,"First Aid attempts","5","10.0")
  checkRow(p,"Unconfirmed","1","—");checkRow(p,"Success rate","75.0%","")
  checkRow(p,"Torso","12","63.2%");checkRow(p,"Impact","19","100.0%")
  for _,row in ipairs(p.cells) do assert(text(row[1])~="Reported HP") end
  stats.receivedAmounts=1;stats.healingReceived=7
  v:renderCharacterInsights();checkRow(p,"Reported HP","—","7")
  p.skills.click();checkRow(p,"Shield Use","9","18.0")
end)

test("Combat compares weapon accuracy, measured time and net fatigue only in the selected scope",function()
  local v,p,d=fixture()
  d.practice.session.weapons={
    {name="iron sword",hits=3,misses=1,measured=2,damage=17,timedHits=1,timedDamage=12,seconds=8,fatigue=7,drops=2},
    {name="claw",hits=2,misses=2,seconds=3,timedDamage=0,timedHits=0}}
  v:layoutCharacterInsights({window_width=320,window_height=240})
  checkRow(p,"Reported DPS (online)","0.02","0.01")
  local i=checkRow(p,"Iron sword","75.0%","1.50")
  local basis=text(p.cells[i+1][1])
  assert(basis:find("17 damage (2 measured)",1,true))
  assert(basis:find("3/4 hits",1,true) and basis:find("12 damage in 8.0s",1,true))
  assert(basis:find("Avg fatigue drop 3.5 (n=2)",1,true))
  eq(p.cells[i+1][1].parent,p.list); assert(p.cells[i+1][1].height>28)
  local j=checkRow(p,"Claw","50.0%","—")
  assert(text(p.cells[j+1][1]):find("Avg fatigue drop —",1,true))
  d.practice.interval={seconds=0,weapons={{name="bite",hits=1,measured=1,damage=0,timedHits=1,timedDamage=0,seconds=4}}}
  p.interval.click(); checkRow(p,"Bite","100.0%","0.00")
  checkRow(p,"Reported DPS (online)","—","—")
  p.lifetime.click()
  for _,r in ipairs(p.cells) do
    if r[1].visible then assert(text(r[1])~="Bite" and text(r[1])~="Iron sword") end
  end
end)

test("Combat separates confirmed outcomes, clean self heals, capped gains and reported HP",function()
  local v,p,data=fixture(nil,true)
  data.recent_heals={hands={before=128,after=147}}
  data.practice.session={
    seconds=3600,detailSeconds=1200,healSeconds=900,
    aidAttempts=8,aidSuccess=6,aidFailures=1,
    aidSamples=3,aidTotal=25,aidMin=5,aidMax=12,aidCapped=2,aidCappedHP=7,aidWounds=4,
    handsAttempts=7,handsSuccess=4,handsFailures=1,
    handsSamples=2,handsTotal=33,handsMin=14,handsMax=19,handsCapped=1,handsCappedHP=3,handsWounds=6,
    doneAmounts=1,healingDone=51,receivedAmounts=2,healingReceived=65
  }
  v:renderCharacterInsights()
  checkRow(p,"First Aid attempts","8","24.0")
  checkRow(p,"Successful treatments","6","18.0")
  checkRow(p,"Failed treatments","1","3.0")
  checkRow(p,"Unconfirmed","1","—")
  checkRow(p,"Success rate","85.7%","")
  local hands=checkRow(p,"Self Lay Hands","Count","Per hour")
  checkRow(p,"Lay Hands attempts","7","28.0",hands)
  checkRow(p,"Lay Hands successes","4","16.0",hands)
  checkRow(p,"Lay Hands failures","1","4.0",hands)
  checkRow(p,"Unconfirmed","2","—",hands)
  checkRow(p,"Success rate","80.0%","",hands)
  local heals=checkRow(p,"Self healing","First Aid","Lay Hands",hands)
  checkRow(p,"Wounds mended","4","6",heals)
  checkRow(p,"Last heal HP","—","128 → 147",heals)
  checkRow(p,"Capped at full HP","2","1",heals)
  checkRow(p,"Capped HP gained","7","3",heals)
  checkRow(p,"Est. total HP","25","33",heals)
  checkRow(p,"Est. HP/hour","100.0","132.0",heals)
  local clean=checkRow(p,"Clean gains only","First Aid","Lay Hands",heals)
  checkRow(p,"Isolated samples","3","2",clean)
  checkRow(p,"Est. min HP","5","14",clean)
  checkRow(p,"Avg HP / success","8.3","16.5",clean)
  checkRow(p,"Est. max HP","12","19",clean)
  local reported=checkRow(p,"Healing","Done","Received")
  checkRow(p,"Reported HP","51","65",reported)
end)

test("Combat shows dashes for missing measurements and clocks across scopes and restart",function()
  local v,p,data=fixture(nil,true)
  checkRow(p,"Isolated samples","0","0")
  checkRow(p,"Est. min HP","—","—")
  data.practice.lifetime={
    seconds=7200,detailSeconds=3600,healSeconds=0,
    aidMin=0,aidCapped=1,aidCappedHP=4,aidWounds=2,
    handsAttempts=1,handsSuccess=1,handsSamples=1,handsTotal=9,handsMin=9,handsMax=9
  }
  p.lifetime.click()
  checkRow(p,"Lay Hands attempts","1","—")
  checkRow(p,"Capped at full HP","1","0")
  checkRow(p,"Capped HP gained","4","—")
  checkRow(p,"Wounds mended","2","0")
  checkRow(p,"Isolated samples","0","1")
  checkRow(p,"Est. min HP","—","9")
  checkRow(p,"Avg HP / success","—","9.0")
  checkRow(p,"Est. max HP","—","9")
  checkRow(p,"Est. total HP","—","9")
  checkRow(p,"Est. HP/hour","—","—")
  for _,row in ipairs(p.cells) do assert(text(row[1])~="Reported HP") end
  p.restart.click()
  local hands=checkRow(p,"Self Lay Hands","Count","Per hour")
  checkRow(p,"Success rate","—","",hands)
  checkRow(p,"Capped at full HP","0","0")
  checkRow(p,"Wounds mended","0","0")
  checkRow(p,"Isolated samples","0","0")
  checkRow(p,"Est. total HP","—","—")
  p.lifetime.click()
  checkRow(p,"Est. total HP","—","9")
end)

test("Combat keeps healing and later damage rows in the scroll box as results change",function()
  local v,p,data=fixture(nil,true)
  local stats=data.practice.session
  stats.handsAttempts=1
  stats.receivedAmounts,stats.healingReceived=1,12
  stats.types={impact=19}
  for _,size in ipairs({{320,240},{900,650}}) do
    v:layoutCharacterInsights({window_width=size[1],window_height=size[2]})
    local first=checkRow(p,"Self Lay Hands","Count","Per hour")
    local reported=checkRow(p,"Reported HP","—","12",first)
    local last=checkRow(p,"Impact","19","100.0%",reported)
    for i=first,last do
      local right=0
      for j,cell in ipairs(p.cells[i]) do
        local above=p.cells[i-1][j]
        eq(cell.parent,p.list)
        assert(cell.visible and cell.y>=above.y+above.height)
        assert(cell.x>=right and cell.x+cell.width<=p.list.width)
        right=cell.x+cell.width
      end
    end
  end
  local last=checkRow(p,"Impact","19","100.0%")
  stats.handsFailures=1
  stats.receivedAmounts,stats.healingReceived=0,0
  v:renderCharacterInsights()
  local tail=checkRow(p,"Impact","19","100.0%")
  eq(tail,last-3)
  for i=tail+1,last do
    for _,cell in ipairs(p.cells[i]) do eq(cell.visible,false) end
  end
  p.skills.click()
  eq(p.cells[tail][1].visible,false)
  p.combat.click()
  eq(checkRow(p,"Impact","19","100.0%"),tail)
end)

local function savedHunts(count)
  local entries={}
  for i=1,count do
    entries[i]={finished=1700000000-i,seconds=1800,kills=i,silver=125,spent=i*20,sold=5,
      net=130-i*20,startName=i==1 and "<East> & west" or "Cave",startRoom=i+100}
  end
  return {entries=entries,bestKills=51,bestRate=92.75,bestSilverRate=881.25}
end

test("Hunt profit counts sales, costs and gold once, and Finish opens the last ten by starting room",function()
  local v,p,d=fixture("hunting")
  d.hunt={seconds=1800,kills=1,gold=1,silver=25,spent=20,sold=5,startRoom=101,startName="<East> & west"}
  v.finished=savedHunts(11)
  v:renderCharacterInsights()
  eq(text(p.cells[1][1]),"Start · &lt;East&gt; &amp; west #101")
  checkRow(p,"Sold (sp)","5","10.0")
  checkRow(p,"Spent (sp)","20","40.0")
  checkRow(p,"Net profit (sp)","110","220.0")
  p.huntFinish.click()
  eq(text(p.pageCount),"Hunt 1 / 10")
  eq(p.huntReset.visible,false); eq(p.huntFinish.visible,false)
  eq(p.huntCurrent.visible,true); eq(p.huntClear.visible,true)
  assert(text(p.cells[1][1]):find(os.date("%b %d %H:%M",1699999999),1,true))
  checkRow(p,"Loot (sp)","125","250.0")
  checkRow(p,"Net profit (sp)","110","220.0")
  checkRow(p,"Most kills","51","92.8")
  checkRow(p,"Best silver/hour","—",string.format("%.1f",881.25))
  checkRow(p,"› 1. &lt;East&gt; &amp; west #101","110","220.0")
  local last=checkRow(p,"10. Cave #110","-70","-140.0")
  assert(not p.cells[last+1] or not p.cells[last+1][1].visible)
  p.huntFinish.click(); p.huntToggle.click(); p.huntReset.click(); p.huntReset.click()
  p.prevPage.click(); eq(p.pageNumber,1)
  for i=1,11 do p.nextPage.click() end
  eq(text(p.pageCount),"Hunt 10 / 10")
  checkRow(p,"Net profit (sp)","-70","-140.0")
  checkRow(p,"Kills","10","20.0")
  p.prevPage.click();eq(p.pageNumber,9)
  d.hunt_history=savedHunts(1)
  local entry=d.hunt_history.entries[1]
  entry.startName,entry.startRoom,entry.seconds="",0,0
  v:renderCharacterInsights()
  eq(text(p.pageCount),"Hunt 1 / 1")
  checkRow(p,"› 1. Unknown start","110","—")
  p.huntCurrent.click()
  eq(p.huntClear.visible,false);eq(p.nextPage.visible,false)
  p.huntClear.click();p.huntClear.click()
  eq(table.concat(v.huntCommands,","),"finish")
end)

test("Clear requires confirmation for the same character and history, and failed writes keep the active view",function()
  local v,p,d=fixture("hunting")
  d.hunt={seconds=600,kills=5,running=true}
  d.hunt_history=savedHunts(2)
  v.failure="<cannot save> & retry"
  p.huntFinish.click()
  eq(text(p.note),"&lt;cannot save&gt; &amp; retry")
  checkRow(p,"Kills","5","30.0")
  p.huntHistory.click();p.huntClear.click()
  eq(text(p.huntClear),"CONFIRM CLEAR")
  assert(text(p.note):find("permanently clear"))
  p.nextPage.click();eq(text(p.huntClear),"Clear history")
  p.huntClear.click();d.name="Bram";p.huntClear.click()
  eq(text(p.huntClear),"Clear history")
  p.huntClear.click();d.hunt_history.entries[1].finished=1700001000;p.huntClear.click()
  eq(text(p.huntClear),"Clear history")
  p.huntClear.click();p.skills.click();p.hunting.click();p.huntHistory.click()
  eq(text(p.huntClear),"Clear history")
  eq(#v.huntCommands,1)
  p.huntClear.click();p.huntClear.click()
  eq(text(p.note),"&lt;cannot save&gt; &amp; retry")
  eq(text(p.huntClear),"Clear history")
  eq(#d.hunt_history.entries,2)
  v.failure=nil
  p.huntClear.click();v:layoutCharacterInsights({window_width=320,window_height=240})
  p.huntClear.click()
  eq(text(p.cells[1][1]),"No saved hunts yet.")
  p.huntClear.click();p.huntClear.click()
  eq(table.concat(v.huntCommands,","),"finish,clear,clear")
  d.hunt_history.error="Bad <file>"
  v:renderCharacterInsights()
  eq(text(p.note),"Bad &lt;file&gt;")
  p.huntCurrent.click(); checkRow(p,"Kills","5","30.0")
end)

local function skills(count)
  local rows={}
  for i=1,count do rows[i]={name=string.format("Skill %02d",i),remain=i,level=4,pinned=false} end
  return {rows=rows}
end

test("Training Assistant shows rate, estimated time, ready and unknown states and follows pins across pages",function()
  local v,p,d=fixture("skills")
  d.training=skills(11)
  local rows=d.training.rows
  rows[1].rate,rows[1].minutes=3.75,16
  rows[2].rate,rows[2].minutes=1.5,80
  rows[3].remain=0
  rows[11].name="Z <Lock> & key"
  p.training.click()
  eq(text(p.pageCount),"Page 1 / 3")
  eq(p.restart.visible,false);p.restart.click();eq(v.resets,0)
  checkRow(p,"Skill 01 · 4","1","Pin")
  local rate=checkRow(p,"Pace · ETA","3.8/hr","~16m")
  rate=checkRow(p,"Pace · ETA","1.5/hr","~1h 20m",rate)
  rate=checkRow(p,"Pace · ETA","—","Ready",rate)
  checkRow(p,"Pace · ETA","—","—",rate)
  local old=p.cells[2][3].click
  p.nextPage.click();p.nextPage.click();p.nextPage.click()
  eq(text(p.pageCount),"Page 3 / 3")
  old();eq(#v.changes,0)
  local pin=p.cells[2][3]
  eq(pin.tip,"Pin Z &lt;Lock&gt; &amp; key")
  v.failure="<No access>"
  pin.click();eq(text(p.note),"&lt;No access&gt;");eq(p.pageNumber,3)
  v.failure=nil;pin.click()
  eq(v.changes[2],"pin_skill/Z <Lock> & key")
  eq(text(p.pageCount),"Page 1 / 3")
  eq(checkRow(p,"Z &lt;Lock&gt; &amp; key · 4","11","Unpin"),2)
  pin.click();eq(text(p.cells[2][1]),"Skill 01 · 4")
  p.nextPage.click();d.training=skills(1);v:renderCharacterInsights()
  eq(text(p.pageCount),"Page 1 / 1")
  local stale=pin.click
  p.skillUses.click();stale();eq(#v.changes,3)
  eq(p.restart.visible,true);checkRow(p,"Shield Use","9","18.0")
  d.training=skills(0);p.training.click()
  eq(text(p.cells[1][1]),"Waiting for a skill list.")
  eq(p.cells[2][3].visible,false)
end)

local function alertSettings()
  return {modes={hp="off",fatigue="off",gear="off",runes="off",hunger="off",thirst="off",ready="off",recovery="off"},
    thresholds={hp=25,fatigue=25,runes=20}}
end

test("Alerts cycles each mode independently, with limits only for HP, fatigue and rune weaves",function()
  local v,p,d=fixture()
  d.alerts=alertSettings()
  p.alerts.click()
  assert(text(p.note):find("Sound includes a visual alert"))
  eq(p.history.visible,false);p.history.click()
  checkRow(p,"Low HP","Off","25%")
  checkRow(p,"Low fatigue","Off","25%")
  checkRow(p,"Low rune weaves","Off","20")
  for i,key in ipairs({"hp","fatigue","gear","runes","hunger","thirst","ready","recovery"}) do
    local row=p.cells[i+1]
    for _,mode in ipairs({"Visual","Sound","Off"}) do
      row[2].click()
      eq(text(row[2]),mode)
      eq(v.changes[#v.changes],"alert_mode/"..key)
    end
    local old=d.alerts.thresholds[key]
    if old then
      row[3].click()
      eq(v.changes[#v.changes],"alert_threshold/"..key)
      eq(text(row[3]),(old+5)..(key=="runes" and "" or "%"))
    else eq(text(row[3]),"—") end
  end
  v.failure="Alerts <failed>"
  p.cells[2][2].click();eq(text(p.note),"Alerts &lt;failed&gt;")
  checkRow(p,"Low HP","Off","30%")
  local stale=p.cells[2][2].click
  p.summary.click();stale();eq(#v.changes,28)
  d.alerts=nil;p.alerts.click()
  eq(text(p.cells[1][1]),"Alert settings unavailable.")
  eq(p.cells[2][2].visible,false)
  d.alerts=alertSettings();v:renderCharacterInsights()
  local action=p.cells[2][2].click
  p.close.click();action();eq(#v.changes,28)
end)

test("Dashboard compares days and rolling weeks, separates daily records and handles saving off",function()
  local v,p,d=fixture("summary")
  d.dashboard={
    session={seconds=60,kills=1,uses=3},lifetime={seconds=7200,kills=40,uses=50},
    today={seconds=1800,kills=5,hits=20,misses=2,damage=200,healing=30,uses=18},
    yesterday={seconds=0,kills=2,hits=24,misses=2,damage=300,healing=10,uses=15},
    week={seconds=3600,kills=9},priorWeek={seconds=1800,kills=12},
    records={seconds=7200,kills=14,healing=98}
  }
  p.dashboard.click()
  checkRow(p,"Daily","Today","Yesterday")
  checkRow(p,"Kills (+3)","5","2")
  checkRow(p,"Hits (−4)","20","24")
  checkRow(p,"Misses (0)","2","2")
  checkRow(p,"Damage (−100)","200","300")
  checkRow(p,"Healing (+20)","30","10")
  checkRow(p,"Skill uses (+3)","18","15")
  checkRow(p,"Kills","10.0","—")
  p.week.click()
  checkRow(p,"Rolling week","Last 7d","Prior 7d")
  checkRow(p,"Kills (−3)","9","12")
  checkRow(p,"Kills","9.0","24.0")
  p.totals.click()
  checkRow(p,"Totals","Session","Lifetime")
  checkRow(p,"Kills","1","40")
  checkRow(p,"Skill uses","3","50")
  p.records.click()
  checkRow(p,"Daily records","Today","Best day")
  checkRow(p,"Kills","5","14")
  checkRow(p,"Healing","30","98")
  eq(p.cells[9][1].visible,false)
  d.enabled=false;d.dashboard={session=d.dashboard.session}
  for _,key in ipairs({"day","week","records"}) do
    p[key].click()
    checkRow(p,"Kills","—","—")
    assert(text(p.note):find("Turn History on"))
  end
  p.totals.click();checkRow(p,"Kills","1","—")
  d.dashboard=nil;v:renderCharacterInsights()
  eq(text(p.cells[1][1]),"Dashboard unavailable.")
  p.overview.click();checkRow(p,"Activity","Session","Lifetime")
  eq(p.day.visible,false)
end)

test("Efficiency uses the selected combat clock and counts unmeasured healing without double counting capped gains",function()
  local v,p,d=fixture(nil,true)
  local s=d.practice.session
  s.efficiencySeconds=900
  s.closing,s.retreats,s.lowFatigue,s.noEnergy=1,2,3,4
  s.aidSuccess,s.aidSamples,s.aidCapped=8,4,1
  s.handsSuccess,s.handsSamples,s.handsCapped=3,1,1
  v:renderCharacterInsights()
  checkRow(p,"Attack attempts","8","16.0")
  checkRow(p,"Move closer notices","1","4.0")
  checkRow(p,"Retreat notices","2","8.0")
  checkRow(p,"Low fatigue warnings","3","12.0")
  checkRow(p,"No energy notices","4","16.0")
  checkRow(p,"HP not measured","3","1")
  d.practice.interval={seconds=600,efficiencySeconds=0,aidSuccess=1,aidCapped=2,handsSuccess=2,closing=1}
  p.interval.click()
  checkRow(p,"Move closer notices","1","—")
  checkRow(p,"HP not measured","0","2")
  p.lifetime.click()
  checkRow(p,"Retreat notices","0","—")
  checkRow(p,"HP not measured","0","0")
end)

test("Detail controls stay inside the panel with two visible report rows at 320 by 240 and up",function()
  local v,p,d=fixture()
  d.hunt_history=savedHunts(10)
  d.hunt_history.entries[1].startName=string.rep("Long room ",6)
  d.training=skills(12)
  d.training.rows[1].name=string.rep("Long skill ",5)
  d.alerts=alertSettings()
  d.dashboard={today={kills=3},yesterday={kills=1}}
  for _,size in ipairs({{320,240},{340,270},{360,300},{560,400},{652,520},{1024,768}}) do
    v:layoutCharacterInsights({window_width=size[1],window_height=size[2]})
    for _,action in ipairs({"summary","dashboard","week","records","hunting","huntHistory","nextPage","huntCompare","huntNet",
      "huntCurrent","skills","training","nextPage","skillUses","alerts"}) do
      p[action].click()
      if size[1]==320 and action=="training" then
        assert(p.cells[2][1].html:find("<br>",1,true))
        assert(p.cells[2][1].height>28)
        eq(p.cells[2][1].tip,d.training.rows[1].name.." · 4")
      end
      local visible={}
      for name,widget in pairs(p) do
        if type(widget)=="table" and widget.parent==p.box and widget.visible and widget~=p.bg then
          assert(widget.x>=0 and widget.y>=0 and widget.width>0 and widget.height>0,name)
          assert(widget.x+widget.width<=p.width and widget.y+widget.height<=p.height,name)
          for key,other in pairs(visible) do
            assert(widget.x+widget.width<=other.x or other.x+other.width<=widget.x or
              widget.y+widget.height<=other.y or other.y+other.height<=widget.y,name.." overlaps "..key)
          end
          visible[name]=widget
        end
      end
      assert(p.list.height>=56)
      local bottom=0
      for _,row in ipairs(p.cells) do
        local right=0
        for _,item in ipairs(row) do
          if item.visible then
            assert(item.x>=right and item.x+item.width<=p.list.width-24 and item.y>=bottom)
            right=item.x+item.width
          end
        end
        if row[1].visible then bottom=row[1].y+row[1].height end
      end
    end
  end
  eq(#v.changes,0);eq(v.resets,0);eq(#v.huntCommands,0)
end)

test("Compare ranks hourly kills or net across saved starts without changing live or saved hunts",function()
  local v,p,d=fixture("hunting")
  d.hunt_history={entries={
    {startRoom=10,startName="Cave",locationKind="single",seconds=600,kills=6,net=120},
    {startRoom=10,startName="Old name",locationKind="single",seconds=3000,kills=0,net=-20},
    {startRoom=11,startName="Cave",locationKind="single",seconds=1800,kills=4,net=-15},
    {startRoom=10,startName="Cave",locationKind="mixed",seconds=120,kills=12,net=5},
    {startRoom=10,startName="Cave",seconds=3600,kills=2,net=5},
    {startRoom=0,seconds=50,kills=1,net=1}}}
  p.huntCompare.click()
  eq(p.huntClear.visible,false);eq(p.nextPage.visible,false)
  checkRow(p,"1. Cave #11","8.0","-30.0")
  local i=checkRow(p,"2. Cave #10","6.0","100.0")
  eq(text(p.cells[i+1][1]),"2 hunts · 1h 00m 00s")
  checkRow(p,"Mixed · by start","Kills/hr","Net sp/hr")
  checkRow(p,"Start only","Kills/hr","Net sp/hr")
  assert(text(p.note):find("XP unavailable",1,true))
  p.huntNet.click();checkRow(p,"1. Cave #10","6.0","100.0")
  p.huntKills.click();checkRow(p,"1. Cave #11","8.0","-30.0")
  p.huntClear.click();p.huntFinish.click();p.huntToggle.click()
  eq(#v.huntCommands,0)
  p.huntHistory.click();eq(text(p.pageCount),"Hunt 1 / 6")
  p.huntClear.click();p.huntCompare.click();eq(p.confirm,nil)
  d.name="Beta";d.hunt_history={entries={}};v:renderCharacterInsights()
  eq(text(p.cells[1][1]),"No saved hunts yet.");eq(p.cells[2][1].visible,false)
  p.huntCurrent.click();eq(p.huntNet.visible,false);eq(p.huntToggle.visible,true)
end)

test("Skills and Combat share an elapsed Since Reset clock and keep Dodging last",function()
  local v,p,data=fixture("skills")
  p.interval.click()
  eq(text(p.interval),"Since Reset 00:01:00")
  checkRow(p,"First Aid","1","60.0")
  data.practice.interval.seconds=120
  data.practice.interval.uses.Dodging=20
  v:renderCharacterInsights()
  eq(text(p.interval),"Since Reset 00:02:00")
  eq(checkRow(p,"First Aid","1","30.0"),2)
  eq(checkRow(p,"Dodging","20","600.0"),3)
  p.combat.click();eq(text(p.interval),"Since Reset 00:02:00")
  data.practice.interval.seconds=360061
  v:renderCharacterInsights();eq(text(p.interval),"Since Reset 100:01:01")
  p.restart.click();eq(text(p.interval),"Since Reset 00:00:00")
end)

test("combat menu opens comparisons, upkeep, gear and returns, with no lifetime or stale actions",function()
  local v,p,d=fixture("combat")
  local curr=Storage.practice()
  curr.takenHits=3;curr.takenMisses=1;curr.takenDamage=12;curr.shieldFull=1
  curr.healed=9;curr.upkeep=7;curr.armor="iron mail";curr.shield="buckler";curr.scope="session";curr.at=123
  d.records={session=curr,sessionCosts={globe={ticks=2,cost=7}},saved={},wear={},goals={}}
  local cb=v.options_action_callback
  v.options_action_callback=function(a,key)
    if a=="practice_save" then eq(key,"session");table.insert(d.records.saved,1,curr);return true end
    return cb(a,key)
  end
  v:renderCharacterInsights()
  local i=checkRow(p,"Compare","Upkeep","Gear")
  p.cells[i][1].click()
  checkRow(p,"Full blocks / 100","25.0","—")
  local j=checkRow(p,"Save now","—","—")
  local stale=p.cells[j][1].click;stale()
  checkRow(p,"Damage / 100","300.0","300.0")
  p.cells[i][2].click();checkRow(p,"globe","2","7")
  stale();eq(#d.records.saved,1)
  p.cells[i][3].click();checkRow(p,"Compare","Upkeep","Back")
  p.cells[i][3].click();checkRow(p,"Hits","6","2")
  p.lifetime.click();eq(p.extra,nil);eq(p.scope,"lifetime")
end)

test("training shows goals, reached levels and clear controls beside a skill",function()
  local v,p,d=fixture("skills");d.training=skills(1)
  d.records={goals={}}
  local cb=v.options_action_callback
  v.options_action_callback=function(a,key)
    if a=="goal_up" or a=="goal_down" then
      eq(key,"Skill 01");d.records.goals[key]=a=="goal_up" and 5 or nil;return true
    end
    return cb(a,key)
  end
  p.training.click()
  local i=checkRow(p,"Level goal","—","+1")
  p.cells[i][3].click();checkRow(p,"Goal 5","Clear","+1")
  d.training.rows[1].level=5;v:renderCharacterInsights()
  checkRow(p,"Reached 5","Clear","+1")
  p.cells[i][2].click();checkRow(p,"Level goal","—","+1")
end)

test("long hunts page room results without replacing the saved hunt selector",function()
  local v,p,d=fixture("hunting")
  local h={seconds=90,kills=65,locations={}}
  for i=1,65 do h.locations[i]={room=i,kills=1,dealt=10,taken=3,gross=6,spent=1,aid=1,hands=0} end
  d.hunt=h;v:renderCharacterInsights(true)
  local i=checkRow(p,"Rooms 1/11","—","Next")
  checkRow(p,"Room 6","Kills","Net sp");checkRow(p,"Results","1","5")
  p.cells[i][3].click();checkRow(p,"Room 7","Kills","Net sp")
  local saved={seconds=90,finished=200,locations=h.locations,kills=65}
  d.hunt_history={entries={saved,{seconds=30,finished=100,locations=h.locations}}}
  p.huntHistory.click()
  i=checkRow(p,"Rooms 1/11","—","Next")
  p.cells[i][3].click();checkRow(p,"Rooms 2/11","Prev","Next");eq(p.pageNumber,1)
  p.nextPage.click();eq(p.pageNumber,2);checkRow(p,"Rooms 1/11","—","Next")
  assert(#p.cells<100)
end)

test("combat compares any two known levels using confirmed results with unknowns separate",function()
  local v,p,d=fixture("combat",true)
  local function stat(hits,misses)
    return {success=hits,fails=misses,attempts=hits+misses+1,seconds=0,timed=0,full=0,hp=0,measured=0,
      paired=0,pairedHP=0,pairedSeconds=0}
  end
  local levels={aid={[7]=stat(5,5),[10]=stat(8,2),[15]=stat(9,1),[-1]=stat(1,1)},hands={},targets={},turn={}}
  d.outcomes={session=levels,lifetime=levels,levels={aid=15,hands=10}}
  v:layoutCharacterInsights({window_width=1100,window_height=800})
  v:renderCharacterInsights(true)
  local i=checkRow(p,"First Aid · level 15","11","90.0%")
  checkRow(p,"Channeling (lay hands) · level 10","0","—")
  p.cells[i][1].click();checkRow(p,"Success rate","50.0%","90.0%")
  local ten=checkRow(p,"10 · 8/10 · 80.0%","A","B")
  p.cells[ten][3].click()
  checkRow(p,"Success rate","50.0%","80.0%")
  local function has(value)
    for _,r in ipairs(p.cells) do if r[1].visible and text(r[1]):find(value,1,true) then return true end end
  end
  assert(has("+30.0 percentage points"))
  p.lifetime.click();checkRow(p,"Confirmed","10","10")
  p.cells[ten][2].click();assert(not has("percentage points"))
  p.cells[i][1].click();eq(p.metric,nil)
end)

test("empty combat outcomes never invent rates or divide by zero",function()
  local v,p,d=fixture("combat")
  d.outcomes={session={aid={},turn={},hands={},targets={}},levels={}}
  v:renderCharacterInsights(true)
  checkRow(p,"First Aid · level ?","0","—")
end)

test("copying a saved hunt uses only the selected numeric summary and ignores a stale control",function()
  local v,p,d=fixture("hunting")
  d.hunt_history={entries={{finished=200,seconds=45,skillUses=6,gearChanges=3,kills=5,startRoom=215,
    startName="Secret House",spent=10,sold=9,silver=4}}}
  local copied
  v.copy_text_callback=function(s) copied=s;return true end
  p.huntHistory.click()
  local click
  for _,r in ipairs(p.cells) do if text(r[1])=="Copy report" then click=r[1].click end end
  assert(click);click()
  assert(copied:find("5 kills") and copied:find("Net 3 sp") and not copied:find("Secret"))
  p.huntCurrent.click();copied=nil;click();eq(copied,nil)
end)

test("Stances opens on Combat and Skills with time, mixed uses and no rate for mixed readings",function()
  local v,p,d=fixture("combat")
  local st=require("stance_insights")
  local run={};st.open(run)
  local s=run.stances;s.current="Careful"
  st.event(s,{seconds=1800,hits=3,misses=1,takenHits=1,takenMisses=3})
  st.use(s,"session",{epoch=0},"First Aid",8)
  st.use(s,"session",{epoch=-1},"Clawing",2)
  d.stances=st.report(s)
  v:renderCharacterInsights(true)
  local function click(label)
    local i=checkRow(p,label,"Current","Careful")
    p.cells[i][1].click()
  end
  click("Stances");checkRow(p,"Careful","75.0%","25.0%")
  checkRow(p,"Hits","3","1")
  click("‹ Back");checkRow(p,"Hits","6","2")
  p.skills.click();click("Stances");checkRow(p,"First Aid","8","16.0")
  checkRow(p,"Clawing","2","—")
  p.interval.click();eq(p.stancePage,"skills")
  p.combat.click();eq(p.stancePage,nil)
  p.skills.click();eq(p.stancePage,nil)
end)

test("shield breakdown uses weighted contacts across levels and stances with a no-sample state",function()
  local v,p,d=fixture("combat")
  local values={aid={},turn={},hands={},targets={},shield={
    ["Normal 7"]={hits=3,full=1,partial=1},["Careful 7"]={hits=1,full=0,partial=0},
    ["Careful 9"]={hits=6,full=1,partial=2},["Unknown ?"]={hits=2,full=1,partial=0}}}
  d.outcomes={levels={shield=9},session=values,lifetime=values,interval={aid={},turn={},hands={},targets={}}}
  v:layoutCharacterInsights({window_width=1100,window_height=800})
  v:renderCharacterInsights(true)
  local i=checkRow(p,"Shield blocks","6 / 12","50.0%")
  p.cells[i][1].click();eq(p.metric,"shield")
  checkRow(p,"Full / partial blocks","3","3")
  checkRow(p,"Block rate","50.0%","50.0%")
  checkRow(p,"Shield blocks","2","3")
  checkRow(p,"Total hits","4","6",i+6)
  checkRow(p,"Careful","3 / 7","42.9%")
  checkRow(p,"Level 7 · Normal","2 / 3","66.7%")
  checkRow(p,"Level 7 · Careful","0 / 1","0.0%")
  checkRow(p,"Unknown level","1 / 2","50.0%")
  p.interval.click();checkRow(p,"‹ Back · Shield blocks","0 / 0","—")
  p.lifetime.click();checkRow(p,"‹ Back · Shield blocks","6 / 12","50.0%")
  p.cells[i][1].click();eq(p.metric,nil)
end)

test("Disarming shows per-level results and separate unarmed and opponent counts",function()
  local v,p,d=fixture("combat")
  local s={attempts=64,success=23,fails=35,unarmed=4}
  d.outcomes={levels={disarm=4},session={disarm={[4]=s},opponents={
    ["practice target"]={attempts=58,success=23,fails=35}}}}
  v:renderCharacterInsights(true)
  local i=checkRow(p,"Disarming · level 4","64","39.7%")
  p.cells[i][1].click()
  checkRow(p,"Already unarmed","4","");checkRow(p,"Unconfirmed","2","")
  checkRow(p,"Success per attempt","35.9%","")
  checkRow(p,"practice target","23/58","39.7%")
end)

test("Combat hides Lay Hands details, comparisons and estimated HP without hiding First Aid",function()
  local v,p,d=fixture("combat",true)
  local function noHands()
    for _,row in ipairs(p.cells) do
      for _,cell in ipairs(row) do
        if cell.visible then
          local value=text(cell):lower()
          assert(not value:find("hands") and not value:find("channeling"),value)
          assert(not cell.insights_action or cell.insights_action.key~="hands")
        end
      end
    end
  end
  local levels={aid={},hands={},targets={},turn={},disarm={}}
  d.outcomes={levels={aid=3,hands=5},session=levels,interval=levels,lifetime=levels}
  d.recent_heals={hands={before=101,after=122},parts={session={head={aid=0,hands=3}}}}
  local stats=d.practice.session
  stats.handsWounds,stats.aidWounds,stats.handsSuccess=3,1,1
  v:renderCharacterInsights(true)
  checkRow(p,"Self healing","First Aid","Lay Hands")
  local i=checkRow(p,"Channeling (lay hands) · level 5","0","—")
  p.cells[i][1].click();eq(p.metric,"hands")
  d.showLayHands=false
  v:renderCharacterInsights(true)
  eq(p.metric,nil);noHands()
  checkRow(p,"Self healing","First Aid","")
  checkRow(p,"Wounds mended","1","")
  p.interval.click();noHands()
  p.lifetime.click();noHands()
  d.journal={session={efficiency={all={}},match={}}}
  p.metric="efficiency";p.scope="session"
  v:renderCharacterInsights(true);noHands()
  checkRow(p,"First Aid HP / RT s","0","—")
  d.showLayHands=true;v:renderCharacterInsights(true)
  checkRow(p,"Lay Hands HP / RT s","0","—")
end)

test("Active hunts, saved hunts and copied reports respect the current character class",function()
  local v,p,d=fixture("hunting")
  local h={seconds=1800,finished=300,aidSuccess=2,handsSuccess=3,
    locations={{room=42,kills=1,dealt=10,taken=3,gross=6,spent=1,aid=2,hands=3}}}
  d.hunt=h;d.hunt_history={entries={h}}
  v:renderCharacterInsights(true)
  checkRow(p,"First Aid successes","2","4.0")
  local function firstAidOnly()
    for _,row in ipairs(p.cells) do
      if row[1].visible then assert(not text(row[1]):lower():find("hands")) end
    end
  end
  firstAidOnly()
  p.huntHistory.click();firstAidOnly()
  local summary=require("hunt_history").summary
  assert(summary(h,false):find("First Aid 2") and not summary(h,false):find("Lay Hands"))
  assert(summary(h,true):find("Lay Hands 3"))
  d.showLayHands=true;v:renderCharacterInsights(true)
  checkRow(p,"Heals · aid / hands","2","3")
end)
