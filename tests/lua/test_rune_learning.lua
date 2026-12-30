local Learning=require("rune_learning")
local function setup()
  local status={name="Tester",class="RuneMage"}
  local hud={adapter={clock=200},character_entry_started=true,insight_identity="Tester"}
  function hud.adapter:getGMCP() return {Char={Status=status}} end
  function hud.adapter:epoch() return self.clock end
  function hud.adapter:reportQuickAction(message) self.warning=message end
  local store={writes=0,byKey={}}
  function store:load(name,class)
    if not self.failLoad then return self.byKey[name..":"..class] or {} end
  end
  function store:save(name,class,values)
    if self.failSave then return end
    self.byKey[name..":"..class]=values; self.writes=self.writes+1; return true
  end
  return Learning.new(hud,store),store,hud,status
end
local function sample(n) return {items={{name="War",remaining=n},{name="Force",remaining=199}}} end
test("maxima survive login and stay separate by class and character even on the same profile",function()
  local h,store,hud,status=setup()
  h:confirmed("war",h:context())
  assert(h:observe(h:take(),sample(65)))
  h=Learning.new(hud,store)
  eq(h:limits().war,65);eq(h:limits().force,nil)
  status.class="Fighter";eq(h:limits().war,nil)
  h:confirmed("war",h:context());assert(h:observe(h:take(),sample(100)))
  status.name="Other";eq(h:limits(),nil)
  hud.insight_identity="Other";eq(h:limits().war,nil)
  status.name="Tester";hud.insight_identity="Tester";eq(h:limits().war,100)
  status.class="runemage";eq(h:limits().war,65)
  status.class="Unknown";eq(h:limits(),nil)
  status.class=nil;eq(h:limits(),nil)
end)
test("caps require a matching implant confirmation with no intervening cast or session change",function()
  local l,store,hud,status=setup()
  local success="The war rune has been implanted as requested."
  l:implantReceipt(success);eq(l:take(),nil)
  l:outgoing("shop implant force");l:implantReceipt(success);eq(l:take(),nil)
  l:outgoing("SHOP IMPLANT War");l:implantReceipt(success)
  local check=assert(l:take());eq(l:take(),nil)
  l:outgoing("cast war");l:observe(check,sample(63))
  l:outgoing("shop implant war");hud.adapter.clock=231;l:implantReceipt(success);eq(l:take(),nil)
  l:outgoing("shop implant war");l:implantReceipt(success);hud.adapter.clock=250;eq(l:take(),nil)
  local before=l:context();l:reset();l:confirmed("war",before);eq(l:take(),nil)
  l:confirmed("war",l:context());check=l:take();status.class="Fighter"
  l:observe(check,sample(65));eq(store.writes,0)
end)
test("renewals never infer missing, zero or unsafe maxima and never replace a verified file after failed writes",function()
  local l,store,hud=setup()
  local function renew(n)
    l:confirmed("war",l:context())
    l:observe(l:take(),sample(n))
  end
  renew(nil);renew(0);renew(1000000);renew(0.5);eq(store.writes,0)
  renew(65);renew(65);eq(store.writes,1)
  store.failSave=true;renew(100)
  eq(l:limits().war,nil);assert(hud.adapter.warning)
  eq(store.byKey["tester:runemage"].war,65)
  l:reset();eq(l:limits().war,nil)
  store.failSave=nil;store.failLoad=true;l:reset();renew(100)
  eq(store.writes,1);eq(l:limits(),nil)
end)

test("classless Dragons learn per-character maxima without accepting unrelated missing classes",function()
  local l,store,hud,status=setup()
  status.race="Dragon";status.class="None"
  local check=assert(l:context());eq(check.owner,"tester:dragon")
  l:confirmed("war",check)
  assert(l:observe(l:take(),sample(100)))
  l=Learning.new(hud,store)
  for _,class in ipairs({"","None","-", "Unknown","Dragon"}) do
    status.class=class;eq(l:limits().war,100)
  end
  status.class=nil;status.race="DRAGON";eq(l:limits().war,100)
  status.name="Other";eq(l:limits(),nil)
  hud.insight_identity="Other";eq(l:limits().war,nil)
  status.name="Tester";hud.insight_identity="Tester"
  status.race="Leuian";eq(l:limits(),nil)
  status.race="Dragon";status.class="RuneMage";eq(l:limits().war,nil)
  status.class=nil;hud.character_entry_started=false;eq(l:limits(),nil)
  eq(store.writes,1)
end)
