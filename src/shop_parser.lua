-- Parse server replies only. Never infer a receipt from a command, shop list,
-- wallet change, bargaining outcome or the RuneMage's payment line alone.
local Parser = {}
Parser.__index = Parser

local refusals = {
  ["You don't have enough money to purchase it!"] = "Insufficient funds",
  ["You don't have enough money to renew it!"] = "Insufficient funds",
  ["You don't have enough money to renew that rune!"] = "Insufficient funds",
  ["We're not aware of any elemental rune by that name."] = "Unknown elemental rune",
  ["We don't have any of those in stock right now."] = "Out of stock",
  ["Sorry, not interested. We don't buy that kind of thing used."] = "Merchant declined used item",
  ["You need to unready that item so I can look at it."] = "Unready the item first",
  ["That's not worth anything to me. If you don't want it, perhaps you should give it away."] = "No resale value",
}

local function clean(line)
  if type(line) ~= "string" or #line > 512 then return nil end
  line = line:gsub("\27%[[%d;]*m", ""):gsub("^\7+", ""):gsub("\r?\n$", ""):gsub("\r$", "")
  line = line:gsub("[ \t]+", " "):gsub("^ ", ""):gsub(" $", "")
  if not line:find("%c") then return line end
end

-- Keep the two currencies separate. The receipt gives the total, even for
-- several items. An explicit zero is a price, an absent price is not.
local function money(text)
  if text == "payment" or text == "money" or text == "some coins" or text == "coins"
      or text == "?" then return {} end
  text = text:gsub(" *%+ *", "+")
  local g, s = text:match("^([%d?]+)gp%+([%d?]+)sp$")
  if not g then
    g = text:match("^([%d?]+)gp$")
    s = text:match("^([%d?]+)sp$")
  end
  if not g and not s then return nil end
  if #(g or "") > 12 or #(s or "") > 12 then return nil end
  if text:find("?", 1, true) then return {} end
  return {gold=tonumber(g) or 0, silver=tonumber(s) or 0}
end

local function item(description)
  local name = description:gsub("^the ", ""):gsub("^an? ", "")
  local count, rest = name:match("^(%d+)x? (.+)$")
  if count then
    name = rest:gsub("^x ", "")
  else
    rest, count = name:match("^(.+) %(x(%d+)%)$")
    if count then name = rest end
  end
  local quantity = tonumber(count or "1")
  if quantity < 1 or quantity > 999999 or #name > 128 then return nil end
  if name == "the" or name == "a" or name == "an" then return nil end
  if not name:match("^[A-Za-z][A-Za-z0-9 '%-]*$") then return nil end
  return name, quantity
end

local function receipt(text)
  local price, description = text:match("^The merchant accepts your (.-) and hands you (.+)%.$")
  local kind = "buy"
  if not price then
    -- Successful and unsuccessful bargaining can both precede actual payment.
    text = text:gsub("^After an unsuccessful bargaining session, the merchant ", "The merchant ")
               :gsub("^After a successful bargaining session, the merchant ", "The merchant ")
    price, description = text:match("^The merchant hands you (.-) for (.+)%.$")
    kind = "sell"
  end
  if not price then return nil end
  local event = money(price)
  local name, quantity = item(description)
  if not event or not name then return nil end
  event.kind, event.name, event.quantity = kind, name, quantity
  return event
end

local tube = "and presses a glowing tube against the rune."
local finish = "There is a slight stinging sensation and then the tube is removed."
local function renewalPayment(text)
  local price, action = text:match("^The RuneMage accepts your (.-) (and presses .+)$")
  if not price then
    action = text:match("^The RuneMage waves away your coins %(there is no charge today%) (and presses .+)$")
    if action then price = "0sp" end
  end
  if action == tube or action == tube .. " " .. finish then return money(price), action == tube end
end

local function renewal(text, payment)
  local name = text:match("^The ([A-Za-z][A-Za-z' %-]*) rune has been renewed as requested%.$")
  if name then
    if #name > 80 then return nil end
  elseif text ~= "The rune has been renewed as requested." then
    return nil
  end
  local event = payment or {}
  event.kind, event.name, event.quantity = "renew", name, 1
  return event
end

-- Bound wrapping to the next physical line. Never buffer a general line of
-- output or attach a price across a prompt, new purchase or unrelated reply.
local function fragment(text)
  if #text<=224 and text:match("^The RuneMage waves away your [a-zA-Z ,%.%(%)]+$") and not text:find("%.$") then return true end
  if #text > 224 or text:find("[.!?]$") or text:find("[^A-Za-z0-9 +',.%-]") then return false end
  return text:match("^The merchant accepts your%f[%A]")
      or text:match("^The merchant hands you%f[%A]")
      or text:match("^After an unsuccessful bargaining session,")
      or text:match("^After a successful bargaining session,")
      or text:match("^The RuneMage accepts your%f[%A]")
      or text:match("^The [A-Za-z' %-]+ rune$")
      or text:match("^The [A-Za-z' %-]+ rune has%f[%A]")
end

function Parser.new()
  return setmetatable({}, Parser)
end

function Parser:feed(line)
  -- Most game output cannot start a receipt. Avoid allocating normalized
  -- strings on combat, movement and other high-volume lines.
  if not self.partial and not self.payment and (type(line)~="string"
      or not line:find("^[TAWYS%s\7\27]")) then return end
  local text = clean(line)
  -- Older personal scripts echo two read-only commands inside the receipt.
  -- Only tolerate that exact adjacent pair, once. A lone echo, prompt or
  -- unrelated reply still invalidates the price.
  if self.payment and not self.partial and not self.expectFinish and not self.gap then
    if not self.echo and text=="info runespell" then self.echo=1; return end
    if self.echo==1 and text=="info magic" then self.echo=2; return end
    -- Older releases printed a local queue-stop notice between those two
    -- echoes. Only a named acknowledgement can finish a free receipt here.
    if self.payment.gold==0 and self.payment.silver==0 then
      if self.echo==1 and text=="" then self.echo=3; return end
      if self.echo==3 and text=="[DGHUD Quick Commands] shoprenewall stopped because you sent another command." then self.echo=4; return end
      if self.echo==4 and text=="" then self.echo=5; return end
      if self.echo==5 and text=="info magic" then self.echo=6; return end
      if self.echo==6 and text=="" then self.echo=7; return end
      if self.echo==7 and text and text:match("^The .+ rune has been renewed as requested%.$") then self.echo=2 end
    end
    if self.echo and self.echo~=2 then self.payment=nil end
  end
  self.echo=nil
  local partial, payment, gap, expectFinish = self.partial, self.payment, self.gap, self.expectFinish
  self.partial, self.payment, self.gap, self.expectFinish = nil, nil, nil, nil
  if not text then return nil end
  if text == "" then
    if payment and not gap and not partial then self.payment, self.gap = payment, true end
    return nil
  end
  local reason = refusals[text]
  if reason then
    local renew = reason=="Unknown elemental rune" or text:find("money to renew ",1,true)~=nil
    return {kind="refusal", quantity=1, reason=reason, renewal=renew}
  end
  if payment and expectFinish and text == finish then
    self.payment = payment
    return nil
  end
  local joined = partial and text:match("^[a-z0-9]")
  if joined then text = partial .. " " .. text
  elseif partial then payment = nil end
  local event = receipt(text) or renewal(text, payment)
  if event then return event end
  local paid, short = renewalPayment(text)
  if paid then
    if not joined then self.sent=nil end
    self.payment, self.expectFinish = paid, short
  elseif not joined and fragment(text) then
    self.partial = text
    if text:match(" rune%f[%A]") then self.payment = payment end
  end
  return nil
end

return Parser
