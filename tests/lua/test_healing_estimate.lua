local Insights=require("character_insights")
local tend="You tend your wounds."
local better="You feel a little better."
local prayer="You place your hands upon your chest and pray for a moment."
local channel="You feel the healing power of your deity channel through you!"
local success="You suddenly feel better."
local hit="Your left arm takes 3 points of slash damage!"

local function fixture()
  local f={t=100}
  local h=Insights.new({fs={},clock=function()return f.t end})
  h:start("Tester")
  f.h=h
  function f:wait(dt) self.t=self.t+dt;h:tickHealing() end
  function f:hp(n,max) h:onVitals({hp=n,hp_max=max or 213}) end
  function f:line(...) for _,line in ipairs({...}) do h:onLine(line) end end
  function f:aid() self:line(tend,"q c","treat Tester",better) end
  function f:hands() self:line(prayer,"healself","sit","q c","lay hands on tester",channel,success) end
  function f:stats() return h:snapshot().practice.session end
  return f
end

test("fresh GMCP samples settle once, accept repeated vitals and keep min, max and sum",function()
  local f=fixture()
  f:hp("100","213")
  for _,n in ipairs({109,115,127}) do
    f:aid()
    f:wait(1.77)
    f:hp(n);f:hp(n)
    f:wait(1)
  end
  for _,s in ipairs({f:stats(),f.h:snapshot().practice.interval}) do
    eq(s.aidSamples,3);eq(s.aidTotal,27);eq(s.aidMin,6);eq(s.aidMax,12)
    eq(s.aidSuccess,3);eq(s.handsSamples,0);eq(s.healingReceived,0)
  end
  f:wait(20);eq(f:stats().aidSamples,3)
end)

test("Lay Hands accepts HP between prayer and success, counts each wound once",function()
  local f=fixture()
  f:hp(123); f:line(prayer,"healself","sit","q c","stand",channel)
  f:wait(.1);f:hp(142);f:line(success,"A slash across your torso is healed.",
    "A slash across your right leg is healed.","[6 sec. delay]","A slash across your head is healed.")
  eq(f:stats().handsSamples,0); f:wait(3)
  local s=f:stats()
  eq(s.handsAttempts,1); eq(s.handsSuccess,1); eq(s.restored,0); eq(s.handsWounds,2)
  eq(s.handsSamples,1);eq(s.handsTotal,19);eq(s.handsMin,19);eq(s.handsMax,19)
  f:hp(142); f:aid();f:line("The slash across your head is healed.","The burn on your right leg is healed.")
  f:hp(152);f:wait(3);eq(f:stats().aidWounds,2);eq(f:stats().aidTotal,10)
end)

test("full health, capped gains and wound-only results never depress uncapped estimates",function()
  for _,k in ipairs({"hands","aid"}) do
    local f=fixture()
    f:hp(210);f[k](f);f:line(" ** You are fully healed.");f:hp(213);f:wait(3)
    f[k](f);f:line("The slash across your head is healed.");f:hp(213);f:wait(3)
    local s=f:stats()
    eq(s[k.."Success"],2);eq(s[k.."Samples"],0);eq(s[k.."Min"],0)
    eq(s[k.."Capped"],1);eq(s[k.."CappedHP"],3);eq(s[k.."Wounds"],1)
  end
end)

test("damage, intervening restores, multiple HP changes and overlapping heals disqualify a gain",function()
  for _,interrupt in ipairs({
    function(f) f:line(hit) end, function(f) f:line("You take 3 points of burn damage!") end,
    function(f) f:hp(99) end, function(f) f:hp(113) end,
    function(f) f:line("You are healed for 10 HP.") end, function(f) f:hands() end,
    function(f) f:line("You are granted restored health and vitality!") end,
    function(f) f:hp(110,214) end, function(f) f.h:onVitals(nil) end,
    function(f) f:hp(0) end, function(f) f:hp(214) end, function(f) f:hp("bad") end,
  }) do
    local f=fixture();f:hp(100);f:aid();f:hp(110);f:wait(.5);interrupt(f)
    f:wait(3);local s=f:stats()
    eq(s.aidSuccess,1);eq(s.aidSamples,0);eq(s.handsSamples,0)
  end
end)

test("stale, missing, unpaired, late and backwards-clock HP samples are not measured",function()
  for _,setup in ipairs({
    function() end, function(f) f:hp(100);f:wait(11) end,
    function(f) f:hp(97);f:hp(100) end, function(f) f:hp(100);f:line(hit) end,
    function(f) f:hp(100);f:wait(-5) end,
  }) do
    local f=fixture();setup(f);f:aid();f:hp(110);f:wait(3)
    eq(f:stats().aidSamples,0);eq(f:stats().aidSuccess,1)
  end
  local f=fixture(); f:hp(100);f:aid();f:wait(3);f:hp(120);f:wait(4)
  f:hp(130);f:line(better,success);f:wait(4)
  eq(f:stats().aidSamples,0);eq(f:stats().handsSamples,0)
end)

test("failure and third-party prayer never credit a personal heal",function()
  local f=fixture()
  f:hp(100)
  f:line(tend,"More bandages down the drain...",prayer,channel,"Nothing happens.")
  f.h:onOutgoing("lay hands on other")
  f:line("You kneel briefly and place your hands upon Other.",channel,
    "Other does not require healing.","Target is not injured.")
  f.h:onOutgoing("LaY Hands on Test")
  f:line("Target is not injured.")
  f:hp(110);f:wait(3)
  local s=f:stats()
  eq(s.handsAttempts,2);eq(s.handsFailures,2);eq(s.handsSuccess,0)
  eq(s.restored,0);eq(s.aidFailures,1);eq(s.aidSamples,0);eq(s.handsSamples,0)
end)

test("insight reset and character switches discard transient observations",function()
  local f=fixture();f:hp(100);f:aid();f:hp(110);f:wait(3)
  f:aid();f.h:restartPractice();f:hp(119);f:wait(3)
  eq(f.h:snapshot().practice.interval.aidSamples,0);eq(f:stats().aidTotal,10)
  f:hands();f.h:stop();f.h:start("Someone");f:hp(140);f:wait(3)
  eq(f:stats().handsSamples,0);eq(f:stats().aidSamples,0)
end)

test("a heal that coincides with recurring HP recovery cannot inflate the maximum",function()
  local f=fixture(); f:hp(192)
  -- Observed recovery intervals, with two intervening attacks.
  f:wait(15.677);f:hp(195);f:wait(59.978);f:hp(198)
  f:wait(32.93);f:hp(195);f:wait(27.308);f:hp(198)
  f:wait(58);f:hp(198);f:aid();f:wait(2.131);f:hp(211);f:wait(3)
  eq(f:stats().aidSamples,0);eq(f:stats().aidSuccess,1)
  f:wait(15);f:hp(180);f:wait(4);f:aid();f:hp(193);f:wait(3)
  eq(f:stats().aidSamples,1);eq(f:stats().aidMax,13)
end)

test("recovery timing adapts to a different cadence and expires",function()
  local f=fixture();f:hp(50)
  for _,hp in ipairs({55,60,65}) do f:wait(30); f:hp(hp) end
  f:wait(29);f:hp(65);f:hands();f:wait(1);f:hp(80);f:wait(3)
  eq(f:stats().handsSuccess,1);eq(f:stats().handsSamples,0)
  f:wait(57);f:hp(80);f:hands();f:hp(95);f:wait(3)
  eq(f:stats().handsSamples,1)
end)

test("a matched new injury immediately before self Lay Hands creates a fresh GMCP baseline in either order",function()
  for _,first in ipairs({false,true}) do
    local f=fixture();f:hp(100)
    if first then f:hp(97) end
    f:line("The dark hound bites at you!","The attack is a good blow to the left arm.",hit)
    if not first then f:hp(97) end
    f:wait(.3);f:hands()
    f:line("A puncture wound in your torso is healed.","A slash across your left leg is healed.")
    f:hp(115);f:wait(3)
    local p=f:stats();eq(p.handsSamples,1);eq(p.handsWounds,2);eq(p.handsTotal,18)
    local recent=f.h:snapshot().recent_heals.hands
    eq(recent.before,97);eq(recent.after,115);eq(recent.capped,false)
    f.h:restartPractice();eq(f.h:snapshot().recent_heals.hands,nil)
  end
end)

test("a mismatched or stale injury never bypasses the post-damage guard",function()
  for _,arg in ipairs({{96,.1},{97,1.2}}) do
    local f=fixture();f:hp(100);f:line(hit);f:wait(arg[2]);f:hp(arg[1]);f:hands();f:hp(108);f:wait(3)
    eq(f:stats().handsSamples,0);eq(f:stats().handsSuccess,1)
  end
end)

test("a self command can correlate GMCP just ahead of the game text without crediting a mere command",function()
  for _,kind in ipairs({"aid","hands"}) do
    local f=fixture();f:hp(100)
    f.h:onOutgoing(kind=="aid" and "treat Tester" or "lay hands on Tester")
    f:wait(.2);f:hp(112);f:wait(.1)
    f[kind](f);f:wait(3)
    eq(f:stats()[kind.."Samples"],1);eq(f:stats()[kind.."Total"],12)
    eq(f.h:snapshot().recent_heals[kind].before,100)
    eq(f.h:snapshot().recent_heals[kind].after,112)
  end
  for _,case in ipairs({"other","late","no opener","wrong opener","damage","no result","no request","two gains"}) do
    local f=fixture();f:hp(100)
    if case~="no request" then f.h:onOutgoing("lay hands on "..(case=="other" and "Someone" or "Tester")) end
    f:wait(.1);f:hp(112)
    if case=="two gains" then f:hp(114) end
    if case=="damage" then f:line(hit) end
    if case=="late" then f:wait(.5) end
    if case=="wrong opener" then f:aid()
    elseif case=="no result" then f:line(prayer)
    elseif case~="no opener" then f:hands() end
    f:wait(5)
    eq(f:stats().handsSamples,0);eq(f:stats().aidSamples,0)
  end
end)

test("unmeasured healing shows a reason in memory with no invented amount",function()
  local f=fixture()
  local function why() return f.h:snapshot().recent_heals.hands.note end
  f:hands();eq(why(),"No vitals")
  f:hp(90);f:wait(12);f:hands();eq(why(),"Old HP")
  f:wait(3);f:hp(90);f:hands();f:wait(3);eq(why(),"No HP gain")
  f:hp(90);f:hands();f:line(hit);eq(why(),"Damage")
  eq(f:stats().handsSamples,0);eq(f:stats().handsSuccess,4)
end)

test("send snapshots are immutable and self-specific for both HP packet orders",function()
  for _,kind in ipairs({"aid","hands"}) do
    for _,early in ipairs({false,true}) do
      local f=fixture()
      local data={Char={Status={name="Tester Example"},Vitals={hp="100",hp_max="213"}}}
      f.h.adapter={getGMCP=function() return data end}
      f:hp(100); f:wait(9.9)
      f.h:onOutgoing(kind=="aid" and " TREAT  me " or "Lay hands ON Tester")
      data.Char.Vitals.hp=114
      f:wait(.2)
      if early then f:hp(114) end
      f[kind](f)
      if not early then f:hp(114) end
      f:wait(3)
      eq(f:stats()[kind.."Total"],14);eq(f:stats()[kind.."Samples"],1)
      local last=f.h:snapshot().recent_heals[kind]
      eq(last.before,100);eq(last.after,114)
    end
  end
end)

test("missing or stale at send, conflicting cache, damage or overlap cannot be rebased at opener",function()
  for _,case in ipairs({"absent","stale","other","mixed","max","overlap","damage","late","cache only","wrong kind"}) do
    local f=fixture()
    if case~="absent" then f:hp(100) end
    if case=="stale" then f:wait(11) end
    local data={Char={Status={name=case=="other" and "Else" or "Tester"},
      Vitals={hp=case=="mixed" and 92 or 100,hp_max=case=="max" and 220 or 213}}}
    f.h.adapter={getGMCP=function() return data end}
    f.h:onOutgoing(case=="wrong kind" and "lay hands on Tester" or "treat Tester")
    if case=="overlap" then f.h:onOutgoing("treat Tester") end
    if case=="late" then f:wait(4) end
    if case=="damage" then f:line(hit);f:hp(97) else f:hp(100) end
    f:aid()
    data.Char.Vitals.hp=112
    if case~="cache only" then f:hp(112) end
    f:wait(3)
    eq(f:stats().aidSuccess,1); eq(f:stats().aidSamples,0,case)
  end
end)

test("healself echoes keep aid outcomes and contradictory HP feedback vetoes an estimate",function()
  local f=fixture()
  f:hp(100);f.h:onOutgoing("treat Tester")
  f:line(tend,"healself","q c","treat Tester",better)
  f:hp(112);f:line(" ** Current hit points: 112 out of 213");f:wait(3)
  f:line(tend,"healself","More bandages down the drain...")
  f:wait(4);f:line(tend,"healself",better," ** You are fully healed.");f:hp(124);f:wait(3)
  f:aid();f:line(" ** Current hit points: 130 out of 213");f:hp(136);f:wait(3)
  local s=f:stats()
  eq(s.aidSuccess,3);eq(s.aidFailures,1);eq(s.aidSamples,1);eq(s.aidTotal,12)
end)

test("a channeled prayer with wound repairs alone is a success without a measured gain",function()
  local f=fixture()
  f:hp(100);f.h:onOutgoing("lay hands on self")
  f:line(prayer,"healself",channel,"A slash across your left leg is healed.",
    "A slash across your head is healed.","A slash across your left arm is healed.","[5 sec. delay]")
  f:hp(102);f:wait(3)
  eq(f:stats().handsWounds,3);eq(f:stats().handsSuccess,1);eq(f:stats().handsSamples,0)
  f:line(prayer,"A slash across your head is healed.")
  eq(f:stats().handsSuccess,1)
end)
