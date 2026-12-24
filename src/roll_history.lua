-- One profile-wide TSV. A newline commits a row, so an interrupted append
-- cannot turn a partially written list of primes into a different valid roll.
local History = {}
local LIMIT, TRIM = 10000, 500
local MIN_ROW = 1 + 1 + 4 + 11 + 5
local MAX_ROW = 144 -- retain the original byte budget, including optional fields

-- Use the HUD's known labels, including the creator's joined class spellings.
-- A character whitelist alone would also accept player names and chat.
local races, classes = {}, {assassin=true} -- Assassin is absent from the color palette.
for _,entry in ipairs(require("color_styles").entries()) do
  if entry.kind == "races" then races[entry.name] = true end
  if entry.kind == "classes" then
    classes[entry.name] = true
    classes[entry.name:gsub(" ", "")] = true
  end
end
local stats = {STR=true, INT=true, WIS=true, DEX=true, AGI=true, CON=true,
  CHA=true, WIL=true, PRE=true, PER=true, LUK=true}

local function known(value, labels)
  return type(value) == "string" and #value <= 40 and value:match("^[A-Za-z '%-]+$")
    and labels[value:lower()]
end

local function validPrimes(value)
  if value == "" then return true end
  if type(value) ~= "string" or #value > 43 or #value % 4 ~= 3 then return false end
  local seen = {}
  for i=1,#value,4 do
    local name = value:sub(i,i+2)
    if not stats[name] or seen[name] or (i > 1 and value:sub(i-1,i-1) ~= " ") then return false end
    seen[name] = true
  end
  return true
end

local function valid(r)
  return type(r) == "table" and getmetatable(r) == nil
    and known(r.race, races) and known(r.class, classes)
    and (r.kind == "stats" or r.kind == "pool")
    and type(r.values) == "string" and #r.values == 11 and r.values:match("^[1-9]+$")
    and validPrimes(r.primes)
    and (r.fit == nil or (r.kind == "stats" and type(r.fit) == "number"
      and r.fit >= 1 and r.fit <= 9 and r.fit == math.floor(r.fit)))
    and (r.session == nil or (type(r.session) == "string" and #r.session <= 16
      and r.session:match("^%d+$")))
end

local function encode(r)
  local fields = {r.race, r.class, r.kind, r.values, r.primes}
  if r.fit or r.session then fields[6] = r.fit or "" end
  if r.session then fields[7] = r.session end
  return table.concat(fields, "\t").."\n"
end

local function decode(line)
  local race, class, kind, values, primes, extra = line:match("^([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]*)(.*)$")
  if not race then return end
  -- Original five-column rows remain valid. Unknown Fit is never scored as Awful.
  local fit, session
  if extra ~= "" then
    fit, session = extra:match("^\t([1-9]?)\t(%d+)$")
    fit = fit or extra:match("^\t([1-9])$")
    if not fit then return end
  end
  local r = {race=race, class=class, kind=kind, values=values, primes=primes,
    fit=tonumber(fit), session=session}
  if valid(r) then return r end
end

-- Some Mudlet filesystem bindings throw. Never include a profile path or
-- untrusted file contents in an error returned to the caller.
local function call(fn, ...)
  local ok, result, err, code = pcall(fn, ...)
  if ok then return result, err, code end
  return nil, "filesystem error"
end

local function directory(base)
  if type(base) ~= "string" or #base > 4096 or base:find("[%z\1-\31\127]") then return end
  -- Some embedded Lua 5.1 hosts omit package.config. In that case accept a
  -- drive path only when it can be checked against Mudlet's profile home.
  local separator = (package and package.config or ""):sub(1,1)
  local drive = base:match("^[A-Za-z]:[/\\]")
  if drive then
    if separator == "/" or (separator == "" and type(getMudletHomeDir) ~= "function") then return end
    base = base:gsub("\\", "/")
  elseif separator == "\\" or base:sub(1,1) ~= "/" then return end
  local root = drive and 4 or 2
  if not base:sub(root):match("^.+/DGHUDData$") or base:find("//",1,true)
    or base:sub(root):find("[:\\]") then return end
  local parents = {}
  for part, pos in base:gmatch("([^/]+)/()") do
    if part == "." or part == ".." or (drive and part:find("[. ]$")) then return end
    if pos > root then parents[#parents+1] = base:sub(1,pos-2) end
  end
  return base, parents
end

local function mode(fs, path)
  local kind, err, code = call(fs.symlinkattributes, path, "mode")
  if kind then return kind end
  if tonumber(code) == 2 or code == "ENOENT" then return "missing" end
  if code == nil and type(err) == "string" then
    local message = err:lower()
    if message:match("no such file or directory%.?$") or message:match("cannot find the file specified%.?$") then
      return "missing"
    end
  end
end

local function prepare(fs, base, parents, create)
  if not base then return nil, "Invalid roll history directory." end
  if getMudletHomeDir then
    local home = call(getMudletHomeDir)
    if type(home) ~= "string" then return nil, "Profile home unavailable." end
    if base:sub(2,2) == ":" then home = home:gsub("\\", "/") end
    if base ~= home:gsub("/+$", "").."/DGHUDData" then return nil, "Wrong roll history profile." end
  end
  if type(fs) ~= "table" or type(fs.symlinkattributes) ~= "function" then
    return nil, "Safe filesystem inspection unavailable."
  end
  for _,parent in ipairs(parents) do
    if mode(fs, parent) ~= "directory" then return nil, "Unsafe roll history parent." end
  end
  local kind = mode(fs, base)
  if kind == "missing" then
    if not create then return false end
    if not call(fs.mkdir, base) then return nil, "Cannot create roll history directory." end
    kind = mode(fs, base)
  end
  if kind ~= "directory" then return nil, "Unsafe roll history directory." end
  return true
end

local function fileSize(fs, path)
  local kind = mode(fs, path)
  if kind == "missing" then return 0 end
  if kind ~= "file" or call(fs.symlinkattributes, path, "nlink") ~= 1 then
    return nil, "Unsafe roll history file."
  end
  local size = call(fs.symlinkattributes, path, "size")
  if type(size) ~= "number" or size < 0 or size > LIMIT * MAX_ROW then
    return nil, "Invalid or oversized roll history."
  end
  return size
end

local function readRows(path, size)
  if size == 0 then return {}, false end
  local file = call(io and io.open, path, "rb")
  if not file then return nil, "Cannot open roll history." end
  local bytes, err = call(file.read, file, size+1)
  local closed = call(file.close, file)
  if not closed or err or type(bytes) ~= "string" or #bytes ~= size then
    return nil, "Cannot read complete roll history."
  end
  local rows, start, dirty, count = {}, 1, false, 0
  while start <= size do
    local stop = bytes:find("\n", start, true)
    if not stop then dirty = true; break end
    local length = stop-start+1
    local row = length >= MIN_ROW and length <= MAX_ROW and decode(bytes:sub(start,stop-1))
    if row then
      rows[count % LIMIT + 1] = row
      count = count+1
    else
      dirty = true
    end
    start = stop+1
  end
  -- A file from outside this store may exceed the row limit but still fit
  -- the byte budget. Keep only its newest valid rows, in chronological order.
  if count > LIMIT then
    local newest = {}
    for i=count-LIMIT,count-1 do newest[#newest+1] = rows[i % LIMIT + 1] end
    return newest, true
  end
  return rows, dirty
end

local function write(path, how, bytes)
  local file = call(io and io.open, path, how)
  if not file then return nil, "Cannot open roll history for writing.", false end
  local written = call(file.write, file, bytes) and call(file.flush, file)
  local closed = call(file.close, file)
  if written and closed then return true end
  return nil, "Cannot finish writing roll history.", true
end

function History.new(base)
  local dir, parents = directory(base)
  local fs = rawget(_G, "lfs") or call(require, "lfs")
  local path = dir and dir.."/roll-history.tsv"
  local store, lastSize, count = {}

  function store:load()
    lastSize = nil
    local ready, err = prepare(fs, dir, parents, false)
    if ready == false then return {} end
    if not ready then return nil, err end
    local size, sizeErr = fileSize(fs, path)
    if not size then return nil, sizeErr end
    local rows, dirty = readRows(path, size)
    if not rows then return nil, dirty end
    if not dirty then lastSize, count = size, #rows end
    return rows
  end

  local function compact(rows, line, size)
    local lines = {}
    for i=(#rows == LIMIT and TRIM+1 or 1),#rows do lines[#lines+1] = encode(rows[i]) end
    lines[#lines+1] = line
    local bytes = table.concat(lines)
    -- Recheck after parsing and encoding, before opening anything for write.
    if not prepare(fs, dir, parents, false) or fileSize(fs, path) ~= size then
      return nil, "Roll history changed during compaction."
    end
    local temp = path..".tmp"
    -- An interrupted replacement may have left a regular staging file.
    -- Leave it alone and use the other reserved slot. Never follow links.
    local kind = mode(fs, temp)
    if kind == "file" then temp = temp..".2"; kind = mode(fs, temp) end
    if kind ~= "missing" then return nil, "Roll history staging path unavailable." end
    local ok, err, opened = write(temp, "wb", bytes)
    if opened == false then return nil, err end
    -- Never unlink the committed file, even if replacement is unsupported.
    if prepare(fs, dir, parents, false) and mode(fs, temp) == "file" then
      if ok and fileSize(fs, temp) == #bytes and fileSize(fs, path) == size and call(os and os.rename, temp, path) then
        lastSize, count = #bytes, #lines
        return true
      end
      call(os and os.remove, temp)
    end
    return nil, err or "Cannot replace roll history."
  end

  function store:append(record)
    if not valid(record) then return nil, "Invalid roll history record." end
    local line = encode(record)
    if #line > MAX_ROW then return nil, "Invalid roll history record." end
    local ready, err = prepare(fs, dir, parents, true)
    if not ready then return nil, err end
    local size, sizeErr = fileSize(fs, path)
    if not size then return nil, sizeErr end
    -- Cache only two numbers. Recount after a restart, external size change
    -- or failed write, and rewrite only for repairs or a batch eviction.
    if size ~= lastSize or count == LIMIT then
      local rows, dirty = readRows(path, size)
      if not rows then return nil, dirty end
      if dirty or #rows == LIMIT then return compact(rows, line, size) end
      if size > 0 and (not prepare(fs, dir, parents, false) or fileSize(fs, path) ~= size) then
        return nil, "Roll history changed while reading."
      end
      count = #rows
    end
    lastSize = nil
    local ok, writeErr = write(path, "ab", line)
    if not ok then return nil, writeErr end
    lastSize, count = size+#line, count+1
    return true
  end
  return store
end

return History
