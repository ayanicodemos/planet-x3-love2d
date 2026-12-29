# Planet X3 (LÖVE2D 移植版)

<p align="center">
  <a href="README.md">English</a> | <a href="README.pt-BR.md">Português (BR)</a> | <strong>日本語</strong>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="LinuxのLÖVE2Dで動くPlanet X3" width="760">
</p>

*The 8-Bit Guy* こと David Murray 氏のレトロな MS-DOS 向け RTS **Planet X3** を、DOSBox の設定に悩まされずに Linux・Windows・macOS の普通のウィンドウで遊びたくて作った移植版です。

オープンソースの 8086 アセンブリ版エンジン（[`px3_ose`](https://github.com/planet-x3/px3_ose)）を **[LÖVE (Love2D)](https://love2d.org/)** 向けに書き直しました。オリジナルのデータファイルをそのまま読み込み、90年代っぽいドット絵と AdLib / Tandy / PC スピーカー音源をソフトウェア上で再現します。

> **データファイルについて：** このリポジトリには製品版 *Planet X3* の画像・マップ・音楽は**入っていません**（エンジン本体のみです）。お持ちのゲームフォルダからファイルをコピーして使ってください。パニックにならなくても大丈夫、下のスクリプトで 30 秒くらいで終わります。

---

## できること

* **広い画面でプレイ（可変ワイド対応）：** ウィンドウを広げたり `F11` でフルスクリーンにすると、マップの表示領域も一緒に広がります（ターディスみたいに中が広い感じです）。マウスホイールで 1×〜4× のズーム切替ができ、`ESC` メニューから昔ながらの `320×200` クラシック表示に戻すこともできます。
* **ちゃんと使えるマウス操作：** 左クリックで選択＆コマンド実行、右クリックで移動・攻撃・キャンセル、中ドラッグでカメラ移動。ゲームの雰囲気に合うドット絵カーソルと照準も描きました。
* **9 種類のレトロカラーモード：** いつでも `F2` キー（またはメニュー）で VGA 256、EGA 16、CGA コンポジット、CGA シアン/マゼンタ、CGA 赤/緑/黄、Hercules グリーン（気分はマトリックス）、アンバー CRT、CGA モノクロ、グレースケールを切り替えられます。
* **音源をその場で切替：** メニューから **Win95 Sound**（Sound Blaster 16 / OPL3 風ステレオ FM）、**MSX Sound**（MoonSound / OPL4 風リバーブ＆ハーモニック強調）、**AdLib (OPL2)**、**Tandy (SN76489)**、**PC スピーカー** をリアルタイムで聴き比べできます。
* **全 14 マップ＆3 気候対応：** 草原・雪原・砂漠、マップ反転、ボーナス収録の *Six Islands* も遊べます。
* **DOS 版互換セーブ：** 本家と同じ `SAVEGAME.DAT` 形式でセーブ・ロードできます。

---

## 動かし方

### 1. LÖVE2D（11.4 以上）を入れる
* **Ubuntu / Debian / Mint:** `sudo apt update && sudo apt install love`
* **Arch / Manjaro:** `sudo pacman -S love`
* **Fedora:** `sudo dnf install love`
* **Windows / macOS:** [love2d.org](https://love2d.org/) からダウンロード。

### 2. クローンする
```bash
git clone https://github.com/ayanicodemos/planet-x3-love2d.git
cd planet-x3-love2d
```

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
| 移動 / カーソル移動 | 矢印キー |
| 選択 / コマンドを押す | 左クリック または `Enter` |
| 移動指示 / 敵を攻撃 / キャンセル | 右クリック |
| カメラを動かす | 中ボタンドラッグ |
| ズーム（ダイナミック時） | マウスホイール |
| ユニット切替 | `Tab` / `+` / `-` |
| 建物切替 | `PgDn` (`]`) / `PgUp` (`[`) |
| ショートカット | `Shift + 0〜9` で登録、`0〜9` で移動 |
| 攻撃 | `Space`（自動）または `M`（手動） |
| ビルダー | `B` 建設、`Z` 整地、`P` 拾う、`D` 置く、`W` 壁、`V` 橋 |
| ミサイルサイロ | `B` 製造、右クリック（または `X`/`Y`）で照準、`L` 発射 |
| 作業中止 | `A` |
| カラーモード切替 | `F2` |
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
