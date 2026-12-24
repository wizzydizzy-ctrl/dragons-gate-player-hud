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
