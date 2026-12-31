local Quiet=require("quiet_refresh")
local Settings=require("settings")
local function reports(mode,period)
  local h={started=true,character_entry_started=true,settings={display={refresh_profile=mode,auto_refresh_seconds=period}},
    collector={snapshot={},lookupPending=function()return false end},
    spells={},tactical={},clock=0,sent={},visible={}}
  h.adapter={epoch=function()return h.clock end,
    sendRefreshCommand=function(_,cmd)h.sent[#h.sent+1]=cmd;return true end,
    sendCommand=function(_,cmd)h.visible[#h.visible+1]=cmd;return true end}
  return Quiet.new(h),h
end
test("all five schedules keep the base interval, and login and button reads request every section",function()
  local name="Normal"
  for _,count in ipairs({660,340,398,150,132}) do
    local q,h=reports(name,60)
    for i=1,60 do
      h.clock=i*60
      q:request(false,false,true)
      if q.active then
        for k in pairs(q.active.wanted) do q.updated[k]=h.clock end
        q.active=nil
      end
    end
    eq(#h.sent,count);eq(#h.visible,0)
    h.settings.display.auto_refresh_sections={inventory=false}
    h.settings.display.auto_refresh_seconds=0
    assert(not q:request(false,false,true))
    assert(q:request(false,true));eq(#h.sent,count+11);eq(#h.visible,0)
    q.active=nil
    assert(q:request(true,false));eq(#h.sent,count+22);eq(h.visible[1],"who all")
    eq(Settings.cadence(name,"skill",240),240)
    name=Settings.nextProfile(name)
  end
  eq(name,"Normal");eq(Settings.profile("bogus"),"Normal")
end)
test("refresh indicators request only the selected section without enabling automatic traffic",function()
  for tab,cmd in pairs({skills="skills",runes="info magick",inventory="inventory",tactical="tac",spells="info runespells"}) do
    local q,h=reports("Practice",0)
    eq(q:indicators()[tab].state,"Unknown")
    assert(q:single(tab));eq(#h.sent,1);eq(h.sent[1],cmd)
    eq(q:indicators()[tab].state,"Checking")
    assert(not q:single(tab))
    local key=next(q.active.wanted)
    q:finish(q.active,false)
    eq(q:indicators()[tab].state,"Failed")
    eq(q.due,nil);eq(next(q.pending),nil)
    h.clock=100
    if tab=="tactical" then h.tactical.recorded=100
    else
      local result={items={}}
      h.spells.items={};h.collector.snapshot.runes=result
      q:recordManual(tab,result)
    end
    eq(q:indicators()[tab].state,"Fresh")
    h.clock=420;eq(q:indicators()[tab].state,"Stale")
    q:onOutgoing(cmd)
    assert(not q:single(tab))
    eq(#h.sent,1);eq(#h.visible,0)
  end
end)
test("practice mode respects disabled sections and interactive commands retain their output",function()
  local q,h=reports("Practice",60)
  h.settings.display.auto_refresh_sections={inventory=false}
  h.clock=60;assert(q:request(false,false,true))
  eq(q.active.wanted.inventory,nil)
  q:onOutgoing("skills")
  assert(q.active.visible.skill)
  assert(not q:onLine("Skill                     Remain Level"))
  eq(q:indicators().inventory.state,"Unknown")
end)
