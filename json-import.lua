-- Copyright (c) 2022-2026 Alexander Graf

Importer {
  version = 1.00,
  format = 'JSON',
  fileExtension = 'json',
  description = 'Import transactions from JSON file',
}

-- TODO: better display of error location 'while parsing key ...'

-- json parser
-- (inspired by https://gist.github.com/tylerneylon/59f4bcf316be525b30ab)
local parse_json

local function skip(str, pos, expected, is_required)
  -- skip whitespace
  pos = pos + #str:match('^[ \r\n\t]*', pos)
  -- get next character
  local next_char = str:sub(pos, pos)
  if next_char == '' then
    -- end of file?
    error { msg = 'unexpected eof', pos = pos }
  elseif expected == nil then
    -- only skip whitespace?
    return pos, next_char
  elseif next_char ~= expected then
    -- expected character?
    if is_required then
      error { msg = string.format('expected %q but found %q', expected, next_char), pos = pos }
    end
    -- not found
    return pos, false
  else
    -- found
    return pos + 1, true
  end
end

local function parse_object(str, pos)
  pos = pos + 1
  local object, has_comma = {}, true
  local key
  while true do
    key, pos = parse_json(str, pos, '}')
    if key == nil then
      return object, pos
    elseif not has_comma then
      error { msg = 'comma missing between object items', pos = pos }
    else
      pos = skip(str, pos, ':', true)
      object[key], pos = parse_json(str, pos)
      pos, has_comma = skip(str, pos, ',')
    end
  end
end

local function parse_array(str, pos)
  pos = pos + 1
  local array, has_comma = {}, true
  local item
  while true do
    item, pos = parse_json(str, pos, ']')
    if item == nil then
      return array, pos
    elseif not has_comma then
      error { msg = 'comma missing between array items', pos = pos }
    else
      array[#array + 1] = item
      pos, has_comma = skip(str, pos, ',')
    end
  end
end

local escapes = { ['"'] = '"', ['\\'] = '\\', ['/'] = '/', b = '\b', f = '\f', n = '\n', r = '\r', t = '\t' }
local function parse_string(str, pos, value)
  pos = pos + 1
  value = value or ''
  -- match valid 1-byte codepoints 0x20 - 0x7f excluding " and \
  local plain = str:match('^[] !#-\091\094-\127]+', pos)
  if plain ~= nil then
    value = value .. plain
    pos = pos + #plain
  end
  -- get next character
  local next_char = str:sub(pos, pos)
  if next_char == '' then
    -- end of file?
    error { msg = 'unexpected eof while parsing string', pos = pos }
  elseif next_char == '"' then
    -- end of string
    return value, pos + 1
  elseif next_char == '\\' then
    -- backslash escape
    next_char = str:sub(pos + 1, pos + 1)
    if next_char == '' then
      -- end of file?
      error { msg = 'unexpected eof while parsing backslash escape', pos = pos }
    elseif next_char == 'u' then
      -- handle escaped codepoint \uxxxx
      local hex = str:sub(pos + 2, pos + 5)
      local high, low = tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16)
      if high == nil or low == nil then
        error { msg = 'invalid hex escape code in string', token = hex, pos = pos }
      else
        local glyph = MM.fromEncoding('UTF-32BE', '\0\0' .. string.char(high) .. string.char(low))
        return parse_string(str, pos + 5, value .. glyph)
      end
    else
      -- handle mapped escapes
      local mapped = escapes[next_char]
      if mapped == nil then
        -- invalid escape code
        error { msg = 'invalid escape code in string', token = next_char, pos = pos }
      else
        return parse_string(str, pos + 1, value .. mapped)
      end
    end
  else
    -- unicode glyph or invalid codepoint
    local byte, continuation_count = next_char:byte(), 3
    if byte < 0x20 or byte > 0xf7 then
      error { msg = 'invalid codepoint in string', token = string.format('0x%02x', byte), pos = pos }
    elseif byte <= 0xdf then -- 0b110xxxxx: 2-byte glyph
      continuation_count = 1
    elseif byte <= 0xef then -- 0b1110xxxx: 3-byte glyph
      continuation_count = 2
    end -- 0b11110xxx: 4-byte glyph
    -- check continuation bytes
    for i = 1, continuation_count do
      byte = str:sub(pos + i, pos + i):byte()
      if byte == nil or byte < 128 or byte > 191 then -- 0b10xxxxxx
        error {
          msg = 'invalid utf-8 codepoint in string',
          token = str:sub(pos, pos + continuation_count):gsub('.', function(char)
            return string.format('%02x', char:byte())
          end),
          pos = pos,
        }
      end
    end
    return parse_string(str, pos + continuation_count, value .. str:sub(pos, pos + continuation_count))
  end
end

local function parse_number(str, pos)
  local token = str:match('^-?%d+%.?%d*[eE]?[+-]?%d*', pos)
  local number = tonumber(token)
  if number ~= nil then
    return number, pos + #token
  end
  error { msg = 'invalid number', token = token, pos = pos }
end

local literals = { ['true'] = true, ['false'] = false, ['null'] = { nil } }
local function parse_literal(str, pos)
  for literal, value in pairs(literals) do
    if str:sub(pos, pos + #literal - 1) == literal then
      return value, pos + #literal
    end
  end
  error { msg = 'invalid literal', token = str:match('^%S+', pos), pos = pos }
end

-- parser lookup table
local parsers = {
  ['{'] = parse_object,
  ['['] = parse_array,
  ['"'] = parse_string,
  ['-'] = parse_number,
}
for digit = 0, 9 do
  parsers[tostring(digit)] = parse_number
end
for literal, _ in pairs(literals) do
  parsers[literal:sub(1, 1)] = parse_literal
end

-- json parser
function parse_json(str, pos, stop)
  -- skip whitespace and get next character
  local next_char
  pos, next_char = skip(str, pos)
  -- end of an object or array?
  if next_char == stop then
    return nil, pos + 1
  end
  -- call parser
  local parser = parsers[next_char]
  if parser == nil then
    error { msg = 'syntax error', pos = pos }
  end
  return parser(str, pos)
end

-- validation
local function invalid_value(index, key, value)
  local shown = type(value) == 'string' and string.format('%q', value) or tostring(value)
  -- level 0: no "file:line:" prefix in the message shown to the user
  error(string.format('invalid value %s for key %q in transaction #%d', shown, key, index), 0)
end

local function validate_string(index, key, value)
  if type(value) == 'string' then
    return value
  end
  invalid_value(index, key, value)
end

local function validate_date(index, key, value)
  if type(value) == 'string' then
    local year, month, day, hour, minute, second = value:match('^(%d+)%-(%d+)%-(%d+)T(%d+):(%d+):(%d+)$')
    if year then
      -- no isdst: os.time then determines DST itself (isdst = false shifts summer dates by 1h)
      return os.time {
        year = tonumber(year),
        month = tonumber(month),
        day = tonumber(day),
        hour = tonumber(hour),
        min = tonumber(minute),
        sec = tonumber(second),
      }
    end
  end
  invalid_value(index, key, value)
end

local function validate_int(index, key, value)
  if type(value) == 'number' and value == math.floor(value) then
    return value
  end
  invalid_value(index, key, value)
end

local function validate_float(index, key, value)
  if type(value) == 'number' then
    return value
  end
  invalid_value(index, key, value)
end

local function validate_bool(index, key, value)
  if value == true or value == false then
    return value
  end
  invalid_value(index, key, value)
end

local function validate_ignore(_index, _key, _value)
  return nil
end

local validators = {
  ['name'] = validate_string,
  ['accountNumber'] = validate_string,
  ['bankCode'] = validate_string,
  ['amount'] = validate_float,
  ['currency'] = validate_string,
  ['bookingDate'] = validate_date,
  ['valueDate'] = validate_date,
  ['purpose'] = validate_string,
  ['transactionCode'] = validate_int,
  ['textKeyExtension'] = validate_int,
  ['purposeCode'] = validate_string,
  ['bookingKey'] = validate_string,
  ['bookingText'] = validate_string,
  ['primanotaNumber'] = validate_string,
  ['batchReference'] = validate_string,
  ['endToEndReference'] = validate_string,
  ['mandateReference'] = validate_string,
  ['creditorId'] = validate_string,
  ['returnReason'] = validate_string,
  ['booked'] = validate_bool,
  ['category'] = validate_string,
  ['comment'] = validate_string,
  ['type'] = validate_ignore,
  ['checkmark'] = validate_ignore,
}

-- import
function ReadTransactions(_account)
  -- read file
  local data = assert(io.read('*all'))

  -- parse json
  local ok, result = pcall(parse_json, data, 1)
  if not ok then
    if type(result) ~= 'table' then
      return 'Invalid JSON: ' .. tostring(result)
    end
    local message = 'Invalid JSON: ' .. tostring(result.msg)
    if result.token then
      message = message .. string.format(' %q', result.token)
    end
    if result.pos then
      local line = select(2, string.gsub(data:sub(1, result.pos), '\n', '')) + 1
      message = message .. string.format(' at position #%d (line %d)', result.pos, line)
    end
    return message
  elseif type(result) ~= 'table' then
    return 'JSON does not contain the key "transactions"'
  end

  -- validate transactions
  local transactions = result['transactions']
  if transactions == nil then
    return 'JSON does not contain the key "transactions"'
  elseif type(transactions) ~= 'table' or (next(transactions) ~= nil and transactions[1] == nil) then
    -- an empty array is valid (export of zero transactions)
    return 'The key "transactions" is not an array'
  end
  for index, transaction in ipairs(transactions) do
    if type(transaction) ~= 'table' then
      return string.format('transaction #%d is not an object', index)
    end
    for key, value in pairs(transaction) do
      if validators[key] == nil then
        return string.format('invalid key %q in transaction #%d', key, index)
      end
      local is_valid, validated = pcall(validators[key], index, key, value)
      if not is_valid then
        return validated
      end
      -- nil deletes the key (clearing existing fields during pairs() is allowed)
      transaction[key] = validated
    end
  end
  return transactions
end
