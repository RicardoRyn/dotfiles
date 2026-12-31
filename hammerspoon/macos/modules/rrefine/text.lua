-- Locate model suggestions inside the original selection, in document order,
-- rejecting no-ops and overlapping ranges.
local M = {}

function M.locate(suggestions, text)
  local found = {}
  local used = {}
  local cursor = 1

  local function overlaps(s, e)
    for _, r in ipairs(used) do
      if s < r[2] and e > r[1] then
        return true
      end
    end
    return false
  end

  for _, s in ipairs(suggestions) do
    if type(s.original) == "string" and s.original ~= "" and s.original ~= s.replacement then
      local at = text:find(s.original, cursor, true)
      if not at then
        at = text:find(s.original, 1, true)
      end
      if at then
        local bs = at - 1 -- 0-based byte offset
        local be = bs + #s.original
        if not overlaps(bs, be) then
          found[#found + 1] = {
            original = s.original,
            replacement = s.replacement,
            message = s.message or "",
            kind = s.kind == "fluency" and "fluency" or "grammar",
            start = at, -- 1-based inclusive byte offset in the original text
            stop = at + #s.original - 1,
          }
          used[#used + 1] = { bs, be }
          if at >= cursor then
            cursor = at + #s.original
          end
        end
      end
    end
  end

  return found
end

return M
