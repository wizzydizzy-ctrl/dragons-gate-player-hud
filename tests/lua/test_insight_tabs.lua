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

local function fixture(page)
  local data={active=true,enabled=true,name="Dace",session=Storage.empty(),lifetime=Storage.empty(),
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
  v.options_action_callback=function(action,command)
    if action=="character_insights" then return data end
    if action=="shopping" then eq(command,"reset"); return true end
    if action=="hunt" then
      v.huntCommands[#v.huntCommands+1]=command
      if v.failure then return nil,v.failure end
      local hunt=data.hunt or {}
      if command=="reset" then data.hunt={running=hunt.running}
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

test("All seven tabs leave space for scrolling and show only their own controls",function()
  local v,p,data=fixture()
  data.hunt={inferred=1,kills=1,practiceTargets=2,targets={wolf=1}}
  local pages={"summary","gains","ready","shopping","combat","skills","hunting"}
  local groups={
    shopping={"newer","older","preview","finish","bags","weaves","remember","forget"},
    practice={"session","lifetime","interval","restart"},
    hunting={"huntToggle","huntTime","huntReset"}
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
      eq(p.history.visible,page~="hunting")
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

test("Hunting starts off without history and resumes the paused hunt independently of practice",function()
  local v,p,data=fixture("hunting")
  eq(text(p.hunting),"HUNTING")
  eq(text(p.huntToggle),"HUNT OFF")
  eq(text(p.huntTime),"0h 00m 00s")
  eq(p.history.visible,false)
  assert(text(p.note):find("One hunt per character session") and text(p.note):find("No history"))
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
  assert(text(p.note):find("No history"))
  eq(table.concat(v.huntCommands,","),"on,reset,on")
end)

test("Hunt totals count bag coins and estimated kills once, excluding practice targets",function()
  local v,p,data=fixture()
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

test("Combat separates confirmed outcomes, clean self heals, capped gains and reported HP",function()
  local v,p,data=fixture()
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
  checkRow(p,"Capped at full HP","2","1",heals)
  checkRow(p,"Capped HP gained","7","3",heals)
  checkRow(p,"Est. total HP","32","36",heals)
  checkRow(p,"Est. HP/hour","128.0","144.0",heals)
  local clean=checkRow(p,"Clean gains only","First Aid","Lay Hands",heals)
  checkRow(p,"Isolated samples","3","2",clean)
  checkRow(p,"Est. min HP","5","14",clean)
  checkRow(p,"Est. avg HP","8.3","16.5",clean)
  checkRow(p,"Est. max HP","12","19",clean)
  local reported=checkRow(p,"Healing","Done","Received")
  checkRow(p,"Reported HP","51","65",reported)
end)

test("Combat shows dashes for missing measurements and clocks across scopes and restart",function()
  local v,p,data=fixture()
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
  checkRow(p,"Est. avg HP","—","9.0")
  checkRow(p,"Est. max HP","—","9")
  checkRow(p,"Est. total HP","4","9")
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
  checkRow(p,"Est. total HP","4","9")
end)

test("Combat keeps healing and later damage rows in the scroll box as results change",function()
  local v,p,data=fixture()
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
