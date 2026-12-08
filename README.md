# rime-bpm-tw

給 macOS 鼠鬚管（Squirrel）用的台式注音輸入方案。

目標是讓打字手感盡量接近新注音、酷音這類台灣常見的注音輸入法：大千式鍵盤、自動選字組句、台灣用詞與詞頻。不做簡拼、反查這類進階功能。

## 特色

- 標準大千式注音鍵盤，空白鍵是一聲。
- 打到一半的注音會直接顯示在輸入列，看起來跟一般注音輸入法一樣。
- 擋掉拼不出字的注音組合（例如 ㄉㄦ），減少打錯。
- 詞庫以台灣用語整理，約 27 萬條詞彙，破音字詞多有指定讀音。
- 可開關顏文字、俗字轉正字（例如 魯肉→滷肉）、繁簡轉換、全形英數。

## 需求

- macOS
- [鼠鬚管 Squirrel](https://rime.im/download/) 1.0 以上（已內建 Lua 支援）

## 安裝

### 1. 安裝鼠鬚管

到 <https://rime.im/download/> 下載並安裝鼠鬚管，裝完後登出再登入。

接著到「系統設定 → 鍵盤 → 輸入方式」，按「+」加入「鼠鬚管」。

### 2. 備份原本的設定

鼠鬚管的設定都放在 `~/Library/Rime`。如果你以前用過鼠鬚管，先把它改名備份：

```bash
mv ~/Library/Rime ~/Library/Rime.backup
```

> 本方案的 `default.custom.yaml` 和 `squirrel.custom.yaml` 會蓋掉同名檔案。你原本有自己的設定的話，請先備份。

### 3. 放入本方案

**用 git（之後比較好更新）：**

```bash
git clone https://github.com/moxamax/rime-bpm-tw.git ~/Library/Rime
```

**或下載 ZIP：** 在本頁按「Code → Download ZIP」，解壓縮後把裡面的檔案全部放進 `~/Library/Rime`。

### 4. 重新部署

點選單列的鼠鬚管圖示，選「重新部署」。也可以在終端機執行：

```bash
"/Library/Input Methods/Squirrel.app/Contents/MacOS/Squirrel" --reload
```

第一次部署要編譯詞庫，大約需要十幾秒到一分鐘。完成後切換到鼠鬚管就能打字。

## 使用

| 按鍵 | 作用 |
| --- | --- |
| 大千式鍵位 | 輸入注音，空白鍵是一聲 |
| `Shift`＋`1`～`8` | 選候選字（數字鍵本身是注音鍵） |
| `Shift`＋`↑`／`↓` | 候選字翻頁 |
| `Enter` | 送出目前的字 |
| `Shift`＋`Enter` | 直接送出注音符號 |
| `Shift` | 切換中文／英文（會先送出已打的字） |
| `Shift`＋`Space` | 切換全形／半形英數 |
| `Ctrl`＋`` ` ``（數字 1 左邊那顆） | 打開選單：繁簡、全形、顏文字、俗字轉正字 |

## 加入自己的詞

編輯 `~/Library/Rime/bpm.dict.user.phrase.dict.yaml`，在 `...` 下面一行一個詞：

```
詞條	注音	權重
```

- 欄位之間要用 **Tab**，不能用空白。
- 注音可以留空，鼠鬚管會自己從字庫推算。只有詞裡含破音字、需要指定讀音時才要填，音節之間用空白隔開，例如 `ㄓㄨㄥˋ ㄧㄠˋ`。
- 權重越大越前面，一般填 `1` 到 `1000` 就好。

例如：

```
鼠鬚管		100
重要	ㄓㄨㄥˋ ㄧㄠˋ	100
```

存檔後重新部署才會生效。單字的讀音可以用同樣方式加在 `bpm.dict.user.char.dict.yaml`。

想調整設定又不想改原檔時，可以建立 `bpm.custom.yaml`，用 RIME 的 patch 寫法覆蓋。詳見 [RIME 定製指南](https://github.com/rime/home/wiki/CustomizationGuide)。

## 更新

用 git 安裝的話：

```bash
cd ~/Library/Rime
git pull
```

然後重新部署。如果你改過本方案的檔案，`git pull` 可能會衝突，建議把自訂內容放在 `bpm.dict.user.*.dict.yaml` 或 `bpm.custom.yaml`。

## 解除安裝

刪掉 `~/Library/Rime`，再把備份改回來：

```bash
rm -rf ~/Library/Rime
mv ~/Library/Rime.backup ~/Library/Rime
```

然後重新部署。

## 授權

- **詞庫**（`*.dict.yaml`、`bpm.dict.auto-ascii.txt`）：彙整並大幅修改自 [RIME](https://github.com/rime) 與 [新酷音 libchewing](https://github.com/chewing/libchewing) 的詞庫，另外新增了上萬條詞彙。依原始詞庫的授權，以 [LGPL-3.0](COPYING.LESSER) 發布（完整條款另見 [COPYING](COPYING)）。
- **其他檔案**（方案設定、Lua、OpenCC 設定）：[MIT](LICENSE)。
