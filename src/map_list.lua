-- Recycle the visible room rows. The thumb addresses the entire collection,
-- even when the window is too small to display more than a few entries.
local List={}
List.__index=List

local function left(e) return not e or not e.button or e.button=="LeftButton" end

function List:bind(widget)
  if widget.setWheelCallback then widget:setWheelCallback(function(e)
    local delta=tonumber(e and e.angleDeltaY) or 0
    if not self.active() or delta==0 then return end
    self.fraction=self.fraction-delta/40
    local n=math.modf(self.fraction)
    self.fraction=self.fraction-n
    if n~=0 then self:scroll(self.offset+n) end
  end) end
end

function List.new(track,thumb,active,render)
  local self=setmetatable({track=track,thumb=thumb,active=active,render=render,
    offset=0,fraction=0,total=0,capacity=1},List)
  self:bind(track)
  self:bind(thumb)
  track:setClickCallback(function(e)
    if not left(e) or not active() or not self.travel or not (e and e.y) then return end
    self:scroll((e.y-self.length/2)*self.limit/self.travel)
  end)
  if thumb.setMoveCallback and thumb.setReleaseCallback then
    thumb:setClickCallback(function(e)
      self.grab=nil
      if left(e) and active() and e and e.globalY then self.grab={y=e.globalY,at=self.offset} end
    end)
    thumb:setMoveCallback(function(e)
      local grab=self.grab
      if not grab or not active() or not self.travel or not e or not e.globalY then return end
      if e.buttons and not require("world_embed").dragHeld(e) then self.grab=nil; return end
      self:scroll(grab.at+(e.globalY-grab.y)*self.limit/self.travel)
    end)
    thumb:setReleaseCallback(function() self.grab=nil end)
  end
  return self
end

function List:scroll(n,force)
  if not self.active() or not self.draw then return end
  local offset=math.min(self.limit,math.max(0,math.floor(n+.5)))
  if offset==self.offset and not force then return end
  self.offset=offset
  if self.travel then self.draw(self.thumb,math.floor(offset*self.travel/self.limit+.5),self.length) end
  self.render(offset)
end

function List:layout(total,capacity,height,draw)
  self.total,self.capacity,self.draw=total,capacity,draw
  self.limit=math.max(0,total-capacity)
  self.travel,self.grab=nil,nil
  if self.limit>0 and height>1 then
    self.length=math.min(height-1,math.max(23,math.floor(height*capacity/total)))
    self.travel=height-self.length
    draw(self.track,0,height)
  else
    self.track:hide()
    self.thumb:hide()
  end
  self:scroll(self.offset,true)
end

function List:reset()
  self.fraction,self.offset,self.grab=0,0,nil
end
return List
