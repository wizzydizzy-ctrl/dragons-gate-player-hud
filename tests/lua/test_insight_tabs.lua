local View=require("view")

-- Only the widgets are doubles. Use the HUD's panel, text escaping and placement.
local Widget={}
function Widget:new(_,parent) return setmetatable({parent=parent},{__index=Widget}) end
function Widget:setClickCallback(fn) self.click=fn end
function Widget:setStyleSheet(style) self.style=style end
function Widget:echo(html) self.html=html end
function Widget:show() self.visible=true end
function Widget:hide() self.visible=false end
function Widget:move(x,y) self.x,self.y=x,y end
function Widget:resize(w,h) self.width,self.height=w,h end

local function fixture()
  local data={active=true,enabled=true,practice={
    session={seconds=1800,hits=6,misses=2,damage=42,damagingHits=4,fumbles=3,
      takenHits=2,takenMisses=3,takenDamage=19,takenAmounts=1,
      uses={["Shield Use"]=9,["First Aid"]=2,Clawing=2,Biting=0}},
    lifetime={seconds=7200,hits=15,uses={["First Aid"]=25}},
    interval={seconds=60,hits=1,uses={["First Aid"]=1}}
  }}
  local v=setmetatable({root={},character_insights_visible=true,character_page="combat",
    layout={window_width=360,window_height=300},
    geyser={Container=Widget,ScrollBox=Widget,Label=Widget},
    settings={theme={text="white",accent="gold",panel="black",jade="green",border="grey"}}},View)
  v.resets=0
  v.options_action_callback=function(action)
    if action=="character_insights" then return data end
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
local function checkRow(p,name,a,b)
  for i,row in ipairs(p.cells) do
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

test("Practice controls and scrolling rows fit narrow and wide panels",function()
  local v,p=fixture()
  for _,size in ipairs({{320,240},{360,300},{900,650}}) do
    v:layoutCharacterInsights({window_width=size[1],window_height=size[2]})
    local controls={p.summary,p.gains,p.ready,p.shopping,p.combat,p.skills,
      p.session,p.lifetime,p.interval,p.restart,p.list,p.note,p.history}
    for i,a in ipairs(controls) do
      assert(a.visible and a.x>=0 and a.y>=0 and a.x+a.width<=p.width and a.y+a.height<=p.height)
      for j=1,i-1 do
        local b=controls[j]
        assert(a.x+a.width<=b.x or b.x+b.width<=a.x or a.y+a.height<=b.y or b.y+b.height<=a.y)
      end
    end
    assert(p.list.height>=56)
  end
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
