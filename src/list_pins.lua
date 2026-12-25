-- A single character's display preferences. Skill pins are shared with
-- Training Assistant. Never sort the collector's copy or a spending queue.
local Magic=require("magic_pins")
local SkillSort=require("skill_sort")
local Pins={}; Pins.__index=Pins

function Pins.new(hud,store)
  return setmetatable({hud=hud,store=store or Magic.new()},Pins)
end
function Pins:reset()
  self.owner,self.pins,self.error=nil,nil,nil
end

function Pins:get()
  local h=self.hud
  local run=h.insights and h.insights.run
  if not h.character_entry_started or not h.insight_identity or not run
      or h.insight_identity:lower()~=run.key then return end
  if self.owner~=run.key then
    local magic,err=self.store:load(run.key)
    self.owner,self.error=run.key,err
    self.pins=magic or {runes={},spells={}}
    self.pins.skills={}
    for name in pairs(h.insights.smart:pins(run.key)) do
      self.pins.skills[name:lower()]=true
    end
  end
  return self.pins,self.owner
end

local function choices(items,kind,pins)
  local rows,seen={},{}
  local function add(name)
    if type(name)~="string" or name=="" then return end
    local skill=kind=="skills"
    if skill then name=SkillSort.canonicalName(name) or name end
    local key=name:lower()
    if seen[key] then return end
    seen[key]=true
    local pinned=pins[key]==true
    rows[#rows+1]={name=name,pinned=pinned,
      disabled=skill and SkillSort.skillId(name)==SkillSort.DODGING and not pinned}
  end
  for _,row in ipairs(items or {}) do add(row.name) end
  -- Allow removing a pin even after forgetting a spell or changing classes.
  for name in pairs(pins) do add(name) end
  table.sort(rows,function(a,b) return a.name:lower()<b.name:lower() end)
  return SkillSort.prioritize(rows,pins,kind~="skills")
end

function Pins:report()
  local pins,owner=self:get()
  if not owner then return nil,"Enter the world to choose pins." end
  local h=self.hud
  local source=h.collector.snapshot
  return {owner=owner,character=h.insight_identity,
    skills=choices(source.skills and source.skills.items,"skills",pins.skills),
    runes=choices(source.runes and source.runes.items,"runes",pins.runes),
    spells=choices(h.spells and h.spells.items,"spells",pins.spells)}
end

function Pins:toggle(kind,selection)
  local report,err=self:report()
  if not report then return nil,err end
  if type(selection)~="table" or selection.owner~=report.owner then
    return nil,"Character changed. Reopen Pinned Lists."
  end
  if kind~="skills" and kind~="runes" and kind~="spells" then return nil,"Unknown list." end
  local name
  for _,row in ipairs(report[kind]) do
    if row.name==selection.name and not row.disabled then name=row.name; break end
  end
  if not name then return nil,"Choose an available entry." end
  local ok
  if kind=="skills" then
    ok,err=self.hud.insights.smart:pin(report.owner,name)
  else
    if self.error then return nil,self.error end
    ok,err=self.store:toggle(report.owner,kind,name)
  end
  if not ok then return nil,err end
  self:reset()
  return true
end
return Pins
