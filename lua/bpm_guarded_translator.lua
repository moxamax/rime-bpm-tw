-- 透明包裝主 ScriptTranslator；候選原樣轉交，只在 memorize seam 阻止
-- 含注音預覽的 CommitEntry 寫入 userdb。

local M = {}

local bopomofo_tones = {
  [0x02C7] = true, -- ˇ
  [0x02C9] = true, -- ˉ
  [0x02CA] = true, -- ˊ
  [0x02CB] = true, -- ˋ
  [0x02D9] = true, -- ˙
}

local function contains_bopomofo(text)
  if type(text) ~= "string" then
    return false
  end
  for _, codepoint in utf8.codes(text) do
    if (codepoint >= 0x3105 and codepoint <= 0x3129)
        or bopomofo_tones[codepoint] then
      return true
    end
  end
  return false
end

local function commit_entry_contains_bopomofo(commit_entry)
  -- CommitEntry 在 C++ 繼承 DictEntry.text；目前安裝版 librime-lua 尚未公開
  -- 這個 getter。保留安全檢查以支援有公開該欄位的版本。
  local has_text, text = pcall(function()
    return commit_entry.text
  end)
  if has_text and contains_bopomofo(text) then
    return true
  end

  -- 目前 binding 公開所有 elements；正常 AppendPhrase 路徑的整體 text
  -- 正是這些 element.text 依序串接，因此逐一檢查可完整涵蓋提交內容。
  for _, element in ipairs(commit_entry:get()) do
    if contains_bopomofo(element.text) then
      return true
    end
  end
  return false
end

local function guarded_memorize(translator, commit_entry)
  if commit_entry_contains_bopomofo(commit_entry) then
    return true
  end
  return translator:memorize(commit_entry)
end

function M.init(env)
  if type(Component) ~= "table"
      or type(Component.ScriptTranslator) ~= "function" then
    error("bpm_guarded_translator: Component.ScriptTranslator 不可用")
  end

  local config = env.engine.schema.config
  local max_word_length = config:get_int("translator/max_word_length")
  if max_word_length ~= nil and max_word_length ~= 0 then
    error(
      "bpm_guarded_translator: translator/max_word_length 必須未設定或為 0，實際為 "
        .. tostring(max_word_length)
    )
  end

  env.translator = Component.ScriptTranslator(
    env.engine,
    "translator",
    "script_translator"
  )
  if not env.translator then
    error("bpm_guarded_translator: 無法建立原生 ScriptTranslator")
  end
  if not env.translator:set_memorize_callback(guarded_memorize) then
    error("bpm_guarded_translator: 無法註冊 memorize callback")
  end
end

function M.fini(env)
  if env.translator then
    env.translator:set_memorize_callback()
    env.translator:disconnect()
    env.translator = nil
  end
end

function M.func(input, segment, env)
  local translation = env.translator:query(input, segment)
  if not translation then
    return
  end
  for candidate in translation:iter() do
    yield(candidate)
  end
end

return M
