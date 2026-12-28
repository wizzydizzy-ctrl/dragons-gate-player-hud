-- A single character's display preferences. Skill pins are shared with
-- Training Assistant. Never sort the collector's copy or a spending queue.
local Order=require("list_order")
local Magic=require("magic_pins")
local SkillSort=require("skill_sort")
local Pins={}; Pins.__index=Pins

function Pins.new(hud,store,orderStore)
  return setmetatable({hud=hud,store=store or Magic.new(),orderStore=orderStore or Order.new()},Pins)
end
function Pins:reset()
  self.owner,self.pins,self.error,self.orderError=nil,nil,nil,nil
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
    local layouts,reason=self.orderStore:load(run.key)
    self.pins.order,self.orderError=layouts or Order.defaults(),reason
    self.pins.skills={}
    for name in pairs(h.insights.smart:pins(run.key)) do
      self.pins.skills[name:lower()]=true
    end
  end
  return self.pins,self.owner
end

local function choices(items,kind,pins,layout,sort)
  local rows,seen={},{}
  local function add(name,item)
    if type(name)~="string" or name=="" then return end
    local skill=kind=="skills"
    if skill then name=SkillSort.canonicalName(name) or name end
    local key=name:lower()
    if seen[key] then return end
    seen[key]=true
    local dodging=skill and SkillSort.skillId(name)==SkillSort.DODGING
    local pinned=pins[key]==true and not dodging
    local positions=pinned and layout.top or layout.slots
    local detail
    if item then
      if skill and item.level and item.remain then detail="L"..item.level.." · "..item.remain.." uses"
      elseif item.remaining then detail=item.remaining.." weaves"
      elseif item.casts then detail="#"..item.number.." · "..item.casts.." casts" end
    end
    rows[#rows+1]={name=name,key=key,pinned=pinned,fixed=positions[key]~=nil,
      disabled=dodging and not pins[key],missing=not item,detail=detail}
  end
  for _,item in ipairs(Order.sorted(kind,items,pins,layout,sort)) do add(item.name,item) end
  -- Missing entries can be unpinned without putting them in a game report.
  local missing={}
  for name in pairs(pins) do if not seen[name] then missing[#missing+1]=name end end
  table.sort(missing)
  for _,name in ipairs(missing) do add(SkillSort.canonicalName(kind=="skills" and name) or name) end
  return rows
end

function Pins:report(target)
  local pins,owner=self:get()
  if not owner then return nil,"Enter the world to organize lists." end
  local h=self.hud
  local source=h.collector.snapshot
  target=target=="main" and "main" or "sidebar"
  local settings=h.settings and h.settings.display or {}
  local sort=SkillSort.normalize(settings[target.."_skill_sort"])
  local data={owner=owner,character=h.insight_identity,target=target,orderError=self.orderError,
    rules={skills=sort,runes=pins.order.runes.sort or Order.rules(),spells=pins.order.spells.sort or Order.rules()},
    format=settings.main_skills~=false,
    skills=choices(source.skills and source.skills.items,"skills",pins.skills,pins.order.skills,sort),
    runes=choices(source.runes and source.runes.items,"runes",pins.runes,pins.order.runes),
    spells=choices(h.spells and h.spells.items,"spells",pins.spells,pins.order.spells)}
  return data
end

function Pins:change(kind,action)
  if type(action)~="table" or not Order.keys[kind] then return nil,"Choose a valid list." end
  local data,err=self:report(action.display)
  if not data then return nil,err end
  if action.owner~=data.owner then return nil,"Character changed. Reopen List Order & Pins." end
  local layout=self.pins.order[kind]
  local updated
  if action.op=="sort" or action.op=="copy" then
    local rules=data.rules[kind]
    if action.op=="sort" then
      rules=Order.rule(kind,rules,action.field,action.value)
      if not rules then return nil,"Choose a sort field." end
    end
    if kind=="skills" then
      local destination=data.target
      if action.op=="copy" then destination=data.target=="main" and "sidebar" or "main" end
      local prefs=self.hud:skillSettings()
      prefs[destination.."_skill_sort"]=rules
      local saved,why=self.hud:setSkillSettings(prefs)
      if not saved then return nil,why end
      return true
    end
    if action.op=="copy" then return nil,"Shared list." end
    updated={top=layout.top,slots=layout.slots,sort=rules}
    if rules.primary=="none" then updated.sort=nil end
  else
    updated,err=Order.edit(layout,data[kind],action)
    if not updated then return nil,err end
  end
  if self.orderError then return nil,self.orderError end
  local saved,why=self.orderStore:save(data.owner,kind,updated)
  if not saved then self:reset();return nil,why end
  self.pins.order=saved
  return true
end

function Pins:toggle(kind,selection)
  local report,err=self:report()
  if not report then return nil,err end
  if type(selection)~="table" or selection.owner~=report.owner then
    return nil,"Character changed. Reopen List Order & Pins."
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
