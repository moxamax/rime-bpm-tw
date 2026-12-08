-- bpm_reorder_processor.lua
-- 在 speller 之前攔截按鍵，即時重排注音組件為正規順序：聲母→介母→韻母→聲調
-- 同時實作新注音的 聲母 / 介母 / 韻母 替換功能

-- 按鍵分類：從大千式鍵盤 xlit 對映推導
-- xlit|bpmfdtnlgkhjqxZCSrzcsiuvaoeEAIOUMNKGR12345|1qaz2wsxedcrfv5tgbyhnujm8ik,9ol.0p;/- 6347|

-- 類別常數
local CAT_INITIAL = 1  -- 聲母
local CAT_MEDIAL  = 2  -- 介母 (ㄧㄨㄩ)
local CAT_FINAL   = 3  -- 韻母
local CAT_TONE    = 4  -- 聲調

-- 合法音節資料（由詞庫自動生成，請勿手改）
--   prefix = 外型前綴集（鍵碼、去調、正規序），阻擋 ㄉㄦ 這類拼不出字的不合法外型
--   full   = 完整「音節+聲調」鍵碼集，阻擋 ㄋㄡˉ 這類外型有字但該調無字
local ok_tbl, data = pcall(require, "bpm_valid_shapes")
if not ok_tbl or type(data) ~= "table" then data = {} end
local valid_prefix = (type(data.prefix) == "table") and data.prefix or {}
local valid_full   = (type(data.full) == "table") and data.full or {}
-- 保險絲：若資料表缺失/為空，對應閘門一律放行（退回原行為），不讓輸入法卡死
local has_prefix_table = next(valid_prefix) ~= nil
local has_full_table   = next(valid_full) ~= nil

-- 判斷某音節外型（去調）是否仍可能長成真實字音
local function is_valid_shape(syllable_str)
  if not has_prefix_table then return true end
  return valid_prefix[syllable_str] == true
end

-- 判斷某完整音節+聲調是否有真實字音
local function is_valid_syllable(syllable_str)
  if not has_full_table then return true end
  return valid_full[syllable_str] == true
end

-- 鍵盤按鍵 → 類別對映
local key_category = {}

-- 聲母: bpmfdtnlgkhjqxZCSrzcs → 1qaz2wsxedcrfv5tgbyhn
for _, k in ipairs({'1','q','a','z','2','w','s','x','e','d','c','r','f','v','5','t','g','b','y','h','n'}) do
  key_category[k] = CAT_INITIAL
end

-- 介母: iuv → ujm
for _, k in ipairs({'u','j','m'}) do
  key_category[k] = CAT_MEDIAL
end

-- 韻母: aoeEAIOUMNKGR → 8ik,9ol.0p;/-
for _, k in ipairs({'8','i','k',',','9','o','l','.','0','p',';','/','-'}) do
  key_category[k] = CAT_FINAL
end

-- 聲調: 12345 → (空白)6347
for _, k in ipairs({' ','6','3','4','7'}) do
  key_category[k] = CAT_TONE
end

-- 解析音節字串，回傳注音組件與非注音字元
-- 回傳: components, extras
--   components: { {key=char, cat=number}, ... }
--   extras: 音節中的非注音字元（如標點段殘留的 `(`），查表與重排時須排除
local function parse_syllable(syllable_str)
  local components = {}
  local extras = {}
  for i = 1, #syllable_str do
    local ch = syllable_str:sub(i, i)
    local cat = key_category[ch]
    if cat then
      table.insert(components, {key = ch, cat = cat})
    else
      table.insert(extras, ch)
    end
  end
  return components, table.concat(extras)
end

-- 檢查音節中是否有某類別
local function has_category(components, cat)
  for _, comp in ipairs(components) do
    if comp.cat == cat then return true end
  end
  return false
end

-- 取得音節中某類別的第一個按鍵
local function get_first_of_category(components, cat)
  for idx, comp in ipairs(components) do
    if comp.cat == cat then return comp.key, idx end
  end
  return nil, nil
end

-- 將組件依正規順序排序，回傳排序後的字串
local function reorder_components(components)
  -- 穩定排序：相同類別保持原順序
  local sorted = {}
  for _, comp in ipairs(components) do
    table.insert(sorted, comp)
  end
  -- 簡單插入排序（穩定）
  for i = 2, #sorted do
    local temp = sorted[i]
    local j = i - 1
    while j >= 1 and sorted[j].cat > temp.cat do
      sorted[j + 1] = sorted[j]
      j = j - 1
    end
    sorted[j + 1] = temp
  end
  local result = {}
  for _, comp in ipairs(sorted) do
    table.insert(result, comp.key)
  end
  return table.concat(result)
end

-- 從 context.input 中取得「已完成的前綴」和「當前音節」
-- 分隔符為 \\，聲調也標記音節結束
local function split_input(input)
  -- 找最後一個分隔符 '\' 的位置
  local last_delim = 0
  for i = 1, #input do
    if input:sub(i, i) == '\\' then
      last_delim = i
    end
  end

  local prefix = last_delim > 0 and input:sub(1, last_delim) or ""
  local rest = last_delim > 0 and input:sub(last_delim + 1) or input

  -- 在 rest 中找最後一個聲調字元，聲調標記音節結束
  local last_tone_pos = 0
  for i = 1, #rest do
    local ch = rest:sub(i, i)
    if key_category[ch] == CAT_TONE then
      last_tone_pos = i
    end
  end

  -- 若聲調之後還有字元，那些字元屬於新音節
  if last_tone_pos > 0 and last_tone_pos < #rest then
    return prefix .. rest:sub(1, last_tone_pos), rest:sub(last_tone_pos + 1)
  else
    return prefix, rest
  end
end

-- schema 中所有會走 editor/confirm 的普通確認鍵。Shift+Return / Control+Return
-- 不在此表，必須繼續保留「刻意輸出 script text」的既有行為。
local ordinary_confirm_keys = {
  Return = true,
  KP_Divide = true,
  KP_Decimal = true,
  KP_Subtract = true,
  KP_Add = true,
  KP_Multiply = true,
  KP_Equal = true,
  KP_Enter = true,
}

-- 是否為 key_binder 將 Shift+數字選字轉送出的 Control+數字事件。
-- selector 位於本 processor 之後；若不先攔截，選取末段含注音預覽的候選會
-- 直接上屏並寫入 userdb。
local function is_numeric_selection(key_event)
  if not key_event:ctrl() or key_event:shift()
      or key_event:alt() or key_event:super() then
    return false
  end
  local keycode = key_event.keycode
  return keycode >= string.byte('0') and keycode <= string.byte('9')
end

local function is_ordinary_commit_event(key_event)
  return ordinary_confirm_keys[key_event:repr()] == true
      or is_numeric_selection(key_event)
end

-- 候選仍含 ㄅ-ㄩ 或注音聲調，代表它不是完整中文字結果。用實際候選文字
-- 判定，而不是用鍵碼長度猜測音節是否完整。
local function candidate_contains_bopomofo(candidate)
  if not candidate or not candidate.text then return false end
  local text = candidate.text
  return text:find("\227\132[\133-\169]") ~= nil
      or text:find("\203[\135-\153]") ~= nil
end

-- 尾端音節判定只適用於主 script_translator 候選。auto-ascii 的 `,;.-/`
-- 也使用注音 alphabet 鍵，但其完整候選是 table/user_table，不可因 raw input
-- 沒有聲調而誤擋。simplifier/uniquifier 可能包裝候選，故讀 genuine type。
local script_candidate_types = {
  sentence = true,
  phrase = true,
  user_phrase = true,
  completion = true,
}

local function is_script_candidate(candidate)
  if not candidate then return false end
  local genuine = candidate:get_genuine()
  local candidate_type = genuine and genuine.type or candidate.type
  return script_candidate_types[candidate_type] == true
end

-- 依既有注音類別與 split_input 的音節邊界判定尾端音節是否尚未標聲調。
-- 此判定可涵蓋使用者改選到「文字看似完整、但仍未消耗尾端注音」的候選。
local function current_syllable_is_incomplete(context)
  local input = context.input
  if not input or #input == 0 then return false end
  local _, current = split_input(input)
  local components = parse_syllable(current)
  return #components > 0 and not has_category(components, CAT_TONE)
end

local function should_guard_commit(context)
  if not context:has_menu() then return false end
  local candidate = context:get_selected_candidate()
  return candidate_contains_bopomofo(candidate)
      or (is_script_candidate(candidate)
          and current_syllable_is_incomplete(context))
end

-- 主處理函式
local function processor(key_event, env)
  local context = env.engine.context
  local ch = key_event.keycode

  -- 放行 release 事件
  if key_event:release() then return 2 end

  -- 提交護欄：只吞掉這次普通確認／選字事件，不改寫 context.input、不重建
  -- candidate，因此 composition、caret、候選 spans 與 BackSpace 粒度皆原樣
  -- 保留，讓使用者補完聲調或刪除未完成音節後再提交。
  if is_ordinary_commit_event(key_event) and should_guard_commit(context) then
    return 1
  end

  -- 放行修飾鍵組合 (Ctrl, Alt, Super)，但允許 Shift 獨立使用
  if key_event:ctrl() or key_event:alt() or key_event:super() then
    return 2
  end

  -- 將 keycode 轉為字元
  local key_char = nil
  if ch == 0x20 then
    key_char = ' '
  elseif ch >= 0x21 and ch <= 0x7e then
    key_char = string.char(ch)
  end

  -- 非可印刷字元，放行
  if not key_char then return 2 end

  -- 查詢類別
  local new_cat = key_category[key_char]

  -- 非注音按鍵，放行
  if not new_cat then return 2 end

  -- 注意：空白鍵（一聲）不在此提早放行——組字中幾乎隨時有選單，
  -- 提早放行會繞過聲調合法性閘門，讓無字的一聲（如 ㄋㄧㄤˉ）拼進去。
  -- 空白鍵作為選字/上屏的情境（音節已含聲調、當前音節為空、無輸入）
  -- 由後續各分支放行。放行後不會變成游離的一聲：speller 因
  -- finals('3467 ') + expecting_an_initial 會拒收「聲調後的空白」，
  -- 空白鍵於是穿透到 express_editor 的 space→Confirm 完成選字/上屏。

  -- 如果沒有正在組字的輸入，放行讓 speller 正常處理
  -- 但非空白的聲調鍵不能作為音節的第一個鍵，吞掉（空白鍵放行輸出空白字元）
  local input = context.input
  if not input or #input == 0 then
    if new_cat == CAT_TONE and key_char ~= ' ' then
      return 1  -- 吞掉：聲調不能作為第一個輸入
    end
    return 2
  end

  -- 游標不在輸入串尾端（Tab / 方向鍵移動過）→ 一律放行，交給 speller 在游標處插入。
  -- 本處理器的 split / 重排 / 替換全部假設「當前音節＝輸入串尾端」，
  -- 且對 context.input 賦值會把游標甩回尾端；游標居中時執行會改錯音節、游標瞬移，
  -- 進而讓句組把前綴拆成孤立符號路徑。
  if context.caret_pos ~= #input then
    return 2
  end

  -- 分離前綴和當前音節
  local prefix, current = split_input(input)

  -- 如果當前音節為空，放行（但非空白的聲調不能作為新音節的第一個鍵）
  if #current == 0 then
    if new_cat == CAT_TONE and key_char ~= ' ' then
      return 1  -- 吞掉：聲調不能作為音節的第一個鍵
    end
    return 2
  end

  -- 解析當前音節的組件（extras 為混入的非注音字元，如標點段的 `(`）
  local components, extras = parse_syllable(current)

  -- 如果當前音節無有效注音組件，放行
  if #components == 0 then
    return 2
  end

  -- 當前音節已含聲調 → 音節已完成
  if has_category(components, CAT_TONE) then
    if new_cat == CAT_TONE and key_char ~= ' ' then
      return 1  -- 吞掉：重複聲調鍵（空白鍵放行作為選字/上屏）
    end
    return 2  -- 非聲調鍵放行，讓 speller 開始新音節
  end

  -- 聲調鍵：聲調是音節最後一個組件，順序一定正確。
  -- 但若「當前外型 + 此聲調」整個音節無字（如 ㄋㄡˉ），吞掉聲調鍵，
  -- 停在原外型（ㄋㄡ）讓使用者改用有字的聲調，而非交給 speller 造出 ㄋ歐。
  if new_cat == CAT_TONE then
    -- 查表只用注音鍵碼，排除 extras（否則 `(ㄅㄧㄢ` + 調會查無而誤吞聲調）
    if not is_valid_syllable(reorder_components(components) .. key_char) then
      return 1  -- 吞掉無字的聲調
    end
    return 2
  end

  -- ============================================================
  -- 同類別替換邏輯（新注音特色）
  -- 音節中已有同類別組件時，新按鍵取代舊按鍵
  -- 聲母→聲母、介母→介母、韻母→韻母
  -- ============================================================
  if has_category(components, new_cat) then
    local new_components = {}
    for _, comp in ipairs(components) do
      if comp.cat == new_cat then
        table.insert(new_components, {key = key_char, cat = new_cat})
      else
        table.insert(new_components, comp)
      end
    end
    local new_syllable = reorder_components(new_components)
    -- 替換後若外型不合法 → 吞鍵、保留原狀態（不套用此次替換）
    if not is_valid_shape(new_syllable) then
      return 1
    end
    context.input = prefix .. extras .. new_syllable
    return 1  -- consumed
  end

  -- ============================================================
  -- 外型合法性閘門 + 亂序修正
  -- 先算出加入新鍵後的正規序外型，驗證是否為合法外型前綴：
  --   不合法         → 吞鍵，保留前一個合法狀態（如阻擋 ㄉㄦ）
  --   合法且順序正確 → 放行讓 speller 接手
  --   合法但亂序     → 重排後寫回
  -- ============================================================

  -- 原音節最後一個組件的類別（此時 components 尚未含新鍵）
  local last_cat = components[#components].cat

  -- 加入新鍵後的正規序外型
  table.insert(components, {key = key_char, cat = new_cat})
  local new_syllable = reorder_components(components)

  -- 外型不合法 → 吞鍵，保留前一個合法狀態
  if not is_valid_shape(new_syllable) then
    return 1
  end

  -- 合法且順序正確（新鍵在正規序末端）→ 放行讓 speller 處理
  if new_cat >= last_cat then
    return 2
  end

  -- 合法但亂序 → 重排後寫回（保留混入的非注音字元）
  context.input = prefix .. extras .. new_syllable
  return 1  -- consumed
end

return processor
