local Parser = require("shop_parser")

-- Synthetic merchandise, rune names and amounts. No saved game transcript.
local paid = "The RuneMage accepts your 2gp+7sp and presses a glowing tube against the rune."
local tail = "There is a slight stinging sensation and then the tube is removed."
local renewed = "The silver-mist rune has been renewed as requested."
local purchase = "The merchant accepts your 9sp and hands you the wool cap."
local sale = "The merchant hands you 1gp for the brass lantern."
local function check(e, kind, name, gold, silver, quantity)
  assert(e, "expected a shop event")
  eq(e.kind, kind)
  eq(e.name, name)
  eq(e.quantity, quantity or 1)
  eq(e.gold, gold)
  eq(e.silver, silver)
  if kind == "refusal" then assert(type(e.reason) == "string" and #e.reason > 0)
  else eq(e.reason, nil) end
end

test("shop confirms gp, sp, mixed payment and explicit zero", function()
  local p = Parser.new()
  check(p:feed(purchase), "buy", "wool cap", 0, 9)
  check(p:feed("The merchant accepts your 8gp and hands you the small chest."), "buy", "small chest", 8, 0)
  check(p:feed("The merchant accepts your 2gp+14sp and hands you the pouch of chalk."), "buy", "pouch of chalk", 2, 14)
  check(p:feed("The merchant accepts your 0sp and hands you the cloth belt."), "buy", "cloth belt", 0, 0)
end)

test("shop counts identical real receipts separately and ignores follow-up output", function()
  local p = Parser.new()
  for i=1,24 do
    eq(p:feed("You step forward and speak with the proprietor..."), nil)
    eq(p:feed(""), nil)
    check(p:feed(purchase), "buy", "wool cap", 0, 9)
    eq(p:feed("The merchant luckily has one in your size."), nil)
  end
  eq(p:feed("This visit: 24 wool caps, 216sp"), nil)
end)

test("shop recognizes sale proceeds after either bargaining outcome", function()
  local p = Parser.new()
  check(p:feed(sale), "sell", "brass lantern", 1, 0)
  for _, start in ipairs({"After a successful bargaining session, ", "After an unsuccessful bargaining session, "}) do
    check(p:feed(start .. "the merchant hands you 3gp+5sp for the smith's carry-all."),
      "sell", "smith's carry-all", 3, 5)
  end
  eq(p:feed("That's too little for haggling to change the price, but the practice will do you good."), nil)
  check(p:feed("The merchant hands you 2sp for the silver pin."), "sell", "silver pin", 0, 2)
end)

test("shop leaves both amounts unknown when the confirmation omits the price", function()
  local p = Parser.new()
  check(p:feed("The merchant accepts your payment and hands you the linen sack."), "buy", "linen sack")
  check(p:feed("The merchant hands you some coins for the leather gloves."), "sell", "leather gloves")
  check(p:feed("The merchant accepts your 2gp+??sp and hands you the tin cup."), "buy", "tin cup")
  check(p:feed("The merchant hands you ?gp+5sp for the wool cap."), "sell", "wool cap")
  check(p:feed(renewed), "renew", "silver-mist")
  check(p:feed("The rune has been renewed as requested."), "renew")
end)

test("shop abandons an interrupted wrap and recognizes a fresh receipt", function()
  local p = Parser.new()
  eq(p:feed("The merchant accepts your 5sp and hands you the old"), nil)
  eq(p:feed("The merchant hands you 4sp for the amber"), nil)
  check(p:feed("beads."), "sell", "amber beads", 0, 4)
  eq(p:feed("The merchant accepts your"), nil)
  check(p:feed("0sp and hands you the cotton sash."), "buy", "cotton sash", 0, 0)
  eq(p:feed("The merchant accepts your 2sp and hands you the old"), nil)
  eq(p:feed("blue wool"), nil)
  eq(p:feed("boots."), nil)
  eq(p:feed("The merchant hands you 3gp for the copper"), nil)
  eq(p:feed("[Trade] ring."), nil)
  check(p:feed(purchase), "buy", "wool cap", 0, 9)
end)

test("shop reads explicit quantities without multiplying the confirmed payment", function()
  local p = Parser.new()
  check(p:feed("The merchant accepts your 12sp and hands you 4 rations."), "buy", "rations", 0, 12, 4)
  check(p:feed("The merchant hands you 1gp+2sp for the 5x copper tokens."), "sell", "copper tokens", 1, 2, 5)
  check(p:feed("The merchant accepts your 3sp and hands you the red apples (x3)."), "buy", "red apples", 0, 3, 3)
  check(p:feed("The merchant accepts your 6sp and hands you the box of 20 tacks."), "buy", "box of 20 tacks", 0, 6)
end)

test("shop handles ANSI, bell, spaces and a terminal line ending", function()
  local p = Parser.new()
  check(p:feed("\7  \27[32mThe merchant accepts your 2gp+3sp\27[0m and hands you the\tblue   hat. \r\n"),
    "buy", "blue hat", 2, 3)
  check(p:feed("\27[1;34m" .. sale .. "\27[0m"), "sell", "brass lantern", 1, 0)
end)

test("shop joins only a bounded wrapped purchase or sale", function()
  local p = Parser.new()
  eq(p:feed("The merchant accepts your 5sp and hands you the wide-brimmed"), nil)
  check(p:feed("  canvas hat."), "buy", "wide-brimmed canvas hat", 0, 5)
  eq(p:feed("After an unsuccessful bargaining session,"), nil)
  check(p:feed("the merchant hands you 7sp for the plain knife."), "sell", "plain knife", 0, 7)
  eq(p:feed("The merchant hands you 7sp for the long"), nil)
  check(p:feed("  iron key."), "sell", "long iron key", 0, 7)
  eq(p:feed("The merchant accepts your 3gp and hands you the"), nil)
  eq(p:feed(">look"), nil)
  eq(p:feed("canvas hat."), nil)
end)

test("shop combines the RuneMage payment and acknowledgment once per request", function()
  local p = Parser.new()
  for i=1,11 do
    eq(p:feed(paid .. "  " .. tail), nil)
    eq(p:feed(""), nil)
    check(p:feed(renewed), "renew", "silver-mist", 2, 7)
  end
  check(p:feed(renewed), "renew", "silver-mist")
end)

test("shop accepts a wrapped tube message and a separately wrapped rune name response", function()
  local p = Parser.new()
  eq(p:feed("The RuneMage accepts your 6sp and presses a glowing tube against"), nil)
  eq(p:feed("the rune.  " .. tail), nil)
  eq(p:feed("The blue wind rune has been"), nil)
  check(p:feed("renewed as requested."), "renew", "blue wind", 0, 6)
  eq(p:feed(paid), nil)
  eq(p:feed(tail), nil)
  eq(p:feed("   "), nil)
  check(p:feed(renewed), "renew", "silver-mist", 2, 7)
end)

test("shop never applies stale payment across replies, prompts or another parser", function()
  for _, interruption in ipairs({">shop renew next", ">", "You leave the shop.", "[Talk] A message", "unrelated"}) do
    local p = Parser.new()
    eq(p:feed(paid), nil)
    eq(p:feed(interruption), nil)
    check(p:feed(renewed), "renew", "silver-mist")
  end
  local p = Parser.new()
  eq(p:feed(paid), nil)
  check(Parser.new():feed(renewed), "renew", "silver-mist")
  eq(p:feed(""), nil)
  eq(p:feed(""), nil)
  check(p:feed(renewed), "renew", "silver-mist")
  eq(p:feed(paid), nil)
  check(p:feed(sale), "sell", "brass lantern", 1, 0)
  check(p:feed(renewed), "renew", "silver-mist")
  eq(p:feed(paid), nil)
  eq(p:feed(tail), nil)
  eq(p:feed(tail), nil)
  check(p:feed(renewed), "renew", "silver-mist")
  eq(p:feed(paid), nil)
  eq(p:feed("The silver-mist rune"), nil)
  check(p:feed("has been renewed as requested."), "renew", "silver-mist", 2, 7)
end)

test("shop reports explicit refusals without a payment or a made-up item", function()
  local p = Parser.new()
  for _,line in ipairs({
    "You don't have enough money to purchase it!",
    "We're not aware of any elemental rune by that name.",
    "We don't have any of those in stock right now.",
    "Sorry, not interested.  We don't buy that kind of thing used.",
    "You need to unready that item so I can look at it.",
    "That's not worth anything to me.  If you don't want it, perhaps you should give it away.",
  }) do
    eq(p:feed(paid), nil)
    check(p:feed(line), "refusal")
    check(p:feed(renewed), "renew", "silver-mist")
  end
end)

test("shop rejects price lists, change, merchant chatter, other services and quoted text", function()
  local p = Parser.new()
  for _,line in ipairs({
    "shop buy 3", ">shop sell dagger", ">shop renew mist", "1. Knife    2gp+3sp",
    "The merchant offers you 3sp for the book.", "The merchant hands back the 7 silver coins you left inside.",
    "The merchant won't take the 9 silver coins inside, and will hand them back to you.",
    "The merchant throws away the chipped cup.", "You sure you wish to sell the boots?",
    "Sorry, we don't sell things here.", "We don't sell items, but we do implant runes.",
    "The healer accepts your 20sp fee and shows you to the door...",
    "The RuneMage accepts your 20sp.", "You have 1gp+2sp left.", "You don't have that much gold!",
    "Someone says, '" .. purchase .. "'", "[Trade] " .. sale, "Receipt: " .. renewed,
    "The sign reads: You don't have enough money to purchase it!",
    "The merchant accepts your 5sp and hands you the coat. A second sentence.",
  }) do eq(p:feed(line), nil) end
end)

test("shop rejects damaged prices, invalid quantities, oversized and multiline input", function()
  local p = Parser.new()
  for _,value in ipairs({"-3sp","2.5gp","1gp+","3gp+5sp+1gp","3sp each","1000000000000sp","1gp+bad"}) do
    eq(p:feed("The merchant accepts your " .. value .. " and hands you the wool cap."), nil)
  end
  for _,name in ipairs({"0 nails","1000000 nails","<tag>","boots;quit","some\ntext","a\0b",string.rep("a",129)}) do
    eq(p:feed("The merchant hands you 2sp for the " .. name .. "."), nil)
  end
  eq(p:feed(nil), nil)
  eq(p:feed({}), nil)
  eq(p:feed(purchase .. "\n" .. sale), nil)
  eq(p:feed(string.rep(" ",513) .. purchase), nil)
  check(p:feed(purchase), "buy", "wool cap", 0, 9)
end)

test("an exact legacy queue notice only preserves a free named renewal",function()
  local free="The RuneMage waves away your coins (there is no charge today) and presses a glowing tube against the rune."
  local function replay(payment,ack,notice)
    local p=Parser.new()
    for _,line in ipairs({payment.." "..tail,"info runespell","",
      notice or "[DGHUD Quick Commands] shoprenewall stopped because you sent another command.","","info magic",""}) do
      eq(p:feed(line),nil)
    end
    return p:feed(ack)
  end
  check(replay(free,renewed),"renew","silver-mist",0,0)
  check(replay(paid,renewed),"renew","silver-mist")
  check(replay(free,"The rune has been renewed as requested."),"renew",nil)
  check(replay(free,renewed,">"),"renew","silver-mist")
end)
