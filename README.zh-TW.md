# G3M for Mac

[English](README.md) | 繁體中文

用來調整 HECATE G3M Pro 滑鼠（升級版）設定的 macOS 原生 App。這款滑鼠的官方軟體只有 Windows 版。

![按鍵頁面（英文介面）](docs/buttons.jpg)

這是非官方專案，並非由 HECATE 或 Edifier 製作，也未獲其認可。

## 功能

- **按鍵：** 滑鼠按鍵、鍵盤快速鍵、媒體鍵、捲動、切換 DPI、連點、巨集，或停用
- **DPI：** 最多 6 段，每段可設定數值與燈光顏色
- **效能：** 回報率、靜默高度、移動同步、直線修正、波紋控制、感測器休眠
- **巨集：** 錄製鍵盤與滑鼠按鍵（最多 70 個動作）、調整時間間隔、選擇重複方式
- **設定檔：** 新增、切換、匯入與匯出，檔案格式與 Windows 版相同
- **滑鼠：** 電量、韌體版本、休眠時間、遠距離模式、恢復出廠設定
- 支援繁體中文與英文、淺色與深色模式

## 連線方式

| 連線 | 能否更改設定 |
| --- | --- |
| USB 線 | 可以 |
| 2.4 GHz 接收器 | 可以 |
| 藍牙 | 無法直接更改。滑鼠在藍牙模式下沒有設定通道，所以 App 會先保留變更，等滑鼠下次以 2.4 GHz 或 USB 連線時再傳送。 |

## 建置

需要搭載 Apple 晶片的 Mac、macOS 15 或以上版本，以及 Xcode。

```sh
zsh build.sh
```

App 會產生在 `outputs/G3M for Mac.app`。第一次開啟時，請到「系統設定」>「隱私權與安全性」>「輸入監控」允許此 App，再重新開啟。macOS 規定 App 要有這項權限才能與滑鼠溝通。

若想在重新建置後保留權限，請用自己的憑證簽署：

```sh
SIGNING_IDENTITY="你的憑證名稱" zsh build.sh
```

## 測試

`Tests/Offline` 檢查資料格式，不需要滑鼠：

```sh
mkdir -p outputs
swiftc -swift-version 5 Tests/Offline/main.swift Sources/Core/*.swift -o outputs/offline && outputs/offline
```

`Tests/Live` 會把各種設定寫入已連線的滑鼠，讀回比對後再還原。執行前請先結束 App，並指定一個存放備份的檔案夾。

## 注意事項

- 只在一隻滑鼠上測試過（滑鼠韌體 v3.15、接收器韌體 v1.02），請自行評估風險。
- 有恢復出廠設定的功能，但尚未測試。
- 不包含韌體更新與接收器配對。
- Windows 的媒體鍵代碼在 Mac 上沒有作用，因此 App 改用其他方式傳送媒體鍵，匯入 Windows 設定檔時也會自動轉換。
- 匯入設定檔時，App 沒有顯示的按鍵欄位會重設為出廠值。使用他人提供的設定檔前，請先檢查其中的巨集。

## 授權

[MIT](LICENSE)
