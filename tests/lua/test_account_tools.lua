local Tools=require("account_tools")
local Reports=require("account_reports")
local History=require("hunt_history")
local Storage=require("character_storage")
local function rig()
  local store={files={}}
  function store:readData(file) return self.files[file] or false end
  function store:writeData(file,expected,bytes,limit)
    if self.block or #bytes>limit or expected~=self:readData(file) then return nil end
    self.files[file]=bytes;return true
  end
  local h={roster={},training_returns={time=2000000000},insights={store=store,enabled=true},
    started=true,character_entry_started=true,insight_identity="Ash",repairs={orders={}},adapter={msgs={}},chat_sounds={count=0}}
  function h.training_returns:now() return self.time end
  local rows={{key="ash",name="Ash",active=true},{key="bee",name="Bee"}}
  function h.roster:report() return rows end
  function h.adapter:reportSmartAlert(msg) self.msgs[#self.msgs+1]=msg end
  function h.chat_sounds:play() self.count=self.count+1 end
  local ash={key="ash",parts={
    wallet={at=100,rows={{"On hand","2 gold  ·  40 silver"}}},
    skills={at=100,rows={{"Biting","Lv 4  ·  20 left"},{"First Aid","Lv 5  ·  0 left"}}},
    gear={at=99,rows={{"A bone shield","shield arm  ·  3 lb"},{"An iron axe","left hand  ·  1.5 lb"}}},
    pack={at=99,rows={{"A silver ring","0.1 lb"}}},
    box1453={at=56,rows={{"Spur Bank  #1453","1 item"},{"a wooden shield",""}}},
    moves1453={at=57,rows={{"Spur Bank  #1453","Latest transfers"},{"wooden shield","Took out"}}},
    box2807={at=33,rows={{"Treehaven Bank  #2807","1 item"},{"a gold ring",""}}},
    box142={at=44,rows={{"Bank  #142","1 item"},{"a gold ring",""}}},
    balance1453={at=30,rows={{"Spur Bank #1453","900 silver"}}},
    balance2807={at=40,rows={{"Treehaven Bank #2807","900 silver"}}}
  }}
  local bee={key="bee",parts={skills={at=110,rows={{"Biting","Lv 2  ·  88 left"}}},
    pack={at=100,rows={{"A gold shield","2 lb"}}},wallet={at=70,rows={{"On hand","0 gold  ·  65 silver"}}}}}
  h.sheets={active=ash,read=function(self,key) return ({ash=ash,bee=bee})[key] end}
  h.insights.run={key="ash",book={goals={}},details={session={armor={}}},combat={
    weapons=function() return {{name="iron axe",hits=5,misses=5,damage=30,measured=3}} end}}
  h.insights.history=setmetatable({store=store},History)
  h.repairs.orders={{due=h.training_returns.time+5,name="Iron mail",shop="Smith",room=98}}
  local q={tools=Tools.new(h),rows=rows,query="",selected=rows[1],sheet=ash,key="ash",tab="Goals"}
  return q,h,store
end
local function draw(q)
  local out,actions={},{}
  assert(Reports.draw(q,function(a,b,c,d,action)
    out[#out+1]=a.." | "..(b or "")
    if action then actions[#actions+1]=action end
  end,{jade="g",accent="a",muted="m",hp="h"}))
  return table.concat(out,"\n"),actions
end
test("account search returns only dated observations with separate room and character provenance",function()
  local q,h,store=rig()
  q.key=nil;q.filter="Find";assert(Reports.submit(q,"SHIELD"))
  local list=Reports.find(q)
  eq(#list,3);eq(list[1].target.jump,"bee");eq(list[2].target.jump,"ash")
  eq(list[3].target.bank,"1453");assert(list[3].why:find("inspect again"))
  q.query="axe iron";eq(#Reports.find(q),1)
  q.query="[";eq(#Reports.find(q),0)
  q.query="";q.source="Repairs";eq(Reports.find(q)[1].name,"Iron mail")
  eq(next(store.files),nil)
  assert(not Reports.submit(q,"x\nsend"))
end)
test("account links are per character, reversible and keep source readings and funds separate",function()
  local q,h,store=rig()
  q.query="gold ring";eq(#Reports.find(q),2)
  assert(q.tools:edit("ash","box","1453","2807"))
  q.tools=Tools.new(h)
  eq(q.tools:plan("ash").groups["1453"],"1453")
  eq(next(q.tools:plan("bee").groups),nil)
  eq(#Reports.find(q),1);eq(Reports.find(q)[1].target.bank,"142")
  eq(q.sheet.parts.box2807.rows[2][1],"a gold ring")
  assert(not q.tools:edit("ash","box","1453","9999"))
  assert(q.tools:edit("ash","box","1453"))
  eq(#Reports.find(q),2)
  q.key=nil;q.filter="Wealth"
  local data=draw(q)
  assert(data:find("240 silver equivalent") and data:find("65 silver equivalent"))
  assert(not data:find("1800") and not data:find("305 silver equivalent"))
  q.filter="Compare";data=draw(q)
  assert(data:find("Lv 4") and data:find("Lv 2") and data:find("First Aid"))
end)
test("account plans persist only deliberate targets and reject malformed writes or unsafe keys",function()
  local q,h,store=rig()
  assert(Reports.submit(q,"silver 300"))
  assert(Reports.submit(q,"item iron axe"))
  assert(not Reports.submit(q,"password test"))
  assert(not Reports.submit(q,"item xyz;go"))
  assert(not q.tools:edit("../ash","item","test"))
  q.tools=Tools.new(h)
  local text=draw(q)
  assert(text:find("60 left") and text:find("Equipped"))
  eq(q.tools:plan("bee").silver,nil)
  store.block=true
  assert(not Reports.submit(q,"silver 100"))
  eq(q.tools:plan("ash").silver,300)
  local file=q.tools:plan("ash").name
  store.block=nil;store.files[file]="broken"
  assert(not Reports.submit(q,"silver 400"))
  q.tools=Tools.new(h)
  assert(q.tools:plan("ash").bad);assert(not Reports.submit(q,"silver 400"))
  eq(store.files[file],"broken")
end)
test("account timers combine training, death and repairs with quiet once-only notices",function()
  local q,h,store=rig()
  local clock=h.training_returns
  q.key=nil;q.filter="Timers";q.rows[2].due=clock.time+4;q.rows[2].skill="Swimming"
  q.rows[2].targetLevel=8;q.rows[2].totalSeconds=5400
  local body=draw(q)
  assert(body:find("Training - Swimming - Level 7 > 8 - 1h 30m",1,true))
  assert(body:find("Swimming")<body:find("Iron mail"))
  assert(body:find("4s left"));assert(body:find(os.date("%H:%M:%S %Z",clock.time+4),1,true));q.filter="Ready";assert(draw(q):find("No matching"))
  eq(q.tools.mode,"off");q.tools:tick();eq(next(store.files),nil)
  assert(q.tools:cycle());assert(q.tools:cycle());q.tools=Tools.new(h);eq(q.tools.mode,"sound")
  clock.time=clock.time+5;h.quiet_refresh={active=true};q.tools:tick();eq(#h.adapter.msgs,0)
  local ready=draw(q)
  assert(ready:find("READY TO PLAY") and ready:find("Ready for pickup"))
  local _,count=ready:gsub("READY TO PLAY","");eq(count,1)
  h.quiet_refresh.active=false;q.tools:tick();eq(#h.adapter.msgs,2);eq(h.chat_sounds.count,1)
  clock.time=clock.time+5;q.tools:tick();eq(#h.adapter.msgs,2)
  q.rows[2].kind="death";q.rows[2].skill=nil;q.rows[2].due=clock.time+3
  clock.time=clock.time+4;q.tools:tick()
  eq(#h.adapter.msgs,3);assert(draw(q):find("Death timeout") and draw(q):find("READY TO PLAY"))
  q.rows[2].kind="timeout";q.rows[2].due=clock.time+1
  assert(not draw(q):find("READY TO PLAY"))
  clock.time=clock.time+1
  assert(draw(q):find("READY TO PLAY"))
  assert(q.tools:cycle());eq(q.tools.mode,"off")
end)
test("account shopping compares latest observed lot prices and ignores unknown prices and sales",function()
  local list=Reports.prices({
    {room=1,shop="A",time=70,rows={{kind="buy",name="iron axe",gold=1,silver=2,quantity=3}}},
    {room=2,shop="B",time=65,rows={{kind="buy",name="iron axe",gold=0,silver=33,quantity=1}}},
    {room=1,shop="A",time=10,rows={{kind="buy",name="iron axe",gold=0,silver=10,quantity=1}}},
    {room=3,shop="C",time=5,rows={{kind="buy",name="axe"},{kind="sell",name="axe",gold=0,silver=1,quantity=1}}}
  },"axe")
  eq(#list,2);eq(list[1].price,33);eq(list[2].price,34)
end)
test("account equipment compares weight and matching session samples without another character's data",function()
  local q,h=rig();q.tab="Gear"
  Reports.apply(q,{gear=1});Reports.apply(q,{gear=2})
  local text=draw(q)
  assert(text:find("50.0%%") and text:find("10.0 · 3 hits") and text:find("1.5 lb"))
  h.character_entry_started=false
  assert(not draw(q):find("10 attempts"))
  assert(not q.tools:route("ash",{room=98,shop="Smith"}))
  h.character_entry_started=true
  local count=0
  function h:shopAction(action,v) eq(action,"preview");eq(v.room,98); count=count+1;return true end
  assert(not q.tools:route("bee",{room=98,shop="Smith"}))
  assert(q.tools:route("ash",{room=98,shop="Smith"}));eq(count,1)
end)
test("account hunt comparisons weight time, split routes and preserve unknown death observations",function()
  local q,h,store=rig()
  local history=h.insights.history
  local snapshot={seconds=600,kills=1,silver=160,startRoom=57,startName="Gate",locationKind="single",skillUses=0,gearChanges=0}
  assert(history:finish("ash",snapshot,101))
  local file=Storage.filename("ash","hunt-")
  local original=store.files[file]
  local body=original:match("^[^\n]+\n(.*)$"):gsub("\t%-\n$","\n")
  store.files[file]="DGHUD-Hunt-4\t"..Storage.checksum(body).."\n"..body
  eq(assert(history:load("ash")).entries[1].deaths,nil)
  snapshot.deaths=1;snapshot.seconds=300
  assert(history:finish("ash",snapshot,102))
  snapshot.deaths=0;snapshot.locationKind="mixed";snapshot.silver=10
  assert(history:finish("ash",snapshot,103))
  local entries=assert(history:load("ash")).entries
  eq(#entries,3);eq(entries[1].deaths,0);eq(entries[2].deaths,1);eq(entries[3].deaths,nil)
  local list=Reports.rank(entries,false)
  eq(#list,2);eq(list[1].kind,"single");eq(list[1].rate,1280);eq(list[1].known,1)
  eq(Reports.rank(entries,true)[1].kind,"mixed")
  eq(Reports.rank({entries[3]},true)[1].safe,-1)
end)
test("account shop list respects per-character save, handles gaps, movement, interruptions and prices for used items",function()
  local _,h,store=rig()
  local Sheet=require("character_sheet")
  local s=Sheet.new(store)
  local function go(n) s:room({name="Iron Works",num=n}) end
  local function request()
    s:outgoing("shop list all")
    s:line("Id# Item Type  Item Name                                     New Qty    Value")
    s:line("--- ---------- --------------------------------------------- --- ------ -----")
  end
  local a="  1 Boots      light brass boots                             Yes x97    19sp"
  local b="  3 Armor      light brass armor                             No  x95    7gp+84sp"
  s:start("Ash");go(11)
  request();s:line(a);s:line("")
  local stock=s.active.stock
  eq(stock:report()[1].rows[1].name,"light brass boots")
  eq(next(store.files),nil)
  assert(stock:toggle())
  s:finish(false);s:start("Ash");go(11)
  stock=s:stock(s.active);eq(#stock:report(),0)
  request();s:line(a);s:line(b);s:line("")
  local list=Reports.prices({},"brass",stock:report())
  eq(#list,2);eq(list[1].price,784);eq(list[1].item.fresh,"No");eq(list[2].item.qty,97)
  request();s:line(a);s:line("Someone says, \"break\"");s:line("")
  eq(#stock:report()[1].rows,2)
  request();s:line(a);go(12);s:line("")
  eq(#stock:report(),1);eq(#stock:report()[1].rows,2)
  request();s:line(a);s:line(a);s:line("")
  eq(#stock:report(),1)
  s:start("Bee");eq(#s:stock(s.active):report(),0)
  s:start("Ash");eq(#s:stock(s.active):report()[1].rows,2)
  s:setSaving(false);go(24);request();s:line(b);s:line("")
  eq(s:stock(s.active):report()[1].room,24)
  s:setSaving(true);stock=s:stock(s.active);eq(stock:report()[1].room,11)
  assert(stock:toggle());s:finish(false);s:start("Ash")
  eq(#s:stock(s.active):report(),0)
end)

test("account shop file refuses corrupt or concurrently changed data",function()
  local _,h,store=rig()
  local Stock=require("shop_stock")
  local a=Stock.new(store,"ash",true)
  assert(a:toggle())
  store.files[a.file]="invalid"
  assert(not a:toggle())
  local b=Stock.new(store,"ash",true)
  assert(b.bad and not b:toggle())
  eq(store.files[a.file],"invalid")
end)
