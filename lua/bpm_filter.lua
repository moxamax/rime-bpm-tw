-- bpm_filter.lua
-- 處理「候選詞文字中夾帶注音符號」的兩種來源：
--
-- 1. 句組（type == "sentence"）：連打多音節而尚未補聲調時，句組只能用
--    單一注音符號詞拼出未完成音節（如「千ㄇ萬」）。這是輸入串的真實狀態，
--    必須原樣顯示——隱藏符號會讓候選文字與已消耗的按鍵脫節。
-- 2. 非句組的混合候選（user_phrase / completion）：base 詞庫的詞條
--    不是純漢字就是純符號，不可能混合；因此混合者必為使用者詞庫的
--    污染條目（如「ㄙ圓點」），直接濾除，讓正常候選遞補。
--
-- ⚠️ 不可改寫候選文字（舊版 be513f1 的「改寫策略」）：以 Lua Candidate()
--    重建的候選是 SimpleCandidate，preedit 為空、無音節 spans，會導致
--    commit_script_text（Shift+Enter）回退輸出原始鍵碼、BackSpace 逐音節
--    刪除退化為逐鍵刪除，且上屏文字吃掉符號對應的按鍵。

-- 判斷 UTF-8 字元類型，回傳 (char_len, type)
-- type: "bpm" = 注音/聲調, "space" = 空白, "other" = 其他（中文字等）
local function classify_char(text, pos)
  local len = #text
  local b = text:byte(pos)

  -- 3-byte: 可能是注音 ㄅ-ㄩ (U+3105-U+3129): \227\132[\133-\169]
  if b == 227 and pos + 2 <= len then
    local b2 = text:byte(pos + 1)
    local b3 = text:byte(pos + 2)
    if b2 == 132 and b3 >= 133 and b3 <= 169 then
      return 3, "bpm"
    end
    return 3, "other"
  end

  -- 2-byte: 可能是聲調 ˉˊˇˋ˙ (U+02C7-U+02D9): \203[\135-\153]
  if b == 203 and pos + 1 <= len then
    local b2 = text:byte(pos + 1)
    if b2 >= 135 and b2 <= 153 then
      return 2, "bpm"
    end
    return 2, "other"
  end

  -- 其他多 byte
  if b >= 0xF0 then return 4, "other" end
  if b >= 0xE0 then return 3, "other" end
  if b >= 0xC0 then return 2, "other" end

  -- ASCII
  if b == 0x20 then return 1, "space" end
  return 1, "other"
end

-- 是否含「非尾端」注音符號（符號之後還有非注音字元；空白不斷開判定）
local function has_orphan_bpm(text)
  local types = {}
  local pos = 1
  local len = #text
  while pos <= len do
    local char_len, ctype = classify_char(text, pos)
    types[#types + 1] = ctype
    pos = pos + char_len
  end
  local seen_other_after = false
  for i = #types, 1, -1 do
    local t = types[i]
    if t == "other" then
      seen_other_after = true
    elseif t == "bpm" and seen_other_after then
      return true
    end
  end
  return false
end

local function bpm_filter(input, env)
  for cand in input:iter() do
    local text = cand.text
    -- 快速檢查：不含注音/聲調符號的候選（絕大多數）直接放行
    if not (text:find("\227\132[\133-\169]") or text:find("\203[\135-\153]")) then
      yield(cand)
    elseif not has_orphan_bpm(text) then
      yield(cand)  -- 符號都在尾端：組字中的正常預覽（如「千ㄇ」）
    elseif cand.type == "sentence" then
      yield(cand)  -- 句組誠實顯示（如「千ㄇ萬」），preedit / spans 皆保留
    end
    -- 其餘 = 非句組的混合候選（userdb 污染條目）→ 濾除
  end
end

return bpm_filter
