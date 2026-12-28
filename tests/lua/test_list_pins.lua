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
  eq(#r.runes,2);eq(r.runes[1].name,"War");eq(r.spells[2].name,"old spell");eq(r.spells[2].missing,true)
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


local Order=require("list_order")
local function ordered(names)
  local rows={}
  for i,name in ipairs(names) do rows[i]={name=name,remaining=i} end
  return rows
end
local function list(rows)
  local names={}
  for _,v in ipairs(rows) do names[#names+1]=v.name end
  return table.concat(names,",")
end

test("positions work independently within pins and automatic rows and round trip every move",function()
  local original=ordered({"one","two","three","four","five","six","seven","eight","nine"})
  local pins={two=true,five=true,eight=true}
  local layout=Order.defaults().runes
  local function sorted()
    local result=Order.sorted("runes",original,pins,layout)
    local view={}
    for i,row in ipairs(result) do view[i]={key=row.name,pinned=pins[row.name]} end
    return result,view
  end
  eq(list(sorted()),"two,five,eight,one,three,four,six,seven,nine")
  for pass=1,3 do
    for i=1,9 do for j=1,9 do
      local desired,view=sorted()
      local updated=Order.edit(layout,view,{op="move",key=view[i].key,target=view[j].key})
      if view[i].pinned~=view[j].pinned then eq(updated,nil)
      else
        layout=assert(updated)
        table.insert(desired,j,table.remove(desired,i))
        eq(list(sorted()),list(desired))
      end
    end end
  end
  local frozen,view=sorted()
  layout=assert(Order.edit(layout,view,{op="freeze"}))
  layout.sort=Order.rules();layout.sort.primary="remaining";layout.sort.direction="desc"
  eq(list(sorted()),list(frozen))
  layout=assert(Order.edit(layout,view,{op="reset"}))
  eq(list(sorted()),"eight,five,two,nine,seven,six,four,three,one")
  eq(list(original),"one,two,three,four,five,six,seven,eight,nine")
end)

test("one fixed position leaves changing counts automatic and never invents a missing entry",function()
  local layout={top={},slots={war=2},sort=Order.rules()}
  layout.sort.primary="remaining"
  local rows=ordered({"war","force","vigor","metal"})
  eq(list(Order.sorted("runes",rows,{},layout)),"force,war,vigor,metal")
  rows[4].remaining=0
  eq(list(Order.sorted("runes",rows,{},layout)),"metal,war,force,vigor")
  eq(list(Order.sorted("runes",{rows[2],rows[3]},nil,layout)),"force,vigor")
  local freed=assert(Order.edit(layout,{{key="war"}},{op="auto",key="war"}))
  eq(list(Order.sorted("runes",rows,nil,freed)),"metal,war,force,vigor")
  rows[1].remaining=99
  eq(list(Order.sorted("runes",rows,nil,freed)),"metal,force,vigor,war")
end)

test("list changes reject stale character clicks and failed saves leave the original order",function()
  local p,h=setup()
  local saved=Order.defaults()
  p.orderStore={load=function() return saved end,save=function(_,owner,kind,layout)
    if h.fail then return nil,"Cannot save" end
    saved[kind]=layout;return saved
  end}
  h.collector.snapshot.skills.items={{name="Biting",level=5},{name="Sharps",level=3},{name="First Aid",level=1}}
  local a={owner="tester",op="move",key="first aid",target="biting"}
  assert(p:change("skills",a))
  eq(list(p:report().skills),"Sharp Weapons,First Aid,Biting")
  a.owner="other";eq(p:change("skills",a),nil)
  h.fail=true;eq(p:change("skills",{op="reset",owner="tester"}),nil)
  eq(list(p:report().skills),"Sharp Weapons,First Aid,Biting")
  eq(p:change("runes",{op="sort",field="primary",value="level",owner="tester"}),nil)
end)
