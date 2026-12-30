<div dir="rtl">

# Planet X3 (גרסת LÖVE2D)

<p align="center" dir="ltr">
  <a href="README.md">English</a> | <a href="README.pt-BR.md">Português (BR)</a> | <a href="README.ja.md">日本語</a> | <strong>עברית</strong>
</p>

<p align="center">
  <img src="docs/screenshot.png" alt="מסך הפתיחה של Planet X3 בלינוקס עם LÖVE2D" width="100%">
</p>

<p align="center">
  <img src="docs/gameplay.png" alt="משחקיות במסך רחב של Planet X3 עם ערפל קרב וסמלי פקודות בפיקסל ארט" width="100%">
</p>

רציתם פעם לשחק ב-**Planet X3** (משחק האסטרטגיה הקלאסי ל-MS-DOS של דייוויד מארי / *The 8-Bit Guy*) בחלון רגיל ב-Linux, Windows או macOS בלי להתעסק בהגדרות של DOSBox? בדיוק בשביל זה הפרויקט הזה קיים.

זהו פורט של מנוע הקוד הפתוח באסמבלי 8086 ([`px3_ose`](https://github.com/planet-x3/px3_ose)) שנכתב מחדש עבור **[LÖVE (Love2D)](https://love2d.org/)**. הוא קורא את קבצי המשחק המקוריים ישירות מהדיסק, שומר על פיקסל ארט VGA חד משנות ה-90, ואף מדמה בזמן אמת את שבבי הקול AdLib, Tandy ו-PC Speaker.

> **הערה חשובה לגבי זכויות יוצרים:** במאגר זה **אין** גרפיקה, מפות או מוזיקה מהגרסה המסחרית של Planet X3. בדיוק כמו `px3_ose`, זהו המנוע בלבד. עליכם להעתיק את הקבצים מהעותק שלכם של המשחק (לוקח כ-30 שניות עם הסקריפט למטה).

---

## מה חדש ומה יש כאן

<p align="center">
  <img src="docs/gameplay-snow.png" alt="מפת שלג ב-Planet X3 עם ערפל קרב, מטוס קרב וסרגל פקודות 4x2 בפיקסל ארט" width="100%">
</p>

* **4 שפות מובנות כולל עברית מלאה (RTL):** החלפה מיידית מהדגלים בפינה הימנית העליונה או מההגדרות בין **אנגלית**, **פורטוגזית**, **יפנית** ו**עברית** — כולל ממשק מימין לשמאל, מדריך שדה מאויר עם ספרייטים אמיתיים מהמשחק, וגופני פיקסל ארט לתצוגת המשחק!
* **מפה דינמית ומצלמת RTS חופשית:** שנו את גודל החלון או לחצו `F11` למסך מלא והמפה מתרחבת למלא את כל המסך. גלילה מקצוות המסך, גרירה בכפתור האמצעי, או לחיצה על המינימפה החיה (`N` להצגה/הסתרה, `C` למרכוז). גלגלת העכבר שולטת בזום (`1x–4x`), ותמיד אפשר לחזור לתצוגה הקלאסית `320×200`.
* **שליטת עכבר מודרנית, סרגל סמלים ואיסוף אוטומטי:** לחיצה שמאלית או גרירת תיבה בוחרת יחידות; לחיצה ימנית מזיזה, תוקפת אויבים אוטומטית, שולחת בנאים לאיסוף מינרלים אוטומטי (כולל שבירת סלעים גדולים בדחפור אוטומטית!) ומגדירה נקודות כינוס.
* **מרובה משתתפים 2–4 שחקנים (רשת מקומית ואינטרנט) + פרוטואידים לשחקן:** מצבי **PvP חופשי**, **2v2** ו**שיתוף פעולה**, אפשרות לשחק כ**בני אדם או פרוטואידים**, גילוי אוטומטי ברשת מקומית ומשחק אונליין עם קוד חדר בן 6 ספרות (כולל שרת ממסר חינמי ב-Cloudflare Workers).
* **תפריטי HD, מדריך שדה מאויר ובורר מפות חזותי:** תפריטים חדים ברזולוציה מלאה (כולל תפריט `ESC` במהלך המשחק), תצוגה טקטית חיה של כל 14 המפות, ומדריך שדה מובנה עם הספרייטים האמיתיים של המבנים, היחידות והמשאבים.
* **9 מצבי צבע רטרו + 5 מצבי שמע:** `F2` להחלפת פלטה (VGA, EGA, CGA, ירוק Hercules, ענבר ועוד), `F3` לקווי סריקה, ו-5 מצבי שמע (**Win95 Sound**, **MSX Sound**, **AdLib**, **Tandy**, **PC Speaker**).
* **ערפל קרב, מטוסי קרב ותורי ייצור:** ערפל קרב אופציונלי, מטוסי קרב ממפעלים יבשתיים, תורי ייצור של עד 5 יחידות, ומהירות משחק `1x / 1.5x / 2x` (`F4`).
* **שמירות תואמות DOS:** שימוש באותו פורמט `SAVEGAME.DAT` של המשחק המקורי.

---

## איך מריצים

### 1. התקינו LÖVE2D (11.4+)
* **Ubuntu / Debian / Mint:** `sudo apt update && sudo apt install love`
* **Arch / Manjaro:** `sudo pacman -S love`
* **Fedora:** `sudo dnf install love`
* **Windows / macOS:** הורידו מ-[love2d.org](https://love2d.org/).

### 2. הורידו את חבילת ה-`.love` (או שכפלו את המאגר)
* **הדרך הקלה ביותר:** הורידו את `planet-x3-love2d.love` מעמוד ה-[Releases](https://github.com/ayanicodemos/planet-x3-love2d/releases) והריצו `love planet-x3-love2d.love`.
* **מקוד המקור:**
</div>

```bash
git clone https://github.com/ayanicodemos/planet-x3-love2d.git
cd planet-x3-love2d
```

<div dir="rtl">

### 3. העתיקו את קבצי Planet X3 שלכם
</div>

```bash
chmod +x setup_assets.sh
./setup_assets.sh "/path/to/your/Planet X3/PX3"
```

<div dir="rtl">

### 4. שחקו!
</div>

```bash
love .
```

<div dir="rtl">

---

## קרדיטים ורישיון

* המשחק המקורי ומנוע `px3_ose` מאת David Murray (8-Bit Productions LLC), Jim Leonard, Alex Semenov (shiru8bit), Benedikt Freisen ותורמים: [github.com/planet-x3/px3_ose](https://github.com/planet-x3/px3_ose).
* דחיסת ZX7 מאת Einar Saukas.
* רישיון **GPL v2 ומעלה** (ראו [`COPYING`](COPYING)).

</div>
