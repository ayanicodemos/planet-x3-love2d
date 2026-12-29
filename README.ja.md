# Planet X3 — LÖVE2D 移植版

<p align="center">
  <a href="README.md">English</a> | <a href="README.pt-BR.md">Português (BR)</a> | <strong>日本語</strong>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="Linux上のLÖVE2Dで動作するPlanet X3" width="760">
</p>

David Murray（*The 8-Bit Guy*）氏が制作したクラシックな MS-DOS 向けリアルタイムストラテジーゲーム **Planet X3** を、DOSBox なしで **Linux・Windows・macOS** のウィンドウ上でそのまま遊べるようにした移植版です！

オープンソース版エンジン（[`px3_ose`](https://github.com/planet-x3/px3_ose)）をベースに **[LÖVE (Love2D)](https://love2d.org/)** へ書き直しており、オリジナルのデータファイルを直接読み込みます。1990年代のくっきりした VGA ドット絵はもちろん、懐かしの **AdLib (OPL2)** FM 音源サウンドトラックもリアルタイムで再生できます。

> **ゲームデータについて：** オリジナルのオープンソースエンジンと同様に、このリポジトリには**ゲームエンジン本体のみ**が含まれています。製品版 *Planet X3* のグラフィック・マップ・音楽ファイルは含まれていません。ご自身でお持ちの *Planet X3* からファイルをコピーしてご利用ください（1分ほどで完了します）。

---

## 主な特徴

- **可変ワイド画面プレイフィールド** — ウィンドウサイズ変更や `F11` フルスクリーンに合わせてマップの表示範囲が自動で広がります！**マウスホイール**で 1×〜4× のズーム切替、`ESC` メニューで**ダイナミック／クラシック 320×200**の切替も可能です。
- **RTS 風マウス操作＆ドット絵カーソル** — 左クリックで選択・コマンド実行、右クリックで移動・攻撃・キャンセル、中ドラッグでカメラ移動。ゲームに合わせた VGA ドット絵の矢印＆照準カーソル付きです。
- **9 種類のレトロカラーモード** — `F2` キーまたはメニューからいつでも **VGA 256**・**EGA 16**・**CGA コンポジット**・**CGA シアン/マゼンタ**・**CGA 赤/緑/黄**・**Hercules グリーン**・**アンバー CRT**・**CGA モノクロ**・**グレースケール** を切り替えられます。
- **メニュー内で音源をリアルタイム切替** — **AdLib (OPL2 FM)**・**Tandy (SN76489 PSG)**・**PC スピーカー**をメニューからその場で切り替えられます。
- **全マップ＆気候テーマ対応** — ボーナス収録の *Six Islands* を含む全 14 マップ、草原・雪原・砂漠の 3 気候、左右・上下反転機能が使えます。
- **オリジナル準拠のゲームプレイ** — 拠点建設、資源採取、ユニット生産、レーダースキャン、核ミサイル発射、敵勢力 Protoids との戦闘まで遊べます。
- **キーボード＋マウス操作** — MS-DOS 版のショートカットキーに加え、メニューやマップのクリック操作にも対応しています。
- **セーブデータ互換** — オリジナルと同じ `SAVEGAME.DAT` 形式でセーブ・ロードできます。

---

## 遊び方（かんたん 4 ステップ）

### 1. LÖVE2D をインストール
[LÖVE](https://love2d.org/)（バージョン 11.4 以上）をインストールします：

- **Ubuntu / Debian / Linux Mint:**
  ```bash
  sudo apt update && sudo apt install love
  ```
- **Arch Linux / Manjaro:**
  ```bash
  sudo pacman -S love
  ```
- **Fedora:**
  ```bash
  sudo dnf install love
  ```
- **Windows / macOS:** [love2d.org](https://love2d.org/) からインストーラーをダウンロードしてください。

### 2. このリポジトリをダウンロード
```bash
git clone https://github.com/ayanicodemos/planet-x3-love2d.git
cd planet-x3-love2d
```

### 3. Planet X3 のデータファイルをコピー
お持ちの *Planet X3* フォルダを指定して、付属スクリプトを実行します：
```bash
chmod +x setup_assets.sh
./setup_assets.sh "/path/to/your/Planet X3/PX3"
```
*（手動でコピーしたい場合は [`assets/README.md`](assets/README.md) のファイル一覧をご覧ください。）*

### 4. ゲームを起動！
```bash
love .
```

---

## かんたん操作ガイド

| 操作 | 方法 |
|---|---|
| **ユニット移動 / カーソル移動** | 矢印キー（またはマップをクリック） |
| **ユニット選択 / 移動指示** | `Enter`（または左クリック） |
| **ユニットの切り替え** | `Tab` / `+` / `-` |
| **建物の切り替え** | `PgDn` (`]`) / `PgUp` (`[`) |
| **ショートカット登録・呼出** | `Shift + 0〜9` で登録、`0〜9` で移動 |
| **攻撃** | `Space`（自動攻撃）または `M`（手動照準） |
| **ビルダーの操作** | `B` 建設、`Z` 整地、`P` 拾う、`D` 置く、`W` 壁、`V` 橋 |
| **工場・司令部での生産** | 建物を選び、右下メニューに表示されたキーを押す |
| **レーダースキャン** | レーダー基地を選び、`M` / `H` / `T` / `O` を押す |
| **ミサイルサイロ** | `B` ミサイル製造、`X`/`Y`（+`Shift`）座標指定、`L` 発射 |
| **作業の中止** | `A` |
| **ポーズ / セーブ / 設定メニュー** | `ESC` |
| **レトロカラーモード切替** | `F2`（またはメニューの `COLOR`） |
| **フルスクリーン切替** | `F11` |

*豆知識：タイトル画面で `0`〜`9` キーを押すと、ジュークボックスとして好きな曲を聴けます！*

---

## 技術的な仕組みについて

8086 MS-DOS アセンブリで書かれたエンジンをどのように Lua / LÖVE2D へ移植したのか興味がある方は、[`ARCHITECTURE.md`](ARCHITECTURE.md)（英語）をご覧ください。

---

## クレジット・ライセンス

- **オリジナルゲーム＆オープンソースエンジン（`px3_ose`）：** David Murray (8-Bit Productions LLC), Jim Leonard, Alex Semenov (shiru8bit), Benedikt Freisen ほかコントリビューターの皆様 — [github.com/planet-x3/px3_ose](https://github.com/planet-x3/px3_ose)
- **ZX7 圧縮形式：** Einar Saukas
- **ライセンス：** GNU General Public License v2.0 以降（[`COPYING`](COPYING)）
