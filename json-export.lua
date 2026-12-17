-- Copyright (c) 2022-2026 Alexander Graf

Exporter {
  version = 1.00,
  format = 'JSON',
  fileExtension = 'json',
  description = 'Export transactions as JSON file',
}

-- quote a string as JSON (Lua's %q escapes are not valid JSON)
local escapes =
  { ['"'] = '\\"', ['\\'] = '\\\\', ['\b'] = '\\b', ['\f'] = '\\f', ['\n'] = '\\n', ['\r'] = '\\r', ['\t'] = '\\t' }
local function json_quote(text)
  return '"'
    .. text:gsub('[%c"\\]', function(char)
      return escapes[char] or string.format('\\u%04x', char:byte())
    end)
    .. '"'
end

-- dump lua table
local formatters
local function dump_table(fields, indent)
  local lines = {}
  local keys = {}
  local entries = {}
  for field, value in pairs(fields) do
    local formatter = formatters[field]
    if type(formatter) ~= 'function' then
      formatter = formatters[type(value)]
    end
    if type(formatter) == 'function' then
      local formatted = formatter(value, indent)
      if formatted ~= nil then
        local key = tostring(field)
        keys[#keys + 1] = key
        entries[key] = string.format('%s%s: %s', indent, json_quote(key), formatted)
      end
    end
  end
  table.sort(keys)
  for _, key in ipairs(keys) do
    lines[#lines + 1] = entries[key]
  end
  return table.concat(lines, ',\n')
end

-- format functions
local function format_string(value, _indent)
  if value == '' then
    return nil
  else
    return json_quote(value)
  end
end

local function format_literal(value, _indent)
  return string.format('%s', value)
end

local function format_date(value, _indent)
  -- local time, as MoneyMoney and json-import.lua (os.time) treat timestamps
  return json_quote(os.date('%Y-%m-%dT%T', value))
end

local function format_skip(_value, _indent)
  return nil
end

local function format_table(value, indent)
  if next(value) ~= nil then
    return string.format('{\n%s\n%s}', dump_table(value, indent .. '  '), indent)
  else
    return nil
  end
end

-- formatters by key, then by type
formatters = {
  -- by type
  ['boolean'] = format_literal,
  ['number'] = format_literal,
  ['string'] = format_string,
  ['table'] = format_table,
  -- by key
  ['balanceDate'] = format_date,
  ['bookingDate'] = format_date,
  ['valueDate'] = format_date,
  ['id'] = format_skip,
}

-- export
local is_first
function WriteHeader(account, start_date, end_date, transaction_count)
  local comment = string.format(
    '%s: %s - %s (%d transactions)',
    tostring(account.name),
    MM.localizeDate(start_date),
    MM.localizeDate(end_date),
    transaction_count
  )
  assert(io.write(string.format(
    [[{
  "comment": %s,
  "account": %s,
  "transactions": [
]],
    json_quote(comment),
    format_table(account, '  ') or '{}'
  )))
  is_first = true
end

function WriteTransactions(_account, transactions)
  for _, transaction in ipairs(transactions) do
    if is_first then
      is_first = false
    else
      assert(io.write(',\n'))
    end
    assert(io.write('    ', format_table(transaction, '    ') or '{}'))
  end
end

function WriteTail(_account)
  assert(io.write('\n  ]\n}\n'))
end
