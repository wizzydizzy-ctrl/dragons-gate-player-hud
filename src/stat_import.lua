-- Explicit, offline import. Read in small slices so opening a large log does
-- not pause the game. Only matched training events live beyond each file.
local Storage=require("character_storage")
local Parser=require("stat_log")
local Import={}
local FAILED="Could not read local logs. Your history is unchanged."

local function timestamp(name)
  local y,m,d,h,min,s=name:match("^(%d%d%d%d)%-(%d%d)%-(%d%d)#(%d%d)%-(%d%d)%-(%d%d)%.txt$")
  if not y or y<"1971" or y>"2099" then return end
  local ok,t=pcall(os.time,{year=tonumber(y),month=tonumber(m),day=tonumber(d),
    hour=tonumber(h),min=tonumber(min),sec=tonumber(s)})
  if ok and t and os.date("%Y-%m-%d#%H-%M-%S.txt",t)==name then return t end
end

local function close(job)
  if job.file then pcall(job.file.close,job.file);job.file=nil end
  if job.compare then pcall(job.compare.close,job.compare);job.compare=nil end
  if job.dir then pcall(function() job.dir:close() end);job.dir=nil end
  job.reader=nil
end

function Import.cancel(job)
  if not job then return end
  job.cancelled=true
  if job.timer then pcall(job.adapter.cancelTimer,job.adapter,job.timer);job.timer=nil end
  close(job)
end

-- A backup with a second valid log name can contain exactly the same
-- session. Only compare equal-size logs with raises, and require byte equality.
local function duplicate(job,name,bytes)
  local names=job.sizes[bytes] or {}
  job.sizes[bytes]=names
  for _,other in ipairs(names) do
    local a,n=job.store:openLog(name)
    local b,m=job.store:openLog(other)
    job.file,job.compare=a,b
    local same=a and b and n==bytes and m==bytes
    local left=bytes
    while same and left>0 do
      local size=math.min(left,32768)
      local chunk=a:read(size)
      same=chunk and #chunk==size and chunk==b:read(size)
      left=left-size
      coroutine.yield()
    end
    if a then a:close() end
    if b then b:close() end
    job.file,job.compare=nil,nil
    if same then return true end
  end
  names[#names+1]=name
end

local function readLog(job,info)
  local file,remaining,modified=job.store:openLog(info.name)
  if not file then return false end
  job.file=file
  local bytes=remaining
  local parser=Parser.new(job.run.key)
  local fragment,overlong="",false
  while remaining>0 do
    local block=file:read(math.min(remaining,32768))
    if not block or #block==0 then break end
    remaining=remaining-#block
    local pos=1
    while true do
      local stop=block:find("\n",pos,true)
      if not stop then break end
      if not overlong and #fragment+stop-pos<=4096 then
        local line=fragment..block:sub(pos,stop-1)
        parser:line(line:sub(-1)=="\r" and line:sub(1,-2) or line)
      else parser:line("[line omitted]") end
      fragment,overlong,pos="",false,stop+1
    end
    if not overlong then
      fragment=fragment..block:sub(pos)
      if #fragment>4096 then overlong=true;fragment="" end
    end
    coroutine.yield()
  end
  file:close()
  job.file=nil
  if remaining>0 then return false end
  -- An active log can end mid-line. Only complete lines count.
  local events=parser:finish()
  if not events or #events+#job.events>Storage.maxRaises then return nil end
  if #events>0 and duplicate(job,info.name,bytes) then
    job.duplicates=job.duplicates+#events
    return true
  end
  local untilTime=info.time+86400
  if type(modified)=="number" and modified>=info.time then untilTime=modified end
  for _,row in ipairs(events) do
    row.time=info.time
    row.last=untilTime
    job.events[#job.events+1]=row
  end
  return true
end

local function scan(job)
  local path=job.store:logDirectory()
  if not path then return "No readable log folder found in this profile." end
  local entries={}
  local iter,state=job.store.fs.dir(path)
  job.dir=state
  local count=0
  for name in iter,state do
    count=count+1
    if count%128==0 then coroutine.yield() end
    local t=timestamp(name)
    if t then
      if #entries>=4096 then return "Too many log files to scan. History is unchanged." end
      entries[#entries+1]={name=name,time=t}
    end
  end
  job.dir=nil
  table.sort(entries,function(a,b) return a.time<b.time end)
  job.files=#entries
  if #entries==0 then return "No dated Mudlet text logs found in this profile." end
  for i,info in ipairs(entries) do
    local ok=readLog(job,info)
    if ok==nil then return "Too many raises for one import. Your history is unchanged." end
    if not ok then job.unreadable=job.unreadable+1 end
    job.scanned=i
    coroutine.yield()
  end
end

-- A log can grow between scans. Fill a missing level only when the trainer
-- is unique for that stat in the matching interval and no evidence conflicts.
local function canComplete(old,event,events,saved)
  if not ((event.from and not old.from) or (event.to and not old.to)) then return false end
  if (event.from and old.from and event.from~=old.from)
    or (event.to and old.to and event.to~=old.to) then return false end
  local before,after=old.from or event.from,old.to or event.to
  if before and after and before+1~=after then return false end
  for _,e in ipairs(events) do
    if e~=event and e.stat==old.stat and e.skill==old.skill
      and e.time<=old.time and e.last>=old.time then return false end
  end
  for _,r in ipairs(saved) do
    if r~=old and r.time and r.time>=event.time and r.time<=event.last
      and (r.skill==event.skill or not r.skill) then return false end
  end
  return true
end

-- One saved raise can match one logged occurrence. A log's timestamp is its
-- start time, so a live notice may be later, including after midnight.
local function plan(data,events)
  local known,used,missing={}, {}, {}
  local rows,added,matched,skipped={},0,0,0
  for stat,n in pairs(data.attributes) do missing[stat]=n end
  for _,r in ipairs(data.raises or {}) do
    missing[r.stat]=missing[r.stat]-1
    local list=known[r.stat] or {}
    list[#list+1]=r
    known[r.stat]=list
  end
  -- The newest evidence fills old aggregate-only counts first.
  for i=#events,1,-1 do
    local event=events[i]
    local match
    for _,old in ipairs(known[event.stat] or {}) do
      if not used[old] and old.time and old.time>=event.time and old.time<=event.last
        and (old.skill==event.skill or not old.skill) then
        if not match or old.skill==event.skill then match=old end
        if old.skill==event.skill and old.time==event.time then break end
      end
    end
    if match then used[match]=true end
    if match and match.skill and not canComplete(match,event,events,known[event.stat]) then
      skipped=skipped+1
    else
      local fill=match or (missing[event.stat] or 0)>0
      if fill then
        if not match then missing[event.stat]=missing[event.stat]-1 end
        matched=matched+1
      else added=added+1 end
      rows[#rows+1]={stat=event.stat,skill=event.skill,time=match and match.time or event.time,
        from=event.from or (match and match.from),to=event.to or (match and match.to),
        action=fill and "Fill" or "Add",replace=match}
    end
  end
  local count=#(data.raises or {})
  for _,r in ipairs(rows) do if not r.replace then count=count+1 end end
  return rows,added,matched,skipped,count
end

local function fail(job,message)
  close(job)
  job.state,job.message,job.events,job.rows="error",message,nil,{}
  return nil,message
end

function Import.start(store,run,adapter)
  local job={state="scanning",files=0,scanned=0,unreadable=0,store=store,run=run,
    adapter=adapter,events={},rows={},sizes={},duplicates=0}
  job.reader=coroutine.create(scan)
  local function step()
    if job.cancelled then return end
    local budget=job.timer and 4 or 1
    job.timer=nil
    local ok,message
    local start=os.clock()
    -- Never read a whole log in a single dispatch, even on a fast machine.
    for _=1,budget do
      ok,message=coroutine.resume(job.reader,job)
      if not ok or coroutine.status(job.reader)=="dead" or os.clock()-start>=0.006 then break end
    end
    if not ok then return fail(job,FAILED) end
    if coroutine.status(job.reader)=="dead" then
      if message then return fail(job,message) end
      close(job)
      if job.unreadable==job.files then return fail(job,FAILED) end
      job.sizes=nil
      local count
      job.rows,job.added,job.matched,job.skipped,count=plan(run.lifetime,job.events)
      job.skipped=job.skipped+job.duplicates
      job.total=run.lifetime.attribute_gains
      if count>Storage.maxRaises then
        return fail(job,"History is full. No raises imported.")
      end
      if job.unreadable>0 then job.message=job.unreadable.." log files could not be read." end
      job.state="preview"
      return
    end
    local scheduled,id=pcall(adapter.schedule,adapter,0.01,step)
    if not scheduled or not id then return fail(job,"Could not schedule the log scan.") end
    job.timer=id
  end
  step()
  return job
end

function Import.snapshot(job)
  if not job then return {state="idle",rows={}} end
  local out={state=job.state,scanned=job.scanned,files=job.files,added=job.added or 0,
    matched=job.matched or 0,skipped=job.skipped or 0,message=job.message,rows={}}
  for i,r in ipairs(job.rows) do
    out.rows[i]={stat=r.stat,skill=r.skill,time=r.time,from=r.from,to=r.to,action=r.action}
  end
  return out
end

function Import.apply(job,run)
  if not job or job.cancelled or job.run~=run or job.state~="preview" or #job.rows==0 then
    return nil,"Scan your logs and review the raises first."
  end
  local data=run.lifetime
  local rows=plan(data,job.events)
  local stale="Your raises changed. Scan again to review them."
  if data.attribute_gains~=job.total or #rows~=#job.rows then return fail(job,stale) end
  local updated={}
  for key,value in pairs(data) do updated[key]=value end
  updated.raises,updated.attributes={},{}
  for key,value in pairs(data.attributes) do updated.attributes[key]=value end
  local replacements,insertions={},{}
  for i,row in ipairs(rows) do
    local preview=job.rows[i]
    if row.action~=preview.action or row.replace~=preview.replace or row.time~=preview.time
      or row.from~=preview.from or row.to~=preview.to
      or row.skill~=preview.skill or row.stat~=preview.stat then return fail(job,stale) end
    if row.action=="Add" then
      updated.attribute_gains=updated.attribute_gains+1
      updated.attributes[row.stat]=(updated.attributes[row.stat] or 0)+1
    end
    local detail={time=row.time,stat=row.stat,skill=row.skill,from=row.from,to=row.to}
    if row.replace then
      detail.awaiting=row.replace.awaiting and not row.to
      replacements[row.replace]=detail
    else
      insertions[#insertions+1]=detail
    end
  end
  -- Stable merge keeps distinct events from the same file in trainer order.
  local i=#insertions
  local function appendBefore(t)
    while i>0 and insertions[i].time<=t do
      updated.raises[#updated.raises+1]=insertions[i]
      i=i-1
    end
  end
  for _,row in ipairs(data.raises or {}) do
    appendBefore(row.time or 0)
    updated.raises[#updated.raises+1]=replacements[row] or row
  end
  appendBefore(math.huge)
  local bytes,err=job.store:save(run.key,updated,run.expected)
  if not bytes then return fail(job,err) end
  run.lifetime,run.expected,run.dirty,run.error=updated,bytes,false,nil
  job.state,job.events,job.rows="done",nil,{}
  job.message="Saved "..job.added.." new raises and filled "..job.matched.." missing details."
  return true
end
return Import
