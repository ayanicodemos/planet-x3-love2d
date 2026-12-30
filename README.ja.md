# Planet X3 (LÖVE2D 移植版)

<p align="center">
  <a href="README.md">English</a> | <a href="README.pt-BR.md">Português (BR)</a> | <strong>日本語</strong> | <a href="README.he.md">עברית</a>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="LinuxのLÖVE2Dで動くPlanet X3 タイトル画面" width="100%">
</p>

<p align="center">
  <img src="docs/gameplay.png" alt="LinuxのLÖVE2Dで動くPlanet X3 ワイド画面・戦場の霧・アイコンコマンドバー" width="100%">
</p>

*The 8-Bit Guy* こと David Murray 氏のレトロな MS-DOS 向け RTS **Planet X3** を、DOSBox の設定に悩まされずに Linux・Windows・macOS の普通のウィンドウで遊びたくて作った移植版です。

オープンソースの 8086 アセンブリ版エンジン（[`px3_ose`](https://github.com/planet-x3/px3_ose)）を **[LÖVE (Love2D)](https://love2d.org/)** 向けに書き直しました。オリジナルのデータファイルをそのまま読み込み、90年代っぽいドット絵と AdLib / Tandy / PC スピーカー音源をソフトウェア上で再現します。

> **データファイルについて：** このリポジトリには製品版 *Planet X3* の画像・マップ・音楽は**入っていません**（エンジン本体のみです）。お持ちのゲームフォルダからファイルをコピーして使ってください。パニックにならなくても大丈夫、下のスクリプトで 30 秒くらいで終わります。

---

## できること

<p align="center">
  <img src="docs/gameplay-snow.png" alt="雪原マップ・戦場の霧・戦闘機・4x2 アイコンコマンドバーを表示した Planet X3" width="100%">
</p>

* **広い画面＆自由な RTS カメラ：** ウィンドウを広げたり `F11` でフルスクリーンにするとマップも広がります。**画面端スクロール**、**中ボタンドラッグ**、**ライブミニマップ**のクリック／ドラッグ（`N` で表示切替、`C` で選択ユニットへ移動）で自由にカメラ操作でき、ホイールで 1×〜4× ズームも可能です。
* **RTS マウス操作・アイコンコマンドバー＋自動追撃＋自動採掘＋A\*：** 左ドラッグで複数ユニットを範囲選択し、右クリックで移動・**敵の自動追撃＆連続攻撃**・**ビルダーの自動採掘（精錬所が満杯なら空くまで待機！）**・**工場/司令部の集合地点（ラリーポイント）**を設定できます。Modern モードではコマンド欄が **4×2 のドット絵アイコングリッド**（実ユニット／建物スプライト＋アクションアイコン、キュー数表示、ホバー時コスト表示）になります。画面外が攻撃されたら `J` キー（または情報欄クリック）ですぐ移動できます。
* **9 種類のレトロカラー＋カスタム CRT シェーダー：** `F2` で VGA / EGA / CGA / Hercules グリーン / アンバー / モノクロ / グレースケールを切替、`F3` で **Balatro 風の本格 CRT ポストプロセスシェーダー**（画面湾曲・走査線・RGB マスク・色収差・ブルーム発光・ビネット・60Hz ちらつき）をオンにでき、設定の「CRT シェーダー」タブから各項目を個別に調整できます。
* **5 種類の音源＆設定自動保存：** **Win95 Sound**・**MSX Sound**・**AdLib**・**Tandy**・**PC スピーカー**をメニューからリアルタイム切替でき、BGM/効果音の個別音量や各種設定は自動で保存されます。
* **4言語対応（英語・ポルトガル語・日本語・ヘブライ語）＋図解マニュアル：** メインメニュー右上の国旗または設定からいつでも言語切替が可能。ヘブライ語の完全 RTL レイアウト、日本語・ヘブライ語のドット絵 HUD フォント、実スプライトを使った図解マニュアル、ゲーム内 HD `ESC` メニューを搭載。
* **2〜4人マルチプレイヤー（LAN＋インターネット）＆プロトイド操作対応：** **人類**または**プロトイド**を選んで **PvP FFA**・**PvP 2v2**・**Co-op** が遊べます。LAN 自動検出、直接 IP、ポート開放不要の**6桁ルームID**（無料 Cloudflare Workers リレー [`relay/`](relay/README.md)）に対応。全14マップのバランス調整済みスポーン、チームカラー、個別フォグ・オブ・ウォー、ロビーチャット、ホスト固定設定を搭載。
* **ネイティブ HD メニュー＆ビジュアルマップ選択：** Modern モードではウィンドウ実解像度でくっきり描画される UI、`.MAP` からリアルタイム生成される**戦術プレビュー付きマップ選択画面**、4人対応ロビーが使えます（任意の `assets/menu_hd.png` 背景にも対応。Classic モードでは元の `320×200` DOS メニューを維持）。
* **戦場の霧・戦闘機・生産キュー：** オン/オフ切替できる**フォグ・オブ・ウォー**（偵察車が活躍！）、内陸工場で作れる**戦闘機（Fighter Jet）**、工場・司令部の**ユニット生産キュー**、マップ上プログレスバー、**1×/1.5×/2× ゲーム速度切替**（`F4`）に対応。
* **全 14 マップ＆3 気候対応：** 草原・雪原・砂漠、マップ反転、ボーナス収録の *Six Islands* も遊べます。
* **DOS 版互換セーブ：** 本家と同じ `SAVEGAME.DAT` 形式でセーブ・ロードできます。

---

## 動かし方

### 1. LÖVE2D（11.4 以上）を入れる
* **Ubuntu / Debian / Mint:** `sudo apt update && sudo apt install love`
* **Arch / Manjaro:** `sudo pacman -S love`
* **Fedora:** `sudo dnf install love`
* **Windows / macOS:** [love2d.org](https://love2d.org/) からダウンロード。

### 2. `.love` ファイルをダウンロード（またはリポジトリをクローン）
* **いちばん簡単な方法：** [Releases ページ](https://github.com/ayanicodemos/planet-x3-love2d/releases) から `planet-x3-love2d.love` をダウンロードして `love planet-x3-love2d.love` で起動します。初回起動時に `assets/` フォルダが自動作成され、`O` キーでそのままフォルダを開けます！
* **ソースから動かす場合：**
  ```bash
  git clone https://github.com/ayanicodemos/planet-x3-love2d.git
  cd planet-x3-love2d
  ```
  *（`./build_love.sh` でいつでも自分で `.love` をビルドできます。）*

### 3. Planet X3 のデータファイルをコピー
お持ちの `PX3` フォルダを指定してスクリプトを実行します：
```bash
chmod +x setup_assets.sh
./setup_assets.sh "/path/to/your/Planet X3/PX3"
```
*（手動でコピーしたい場合は [`assets/README.md`](assets/README.md) に一覧があります。）*

### 4. 起動！
```bash
love .
```

---

## 操作メモ

| やりたいこと | 操作 |
|---|---|
| カメラ移動 (Modern) / ユニット移動 (Classic) | 矢印キー（Modern では画面端・中ドラッグ・ミニマップも対応） |
| Modern / Classic 操作モード切替 | `GAME SETTINGS...` または `ESC` メニューの `CTRL` |
| 選択 / 範囲選択 / コマンドを押す | 左クリック・ドラッグ または `Enter` |
| 部隊移動 / 敵を攻撃 / キャンセル | 右クリック |
| カメラを動かす | 画面端スクロール / 中ドラッグ / ミニマップ |
| カメラ中央戻し / ミニマップ切替 | `C` / `N` |
| ズーム（ダイナミック時） | マウスホイール |
| ユニット切替 | `Tab` / `+` / `-` |
| 建物切替 | `PgDn` (`]`) / `PgUp` (`[`) |
| ショートカット | `Shift + 0〜9` で登録、`0〜9` で移動 |
| 攻撃 | `Space`（自動）または `M`（手動） |
| ビルダー | `B` 建設、`Z` 整地、`P` 拾う、`D` 置く、`W` 壁、`V` 橋 |
| ミサイルサイロ | `B` 製造、右クリック（または `X`/`Y`）で照準、`L` 発射 |
| 作業中止 | `A` |
| カラーモード切替 / CRT スキャンライン | `F2` / `F3` |
| ポーズ / 設定 | `ESC` |
| フルスクリーン | `F11` |

*小ネタ：タイトル画面で `0`〜`9` キーを押すとジュークボックスになります。*

---

## 中身が気になる人向け

27,000 行の 8086 アセンブリがどう Lua になったかは [`ARCHITECTURE.md`](ARCHITECTURE.md)（英語）にまとめてあります。

## クレジット・ライセンス

* オリジナル版＆`px3_ose` エンジン：David Murray (8-Bit Productions LLC), Jim Leonard, Alex Semenov (shiru8bit), Benedikt Freisen ほかコントリビューター — [github.com/planet-x3/px3_ose](https://github.com/planet-x3/px3_ose)
* ZX7 圧縮：Einar Saukas
* ライセンス：**GPL v2 以降**（[`COPYING`](COPYING)）
