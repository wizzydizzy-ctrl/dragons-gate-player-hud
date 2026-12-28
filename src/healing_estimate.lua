-- An HP change has no source tag. Keep a short, character-local observation
-- window and accept a single gain only after an explicit self-heal result.
local Estimate={}
Estimate.__index=Estimate

local MAX_AGE, RESULT_WAIT, SETTLE, QUIET = 10, 3, 2.5, 2
function Estimate.new()
  return setmetatable({latest={},notes={}},Estimate)
end

function Estimate:block(t,reason)
  if self.pending then self.notes[self.pending.kind]=reason or "Mixed HP" end
  -- Remember the conflict until the matching opener. A later packet
  -- must not silently replace the baseline we captured at send time.
  if self.requested then self.requested.reason=reason or "Mixed HP" end
  self.loss,self.damage=nil,nil
  self.pending=nil
  self.blockedUntil=t+QUIET
end

-- Called from the HUD clock and before processing a new observation.
-- A late packet cannot revive an expired or already consumed attempt.
function Estimate:tick(t)
  if not t or (self.last and t<self.last) then
    self.pending,self.hp,self.at,self.blockedUntil,self.passive=nil,nil,nil,nil,nil
    self.loss,self.damage,self.requested=nil,nil,nil
    self.notes,self.latest={},{}
  end
  self.last=t
  if self.requested and t-self.requested.at>MAX_AGE then self.requested=nil end
  local p=self.pending
  if not p then return end
  if p.early then
    if t-p.early>0.35 then self:block(t,"Unpaired") end
    return
  end
  if not p.success then
    if t-p.start>RESULT_WAIT then self:block(t,"No result") end
    return
  end
  if t-p.success<SETTLE then return end
  self.pending=nil
  if not p.gain then self.notes[p.kind]="No HP gain"; return end
  local k=p.kind
  if (p.full and not p.capped) or (p.reported and p.reported~=p.before+p.gain) then
    self.notes[k]="Mixed HP"
    return
  end
  self.notes[k]=nil
  self.latest[k]={before=p.before,after=p.before+p.gain,capped=p.capped}
  if p.capped then return {[k.."Capped"]=1,[k.."CappedHP"]=p.gain} end
  return {[k.."Samples"]=1,[k.."Total"]=p.gain,[k.."Min"]=p.gain,[k.."Max"]=p.gain}
end

-- Learn a possible passive-recovery rhythm from three equal, unprompted
-- gains at similar intervals. Never assume a universal rate or subtract
-- presumed regeneration from a heal. Discard suspect samples instead.
local function passiveGain(self,t,amount)
  local prev=self.passive
  local gain={at=t,amount=amount}
  if prev and prev.amount==amount then
    local elapsed=t-prev.at
    if elapsed>=10 and elapsed<=120 then
      gain.interval=elapsed
      if prev.interval and math.abs(elapsed-prev.interval)<=1.5 then
        gain.period=(elapsed+prev.interval)/2
      end
    end
  end
  self.passive=gain
end

local function nearRecovery(self,t)
  local g=self.passive
  if not g or not g.period then return false end
  -- Stop predicting after two cycles without fresh evidence.
  local dt=t-g.at
  return math.abs(dt-g.period)<=2 or math.abs(dt-2*g.period)<=2
end

-- During a fight, combat text and a corresponding GMCP loss can arrive
-- in either order right before a treatment. Only an exact, recent pair
-- settles the damage. A loss during treatment still cancels that sample.
local function pairDamage(self,field,n,t)
  local other=field=="loss" and "damage" or "loss"
  local prior=self[other]
  self:block(t)
  if prior and n==prior.n and t>=prior.at and t-prior.at<=1 then
    self.blockedUntil=nil
  else
    self[field]={n=n,at=t}
  end
end

-- Server packets and text can be delivered in either order. Permit a
-- leading gain only after a self-directed command, never a command echo.
-- It still needs the matching opener within 350ms AND the success message.
function Estimate:request(kind,t,live)
  if not kind or not t then self.requested=nil; return end
  local prior=self.requested
  local r={kind=kind,at=t,before=self.hp,cap=self.cap}
  if self.pending or (prior and t-prior.at<=RESULT_WAIT) then
    self:block(t,"Overlap")
    r.reason="Overlap"
  elseif not self.hp or live==false then r.reason="No vitals"
  elseif t-self.at>MAX_AGE then r.reason="Old HP"
  elseif live and (tonumber(live.hp)~=r.before or tonumber(live.hp_max)~=r.cap) then r.reason="Mixed HP"
  elseif r.before==r.cap then r.reason="Full HP"
  elseif self.blockedUntil and t<self.blockedUntil then r.reason="Mixed HP" end
  self.requested=r
end

-- Text can veto a conflicting sample but cannot supply a missing HP packet.
function Estimate:feedback(s,t)
  local p=self.pending
  if not p then return end
  if s=="** you are fully healed." then p.full=true; return end
  local hp,cap=s:match("^%*%* current hit points: (%d+) out of (%d+)$")
  if not hp then return end
  hp,cap=tonumber(hp),tonumber(cap)
  if cap~=self.cap or hp<p.before or (p.reported and hp~=p.reported) then
    self:block(t,"Mixed HP")
  elseif hp>p.before or p.gain then p.reported=hp end
end

-- Only actual Char.Vitals events can supply measurements.
function Estimate:vitals(v,t)
  local hp,cap
  if type(v)=="table" then hp,cap=tonumber(v.hp),tonumber(v.hp_max) end
  if not hp or not cap or hp<=0 or hp>cap or cap>999999 or hp%1~=0 or cap%1~=0 then
    self.hp,self.at,self.passive=nil,nil,nil
    self:block(t,"No vitals")
    return
  end
  if self.hp and (cap~=self.cap or hp~=self.hp) then
    local p=self.pending
    if cap~=self.cap then self.passive=nil end
    local requested=self.requested
    if not p and requested and not requested.reason and t-requested.at<=RESULT_WAIT
        and cap==requested.cap and self.hp==requested.before and hp>requested.before and not nearRecovery(self,t) then
      self.pending={kind=requested.kind,early=t,before=requested.before,gain=hp-requested.before,capped=hp==cap}
      self.requested=nil
    elseif not p and cap==self.cap and hp<self.hp then
      pairDamage(self,"loss",self.hp-hp,t)
    elseif p and cap==self.cap and hp>self.hp and not p.gain and not nearRecovery(self,t) then
      p.gain,p.capped=hp-p.before,hp==cap
    else
      if not p and cap==self.cap and hp>self.hp and hp<cap
          and (not self.blockedUntil or t>=self.blockedUntil) then
        passiveGain(self,t,hp-self.hp)
      end
      -- Damage, another heal, a max-HP change, or an unpaired gain.
      self:block(t)
    end
  end
  self.hp,self.cap,self.at=hp,cap,t
end

function Estimate:observe(event,t,conflict)
  if not conflict and not self.pending and event.takenAmounts==1 and event.takenDamage
      and not event.restored and not event.healingReceived then
    pairDamage(self,"damage",event.takenDamage,t)
    return
  end
  if conflict or event.takenHits or event.takenAmounts or event.restored
      or event.healingReceived or event.aidFailures or event.handsFailures then
    local loss=not self.pending and not conflict and event.takenHits and self.loss
    self:block(t,(event.takenHits or event.takenAmounts) and "Damage" or "Mixed HP")
    if event.aidFailures then self.latest.aid=nil; self.notes.aid="Failed" end
    if event.handsFailures then self.latest.hands=nil; self.notes.hands="Failed" end
    if loss then self.loss=loss end
    return
  end
  local start=event.aidAttempts and "aid" or event.handsAttempts and "hands"
  if start then
    self.latest[start]=nil
    self.notes[start]="Waiting"
    local r=self.requested
    self.requested,self.loss,self.damage=nil,nil,nil
    if self.pending then
      if self.pending.early and self.pending.kind==start then
        self.pending.early,self.pending.start=nil,t
      else
        self:block(t,"Overlap")
        self.notes[start]="Overlap"
        return
      end
    elseif r then
      if r.kind~=start or t-r.at>RESULT_WAIT then self.notes[start]="Unpaired"
      elseif r.reason then self.notes[start]=r.reason
      elseif r.before~=self.hp or r.cap~=self.cap then self.notes[start]="Mixed HP"
      else self.pending={kind=start,start=t,before=r.before} end
    -- Some clients do not expose the send. Require a personal opener and
    -- fresh baseline, and never attribute a preceding gain in this case.
    elseif not self.hp then self.notes[start]="No vitals"
    elseif t-self.at>MAX_AGE then self.notes[start]="Old HP"
    elseif self.hp==self.cap then self.notes[start]="Full HP"
    elseif self.blockedUntil and t<self.blockedUntil then self.notes[start]="Mixed HP"
    else self.pending={kind=start,start=t,before=self.hp} end
  end
  local success=event.aidSuccess and "aid" or event.handsSuccess and "hands"
  if success then
    if event.handsSuccess and event.handsWounds then
      self.pending=nil
      self.notes.hands="Wound only"
      return
    end
    local p=self.pending
    if p and p.kind==success and not p.early and not p.success then p.success=t
    else self:block(t) end
  end
end

return Estimate
