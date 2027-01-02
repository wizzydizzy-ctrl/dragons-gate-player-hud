-- Read-only comparisons. A result is a dated observation, never evidence
-- that two similar items are the same object or that anyone moved them.
local Reports={}
local Repairs=require("repairs")
local Server=require("server_time")
local function stamp(t) return os.date("%b %d %Y %H:%M",t) end
local function keys(t)
  local list={}
  for k in pairs(t) do list[#list+1]=k end
  table.sort(list)
  return list
end
local function matching(name,query)
  local text=name:lower()
  for word in (query or ""):lower():gmatch("%S+") do
    if not text:find(word,1,true) then return false end
  end
  return true
end
local function row(part)
  return part and part.rows[1] or {}
end
local function partsFor(q,r)
  local sheets=q.tools.h.sheets
  if q.cacheFilter~=q.filter then q.savedParts=nil;q.cacheFilter=q.filter end
  if sheets.active and sheets.active.key==r.key then
    if sheets.active.unsaved then q.readError=true end
    return sheets.active.parts
  end
  q.savedParts=q.savedParts or {}
  if q.savedParts[r.key] then
    if q.savedParts[r.key].unsaved then q.readError=true end
    return q.savedParts[r.key].parts
  end
  local sheet=sheets:read(r.key)
  if not sheet or sheet.unsaved then q.readError=true end
  if not sheet then return {} end
  -- The per-view cache holds only the requested fields and never the raw file.
  local parts={}
  for k,v in pairs(sheet.parts) do
    if q.filter=="Find" and (k=="gear" or k=="pack" or k:match("^box%d") or k:match("^moves%d") or k:match("^balance%d"))
      or q.filter=="Wealth" and (k=="wallet" or k:match("^balance%d")) or q.filter=="Compare" then parts[k]=v end
  end
  if q.filter=="Compare" then return parts end
  q.savedParts[r.key]={parts=parts,unsaved=sheet.unsaved}
  return parts
end
local function wallet(parts)
  local text=row(parts.wallet)[2] or ""
  local g,s=text:match("^(%d+) gold%s+·%s+(%d+) silver$")
  if g and #g<=12 and #s<=12 then return tonumber(g)*100+tonumber(s),text end
end
local function jump(r,tab,id)
  return {jump=r.key,tab=tab,bank=id}
end
local function page(q,rows,line,t,render)
  local total=#rows
  if total==0 then line("No matching records","Try another search or filter.",t.muted);return end
  local offset=math.max(0,math.min(q.skip or 0,math.floor((total-1)/20)*20))
  if offset>0 then line("‹ Previous results",offset.." earlier",t.jade,true,{skip=offset-20}) end
  for i=offset+1,math.min(total,offset+20) do render(rows[i]) end
  if total>offset+20 then line("More results ›",(total-offset-20).." more",t.jade,true,{skip=offset+20}) end
end
local function branches(parts)
  local bank={}
  for key,p in pairs(parts) do
    local kind,id=key:match("^(%a+)(%d+)$")
    if id and p.rows[1] then
      local info=bank[id] or {id=id,label=p.rows[1][1]}
      info[kind]=p
      bank[id]=info
    end
  end
  return bank
end
-- Keep a source room on each inspection. Only explicitly linked boxes share
-- a current reading. Teller balances remain independent of this setting.
function Reports.boxes(parts,groups)
  local bank=branches(parts)
  local latest={}
  for _,id in ipairs(keys(bank)) do
    local info=bank[id]
    local group=groups[id] or id
    local current=latest[group] or {count=0}
    current.count=current.count+1
    if info.box and (not current.box or info.box.at>current.box.at) then
      current.box,current.id,current.label=info.box,id,info.label
    end
    if info.moves then current.at=math.max(current.at or 0,info.moves.at) end
    latest[group]=current
  end
  return latest
end
function Reports.find(q)
  local found={}
  local function add(r,name,source,at,place,why,tab,id)
    if (q.source or "All")~="All" and q.source~=source then return end
    if not matching(name,q.query) then return end
    found[#found+1]={r=r,name=name,source=source,at=at,place=place,why=why,target=jump(r,tab,id)}
  end
  for _,r in ipairs(q.rows) do
    local p=partsFor(q,r)
    for _,key in ipairs({"gear","pack"}) do
      local part=p[key]
      if part then for _,x in ipairs(part.rows) do
        add(r,x[1],key=="gear" and "Equipped" or "Carried",part.at,x[2],nil,"Inventory")
      end end
    end
    local plan=q.tools:plan(r.key)
    if plan.bad then q.readError=true end
    for _,info in pairs(Reports.boxes(p,plan.groups)) do
      if info.box then
        local changed=info.at and info.at>=info.box.at
        local note=changed and "Box changed · inspect again" or info.count>1 and "Latest linked box"
          or (info.id=="1453" or info.id=="2807") and "Possibly shared box"
        for i=2,#info.box.rows do
          add(r,info.box.rows[i][1],"Banks",info.box.at,info.label,note,"Banks",info.id)
        end
      end
    end
    local orders,bad=q.tools:ordersFor(r.key)
    if bad then q.readError=true end
    for _,o in ipairs(orders) do
      add(r,o.name,"Repairs",nil,o.shop.." #"..o.room,o.pending and "Waiting for TIME" or "Pickup · "..stamp(o.due),"Repairs")
    end
  end
  table.sort(found,function(a,b)
    if a.at~=b.at then return (a.at or 0)>(b.at or 0) end
    return a.r.key..a.name..a.source..a.place<b.r.key..b.name..b.source..b.place
  end)
  return found
end
local sources={All="Equipped",Equipped="Carried",Carried="Banks",Banks="Repairs",Repairs="All"}
-- A newline separates primary and secondary fields, never an automatic word wrap.
function Reports.identity(r)
  local race,class=(r.details or ""):match("^(.-) · (.+)$")
  if not race or race=="—" then race="Unknown race" end
  if not class or class=="—" then class="Unknown class" end
  return r.name.."\n"..race.." - "..class
end

local function finder(q,line,t)
  local found=Reports.find(q)
  line("› Source · "..(q.source or "All"),"Cycle filter  ·  "..#found..(#found==1 and " sighting" or " sightings"),t.jade,true,{source=sources[q.source or "All"]})
  line("Enter item words above","Same item may appear in several dated records.",t.muted)
  page(q,found,line,t,function(x)
    local detail=x.at and stamp(x.at) or ""
    if x.why then detail=detail=="" and x.why or detail.."  ·  "..x.why end
    line("› "..x.name.."\n"..x.r.name,x.source.."  ·  "..x.place..(detail~="" and "\n"..detail or ""),
      x.why and t.accent or nil,false,x.target)
  end)
end
local function wealth(q,line,t)
  line("Coins by character","Bank readings can overlap. Check dates.",t.accent,true)
  for _,r in ipairs(q.rows) do
    local parts=partsFor(q,r)
    local value,text=wallet(parts)
    local amount=value and text.."\n"..("%.0f silver equivalent"):format(value) or "Coins unknown"
    line(Reports.identity(r),amount,t.jade,true,jump(r,"Inventory"),false,"identity")
    if value then line("On hand",stamp(parts.wallet.at),t.muted) end
    local bank=branches(parts)
    for _,id in ipairs(keys(bank)) do
      local b=bank[id]
      if b.balance then
        line("› "..b.label,row(b.balance)[2].."\n"..stamp(b.balance.at),nil,false,jump(r,"Banks",id))
      end
    end
  end
end
local function compare(q,line,t)
  local rows=q.rows
  if #rows<2 then return line("Two characters needed","Play another character to compare readings.",t.muted) end
  local function index(key,default)
    for i,r in ipairs(rows) do if r.key==key then return i end end
    return default
  end
  local a=index(q.first,1)
  local b=index(q.second,a%#rows+1)
  if a==b then b=b%#rows+1 end
  q.first,q.second=rows[a].key,rows[b].key
  line("› Left · "..rows[a].name,"Cycle left character",t.jade,true,{first=rows[a%#rows+1].key})
  line("› Right · "..rows[b].name,"Cycle right character",t.jade,true,{second=rows[b%#rows+1].key})
  local one,two=partsFor(q,rows[a]),partsFor(q,rows[b])
  line(Reports.identity(rows[a]),Reports.identity(rows[b]),t.accent,true,nil,false,"compare")
  for _,key in ipairs({"hp","fatigue","carry","attributes","skills"}) do
    local entries={}
    local function fill(p,side)
      if p then for _,x in ipairs(p.rows) do
        entries[x[1]]=entries[x[1]] or {}
        entries[x[1]][side]=x[2]
      end end
    end
    fill(one[key],1);fill(two[key],2)
    if key=="skills" or key=="attributes" then
      local function when(p) return p and stamp(p.at) or "Unknown" end
      line(key.."  ·  "..when(one[key]),key.."  ·  "..when(two[key]),t.accent,true)
    end
    for _,name in ipairs(keys(entries)) do
      local e=entries[name]
      line(name.."\n"..(e[1] or "—"),name.."\n"..(e[2] or "—"))
    end
  end
end

Reports.readyLabel="READY TO PLAY"
function Reports.playable(r)
  return r.minutes==0 and not r.active
end

function Reports.countdown(seconds,ready)
  if not seconds then return "Waiting for TIME" end
  if seconds<=0 then return ready end
  if seconds<=60 then return math.ceil(seconds).."s left" end
  local m=math.ceil(seconds/60)
  return m<60 and m.."m left" or ("%dh %02dm left"):format(math.floor(m/60),m%60)
end

local function duration(seconds)
  local h,m,s=math.floor(seconds/3600),math.floor(seconds%3600/60),seconds%60
  if m==0 and s==0 then return h..(h==1 and " hour" or " hours") end
  if h==0 and s==0 then return m..(m==1 and " minute" or " minutes") end
  local parts={}
  if h>0 then parts[#parts+1]=h.."h" end
  if m>0 then parts[#parts+1]=m.."m" end
  if s>0 then parts[#parts+1]=s.."s" end
  return table.concat(parts," ")
end

function Reports.returnLabel(r,showTraining)
  if r.kind=="death" then return "Death timeout" end
  if r.kind=="timeout" then return "Out until" end
  local parts={}
  if showTraining or not r.skill then parts[1]="Training" end
  if r.skill and r.skill~=parts[1] then parts[#parts+1]=r.skill end
  if r.targetLevel then
    local levels=r.targetLevel==1 and "1" or (r.targetLevel-1).." > "..r.targetLevel
    parts[#parts+1]="Level "..levels
  end
  if r.totalSeconds then parts[#parts+1]=duration(r.totalSeconds) end
  return table.concat(parts," - ")
end

-- The roster, Overview, Timers and Ready share the same two-line card.
-- The timers report uses its own clock so a cached row cannot delay readiness.
local function timerRow(line,t,r,label,seconds,due,key,repair,unsaved)
  local ready=seconds and seconds<=0
  local playable=ready and not repair and not r.active
  local ended=repair and "Ready for pickup" or playable and Reports.readyLabel or "In game"
  local state=Reports.countdown(seconds,ended)
  local color=ready and t.jade or not repair and r.kind=="death" and "#ff9588" or t.accent
  if due then state=state.." - "..due:gsub("^(%a+ %a+ )0(%d )","%1%2") end
  if unsaved then label=label.." - Not saved yet" end
  line(Reports.identity(r),label.."\n"..state,color,false,key,playable,"timer")
end

function Reports.character(line,t,r,key)
  if not r.minutes then
    return line(Reports.identity(r),r.active and "In game" or "No recorded timer",
      r.active and t.jade or t.muted,false,key,false,"identity")
  end
  timerRow(line,t,r,Reports.returnLabel(r,true),r.seconds or r.minutes*60,r.localTime,key,false,r.unsaved)
end

function Reports.timers(q,line,t)
  local now=q.tools:now()
  local list={}
  local function append(r,due,label,tab,unsaved)
    if q.filter=="Ready" and (not due or due>now) then return end
    list[#list+1]={r=r,due=due,label=label,target=jump(r,tab),repair=tab=="Repairs",unsaved=unsaved}
    if due and due>now then
      local left=math.ceil(due-now)
      q.nextDue=math.min(q.nextDue or math.huge,os.time()+(left<=60 and 1 or (left-1)%60+1))
    end
  end
  for _,r in ipairs(q.rows) do
    if r.due then append(r,r.due,Reports.returnLabel(r,true),"Overview",r.unsaved) end
    local orders,bad=q.tools:ordersFor(r.key)
    if bad then q.readError=true end
    for _,o in ipairs(orders) do
      local due
      if not o.pending then due=o.due end
      append(r,due,"Repair - "..o.name.." - "..o.shop.." #"..o.room,"Repairs",bad)
    end
  end
  table.sort(list,function(a,b)
    if a.due~=b.due then return (a.due or math.huge)<(b.due or math.huge) end
    return a.r.key..a.label<b.r.key..b.label
  end)
  line("› Return & pickup alerts · "..q.tools.mode,"Click for Off / Visual / Sound",t.jade,true,{cycle=true})
  if #list==0 then line("No matching timers","",t.muted) end
  for _,x in ipairs(list) do
    timerRow(line,t,x.r,x.label,x.due and x.due-now,x.due and Server.formatLocal(x.due),
      x.target,x.repair,x.unsaved)
  end
end
function Reports.links(q,line,t)
  local p=q.tools:plan(q.key)
  local banks=branches(q.sheet.parts)
  local id=q.bank
  if not banks[id] then return end
  if p.bad then return line("Box settings unavailable","Saved settings preserved.",t.hp) end
  local group=p.groups[id]
  if group then
    for _,other in ipairs(keys(banks)) do
      if other~=id and p.groups[other]==group then line("Shares a box with",banks[other].label) end
    end
    line("› Separate this box","Preserves both inspections.",t.jade,false,{edit="box",a=id})
  end
  line("› "..(q.linking and "Cancel" or "Choose a shared box"),"This character only · balances stay separate",t.jade,false,{link=true})
  if q.linking then
    local count=0
    for _,other in ipairs(keys(banks)) do
      if other~=id and (not group or p.groups[other]~=group) then
        count=count+1
        line("› Group with "..banks[other].label,"Use newest inspection in Find",t.accent,false,{edit="box",a=id,b=other})
      end
    end
    if count==0 then line("No other recorded branches.","",t.muted) end
  end
end
function Reports.place(q,line,t,label,place)
  if q.selected.active and place.room and place.room>0 and place.shop~="" then
    line("› Preview route · "..label,place.shop.." #"..place.room,t.jade,false,{route=place})
  end
end

local function goals(q,line,t)
  local plan=q.tools:plan(q.key)
  local parts=q.sheet.parts
  if plan.bad then return line("Goals unavailable","Existing settings preserved.",t.hp) end
  line("Add a goal above · press Enter","silver 5000  or  item leather mail",t.accent,true)
  local coins=wallet(parts)
  if plan.silver then
    line("› Clear savings goal",coins and ("%.0f / %.0f sp · %s"):format(coins,plan.silver,
      coins>=plan.silver and "Reached" or ("%.0f left"):format(plan.silver-coins)) or "Waiting for coins on hand",t.jade,false,{edit="silver",a="0"})
  end
  line("Equipment · click to remove","Equipped and carried only",t.accent,true)
  for _,name in ipairs(keys(plan.items)) do
    local where
    for _,k in ipairs({"gear","pack"}) do
      local part=parts[k]
      if part then
        for _,item in ipairs(part.rows) do
          if matching(item[1],name) then where=(k=="gear" and "Equipped" or "Carried").." · "..stamp(part.at);break end
        end
      end
      if where then break end
    end
    line("› "..name,where or "No matching reading",where and t.jade or nil,false,{edit="remove",a=name})
  end
  local book=q.tools:book(q.key)
  local active=q.tools:active(q.key)
  line("Skill goals",active and "Select a skill to change its target" or "Edit when playing this character",t.accent,true)
  if not book or book.error then return line("Practice history unavailable","",t.muted) end
  for _,x in ipairs(parts.skills and parts.skills.rows or {}) do
    local name=x[1]
    local target=book.goals[name]
    local level=tonumber(x[2]:match("^Lv (%d+)"))
    local status=target and ("  →  "..target..(level and level>=target and " · Reached" or "")) or ""
    if active or target then
      line((active and "› " or "")..name,x[2]..status,target and t.jade or nil,false,active and {skill=name} or nil)
      if active and q.skill==name then
        line("› Increase target by 1",name,t.jade,false,{practice="goal_up",name=name})
        if target then line("› Lower target by 1","At your level it clears",t.jade,false,{practice="goal_down",name=name}) end
      end
    end
  end
end

local function base(name)
  local _,_,clean=Repairs.condition(name)
  return clean or name:lower():gsub("^an? ",""):gsub("^some ",""):gsub("^pair of ","")
end
local function gear(q,line,t)
  local p=q.sheet.parts
  local items={}
  local run=q.tools:active(q.key)
  local weapons={}
  for _,w in ipairs(run and run.combat:weapons("session") or {}) do weapons[base(w.name)]=w end
  local armor=run and run.details.session.armor or {}
  for _,key in ipairs({"gear","pack"}) do
    local part=p[key]
    for _,x in ipairs(part and part.rows or {}) do
      local name=base(x[1])
      local w=weapons[name]
      local kind=Repairs.condition(x[1])
      local protection=armor[x[1]:lower()] or armor[(kind and kind.." " or "")..name]
      local item={name=x[1],slot=(key=="gear" and "Equipped · " or "Carried · ")..x[2],
        state=Repairs.condition(x[1]) or "No damage label",date=stamp(part.at),weight=tonumber(x[2]:match("([%d%.]+) lb$"))}
      if w then
        local hits=w.hits or 0
        local attempts=hits+(w.misses or 0)
        if attempts>0 then item.accuracy=("%.1f%% · %d attempts"):format(hits*100/attempts,attempts) end
        if (w.measured or 0)>0 then item.damage=("%.1f · %d hits"):format(w.damage/w.measured,w.measured) end
      end
      if protection and protection.count>0 then item.taken=("%.1f · %d hits"):format(protection.total/protection.count,protection.count) end
      items[#items+1]=item
    end
  end
  if #items==0 then return line("No gear recorded","Waiting for inventory.",t.muted) end
  local a,b=items[q.gearA],items[q.gearB]
  if a then
    line(a.name,b and b.name or "Choose a second item",t.accent,true)
    line(a.slot,b and b.slot or "")
    line(a.state,b and b.state or "")
    if b and a.weight and b.weight then line("Right minus left",("%+.1f lb"):format(b.weight-a.weight)) end
    if run then
      for _,metric in ipairs({{"accuracy","Accuracy"},{"damage","Avg dealt"},{"taken","Avg taken"}}) do
        local k,label=metric[1],metric[2]
        if a[k] or b and b[k] then line(label.." · "..(a[k] or "—"),label.." · "..(b and b[k] or "—")) end
      end
    end
    line("› Reset comparison","Choose two items again",t.jade,false,{gear=0})
  end
  line("Select two items","Session stats use item names.\nIdentical names share samples.",t.accent,true)
  local choices={}
  for i,item in ipairs(items) do
    if matching(item.name,q.gearQuery) then choices[#choices+1]={index=i,item=item} end
  end
  page(q,choices,line,t,function(x)
    local item=x.item
    line("› "..item.name,item.slot.."\n"..item.date,(item==a or item==b) and t.jade or nil,false,{gear=x.index})
  end)
end

function Reports.prices(visits,query,listed)
  local results,seen={},{}
  for _,visit in ipairs(visits or {}) do
    for i=#visit.rows,1,-1 do
      local r=visit.rows[i]
      if r.kind=="buy" and r.silver and r.gold and r.quantity and r.quantity>0 and matching(r.name,query) then
        local name=r.name:lower()
        local id=name.."\t"..visit.room.."\t"..visit.shop
        if not seen[id] then
          seen[id]=true
          results[#results+1]={name=name,item=r,visit=visit,price=(r.gold*100+r.silver)/r.quantity}
        end
      end
    end
  end
  for _,v in ipairs(listed or {}) do
    for _,x in ipairs(v.rows) do
      if matching(x.name,query) then
        results[#results+1]={name=x.name:lower(),item=x,visit=v,price=x.price,listed=true}
      end
    end
  end
  table.sort(results,function(a,b)
    if a.name~=b.name then return a.name<b.name end
    if a.price~=b.price then return a.price<b.price end
    return a.visit.time>b.visit.time
  end)
  return results
end
local function shops(q,line,t)
  local visits=q.tools:visits(q.key)
  local stock=q.tools.h.sheets:stock(q.sheet)
  if stock.bad or stock.error then line("Price file unavailable","Saved prices preserved.",t.hp) end
  if not visits then line("Receipt history unavailable","Check your shopping history settings.",t.muted) end
  local list=Reports.prices(visits,q.shopQuery,stock:report())
  line(q.confirmStock and "› Confirm clearing saved listings" or ("› Save listings · "..(stock.remember and "On" or "Off")),
    "This character only · new SHOP LIST reports",t.jade,false,{stock=true})
  line("Observed prices · lowest first","Listed vs paid · stock can change",t.accent,true)
  if #list==0 then return line("No matching prices","Visit a shop and request its list.",t.muted) end
  page(q,list,line,t,function(match)
    local v,r=match.visit,match.item
    local description=match.listed and ("Listed · %d sp · %d in stock · %s"):format(match.price,r.qty,r.fresh=="Yes" and "new" or "used")
      or ("Paid · %.2f sp each · %d bought"):format(match.price,r.quantity)
    line(r.name,description,t.jade,true)
    line(v.shop.." #"..v.room,stamp(v.time)..(v.area and v.area~="" and "\n"..v.area or ""))
    Reports.place(q,line,t,"shop",v)
  end)
end

-- Attribute a route to its start, never all of its proceeds to a single room.
-- Earlier versions did not keep deaths. Unknown observations do not count as wins.
function Reports.rank(entries,survival)
  local result,grouped={},{}
  for _,e in ipairs(entries or {}) do
    if e.seconds>0 and e.startRoom>0 and (e.locationKind=="mixed" or e.locationKind=="single") then
      local id=e.locationKind..e.startRoom
      local group=grouped[id]
      if not group then
        group={name=e.startName,room=e.startRoom,kind=e.locationKind,count=0,seconds=0,net=0,kills=0,survived=0,known=0}
        grouped[id]=group;result[#result+1]=group
      end
      group.count=group.count+1
      group.seconds=group.seconds+e.seconds
      group.net=group.net+e.net
      group.kills=group.kills+e.kills
      if e.deaths~=nil then
        group.known=group.known+1
        if e.deaths==0 then group.survived=group.survived+1 end
      end
    end
  end
  for _,g in ipairs(result) do
    g.rate=g.net*3600/g.seconds
    g.safe=g.known>0 and g.survived/g.known or -1
  end
  table.sort(result,function(a,b)
    if survival and a.safe~=b.safe then return a.safe>b.safe end
    if survival and a.known~=b.known then return a.known>b.known end
    if a.rate~=b.rate then return a.rate>b.rate end
    if a.seconds~=b.seconds then return a.seconds>b.seconds end
    return a.kind..a.room<b.kind..b.room
  end)
  return result
end
local function hunts(q,line,t)
  local entries=q.tools:hunts(q.key)
  if not entries then return line("Hunt history unavailable","Check Character Insights history.",t.muted) end
  local list=Reports.rank(entries,q.survival)
  line("› Sort · "..(q.survival and "Survival" or "Net silver / hour"),"Click to switch · up to 10 saved hunts",t.jade,true,{sort=true})
  line("Survival · hunts without a death","Older hunts lack death counts.\nShort samples can mislead.",t.muted)
  if #list==0 then return line("Save a timed hunt with a known location.","",t.muted) end
  for i,g in ipairs(list) do
    local name=(g.kind=="mixed" and "Route from " or "")..g.name.." #"..g.room
    local sample=g.known>0 and ("%d / %d survived (%.0f%%)"):format(g.survived,g.known,g.safe*100) or "Survival unknown"
    line(i..". "..name,("%.1f sp/hr · %.1f kills/hr"):format(g.rate,g.kills*3600/g.seconds),t.accent,true)
    line(("%d %s · %.1f min"):format(g.count,g.count==1 and "hunt" or "hunts",g.seconds/60),sample)
    Reports.place(q,line,t,"start",{shop=g.name,room=g.room})
  end
end
local render={Find=finder,Wealth=wealth,Compare=compare,Timers=Reports.timers,Ready=Reports.timers,
  Goals=goals,Gear=gear,Shops=shops,Hunts=hunts,Sessions=require("journal_view").sessions}
function Reports.draw(q,line,t)
  local fn=render[q.key and q.tab or q.filter]
  if not q.tools or not fn then return end
  if q.key and not q.sheet then line("No character data available.","",t.muted);return true end
  q.readError=nil
  fn(q,line,t)
  if q.readError then line("Some saved readings were unavailable.","Existing files preserved.",t.hp) end
  return true
end

function Reports.apply(q,a)
  local tools=q.tools
  if a.stock then
    local stock=tools.h.sheets:stock(q.sheet)
    if stock.remember and not q.confirmStock then q.confirmStock=true;return true end
    q.confirmStock=nil
    return stock:toggle()
  elseif a.cycle then return tools:cycle()
  elseif a.source then q.source=a.source;q.skip=0
  elseif a.skip then q.skip=a.skip
  elseif a.link then q.linking=not q.linking
  elseif a.first then q.first=a.first
  elseif a.second then
    if a.second==q.first then q.first=q.second end
    q.second=a.second
  elseif a.edit then q.linking=nil;return tools:edit(q.key,a.edit,a.a,a.b)
  elseif a.skill then q.skill=q.skill~=a.skill and a.skill or nil
  elseif a.practice then return tools:practice(q.key,a.name,a.practice)
  elseif a.sort then q.survival=not q.survival
  elseif a.gear then
    if a.gear==0 then q.gearA,q.gearB=nil,nil
    elseif not q.gearA or q.gearB then q.gearA,q.gearB=a.gear,nil
    elseif q.gearA~=a.gear then q.gearB=a.gear end
  elseif a.route then return tools:route(q.key,a.route) end
  return true
end
function Reports.submit(q,value)
  if type(value)~="string" or #value>100 or value:find("[%c<>]") then return nil,"Enter up to 100 characters." end
  value=value:lower():match("^%s*(.-)%s*$")
  q.skip=0;q.confirmStock=nil
  if not q.key and q.filter=="Find" then q.query=value
  elseif q.key and q.tab=="Shops" then q.shopQuery=value
  elseif q.key and q.tab=="Gear" then q.gearQuery=value
  elseif q.key and q.tab=="Goals" then
    local kind,arg=value:match("^(%a+)%s+(.+)$")
    if kind~="item" and kind~="silver" then return nil,"Enter silver 5000 or item leather mail." end
    return q.tools:edit(q.key,kind,arg)
  end
  return true
end
return Reports
