-- Lists are dated quotes. They never enter purchase totals or hunting income.
local Storage=require("character_storage")
local Stock={}
Stock.__index=Stock
local LIMIT=512*1024
local function valid(s)
  return type(s)=="string" and s~="" and #s<=150 and not s:find("[%c<>]")
end
local function pack(key,shops)
  local lines={}
  for _,v in ipairs(shops) do
    lines[#lines+1]=table.concat({"L",v.room,v.shop,v.time},"\t").."\n"
    for _,x in ipairs(v.rows) do
      lines[#lines+1]=table.concat({"Q",x.name,x.fresh,x.qty,x.price},"\t").."\n"
    end
  end
  local body=table.concat(lines)
  return "DGHUD-Stock-1\t"..Storage.checksum(key.."\n"..body).."\n"..body
end
local function parse(key,bytes)
  if bytes==false then return {} end
  if bytes=="off\n" then return {} end
  if type(bytes)~="string" or #bytes>LIMIT then return end
  local shops,seen={},{}
  local v
  for line in bytes:gmatch("\n([^\n]+)") do
    local room,name,at=line:match("^L\t(%d+)\t([^\t]+)\t(%d+)$")
    if room then
      if #room>9 or room=="0" or seen[room] or #shops>=32 or not valid(name)
        or not tonumber(at) or tonumber(at)>4102444800 then return end
      v={shop=name,room=tonumber(room),time=tonumber(at),rows={}}
      seen[room]=true;shops[#shops+1]=v
    else
      local item,fresh,qty,price=line:match("^Q\t([^\t]+)\t(%a+)\t(%d+)\t(%d+)$")
      if not v or not valid(item) or (fresh~="Yes" and fresh~="No")
         or #qty>7 or #price>12 or #v.rows>=256 then return end
      v.rows[#v.rows+1]={name=item,fresh=fresh,qty=tonumber(qty),price=tonumber(price)}
    end
  end
  if pack(key,shops)==bytes then return shops end
end
function Stock.new(store,key,enabled)
  local file=Storage.filename(key,"listed-")
  local bytes=store:readData(file,LIMIT)
  local saved=parse(key,bytes)
  return setmetatable({file=file,store=store,key=key,expected=bytes,saved=saved or {},current={},
    bad=not saved,enabled=enabled,remember=saved~=nil and bytes~=false and bytes~="off\n"},Stock)
end
function Stock:save(shops,remember)
  local bytes=remember and pack(self.key,shops) or "off\n"
  if self.bad or #bytes>LIMIT or not self.store:writeData(self.file,self.expected,bytes,LIMIT) then
    self.error=true
    return nil,"Could not save prices. Existing file preserved."
  end
  self.saved,self.expected,self.remember,self.error=shops,bytes,remember,nil
  return true
end
function Stock:toggle()
  if not self.enabled then return nil,"Turn on History to change saved price settings." end
  self.pending=nil
  return self:save({},not self.remember)
end
local function updated(list,shop)
  local result={shop}
  for _,v in ipairs(list) do
    if v.room~=shop.room and #result<32 then result[#result+1]=v end
  end
  return result
end
function Stock:report()
  local list=self.enabled and self.remember and self.saved or {}
  for i=#self.current,1,-1 do list=updated(list,self.current[i]) end
  return list
end
function Stock:request(cmd,location)
  self.pending=nil
  if not location or type(cmd)~="string" then return end
  local name,id=location:match("^(.-)%s+#(%d+)$")
  if not valid(name) or #id>9 then return end
  local c=cmd:lower():match("^%s*(.-)%s*$"):gsub("%s+"," ")
  if c=="shop list" or c=="shop list all" then
    self.pending={v={room=tonumber(id),shop=name,time=os.time(),rows={}},left=8}
  end
end
local function value(label)
  local gold,silver=label:match("^(%d+)gp%+(%d+)sp$")
  if not gold then gold=label:match("^(%d+)gp$");silver=label:match("^(%d+)sp$") end
  if not (gold or silver) or #(gold or "")>9 or #(silver or "")>9 then return end
  return (tonumber(gold) or 0)*100+(tonumber(silver) or 0)
end
function Stock:line(raw)
  local q=self.pending
  if not q then return end
  self.pending=nil
  if type(raw)~="string" or #raw>256 or math.abs(os.time()-q.v.time)>12 then return end
  local text=raw:gsub("\27%[[0-?]*[ -/]*[@-~]",""):gsub("\r$","")
  local rows=q.v.rows
  if not q.header then
    q.left=q.left-1
    if text:match("^%s*Id#%s+Item Type%s+Item Name%s+New%s+Qty%s+Value%s*$") then q.header=true end
    if q.header or q.left>0 then self.pending=q end
    return
  end
  if #rows==0 and text:match("^%s*%-[%s%-]+$") then self.pending=q;return end
  if text:match("^%s*$") or text:match("^%s*>%s*$") then
    if #rows==0 then return end
    self.current=updated(self.current,q.v)
    if self.enabled and self.remember then self:save(updated(self.saved,q.v),true) end
    return true
  end
  -- Fixed-width type column may itself have spaces. The trailing fields
  -- anchor the record so chat, prompts and partial listings cannot replace it.
  local id=text:match("^%s*(%d+)%s+")
  local name,fresh,qty,label=text:sub(16):match("^%s*(.-)%s+(%a+)%s+x(%d+)%s+([%dgp+s]+)%s*$")
  local n=label and value(label)
  if not id or #id>3 or tonumber(id)<=(q.lastID or 0) or not n or #rows>=256 or not valid(name)
      or (fresh~="Yes" and fresh~="No") or #qty>7 then return end
  q.lastID=tonumber(id) -- Out-of-stock items can leave gaps in the numbering.
  rows[#rows+1]={name=name,fresh=fresh,qty=tonumber(qty),price=n}
  self.pending=q
end
return Stock
