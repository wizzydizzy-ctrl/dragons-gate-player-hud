-- Read only confirmed teller replies. An ordinary box (or someone else's
-- container description) is not evidence of a safety deposit box.
local Bank={}
Bank.__index=Bank

local requests={
  ["You approach a teller and quietly request an account balance..."]="balance",
  ["You approach a teller and quietly request to make a withdrawal..."]="balance",
  ["You approach a teller, place your coins on the counter, and quietly request to make a deposit..."]="balance",
  ["You approach a teller and quietly request your safety deposit box..."]="box",
}
function Bank.new(room,save)
  return setmetatable({room=room,save=save},Bank)
end

function Bank:outgoing(command)
  if not self.held or type(command)~="string" then return end
  local cmd=command:lower():gsub("%s+"," "):match("^%s*(.-)%s*$")
  local object=cmd:match("^l in (.+)$") or cmd:match("^look in (.+)$")
  self.look=nil
  if object=="box" or object=="steel box" or object=="open steel box" then
    self.look={expires=os.time()+10}
  end
end

local function contents(text)
  -- Only split at article boundaries. Keep duplicates and compound names.
  text=text:gsub(", and ",", "):gsub(" and (an? )",", %1"):gsub(" and some ",", some ")
  local rows={}
  for item in (text..", "):gmatch("(.-), ") do
    if #item>200 or not (item:match("^an? %a") or item:match("^some %a")) then return end
    rows[#rows+1]={item,""}
  end
  if #rows>0 then return rows end
end

function Bank:line(raw)
  if type(raw)~="string" or #raw>4096 then self.look=nil;return end
  if not self.pending and not self.held and not raw:find("approach a teller",1,true) then return end
  local line=raw:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("%s+"," "):match("^%s*(.-)%s*$")
  if line=="" then return end
  if requests[line] then
    self.pending,self.expires,self.look=requests[line],os.time()+10,nil
    return
  end
  if line:match("^The teller accepts the .-steel box and places it back in the vault%.$") then
    self.held,self.look,self.pending=nil,nil,nil
    return
  end
  if self.pending then
    local kind=self.pending
    self.pending=nil
    if os.time()>self.expires then return end
    if kind=="box" then
      self.held=line=="The teller hands you a closed steel box."
    elseif line:match('^The teller says, "Since you don.t currently have an account with us,') then
      self.pending=kind
    else
      local money=line:match('^The teller whispers to you, "You have an account balance of (%d+) silver%."$')
        or line:match('^The teller says, "Your new account balance is (%d+) silver%."$')
      if money and #money<=15 then self.save("balance",{{self.room,money.." silver"}}) end
    end
    return
  end
  if self.held then
    local added=line:match("^You place the ([%w][%w '%-]+) within your open steel box%.$")
    local removed=line:match("^You remove the ([%w][%w '%-]+) from your open steel box%.$")
    if added or removed then
      self.look=nil
      if #(added or removed)<=200 then self.save("moves",{added or removed,added and "Put in" or "Took out"}) end
      return
    end
  end
  local q=self.look
  if not q then return end
  self.look=nil
  if os.time()>q.expires then return end
  if not q.text and (line=="There is nothing inside that." or line=="The open steel box is empty.") then
    return self.save("box",{{self.room,"Empty"}})
  end
  local part=q.text and line or line:match("^Inside the open steel box you see (.+)$")
  if not part or part:find("[^%w ,'%-%(%).]") or part:find("%..") then return end
  local text=q.text and q.text.." "..part or part
  if #text>16384 then return end
  if text:sub(-1)~="." then q.text=text;self.look=q;return end
  local rows=contents(text:sub(1,-2))
  if rows then
    table.insert(rows,1,{self.room,#rows.." items"})
    self.save("box",rows)
  end
end
return Bank
