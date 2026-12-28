-- The options scroll box owns these labels. Only visible rows need widgets.
local Order=require("list_order")
local Menu={}
local labels={name="Name",level="Level",uses="Uses left",ready="Ready",number="Number",
  category="Category",remaining="Weaves",casts="Casts",alignment="Alignment",alias="Alias",none="None"}
local function keyLabel(key,first)
  if first and key=="none" then return "Default" end
  return labels[key]
end
local function direction(key,dir)
  if key=="none" then return "—" end
  local asc=dir=="asc"
  if key=="ready" then return asc and "Ready first" or "Ready last" end
  if key=="category" then return asc and "Combat first" or "Utility first" end
  if key=="name" or key=="alias" or key=="alignment" then return asc and "A → Z" or "Z → A" end
  return asc and "Low → high" or "High → low"
end

function Menu.layout(view,page,show,setY,width,pageSize,hints)
  local kind,sort=page.kind,page.sort
  local skills=kind=="skills"
  local y=0
  -- Each line can wrap independently without overlapping the next one.
  local function line(cells)
    local x,h,weight=0,0,0
    for _,cell in ipairs(cells) do weight=weight+(cell[5] or 1) end
    local units=0
    for _,cell in ipairs(cells) do
      units=units+(cell[5] or 1)
      local right=math.floor(width*units/weight)
      h=math.max(h,show(cell[1],cell[2],x,math.max(1,right-x-2),cell[3],cell[4]))
      x=right
    end
    y=y+h;setY(y)
  end
  local function draw()
    page.notice,page.error=nil,nil
    return view:layoutColorMenu(view.layout)
  end
  local function save(args,message,focus)
    page.saving=true
    args.owner,args.display=page.owner,page.target
    local ok,saved,err=pcall(view.options_action_callback,"list_order",kind,args)
    if view.pin_page~=page then return end
    if ok and saved then
      view:showPinMenu(kind,message or "Order saved",nil,page,nil,focus)
      return true
    end
    local why=ok and err or "Could not save. Try again."
    view:showPinMenu(kind,nil,why,page)
    return nil,why
  end
  local function toggleSort()
    page.expanded=not page.expanded;page.selected,page.confirm,page.pick=nil,nil,nil
    return draw()
  end
  local function target(value)
    return function() return view:showPinMenu(kind,nil,nil,page,value) end
  end
  line({{"back","‹ Options"},{"title",page.character or page.owner,"title",nil,2},{"close","Close"}})
  local tabs={}
  for _,k in ipairs({"skills","runes","spells"}) do
    tabs[#tabs+1]={k,k:gsub("^%l",string.upper),k==kind and "active"}
  end
  line(tabs)
  local summary={}
  for i,key in ipairs(Order.fields) do
    local field=sort[key]
    if field~="none" then
      summary[#summary+1]=labels[field]..(sort[Order.directions[i]]=="asc" and " ↑" or " ↓")
    end
  end
  local scope=skills and (page.target=="main" and "Main" or "Sidebar") or "Both"
  local rules=#summary==0 and "Default" or table.concat(summary," · ")
  line({{"sort",scope.." · "..rules,page.expanded and "active" or "title",toggleSort,3},
        {"edit",page.expanded and "Done" or "Sort…",nil,toggleSort}})
  if page.expanded then
    if skills then
      local main=page.target=="main"
      line({{"main","Main",main and "active",target("main")},
        {"sidebar","Sidebar",not main and "active",target("sidebar")},
        {"copy",main and "Copy to sidebar" or "Copy to main",nil,function()
          return save({op="copy"},"Sort rules copied")
        end}})
    end
    local function change(field,choice)
      return save({op="sort",field=field,value=choice},"Sort saved")
    end
    for i=1,math.min(3,#Order.keys[kind]) do
      local field,dir=Order.fields[i],Order.directions[i]
      local key=sort[field]
      local off=i>1 and sort[Order.fields[i-1]]=="none"
      local function selectField()
        if page.pick==field then page.pick=nil else page.pick=field end
        return draw()
      end
      line({{field,i..". "..keyLabel(key,i==1).."  ›",off and "disabled" or page.pick==field and "active",selectField},
            {dir,direction(key,sort[dir]),(off or key=="none") and "disabled",function() return change(dir) end}})
      if page.pick==field then
        local cells={}
        local function offer(v)
          cells[#cells+1]={"choose_"..v,keyLabel(v,i==1),v==key and "active",function() return change(field,v) end}
          if #cells==(width<335 and 2 or 3) then line(cells);cells={} end
        end
        for _,v in ipairs(Order.keys[kind]) do
          local used=false
          for _,k in ipairs(Order.fields) do if k~=field and sort[k]==v then used=true end end
          if not used or key~="none" then offer(v) end
        end
        if i>1 or not skills then offer("none") end
        if #cells>0 then line(cells) end
      end
    end
    local tip=skills and "Skill sort is profile-wide. Positions and pins belong to this character in both views."
      or "These rules apply to this character in both views."
    if skills and not page.format then tip=tip.." Turn on Main Skills Format for sorted main output." end
    line({{"tip",tip}})
  end
  local selected=page.selected
  local status=page.error or page.notice or page.orderError
  if not status then
    if #page.rows==0 then status="Run "..hints[kind]..", then reopen this list."
    elseif selected then status="Move "..selected.name.." to a numbered row. You can change pages."
    elseif page.confirm then status=page.confirm=="reset" and "Free all fixed positions? Pins and sort rules stay." or "Fix all current positions? New entries still sort."
    else status="Select a name to move it. Click Auto to fix its spot or Fixed to free it. Changes save immediately." end
  end
  line({{"hint",status,(page.error or page.orderError) and "error"}})
  if selected then
    line({{"cancelMove","Cancel move",nil,function() page.selected=nil;return draw() end}})
  elseif page.confirm then
    line({{"confirm","Confirm","active",function()
      return save({op=page.confirm},page.confirm=="reset" and "Positions cleared" or "Current order fixed")
    end},{"cancel","Cancel",nil,function() page.confirm=nil;return draw() end}})
  else
    line({{"freeze","Fix current order",#page.rows==0 and "disabled",function() page.confirm="freeze";return draw() end},
      {"reset","Clear positions",nil,function() page.confirm="reset";return draw() end}})
  end
  if page.pages>1 then
    line({{"previous","‹ Prev",page.number==1 and "disabled"},{"count",page.number.." / "..page.pages,"title"},
      {"next","Next ›",page.number==page.pages and "disabled"}})
  end
  for i=1,pageSize do
    local index=(page.number-1)*pageSize+i
    local row=page.rows[index]
    if not row then break end
    local function move(src,dest)
      local message=src.key==dest.key and "Fixed · " or "Moved · "
      return save({op="move",key=src.key,target=dest.key},message..src.name,src.key)
    end
    local function selectRow()
      if selected then
        if selected.key~=row.key then return move(selected,row) end
        page.selected=nil
      else page.selected=row;page.confirm,page.expanded,page.pick=nil,nil,nil end
      return draw()
    end
    local function arrow(step)
      local dest=page.rows[index+step]
      local possible=dest and not dest.missing and row.pinned==dest.pinned
      return {(step<0 and "up" or "down")..i,step<0 and "↑" or "↓",not possible and "disabled",
        function() return move(row,dest) end,.58}
    end
    local title=(row.missing and "Absent · " or index..". ")..row.name
    if row.detail then title=title.." · "..row.detail end
    if selected then
      local disabled=row.missing or row.pinned~=selected.pinned
      line({{"row"..i,title,disabled and "disabled" or row.key==selected.key and "active",selectRow}})
    else
      local pin={i,row.disabled and "—" or row.pinned and "Pinned" or "Pin",row.disabled and "disabled" or row.pinned and "active",nil,1.15}
      local name={"row"..i,title,row.missing and "disabled" or row.fixed and "title",selectRow,4.6}
      local mode={"auto"..i,row.fixed and "Fixed" or "Auto",row.fixed and "active",
        function()
          if row.fixed then return save({op="auto",key=row.key},"Automatic · "..row.name,row.key) end
          return move(row,row)
        end,1}
      if row.missing then line({pin,name})
      elseif width<418 then
        line({name})
        line({pin,arrow(-1),arrow(1),mode})
      else line({pin,name,arrow(-1),arrow(1),mode}) end
    end
  end
  return y
end
return Menu
