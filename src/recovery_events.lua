-- Personal recovery only. Keep a bounded wait for a treatment result, never
-- a character name, wound list or HP reading.
local Recovery={}
Recovery.__index=Recovery

local tend="you tend your wounds."
local outcomes={
  ["you feel a little better."]="aidSuccess",
  ["the bandage you applied comes loose and falls off."]="aidFailures",
  ["your first aid teacher would be most disappointed."]="aidFailures",
  ["you're not certain if that helped or hurt."]="aidFailures",
  ["you drop your bandages and have to start again."]="aidFailures",
  ["more bandages down the drain..."]="aidFailures",
  ["you don't think you succeeded in treating the injury."]="aidFailures",
  ["you were unable to find the source of the injury."]="aidFailures",
}

-- The deity line is followed by "You suddenly feel better." Individual
-- wounds and the ** fully healed status are not separate treatments.
local deity="you feel the healing power of your deity channel through you!"
local restores={
  [deity]=true,
  [deity.." you suddenly feel better."]=true,
  ["you are granted restored health and vitality!"]=true,
  ["you are healed and restored to full vitality!"]=true,
  ["you feel healthier!"]=true,
  ["you feel healthier."]=true,
}

function Recovery.new()
  return setmetatable({},Recovery)
end

local function echo(s)
  return s=="" or s=="q c" or s=="stand" or s=="look" or s=="treat"
    or s:match("^treat [%a'%-]+$") or s:match("^%[%d+ sec%. delay%]$")
end

-- Only an explicit HP unit and direction can supply an amount.
local function points(s)
  local who,n,unit=s:match("^(.+) for (%d+) ([a-z ]+)[.!]$")
  if not n or (unit~="hp" and unit~="hit points" and unit~="hit point") then return nil end
  n=tonumber(n)
  if n<=0 or n>999999 then return nil end
  if who=="you heal yourself" then
    return {healingDone=n,doneAmounts=1,healingReceived=n,receivedAmounts=1,restored=1}
  elseif who=="you are healed" or who:match("^%a[%a'%-]* heals you$") then
    return {healingReceived=n,receivedAmounts=1,restored=1}
  elseif who:match("^you heal %a[%a'%-]*$") and who~="you heal you" then
    return {healingDone=n,doneAmounts=1}
  end
  return nil
end

function Recovery:line(raw)
  if type(raw)~="string" or #raw>4096 then self.left=nil; return nil end
  local s=raw:gsub("\27%[[%d;]*m",""):gsub("\7",""):lower():gsub("%s+"," ")
    :gsub("^ ",""):gsub(" $",""):gsub("^%[%d+%] %d+/%d+ hp, %d+/%d+ ftg *> *","")
    :gsub("^prompt> *",""):gsub("^> *","")
  if self.left and self.left>0 and echo(s) and not (s=="" and raw:find(">",1,true)) then
    self.left=self.left-1
    return nil
  end
  local pending=self.left
  self.left=nil
  if s==tend then
    self.left=6
    return {aidAttempts=1}
  end
  if pending and outcomes[s] then return {[outcomes[s]]=1} end
  if s:sub(1,#tend+1)==tend.." " then
    local outcome=outcomes[s:sub(#tend+2)]
    if outcome then return {aidAttempts=1,[outcome]=1} end
  end
  if restores[s] then return {restored=1} end
  if s:find("heal",1,true) then return points(s) end
  return nil
end

return Recovery
