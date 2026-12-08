# Mac Thermal Monitor

<a href="https://github.com/razmazlih/mac-thermal-monitor/releases/latest/download/Mac-Thermal-Monitor-universal.zip"><img src="docs/download-mac.png" width="280" alt="הורדה למק — Mac Thermal Monitor"></a>

**למק עם Intel או Apple Silicon · macOS Monterey 12 ומעלה**

## התקנה ופתיחה ראשונה

1. לחצו על **הורדה למק**.
2. ב־Finder פתחו את **הורדות** ולחצו פעמיים על `Mac-Thermal-Monitor-universal.zip`. אם כבר מופיעה שם האפליקציה, עברו לשלב 3.
3. גררו את **Mac Thermal Monitor** לתיקיית **יישומים (Applications)** ולחצו עליה פעמיים משם.

**האפליקציה נפתחה?** לחצו על סמל החום בשורת התפריטים למעלה. כשהחום תקין מופיע סימן ✓ ירוק.

<a name="install-help"></a>
### אם מופיעה ההודעה ״Apple cannot check it for malicious software״

זו הודעת אבטחה של macOS בפתיחה הראשונה. לגרסה הזו אין אישור נוטריוני של Apple. המשיכו רק אם הורדתם את קובץ ה־ZIP מהריפו הזה או קיבלתם אותו ישירות ממי שאתם סומכים עליו.

1. לחצו **OK** בהודעה.
2. פתחו את מסך האבטחה לפי גרסת המק שלכם.
   - **macOS 12 Monterey** — **System Preferences → Security & Privacy → General** (העדפות המערכת ← אבטחה ופרטיות ← כללי).
   - **macOS 13 ומעלה** — **System Settings → Privacy & Security** (הגדרות המערכת ← פרטיות ואבטחה). גללו אל **Security**.
3. ליד **Mac Thermal Monitor**, לחצו **Open Anyway** (פתיחה בכל זאת). בחלון שיופיע לחצו **Open** (פתיחה) ואשרו אם המק מבקש סיסמה.

**אין כפתור Open Anyway?** נסו לפתוח שוב את האפליקציה מתוך **יישומים**, סגרו את ההודעה וחזרו מיד למסך האבטחה. [ההנחיות של Apple](https://support.apple.com/en-us/102445)

[דף הגרסה האחרונה](https://github.com/razmazlih/mac-thermal-monitor/releases/latest) · [פתרונות לבעיות התקנה נוספות](#more-install-help)

## מה רואים באפליקציה

לחצו על סמל החום בשורת התפריטים כדי לראות את מצב המק במבט אחד.

<img src="docs/thermal-dashboard.png" width="350" alt="חלונית Mac Thermal Monitor במצב בהיר"> <img src="docs/thermal-dashboard-dark.png" width="350" alt="חלונית Mac Thermal Monitor במצב כהה">

*תצוגות הדגמה במצב בהיר וכהה עם נתוני דוגמה.*

| מדד | מה רואים |
| --- | --- |
| **חום המחשב** | טמפרטורת המעבד ב־°C מחיישן פנימי. הנקודה נעה ברצף על קשת של 10–130°C. גוני הקשת נשארים גלויים לאורך כל הסולם. תגית נפרדת מציגה את דרגת העומס התרמי של macOS. לחצו על אחת מארבע הדרגות כדי לראות מה Apple ממליצה באותו מצב. |
| **שימוש בזיכרון** | אחוז ה־RAM בשימוש ולצידו הכמות המשוערת ב־GB מתוך הקיבולת הפיזית של המק. |
| **מה קורה עכשיו** | עד שני עדכונים על מצב חום שדורש תשומת לב, לחץ זיכרון לפי macOS, עומס מעבד גבוה שנמשך על פני שתי דגימות או שינוי משמעותי בשימוש ב־RAM בזמן שהחלונית פתוחה. |

החלונית עוקבת אחר מצב התצוגה הבהיר או הכהה של המק. מחווני הטמפרטורה והזיכרון נעים בעדינות כשהערכים משתנים. התנועה מכבדת את ההגדרה ״הפחתת תנועה״ של macOS. [הנחיות Apple לכל דרגה](https://developer.apple.com/library/archive/documentation/Performance/Conceptual/power_efficiency_guidelines_osx/RespondToThermalStateChanges.html) · [דרגות החום של macOS](https://developer.apple.com/documentation/foundation/processinfo/thermalstate-swift.enum) · [המלצות Apple לשימוש ב־MacBook](https://support.apple.com/en-us/102336)

### התראות והפעלה אוטומטית

לחצו על גלגל השיניים בחלונית כדי לפתוח את **הגדרות**.

- **קבלת התראות** דורשת אישור פעם אחת ב־macOS. לאחר האישור, חום קריטי שולח התראה מיד. בחום גבוה ההתראה נשלחת אחרי פרק הזמן שבחרתם ב־**התראה בחום גבוה אחרי**. ברירת המחדל היא חמש דקות.
- **פתיחה בכניסה למערכת** זמינה בחלון ההגדרות של האפליקציה מ־macOS 13. ב־macOS 12 מוסיפים את **Mac Thermal Monitor** דרך **העדפות המערכת ← משתמשים וקבוצות ← פריטי התחברות ← +**.
- לסגירת האפליקציה, פתחו את חלונית המדדים ובחרו **יציאה** בתחתית.

[צילום מסך של חלון ההגדרות](docs/thermal-settings.png)

<a name="more-install-help"></a>
## פתרונות לבעיות התקנה נוספות

- **GitHub מבקש להתחבר או מציג 404.** פתחו את דף הגרסה ובדקו שקובץ ה־ZIP מופיע תחת **Assets**.
- **כבר מותקנת גרסה קודמת.** בחרו **יציאה** בחלונית. גררו את האפליקציה החדשה לאותה תיקייה שבה נמצאת הישנה ובחרו **החלף**.
- **האפליקציה פתוחה, אבל אין חלון.** לחצו על סמל החום בשורת התפריטים למעלה.
- **מופיעים שני סמלים.** בחרו **יציאה** בשתי החלוניות. הסירו עותקים שהשארתם ב־**הורדות** או בתיקיית הבנייה, ואז פתחו שוב את העותק שב־**יישומים**.
- **לא בטוחים איזו גרסת macOS מותקנת.** בתפריט  בחרו **אודות Mac זה**. אפשר להתקין מ־macOS Monterey 12. [בדיקת הגרסה ותאימות המק](https://support.apple.com/en-us/109033)

## איך המדידה עובדת

- **טמפרטורת המעבד** נדגמת כל כשתי שניות כשהחלונית פתוחה, מחיישני AppleSMC שהאפליקציה מזהה. כשיש כמה חיישני מעבד מזוהים מוצגת הקריאה הגבוהה מביניהם. הזמינות תלויה בדגם ובחיישנים שלו. המספרים על הקשת הם מעלות צלזיוס. הצבעים ממחישים את ההתקדמות בסולם. Apple מדווחת על דרגת עומס תרמי דרך macOS בנפרד, בלי לפרסם ספי מעבר במעלות. בדגמים שבהם אין קריאה מזוהה מופיע קו במקום מספר, ודרגת העומס התרמי עדיין מוצגת.
- **העומס התרמי** נקרא מ־macOS בפתיחת החלונית ובכל שינוי שהמערכת מדווחת עליו. בדיקת הרקע מתבצעת פעם בחמש דקות כשהחום תקין ופעם בדקה בשאר המצבים. המד משקף את העומס התרמי כפי שהמק מעריך אותו. הטווח 10–35°C בהמלצות של Apple ל־MacBook מתייחס לטמפרטורת הסביבה.
- **זיכרון** נמדד בפתיחת החלונית ובכל כשתי שניות כל עוד היא פתוחה. השימוש המשוער כולל דפי זיכרון פרטיים שאינם ניתנים לפינוי מיידי, זיכרון קבוע בזיכרון הפיזי והשטח שהזיכרון הדחוס תופס בפועל. מטמון קבצים ו־Swap בכונן אינם נספרים. ערכי GB מוצגים ביחידות של 1,073,741,824 בתים.
- **עדכונים חיים** מציגים ירידה בעומס התרמי במשך דקה מרגע הזיהוי. מגמת הזיכרון מבוססת על עד דקה של דגימות רצופות בחלונית, ומתאפסת כשיש פער בדגימה.
- **התראות** נשלחות לכל היותר פעם אחת לכל דרגה גבוהה או קריטית בכל אירוע חום רציף.
- **פרטיות** נשמרת באמצעות מדידה מקומית במק. אחרי ההורדה אפשר להשתמש באפליקציה גם בלי חיבור לרשת או התחברות לחשבון.

## בנייה ובדיקות מקוד המקור

נדרשים Swift 5.9 ומעלה ו־macOS SDK. הורידו **Source code (zip)** מדף הגרסה וחלצו, או שכפלו את הריפו באמצעות Git.

```sh
git clone https://github.com/razmazlih/mac-thermal-monitor.git
cd mac-thermal-monitor
```

מתוך תיקיית קוד המקור, הריצו את הבדיקות ובנו את האפליקציה.

```sh
swift test
./scripts/build-app.sh
```

חבילת הבנייה נמצאת ב־`dist/Mac Thermal Monitor.app` וכוללת את שתי הארכיטקטורות `arm64` ו־`x86_64` בחתימת ad hoc.

### הדמיית דרגות חום

```sh
./scripts/build-app.sh debug
open -n "dist/debug/Mac Thermal Monitor.app" --args --simulate-thermal serious
```

אפשר להחליף את `serious` ב־`nominal`, `fair` או `critical`. במצב הדמיה האפליקציה משביתה התראות ופתיחה בכניסה למערכת. בסיום בחרו **יציאה** מחלונית גרסת הבדיקה.

### מפת קבצים

| קובץ | אחריות |
| --- | --- |
| `MacThermalMonitorApp.swift`, `DashboardView.swift`, `DashboardPalette.swift` | סמל שורת התפריטים, חלונית המדדים וצבעים למצב בהיר וכהה |
| `ThermalGauge.swift`, `TemperatureScale.swift`, `ThermalAdvice.swift` | מד טמפרטורה רציף, הנפשת המחוון והמלצות Apple |
| `CPUTemperatureSensor.swift` | קריאת טמפרטורה מחיישני המעבד |
| `MontereyMenuController.swift` | סמל שורת התפריטים ופתיחת החלונית ב־macOS 12 |
| `MonitorSettings.swift` | הגדרות, התראות ופתיחה בכניסה למערכת |
| `MenuVisibility.swift`, `DashboardModel.swift`, `MonitorTimer.swift` | זיהוי פתיחת החלונית ותזמון דגימת המדדים |
| `ThermalMonitoring.swift` | מצבי חום, מדידת חום ותזמון התראות |
| `MemoryUsage.swift`, `MemoryPressure.swift`, `MemoryTrend.swift` | מדידת שימוש ב־RAM, לחץ זיכרון ומגמה קצרת טווח |
| `ProcessorLoad.swift`, `LiveActivityView.swift` | מדידת עומס מעבד ובחירת העדכונים החיים |
| `Packaging/AppIcon.png`, `Packaging/Info.plist`, `scripts/build-app.sh` | אייקון האפליקציה, אריזה וחתימה מקומית |

קובצי Swift של האפליקציה נמצאים ב־[Sources/MacThermalMonitor](Sources/MacThermalMonitor), והבדיקות ב־[Tests/MacThermalMonitorTests](Tests/MacThermalMonitorTests).
