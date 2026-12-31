-- Container replies don't identify which numbered bag was inspected.
-- Only a quiet inventory may authorize a single unnumbered read.
local Pack={command="look in backpack"}
Pack.__index=Pack
local heading="Inside the open large leather backpack you see "
local window=10

function Pack.new()
  return setmetatable({},Pack)
end

function Pack:cancel()
  self.queued=nil
  self.request=nil
end

function Pack:onOutgoing(command,clock)
  local verb,arg=command:match("^(%a+)%s+(.+)$")
  -- Invalidate only on bag-changing actions. Reading any bag manually
  -- cannot populate the tab or count as a change to its contents.
  if verb and (arg:find("%f[%a]backpack%f[%A]") or arg:find("%f[%a]back%f[%A]") or arg:find("%f[%a]pack%f[%A]")) and
      (verb=="put" or verb=="get" or verb=="take" or verb=="remove" or verb=="drop"
       or verb=="open" or verb=="close" or verb=="empty" or verb=="give" or verb=="sell"
       or verb=="wear" or verb=="equip" or verb=="store") then
    self.changed=true
    return true
  end
  if not verb or ("look"):sub(1,#verb)~=verb then return end
  -- 'l in 2 back', 'look inside pouch', etc. can produce identical
  -- headings or the same anonymous empty response. Fail open on overlap.
  if not (arg:match("^i%a*%s") or arg:find("back",1,true)) then return end
  -- An in-flight reply is now ambiguous. A check that hasn't been sent
  -- yet is still ours, but must wait until these other replies have passed.
  self.request=nil
  self.manualUntil=clock+window
end

function Pack:inventory(result,clock,reuse)
  self.queued=nil
  if result.incomplete then return end
  local previous=self.confirmed
  self.confirmed=nil
  for index,item in ipairs(result.items) do
    local name=item.name:lower()
    if name:find("%f[%a]backpack%f[%A]") then
      if name=="an open large leather backpack" then
        -- Equal weights can hide an exchange. Keep a two-minute fallback
        -- and recheck after a bag command even when the weight is unchanged.
        local key=table.concat({index,item.section or "",item.location or "",item.weight or "?"},"|")
        if reuse and previous and previous.key==key and not self.changed and item.weight
            and clock>=previous.at and clock-previous.at<120 then
          self.confirmed=previous
          return
        end
        self.key=key
        self.changed=nil
        self.queued=clock
      else
        self.state={items={},note=name=="a closed large leather backpack" and "Backpack is closed."
          or "First backpack is not the open large leather backpack."}
      end
      return
    end
  end
  self.state={items={},note="No backpack in inventory."}
end

-- Only the soft activity pause is capped. A competing look, rest or
-- another active reader must still block the HUD's follow-up.
function Pack:ready(clock,deferUntil,grace)
  return self.queued and clock>=(self.manualUntil or 0)
    and (clock>=(deferUntil or 0) or clock>=self.queued+grace)
end

function Pack:expire(clock)
  -- Allow one extra reply window for a competing look, never an
  -- unbounded backlog of reads when another script is busy.
  if self.queued then
    local start=math.max(self.queued,self.manualUntil or 0)
    if clock>=math.min(start+window,self.queued+2*window) then self.queued=nil end
  end
  if self.request and clock>=self.request.expires then self.request=nil end
end

function Pack:unconfirmed()
  -- Retain the last complete contents, including a confirmed empty bag.
  if self.state and not self.state.note then return end
  self.state={items={},note="Backpack check incomplete. Run dghud refresh."}
  return true
end

function Pack:begin(clock)
  self.queued=nil
  self.request={expires=clock+window}
end

local function parse(text)
  if text=="nothing" then return {} end
  local result={}
  -- Keep duplicate items separate, including identical damaged gear.
  text=text:gsub(", and ",", "):gsub(" and (an? )",", %1"):gsub(" and some ",", some ")
  for name in (text..", "):gmatch("(.-), ") do
    if not (name:match("^an? %S") or name:match("^some %S")) then return end
    result[#result+1]={name=name}
  end
  if #result>0 then return result end
end

function Pack:onLine(value,clock)
  self:expire(clock)
  local pending=self.request
  if not pending then return end
  local line=value:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("^\7+",""):gsub("%s+"," "):match("^%s*(.-)%s*$")
  if not pending.echo and line:lower()=="[sent] "..Pack.command then
    pending.echo=true
    return true
  end
  if line=="" then return end
  if not pending.body then
    line=line:gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg >%s*",""):gsub("^>%s*","")
    if line=="There is nothing inside that." or line=="The open large leather backpack is empty." then
      line="nothing."
    elseif line:sub(1,#heading)==heading then
      line=line:sub(#heading+1)
    else
      if line:match("^Inside ") or line=="I don't see what you are referring to." then self.request=nil end
      return
    end
  elseif not line:match("^[%l%d]") then
    -- Never join chat, a prompt or an action into a partial list.
    self.request=nil
    return
  end
  local text=pending.body and (pending.body.." "..line) or line
  if #text>16384 or line:find('[%[%]<>":!?]') or line:find("%..") then
    self.request=nil
    return
  end
  if text:sub(-1)~="." then
    pending.body=text
    return true
  end
  self.request=nil
  local items=parse(text:sub(1,-2))
  if not items then return end
  self.confirmed={key=self.key,at=clock}
  self.state={items=items}
  return true,true
end
return Pack
