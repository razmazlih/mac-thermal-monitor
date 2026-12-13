# Mac Thermal Monitor

<a href="https://github.com/razmazlih/mac-thermal-monitor/releases/latest/download/Mac-Thermal-Monitor-universal.zip"><img src="docs/download-mac.png" width="280" alt="הורדה למק — Mac Thermal Monitor"></a>

**למק עם Intel או Apple Silicon · macOS Monterey 12 ומעלה**

[הורדה ל־Windows (מתקין x64)](https://github.com/razmazlih/mac-thermal-monitor/releases/download/windows-v1.0.1/ThermalMonitor-Windows-x64-Setup.exe) · [הוראות התקנה ל־Windows](#windows-install)

## עדכונים אוטומטיים במק

גרסאות עד 1.5.4 דורשות [הורדה חד־פעמית](https://github.com/razmazlih/mac-thermal-monitor/releases/latest/download/Mac-Thermal-Monitor-universal.zip) והחלפת האפליקציה בתיקיית היישומים. החל מ־1.6, כשהאפליקציה פועלת, Sparkle בודק ב־GitHub בערך כל ארבע שעות ומוריד עדכונים חתומים. ההתקנה עשויה להמתין לסגירת האפליקציה. בהגדרות ניתן לכבות את העדכונים האוטומטיים, לבדוק ידנית ולראות את הגרסה ואת [היסטוריית השיפורים](https://github.com/razmazlih/mac-thermal-monitor/releases). מדידות החום והזיכרון נשארות על המק. בדיקת עדכון דורשת חיבור לרשת.

כל דחיפה ל־main מפעילה את [תהליך ההפצה למק](.github/workflows/mac.yml). אחרי בדיקות ובנייה אוניברסלית, [סקריפט האריזה](scripts/package-update.sh) חותם על הארכיון ועל appcast.xml במפתח Ed25519 ייעודי מסוד Actions בשם `SPARKLE_PRIVATE_KEY`. [בדיקת החתימה](scripts/verify-update.swift) משתמשת במפתח הציבורי שבאפליקציה. יש לשמור את המפתח הפרטי מחוץ לריפו ולשמור על תאימות למפתח בגרסאות שכבר הותקנו. חתימת העדכון נפרדת מאישור Apple. כתובת העדכונים מסתמכת על כך שרק גרסת מק מסומנת Latest. גרסת Windows מופצת בנפרד.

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

<a name="windows-install"></a>
## התקנה ב־Windows

1. הורידו את `ThermalMonitor-Windows-x64-Setup.exe` מ־GitHub. המתקין מיועד ל־Windows 11 ול־Windows 10 22H2 במחשב 64 ביט. בדיקת ההתקנה האוטומטית רצה על Windows x64.
2. סגרו עותק פתוח של **Thermal Monitor** דרך **יציאה** ליד השעון, ואז פתחו את קובץ ההתקנה. המתקין פועל בחשבון שלכם וכולל את סביבת הריצה של ‎.NET.
3. בסיום פתחו את **Thermal Monitor** מתפריט **התחל**. אחר כך אפשר להציג את החלונית דרך סמל החום ליד השעון. אם הסמל מוסתר, חפשו אותו מתחת לחץ **^**.
4. דרך גלגל השיניים אפשר להפעיל התראות, לבחור את ההשהיה להתראה על חום גבוה, או להפעיל פתיחה אוטומטית בכניסה. להסרה, חפשו את האפליקציה ב־**הגדרות → אפליקציות**.

המתקין מגיע ללא חתימת Authenticode. אם SmartScreen מציג אזהרה, בדקו שהקובץ הגיע מדף הגרסה בריפו. אפשר להשוות את הפלט של `Get-FileHash .\ThermalMonitor-Windows-x64-Setup.exe -Algorithm SHA256` לקובץ ה־`.sha256` המצורף. [דף גרסת Windows](https://github.com/razmazlih/mac-thermal-monitor/releases/tag/windows-v1.0.1)

### ניטור ב־Windows

<img src="docs/windows-dashboard.png" width="350" alt="חלונית Thermal Monitor ב־Windows במצב בהיר"> <img src="docs/windows-dashboard-dark.png" width="350" alt="חלונית Thermal Monitor ב־Windows במצב כהה">

*צילומי החלונית מ־Windows עם נתוני הדגמה.* [צילום מסך של חלון ההגדרות](docs/windows-settings.png)

- במרכז הקשת מופיע חציון הטמפרטורה מחמש הדגימות האחרונות שנאספו כשהחלונית פתוחה. כשאין קריאה זמינה, מופיע קו במקום מספר. הטווח המסומן מתעדכן לפי החציון. תגית מצב החום וההמלצה מתעדכנות אוטומטית לפי מצב החום שזוהה. מד הזיכרון, עומס המעבד והעדכונים החיים נדגמים מקומית.
- כאשר זמין חיישן מעבד ישיר, מצב החום מבוסס על ספי 65°, 80° ו־105°C. במחשבים שמדווחים טמפרטורת אזור תרמי דרך Windows, החלונית מזהה את מקור הקריאה. אזור תרמי יכול לייצג רכיב אחר במחשב ולכן הקריאה שלו לא מפעילה את ספי המעבד. אפשר לקבל מצב חום גבוה גם כש־Windows מדווח על האטה עקב חום.
- אם Windows והחומרה אינם מספקים קריאת חום, מד החום מציג שאין נתון ושאר המדדים ממשיכים להתעדכן. גישה ישירה לחיישני מעבד מסוימים תלויה בדרייבר [PawnIO](https://pawnio.eu/) שהותקן בנפרד ובהרשאת הגישה אליו. מתקין Thermal Monitor לא מתקין את הדרייבר ולא מבקש הרשאות מנהל. אם התקנתם את PawnIO בנפרד, צאו מהאפליקציה ופתחו אותה מחדש כדי לזהות אותו.
- אחוז עומס המעבד מוצג בכרטיס ״מה קורה עכשיו״ גם כשאין קריאת חום. מצב לחץ הזיכרון מוצג לפי נתוני Windows.
- החלונית בעברית ומתאימה את עצמה למצב בהיר או כהה של Windows. מדדי החלונית מתרעננים כל כשתי שניות. ברקע מצב החום נבדק כל 30 שניות, והתראה קריטית נשלחת ברגע שהמדידה מזהה אותה. הצגת ההתראות כפופה להגדרות Windows.

### בנייה ובדיקות מקוד המקור ב־Windows

התקינו [‎.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0), ‏[PowerShell 7](https://learn.microsoft.com/powershell/scripting/install/installing-powershell-on-windows) ו־[Inno Setup 6.3 ומעלה](https://jrsoftware.org/isdl.php). מתיקיית הריפו הריצו:

```powershell
pwsh -File windows/installer/build.ps1
```

המתקין וקובץ ה־SHA-256 נמצאים ב־`dist/windows/`. על סביבת Windows נקייה אפשר להריץ `pwsh -File windows/installer/smoke.ps1` כדי להתקין, לבדוק את החלונית ומדדי המערכת, ולהסיר את ההתקנה. ה־[workflow של Windows](.github/workflows/windows.yml) מריץ את אותה בדיקה ב־GitHub Actions.

| קובץ | אחריות |
| --- | --- |
| [DashboardForm.cs](windows/ThermalMonitor/DashboardForm.cs) | החלונית, הקשת, הזיכרון ועדכוני המצב |
| [WindowsMetrics.cs](windows/ThermalMonitor/WindowsMetrics.cs), [MetricsRules.cs](windows/ThermalMonitor/MetricsRules.cs) | מדדי מערכת, חציון ומגמות |
| [MonitorApplication.cs](windows/ThermalMonitor/MonitorApplication.cs), [SettingsForm.cs](windows/ThermalMonitor/SettingsForm.cs) | סמל ליד השעון, תזמון, התראות והגדרות |
| [WindowsSmokeTest.cs](windows/ThermalMonitor/WindowsSmokeTest.cs), [installer](windows/installer) | בדיקת האפליקציה ואריזת המתקין |

## מה רואים באפליקציה ב־macOS

לחצו על סמל החום בשורת התפריטים כדי לראות את מצב המק במבט אחד.

<img src="docs/thermal-dashboard.png" width="350" alt="חלונית Mac Thermal Monitor במצב בהיר"> <img src="docs/thermal-dashboard-dark.png" width="350" alt="חלונית Mac Thermal Monitor במצב כהה">

*תצוגות הדגמה במצב בהיר וכהה עם נתוני דוגמה.*

| מדד | מה רואים |
| --- | --- |
| **חום המחשב** | הנקודה והמספר במרכז הקשת מציגים את חציון טמפרטורת המעבד. הנקודה נעה ברצף על קשת של 10–130°C. סימונים קטנים מראים היכן מתחיל כל צבע, ומתחת לקריאה מופיע המרחק לצבע הבא. גבולות הצבע בסולם הם 65°, 80° ו־105°. שורת הטווחים מתעדכנת לפי חציון הטמפרטורה. תגית ״מצב macOS״ והמלצת Apple מתעדכנות לפי העומס התרמי שהמערכת מדווחת. |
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

- **טמפרטורת המעבד** נדגמת כל כשתי שניות כשהחלונית פתוחה, מחיישני AppleSMC שהאפליקציה מזהה. כשיש כמה חיישני מעבד מזוהים נלקחת הקריאה הגבוהה מביניהם. החציון מחושב מהקריאות הזמינות בחמש הדגימות האחרונות בחלונית. בפתיחה מתחילים מהקריאה החדשה הראשונה. אם אין דגימות זמינות לחציון, מופיע קו במקום מספר. הזמינות תלויה בדגם ובחיישנים שלו. המספרים על הקשת הם מעלות צלזיוס. שורת טווח טמפרטורת המעבד מדגישה את הטווח של הקריאה הנוכחית, לפי אותם גבולות שמופיעים בקשת: 65°C, 80°C ו־105°C. כשאין קריאה זמינה, אף טווח אינו מסומן. Apple מדווחת על דרגת עומס תרמי דרך macOS בנפרד, בלי לפרסם ספי מעבר במעלות. דרגת העומס התרמי מוצגת גם במק שבו חיישן המעבד אינו זמין.
- **העומס התרמי** נקרא מ־macOS בפתיחת החלונית, בכל דגימה כשהחלונית פתוחה ובכל שינוי שהמערכת מדווחת עליו. בדיקת הרקע מתבצעת פעם בחמש דקות כשהחום תקין ופעם בדקה בשאר המצבים. המד משקף את העומס התרמי כפי שהמק מעריך אותו. הטווח 10–35°C בהמלצות של Apple ל־MacBook מתייחס לטמפרטורת הסביבה.
- **זיכרון** נמדד בפתיחת החלונית ובכל כשתי שניות כל עוד היא פתוחה. השימוש המשוער כולל דפי זיכרון פרטיים שאינם ניתנים לפינוי מיידי, זיכרון קבוע בזיכרון הפיזי והשטח שהזיכרון הדחוס תופס בפועל. מטמון קבצים ו־Swap בכונן אינם נספרים. ערכי GB מוצגים ביחידות של 1,073,741,824 בתים.
- **עדכונים חיים** מציגים ירידה בעומס התרמי במשך דקה מרגע הזיהוי. מגמת הזיכרון מבוססת על עד דקה של דגימות רצופות בחלונית, ומתאפסת בכל פתיחה מחדש, כשחסרה קריאה או כשעוברות יותר משש שניות בין דגימות.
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
| `CPUTemperatureSensor.swift`, `TemperatureTrend.swift` | קריאת טמפרטורה מחיישני המעבד וחישוב חציון נע |
| `MontereyMenuController.swift` | סמל שורת התפריטים ופתיחת החלונית ב־macOS 12 |
| `MonitorSettings.swift` | הגדרות, התראות ופתיחה בכניסה למערכת |
| `MenuVisibility.swift`, `DashboardModel.swift`, `MonitorTimer.swift` | זיהוי פתיחת החלונית ותזמון דגימת המדדים |
| `ThermalMonitoring.swift` | מצבי חום, מדידת חום ותזמון התראות |
| `MemoryUsage.swift`, `MemoryPressure.swift`, `MemoryTrend.swift` | מדידת שימוש ב־RAM, לחץ זיכרון ומגמה קצרת טווח |
| `ProcessorLoad.swift`, `LiveActivityView.swift` | מדידת עומס מעבד ובחירת העדכונים החיים |
| `Packaging/AppIcon.png`, `Packaging/Info.plist`, `scripts/build-app.sh` | אייקון האפליקציה, אריזה וחתימה מקומית |

קובצי Swift של האפליקציה נמצאים ב־[Sources/MacThermalMonitor](Sources/MacThermalMonitor), והבדיקות ב־[Tests/MacThermalMonitorTests](Tests/MacThermalMonitorTests).
