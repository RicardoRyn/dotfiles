-- Suggestion state machine and pending text computation.
local diff = require("modules.rrefine.diff")
local textmod = require("modules.rrefine.text")

local M = {}

function M.new(originalText, rawSuggestions)
  local located = textmod.locate(rawSuggestions or {}, originalText)
  local st = {
    originalText = originalText,
    suggestions = {},
    history = {},
    explanations = {},
    explainErrors = {},
    explainingId = nil,
    currentId = nil,
  }
  for i, s in ipairs(located) do
    s.id = i
    s.status = "pending"
    s.diff = diff.runs(s.original, s.replacement)
    st.suggestions[i] = s
  end
  if #st.suggestions > 0 then
    st.currentId = 1
  end
  return st
end

function M.byId(st, id)
  for _, s in ipairs(st.suggestions) do
    if s.id == id then
      return s
    end
  end
  return nil
end

function M.current(st)
  if not st or not st.currentId then
    return nil
  end
  local s = M.byId(st, st.currentId)
  if s and s.status == "pending" then
    return s
  end
  return nil
end

function M.pending(st)
  local list = {}
  for _, s in ipairs(st.suggestions) do
    if s.status == "pending" then
      list[#list + 1] = s
    end
  end
  return list
end

function M.acceptedCount(st)
  local count = 0
  for _, s in ipairs(st.suggestions) do
    if s.status == "accepted" then
      count = count + 1
    end
  end
  return count
end

local function indexInPending(st, id)
  local list = M.pending(st)
  for i, s in ipairs(list) do
    if s.id == id then
      return i, list
    end
  end
  return nil, list
end

local function chooseNextPending(st, fromId)
  local fromIndex
  for i, s in ipairs(st.suggestions) do
    if s.id == fromId then
      fromIndex = i
      break
    end
  end
  if not fromIndex then
    local list = M.pending(st)
    return list[1] and list[1].id or nil
  end
  local total = #st.suggestions
  for step = 1, total do
    local idx = ((fromIndex - 1 + step) % total) + 1
    local s = st.suggestions[idx]
    if s.status == "pending" then
      return s.id
    end
  end
  return nil
end

function M.accept(st, id)
  local s = M.byId(st, id)
  if not s or s.status ~= "pending" then
    return false
  end
  s.status = "accepted"
  st.history[#st.history + 1] = { id = id, action = "accept" }
  st.currentId = chooseNextPending(st, id)
  return true
end

function M.dismiss(st, id)
  local s = M.byId(st, id)
  if not s or s.status ~= "pending" then
    return false
  end
  s.status = "dismissed"
  st.history[#st.history + 1] = { id = id, action = "dismiss" }
  st.currentId = chooseNextPending(st, id)
  return true
end

function M.undo(st)
  local entry = table.remove(st.history)
  if not entry then
    return nil
  end
  local s = M.byId(st, entry.id)
  if s then
    s.status = "pending"
    st.currentId = entry.id
  end
  return entry.id, entry.action
end

function M.prev(st)
  local list = M.pending(st)
  if #list == 0 then
    st.currentId = nil
    return nil
  end
  local idx = indexInPending(st, st.currentId)
  if not idx or idx <= 1 then
    st.currentId = list[#list].id
  else
    st.currentId = list[idx - 1].id
  end
  return st.currentId
end

function M.next(st)
  local list = M.pending(st)
  if #list == 0 then
    st.currentId = nil
    return nil
  end
  local idx = indexInPending(st, st.currentId)
  if not idx or idx >= #list then
    st.currentId = list[1].id
  else
    st.currentId = list[idx + 1].id
  end
  return st.currentId
end

function M.stagedText(st)
  local accepted = {}
  for _, s in ipairs(st.suggestions) do
    if s.status == "accepted" then
      accepted[#accepted + 1] = s
    end
  end
  table.sort(accepted, function(a, b)
    return a.start > b.start
  end)
  local out = st.originalText
  for _, s in ipairs(accepted) do
    out = out:sub(1, s.start - 1) .. s.replacement .. out:sub(s.stop + 1)
  end
  return out
end

function M.view(st)
  local pending = M.pending(st)
  local cur = M.current(st)
  local acceptedCount = M.acceptedCount(st)
  local working = M.stagedText(st)
  local view = {
    view = cur and "suggestions" or "done",
    acceptedCount = acceptedCount,
    pendingCount = #pending,
    totalCount = #st.suggestions,
    canUndo = #st.history > 0,
    canWrite = acceptedCount > 0,
    canCopy = acceptedCount > 0,
  }
  if cur then
    local idx = indexInPending(st, cur.id) or 1
    local shift = 0
    for _, s in ipairs(st.suggestions) do
      if s.status == "accepted" and s.start < cur.start then
        shift = shift + #s.replacement - #s.original
      end
    end
    local startInWorking = cur.start + shift
    local stopInWorking = startInWorking + #cur.original - 1
    view.suggestion = {
      id = cur.id,
      index = idx,
      pendingCount = #pending,
      kind = cur.kind,
      message = cur.message,
      context = {
        before = working:sub(1, startInWorking - 1),
        diff = cur.diff,
        after = working:sub(stopInWorking + 1),
      },
      explanation = st.explanations[cur.id] or "",
      explainError = st.explainErrors[cur.id] or nil,
      explaining = st.explainingId == cur.id,
    }
  elseif acceptedCount > 0 then
    view.finalText = working
  end
  return view
end

return M
