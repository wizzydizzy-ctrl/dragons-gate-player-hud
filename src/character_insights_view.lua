-- A profile-local report. Opening it, switching pages and repainting never
-- request fresh game data. The Ready page uses the last complete self list.
local Details=require("insight_details_view")
local Stances=require("stance_insights")
local panel={}
local tabs={"summary","gains","ready","shopping","combat","skills","hunting","alerts"}
local huntControls={"huntToggle","huntTime","huntReset","huntFinish","huntHistory","huntCurrent","huntClear",
  "huntCompare","huntKills","huntNet"}
local detailControls={"overview","dashboard","day","week","totals","records","skillUses","training","practicePanel",
  "prevPage","pageCount","nextPage","gainTotals","bySkill","importLogs","importScan","importApply","importCancel"}
local practiceActions={"session","lifetime","interval","restart"}
local function practicePage(page) return page=="combat" or page=="skills" end
local actions={"newer","older","preview","finish","bags","weaves","remember","forget"}
local metrics={
  {"Online time","seconds"},{"Rooms entered","visits"},{"Different rooms","unique_rooms"},
  {"Skill improvements","skill_gains"},{"Training notices","train_ready"},
  {"Stat increases","attribute_gains"},{"Fatigue increases","fatigue_gains"},
  {"Kills","kills"},{"Knockouts","knockouts"},{"Deaths","deaths"},{"Fumbles seen","fumbles"}
}
local function duration(n)
  return string.format("%dh %02dm %02ds",math.floor(n/3600),math.floor(n/60)%60,n%60)
end
local Shopping=require("shopping")
local HuntHistory=require("hunt_history")
local SkillSort=require("skill_sort")
local function amount(row)
  if row.silver==nil or (row.count and row.count>0 and row.unknown==row.count) then return "Unknown" end
  return Shopping.money(row.gold,row.silver)
end
local function when(v)
  local ok,stamp=pcall(os.date,"%b %d %H:%M",v.time)
  return ok and stamp or "Unknown date"
end
local function shoppingRows(p,shop,add)
  p.receipt=nil
  if not shop then add("Enter the world first."); return end
  local list=shop.prices or shop.visits
  local idx=math.max(1,math.min(p.index or 1,#list))
  local selected=list[idx]
  local v=selected and (selected.visit or selected)
  p.index,p.receipt=idx,v
  local label=shop.prices and "Price" or (v and v==shop.current and "Current visit" or "Receipt")
  if v then
    add(label.." "..idx.." / "..#list,when(v),"#"..(v.room>0 and v.room or "?"),true)
    add(v.shop~="" and v.shop or "Unknown room",v.area~="" and v.area or "—")
  end
  if shop.prices then
    add("Last paid · "..shop.query,"Quantity","Per item",true)
    if not selected then add("No price recorded") end
    for i,match in ipairs(shop.prices) do
      local r=match.item
      local unit=r.gold%r.quantity==0 and r.silver%r.quantity==0
      local price=unit and Shopping.money(r.gold/r.quantity,r.silver/r.quantity) or ("Lot "..amount(r))
      add((i==idx and "› " or "")..r.name,r.quantity,price)
      add(match.visit.shop,when(match.visit),"#"..match.visit.room)
    end
    return
  end
  local b=idx==1 and shop.batch or (v and v.batch)
  if b then
    add("Renewal requests","Sent","Confirmed",true)
    add("Runes",b.requested,b.confirmed)
    add("Refused",b.refused)
    add("Unanswered",b.requested-b.confirmed-b.refused)
    for _,r in ipairs(b.results) do add(r.name~="" and r.name or "Unnamed rune",r.result) end
  end
  if v then
    add("Item","Count","Amount",true)
    local verbs={buy="Bought",sell="Sold",renew="Renewed"}
    local gold,silver,unknown=0,0,0
    for _,row in ipairs(v.rows) do
      add(verbs[row.kind].." · "..row.name,row.quantity,amount(row))
      if row.kind~="sell" then
        gold=gold+(row.gold or 0); silver=silver+(row.silver or 0)
        if row.silver==nil then unknown=unknown+row.quantity end
      end
    end
    if v.overflow then
      add("First 64 lines only")
      local a,b=v.totals.buy,v.totals.renew
      gold,silver,unknown=a.gold+b.gold,a.silver+b.silver,a.unknown+b.unknown
    end
    add("Known spending",unknown>0 and gold+silver==0 and "—" or Shopping.money(gold,silver),unknown>0 and (unknown.." unpriced") or "",true)
  elseif not shop.batch then add("No receipts yet") end
  add("Known amounts","Session","Lifetime",true)
  for _,field in ipairs({{"Purchases","buy"},{"Sales","sell"},{"Renewals","renew"}}) do
    local a,b=shop.totals[field[2]],shop.lifetime and shop.lifetime[field[2]]
    add(field[1],amount(a),b and amount(b) or "—")
    if a.unknown>0 or (b and b.unknown>0) then add("Unpriced items",a.unknown,b and b.unknown or "—") end
  end
  local budget=shop.budget
  if budget then add("Visit reminder",budget.amount..(budget.unit=="gold" and "gp" or "sp")) end
  add("Shopping list","Session","",true)
  for _,item in ipairs(shop.wanted) do add(item) end
  if #shop.wanted==0 then add("No items wanted") end
  add("dghud shop find <item>")
  add("dghud shop want <item>")
  add("dghud shop remove <item>")
  add("dghud shop budget 500sp")
end

local function pendingSkills(data)
  local seen,alerts={},{}
  for _,skill in ipairs(data.ready_now or {}) do
    seen[SkillSort.canonicalName(skill.name) or skill.name]=true
  end
  for _,name in ipairs(data.ready_alerts or {}) do
    if not seen[name] then alerts[#alerts+1]=name end
  end
  return alerts
end

local function progressRows(data,add)
  local uses,levels=false,false
  for _,row in ipairs(data.skill_changes or {}) do
    if row.used then
      if not uses then add("Skill progress","Used","Left",true); uses=true end
      add(row.name,row.used,row.left)
    end
  end
  for _,row in ipairs(data.skill_changes or {}) do
    if row.to then
      if not levels then add("Level gains","From","To",true); levels=true end
      add(row.name,row.from,row.to)
    end
  end
end

local function raisesByStat(s,l,saved)
  local groups={}
  local function include(row)
    local list=groups[row.stat] or {}
    list[#list+1]=row
    groups[row.stat]=list
  end
  -- Saved session raises are the tail of lifetime. Walk those slots together
  -- so history-off raises keep their place even when timestamps tie or are absent.
  local current,history=s.raises or {},saved and l.raises or {}
  local i=#history
  for j=#current,1,-1 do
    local row=current[j]
    if not saved or row.sessionOnly then include(row)
    elseif i>0 then include(history[i]); i=i-1 end
  end
  for j=i,1,-1 do include(history[j]) end
  return groups
end

local function raiseDetails(row,format)
  local level,date="—","—"
  if row.from and row.to then level=row.from.." → "..row.to
  elseif row.from then level="From "..row.from
  elseif row.to then level="Lv "..row.to end
  if row.time then
    local ok,stamp=pcall(os.date,format,row.time)
    if ok and stamp then date=stamp end
  end
  return level,date
end

local function raiseRows(list,session,lifetime,narrow,add)
  local expected=lifetime
  for _,row in ipairs(list) do
    if row.sessionOnly then expected=expected+1 end
    add(row.skill or "Unknown skill",raiseDetails(row,narrow and "%m/%d" or "%m/%d/%y")).indent=true
  end
  if #list<math.max(session,expected) then add("Earlier raise details unavailable").indent=true end
end

local confidenceLegend="Limited 1–2 raises · Moderate 3–5 · Strong 6+"
local function bySkillRows(progress,add,narrow)
  local groups=progress and progress.groups or {}
  local scope=progress and progress.scope
  add(scope and (scope.." · Skill") or "Skill","Raises",narrow and "Sample" or "Confidence",true)
  if #groups==0 then add("No stat raises to show.") end
  for _,group in ipairs(groups) do
    local total=group.total or "—"
    local leaders=0
    for _,skill in ipairs(group.skills or {}) do
      if skill.recommended then leaders=leaders+1 end
    end
    local tie=leaders>1 and (" · "..leaders.." tied") or ""
    add((group.stat or "Unknown stat").." · "..total..(total==1 and " raise" or " raises")..tie,nil,nil,true)
    -- The report supplies all leaders, including ties, in display order.
    for _,skill in ipairs(group.skills or {}) do
      local name=skill.name or "Unknown skill"
      if skill.recommended then name=name..(narrow and " (top)" or " (recommended)") end
      add(name,skill.count or "—",skill.confidence or "—").indent=true
    end
    if (group.unknown or 0)>0 then add("Unknown source",group.unknown,"—").indent=true end
  end
end

local function importMode(data)
  local report=data and data.stat_import
  if not report or not data.active or not data.enabled or data.error then return end
  local state=report.state
  if state=="preview" and #(report.rows or {})>0 then return "apply" end
  if state=="scanning" or state=="preview" then return "cancel" end
  if state=="idle" or state=="done" or state=="error" then return "scan" end
end

local importHeadings={idle="Import stat raises",scanning="Scanning logs",preview="Preview",
  done="Import complete",error="Import failed"}
local function importRows(data,add)
  if not data.active then add("Enter the world to import logs."); return end
  if not data.enabled then add("Turn History on to import logs."); return end
  local report=data.stat_import
  local heading=report and importHeadings[report.state]
  if data.error or not heading then add("Log import unavailable."); return end
  local state=report.state
  if state~="idle" and (report.scanned or report.files) then
    heading=heading.." · "..(report.scanned or 0).." / "..(report.files or "—").." files processed"
  end
  add(heading,nil,nil,true)
  if state=="idle" then
    add("Scan logs for this character to preview stat raises. Only Apply saves changes.")
  elseif state~="error" or report.added or report.matched or report.skipped then
    local added=state=="done" and "Added " or "Add "
    local filled=state=="done" and "Filled " or "Fill "
    add(added..(report.added or 0).." · "..filled..(report.matched or 0).." · Already recorded "..(report.skipped or 0))
  end
  if report.message and report.message~="" then add(report.message) end
  if state~="preview" then return end
  if #(report.rows or {})==0 then add("No changes to apply."); return end
  add("Add increases totals. Fill supplies details for raises already counted. Older totals are matched by stat. Dates come from log filenames.")
  add("Action · Stat · Skill","Level","Log date",true)
  for _,row in ipairs(report.rows) do
    local name=(row.action or "—").." · "..(row.stat or "Unknown stat").." · "..(row.skill or "Unknown skill")
    add(name,raiseDetails(row,"%m/%d/%y %H:%M")).indent=true
  end
end

local function perHour(n,seconds)
  return seconds>0 and string.format("%.1f",n*3600/seconds) or "—"
end

local function rankedNames(counts,exclude)
  local names={}
  for name in pairs(counts) do
    if name~=exclude then names[#names+1]=name end
  end
  table.sort(names,function(a,b)
    if counts[a]==counts[b] then return a<b end
    return counts[a]>counts[b]
  end)
  return names
end

local function location(hunt)
  local name=type(hunt.startName)=="string" and hunt.startName or ""
  local id=tonumber(hunt.startRoom) or 0
  if id>0 then return (name~="" and name.." " or "").."#"..id end
  return name~="" and name or "Unknown start"
end

local function huntLocation(hunt)
  if hunt.locationKind=="unknown" then
    if (hunt.startRoom or 0)==0 then return "Unknown start" end
    return "Unknown start · First seen at "..location(hunt)
  end
  local label=hunt.locationKind=="mixed" and "Mixed · start" or hunt.locationKind=="single" and "Single room" or "Start"
  return label.." · "..location(hunt)
end

local function profit(hunt,gross)
  return hunt.net or (gross+(hunt.sold or 0)-(hunt.spent or 0))
end

local function comparisonRows(history,p,add)
  if not history or history.error then add("Hunt history unavailable."); return end
  if #history.entries==0 then add("No saved hunts yet."); return end
  local ranks=HuntHistory.compare(history.entries,p.huntMetric)
  local function section(label,list)
    if #list==0 then return end
    add(label,"Kills/hr","Net sp/hr",true)
    for i,g in ipairs(list) do
      add(i..". "..location(g),perHour(g.kills,g.seconds),perHour(g.net,g.seconds))
      add(g.hunts..(g.hunts==1 and " hunt" or " hunts").." · "..duration(g.seconds)).indent=true
    end
  end
  section("Single room",ranks.single)
  section("Mixed · by start",ranks.mixed)
  section("Start only",ranks.start)
  if ranks.unknown>0 then add("Unranked · Unknown location ("..ranks.unknown..")") end
  if ranks.untimed>0 then add("Unranked · No elapsed time ("..ranks.untimed..")") end
end

local function paginate(p,count,size)
  p.pages=math.max(1,math.ceil(count/size))
  p.pageNumber=math.max(1,math.min(p.pageNumber or 1,p.pages))
  return (p.pageNumber-1)*size+1,math.min(count,p.pageNumber*size)
end

local function action(name,key,tip,on)
  return {action=name,key=key,tip=tip,on=on}
end

local function rate(hits,misses)
  local attempts=hits+misses
  return attempts>0 and string.format("%.1f%%",100*hits/attempts) or "—"
end

local function practiceExtras(data,p,add)
  local book=data.records
  if not book or p.scope=="lifetime" then return false end
  local mode=p.extra
  local current=book[p.scope]
  if not current then return false end
  local menu=add(mode=="compare" and "Back" or "Compare",mode=="cost" and "Back" or "Upkeep",mode=="wear" and "Back" or "Gear")
  menu.buttons={}
  for i,key in ipairs({"compare","cost","wear"}) do
    menu.buttons[i]=action("practice_page",key,mode==key and "Back to combat" or
      ({"Compare practice","Spell upkeep","Gear history"})[i],mode==key)
  end
  if not mode then return false end
  if mode=="wear" then
    add("Gear history · last 20 changes",nil,nil,true)
    if #book.wear==0 then add("No changes observed yet.") end
    for _,e in ipairs(book.wear) do
      add(e.name.." · "..e.slot,nil,nil,true)
      add(e.from.." → "..e.to.." · "..duration(e.seconds))
      add(when({time=e.at}))
    end
    add("Estimated equipped time between inventory checks. Gaps over 5 minutes restart tracking.")
    return true
  end
  if mode=="cost" then
    local costs=book[p.scope.."Costs"] or {}
    local names={}
    for name in pairs(costs) do names[#names+1]=name end
    table.sort(names,function(a,b)
      if costs[a].cost~=costs[b].cost then return costs[a].cost>costs[b].cost end
      return a<b
    end)
    add("Spell","Ticks","Fatigue",true)
    for _,name in ipairs(names) do add(name,costs[name].ticks,costs[name].cost) end
    add("Total fatigue",current.upkeep,"")
    Details.costs(book.details and book.details[p.scope],costs,add)
    add("Only payments reported by the game count. A payment does not confirm how long a spell lasts.")
    return true
  end
  local saved=book.saved
  local i=math.min(p.sample or 1,math.max(#saved,1))
  local prior=saved[i]
  local controls=add("Save now",i>1 and "Newer" or "—",i<#saved and "Older" or "—")
  controls.buttons={[1]=action("practice_save",p.scope,"Save a comparison without resetting")}
  if i>1 then controls.buttons[2]=action("practice_pick",i-1,"Newer practice") end
  if i<#saved then controls.buttons[3]=action("practice_pick",i+1,"Older practice") end
  if prior then
    add("Saved "..i.."/"..#saved.." · "..when({time=prior.at}).." · "..(prior.scope=="session" and "Session" or "Since reset"))
  else add("Save a baseline, then restart practice to compare the next interval.") end
  add("Practice",p.scope=="session" and "Session" or "Reset", "Saved",true)
  local function compare(title,fn)
    add(title,fn(current),prior and fn(prior) or "—")
  end
  local function swings(r) return r.takenHits+r.takenMisses+r.takenFumbles end
  local function per100(r,value)
    return swings(r)>0 and string.format("%.1f",100*value/swings(r)) or "—"
  end
  compare("Swings faced",swings)
  compare("Blocks / hits",function(r)
    return r.blockHits and (r.blocks.." / "..r.blockHits) or "—"
  end)
  compare("Shield block rate",function(r)
    return r.blockHits and rate(r.blocks,r.blockHits-r.blocks) or "—"
  end)
  compare("Damage / 100",function(r) return per100(r,r.takenDamage) end)
  compare("Full blocks / 100",function(r) return per100(r,r.shieldFull) end)
  compare("Partial / 100",function(r) return per100(r,r.shieldPartial) end)
  compare("First Aid",function(r) return rate(r.aidSuccess,r.aidFailures) end)
  compare("Aid attempts",function(r) return r.aidAttempts end)
  if data.showLayHands then
    compare("Lay Hands",function(r) return rate(r.handsSuccess,r.handsFailures) end)
    compare("Lay Hands attempts",function(r) return r.handsAttempts end)
  end
  compare("Est. self HP gained",function(r) return r.healed end)
  compare("Upkeep fatigue",function(r) return r.upkeep end)
  local function gear(title,r)
    add(title.." · "..duration(r.seconds),nil,nil,true)
    add("Armor · "..r.armor)
    add("Shield · "..r.shield)
  end
  gear("Current",current)
  if prior then gear("Saved",prior) end
  add("Defense rates use recorded incoming attempts. Healing rates use confirmed successes and failures.")
  add(data.enabled and "Keeps your last 10 saves for this character." or "History is off. Comparisons last for this session.")
  return true
end

local function locationRows(hunt,add,p,showLayHands)
  local count=hunt.locations and #hunt.locations or 0
  if count==0 then p.roomPage=nil; return end
  -- Keep Mudlet's widget count bounded, independently of the saved hunt pager.
  local size=6
  local pages=math.ceil(count/size)
  local key=hunt.finished or "current"
  if p.roomHunt~=key then p.roomPage=nil; p.roomHunt=key end
  local page=math.min(p.roomPage or 1,pages)
  p.roomPage=page
  add("Room breakdown · net silver where collected or spent",nil,nil,true)
  if pages>1 then
    local nav=add("Rooms "..page.."/"..pages,page>1 and "Prev" or "—",page<pages and "Next" or "—")
    nav.buttons={}
    if page>1 then nav.buttons[2]=action("room_page",page-1,"Previous rooms") end
    if page<pages then nav.buttons[3]=action("room_page",page+1,"Next rooms") end
  end
  for i=(page-1)*size+1,math.min(page*size,count) do
    local e=hunt.locations[i]
    add(e.room==0 and "Other / unknown" or "Room "..e.room,"Kills","Net sp",true)
    add(e.name or "Results",e.kills,e.gross-e.spent)
    add("Damage · out / in",e.dealt,e.taken)
    if showLayHands then add("Heals · aid / hands",e.aid,e.hands)
    else add("First Aid successes",e.aid) end
  end
end

local function historyRows(history,p,add,showLayHands)
  -- The saved report is newest first. Leave the source untouched.
  local entries=history and history.entries or {}
  local count=math.min(10,#entries)
  local index=paginate(p,count,1)
  local hunt=entries[index]
  if not hunt then
    add(history and "No saved hunts yet." or "Hunt history unavailable.")
    return
  end
  local seconds,kills=hunt.seconds or 0,hunt.kills or 0
  local stamp=hunt.finished and when({time=hunt.finished}) or "Unknown date"
  add("Finished "..stamp.." · "..duration(seconds),nil,nil,true)
  add(huntLocation(hunt))
  local report=require("hunt_history").summary(hunt,showLayHands)
  add("Copy report").buttons={action("copy_hunt",report,"Copy the summary without character or location data")}
  for line in report:gmatch("[^\n]+") do add(line) end
  add("This hunt","Total","Per hour",true)
  add("Kills",kills,perHour(kills,seconds))
  local net=profit(hunt,hunt.silver or 0)
  add("Net profit (sp)",net,perHour(net,seconds))
  add("Loot (sp)",hunt.silver or 0,perHour(hunt.silver or 0,seconds))
  add("Sold (sp)",hunt.sold or 0,perHour(hunt.sold or 0,seconds))
  add("Spent (sp)",hunt.spent or 0,perHour(hunt.spent or 0,seconds))
  locationRows(hunt,add,p,showLayHands)
  add("Personal records","Total","Per hour",true)
  add("Most kills",history.bestKills or "—",history.bestRate and string.format("%.1f",history.bestRate) or "—")
  add("Best silver/hour","—",history.bestSilverRate and string.format("%.1f",history.bestSilverRate) or "—")
  add("Start location","Net (sp)","Net/hr",true)
  for i=1,count do
    local entry=entries[i]
    local value=profit(entry,entry.silver or 0)
    local label=entry.locationKind=="unknown" and "Unknown start" or location(entry)
    if entry.locationKind=="mixed" then label="Mixed · "..label end
    add((i==index and "› " or "")..i..". "..label,value,perHour(value,entry.seconds or 0))
  end
end

local function eta(skill)
  if skill.remain==0 then return "Ready" end
  if not skill.minutes then return "—" end
  local m=math.ceil(skill.minutes)
  if m<60 then return "~"..math.max(1,m).."m" end
  if m>=1440 then return "~"..math.ceil(m/1440).."d" end
  return string.format("~%dh %02dm",math.floor(m/60),m%60)
end

local function trainingRows(training,p,add,records,outcomes,showLayHands)
  local list=training and training.rows or {}
  -- The report already orders pins first, including pins on later pages.
  local first,last=paginate(p,#list,5)
  if #list==0 then
    add(training and "Waiting for a skill list." or "Training data unavailable.")
    return
  end
  add("Skill · level","Uses left","Pin",true)
  for i=first,last do
    local skill=list[i]
    local disabled=not skill.pinned and SkillSort.skillId(skill.name)==SkillSort.DODGING
    local row=add(skill.name.." · "..(skill.level or "—"),skill.remain or "—",disabled and "—" or (skill.pinned and "Unpin" or "Pin"))
    if not disabled then row.buttons={[3]={action="pin_skill",key=skill.name,on=skill.pinned,
      tip=(skill.pinned and "Unpin " or "Pin ")..skill.name}} end
    local rate=skill.rate and string.format("%.1f/hr",skill.rate) or "—"
    add("Pace · ETA",rate,eta(skill))
    if skill.used then add("Uses since reset",skill.used,skill.stale and "Stale" or "") end
    if records then
      local goal=records.goals[skill.name]
      local reached=goal and skill.level>=goal
      local title=goal and ((reached and "Reached " or "Goal ")..goal) or "Level goal"
      local lower=goal and (goal<=skill.level+1 and "Clear" or "−1")
      local change=add(title,lower or "—","+1")
      change.buttons={[3]=action("goal_up",skill.name,"Raise target level for "..skill.name)}
      if lower then change.buttons[2]=action("goal_down",skill.name,"Lower or clear target level for "..skill.name) end
    end
  end
  if not training.seconds then return end
  add("Practice since reset",duration(training.seconds),"",true)
  add("Confirmed uses",training.used or 0,"")
  local f=training.fatigue
  if f then
    add("Fatigue lost / regained",f.spent,f.recovered)
    add("Observed across all activities. Recovery between readings can mask some fatigue use.")
  else add("Waiting for paired fatigue readings.") end
  local scope=outcomes and outcomes.interval
  if not scope then return end
  local heading=false
  for _,pair in ipairs({{"disarm","Disarming"},{"aid","First Aid"},{"hands","Channeling (lay hands)"},{"turn","Turn Undead"}}) do
    local won,failed,unarmed,attempts=0,0,0,0
    for _,r in pairs(scope[pair[1]] or {}) do
      attempts=attempts+r.attempts
      won=won+r.success
      failed=failed+r.fails
      unarmed=unarmed+(r.unarmed or 0)
    end
    if attempts>0 and (pair[1]~="hands" or showLayHands) then
      if not heading then add("Skill results","Success","Failed",true);heading=true end
      add(pair[2],won,failed)
      if unarmed>0 then add("Already unarmed",unarmed,"") end
      if attempts>won+failed+unarmed then add("Unconfirmed",attempts-won-failed-unarmed,"") end
    end
  end
  if heading then add("Skill uses come from SKILLS. A failed attempt can still advance a skill.") end
end

local alerts={
  {"hp","Low HP","%"},{"fatigue","Low fatigue","%"},{"gear","Gear condition"},
  {"runes","Low rune weaves",""},{"hunger","Hunger"},{"thirst","Thirst"},
  {"ready","Ready to train"},{"recovery","Full recovery"}
}
local modeNames={off="Off",visual="Visual",sound="Sound"}
local function alertRows(settings,add)
  if not settings or not settings.modes then add("Alert settings unavailable."); return end
  add("Alert","Mode","Limit",true)
  for _,def in ipairs(alerts) do
    local key,label,unit=def[1],def[2],def[3]
    local mode=settings.modes[key] or "off"
    local limit=unit and settings.thresholds and settings.thresholds[key]
    local row=add(label,modeNames[mode] or "—",limit and limit..unit or "—")
    row.buttons={[2]={action="alert_mode",key=key,on=mode~="off",
      tip=label.." · Cycle Off, Visual and Sound. Sound includes a visual alert."}}
    if limit then
      row.buttons[3]={action="alert_threshold",key=key,
        tip=label.." · Change threshold ("..limit..(unit=="%" and "%" or " weaves")..")"}
    end
  end
end

local periods={
  day={"Daily","Today","Yesterday","today","yesterday"},
  week={"Rolling week","Last 7d","Prior 7d","week","priorWeek"},
  totals={"Totals","Session","Lifetime","session","lifetime"},
  records={"Daily records","Today","Best day","today","records"}
}
local dashboardMetrics={
  {"Time","seconds"},{"Kills","kills"},{"Hits","hits"},{"Misses","misses"},
  {"Damage","damage"},{"Healing","healing"},{"Skill uses","uses"}
}
local function dashboardRows(d,p,add)
  if not d then add("Dashboard unavailable."); return end
  local period=periods[p.period]
  local a,b=d[period[4]],d[period[5]]
  local function display(n,key)
    if not n then return "—" end
    if key~="seconds" then return n end
    if p.width<440 and n>=3600 then return string.format("%dh %02dm",math.floor(n/3600),math.floor(n/60)%60) end
    return n<3600 and string.format("%dm %02ds",math.floor(n/60),n%60) or duration(n)
  end
  add(period[1],period[2],period[3],true)
  for _,field in ipairs(dashboardMetrics) do
    local label,key=field[1],field[2]
    local x,y=a and a[key],b and b[key]
    if x and y and (p.period=="day" or p.period=="week") then
      local delta=x-y
      label=label.." ("..(delta>0 and "+" or delta<0 and "−" or "")..display(math.abs(delta),key)..")"
    end
    add(label,display(x,key),display(y,key))
  end
  -- Daily maxima can come from different days and cannot form a rate.
  if p.period=="records" then return end
  local function hourly(stats,key)
    return stats and stats[key] and perHour(stats[key],stats.seconds or 0) or "—"
  end
  add("Per hour",period[2],period[3],true)
  for _,field in ipairs(dashboardMetrics) do
    local key=field[2]
    if key~="seconds" then add(field[1],hourly(a,key),hourly(b,key)) end
  end
end

local function huntingRows(hunt,add,narrow,p,showLayHands)
  local function metric(label,n)
    n=n or 0
    add(label,n,perHour(n,hunt.seconds or 0))
  end
  local kills=hunt.kills or 0
  if hunt.locationKind or (hunt.startRoom or 0)~=0 or (hunt.startName or "")~="" then add(huntLocation(hunt)) end
  add("This hunt","Total","Per hour",true)
  metric("Kills",kills)
  metric("Estimates included",hunt.inferred)
  if (hunt.inferred or 0)>0 then
    add("Estimates use a foe's death message after your hit.")
  end
  metric("Corpses stripped",hunt.loot)
  metric("Rooms entered",hunt.rooms)

  -- Coins from containers picked up on this hunt are already in gold/silver.
  local value=(hunt.gold or 0)*100+(hunt.silver or 0)
  add(narrow and "Coins (1gp = 100sp)" or "Coins (1 gold = 100 silver)","Total","Per hour",true)
  metric("Gold",hunt.gold)
  metric("Silver",hunt.silver)
  metric("Value in silver",value)
  add("Avg silver / kill",kills>0 and string.format("%.1f",value/kills) or "—")
  metric("Sold (sp)",hunt.sold)
  metric("Spent (sp)",hunt.spent)
  metric("Net profit (sp)",profit(hunt,value))
  add("Hunt bags (included)","Total","Per hour",true)
  metric("Bag gold",hunt.bagGold)
  metric("Bag silver",hunt.bagSilver)

  add("Combat","Total","Per hour",true)
  metric("Hits",hunt.hits)
  metric("Misses",hunt.misses)
  metric("Damage taken",hunt.takenDamage)
  metric("Deaths",hunt.deaths)
  metric("Skill uses observed",hunt.skillUses or 0)
  metric("Gear condition drops",hunt.gearChanges or 0)
  metric("First Aid successes",hunt.aidSuccess)
  if showLayHands then metric("Lay Hands successes",hunt.handsSuccess) end
  if (hunt.practiceTargets or 0)>0 then
    metric("Practice targets",hunt.practiceTargets)
    add("Destroyed practice targets don't count as kills.")
  end

  locationRows(hunt,add,p,showLayHands)
  local targets=hunt.targets or {}
  -- Unidentified kills still count toward the hunt, but aren't a creature name.
  local names=rankedNames(targets,"other")
  add("Known creatures","Kills","Per hour",true)
  for _,name in ipairs(names) do metric(name,targets[name]) end
  if #names==0 then add("No creatures identified yet.") end
end

local function practiceRows(page,stats,scope,add,recent,showLayHands)
  if not stats then
    add(scope=="lifetime" and "Lifetime unavailable" or "No data yet")
    return
  end
  local seconds=stats.seconds or 0
  local function hourly(n,elapsed)
    return perHour(n,elapsed or seconds)
  end
  if page=="skills" then
    local uses=stats.uses or {}
    add("Skill","Uses","Uses/hour",true)
    local names=SkillSort.prioritize(rankedNames(uses))
    for _,name in ipairs(names) do add(name,uses[name],hourly(uses[name])) end
    if #names==0 then add("No skills recorded") end
    return
  end

  local function average(total,count)
    return count>0 and string.format("%.1f",total/count) or "—"
  end
  local hits,misses=stats.hits or 0,stats.misses or 0
  local taken,avoided=stats.takenHits or 0,stats.takenMisses or 0
  local measured,received=stats.damagingHits or 0,stats.takenAmounts or 0
  add("Combat","Outgoing","Incoming",true)
  add("Hits",hits,taken)
  add("Misses",misses,avoided)
  add("Hit rate",rate(hits,misses),rate(taken,avoided))
  add("Hits/hour",hourly(hits),hourly(taken))
  add("Misses/hour",hourly(misses),hourly(avoided))
  add("Avg dmg / measured hit",average(stats.damage or 0,measured),average(stats.takenDamage or 0,received))
  add("Measured hits",measured,received)
  local function measuredValue(total,n)
    if (n or 0)>0 then return total or 0 end
    return "—"
  end
  add("Damage total",measuredValue(stats.damage,measured),measuredValue(stats.takenDamage,received))
  add("Damage/hour",measuredValue(hourly(stats.damage or 0),measured),
    measuredValue(hourly(stats.takenDamage or 0),received))
  local function dps(damage,elapsed,count)
    if not damage or (count or 0)==0 or (elapsed or 0)<=0 then return "—" end
    if damage>0 and damage/elapsed<0.01 then return "<0.01" end
    return string.format("%.2f",damage/elapsed)
  end
  add("Reported DPS (online)",dps(stats.damage,seconds,measured),dps(stats.takenDamage,seconds,received))
  add("Largest hit",measuredValue(stats.peakDamage,stats.peaks),measuredValue(stats.takenPeak,stats.takenPeaks))
  add("Fumbles",stats.fumbles or 0,stats.takenFumbles or 0)

  add("Efficiency","Count","Per hour",true)
  add("Attack attempts",hits+misses,hourly(hits+misses))
  -- Lifetime totals may predate the four combat notices.
  local function efficiency(label,count)
    add(label,count or 0,hourly(count or 0,stats.efficiencySeconds or 0))
  end
  efficiency("Move closer notices",stats.closing)
  efficiency("Retreat notices",stats.retreats)
  efficiency("Low fatigue warnings",stats.lowFatigue)
  efficiency("No energy notices",stats.noEnergy)

  if scope=="lifetime" then
    add("Weapon comparisons are available in Session and Since Reset.")
  else
    add("Weapon / attack","Accuracy","DPS",true)
    local weapons=stats.weapons or {}
    if #weapons==0 then add("Waiting for a named weapon or natural attack.") end
    for _,w in ipairs(weapons) do
      local h,m=w.hits or 0,w.misses or 0
      local name=w.name:gsub("^%l",string.upper)
      add(name,rate(h,m),dps(w.timedDamage,w.seconds,w.timedHits)).indent=true
      local basis=h.."/"..(h+m).." hits"
      if (w.measured or 0)>0 then
        basis=basis.." · "..w.damage.." damage ("..w.measured.." measured)"
      elseif h>0 then basis=basis.." · Damage unreported" end
      if (w.timedHits or 0)>0 then
        basis=basis..string.format(" · DPS sample %d damage in %.1fs",w.timedDamage,w.seconds)
      end
      local drop=(w.drops or 0)>0 and (average(w.fatigue,w.drops).." (n="..w.drops..")") or "—"
      add(basis.." · Avg fatigue drop "..drop).indent=true
    end
    if #weapons>0 then
      add("Weapon DPS uses gaps of 1–10s between attacks with the same weapon. Misses count. Hits without amounts exclude that gap.")
      add("Fatigue averages observed GMCP drops within 2s of an attack. Other actions and recovery can affect them.")
    end
  end

  add("Defense","Full","Partial",true)
  add("Shield defenses",stats.shieldFull or 0,stats.shieldPartial or 0)
  add("Absorption messages",stats.absorbedFull or 0,stats.absorbedPartial or 0)

  -- Older histories may include First Aid outcomes from before HP tracking.
  local detailSeconds,healSeconds=stats.detailSeconds or 0,stats.healSeconds or 0
  local function outcomes(prefix,elapsed,attemptLabel,successLabel,failureLabel)
    local attempts=stats[prefix.."Attempts"] or 0
    local successes=stats[prefix.."Success"] or 0
    local failures=stats[prefix.."Failures"] or 0
    add(attemptLabel,attempts,hourly(attempts,elapsed))
    add(successLabel,successes,hourly(successes,elapsed))
    add(failureLabel,failures,hourly(failures,elapsed))
    if attempts>successes+failures then add("Unconfirmed",attempts-successes-failures,"—") end
    add("Success rate",rate(successes,failures),"")
  end
  add("Recovery","Count","Per hour",true)
  outcomes("aid",detailSeconds,"First Aid attempts","Successful treatments","Failed treatments")
  add("Other heals received",stats.restored or 0,hourly(stats.restored or 0,detailSeconds))
  if showLayHands then
    add("Self Lay Hands","Count","Per hour",true)
    outcomes("hands",healSeconds,"Lay Hands attempts","Lay Hands successes","Lay Hands failures")
  end
  local function healing(label,aid,hands,heading)
    add(label,aid,showLayHands and hands or "",heading)
  end

  healing("Self healing","First Aid","Lay Hands",true)
  healing("Wounds mended",stats.aidWounds or 0,stats.handsWounds or 0)
  local parts=recent and recent.parts and recent.parts[scope]
  if parts then
    for _,part in ipairs({"head","torso","left arm","right arm","left leg","right leg","other"}) do
      local counts=parts[part]
      if counts and (showLayHands or (counts.aid or 0)>0) then healing("  "..part,counts.aid,counts.hands) end
    end
  end
  healing("Capped at full HP",stats.aidCapped or 0,stats.handsCapped or 0)
  local function unmeasured(prefix)
    return math.max(0,(stats[prefix.."Success"] or 0)-(stats[prefix.."Samples"] or 0)-(stats[prefix.."Capped"] or 0))
  end
  healing("HP not measured",unmeasured("aid"),unmeasured("hands"))
  if scope~="lifetime" and recent and (recent.aid or showLayHands and recent.hands) then
    local function reading(sample)
      if not sample then return "—" end
      return sample.note or (sample.before.." → "..sample.after..(sample.capped and " (full)" or ""))
    end
    healing("Last heal HP",reading(recent.aid),reading(recent.hands))
    local reasons={["Wound only"]="Wound healed without an HP result",["No HP gain"]="No gain in sample window",["Mixed HP"]="Other HP changes nearby",
      ["Old HP"]="Baseline too old",["No vitals"]="No baseline HP",["Full HP"]="Already at full HP",
      Overlap="Overlapping treatments",Failed="Treatment failed",Waiting="Waiting for HP update",
      Damage="Damage during healing",Unpaired="Unmatched HP change",["No result"]="No confirmed result"}
    for _,kind in ipairs(showLayHands and {"aid","hands"} or {"aid"}) do
      local why=recent[kind] and reasons[recent[kind].note]
      if why then add(kind=="aid" and "First Aid" or "Lay Hands",why,"") end
    end
  end
  healing("Capped HP gained",measuredValue(stats.aidCappedHP,stats.aidCapped),
    measuredValue(stats.handsCappedHP,stats.handsCapped))

  local function estimates(prefix)
    local minimum=stats[prefix.."Min"] or 0
    local samples=minimum>0 and stats[prefix.."Samples"] or 0
    local total=stats[prefix.."Total"] or 0
    return {samples=samples,min=measuredValue(minimum,samples),avg=average(total,samples),
      max=measuredValue(stats[prefix.."Max"],samples),total=measuredValue(total,samples),
      minute=healSeconds>0 and samples>0 and string.format("%.2f",60*total/healSeconds) or "—",
      hourly=measuredValue(hourly(total,healSeconds),samples)}
  end
  local aid,hands=estimates("aid"),estimates("hands")
  healing("Est. total HP",aid.total,hands.total)
  healing("Est. HP/min online",aid.minute,hands.minute)
  healing("Est. HP/hour",aid.hourly,hands.hourly)
  healing("Clean gains only","First Aid","Lay Hands",true)
  healing("Isolated samples",aid.samples,hands.samples)
  healing("Est. min HP",aid.min,hands.min)
  healing("Avg HP / success",aid.avg,hands.avg)
  healing("Est. max HP",aid.max,hands.max)

  if (stats.doneAmounts or 0)>0 or (stats.receivedAmounts or 0)>0 then
    add("Healing","Done","Received",true)
    add("Reported HP",measuredValue(stats.healingDone,stats.doneAmounts),
      measuredValue(stats.healingReceived,stats.receivedAmounts))
  end

  local function breakdown(label,values)
    local keys,sum={},0
    for name,n in pairs(values or {}) do
      if n>0 then keys[#keys+1]=name; sum=sum+n end
    end
    if sum==0 then return end
    table.sort(keys,function(a,b)
      if values[a]==values[b] then return a<b end
      return values[a]>values[b]
    end)
    add(label,"Damage","Share",true)
    for _,name in ipairs(keys) do
      add((name:gsub("^%l",string.upper)),values[name],string.format("%.1f%%",100*values[name]/sum))
    end
  end
  breakdown("Damage by location",stats.locations)
  breakdown("Damage by type",stats.types)
end

local function stanceRows(data,page,p,add)
  local book=data.stances
  if not book or p.extra or p.metric then return end
  local selected=p.stancePage==page
  local label=selected and "‹ Back" or "Stances"
  local line=add(label,"Current",book.current)
  line.buttons={action("stance_page",page,selected and "Back to totals" or "Compare by stance",selected)}
  if book.error then add(book.error) end
  if not selected then return end
  local scope=book[p.scope]
  if not scope then add("Turn History on for saved stance totals.");return true end
  local combat=page=="combat"
  if not next(scope) then add("Waiting for stance data in this period.");return true end
  if combat then
    add("Stance","Hit rate","Hit by",true)
    for _,name in ipairs(Stances.order) do
      local r=scope[name]
      if r and r.hits+r.misses+r.takenHits+r.takenMisses>0 then
        add(name,rate(r.hits,r.misses),rate(r.takenHits,r.takenMisses))
      end
    end
    add("Rates use confirmed outcomes. Hit by shows how often incoming attacks landed.")
    Details.stanceBlocks(data.outcomes and data.outcomes[p.scope],add)
  else
    add("A change between SKILLS readings counts as mixed. Rates use time spent in each confirmed stance.")
  end
  for _,name in ipairs(Stances.order) do
    local r=scope[name]
    if r and (name~="Unknown" or combat or next(r.uses)) then
      local unknown=name=="Unknown"
      local title=unknown and (combat and "Unknown stance" or "Mixed / unknown") or name.." · "..duration(r.seconds)
      if combat then
        add(title,"Dealt","Taken",true)
        add("Hits",r.hits,r.takenHits)
        add("Misses",r.misses,r.takenMisses)
        add("Damage",r.damagingHits>0 and r.damage or "—",r.takenAmounts>0 and r.takenDamage or "—")
        local function avg(n,k) return k>0 and string.format("%.1f",n/k) or "—" end
        add("Avg dmg / measured hit",avg(r.damage,r.damagingHits),avg(r.takenDamage,r.takenAmounts))
        add("Fumbles",r.fumbles,"")
        add("Shield defenses","",r.shieldFull+r.shieldPartial)
        add("Low fatigue warnings",r.lowFatigue,"")
        add("Retreats",r.retreats,"")
      else
        add(title,"Uses","Uses/hour",true)
        local names=SkillSort.prioritize(rankedNames(r.uses))
        for _,skill in ipairs(names) do
          local n=r.uses[skill]
          add(skill,n,unknown and "—" or perHour(n,r.seconds))
        end
        if #names==0 then add("No observed uses") end
      end
    end
  end
  return true
end

local function rows(data,page,p,stats)
  local result={}
  local function add(a,b,c,heading)
    local row={a,b,c,heading}
    result[#result+1]=row
    return row
  end
  if page=="alerts" then alertRows(data.alerts,add); return result end
  if p.subview=="bySkill" then bySkillRows(data.stat_progress,add,p.width<440); return result end
  if p.subview=="importLogs" then importRows(data,add); return result end
  if p.subview=="dashboard" then dashboardRows(data.dashboard,p,add); return result end
  if p.subview=="training" then trainingRows(data.training,p,add,data.records,data.outcomes,data.showLayHands); return result end
  if p.subview=="huntCompare" then comparisonRows(data.hunt_history,p,add); return result end
  if p.subview=="huntHistory" then historyRows(data.hunt_history,p,add,data.showLayHands); return result end
  if page=="shopping" then shoppingRows(p,data.shopping,add); return result end
  if page=="hunting" then huntingRows(data.hunt or {},add,p.width<440,p,data.showLayHands); return result end
  if practicePage(page) and stanceRows(data,page,p,add) then return result end
  if page=="combat" and Details.show(data,p,add,action) then return result end
  if page=="combat" and practiceExtras(data,p,add) then return result end
  if practicePage(page) then practiceRows(page,stats,p.scope,add,data.recent_heals,data.showLayHands); return result end
  if page=="ready" then
    if data.skills_known then
      add("Skill","Level","Number",true)
      for _,skill in ipairs(data.ready_now) do add(skill.name,skill.level,skill.id or "—") end
      if #data.ready_now==0 then add("No skills at zero uses") end
    end
    local pending=pendingSkills(data)
    if #pending>0 then
      add("New notices","Check","Number",true)
      for _,name in ipairs(pending) do add(name,"skill",SkillSort.skillId(name) or "—") end
    end
    return result
  end
  local s,l=data.session or {},data.lifetime or {}
  local saved=data.enabled and not data.error
  local function line(name,key,source,total)
    local a,b=source[key] or 0,total[key] or 0
    if key=="seconds" then a,b=duration(a),duration(b) end
    add(name,a,saved and b or "—")
  end
  if page=="summary" then
    add("Activity","Session","Lifetime",true)
    for _,field in ipairs(metrics) do line(field[1],field[2],s,l) end
    if data.active then
      local pending=pendingSkills(data)
      add("Training","At zero","To check",true)
      add("Skills",data.skills_known and #data.ready_now or "—",#pending)
      if data.shopping and data.shopping.totals then
        local totals=data.shopping.totals
        add("This session","Items","Known",true)
        for _,field in ipairs({{"Purchases","buy"},{"Sales","sell"},{"Renewals","renew"}}) do
          local t=totals[field[2]]
          add(field[1],t.count,amount(t))
          if t.unknown>0 then add("Unpriced",t.unknown,"—") end
        end
      end
    end
  else
    progressRows(data,add)
    local raises=raisesByStat(s,l,saved)
    result.hasRaises=next(raises)~=nil
    for _,def in ipairs({{"Skill gains","skills"},{"Stat gains","attributes"},{"Ready notices","ready"}}) do
      local a,b=s[def[2]] or {},l[def[2]] or {}
      local names={}
      for key in pairs(a) do names[#names+1]=key end
      if saved then for key in pairs(b) do if a[key]==nil then names[#names+1]=key end end end
      table.sort(names)
      if def[2]~="attributes" then names=SkillSort.prioritize(names) end
      add(def[1],"Session","Lifetime",true)
      for _,key in ipairs(names) do
        line(key,key,a,b)
        if def[2]=="attributes" then
          raiseRows(raises[key] or {},a[key] or 0,saved and b[key] or 0,p.width<440,add)
        end
      end
      if #names==0 then add("None recorded") end
    end
  end
  return result
end

function panel.attach(View,helpers)
  local label,place,safe=helpers.label,helpers.place,helpers.safeText
  local function put(widget,value,font)
    local text=View.withFont(value,font)
    if widget.insights_text~=text then widget:echo(text); widget.insights_text=text end
  end
  -- Labels are reused across pages. Bind actions only to the currently painted
  -- control, and retire old callbacks when a row moves or becomes plain text.
  local function bind(view,p,item,action)
    local old=item.insights_action
    if not action then item.insights_action=nil; return end
    if old and old.action==action.action and old.key==action.key and old.character==p.character then return end
    action.character=p.character
    item.insights_action=action
    item:setClickCallback(function()
      if view.disposed or not view.character_insights_visible or view.character_panel~=p
        or not item.insights_active or item.insights_action~=action then return false end
      local pin=action.action=="pin_skill"
      local goal=action.action=="goal_up" or action.action=="goal_down"
      if pin or goal then
        if view.character_page~="skills" or p.subview~="training" then return false end
      elseif action.action=="copy_hunt" then
        if view.character_page~="hunting" or p.subview~="huntHistory" then return false end
        local ok,copied=pcall(view.copy_text_callback,action.key)
        p.warning=ok and copied and "Hunt report copied." or "Clipboard unavailable."
        return view:renderCharacterInsights()
      elseif action.action=="stance_page" then
        if not practicePage(view.character_page) or action.key~=view.character_page then return false end
        if p.stancePage==action.key then p.stancePage=nil else p.stancePage=action.key end
        return view:renderCharacterInsights(true)
      elseif action.action=="metric_page" or action.action=="level_a" or action.action=="level_b" then
        if view.character_page~="combat" then return false end
        if action.action=="metric_page" then
          if p.metric==action.key then p.metric=nil else p.metric=action.key end
          p.extra,p.levelA,p.levelB=nil,nil,nil
        elseif action.action=="level_a" then p.levelA=action.key
        else p.levelB=action.key end
        return view:renderCharacterInsights(action.action=="metric_page")
      elseif action.action=="room_page" then
        if view.character_page~="hunting" or (p.subview and p.subview~="huntHistory") then return false end
        p.roomPage=action.key
        return view:renderCharacterInsights()
      elseif action.action:match("^practice_") then
        if view.character_page~="combat" or p.scope=="lifetime" then return false end
        if action.action=="practice_page" then
          if p.extra==action.key then p.extra=nil else p.extra=action.key end
          p.warning=nil
          return view:renderCharacterInsights(true)
        end
        if p.extra~="compare" then return false end
        if action.action=="practice_pick" then
          p.sample=action.key
          return view:renderCharacterInsights()
        end
      elseif view.character_page~="alerts" then return false end
      local ok,err=view.options_action_callback(action.action,action.key)
      p.warning=nil
      if not ok then p.warning=err or "Could not save the change."
      elseif action.action=="practice_save" then p.sample=1
      elseif pin then p.pageNumber=1 end
      view:renderCharacterInsights()
    end)
  end
  -- Some label backends need explicit breaks. Escape each piece after
  -- splitting so the break can never land inside an HTML entity.
  local function wrapLabel(value,limit,indent,splitWords)
    local rest=tostring(value or "")
    local pad=indent and "&nbsp;&nbsp;" or ""
    if #rest<=limit then return pad..safe(rest),1 end
    local parts={}
    while #rest>limit do
      local cut=rest:sub(1,limit):match("^.*() ")
      -- A skill or file name may fill a line. Keep UTF-8 characters intact.
      if not cut and (indent or splitWords) then
        cut=limit
        while cut>0 and rest:sub(cut+1,cut+1):match("[\128-\191]") do cut=cut-1 end
      end
      if not cut or cut==0 then break end
      parts[#parts+1]=safe(rest:sub(1,cut))
      rest=rest:sub(cut+1)
    end
    parts[#parts+1]=safe(rest)
    return pad..table.concat(parts,"<br>"..pad),#parts
  end
  local function retire(item)
    if item.insights_active then item:hide(); item.insights_active=false end
    item.insights_action=nil
  end
  local function buttonStyle(t,on,disabled)
    local ink=disabled and (t.muted or "#98a59c") or (on and t.jade or t.text)
    return "background:"..(on and "#264638" or "#141f19")..";color:"..ink..";border:1px solid "..(on and t.jade or t.border)..";border-radius:4px;"
  end
  -- A small non-modal companion to Training Assistant. Reuse the game clock
  -- callback and the confirmed practice readings, never issue a SKILLS read.
  function View:hidePracticePanel()
    self.practice_visible=false
    local q=self.practice_panel
    if q then q.drag=nil; q.painted=nil; q.box:hide() end
    return true
  end

  -- A Geyser container does not own a native window. Newly created chat
  -- tabs can take clicks from the floating labels even after the first show.
  function View:raisePracticePanel()
    local q=self.practice_panel
    if not q or not q.painted or not self.practice_visible or self.disposed or self:overlayOpen() then return end
    for _,item in ipairs(q.controls) do
      if item.raise then item:raise(false) end
    end
  end

  local function position(q,x,y)
    q.x=math.floor(math.max(0,math.min(x,q.maxX)))
    q.y=math.floor(math.max(0,math.min(y,q.maxY)))
    q.box:move(q.x,q.y)
  end

  local function mini(view)
    local g,t=view.geyser,view.settings.theme
    local q={pageNumber=1}
    q.box=g.Container:new({name="DGHUD.Practice",x=0,y=0,width=260,height=100},view.root)
    local function visible() return not view.disposed and view.practice_visible and q.painted and not view:overlayOpen() end
    local function control(key,click)
      local item=label("DGHUD.Practice."..key,q.box,buttonStyle(t,false),g)
      q[key]=item
      if click then item:setClickCallback(function(event) if visible() then click(event) end end) end
    end
    local function move(n) q.pageNumber=q.pageNumber+n; view:renderPracticePanel() end
    control("body")
    control("title",function(e)
      if e and e.x and e.y and require("world_embed").leftButton(e) then
        view:raisePracticePanel()
        q.drag={x=e.x,y=e.y,gx=e.globalX,gy=e.globalY,x0=q.x,y0=q.y}
      end
    end)
    if q.title.setMoveCallback and q.title.setReleaseCallback then
      q.title:setMoveCallback(function(e)
        local d=q.drag
        if not d or not visible() or not require("world_embed").dragHeld(e,d.left) then q.drag=nil; return end
        if e.x and e.y then
          position(q,d.gx and e.globalX and d.x0+e.globalX-d.gx or q.x+e.x-d.x,
            d.gy and e.globalY and d.y0+e.globalY-d.gy or q.y+e.y-d.y)
        end
      end)
      q.title:setReleaseCallback(function() q.drag=nil end)
      if q.title.setOnLeave then q.title:setOnLeave(function() if q.drag then q.drag.left=true end end) end
    end
    if q.title.setToolTip then q.title:setToolTip("Drag to move. Timer since practice reset.") end
    local function close()
      if visible() then view:hidePracticePanel() end
    end
    control("close")
    q.close:setClickCallback(close)
    if q.close.setReleaseCallback then q.close:setReleaseCallback(close) end
    if q.close.setToolTip then q.close:setToolTip("Close Practice (dghud practice close)") end
    control("filter",function() q.ready=not q.ready; q.pageNumber=1; view:renderPracticePanel() end)
    control("prev",function() move(-1) end)
    control("next",function() move(1) end)
    control("edit",function()
      view:hidePracticePanel()
      if view:showCharacterInsights("skills") then
        view.character_panel.subview="training"
        view:renderCharacterInsights(true)
      end
    end)
    q.controls={q.body,q.title,q.edit,q.filter,q.prev,q.next,q.close}
    return q
  end

  function View:renderPracticePanel()
    if not self.practice_visible or self.disposed or not self.layout then return end
    local l,q=self.layout,self.practice_panel
    local w=math.min(282,l.window_width-8)
    local space=l.window_height-42
    if self:overlayOpen() or w<206 or space<104 then
      if q and q.painted then q.drag=nil; q.box:hide(); q.painted=nil end
      return
    end
    local data=self.options_action_callback("practice_panel")
    if not data then return self:hidePracticePanel() end
    if not q then q=mini(self); self.practice_panel=q end
    local t,rows=self.settings.theme,{}
    for _,r in ipairs(data.rows) do
      if r.pinned and (not q.ready or (r.remain==0 and not r.stale)) then rows[#rows+1]=r end
    end
    local size=math.min(4,math.floor((space-58)/42))
    local first,last=paginate(q,#rows,size)
    local lines={}
    for i=first,last do
      local r=rows[i]
      local state=r.stale and "Stale" or eta(r)
      local color=r.stale and t.muted or r.remain==0 and t.jade or t.accent
      local pace=r.rate and string.format(" · %.1f/hr",r.rate) or ""
      local name=r.name
      if #name>24 then name=name:sub(1,22).."…" end
      lines[#lines+1]="<b>"..safe(name).." · L"..r.level.."</b><br>"..r.remain.." left"..pace..
        " · <span style='color:"..color.."'>"..state.."</span>"
    end
    if not lines[1] then
      lines[1]=q.ready and "No pinned skills ready." or #data.rows==0 and "Waiting for SKILLS." or "Use Edit to pin skills."
    end
    local h=58+42*#lines
    q.maxX,q.maxY=l.window_width-w,space-h
    if not q.painted or w~=q.width or h~=q.height or l.window_width~=q.sw or l.window_height~=q.sh then
      q.width,q.height,q.sw,q.sh=w,h,l.window_width,l.window_height
      q.box:resize(w,h)
      position(q,q.x or (q.maxX-(l.right or 0)-6),q.y or ((l.top or 0)+6))
      q.box:show()
      place(q.title,0,0,w-37,25); place(q.close,w-36,0,36,25)
      place(q.body,0,26,w,h-53)
      place(q.edit,0,h-26,44,26); place(q.filter,45,h-26,w-103,26)
      place(q.prev,w-57,h-26,28,26); place(q.next,w-28,h-26,28,26)
      q.painted=true
    end
    local function caption(item,text) put(item,"<center>"..text.."</center>",w<246 and 10 or 12) end
    caption(q.title,"Practice · "..duration(data.seconds))
    caption(q.body,table.concat(lines,"<br><br>"))
    caption(q.filter,(q.ready and "Ready" or "Pinned").." · "..q.pageNumber.."/"..q.pages)
    caption(q.prev,"‹"); caption(q.next,"›"); caption(q.edit,"Edit")
    put(q.close,"<center><b>×</b></center>",16)
    self:raisePracticePanel()
  end

  local function create(view)
    local t,g=view.settings.theme,view.geyser
    local p={cells={},scope="session",period="day",pageNumber=1}
    view.character_panel=p
    p.shade=label("DGHUD.Character.Shade",view.root,"background:rgba(0,0,0,0.65);",g)
    p.box=g.Container:new({name="DGHUD.Character.Panel",x=0,y=0,width=560,height=480},view.root)
    p.bg=label("DGHUD.Character.Back",p.box,"background:"..t.panel..";border:2px solid "..t.accent..";border-radius:8px;",g)
    p.list=g.ScrollBox:new({name="DGHUD.Character.List",x=0,y=0,width=540,height=320},p.box)
    local function button(key,fn)
      p[key]=label("DGHUD.Character."..key,p.box,nil,g)
      p[key]:setClickCallback(function()
        if view.disposed or not view.character_insights_visible or view.character_panel~=p then return false end
        return fn()
      end)
    end
    for _,key in ipairs({"title","note","huntTime","pageCount"}) do
      p[key]=label("DGHUD.Character."..key,p.box,"background:transparent;color:"..t.text..";",g)
    end
    for _,key in ipairs(tabs) do
      button(key,function()
        view.character_page=key
        p.index,p.warning,p.confirm,p.subview,p.pageNumber=1,nil,nil,nil,1
        if key=="shopping" then view.options_action_callback("shopping","reset") end
        view:renderCharacterInsights(true)
      end)
    end
    button("practicePanel",function()
      if view.character_page~="skills" then return end
      if not view.options_action_callback("practice_panel") then
        p.warning="Enter the world to track practice."
        return view:renderCharacterInsights()
      end
      view:hideCharacterInsights()
      view.practice_visible=true
      if view.practice_panel then view.practice_panel.ready=false;view.practice_panel.pageNumber=1 end
      view:renderPracticePanel()
    end)
    local function switch(subview)
      p.subview,p.pageNumber,p.warning,p.confirm=subview,1,nil,nil
      view:renderCharacterInsights(true)
    end
    for key,page in pairs({dashboard="summary",training="skills",huntHistory="hunting",huntCompare="hunting",bySkill="gains",importLogs="gains"}) do
      button(key,function()
        if view.character_page==page then switch(key) end
      end)
    end
    for key,page in pairs({overview="summary",skillUses="skills",huntCurrent="hunting",gainTotals="gains"}) do
      button(key,function()
        if view.character_page==page then switch(nil) end
      end)
    end
    for key,command in pairs({importScan="scan",importApply="apply",importCancel="cancel"}) do
      button(key,function()
        if view.character_page~="gains" or p.subview~="importLogs" then return end
        if p.importMode~=command and not (command=="cancel" and p.importMode=="apply") then return end
        -- The character, History setting or scan can change between paints.
        local current=view.options_action_callback("character_insights")
        if importMode(current)~=p.importMode or current.name~=p.character then
          return view:renderCharacterInsights()
        end
        local ok,err=view.options_action_callback("stat_import",command)
        p.warning=not ok and (err or "Could not update the import.") or nil
        view:renderCharacterInsights()
      end)
    end
    for key in pairs(periods) do
      button(key,function()
        if p.subview~="dashboard" then return end
        p.period,p.warning=key,nil
        view:renderCharacterInsights(true)
      end)
    end
    for _,key in ipairs({"prevPage","nextPage"}) do
      button(key,function()
        if p.subview~="training" and p.subview~="huntHistory" then return end
        local target=p.pageNumber+(key=="prevPage" and -1 or 1)
        if target<1 or target>p.pages then return end
        p.pageNumber,p.confirm,p.warning=target,nil,nil
        view:renderCharacterInsights(true)
      end)
    end
    for _,key in ipairs(practiceActions) do
      button(key,function()
        if not practicePage(view.character_page) or p.subview=="training" then return end
        p.warning=nil
        if key=="restart" then
          local ok,err=view.options_action_callback("practice_reset")
          if not ok then p.warning=err or "Could not restart."
          else p.scope="interval" end
        else p.scope=key end
        view:renderCharacterInsights(true)
      end)
    end
    if p.restart.setToolTip then p.restart:setToolTip("Restart Combat and Skills together. Session and Lifetime totals stay.") end
    local function huntAction(command)
      if view.character_page~="hunting" then return end
      if command=="clear" then
        if p.subview~="huntHistory" or not p.canClear then return end
        -- A character switch or a new saved hunt can precede the next repaint.
        if p.confirm=="clear" then
          view:renderCharacterInsights()
          if p.confirm~="clear" then return end
        end
      elseif p.subview then return end
      if command=="reset" and p.confirm~="hunt" then
        p.confirm="hunt"
        p.warning="Click again to clear hunt time and totals. Hunting stays "..(p.huntRunning and "ON." or "OFF.")
      elseif command=="clear" and p.confirm~="clear" then
        p.confirm="clear"
        p.warning="Click again to permanently clear saved hunts and records."
      else
        p.confirm,p.warning=nil,nil
        local ok,err=view.options_action_callback("hunt",command)
        if not ok then p.warning=err or "Could not update the hunt."
        elseif command=="finish" then p.subview,p.pageNumber="huntHistory",1
        elseif command=="clear" then p.pageNumber=1 end
      end
      view:renderCharacterInsights()
    end
    for key,metric in pairs({huntKills="kills",huntNet="net"}) do
      button(key,function()
        if view.character_page~="hunting" or p.subview~="huntCompare" then return end
        p.huntMetric=metric
        view:renderCharacterInsights(true)
      end)
    end
    button("huntToggle",function() huntAction(p.huntRunning and "off" or "on") end)
    button("huntReset",function() huntAction("reset") end)
    button("huntFinish",function() huntAction("finish") end)
    button("huntClear",function() huntAction("clear") end)
    for _,key in ipairs(actions) do
      button(key,function()
        if view.character_page~="shopping" then return end
        local cmd,value=key,nil
        local confirm=p.confirm
        p.confirm,p.warning=nil,nil
        if key=="newer" or key=="older" then
          p.index=(p.index or 1)+(key=="newer" and -1 or 1)
          cmd=nil
        elseif key=="remember" then
          cmd,value="history",not p.remembered
          if not value and confirm~="history" then
            p.confirm,p.warning,cmd="history","Click again to stop saving and erase saved receipts. Totals stay.",nil
          end
        elseif key=="finish" then
          cmd=p.search and "reset" or "close"
          p.index=1
        elseif key=="forget" or key=="preview" then
          value=p.receipt
          if not value then p.warning,cmd="Select a receipt first.",nil
          elseif key=="forget" and confirm~=value then
            p.confirm,p.warning,cmd=value,"Click again to forget this receipt. Totals stay.",nil
          end
        end
        if cmd then
          local ok,err=view.options_action_callback("shopping",cmd,value)
          if not ok then p.warning=err end
        end
        view:renderCharacterInsights(true)
      end)
    end
    button("history",function()
      if view.character_page=="hunting" or view.character_page=="alerts" or p.subview=="training" or p.subview=="bySkill" then return end
      local ok,err=view.options_action_callback("character_history",not p.enabled)
      p.warning=not ok and err or nil
      view:renderCharacterInsights(true)
    end)
    button("close",function() return view:hideCharacterInsights() end)
    -- A stray click outside the panel must not discard the current tab.
    p.shade:setClickCallback(function() return false end)
    if p.history.setToolTip then p.history:setToolTip("Local to this profile. Turning history off stops future saving for all characters. Existing history is kept.") end
  end

  function View:renderCharacterInsights(force)
    if not self.character_insights_visible or not self.layout or self.disposed then return end
    local data,err=self.options_action_callback("character_insights")
    if not self.character_panel then create(self) end
    local p,t=self.character_panel,self.settings.theme
    local page=self.character_page
    local unavailable=not data
    if unavailable then
      data={active=false,error=err or "Character report unavailable."}
      p.confirm,p.warning,p.receipt=nil,nil,nil
    end
    if p.character~=data.name then
      p.character,p.confirm,p.warning,p.pageNumber=data.name,nil,nil,1
      p.metric,p.levelA,p.levelB=nil,nil,nil
      p.extra,p.sample,p.roomPage,p.stancePage=nil,1,nil,nil
    end
    if p.stancePage~=page or p.subview then p.stancePage=nil end
    if page~="combat" or p.scope=="lifetime" then p.extra=nil end
    if page~="combat" or (p.metric=="hands" and not data.showLayHands) then
      p.metric,p.levelA,p.levelB=nil,nil,nil
    end
    if page~="hunting" then p.roomPage=nil end
    local shopping=page=="shopping"
    local shop=shopping and data.shopping
    local hunting=page=="hunting"
    local hunt=hunting and (data.hunt or {})
    local history=hunting and data.hunt_history
    local saved=p.subview=="huntHistory"
    local comparing=p.subview=="huntCompare"
    local training=p.subview=="training"
    local dashboard=p.subview=="dashboard"
    local bySkill=p.subview=="bySkill"
    local importing=p.subview=="importLogs"
    local mode=importing and importMode(data) or nil
    local practice=practicePage(page) and not training
    local stats=practice and data.practice and data.practice[p.scope]
    local showHistory=not hunting and not training and not bySkill and page~="alerts"
    local lines
    if unavailable then
      lines={{"Character report unavailable."}}
      p.pages,p.pageNumber=1,1
    else lines=rows(data,page,p,stats) end
    if shopping and p.confirm and p.confirm~="history" and p.confirm~=p.receipt then p.confirm,p.warning=nil,nil end
    if p.confirm=="hunt" and (not hunting or p.huntRunning~=(hunt.running==true)) then
      p.confirm,p.warning=nil,nil
    end
    if hunting then
      local entries=history and history.entries or {}
      local latest=entries[1] and entries[1].finished
      p.canClear=saved and data.active~=false and data.enabled~=false and #entries>0 and not history.error
      if p.confirm=="clear" and (not p.canClear or p.latest~=latest or p.savedCount~=#entries) then
        p.confirm,p.warning=nil,nil
      end
      p.latest,p.savedCount=latest,#entries
    end
    local w=p.width
    local font=(w<540 or p.compact) and 11 or 13
    local width=w-48 -- leave room for a vertical scrollbar
    local first=math.floor(width*.50)
    local last=math.floor((width-first)/2)
    p.enabled=data.enabled
    local note=p.warning or ((training or page=="combat") and data.records and data.records.error) or (shop and shop.error) or (history and data.active~=false and data.enabled~=false and history.error)
      or (training and data.training and data.training.error) or (page=="alerts" and data.alerts and data.alerts.error)
      or (dashboard and data.dashboard and data.dashboard.error)
      or ((showHistory or unavailable) and data.error)
    local showRaiseHint=lines.hasRaises and not note
    local confidenceHint=bySkill and not note
    if not note then
      if bySkill then
        note="Confidence reflects sample size only."
      elseif importing then
        if not mode then note="Import unavailable."
        elseif mode=="apply" then note="Apply saves changes."
        elseif mode=="cancel" then note="No changes saved."
        else note="Scan to preview." end
      elseif hunting then
        if data.active==false then note="Enter the world to start a hunt."
        elseif data.enabled==false then note="Turn History on in Summary to save hunts."
        elseif comparing then note="Last 10 hunts · Rates use total time. XP unavailable."
        elseif saved then note="Newest first · Last 10 hunts. Net is loot plus sales minus spending."
        else note="Off pauses the hunt. Finish & save adds it to Hunt history." end
      elseif page=="alerts" then
        note="Click a mode or limit to cycle it. Sound includes a visual alert."
      elseif training then
        note=data.records and ("+1 sets a level goal. ETA is for the current level."..(data.enabled and "" or " Session only.")) or "Pins appear first. ETA uses recent pace. A dash means more data is needed."
      elseif dashboard then
        if data.active==false then note="Enter the world to start tracking."
        elseif data.enabled==false then note="Turn History on for daily and lifetime totals."
        elseif p.period=="records" then note="Each best is a daily maximum."
        elseif p.period=="week" then note="Last 7 days vs. prior 7. Changes in parentheses."
        elseif p.period=="day" then note="Changes since yesterday in parentheses."
        else note="Session compared with lifetime totals." end
      elseif practice then
        if data.active==false then note="Enter the world to start tracking."
        elseif p.scope=="interval" and data.practice and data.practice.waiting then note="Waiting for SKILLS…"
        elseif data.enabled==false then note="Turn History on for lifetime totals."
        elseif page=="combat" then note="Scroll for defense and healing. Damage uses reported amounts."
        else note="Uses come from changes in remaining skill uses." end
      elseif not data.active then note="Enter the world to start tracking a character."
      elseif shopping then
        if shop and shop.prices then note="Past prices only. Use Newer or Older to select a location."
        elseif shop and shop.history then note="Saving the last 30 visits on this device. Preview never starts a walk."
        else note="Receipts stay in this session. Turn Save on for future visits." end
      elseif page=="ready" and #pendingSkills(data)>0 then note="New notices need a skill refresh to confirm zero uses."
      elseif page=="gains" and #(data.skill_changes or {})>0 then note="Progress compares your first and latest skill lists this session."
      elseif page=="ready" then note=data.skills_known and "Zero uses in your last skill list. Type skill to refresh." or "Type skill to check which skills have zero uses."
      elseif not data.enabled then note="Session only. Saved history stays on this device."
      elseif lines.hasRaises then note="Lifetime counts only raises recorded with History on."
      else note="Lifetime includes this session. Counts start when tracking begins." end
    end
    put(p.title,"<b>"..safe(data.name or "Character").." · Insights</b>",font+2)
    -- The reset clock belongs to the interval even when another scope is
    -- selected. Read the same seconds as Uses/hour on the existing HUD tick.
    local interval=practice and data.active~=false and data.practice and data.practice.interval
    local seconds=interval and math.floor(interval.seconds or 0)
    local timer=seconds and string.format("%02d:%02d:%02d",math.floor(seconds/3600),math.floor(seconds/60)%60,seconds%60)
    local elapsed=stats and not (timer and p.scope=="interval") and ("Elapsed "..duration(math.floor(stats.seconds or 0)).."<br>") or ""
    local footer=elapsed..safe(note)
    if confidenceHint then
      local recommendation="Most raises per stat, including ties."
      if w<440 then
        footer="Top = most raises, including ties.<br>Limited 1–2 · Moderate 3–5 · Strong 6+"
      else
        footer="Recommended = most raises, including ties.<br>"..confidenceLegend
        if not p.compact then footer=footer.."<br>"..safe(note) end
      end
      note=recommendation.." "..note.." "..confidenceLegend
    elseif importing and (p.warning or data.error) then
      local count
      footer,count=wrapLabel(note,math.max(1,math.floor((w-161)/(font*.59))),false,true)
      if count>2 then
        table.insert(lines,1,{note,nil,nil,true})
        footer="See error above."
      end
    end
    if lines.hasRaises then
      local columns="Skill • Level • Date"
      local hint="Stat raises show "..columns..", newest first."
      if showRaiseHint then footer=w<540 and ("Stat raises<br>"..columns) or hint end
      note=hint.." "..note
    end
    put(p.note,footer,font)
    if p.note.setToolTip and p.note.insights_tip~=note then
      p.note:setToolTip(safe(note))
      p.note.insights_tip=note
    end
    local function button(key,title,selected,disabled,size)
      local item=p[key]
      local style=buttonStyle(t,selected,disabled)
      if selected then title="<u>"..title.."</u>" end
      if item.insights_style~=style then item:setStyleSheet(style); item.insights_style=style end
      put(item,"<center><b>"..title.."</b></center>",size or (w>=640 and math.min(font,12) or font))
    end
    button("close","CLOSE")
    button("summary","SUMMARY",page=="summary")
    button("gains","GAINS",page=="gains")
    button("ready",w>=540 and w<640 and "READY TO TRAIN" or "READY",page=="ready")
    button("shopping",(w<440 or w>=640) and "SHOP" or "SHOPPING",shopping)
    button("combat","COMBAT",page=="combat")
    button("skills","SKILLS",page=="skills")
    button("hunting","HUNTING",hunting)
    button("alerts","ALERTS",page=="alerts")
    if page=="summary" then
      button("overview","Overview",not dashboard)
      button("dashboard","Dashboard",dashboard)
      if dashboard then
        for key,caption in pairs({day="Daily",week="7 days",totals="Lifetime",records="Records"}) do
          button(key,caption,p.period==key)
        end
      end
    elseif page=="gains" then
      button("gainTotals","Totals",not p.subview)
      button("bySkill","By skill",bySkill)
      button("importLogs","Import logs",importing)
      if mode=="scan" then button("importScan","Scan logs")
      elseif mode then
        button("importCancel","Cancel")
        if mode=="apply" then button("importApply","Apply") end
      end
    elseif page=="skills" then
      button("skillUses","Skill uses",not training)
      button("training",w<510 and "Training" or "Training Assistant",training)
      button("practicePanel",w<510 and "Panel" or "Practice panel")
    elseif hunting then
      p.huntRunning=hunt.running==true
      button("huntCompare",w<440 and "Compare" or "Compare locations")
      if comparing then
        button("huntCurrent","Current hunt")
        button("huntHistory","Hunt history")
        button("huntKills","Rank by kills/hr",p.huntMetric~="net")
        button("huntNet","Rank by net sp/hr",p.huntMetric=="net")
      elseif saved then
        button("huntCurrent",w<400 and "Current" or "Current hunt")
        button("huntClear",p.confirm=="clear" and "CONFIRM CLEAR" or "Clear history",p.confirm=="clear",not p.canClear)
      else
        button("huntToggle",p.huntRunning and "HUNT ON" or "HUNT OFF",p.huntRunning)
        button("huntReset",p.confirm=="hunt" and "CONFIRM" or "RESET",p.confirm=="hunt")
        put(p.huntTime,"<center>"..(w<400 and "" or "Elapsed ")..duration(math.floor(hunt.seconds or 0)).."</center>",font)
        button("huntFinish","Finish &amp; save")
        button("huntHistory","Hunt history")
      end
    end
    if training or saved then
      button("prevPage",saved and "Newer" or "Previous",false,p.pageNumber==1)
      button("nextPage",saved and "Older" or "Next",false,p.pageNumber==p.pages)
      local count=(saved and "Hunt " or "Page ")..p.pageNumber.." / "..p.pages
      put(p.pageCount,"<center>"..(saved and p.savedCount==0 and "History" or count).."</center>",font)
    end
    if practice then
      local size=w<352 and 10 or math.min(font,12)
      button("session","Session",p.scope=="session",false,size)
      button("lifetime","Lifetime",p.scope=="lifetime",false,size)
      button("interval",timer and "Since Reset "..timer or "Since Reset",p.scope=="interval",false,size)
      button("restart","Restart",false,false,size)
    end
    if force or p.layoutPage~=page or p.layoutDetail~=p.subview or p.importMode~=mode then
      p.layoutPage,p.layoutDetail,p.importMode=page,p.subview,mode
      local step,top=p.controlStep,p.controlsTop
      local shown={}
      local function strip(keys,sizes)
        local x,col=12,math.floor((w-20)/#keys)-4
        for i,key in ipairs(keys) do
          local size=sizes and sizes[i] or col
          place(p[key],x,top,size,step-3)
          shown[key]=true
          x=x+size+4
        end
        top=top+step
      end
      if shopping then
        strip({"newer","older","preview","finish"})
        strip({"bags","weaves","remember","forget"})
      elseif hunting then
        if comparing then
          strip({"huntCurrent","huntHistory"})
          strip({"huntKills","huntNet"})
        elseif saved then
          strip({"huntCurrent","huntCompare","huntClear"},w<360 and {76,w-218,110} or nil)
        else
          local size=math.min(134,math.floor((w-24)*.28))
          strip({"huntToggle","huntTime","huntReset"},{size,w-32-2*size,size})
          strip({"huntFinish","huntHistory","huntCompare"})
        end
      elseif page=="summary" then
        strip({"overview","dashboard"})
        if dashboard then strip({"day","week","totals","records"}) end
      elseif page=="gains" then
        strip({"gainTotals","bySkill","importLogs"})
        if mode=="scan" then strip({"importScan"})
        elseif mode=="cancel" then strip({"importCancel"})
        elseif mode=="apply" then strip({"importCancel","importApply"}) end
      elseif page=="skills" then strip({"skillUses","training","practicePanel"}) end
      if practice then
        local span=w-36
        local col=math.floor((span-math.max(w<352 and 122 or 154,span*.31))/3)
        strip(practiceActions,{col,col,span-3*col,col})
      end
      if saved or training then strip({"prevPage","pageCount","nextPage"}) end
      for _,group in ipairs({actions,practiceActions,huntControls,detailControls}) do
        for _,key in ipairs(group) do if not shown[key] then p[key]:hide() end end
      end
      top=top+3
      local footerTop=p.height-p.footer
      place(p.list,12,top,w-24,math.max(28,footerTop-top))
      if showHistory then
        place(p.note,12,footerTop+3,w-153,p.footer-8)
        place(p.history,w-132,footerTop+math.floor((p.footer-32)/2),120,32)
      else
        p.history:hide()
        place(p.note,12,footerTop+2,w-24,p.footer-4)
      end
    end
    if shopping then
      p.remembered=shop and shop.history==true
      p.search=shop and shop.prices~=nil
      button("newer","NEWER"); button("older","OLDER")
      button("preview","PREVIEW")
      button("finish",p.search and "BACK" or (w<480 and "END" or "END VISIT"))
      button("bags",w<480 and "BAGS" or "REFRESH BAGS")
      button("weaves",w<480 and "WEAVES" or "CHECK WEAVES")
      button("remember",p.remembered and "SAVE ON" or "SAVE OFF",p.remembered)
      button("forget","FORGET")
    end
    if showHistory then button("history","HISTORY "..(data.enabled and "ON" or "OFF"),data.enabled) end
    local y=0
    for i,row in ipairs(lines) do
      if not p.cells[i] then p.cells[i]={} end
      local columns=row[2]==nil and row[3]==nil and 1 or 3
      -- Leave room for long room/skill names and wrapped notes at narrow widths.
      local labelWidth=columns==1 and width or first
      local charWidth=(bySkill or importing) and math.max(7,font*.60) or font*.59
      local chars=math.max(1,math.floor((labelWidth-8)/charWidth)-(row.indent and 2 or 0))
      local caption,wrapped=wrapLabel(row[1],chars,row.indent,importing or bySkill or comparing)
      local level,stamp
      if row.indent and columns==3 then
        local count
        level,count=wrapLabel(row[2],math.max(10,math.floor(last/(font*.62))))
        wrapped=math.max(wrapped,count)
        if importing then
          stamp,count=wrapLabel(row[3],math.max(8,math.floor(last/(font*.62))))
          wrapped=math.max(wrapped,count)
        end
      end
      local height=math.max(28,wrapped*(font+3)+4)
      for j=1,columns do
        local item=p.cells[i][j]
        if not item then
          item=label("DGHUD.Character.Cell."..i.."."..j,p.list,nil,self.geyser)
          p.cells[i][j]=item
        end
        local action=row.buttons and row.buttons[j]
        bind(self,p,item,action)
        if force or not item.insights_active or item.insights_columns~=columns or item.insights_y~=y or item.insights_height~=height then
          local cellWidth=j==1 and labelWidth or last
          place(item,j==1 and 0 or first+(j-2)*last,y,cellWidth,height-1)
          item.insights_active=true
          item.insights_columns,item.insights_y,item.insights_height=columns,y,height
        end
        local color=row[4] and t.accent or (j==2 and t.jade or t.text)
        local style="background:"..(row[4] and "#202d25" or (i%2==1 and "#121e19" or t.panel))..";color:"..color..";"
        if action then style=buttonStyle(t,action.on) end
        if item.insights_style~=style then item:setStyleSheet(style); item.insights_style=style end
        local value=safe(row[j])
        local tip=action and safe(action.tip) or value
        if j==1 then value=caption elseif j==2 and level then value=level elseif j==3 and stamp then value=stamp end
        if action or row[4] then value="<b>"..value.."</b>" end
        put(item,j==1 and ("&nbsp;"..value) or ("<center>"..value.."</center>"),font)
        if item.setToolTip and item.insights_tip~=tip then item:setToolTip(tip); item.insights_tip=tip end
      end
      for j=columns+1,#p.cells[i] do retire(p.cells[i][j]) end
      y=y+height
    end
    for i=#lines+1,#p.cells do
      for _,item in ipairs(p.cells[i]) do retire(item) end
    end
  end

  function View:layoutCharacterInsights(layout)
    if not layout then return end
    local w,h=layout.window_width or 1024,layout.window_height or 768
    local notice=self.assign_notice
    if notice and self.assign_notice_text and not self.roller_settings_visible and not self.character_insights_visible then
      local left,right=layout.left or 0,layout.right or 0
      place(notice,left+4,math.max(2,(layout.top or 65)-37),math.max(40,w-left-right-8),34)
    elseif notice then notice:hide() end
    if not self.character_insights_visible then return end
    if not self.character_panel then create(self) end
    local p=self.character_panel
    local pw,ph=math.min(680,w-12),math.min(512,h-12)
    p.width,p.height=pw,ph
    place(p.shade,0,0,w,h)
    place(p.box,math.floor((w-pw)/2),math.floor((h-ph)/2),pw,ph)
    place(p.bg,0,0,pw,ph)
    p.compact=ph<350
    local top,step=p.compact and 34 or 44,p.compact and 26 or 34
    -- Keep two full rows visible even with both rows of shopping controls at 320x240.
    if ph<260 then top,step=28,23 end
    place(p.title,14,4,pw-94,top-8)
    place(p.close,pw-76,4,64,math.min(28,top-8))
    local columns=pw<640 and 4 or #tabs
    for start=1,#tabs,columns do
      local count=math.min(columns,#tabs-start+1)
      local col=math.floor((pw-20)/count)-4
      local x=12
      for i=start,start+count-1 do
        local key,size=tabs[i],col
        place(p[key],x,top,size,step-4)
        x=x+size+4
      end
      top=top+step
    end
    p.controlsTop=top+1
    p.controlStep=p.compact and step or 31
    p.footer=p.compact and 48 or 67
    self:renderCharacterInsights(true)
    if p.shade.raise then p.shade:raise() end
    -- Geyser.Container only groups geometry. Raising that name does not
    -- lift any of its real windows above the full-screen input blocker.
    if p.box.raiseAll then
      p.box:raiseAll()
    else
      local function lift(item) if item and item.raise then item:raise() end end
      lift(p.bg); lift(p.list); lift(p.title); lift(p.note)
      for _,group in ipairs({tabs,actions,practiceActions,huntControls,detailControls}) do
        for _,key in ipairs(group) do lift(p[key]) end
      end
      lift(p.history); lift(p.close)
    end
  end
  function View:showCharacterInsights(page)
    if self.disposed or not self.options_action_callback or not self.root then return false end
    if self.feedback_visible and not self:hideFeedback() then return false end
    self:hideHelp(); self:hideMapSettings(); self:hideMapLibrary(); self:hideRollerSettings()
    self:hideSkillSettings(); self:hideChatSettings(); self:hideKeybindingSettings(); self:hideColorSettings(); self:hideSupport()
    self:setColorMenuVisible(false)
    self.character_insights_visible=true
    self.character_page="summary"
    for _,key in ipairs(tabs) do if page==key then self.character_page=key end end
    local p=self.character_panel
    if p then
      p.index,p.warning,p.confirm,p.subview,p.pageNumber=1,nil,nil,nil,1
      p.metric,p.levelA,p.levelB=nil,nil,nil
      p.extra,p.sample,p.roomPage,p.stancePage=nil,1,nil,nil
    end
    self:layoutCharacterInsights(self.layout)
    return true
  end
  function View:hideCharacterInsights()
    self.character_insights_visible=false
    local p=self.character_panel
    if p then
      p.shade:hide(); p.box:hide()
      p.receipt,p.warning,p.confirm=nil,nil,nil
    end
    if self.assign_notice_text and not self.disposed then self:layoutCharacterInsights(self.layout) end
    return true
  end
  function View:setAssignNotice(value)
    if self.disposed or not self.root then return end
    if not value and not self.assign_notice_text then return end
    self.assign_notice_text=value
    if value then
      if not self.assign_notice then
        self.assign_notice=label("DGHUD.Assign.Notice",self.root,"background:#192d23;color:"..self.settings.theme.accent..";border-radius:4px;",self.geyser)
        self.assign_notice:setClickCallback(function()
          if not self.disposed and self.assign_notice_text then
            self:selectOptionsAction("roller_settings")
            self:openRollInsights(false)
          end
        end)
      end
      put(self.assign_notice,"<center>"..safe(value).."</center>",12)
      if self.assign_notice.setToolTip then self.assign_notice:setToolTip(value.." · Click for Roll Insights") end
    end
    self:layoutCharacterInsights(self.layout)
    if self.roller_insight_request then self:refreshRollInsights() end
  end
end
return panel
