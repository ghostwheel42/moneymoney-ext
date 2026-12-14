-- Round-trip test: export transactions with json-export.lua, import them with
-- json-import.lua and compare. Run from the repo root: lua tests/roundtrip.lua
-- MoneyMoney's API is stubbed; set TZ to check daylight saving time handling.

-- the test plays the MoneyMoney host: it defines and calls the API globals
--# selene: allow(incorrect_standard_library_use)

-- MoneyMoney API stubs
Exporter = function(_) end
Importer = function(_) end
MM = {
  localizeDate = function(t)
    return os.date('%d.%m.%Y', t)
  end,
  -- UTF-32BE to UTF-8 for the importer's \uXXXX escapes (BMP only, like the importer)
  fromEncoding = function(_, s)
    local a, b, c, d = s:byte(1, 4)
    local cp = ((a * 256 + b) * 256 + c) * 256 + d
    if cp < 0x80 then
      return string.char(cp)
    elseif cp < 0x800 then
      return string.char(0xC0 + math.floor(cp / 0x40), 0x80 + cp % 0x40)
    end
    return string.char(0xE0 + math.floor(cp / 0x1000), 0x80 + math.floor(cp / 0x40) % 0x40, 0x80 + cp % 0x40)
  end,
}

dofile('json-export.lua')
dofile('json-import.lua')

local checks, failures = 0, 0
local function check(name, ok, detail)
  checks = checks + 1
  if not ok then
    failures = failures + 1
    print('FAIL  ' .. name .. (detail and (': ' .. tostring(detail)) or ''))
  end
end

local function export(account, transactions)
  local file = os.tmpname()
  io.output(file)
  WriteHeader(account, 0, 86400, #transactions)
  WriteTransactions(account, transactions)
  WriteTail(account)
  io.output():close()
  io.output(io.stdout)
  local h = assert(io.open(file))
  local data = h:read('a')
  h:close()
  os.remove(file)
  return data
end

local function import(data)
  local file = os.tmpname()
  local h = assert(io.open(file, 'w'))
  h:write(data)
  h:close()
  io.input(file)
  local result = ReadTransactions {}
  io.input():close()
  io.input(io.stdin)
  os.remove(file)
  return result
end

-- one transaction per month at local midnight, so both DST periods are covered
local transactions = {}
for month = 1, 12 do
  local date = os.time { year = 2026, month = month, day = 15, hour = 0 }
  transactions[#transactions + 1] = {
    name = 'Bäcker "Süß"',
    purpose = 'line 1\nline 2\ttab \\ backslash \1 control',
    amount = -12.5,
    currency = 'EUR',
    bookingDate = date,
    valueDate = date,
    transactionCode = 805,
    booked = month % 2 == 0,
    checkmark = true,
    id = month,
  }
end
local account = { name = 'Konto "X"', attributes = {}, list = { 'a', 'b' } }

local data = export(account, transactions)
local imported = import(data)
check('export is importable', type(imported) == 'table', imported)
if type(imported) == 'table' then
  check('transaction count', #imported == #transactions, #imported)
  for i, want in ipairs(transactions) do
    local got = imported[i] or {}
    for _, key in ipairs {
      'name',
      'purpose',
      'amount',
      'currency',
      'bookingDate',
      'valueDate',
      'transactionCode',
      'booked',
    } do
      check(string.format('transaction %d %s', i, key), got[key] == want[key], got[key])
    end
    check(string.format('transaction %d drops checkmark and id', i), got.checkmark == nil and got.id == nil)
  end
end
check('array values keep their entries', data:find('"1": "a"', 1, true) ~= nil)

local empty = import(export(account, {}))
check('empty export imports', type(empty) == 'table' and #empty == 0, empty)

-- import errors are returned as messages, never raised
local errors = {
  ['transactionCode 805.0 accepted'] = { '{"transactions":[{"transactionCode":805.0}]}', 'table' },
  ['non-integer transactionCode'] = { '{"transactions":[{"transactionCode":"x"}]}', 'invalid value "x"' },
  ['wrong type'] = { '{"transactions":[{"name":5}]}', 'invalid value 5 for key "name"' },
  ['transaction not an object'] = { '{"transactions":[5]}', 'transaction #1 is not an object' },
  ['top level not an object'] = { '5', 'does not contain the key' },
  ['transactions not an array'] = { '{"transactions":{"a":1}}', 'is not an array' },
  ['unknown key'] = { '{"transactions":[{"foo":1}]}', 'invalid key "foo"' },
  ['eof in string'] = { '{"transactions":[{"name":"abc', 'unexpected eof while parsing string' },
  ['truncated utf-8'] = { '{"transactions":[{"name":"\195', 'invalid utf-8 codepoint' },
  ['invalid escape'] = { '{"transactions":[{"name":"\\x"}]}', 'invalid escape code' },
  ['empty file'] = { '', 'unexpected eof' },
}
for name, case in pairs(errors) do
  local ok, result = pcall(import, case[1])
  if case[2] == 'table' then
    check(name, ok and type(result) == 'table', result)
  else
    check(name, ok and type(result) == 'string' and result:find(case[2], 1, true) ~= nil, result)
  end
end

if failures > 0 then
  print(failures .. ' check(s) failed')
  os.exit(1)
end
print(string.format('%d checks passed (TZ=%s)', checks, os.getenv('TZ') or 'system'))
