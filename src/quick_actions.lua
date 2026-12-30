-- Pure QuickActions controller. The parent owns aliases, settings, Collector
-- capture, connection events and rune variables; this module owns no globals.
local QuickActions={}; QuickActions.__index=QuickActions
local SkillSort=require("skill_sort")
local Runes=require("rune_variables")
local REQUESTS={shoprenew="info magick",shoprenewall="info magick",shoprenewmissing="info magick",trainall="skill"}
local RENEW_PREFIX="shop renew "
-- These exclusions apply only to automatic training.
local TRAINALL_SKIP={[SkillSort.skillId("Brawling")]=true,[SkillSort.DODGING]=true}
local TRAIN_REPLY_WAIT=3 -- seconds after the last send, never a retry
local MAX_ITEMS,MAX_SKILL_NAME=256,2048
local MAX_INTEGER=9007199254740991
local BUSY="A shortcut is already running. Use shoprenewstop or trainallstop to stop it."
local function listName(name) return name=="trainall" and "skill list" or "rune list" end
local function stopAlias(name) return name=="trainall" and "trainallstop" or "shoprenewstop" end
local function stoppedMessage(name,reason)
  local value=tostring(reason or ""):lower()
  if value:find("disconnect",1,true) then return name.." stopped because you disconnected." end
  if value:find("character",1,true) then return name.." stopped because the character changed." end
  if value:find("updat",1,true) then return name.." stopped while the HUD updates." end
  if value=="shutdown" then return name.." stopped because the HUD closed." end
  if value:find("interrupt",1,true) or value:find("outgoing",1,true) then
    return name.." stopped because you sent another command."
  end
  return name.." stopped."
end
local function failureMessage(name,reason,stage)
  local value=tostring(reason or ""):lower()
  if stage=="setting" then return reason end
  if value:find("disconnect",1,true) or value:find("interrupt",1,true)
      or value:find("character",1,true) or value=="cancelled" or value=="canceled" then
    return stoppedMessage(name,reason)
  end
  if stage=="timer" then
    return name.." stopped because the next action could not be scheduled. Try the shortcut again."
  end
  if stage=="send" or value:find("send",1,true) then
    return name.." stopped because a command could not be sent. Check your connection, then try again."
  end
  if stage=="request" and value:find("busy",1,true) then
    return "The HUD is already refreshing your character. Wait for it to finish, then try "..name.." again."
  end
  return name.." stopped because a fresh, complete "..listName(name)
    .." could not be confirmed. Refresh it and try again."
end

local function integer(value)
  return type(value)=="number" and value==value and value>=0
    and value<=MAX_INTEGER and value%1==0
end
local function plain(value) return type(value)=="table" and getmetatable(value)==nil end
local function runeName(value)
  -- Never repair unsafe text into a command: validate the entire ASCII name.
  if not Runes.validName(value) then return nil end
  return value:lower()
end
local function queueFor(name,result,limits)
  -- Validate both dedicated replies and completed refresh rows. Explicit
  -- negative markers always fail closed.
  if not plain(result) or result.complete==false or result.confirmed==false
      or result.cached==true or result.incomplete==true or not plain(result.items) then
    return nil,"unconfirmed or incomplete response"
  end
  local count,highest=0,0
  for key in next,result.items do
    count=count+1
    if count>MAX_ITEMS or not integer(key) or key<1 or key>MAX_ITEMS then
      return nil,"invalid or oversized item list"
    end
    if key>highest then highest=key end
  end
  if count~=highest then return nil,"incomplete item list" end
  if name~="trainall" and not Runes.snapshot(result.items) then return nil,"invalid rune list" end
  local entries,selected,unknown={},{},{}
  for index=1,count do
    local item=result.items[index]
    if not plain(item) then return nil,"invalid response item" end
    if name=="trainall" then
      if type(item.name)~="string" or #item.name==0 or #item.name>MAX_SKILL_NAME
          or not integer(item.remain) or not integer(item.level) then
        return nil,"invalid skill row"
      end
      local id=SkillSort.skillId(item.name)
      -- Unknown names never fall back to the position in the displayed table.
      if id~=nil then
        if not integer(id) or id<1 then return nil,"invalid skill identifier" end
        local previous=entries[id]
        if previous and (previous.remain~=item.remain or previous.level~=item.level) then
          return nil,"conflicting skill rows"
        end
        if not previous then
          entries[id]={remain=item.remain,level=item.level}
          if item.remain==0 and not TRAINALL_SKIP[id] then selected[#selected+1]=id end
        end
      end
    else
      local rune=runeName(item.name)
      if not rune or not integer(item.remaining) then return nil,"invalid rune row" end
      if entries[rune]~=nil and entries[rune]~=item.remaining then
        return nil,"conflicting rune counts"
      end
      if entries[rune]==nil then
        entries[rune]=item.remaining
        local maximum=limits and limits[rune]
        if name=="shoprenewmissing" and (not integer(maximum) or maximum<1 or maximum>999999) then
          unknown[#unknown+1]=rune
        elseif name=="shoprenewall" or (name=="shoprenew" and item.remaining<20)
            or (name=="shoprenewmissing" and item.remaining<maximum) then
          selected[#selected+1]=rune
        end
      end
    end
  end
  if name=="trainall" then
    -- Use the fresh skill levels independently of display sorting and pins.
    table.sort(selected,function(a,b)
      local left,right=entries[a].level,entries[b].level
      if left==right then return a<b end
      return left<right
    end)
  else
    table.sort(selected)
  end
  local queue={}
  for index,value in ipairs(selected) do
    queue[index]=name=="trainall" and ("train raise "..string.format("%.0f",value))
      or (RENEW_PREFIX..value)
  end
  return queue,nil,unknown
end

-- adapter:schedule(seconds,callback) -> timer or nil,error
-- adapter:cancelTimer(timer); adapter:sendCommand(command) -> true or nil,error
-- Void send/cancel returns are accepted; false, errors and exceptions stop work.
-- collector:request(command,done) -> true or nil,error; done(parsed,error).
-- options.enabled(alias) must return true to opt in; options.notify(text) is optional.
function QuickActions.new(adapter,collector,options)
  assert(type(adapter)=="table" and type(adapter.schedule)=="function"
    and type(adapter.cancelTimer)=="function" and type(adapter.sendCommand)=="function",
    "QuickActions requires schedule, cancelTimer and sendCommand")
  assert(type(collector)=="table" and type(collector.request)=="function",
    "QuickActions requires Collector:request")
  options=options or {}
  assert(type(options)=="table" and type(options.enabled)=="function",
    "QuickActions requires options.enabled")
  return setmetatable({adapter=adapter,collector=collector,options=options,
    generation=0,sending=false,closed=false},QuickActions)
end
function QuickActions:busy() return self.current~=nil end
function QuickActions:_live(operation)
  return not self.closed and self.current==operation and operation.generation==self.generation
end
function QuickActions:_notify(message)
  if type(self.options.notify)=="function" then
    local ok,shown=pcall(self.options.notify,message)
    return ok and shown~=false
  end
end
function QuickActions:_enabled(operation)
  local ok,enabled=pcall(self.options.enabled,operation.name)
  if not ok then
    return nil,"I couldn't check whether "..operation.name.." is enabled. Save OPTIONS → Skills & Runes and try again."
  end
  if enabled~=true then
    return nil,operation.name.." is OFF. Enable it in OPTIONS → Skills & Runes, then Save."
  end
  if operation.name=="shoprenewmissing" then
    local loaded,limits,owner=pcall(self.options.runeLimits)
    if not loaded or not plain(limits) or type(owner)~="string" or owner=="" then
      return nil,"Cannot check saved rune maximums. Check your character and class, then try again."
    end
    if operation.owner and owner~=operation.owner then
      return nil,"shoprenewmissing stopped because your character or class changed."
    end
    operation.owner,operation.limits=owner,limits
  end
  return true
end
local function trainingSummary(t)
  return ("%d sent, %d successful, %d refused, %d unanswered."):format(
    t.sent,t.success,t.refused,t.sent-t.success-t.refused)
end
function QuickActions:_stop(message,finished)
  local operation=self.current
  self.generation=self.generation+1
  self.current=nil -- Invalidate callbacks before calling any external code.
  if not operation then return true end
  if operation.training and operation.training.sent>0 then
    message=message.." "..trainingSummary(operation.training)
  end
  if not finished then operation.error=message end
  local timer=operation.timer
  operation.timer=nil
  local ok,cancelled,err=true
  if timer and timer.id~=nil then
    ok,cancelled,err=pcall(self.adapter.cancelTimer,self.adapter,timer.id)
  end
  operation.reported=self:_notify(message)
  if not ok or cancelled==false or err~=nil then
    return nil,operation.name.." stopped; a pending delay could not be cleared. No further actions will run."
  end
  return true
end
-- Only an explicit, timed training receipt can consume this queue.
function QuickActions:timedLesson(row)
  local op=self.current
  local training=op and op.name=="trainall" and op.training
  if not row or not row.skill or not row.due then return false end
  local pending=self.last_lesson
  self.last_lesson=nil
  if not training and (op or not pending or pending.expires<os.time()
      or pending.id~=SkillSort.skillId(row.skill)) then return false end
  if training and training.sent<1 then return false end
  local left=training and math.max(0,#op.queue-training.sent) or 0
  local label=row.skill=="Training" and "Training" or row.skill.." training"
  local msg=label.." started. Return after "..os.date("%a %b %d %I:%M:%S %p %Z",row.due).."."
  if left>0 then msg=msg.." "..left.." unattempted. Recheck skills on return." end
  if not op then self:_notify(msg); return true end
  op.training=nil -- an out-of-play notice can precede the skill receipt
  return self:_stop(msg,true)
end
function QuickActions:cancel(reason)
  self.last_lesson=nil
  return self:_stop(self.current and stoppedMessage(self.current.name,reason) or "Shortcut stopped.")
end
function QuickActions:endVisit(refused)
  local operation=self.current
  if not operation or REQUESTS[operation.name]~="info magick" then return false end
  local reason=refused and "the merchant refused a renewal" or "the shop visit ended"
  return self:_stop(operation.name.." stopped because "..reason..". No further requests will be sent.")
end
function QuickActions:onShopRefusal()
  return self:endVisit(true)
end
function QuickActions:_fail(operation,reason,stage)
  local message=failureMessage(operation.name,reason,stage)
  if self:_live(operation) then self:_stop(message) end
  return nil,operation.error or message,operation.reported
end
function QuickActions:shutdown()
  self.closed=true
  return self:cancel("shutdown")
end
function QuickActions:settingsChanged()
  local operation=self.current
  if operation then
    local ok,err=self:_enabled(operation)
    if not ok then return self:_stop(err) end
  end
  return true
end

-- Public sending remains true throughout the synchronous request/send call,
-- including reentrant outgoing events, and is reset even when that call throws.
function QuickActions:_markedCall(command,fn,owner,...)
  self.sending=true; self.own_command=command
  local ok,result,err=pcall(fn,owner,...)
  self.sending=false; self.own_command=nil
  return ok,result,err
end
function QuickActions:onOutgoing(command)
  if command~="" and not self.sending then self.last_lesson=nil end
  local operation=self.current
  if not operation then return true end
  if command=="" then return true end -- Collector's delayed empty prompt nudge.
  if self.sending and (command==self.own_command
      or self.own_command=="info mag" and command=="info magick") then return true end
  -- A confirmed renewal queue is independent of subsequent reports. Keep
  -- the initial capture and trainall interruptible. Explicit stops, shop
  -- refusals, room changes and disconnects still invalidate the timers.
  if operation.queue and REQUESTS[operation.name]=="info magick" then
    -- A manual renewal replaces only the same pending request. Never pay
    -- twice just because the player renewed a queued rune ahead of us.
    local rune=type(command)=="string" and command:lower():match("^%s*shop%s+renew%s+(.-)%s*$")
    if rune then
      local manual=RENEW_PREFIX..rune:gsub("%s+"," ")
      for i=operation.index+(self.sending and 1 or 0),#operation.queue do
        if operation.queue[i]==manual then table.remove(operation.queue,i); break end
      end
    end
    return true
  end
  return self:cancel("interrupted by outgoing command")
end

local refusals={
  ["We do not offer that skill here."]=true,
  ["You are not ready to advance in that skill yet. You need more practice."]=true,
  ["You have not yet learned that skill."]=true,
  ["There is no training hall here!"]=true,
}
-- A named success belongs to its send position. An unnamed refusal belongs
-- somewhere in the prefix sent so far. Once every request in a prefix has
-- a reply, no delayed duplicate from it may use a later request's slot.
local function recordReply(t,position)
  t.replies[position]=(t.replies[position] or 0)+1
  local count,closed=0,0
  for i=1,t.sent do
    count=count+(t.replies[i] or 0)
    if count==i then closed=i end
  end
  for id,index in pairs(t.pending) do
    if index<=closed then t.pending[id]=nil end
  end
end
function QuickActions:onLine(raw)
  local op=self.current
  local t=op and op.training
  if not t or t.sent==t.success+t.refused then return end
  local trainer=t.trainer
  t.trainer=nil
  if type(raw)~="string" or #raw>512 then return end
  local line=raw:gsub("\27%[[%d;]*m",""):gsub("^\7+",""):gsub("\r?\n?$","")
    :gsub("[ \t]+"," "):gsub("^ ",""):gsub(" $","")
  if line:find("%c") then return end
  if line=="You step forward and speak with a trainer..." then t.trainer=true; t.denied=nil; return end
  if line=="" or line=="We don't normally train your type here, but for an additional fee we'll do what we can." then
    t.trainer=trainer; return
  end
  local name=line:match("^There you are given advanced instruction in the ([%a' /%-]+) skill until your return%.$")
  local id=name and SkillSort.skillId(name)
  local position=id and t.pending[id]
  if position then
    t.pending[id]=nil
    self.last_lesson={id=id,expires=os.time()+15}
    t.success=t.success+1
  elseif refusals[line] or line:match("^You must specify a valid skill number between %d+ and %d+%.$")
      or line:match("^You don't have the %d+[gs]p it takes for additional training in that skill!$")
      or line:match("^You don't have the %d+gp%+%d+sp it takes for additional training in that skill!$")
      -- The rank limit also appears at the bottom of TRAIN LIST.
      or (trainer and line:match("^We can only train through rank %d+ in any skill we offer here%.$"))
      or (line=="You cannot do that while in combat!" and t.sent-t.success-t.refused==1) then
    -- Outside a training hall each request gets its own standalone refusal,
    -- with no trainer introduction to separate delayed replies.
    if t.denied and line~="There is no training hall here!" then return end
    t.denied=true
    position=t.sent
    t.refused=t.refused+1
  else return end
  recordReply(t,position)
  if op.index>#op.queue and t.success+t.refused==t.sent then self:_stop("trainall finished.",true) end
end

function QuickActions:_schedule(operation)
  if not self:_live(operation) then return nil,operation.error or "Shortcut stopped." end
  local enabled,err=self:_enabled(operation)
  if not enabled then return self:_fail(operation,err,"setting") end
  if not self:_live(operation) then return nil,operation.error or "Shortcut stopped." end
  local waiting=operation.index>#operation.queue
  local training=operation.training
  if waiting and not training then
    self.current=nil
    local count=#operation.queue
    self:_notify(operation.name..": "..count.." renewal request"..(count==1 and "" or "s").." sent.")
    return true
  end
  if waiting and training.sent==training.success+training.refused then
    return self:_stop("trainall finished.",true)
  end
  local timer={}; operation.timer=timer
  local registering=true
  local ok,id,scheduleErr=pcall(self.adapter.schedule,self.adapter,waiting and TRAIN_REPLY_WAIT or 1,function()
    if not self:_live(operation) or operation.timer~=timer then return end
    if waiting then operation.timer=nil; return self:_stop("trainall finished.",true) end
    -- A scheduler must defer the callback; do not spend before the delay.
    if registering then self:_fail(operation,"timer fired before delay","timer"); return end
    operation.timer=nil
    local allowed,settingErr=self:_enabled(operation)
    if not allowed then self:_fail(operation,settingErr,"setting"); return end
    if not self:_live(operation) then return end
    local command=operation.queue[operation.index]
    -- The last pending rune may have been renewed manually during the delay.
    if not command then return self:_schedule(operation) end
    -- Reserve the ID before dispatch so a synchronous reply is visible.
    if training then
      training.sent=training.sent+1
      training.denied=nil
      training.pending[tonumber(command:match("%d+$"))]=training.sent
    end
    local called,sent,sendErr=self:_markedCall(command,self.adapter.sendCommand,self.adapter,command)
    if not called or sent==false or sendErr~=nil then
      if training and training.sent>training.success+training.refused then training.sent=training.sent-1 end
      self:_fail(operation,(not called and sent) or sendErr or "command send failed","send")
      return
    end
    -- A reentrant stop can cancel the rest of the batch, but the adapter
    -- already dispatched this request. Only Main tracks merchant replies.
    if operation.name~="trainall" and type(self.onRenewSent)=="function" then
      pcall(self.onRenewSent,command:sub(#RENEW_PREFIX+1))
    end
    if not self:_live(operation) then return end
    operation.index=operation.index+1
    self:_schedule(operation)
  end)
  registering=false
  if not ok then scheduleErr=id; id=nil end
  timer.id=id
  if not self:_live(operation) then
    if id~=nil and id~=false then pcall(self.adapter.cancelTimer,self.adapter,id) end
    return nil,operation.error or "Shortcut stopped."
  end
  if id==nil or id==false or scheduleErr~=nil then
    if waiting then return self:_stop("trainall finished.",true) end
    return self:_fail(operation,scheduleErr or "timer could not be created","timer")
  end
  return true
end
function QuickActions:_accept(operation)
  if not self:_live(operation) then return nil,operation.error or "Shortcut stopped." end
  if operation.response_error~=nil then return self:_fail(operation,operation.response_error,"response") end
  local enabled,err=self:_enabled(operation)
  if not enabled then return self:_fail(operation,err,"setting") end
  if not self:_live(operation) then return nil,operation.error or "Shortcut stopped." end
  operation.queue=operation.response_queue; operation.index=1
  if operation.name=="trainall" and self.trainers then
    local selected,message=self.trainers:filter(operation.queue)
    operation.queue=selected
    if message then
      self:_notify(message)
      if not self:_live(operation) then return end
      if #selected==0 then self.current=nil; return true end
    end
  end
  local count=#operation.queue
  local skipped=operation.unknown
  if skipped and #skipped>0 then
    local names=table.concat(skipped,", ",1,math.min(5,#skipped))
    if #skipped>5 then names=names.." and "..(#skipped-5).." more" end
    self:_notify("Unknown maximum. Skipped "..names..". Use shop renew <rune> once to teach the HUD.")
    if not self:_live(operation) then return end
  end
  if count==0 then
    self.current=nil
    self:_notify(operation.name..(operation.name=="trainall"
      and ": No eligible skills are ready to train. Brawling and Dodging are skipped."
      or operation.name=="shoprenew" and ": No runes have fewer than 20 weaves remaining."
      or operation.name=="shoprenewmissing" and ": No runes are below a known maximum."
      or ": No runes are available to renew."))
    return true
  end
  local unit=operation.name=="trainall" and "skill" or "rune"
  if operation.name=="trainall" then operation.training={pending={},replies={},sent=0,success=0,refused=0} end
  local action=operation.name=="trainall" and "training" or "renewal"
  self:_notify(operation.name..": "..count.." "..unit..(count==1 and "" or "s")
    .." queued for "..action..", one per second. Use "..stopAlias(operation.name).." to stop.")
  return self:_schedule(operation)
end
function QuickActions:start(name)
  self.last_lesson=nil
  if self.closed then return nil,"Shortcuts are unavailable because the HUD has closed." end
  if type(name)~="string" or not REQUESTS[name] then
    return nil,"Unknown shortcut. Use shoprenew, shoprenewall, shoprenewmissing or trainall."
  end
  if self:busy() or self.sending then return nil,BUSY end
  self.generation=self.generation+1
  local operation={name=name,generation=self.generation}
  self.current=operation
  local enabled,settingErr=self:_enabled(operation)
  if not enabled then return self:_fail(operation,settingErr,"setting") end
  if not self:_live(operation) then return nil,operation.error or "Shortcut stopped." end
  local quiet=self.collector.quiet
  if name=="trainall" and quiet and quiet.takeTrainingSkills then
    local skills,age=quiet:takeTrainingSkills()
    if skills then
      local ok,queue=pcall(queueFor,name,skills)
      if ok and queue then
        operation.response_queue=queue
        self:_notify("trainall: Using skills refreshed "..math.floor(age).."s ago.")
        return self:_accept(operation)
      end
    end
  end
  self:_notify("Refreshing your "..(name=="trainall" and "skills" or "runes").." for "..name
    .."... Use "..stopAlias(name).." to stop.")
  if not self:_live(operation) then return nil,operation.error or "Shortcut stopped." end
  local function done(result,err)
    if not self:_live(operation) or operation.response_seen then return end
    operation.response_seen=true
    if err~=nil then operation.response_error=tostring(err)
    else
      -- This same fresh report can verify a just-finished shop transaction.
      if name=="shoprenewmissing" then
        local valid,reason=self:_enabled(operation)
        if not valid then return self:_fail(operation,reason,"setting") end
      end
      -- Snapshot only validated commands at callback time. Later mutations of a
      -- parsed table cannot change the queued actions.
      local ok,queue,validationErr,unknown=pcall(queueFor,name,result,operation.limits)
      if not ok then operation.response_error="invalid response"
      else operation.response_queue=queue; operation.response_error=validationErr; operation.unknown=unknown end
    end
    if operation.request_accepted then self:_accept(operation) end
  end
  local called,accepted,requestErr=self:_markedCall(REQUESTS[name],
    self.collector.request,self.collector,REQUESTS[name],done)
  if not self:_live(operation) then return nil,operation.error or "Shortcut stopped." end
  if not called or accepted~=true or requestErr~=nil then
    return self:_fail(operation,(not called and accepted) or requestErr or "request not confirmed","request")
  end
  operation.request_accepted=true
  if operation.response_seen then return self:_accept(operation) end
  return true
end

return QuickActions
