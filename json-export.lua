-- Copyright (c) 2022-2026 Alexander Graf

Exporter {
  version       = 1.00,
  format        = 'JSON',
  fileExtension = 'json',
  description   = 'Export transactions as JSON file'
}

-- quote a string as JSON (Lua's %q escapes are not valid JSON)
local escapes = { ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }
local function json_quote(s)
  return '"' .. s:gsub('[%c"\\]', function(c)
    return escapes[c] or string.format('\\u%04x', c:byte())
  end) .. '"'
end

-- dump lua table
local format
local function dumpTable(arg)
  local res   = {}
  local keys  = {}
  local write = {}
  local fn, fm
  for k, v in pairs(arg.table) do
    fn = format[k]
    if type(fn) ~= 'function' then
      fn = format[type(v)]
    end
    if type(fn) == 'function' then
      fm = fn(v, arg.indent)
      if fm ~= nil then
        local key = tostring(k)
        keys[#keys + 1] = key
        write[key] = string.format('%s%s: %s', arg.indent, json_quote(key), fm)
      end
    end
  end
  table.sort(keys)
  for _, k in ipairs(keys) do
    res[#res + 1] = write[k]
  end
  return table.concat(res, ',\n')
end

-- format functions
local function format_quote(v, _i)
  if v == '' then
    return nil
  else
    return json_quote(v)
  end
end

local function format_string(v, _i)
  return string.format('%s', v)
end

local function format_date(v, _i)
  -- local time, as MoneyMoney and json-import.lua (os.time) treat timestamps
  return json_quote(os.date('%Y-%m-%dT%T', v))
end

local function format_skip(_v, _i)
  return nil
end

local function format_table(v, i)
  if next(v) ~= nil then
    return string.format('{\n%s\n%s}', dumpTable { table = v, indent = i .. '  ' }, i)
  else
    return nil
  end
end

-- format specs
format = {
  -- fmt by type
  ['boolean']     = format_string,
  ['number']      = format_string,
  ['string']      = format_quote,
  ['table']       = format_table,
  -- fmt by key
  ['balanceDate'] = format_date,
  ['bookingDate'] = format_date,
  ['valueDate']   = format_date,
  ['id']          = format_skip,
}

-- export
local first
function WriteHeader(account, startDate, endDate, transactionCount)
  local comment = string.format('%s: %s - %s (%d transactions)',
    tostring(account.name),
    MM.localizeDate(startDate), MM.localizeDate(endDate),
    transactionCount)
  assert(io.write(string.format([[{
  "comment": %s,
  "account": %s,
  "transactions": [
]],
    json_quote(comment), format_table(account, '  ') or '{}'
  )))
  first = true
end

function WriteTransactions(_account, transactions)
  for _, transaction in ipairs(transactions) do
    if first then
      first = false
    else
      assert(io.write(',\n'))
    end
    assert(io.write('    ', format_table(transaction, '    ') or '{}'))
  end
end

function WriteTail(_account)
  assert(io.write('\n  ]\n}\n'))
end
