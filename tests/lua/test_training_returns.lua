local Returns=require("training_returns")
local Server=require("server_time")
local notice="There you are given advanced instruction in the Shield Use skill until your return."
local wait="It will take about 2 hrs, 30 mins (real-time) to complete your training..."
local deadline="As this character is out-of-play until Sun Dec 27 17:55:10 2026 PST, you are being returned to the menu so you can select another..."
local function fixture(bytes)
  local f={data=bytes or false,at=Server.parseTimestamp("Sun Dec 27 15:25:10 2026 PST")}
  function f:readData(key) eq(key,"training-returns.tsv"); return self.data end
  function f:writeData(key,old,new)
    if self:readData(key)~=old then return nil end
    self.data=new;return true
  end
  function f:now() return self.at end
  return Returns.new(f,f),f
end
test("training returns use exact real date, order across characters, persist and clear one at entry",function()
  local r,f=fixture()
  r:onLine(notice,"Ash")
  r:onLine(wait,"Ash")
  assert(r:onLine(deadline,"Ash"))
  r:onLine("Dragon's Gate Menu")
  r:onLine(notice:gsub("Shield Use","Channeling"),"Bee")
  r:onLine("Your intelligence has increased!","Bee")
  r:onLine(wait,"Bee")
  assert(r:onLine(deadline:gsub("17:55:10","16:27:07"),"Bee"))
  r=Returns.new(f,f)
  local list,warning=r:report()
  eq(warning,false);eq(#list,2);eq(list[1].name,"Bee");eq(list[1].skill,"Channeling")
  eq(list[2].minutes,150);eq(list[2].skill,"Shield Use")
  eq(list[2].due,1798422910)
  eq(list[2].localTime,os.date("%a %b %d %Y %H:%M:%S %Z",list[2].due))
  f.at=list[1].due
  list=r:report()
  eq(list[1].name,"Ash");eq(list[2].minutes,0)
  r:onLine("Your active character is: Bee")
  eq(#r:report(),2)
  assert(r:onLine("Welcome to Dragon's Gate, Bee!"))
  r=Returns.new(f,f)
  eq(#r:report(),1);eq(r:report()[1].name,"Ash")
end)
test("instant lessons, unrelated lockouts, quotes, inaccurate dates and other characters cannot queue a return",function()
  local r,f=fixture()
  r:onLine(deadline,"Ash")
  r:onLine(notice,"Ash")
  r:onLine("Because you are still a relative novice in this skill the training period lasts only a few moments before you are escorted back out into the entry area.","Ash")
  r:onLine(deadline,"Ash")
  r:onLine(notice,"Ash");r:onLine(wait,"Ash");r:onLine(deadline,"Bee")
  r:onLine(wait,"Ash");r:onLine(deadline:gsub("Sun Dec 27","Sat Dec 27"),"Ash")
  r:onLine('Bee says, "'..notice..'"',"Ash");r:onLine(deadline,"Ash")
  r:onLine("It will take about ten minutes to get there","Ash")
  r:onLine("Another message.","Ash");r:onLine(deadline,"Ash")
  r:onLine(notice);r:onLine(wait);r:onLine(deadline)
  eq(#r:report(),0);eq(f.data,false)
end)
test("wrapped game prompt replaces the same character's timer and preserves daylight savings",function()
  local r,f=fixture()
  r:onLine(wait,"Ash");assert(r:onLine(deadline,"Ash"))
  r:onLine("\27[32m"..notice.."\27[0m","Ash")
  r:onLine("As this character is out-of-play until Sun Mar  8", "Ash")
  assert(r:onLine("03:25:00 2026 PDT, you are being returned to the menu so you can select another...","Ash"))
  eq(#r:report(),1);eq(Server.format(r:report()[1].due),"Sun Mar 8 03:25:00 2026 PDT")
end)
test("damaged and concurrently edited training files are preserved",function()
  for _,bytes in ipairs({"garbage",false}) do
    local r,f=fixture(bytes)
    if not bytes then f.data="garbage" end
    r:onLine(notice,"Ash");eq(r:onLine(deadline,"Ash"),false)
    eq(f.data,"garbage")
    local list,warning=r:report()
    eq(warning,true);eq(list[1].name,"Ash")
  end
end)

test("only a timed death schedules a return, even when DEPART arrives much later",function()
  local r,f=fixture()
  r:onLine("\7You just died!","Fog")
  eq(#r:report(),0)
  for i=1,30 do r:onLine("","Fog") end
  r:onLine("Unfortunately, you have died and departed from the world.","Fog")
  r:onLine("Your deity has seen your plight.","Fog")
  assert(r:onLine(deadline,"Fog"))
  r:onLine(notice,"Star")
  assert(r:onLine(deadline:gsub("17:55:10","18:28:54"),"Star"))
  r=Returns.new(f,f)
  local rows=r:report()
  eq(#rows,2);eq(rows[1].name,"Fog");eq(rows[1].kind,"death");eq(rows[1].skill,nil)
  eq(rows[2].kind,"training");eq(rows[2].skill,"Shield Use")
  assert(r:onLine("Welcome to Dragon's Gate, Fog!"))
  eq(#r:report(),1)
  r:onLine('Friend says, "You just died!"',"Fog")
  r:onLine(deadline,"Fog")
  eq(#r:report(),1)
end)

test("instant lessons and character switches discard an unconfirmed death",function()
  local r=fixture()
  r:onLine("You just died!","A")
  r:onLine(deadline,"B")
  eq(#r:report(),0)
  r:onLine("You just died!","A")
  r:onLine("Dragon's Gate Menu")
  r:onLine(deadline,"A")
  eq(#r:report(),0)
end)

local Roster=require("character_roster")
local function roster()
  local store={saved=false}
  function store:readData(k) eq(k,"character-roster.tsv");return self.saved end
  function store:writeData(k,old,bytes)
    if self:readData(k)~=old then return end
    self.saved=bytes;return true
  end
  function store:characterNames() return {"ash"} end
  return Roster.new(store),store
end
test("account info merges menus and confirmed saved characters, excluding credentials and mismatched details",function()
  local a,store=roster()
  local t=fixture()
  for _,s in ipairs({"1. Stranger","You have the following characters:","","1. Bee Winter","2. Cee Light","",
    "Which one do you want to select ? 2","You have the following characters:","1. Dee Sun","Which one do you want to select ?"}) do a:menu(s) end
  a:entered("Bee",{name="Bee",surname="Winter",race="Human",class="Cleric",username="privateuser",password="privatesecret",account="privateowner"})
  a:entered("Cee",{name="Bee",surname="Winter",race="Dragon",class="Bard"})
  a:menu("You have the following characters:");a:menu("1. Invalid");a:menu("Username: privateuser");a:menu("")
  assert(not store.saved:find("private") and not store.saved:find("Stranger") and not store.saved:find("Invalid"))
  t:onLine(notice,"Cee");assert(t:onLine(deadline,"Cee"))
  local b=Roster.new(store)
  local rows,warn=b:report(t,"Bee")
  eq(warn,false);eq(#rows,4);eq(rows[1].name,"Cee Light");eq(rows[1].skill,"Shield Use")
  eq(rows[1].details,"— · —");eq(rows[2].name,"Ash")
  eq(rows[3].name,"Bee Winter");eq(rows[3].details,"Human · Cleric");eq(rows[3].active,true)
  assert(t:onLine("Welcome to Dragon's Gate, Cee!"))
  rows=b:report(t)
  eq(#rows,4);eq(rows[3].name,"Cee Light");eq(rows[3].minutes,nil)
end)

test("damaged character roster and concurrent profile edits remain intact",function()
  local a,store=roster()
  store.saved="invalid"
  a:entered("Bee");eq(a.unsaved,true);eq(store.saved,"invalid")
  local b=Roster.new(store)
  b:entered("Ash");eq(b.unsaved,true);eq(store.saved,"invalid")
end)

local denied="Sorry, but this character is out-of-play until Sun Dec 27 17:55:10 2026 PST (1 hr from now.)  Please select an active character."
test("menu deadline needs a matching enter choice, keeps the cause and counts down to the second",function()
  local r,f=fixture()
  local function attempt(name,choice)
    r:onLine("Your active character is: "..name.." Example")
    r:onLine("Your selection? "..choice)
    return r:onLine(denied)
  end
  r:onLine(denied)
  attempt("Ash","2")
  eq(#r:report(),0)
  assert(attempt("Bee","1"))
  eq(r:report()[1].kind,"timeout")
  r:onLine(notice,"Ash")
  assert(r:onLine(deadline:gsub("17:55:10","16:27:07"),"Ash"))
  local saved,_,lesson=attempt("Ash","1")
  assert(saved);eq(lesson,nil)
  r=Returns.new(f,f)
  eq(r.rows.ash.skill,"Shield Use");eq(r.rows.ash.due,r.rows.bee.due)
  function f:characterNames() return {} end
  local roster=require("character_roster").new({readData=function() return false end,characterNames=f.characterNames})
  f.at=r.rows.ash.due-59
  eq(roster:report(r)[1].seconds,59)
  f.at=f.at+1
  eq(roster:report(r)[1].seconds,58)
end)

test("timer recovery merges unseen entries without reviving an entered character or replacing newer files",function()
  local r,f=fixture()
  for _,name in ipairs({"Bee","Ash"}) do r:onLine(notice,name);assert(r:onLine(deadline,name)) end
  local initial=f.data
  f.data=nil
  r=Returns.new(f,f)
  r:onLine("Welcome to Dragon's Gate, Bee!")
  r:onLine(notice,"Cat");eq(r:onLine(deadline,"Cat"),false)
  f.data=initial
  assert(r:retry())
  local other=Returns.new(f,f)
  eq(#other:report(),2);eq(other.rows.bee,nil);assert(other.rows.ash and other.rows.cat)
  assert(other:onLine("Welcome to Dragon's Gate, Ash!"))
  local saved=f.data
  eq(r:onLine("Welcome to Dragon's Gate, Cat!"),false)
  assert(not r:retry());eq(f.data,saved)
end)

local Reports=require("account_reports")
test("raised skill keeps its original duration and target after a deadline correction and restart",function()
  local _,f=fixture()
  local r=Returns.new(f,f,function(key,skill)
    eq(key,"ash");eq(skill,"First Aid");return 8
  end)
  r:onLine(notice:gsub("Shield Use","First Aid"),"Ash")
  r:onLine("It will take about 2 hrs (real-time) to complete your training...","Ash")
  eq(#r:report(),0)
  assert(r:onLine(deadline:gsub("17:55:10","16:27:07"),"Ash"))
  r:onLine("Your active character is: Ash Example")
  r:onLine("Your selection? 1")
  assert(r:onLine(denied))
  f.at=1798422910-1980
  r=Returns.new(f,f)
  local row=r:report()[1]
  eq(row.minutes,33);eq(row.totalSeconds,7200);eq(row.targetLevel,9)
  eq(Reports.returnLabel(row,true),"Training · First Aid · Lv 8 → 9 · 2h total")
  f.at=row.due
  eq(r:report()[1].minutes,0);eq(r:report()[1].totalSeconds,7200)
  assert(r:onLine("Welcome to Dragon's Gate, Ash!"))
  eq(#Returns.new(f,f):report(),0)
end)
test("basic lessons keep the named new skill and five minute duration without a previous list",function()
  local r,f=fixture()
  r:onLine("There you are given instruction in the basics of the Identify Gems/Minerals skill until your return.","Ash")
  r:onLine("It will take about five minutes (real-time) to complete your training...","Ash")
  assert(r:onLine(deadline,"Ash"))
  eq(Reports.returnLabel(Returns.new(f,f):report()[1]),"Identify Gems/Minerals · Lv 1 · 5m total")
end)
test("wrapped lessons and unobserved levels do not borrow information from another timer",function()
  local r,f=fixture()
  r:onLine("There you are given advanced instruction in the","Ash")
  r:onLine("Spellcasting skill until your return.","Ash")
  r:onLine("It will take about 1 hr, 30 mins (real-time) to complete","Ash")
  r:onLine("your training...","Ash")
  assert(r:onLine(deadline,"Ash"))
  local row=Returns.new(f,f):report()[1]
  eq(Reports.returnLabel(row),"Spellcasting · 1h 30m total");eq(row.targetLevel,nil)
  r:onLine("You just died!","Ash")
  assert(r:onLine(deadline,"Ash"))
  row=Returns.new(f,f):report()[1]
  eq(row.totalSeconds,nil);eq(row.targetLevel,nil);eq(Reports.returnLabel(row),"Death timeout")
end)
test("v1 timer and death survive v2 updates without fabricated lesson details",function()
  local body="Ash\tChanneling\t1798422910\nBee\t-\t1798426510\n"
  local old="DGHUD-Training-1\t"..require("character_storage").checksum(body).."\n"..body
  local r,f=fixture(old)
  eq(f.data,old);eq(#r:report(),2)
  r:onLine(notice,"Cat");r:onLine(wait,"Cat");assert(r:onLine(deadline,"Cat"))
  r=Returns.new(f,f)
  eq(#r:report(),3);eq(r.rows.cat.totalSeconds,9000)
  eq(Reports.returnLabel(r.rows.ash),"Channeling");eq(r.rows.ash.targetLevel,nil);eq(r.rows.ash.totalSeconds,nil)
  eq(r.rows.bee.skill,nil);eq(r.rows.bee.due,1798426510)
  local bad=fixture(f.data:gsub("9000","8888"))
  eq(bad.unsaved,true);eq(#bad:report(),0)
end)
test("late baseline keeps training details during menu reconciliation",function()
  local r,f=fixture()
  r.levelFor=function() return 4 end
  r:onLine(notice,"Ash");r:onLine(wait,"Ash");assert(r:onLine(deadline:gsub("17:55:10","16:27:07"),"Ash"))
  local original=f.data;f.data=nil
  r=Returns.new(f,f)
  r:onLine("Your active character is: Ash")
  r:onLine("Your selection? 1")
  eq(r:onLine(denied),false)
  f.data=original
  assert(r:retry())
  r=Returns.new(f,f)
  eq(r.rows.ash.targetLevel,5);eq(r.rows.ash.totalSeconds,9000);eq(r.rows.ash.due,1798422910)
end)

test("external login denial replaces an expired lesson or death with a new unknown timeout",function()
  local r,f=fixture()
  r.levelFor=function()return 10 end
  r:onLine(notice,"Ash");r:onLine(wait,"Ash");assert(r:onLine(deadline,"Ash"))
  r:onLine("You just died!","Bee");assert(r:onLine(deadline,"Bee"))
  f.at=Server.parseTimestamp("Thu Dec 31 11:49:40 2026 PST")
  r:onLine("Your active character is: Ash Example","Bee")
  r:onLine("Your selection?")
  r:onChoice("1")
  r:onLine("")
  assert(r:onLine("Sorry, but this character is out-of-play until Thu Dec 31 13:16:40 2026 PST (1 hr, 27 mins from now.)  Please select an active character."))
  r:onLine("Your active character is: Bee Example")
  r:onLine("Your selection? 1")
  r:onLine("Sorry, but this character is out-of-play until Thu Dec")
  assert(r:onLine("31 13:46:17 2026 PST (1 hr, 56 mins, 39 secs from now.)  Please select an active character."))
  local rows=Returns.new(f,f):report()
  eq(#rows,2);eq(rows[1].seconds,5220);eq(rows[2].seconds,6997)
  for _,v in ipairs(rows) do
    eq(v.kind,"timeout");eq(v.targetLevel,nil);eq(v.totalSeconds,nil)
    eq(v.localTime,Server.formatLocal(v.due))
  end
  r:onLine("Your active character is: Bee")
  r:onChoice("2");r:onLine(denied)
  eq(r:report()[2].due,rows[2].due)
end)
test("login choice sent separately accepts a joined prompt and only one denial",function()
  local r=fixture()
  r:onLine("Your active character is: Ash Example")
  r:onChoice("1")
  assert(r:onLine("Your selection? "..denied))
  local first=r.rows.ash.due
  r:onLine(denied:gsub("17:55","18:55"))
  eq(r.rows.ash.due,first)
  r:onLine("Your active character is: Ash Example")
  r:onChoice("1")
  r:onLine("Welcome to Dragon's Gate, Ash!")
  r:onLine(denied)
  eq(#r:report(),0)
end)

test("timeout reconciliation uses the time of denial even when storage recovers later",function()
  local r,f=fixture()
  r:onLine(notice,"Ash");r:onLine(wait,"Ash");assert(r:onLine(deadline:gsub("17:55:10","16:27:07"),"Ash"))
  f.at=r.rows.ash.due
  local original=f.data;f.data=nil
  r=Returns.new(f,f)
  r:onLine("Your active character is: Ash")
  r:onLine("Your selection?");r:onLine("1")
  eq(r:onLine(denied),false)
  f.data=original;assert(r:retry())
  eq(Returns.new(f,f):report()[1].kind,"timeout")
end)
