local Pins=require("list_pins")
local function setup()
  local store={count=0}
  function store:load(owner)
    self.count=self.count+1
    if owner=="failure" then return nil,"Cannot read file" end
    return {runes={war=true},spells={["old spell"]=true}}
  end
  function store:toggle(owner,kind,name)
    self.last={owner,kind,name}
    if kind=="runes" then return nil,"Cannot save file" end
    return true
  end
  local smart={}
  function smart:pins(owner) return {["Sharp Weapons"]=true} end
  function smart:pin(owner,name) self.last={owner,name};return true end
  local h={character_entry_started=true,insight_identity="Tester",insights={run={key="tester"},smart=smart},
    collector={snapshot={skills={items={{name="Dodging"},{name="Biting"},{name="Sharps"}}},
      runes={items={{name="Aegis"},{name="War"},{name="war"}}}}},
    spells={items={{name="Force fist"}}}}
  return Pins.new(h,store),h,store
end
test("pinned lists share skill names, deduplicate, and allow forgetting missing spells",function()
  local p,h,s=setup()
  local r=assert(p:report());eq(r.owner,"tester");eq(r.character,"Tester")
  eq(r.skills[1].name,"Sharp Weapons");eq(r.skills[1].pinned,true)
  eq(r.skills[3].disabled,true);eq(r.skills[3].name,"Dodging")
  eq(#r.runes,2);eq(r.runes[1].name,"War");eq(r.spells[1].name,"old spell")
  eq(p:toggle("skills",{name="Dodging",owner="tester"}),nil)
  eq(p:toggle("spells",{name="Other",owner="tester"}),nil)
  eq(p:toggle("runes",{name="Aegis",owner="tester"}),nil)
  eq(p:get().runes.aegis,nil);eq(s.count,1)
  assert(p:toggle("spells",{name="old spell",owner="tester"}));eq(s.last[3],"old spell")
  assert(p:toggle("skills",{name="Biting",owner="tester"}));eq(h.insights.smart.last[2],"Biting")
end)
test("pinned lists reject stale clicks, unresolved owners and damaged files",function()
  local p,h,s=setup()
  local owner=p:report().owner
  h.insight_identity="Failure";eq(p:get(),nil)
  h.insights.run.key="failure"
  eq(p:toggle("runes",{name="Aegis",owner=owner}),nil)
  local ok,err=p:toggle("runes",{name="Aegis",owner="failure"})
  eq(ok,nil);eq(err,"Cannot read file");eq(s.last,nil)
  h.character_entry_started=false;eq(p:report(),nil)
end)
