# dotfiles

Arch Linux + Hyprland(NVIDIA)日常環境,目標:一台全新電腦 → 完整可用的 daily driver。
桌面 shell 是自己用 quickshell 寫的 **x-shell**,獨立一個 repo,以 submodule 掛在 `.config/quickshell/x-shell`(clone 後 `git submodule update --init`,install.sh 會做);沒有第三方 shell 相依。

## 新機器安裝流程

### 1. Arch 開機碟進入後 — 用 archinstall 裝底層系統

連上網路——有線插了就通;Android 手機接 USB 開「USB 網路共享」也是零設定;Wi-Fi 則用:

```sh
iwctl --passphrase "你的密碼" station wlan0 connect SSID
```

接著下載本 repo 的 archinstall 設定並安裝:

```sh
curl -LO https://raw.githubusercontent.com/shinkuan/dotfiles/main/archinstall/user_configuration.json
archinstall --config user_configuration.json
```

進入 archinstall 後只需手動設定 **磁碟分割** 和 **使用者帳號 / root 密碼**,
其餘(台/日鏡像站、GRUB、NetworkManager、multilib、zram swap、時區)都在設定檔裡了。
裝完重開機、拔開機碟。

### 2. 重開機後 — 跑安裝腳本

用剛建立的使用者登入 TTY(Wi-Fi 先用 `nmtui` 連線),然後:

```sh
git clone https://github.com/shinkuan/dotfiles.git ~/Documents/dotfiles
cd ~/Documents/dotfiles
./install.sh            # 互動詢問選配群組;--all 全裝、--minimal 全跳過
```

`./install.sh --link` 只重新連結設定 / systemd 單元 / 腳本(不裝套件),換 branch 或新增單元後跑這個即可。

腳本會:裝 yay → 裝全部套件(官方 + AUR)→ 詢問選配群組(音樂 / 遊戲 / 容器 / 虛擬化 / AirDrop,
服務與群組只在有選時才啟用),以及要不要設定 GRUB 雙開機(os-prober 抓 Windows、記住上次選的項目;
記住選項需要 `/boot` 在 ESP 上)→ 啟用服務(NetworkManager、bluetooth、sshd、power-profiles-daemon;有 NVIDIA 顯卡時再裝
`power-saver-gpu`,Power saver profile 下鎖 GPU 核心 / 顯示記憶體時脈上限,原始檔在 `system/`,
改完要重跑 install.sh 才會複製到 `/usr/local/bin`)
→ 佈建裝置權限並驗證(手把 udev uaccess 規則、ddcutil 的 i2c-dev)→ 把 `.config` symlink 進
`~/.config`(systemd user 單元逐檔連結)、複製 `.local/bin`、桌布、`.bashrc` → 種出 `local.lua`
與 `qt6ct.conf` → 跑 `wallpaper -f` 產生整套色票。

### AirDrop(選配)

選了 AirDrop 群組才會裝 [owly](https://github.com/t4t5/owly)、`system/` 裡的網卡設定，並編譯
`tools/airdropd`(裝成 `~/.local/bin/airdropd`)。沒選的機器什麼都不會多：`airdropd` 的 user
service 和 `SUPER + A` 都只在這個執行檔存在時才啟用,shell 的 AirDrop 圖示也只在 daemon 在跑時出現。

- 需要一張專給 AirDrop 的 USB 網卡，上網的網卡不受影響。`airdrop-radio.link` 把 TP-Link Archer
  T3U Plus(`2357:0138`)固定命名成 `wlairdrop0`;換別的網卡要改它的 USB ID。
- NetworkManager 不管這張卡(`airdrop-radio-nm.conf`)。owly 每次交還網卡都會把它設回 managed,
  `airdropd` 會再把它設回 unmanaged。
- `owly-radio.toml` 只在 `/etc/owly/radio.toml` 不存在時裝，之後按機器調整。它一定要指定
  `station`:沒指定的話 owly 會拿第一張 Wi-Fi 卡，也就是上網那張，`airdropd` 也會拒絕開 radio。
- `rtw88-usb.conf` 關掉 RTL8812BU 切 USB 3 的動作：切不成時網卡會卡死到重插。
- 收到的檔案進 Downloads、文字進剪貼簿、http(s) 連結用預設瀏覽器打開;不在白名單的寄件者會跳通知詢問。
  白名單以 Apple 簽章的身分紀錄驗證 Apple 帳號，存在 `$XDG_STATE_HOME/airdropd/state.json`。
- 送：`SUPER + A` 送選取的內容(Nautilus 選的檔案 → 反白文字 → 剪貼簿),Super+V 列表每列有
  AirDrop 按鈕;目標在側欄的 AirDrop 面板選。電腦 → iPhone 要 iPhone 設成「所有人(10 分鐘)」。
- 改了 `tools/airdropd` 之後:`cargo build --release --locked --manifest-path tools/airdropd/Cargo.toml`,
  複製到 `~/.local/bin/airdropd`,`systemctl --user restart airdropd`。

### 3. 再重開機

讓群組與 udev 規則生效。之後在 tty1 登入會自動啟動 Hyprland,`execs.lua` 再透過
systemd user service 拉起 desktop shell、hypridle 與手把 idle watcher。

> 注意:NTFS 磁區直接用核心內建的 `ntfs3` 掛載即可,不需要 ntfs-3g;fstab 裡型別寫 `ntfs3`。
> 排程備份(backintime 等)不在腳本內,需要的話自行加 crontab。

## Desktop shell

`qs -c x-shell`,由 `x-shell.service` 管理(`Restart=on-failure`,
`journalctl --user -u x-shell` 看 log,`systemctl --user restart x-shell` 重啟)。

- **風格**:`lab` —— 紙(PAPER)/ 墨(INK)兩種明暗、一個重點色(lime / cyan / magenta / amber / violet)、
  直角、三套字型(geometric / industrial / technical)。桌布由 shell 自己畫(純色 + 裝飾線 + activity 字母),
  不用圖片。全部在設定站點的 APPEARANCE 頁切換。
- **隱藏式 rail**(左側文字選單):滑鼠碰到螢幕邊緣就滑出,離開就收;從邊緣往內拖 20px 釘住、
  反向拖收回;`qs -c x-shell ipc call bar toggle` 亦可。全螢幕視窗時整個 rail 停用,只剩 OSD。
- **Hover popouts**:滑到 bar 上的模組就展開,點一下完成 —— KGrid 格子、資源、音訊
  (切換輸出/輸入裝置、各 app 音量)、網路(Wi-Fi 連線 / 密碼)、VPN(nmcli:OpenVPN + WireGuard)、
  藍牙、通知中心、月曆、電源(快速開關 + session 按鈕,危險動作要點兩下)。
- **OSD**:音量 / 麥克風 / 亮度(內建面板走 brightnessctl,外接螢幕走 ddcutil);
  切換 KGrid 格子時彈出 5×5 地圖與移動路徑,換 activity 時一條橫帶掃過。
- **通知**:自帶 notification daemon;popup 可中鍵 / 右滑關閉、支援 action 與 inline reply;
  歷史持久化在 `$XDG_STATE_HOME/x-shell/`;勿擾模式。
- **Deck**(`Super` 單擊 / `Super+Space`):桌面往後拉成桌上的一張即時卡片,四周是 activity 地圖、
  系統狀態、快速設定、launcher 書架與正在播放。直接打字就是搜尋:app、`>` 動作(定義在 `config.json`;`>mode` / `>accent` / `>type` 切換外觀)、
  `=` 計算(qalc)、`;` 剪貼簿歷史(cliphist)、`:` emoji;數學式子直接輸入也會算。
  `Shift+←` Dashboard、`Shift+→` 設定、`Shift+↓` 播放器、`Shift+↑` 卡片飛進 Overview;
  Esc 一層層退回(站點 → deck → 桌面),點卡片直接回桌面。站點只在顯示時載入,關掉就不再輪詢。
- **Dashboard 站點**(`Super+G` 直接進):時鐘與今日議程、待辦、CPU / GPU / 記憶體遙測與歷史、
  網路、最近通知、本機資訊。
- **設定站點**:顯示(依 Hyprland 實際的螢幕排列畫出,1、2、3 台都一樣;亮度 / HDR 在這裡調,
  排列與模式仍寫在 `hypr/local.lua`)、音訊(輸出 / 輸入、每個 app 一條推桿)、網路(Wi-Fi 畫成網狀圖、
  有線、VPN)、藍牙雷達、外觀、通知、KGrid、電源 / session、系統。改動即時寫回 `config.json`。
- **播放器站點**:MPRIS(Spotify 等)大封面、進度尺、控制;LRCLIB 同步歌詞,唱到的那行由左往右填色,
  點歌詞跳到那裡。查歌詞會把曲名 / 歌手 / 專輯 / 長度送到 `lrclib.net`,`player.lyrics: false` 關閉。
- **視窗特效**:開窗 PLOT、關窗 SEAL,由 hyprimate plugin 執行(切換 workspace 維持 Hyprland 內建滑動)(`hyprpm add https://github.com/JustinBacher/hyprimate`,**不要** `hyprpm enable`,由 `x-shell-effects` 在登入時確認版本相容後才載入);沒有或不相容時維持 Hyprland 內建動畫並發通知。
- **鎖定畫面**(`Super+L`):Quickshell `WlSessionLock`,先截下各螢幕再關門、PAM(`lock.pam`,預設 `login`)
  驗證;shell 重啟會接回原本的鎖。`qs` 不在時退回 hyprlock。
- **Overview**(`Super+Tab`,或 deck 裡 `Shift+↑`):deck 的北邊站點,桌面先縮進自己那格再展開格子;目前 activity 的 5×5 格子,視窗畫成色塊 + app icon。換 activity 時一條墨帶掃過格子。選取格從目前
  workspace 開始,方向鍵移動時桌面**跟著真的切過去**,Enter 留在選中的格子並關閉,
  Esc 回到打開時的格子,`Shift+↓` 回 deck;Tab / 字母鍵換 activity(同樣會切過去)。滑鼠只負責點與拖:
  點格子切換、點視窗聚焦、中鍵關閉、拖曳視窗到別的格子,hover 不會改變選取。
- **Summon 面板**(`Super+D` 在滑鼠位置、`Super+Shift+D` 在螢幕中央):時鐘、KGrid 格子、
  音量 / 亮度、播放控制與 launcher 入口,叫出來時滑鼠正好在正中心。
- **月曆與待辦**:讀本機 ICS 目錄,設了 `calendar.url` / `calendar.username` 就再接 CalDAV
  伺服器(自架 Radicale 等);密碼用 `x-shell-calendar set-password` 存進 systemd-creds。
  在 Dashboard 站點勾待辦會寫回伺服器。細節見 `.config/quickshell/x-shell/docs/development.md`。
- **區域截圖**(`Print`、`Super+Shift+S`;`Super+Shift+Alt+S` 直接進剪貼簿):凍結畫面後拖選,
  滑到視窗上會自動吸附,Space 切換 satty / 剪貼簿,Esc 取消。
- **桌面時鐘**:桌布上的時鐘,deck 的快速設定、設定站點或 `qs -c x-shell ipc call desktopClock toggle` 開關。
- **Keep awake**:電源 popout 的開關(`ipc call idle toggle`);播放音訊時自動抑制 idle;
  手把有輸入時也會抑制(`joystick-idle-watch`)。
- **Polkit 代理**在 shell 內;註冊失敗(例如崩潰自重啟時舊行程還沒放掉 agent)會換 path 軟重載重試,最多 3 次;shell 掛掉時手動跑 `polkit-fallback`。

設定檔:`.config/quickshell/x-shell/config.json`(不進 git,首次安裝由 `config.example.json` 複製而來),存檔即時生效。
`appearance.style` 預設 `lab`;`appearance.mode` / `accent` / `type` 也可用 `qs -c x-shell ipc call theme mode ink` 之類切換
(由 shell 回寫 config.json,只保留它認得的鍵)。舊的風格值(`frame`、`rim`、`ledger`…)仍可設,但只影響沿用
`Theme.qml` 的 popout 與 summon。lab 下 shell 的顏色只看 `config/Tokens.qml`;換紙 / 墨或重點色時,shell 會跑 `scheme set --name lab`,讓 GTK(Nautilus 等)、Qt 與 Hyprland 視窗邊框跟著換(Hyprland 不用圓角,邊框用紙 / 墨的前景色;改檔會觸發 Hyprland 自動重載)。終端機永遠是墨底紙字的 lab 配色,游標、選取與連結用目前的重點色。

### 常用快捷鍵

| 鍵 | 動作 |
|---|---|
| `Super`(單擊)/ `Super+Space` / `Super+B` | Deck(launcher) |
| deck 裡 `Shift+←` / `→` / `↓` / `↑` | Dashboard / 設定 / 播放器 / Overview |
| `Super+L` | 鎖定 |
| `Super+V` | 剪貼簿面板(Enter 直接貼回原視窗,Shift+Enter 只複製,圖片 / 文字 / 連結 / 色碼預覽) |
| `Super+Tab` | Overview |
| `Super+G` | Dashboard 站點 |
| `Super+D` / `Super+Shift+D` | Summon 面板(滑鼠位置 / 螢幕中央) |
| `Ctrl+Alt+Delete` / `Super+Esc` | 電源 / session 選單 |
| `Ctrl+Alt+N` | 通知中心;`Ctrl+Alt+C` 清空通知 |
| `Ctrl+Super+{Z,X,C,A,S,D,Q,W,E,Space}` | 切換 KGrid activity(`Space` = main) |
| `Ctrl+Super+方向鍵` | 在 5×5 格子內移動(加 `Shift` 帶著視窗) |
| `Print` / `Super+Shift+S` | 區域截圖(satty);`Super+Shift+Alt+S` 進剪貼簿;`Super+Print` 抓視窗;`Super+Alt+Print` 整個螢幕 |
| `Alt+XF86AudioPlay` | 音訊 popout(切換輸出裝置) |

## Theming

Colours come from a single generator, `scheme` (Material You, all 9 variants,
light/dark, preset schemes), which renders every consumer template — hypr,
hyprlock, Qt (qt6ct), GTK, the desktop shell's `colours.json`, and the
terminal palette. It also publishes the mode system-wide through gsettings
(`color-scheme` → the desktop portal's `org.freedesktop.appearance`, which
browsers, Electron, GTK4 and Qt apps read; `gtk-theme` → generated
scheme-light / scheme-dark themes on top of adw-gtk3 for GTK3). Running GTK
apps follow a light/dark switch live; new colours apply on their next launch.
`wallpaper -f <image>` (or `-r` for random) sets the
wallpaper and re-runs the whole pipeline, including hellwal for terminal
colours. See `.local/bin/README.md` for details and how to add preset
schemes.

## Development

Never switch branches in this checkout: `~/.config` is symlinked into it, so
the checked-out tree *is* the running desktop. Work on diverging branches in a
separate `git worktree` and test in a nested Hyprland session
(`dev/README.md`).

### Switching a running machine to a new shell version

1. Merge (or fast-forward) the branch into the checkout that `~/.config`
   points at — never `git switch` there.
2. `./install.sh --link` to link new systemd units / scripts and seed any new
   gitignored files, then `systemctl --user daemon-reload`.
3. Log out and back in: `execs.lua` starts `x-shell.service` at session
   start. From a running session, `systemctl --user restart x-shell`
   restarts only the shell.
4. Rollback is a `git revert` of the merge plus another relogin; the previous
   shell's packages are never removed by this repo, so nothing needs
   reinstalling.

First-session checklist (things a nested test session cannot exercise):
hover the left edge and drag the rail to pin it; right-click a tray icon;
type in the deck (`Super`) and walk its stations with Shift+arrows; lock with
`Super+L` and unlock with the real password; play something in Spotify and
open the player station; drag a window between cells in the overview
(`Super+Tab`); run `pkexec true` for the polkit dialog; press a controller
button and confirm `qs -c x-shell ipc call idle isInhibited` says true;
brightness keys on an external monitor; a real notification with actions.
