import SwiftUI
import AppKit

// MARK: - Языки интерфейса
//
// Исходные строки в коде — на русском, они же служат ключами.
// Переводы: en, de, es, uk. Плейсхолдеры {0}, {1}… подставляются по порядку.

enum AppLanguage: String, CaseIterable, Identifiable {
    case system, en, de, es, uk, ru
    var id: String { rawValue }

    /// Название языка на самом языке (не переводится).
    var nativeName: String {
        switch self {
        case .system: return L("Как в системе")
        case .en: return "English"
        case .de: return "Deutsch"
        case .es: return "Español"
        case .uk: return "Українська"
        case .ru: return "Русский"
        }
    }

    /// Язык, который реально используется: выбранный или системный, по умолчанию английский.
    static var current: AppLanguage {
        let saved = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "appLanguage") ?? "system") ?? .system
        if saved != .system { return saved }
        for pref in Locale.preferredLanguages {
            let code = String(pref.prefix(2)).lowercased()
            if let l = AppLanguage(rawValue: code), l != .system { return l }
        }
        return .en
    }

    var column: Int? {
        switch self {
        case .en: return 0
        case .de: return 1
        case .es: return 2
        case .uk: return 3
        default: return nil
        }
    }

    var localeID: String {
        switch self {
        case .en, .system: return "en_US"
        case .de: return "de_DE"
        case .es: return "es_ES"
        case .uk: return "uk_UA"
        case .ru: return "ru_RU"
        }
    }
}

var appLocale: Locale { Locale(identifier: AppLanguage.current.localeID) }

/// Перевод строки. Ключ — русский текст; {0}, {1}… заменяются аргументами.
func L(_ key: String, _ args: Any...) -> String {
    var s = key
    if let col = AppLanguage.current.column, let row = Translations.table[key], col < row.count {
        s = row[col]
    }
    for (i, a) in args.enumerated() {
        s = s.replacingOccurrences(of: "{\(i)}", with: "\(a)")
    }
    return s
}

// MARK: - Тема оформления

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return L("Как в системе")
        case .light: return L("Светлая")
        case .dark: return L("Тёмная")
        }
    }

    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

// MARK: - Настройки

struct SettingsView: View {
    @AppStorage("appLanguage") private var language = AppLanguage.system.rawValue
    @AppStorage("appTheme") private var theme = AppTheme.system.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(L("Настройки")).font(Theme.title(22)).foregroundStyle(Theme.ink)
            Picker(L("Язык"), selection: $language) {
                ForEach(AppLanguage.allCases) { l in Text(l.nativeName).tag(l.rawValue) }
            }
            Picker(L("Тема"), selection: $theme) {
                ForEach(AppTheme.allCases) { t in Text(t.title).tag(t.rawValue) }
            }
            .pickerStyle(.segmented)
            Rectangle().fill(Theme.hair).frame(height: 0.5)
            ExclusionsEditor()
            Rectangle().fill(Theme.hair).frame(height: 0.5)
            UpdateSettings()
            Rectangle().fill(Theme.hair).frame(height: 0.5)
            HStack {
                Text(WhatsNew.appVersion.map { "ScreenWiper \($0)" } ?? "ScreenWiper")
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button(L("Что нового")) {
                    NotificationCenter.default.post(name: .screenWiperShowWhatsNew, object: nil)
                }
            }
        }
        .font(Theme.label(12))
        .padding(20)
        .frame(width: 340)
        .background(Theme.paper)
        .onChange(of: theme) { t in (AppTheme(rawValue: t) ?? .system).apply() }
    }
}

enum Translations {
    /// Все переводы: базовые и из LocalizationExtra.swift.
    static let table: [String: [String]] = base.merging(extra) { old, _ in old }.merging(v14) { old, _ in old }

    // ключ: [en, de, es, uk]
    static let base: [String: [String]] = [
        "Мониторинг": ["Monitor", "Monitor", "Monitor", "Моніторинг"],
        "Мусор": ["Junk", "Datenmüll", "Basura", "Сміття"],
        "Скриншоты и загрузки": ["Screenshots & downloads", "Screenshots & Downloads", "Capturas y descargas", "Скриншоти й завантаження"],
        "Dev-проекты": ["Dev projects", "Dev-Projekte", "Proyectos dev", "Dev-проєкти"],
        "Большие и старые": ["Large & old", "Groß & alt", "Grandes y antiguos", "Великі та старі"],
        "Редкие приложения": ["Rarely used apps", "Selten genutzte Apps", "Apps poco usadas", "Рідкісні застосунки"],
        "Деинсталлятор": ["Uninstaller", "Deinstallation", "Desinstalador", "Деінсталятор"],
        "Анализ диска": ["Disk usage", "Speicheranalyse", "Análisis de disco", "Аналіз диска"],
        "Автозагрузка": ["Login items", "Autostart", "Inicio automático", "Автозавантаження"],
        "Кэши, логи, кэши разработки, временные файлы и хвосты удалённых приложений.": ["Caches, logs, developer caches, temporary files and leftovers of removed apps.", "Caches, Logs, Entwickler-Caches, temporäre Dateien und Reste gelöschter Apps.", "Cachés, registros, cachés de desarrollo, archivos temporales y restos de apps eliminadas.", "Кеші, логи, кеші розробки, тимчасові файли й залишки видалених застосунків."],
        "Скриншоты и записи экрана, установщики .dmg / .pkg и старые выгрузки (csv, xlsx, pdf, zip…) в Загрузках и на Рабочем столе.": ["Screenshots and screen recordings, .dmg / .pkg installers and old exports (csv, xlsx, pdf, zip…) in Downloads and on the Desktop.", "Screenshots und Bildschirmaufnahmen, .dmg-/.pkg-Installer und alte Exporte (csv, xlsx, pdf, zip…) in Downloads und auf dem Schreibtisch.", "Capturas y grabaciones de pantalla, instaladores .dmg / .pkg y exportaciones antiguas (csv, xlsx, pdf, zip…) en Descargas y en el Escritorio.", "Скриншоти й записи екрана, інсталятори .dmg / .pkg і старі вивантаження (csv, xlsx, pdf, zip…) у Завантаженнях і на Робочому столі."],
        "node_modules, venv, target, .build, Pods и сборки. По умолчанию отмечены проекты, которые не трогали 30+ дней.": ["node_modules, venv, target, .build, Pods and builds. Projects untouched for 30+ days are checked by default.", "node_modules, venv, target, .build, Pods und Builds. Projekte, die 30+ Tage unberührt sind, sind vorausgewählt.", "node_modules, venv, target, .build, Pods y compilaciones. Los proyectos sin tocar desde hace 30+ días se marcan por defecto.", "node_modules, venv, target, .build, Pods і збірки. За замовчуванням позначено проєкти, яких не торкалися 30+ днів."],
        "Файлы больше 1 ГБ и загрузки старше 90 дней. Ничего не отмечено — решай сам.": ["Files larger than 1 GB and downloads older than 90 days. Nothing is checked — your call.", "Dateien über 1 GB und Downloads älter als 90 Tage. Nichts ist ausgewählt — du entscheidest.", "Archivos de más de 1 GB y descargas de más de 90 días. Nada está marcado: tú decides.", "Файли понад 1 ГБ і завантаження, старші за 90 днів. Нічого не позначено — вирішуй сам."],
        "Фоновые агенты из ~/Library/LaunchAgents. Объекты входа — в Системных настройках → Основные.": ["Background agents from ~/Library/LaunchAgents. Login items are in System Settings → General.", "Hintergrund-Agenten aus ~/Library/LaunchAgents. Anmeldeobjekte findest du in Systemeinstellungen → Allgemein.", "Agentes en segundo plano de ~/Library/LaunchAgents. Los ítems de inicio están en Ajustes del Sistema → General.", "Фонові агенти з ~/Library/LaunchAgents. Об'єкти входу — у Системних параметрах → Загальні."],
        "Для полного сканирования включи «Полный доступ к диску» для ScreenWiper.": ["For a full scan, turn on “Full Disk Access” for ScreenWiper.", "Für einen vollständigen Scan aktiviere „Festplattenvollzugriff“ für ScreenWiper.", "Para un análisis completo, activa «Acceso total al disco» para ScreenWiper.", "Для повного сканування увімкни «Повний доступ до диска» для ScreenWiper."],
        "Открыть настройки": ["Open Settings", "Einstellungen öffnen", "Abrir ajustes", "Відкрити параметри"],
        "Пересканировать": ["Rescan", "Erneut scannen", "Volver a analizar", "Пересканувати"],
        "Сканировать": ["Scan", "Scannen", "Analizar", "Сканувати"],
        "Сканирую…": ["Scanning…", "Scanne…", "Analizando…", "Сканую…"],
        "Чисто — нажми, чтобы проверить ещё раз": ["All clean — click to check again", "Alles sauber — klicke, um erneut zu prüfen", "Todo limpio: haz clic para volver a comprobar", "Чисто — натисни, щоб перевірити ще раз"],
        "Нажми, чтобы сканировать": ["Click to scan", "Klicke zum Scannen", "Haz clic para analizar", "Натисни, щоб сканувати"],
        "все": ["all", "alle", "todo", "усе"],
        "ничего": ["none", "keine", "nada", "нічого"],
        "ВЫБРАНО · {0}": ["SELECTED · {0}", "AUSGEWÄHLT · {0}", "SELECCIONADO · {0}", "ВИБРАНО · {0}"],
        "Что произойдёт и удалить…": ["What will happen & delete…", "Was passiert & löschen…", "Qué pasará y eliminar…", "Що станеться і видалити…"],
        "Открыть": ["Open", "Öffnen", "Abrir", "Відкрити"],
        "Показать в Finder": ["Show in Finder", "Im Finder zeigen", "Mostrar en Finder", "Показати у Finder"],
        "Что произойдёт": ["What will happen", "Was passiert", "Qué pasará", "Що станеться"],
        "В Корзину: {0} объектов · {1}": ["To Trash: {0} items · {1}", "In den Papierkorb: {0} Objekte · {1}", "A la Papelera: {0} elementos · {1}", "У Кошик: {0} об'єктів · {1}"],
        "…и ещё {0}": ["…and {0} more", "…und {0} weitere", "…y {0} más", "…і ще {0}"],
        "Среди выбранного {0} пунктов с пометкой «Осторожно» или «Проверь вручную».": ["{0} of the selected items are marked “Caution” or “Review manually”.", "{0} der ausgewählten Objekte sind als „Vorsicht“ oder „Manuell prüfen“ markiert.", "{0} de los elementos seleccionados están marcados como «Precaución» o «Revisar a mano».", "Серед вибраного {0} пунктів із позначкою «Обережно» або «Перевір вручну»."],
        "Отмена": ["Cancel", "Abbrechen", "Cancelar", "Скасувати"],
        "Переместить в Корзину": ["Move to Trash", "In den Papierkorb", "Mover a la Papelera", "Перемістити в Кошик"],
        "Приложения": ["Apps", "Apps", "Apps", "Застосунки"],
        "Поиск": ["Search", "Suchen", "Buscar", "Пошук"],
        "{0} — приложение и все найденные хвосты в ~/Library.": ["{0} — the app and all leftovers found in ~/Library.", "{0} — die App und alle gefundenen Reste in ~/Library.", "{0}: la app y todos los restos encontrados en ~/Library.", "{0} — застосунок і всі знайдені залишки в ~/Library."],
        "Выбери приложение": ["Choose an app", "Wähle eine App", "Elige una app", "Вибери застосунок"],
        "Домой": ["Home", "Benutzerordner", "Inicio", "Додому"],
        "Папка…": ["Folder…", "Ordner…", "Carpeta…", "Папка…"],
        "Считаю размеры…": ["Calculating sizes…", "Berechne Größen…", "Calculando tamaños…", "Рахую розміри…"],
        "Двойной клик — открыть папку · правый клик — показать в Finder": ["Double-click to open a folder · right-click to show in Finder", "Doppelklick öffnet den Ordner · Rechtsklick zeigt ihn im Finder", "Doble clic para abrir la carpeta · clic derecho para mostrar en Finder", "Подвійний клік — відкрити папку · правий клік — показати у Finder"],
        "ПРОЦЕССОР": ["CPU", "PROZESSOR", "CPU", "ПРОЦЕСОР"],
        "ПАМЯТЬ": ["MEMORY", "SPEICHER", "MEMORIA", "ПАМ'ЯТЬ"],
        "{0} из {1}": ["{0} of {1}", "{0} von {1}", "{0} de {1}", "{0} з {1}"],
        "ДИСК": ["DISK", "FESTPLATTE", "DISCO", "ДИСК"],
        "свободно из {0}": ["free of {0}", "frei von {0}", "libre de {0}", "вільно з {0}"],
        "Диск свободно: {0}": ["Disk free: {0}", "Frei: {0}", "Disco libre: {0}", "Диск вільно: {0}"],
        "Открыть ScreenWiper": ["Open ScreenWiper", "ScreenWiper öffnen", "Abrir ScreenWiper", "Відкрити ScreenWiper"],
        "Выйти": ["Quit", "Beenden", "Salir", "Вийти"],
        "В Корзину перемещено: {0} шт., {1}. Очисти Корзину, чтобы освободить место.": ["Moved to Trash: {0} items, {1}. Empty the Trash to free up space.", "In den Papierkorb verschoben: {0} Objekte, {1}. Leere den Papierkorb, um Speicher freizugeben.", "Movido a la Papelera: {0} elementos, {1}. Vacía la Papelera para liberar espacio.", "У Кошик переміщено: {0} шт., {1}. Очисти Кошик, щоб звільнити місце."],
        "\nНе удалось ({0}): {1}": ["\nFailed ({0}): {1}", "\nFehlgeschlagen ({0}): {1}", "\nNo se pudo ({0}): {1}", "\nНе вдалося ({0}): {1}"],
        ". Обычно нужен «Полный доступ к диску» или файл занят/защищён системой.": [". Usually this needs “Full Disk Access”, or the file is in use / protected by the system.", ". Meist fehlt „Festplattenvollzugriff“ oder die Datei ist belegt / vom System geschützt.", ". Normalmente falta «Acceso total al disco» o el archivo está en uso / protegido por el sistema.", ". Зазвичай потрібен «Повний доступ до диска», або файл зайнятий / захищений системою."],
        "Данные приложения (аккаунты, проекты, базы). При переустановке начнёшь с нуля.": ["App data (accounts, projects, databases). After reinstalling you start from scratch.", "App-Daten (Konten, Projekte, Datenbanken). Nach einer Neuinstallation beginnst du von vorn.", "Datos de la app (cuentas, proyectos, bases de datos). Al reinstalar empezarás de cero.", "Дані застосунку (акаунти, проєкти, бази). Після перевстановлення почнеш з нуля."],
        "Песочница приложения со всеми его данными.": ["The app's sandbox with all its data.", "Die Sandbox der App mit all ihren Daten.", "El sandbox de la app con todos sus datos.", "Пісочниця застосунку з усіма його даними."],
        "Общие данные приложения и его расширений.": ["Shared data of the app and its extensions.", "Gemeinsame Daten der App und ihrer Erweiterungen.", "Datos compartidos de la app y sus extensiones.", "Спільні дані застосунку та його розширень."],
        "Кэш — удаление безопасно.": ["Cache — safe to delete.", "Cache — Löschen ist sicher.", "Caché: se puede eliminar sin riesgo.", "Кеш — видалення безпечне."],
        "Файл настроек приложения.": ["The app's settings file.", "Einstellungsdatei der App.", "Archivo de ajustes de la app.", "Файл налаштувань застосунку."],
        "Логи приложения.": ["The app's logs.", "Logs der App.", "Registros de la app.", "Логи застосунку."],
        "Сохранённое состояние окон.": ["Saved window state.", "Gespeicherter Fensterzustand.", "Estado guardado de las ventanas.", "Збережений стан вікон."],
        "Cookies и сетевое хранилище приложения.": ["The app's cookies and network storage.", "Cookies und Netzwerkspeicher der App.", "Cookies y almacenamiento de red de la app.", "Cookies і мережеве сховище застосунку."],
        "Веб-данные внутри приложения.": ["Web data inside the app.", "Webdaten in der App.", "Datos web dentro de la app.", "Вебдані всередині застосунку."],
        "Фоновая служба / автозапуск приложения.": ["Background service / app autostart.", "Hintergrunddienst / Autostart der App.", "Servicio en segundo plano / inicio automático de la app.", "Фонова служба / автозапуск застосунку."],
        "Приложение": ["App", "App", "App", "Застосунок"],
        "Приложение будет удалено. Купленные приложения и приложения из App Store можно скачать снова.": ["The app will be removed. Purchased and App Store apps can be downloaded again.", "Die App wird entfernt. Gekaufte Apps und Apps aus dem App Store kannst du erneut laden.", "La app se eliminará. Las apps compradas y las del App Store se pueden volver a descargar.", "Застосунок буде видалено. Куплені застосунки й застосунки з App Store можна завантажити знову."],
        " Сейчас оно запущено — закрой его перед удалением.": [" It is running right now — quit it before removing.", " Sie läuft gerade — beende sie vor dem Entfernen.", " Ahora mismo está abierta: ciérrala antes de eliminarla.", " Зараз він запущений — закрий його перед видаленням."],
        "Хвосты: {0}": ["Leftovers: {0}", "Reste: {0}", "Restos: {0}", "Залишки: {0}"],
        "Кэши браузеров": ["Browser caches", "Browser-Caches", "Cachés de navegadores", "Кеші браузерів"],
        "Сайты при первом открытии загрузятся чуть дольше. Логины, cookies и история НЕ удаляются.": ["Sites will load a bit slower the first time. Logins, cookies and history are NOT deleted.", "Websites laden beim ersten Mal etwas langsamer. Logins, Cookies und Verlauf werden NICHT gelöscht.", "Los sitios tardarán un poco más la primera vez. Inicios de sesión, cookies e historial NO se eliminan.", "Сайти вперше завантажаться трохи довше. Логіни, cookies та історія НЕ видаляються."],
        "Системные кэши Apple": ["Apple system caches", "Apple-Systemcaches", "Cachés del sistema de Apple", "Системні кеші Apple"],
        "macOS пересоздаст кэш. Часть папок защищена системой — их удаление может не пройти.": ["macOS will rebuild the cache. Some folders are protected by the system — deleting them may fail.", "macOS erstellt den Cache neu. Manche Ordner sind vom System geschützt — das Löschen kann fehlschlagen.", "macOS volverá a crear la caché. Algunas carpetas están protegidas por el sistema y puede que no se eliminen.", "macOS перестворить кеш. Частина папок захищена системою — їх видалення може не пройти."],
        "Кэши приложений": ["App caches", "App-Caches", "Cachés de apps", "Кеші застосунків"],
        "Приложение пересоздаст кэш. Первый запуск может быть медленнее, данные не теряются.": ["The app will rebuild its cache. The first launch may be slower, no data is lost.", "Die App erstellt ihren Cache neu. Der erste Start kann langsamer sein, Daten gehen nicht verloren.", "La app volverá a crear su caché. El primer inicio puede ser más lento; no se pierden datos.", "Застосунок перестворить кеш. Перший запуск може бути повільнішим, дані не втрачаються."],
        "Логи": ["Logs", "Logs", "Registros", "Логи"],
        "Старые журналы работы приложений. Нужны только для разбора сбоев.": ["Old app logs. Only needed to investigate crashes.", "Alte App-Protokolle. Nur zur Fehleranalyse nötig.", "Registros antiguos de apps. Solo sirven para analizar fallos.", "Старі журнали роботи застосунків. Потрібні лише для розбору збоїв."],
        "Разработка": ["Development", "Entwicklung", "Desarrollo", "Розробка"],
        "Промежуточные файлы сборки. Следующая сборка проектов в Xcode будет дольше.": ["Intermediate build files. The next Xcode build will take longer.", "Zwischendateien des Builds. Der nächste Xcode-Build dauert länger.", "Archivos intermedios de compilación. La próxima compilación en Xcode tardará más.", "Проміжні файли збірки. Наступна збірка в Xcode буде довшою."],
        "Символы отладки iPhone. Скачаются заново при подключении устройства.": ["iPhone debug symbols. Downloaded again when a device is connected.", "Debug-Symbole fürs iPhone. Werden beim Verbinden eines Geräts neu geladen.", "Símbolos de depuración del iPhone. Se descargan de nuevo al conectar el dispositivo.", "Символи налагодження iPhone. Завантажаться знову при підключенні пристрою."],
        "Кэш симуляторов": ["Simulator cache", "Simulator-Cache", "Caché de simuladores", "Кеш симуляторів"],
        "Кэш iOS-симуляторов, пересоздаётся автоматически.": ["iOS Simulator cache, rebuilt automatically.", "Cache der iOS-Simulatoren, wird automatisch neu erstellt.", "Caché de los simuladores de iOS; se regenera automáticamente.", "Кеш iOS-симуляторів, перестворюється автоматично."],
        "Архивы сборок для App Store. Без них не получится разобрать старые крэш-репорты.": ["Build archives for the App Store. Without them old crash reports can't be symbolicated.", "Build-Archive für den App Store. Ohne sie lassen sich alte Absturzberichte nicht auswerten.", "Archivos de compilación para el App Store. Sin ellos no podrás analizar informes de fallos antiguos.", "Архіви збірок для App Store. Без них не вийде розібрати старі креш-репорти."],
        "Кэш npm. Пакеты скачаются заново при следующей установке.": ["npm cache. Packages are downloaded again on the next install.", "npm-Cache. Pakete werden bei der nächsten Installation neu geladen.", "Caché de npm. Los paquetes se descargarán de nuevo en la próxima instalación.", "Кеш npm. Пакети завантажаться знову під час наступного встановлення."],
        "Кэш Gradle. Зависимости скачаются заново при сборке.": ["Gradle cache. Dependencies are downloaded again on build.", "Gradle-Cache. Abhängigkeiten werden beim Build neu geladen.", "Caché de Gradle. Las dependencias se descargarán de nuevo al compilar.", "Кеш Gradle. Залежності завантажаться знову під час збірки."],
        "Кэш CLI-утилиты. Внимание: здесь могут лежать скачанные модели ИИ (huggingface и т.п.) — придётся качать заново.": ["CLI tool cache. Note: downloaded AI models (huggingface etc.) may live here — you'd have to download them again.", "Cache von CLI-Tools. Achtung: Hier können heruntergeladene KI-Modelle (huggingface usw.) liegen — du müsstest sie neu laden.", "Caché de herramientas CLI. Ojo: aquí puede haber modelos de IA descargados (huggingface, etc.) que tendrías que volver a bajar.", "Кеш CLI-утиліти. Увага: тут можуть лежати завантажені моделі ШІ (huggingface тощо) — доведеться качати знову."],
        "Бэкапы iPhone/iPad": ["iPhone/iPad backups", "iPhone-/iPad-Backups", "Copias de iPhone/iPad", "Бекапи iPhone/iPad"],
        "Резервные копии iOS": ["iOS backups", "iOS-Backups", "Copias de seguridad de iOS", "Резервні копії iOS"],
        "Локальные резервные копии устройств. Удаляй, только если есть копия в iCloud или она не нужна.": ["Local device backups. Delete only if you have an iCloud copy or don't need it.", "Lokale Geräte-Backups. Lösche sie nur, wenn es eine iCloud-Kopie gibt oder du sie nicht brauchst.", "Copias locales de dispositivos. Elimínalas solo si tienes copia en iCloud o no la necesitas.", "Локальні резервні копії пристроїв. Видаляй, лише якщо є копія в iCloud або вона не потрібна."],
        "Временные файлы": ["Temporary files", "Temporäre Dateien", "Archivos temporales", "Тимчасові файли"],
        "Временные файлы старше 3 дней. Обычно не нужны, но запущенная программа может их использовать.": ["Temporary files older than 3 days. Usually not needed, but a running program may still use them.", "Temporäre Dateien älter als 3 Tage. Meist unnötig, aber ein laufendes Programm könnte sie nutzen.", "Archivos temporales de más de 3 días. Normalmente no hacen falta, pero un programa abierto podría usarlos.", "Тимчасові файли, старші за 3 дні. Зазвичай не потрібні, але запущена програма може їх використовувати."],
        "Хвосты удалённых приложений": ["Leftovers of removed apps", "Reste gelöschter Apps", "Restos de apps eliminadas", "Залишки видалених застосунків"],
        "Данные приложения, которого нет в /Applications. Если оно стоит в другом месте или ты его переустановишь — данные пропадут.": ["Data of an app that isn't in /Applications. If it lives elsewhere or you reinstall it, the data will be gone.", "Daten einer App, die nicht in /Applications liegt. Liegt sie woanders oder installierst du sie neu, sind die Daten weg.", "Datos de una app que no está en /Applications. Si está en otro sitio o la reinstalas, los datos se perderán.", "Дані застосунку, якого немає в /Applications. Якщо він в іншому місці або ти його перевстановиш — дані зникнуть."],
        "Артефакты проектов": ["Project artifacts", "Projekt-Artefakte", "Artefactos de proyectos", "Артефакти проєктів"],
        "Проект не трогали {0} дн. Удалятся зависимости/сборка, код не затрагивается. Восстановить: {1}.": ["Project untouched for {0} d. Dependencies/build output will be removed, code stays. Restore with: {1}.", "Projekt seit {0} T. unberührt. Abhängigkeiten/Build werden entfernt, der Code bleibt. Wiederherstellen: {1}.", "Proyecto sin tocar desde hace {0} d. Se eliminan dependencias/compilación, el código no se toca. Restaurar: {1}.", "Проєкту не торкалися {0} дн. Видаляться залежності/збірка, код не зачіпається. Відновити: {1}."],
        "Старые загрузки (90+ дней)": ["Old downloads (90+ days)", "Alte Downloads (90+ Tage)", "Descargas antiguas (90+ días)", "Старі завантаження (90+ днів)"],
        "Файл уйдёт в Корзину. Проверь, что это не единственная копия документа.": ["The file goes to the Trash. Make sure it isn't the only copy of the document.", "Die Datei kommt in den Papierkorb. Prüfe, dass es nicht die einzige Kopie ist.", "El archivo irá a la Papelera. Comprueba que no sea la única copia del documento.", "Файл піде в Кошик. Перевір, що це не єдина копія документа."],
        "Большие файлы (> 1 ГБ)": ["Large files (> 1 GB)", "Große Dateien (> 1 GB)", "Archivos grandes (> 1 GB)", "Великі файли (> 1 ГБ)"],
        "Крупный файл ({0}). Удаляй, только если он точно не нужен.": ["Large file ({0}). Delete only if you're sure you don't need it.", "Große Datei ({0}). Nur löschen, wenn du sie sicher nicht brauchst.", "Archivo grande ({0}). Elimínalo solo si seguro que no lo necesitas.", "Великий файл ({0}). Видаляй, лише якщо він точно не потрібен."],
        "Программа {0} не найдена — это хвост удалённого приложения. Удаление безопасно.": ["Program {0} not found — this is a leftover of a removed app. Safe to delete.", "Programm {0} nicht gefunden — Rest einer gelöschten App. Löschen ist sicher.", "No se encuentra el programa {0}: es un resto de una app eliminada. Se puede eliminar sin riesgo.", "Програму {0} не знайдено — це залишок видаленого застосунку. Видалення безпечне."],
        " при входе в систему": [" at login", " bei der Anmeldung", " al iniciar sesión", " під час входу в систему"],
        "Запускает {0}{1}. После удаления и перезагрузки служба перестанет стартовать. Само приложение останется; некоторые программы создают агент заново.": ["Launches {0}{1}. After deleting and restarting the service won't start anymore. The app itself stays; some apps recreate the agent.", "Startet {0}{1}. Nach dem Löschen und Neustart startet der Dienst nicht mehr. Die App selbst bleibt; manche Apps legen den Agenten neu an.", "Inicia {0}{1}. Tras eliminarlo y reiniciar, el servicio dejará de arrancar. La app se queda; algunas apps vuelven a crear el agente.", "Запускає {0}{1}. Після видалення й перезавантаження служба перестане стартувати. Сам застосунок залишиться; деякі програми створюють агент знову."],
        "Битые агенты автозагрузки": ["Broken login agents", "Defekte Autostart-Agenten", "Agentes de inicio rotos", "Биті агенти автозавантаження"],
        "Агенты автозагрузки": ["Login agents", "Autostart-Agenten", "Agentes de inicio", "Агенти автозавантаження"],
        "Скриншоты и записи экрана": ["Screenshots & screen recordings", "Screenshots & Bildschirmaufnahmen", "Capturas y grabaciones de pantalla", "Скриншоти й записи екрана"],
        "Снимок от {0} ({1} дн. назад). Если нужен — сохрани отдельно, иначе можно удалять.": ["Screenshot from {0} ({1} d ago). If you need it, save it elsewhere; otherwise it can go.", "Screenshot vom {0} (vor {1} T.). Wenn du ihn brauchst, speichere ihn woanders; sonst kann er weg.", "Captura del {0} (hace {1} d). Si la necesitas, guárdala en otro sitio; si no, se puede borrar.", "Знімок від {0} ({1} дн. тому). Якщо потрібен — збережи окремо, інакше можна видаляти."],
        "Похоже, приложение уже установлено ({0}). Установщик больше не нужен, его всегда можно скачать заново.": ["Looks like the app is already installed ({0}). The installer is no longer needed and can always be downloaded again.", "Die App scheint schon installiert zu sein ({0}). Der Installer wird nicht mehr gebraucht und lässt sich jederzeit neu laden.", "Parece que la app ya está instalada ({0}). El instalador ya no hace falta y siempre se puede volver a descargar.", "Схоже, застосунок уже встановлено ({0}). Інсталятор більше не потрібен, його завжди можна завантажити знову."],
        "Установщик ({0} дн.). Соответствующее приложение не найдено в /Applications — проверь, не нужен ли он.": ["Installer ({0} d). No matching app found in /Applications — check whether you still need it.", "Installer ({0} T.). Keine passende App in /Applications gefunden — prüfe, ob du ihn noch brauchst.", "Instalador ({0} d). No hay ninguna app correspondiente en /Applications: comprueba si aún lo necesitas.", "Інсталятор ({0} дн.). Відповідного застосунку в /Applications не знайдено — перевір, чи він не потрібен."],
        "Установщики (.dmg / .pkg / .iso)": ["Installers (.dmg / .pkg / .iso)", "Installer (.dmg / .pkg / .iso)", "Instaladores (.dmg / .pkg / .iso)", "Інсталятори (.dmg / .pkg / .iso)"],
        "Старые выгрузки и документы": ["Old exports & documents", "Alte Exporte & Dokumente", "Exportaciones y documentos antiguos", "Старі вивантаження й документи"],
        "Выгрузка/отчёт": ["Export/report", "Export/Bericht", "Exportación/informe", "Вивантаження/звіт"],
        "Файл": ["File", "Datei", "Archivo", "Файл"],
        "{0} от {1} ({2} дн.). Убедись, что нужная копия есть в облаке или в рабочей системе.": ["{0} from {1} ({2} d). Make sure the copy you need is in the cloud or in your work system.", "{0} vom {1} ({2} T.). Stelle sicher, dass die benötigte Kopie in der Cloud oder im Arbeitssystem liegt.", "{0} del {1} ({2} d). Asegúrate de que la copia que necesitas está en la nube o en tu sistema de trabajo.", "{0} від {1} ({2} дн.). Переконайся, що потрібна копія є в хмарі або в робочій системі."],
        "Ещё скачивается": ["Still downloading", "Wird noch geladen", "Aún se está descargando", "Ще завантажується"],
        "Лежит в левой части стола": ["On the left side of the desktop", "Liegt links auf dem Schreibtisch", "Está en la parte izquierda del escritorio", "Лежить у лівій частині столу"],
        "Finder не сообщил позицию — не трогаем на всякий случай": ["Finder didn't report its position — leaving it alone just in case", "Finder hat die Position nicht gemeldet — sicherheitshalber bleibt sie liegen", "Finder no informó de su posición: no se toca por si acaso", "Finder не повідомив позицію — не чіпаємо про всяк випадок"],
        "Разложено файлов: {0}. Если что-то не так — «Вернуть как было».": ["Files sorted: {0}. If something's off — “Undo”.", "Sortierte Dateien: {0}. Falls etwas nicht stimmt — „Rückgängig“.", "Archivos ordenados: {0}. Si algo no va bien: «Deshacer».", "Розкладено файлів: {0}. Якщо щось не так — «Повернути як було»."],
        "\nНе удалось переместить ({0}): {1}": ["\nCouldn't move ({0}): {1}", "\nKonnte nicht verschieben ({0}): {1}", "\nNo se pudo mover ({0}): {1}", "\nНе вдалося перемістити ({0}): {1}"],
        "Возвращено на рабочий стол: {0}.": ["Returned to the desktop: {0}.", "Zurück auf den Schreibtisch: {0}.", "Devueltos al escritorio: {0}.", "Повернуто на робочий стіл: {0}."],
        " Не нашлись или не переместились: {0}.": [" Not found or not moved: {0}.", " Nicht gefunden oder nicht verschoben: {0}.", " No encontrados o no movidos: {0}.", " Не знайшлися або не перемістилися: {0}."],
        "Раскладывает файлы с рабочего стола по папкам Screenshots, Sheets, Documents и т.д. Не трогает всё в левой части стола, папки и приложения. Ничего не удаляется — только перемещается.": ["Sorts files from your desktop into Screenshots, Sheets, Documents and other folders. Leaves the left side of the desktop, folders and apps alone. Nothing is deleted — only moved.", "Sortiert Dateien vom Schreibtisch in Ordner wie Screenshots, Sheets, Documents usw. Die linke Seite des Schreibtischs, Ordner und Apps bleiben unberührt. Nichts wird gelöscht — nur verschoben.", "Ordena los archivos del escritorio en carpetas Screenshots, Sheets, Documents, etc. No toca la parte izquierda del escritorio, las carpetas ni las apps. No se elimina nada: solo se mueve.", "Розкладає файли з робочого столу по папках Screenshots, Sheets, Documents тощо. Не чіпає ліву частину столу, папки й застосунки. Нічого не видаляється — лише переміщується."],
        "Обновить": ["Refresh", "Aktualisieren", "Actualizar", "Оновити"],
        "Посмотреть, что будет": ["Preview", "Vorschau", "Vista previa", "Подивитися, що буде"],
        "Левая зона стола": ["Left zone of the desktop", "Linker Bereich des Schreibtischs", "Zona izquierda del escritorio", "Ліва зона столу"],
        "Нет доступа к Finder, поэтому непонятно, что лежит слева — сортировка выключена. Разреши ScreenWiper управлять Finder: Настройки → Конфиденциальность → Автоматизация.": ["No access to Finder, so it's unclear what's on the left — sorting is disabled. Allow ScreenWiper to control Finder: Settings → Privacy → Automation.", "Kein Zugriff auf den Finder, daher ist unklar, was links liegt — Sortieren ist deaktiviert. Erlaube ScreenWiper, den Finder zu steuern: Einstellungen → Datenschutz → Automation.", "Sin acceso a Finder no se sabe qué hay a la izquierda, así que la ordenación está desactivada. Permite que ScreenWiper controle Finder: Ajustes → Privacidad → Automatización.", "Немає доступу до Finder, тож незрозуміло, що лежить ліворуч — сортування вимкнено. Дозволь ScreenWiper керувати Finder: Параметри → Конфіденційність → Автоматизація."],
        "Смотрю на рабочий стол…": ["Looking at the desktop…", "Schaue mir den Schreibtisch an…", "Mirando el escritorio…", "Дивлюся на робочий стіл…"],
        "Нажми — сначала покажу план, ничего не двигая": ["Click — I'll show the plan first without moving anything", "Klicke — ich zeige erst den Plan, ohne etwas zu verschieben", "Haz clic: primero te muestro el plan sin mover nada", "Натисни — спершу покажу план, нічого не рухаючи"],
        "На рабочем столе нечего раскладывать": ["Nothing to sort on the desktop", "Auf dem Schreibtisch gibt es nichts zu sortieren", "No hay nada que ordenar en el escritorio", "На робочому столі нічого розкладати"],
        "Не трогаем": ["Left alone", "Bleibt liegen", "No se toca", "Не чіпаємо"],
        "ПЕРЕМЕСТИТСЯ · {0} ПАПОК": ["WILL MOVE · {0} FOLDERS", "WIRD VERSCHOBEN · {0} ORDNER", "SE MOVERÁ · {0} CARPETAS", "ПЕРЕМІСТИТЬСЯ · {0} ПАПОК"],
        "{0} файлов": ["{0} files", "{0} Dateien", "{0} archivos", "{0} файлів"],
        "Вернуть как было": ["Undo", "Rückgängig", "Deshacer", "Повернути як було"],
        "Рассортировать рабочий стол": ["Sort desktop", "Schreibtisch sortieren", "Ordenar escritorio", "Розсортувати робочий стіл"],
        "Разложить {0} файлов по папкам на рабочем столе?": ["Sort {0} files into folders on the desktop?", "{0} Dateien in Ordner auf dem Schreibtisch sortieren?", "¿Ordenar {0} archivos en carpetas del escritorio?", "Розкласти {0} файлів по папках на робочому столі?"],
        "Рассортировать": ["Sort", "Sortieren", "Ordenar", "Розсортувати"],
        "Файлы только перемещаются, ничего не удаляется. Отменить можно кнопкой «Вернуть как было».": ["Files are only moved, nothing is deleted. You can revert with “Undo”.", "Dateien werden nur verschoben, nichts wird gelöscht. Rückgängig machen mit „Rückgängig“.", "Los archivos solo se mueven, no se elimina nada. Puedes revertirlo con «Deshacer».", "Файли лише переміщуються, нічого не видаляється. Скасувати можна кнопкою «Повернути як було»."],
        "открывалось {0} · {1} дн. назад": ["opened {0} · {1} d ago", "geöffnet {0} · vor {1} T.", "abierta el {0} · hace {1} d", "відкривався {0} · {1} дн. тому"],
        "ни разу не открывалось · установлено {0} дн. назад": ["never opened · installed {0} d ago", "nie geöffnet · installiert vor {0} T.", "nunca abierta · instalada hace {0} d", "жодного разу не відкривався · встановлено {0} дн. тому"],
        "Разложено приложений: {0}. Папки — в «Программах». Если что-то не так — «Вернуть как было».": ["Apps sorted: {0}. Folders are in Applications. If something's off — “Undo”.", "Sortierte Apps: {0}. Die Ordner liegen in „Programme“. Falls etwas nicht stimmt — „Rückgängig“.", "Apps ordenadas: {0}. Las carpetas están en Aplicaciones. Si algo no va bien: «Deshacer».", "Розкладено застосунків: {0}. Папки — у «Програмах». Якщо щось не так — «Повернути як було»."],
        ". Обычно это значит, что пароль администратора не был введён.": [". Usually this means the administrator password wasn't entered.", ". Meist wurde das Administratorpasswort nicht eingegeben.", ". Normalmente significa que no se introdujo la contraseña de administrador.", ". Зазвичай це означає, що пароль адміністратора не було введено."],
        "Возвращено на место: {0}.": ["Returned: {0}.", "Zurückgelegt: {0}.", "Devueltas: {0}.", "Повернуто на місце: {0}."],
        " Не получилось: {0}.": [" Failed: {0}.", " Fehlgeschlagen: {0}.", " No se pudo: {0}.", " Не вийшло: {0}."],
        "{0} перемещено в Корзину. Хвосты в ~/Library можно убрать в «Деинсталляторе».": ["{0} moved to Trash. Leftovers in ~/Library can be removed in the Uninstaller.", "{0} wurde in den Papierkorb gelegt. Reste in ~/Library entfernst du in der Deinstallation.", "{0} se movió a la Papelera. Los restos en ~/Library se pueden quitar en el Desinstalador.", "{0} переміщено в Кошик. Залишки в ~/Library можна прибрати в «Деінсталяторі»."],
        "{0} перемещено в Корзину.": ["{0} moved to Trash.", "{0} wurde in den Papierkorb gelegt.", "{0} se movió a la Papelera.", "{0} переміщено в Кошик."],
        "Не удалось удалить {0}. Попробуй через «Деинсталлятор» или перетащи в Корзину вручную.": ["Couldn't remove {0}. Try the Uninstaller or drag it to the Trash manually.", "{0} konnte nicht entfernt werden. Versuche es mit der Deinstallation oder zieh die App manuell in den Papierkorb.", "No se pudo eliminar {0}. Prueba con el Desinstalador o arrástrala a la Papelera a mano.", "Не вдалося видалити {0}. Спробуй через «Деінсталятор» або перетягни в Кошик вручну."],
        "Приложения, которые не открывались больше месяца, раскладываются по папкам в «Программах» (Games, Productivity…) — только после твоего подтверждения, недостающие папки создаются. Те, что не открывались больше 6 месяцев, предлагаю удалить.": ["Apps not opened for over a month are sorted into folders in Applications (Games, Productivity…) — only after you confirm; missing folders are created. Apps not opened for over 6 months are suggested for removal.", "Apps, die über einen Monat nicht geöffnet wurden, werden in Ordner unter „Programme“ sortiert (Games, Productivity…) — erst nach deiner Bestätigung; fehlende Ordner werden angelegt. Apps, die über 6 Monate nicht geöffnet wurden, schlage ich zum Löschen vor.", "Las apps que no se abren desde hace más de un mes se ordenan en carpetas dentro de Aplicaciones (Games, Productivity…), solo tras tu confirmación; las carpetas que falten se crean. Las que no se abren desde hace más de 6 meses te propongo eliminarlas.", "Застосунки, які не відкривалися понад місяць, розкладаються по папках у «Програмах» (Games, Productivity…) — лише після твого підтвердження, відсутні папки створюються. Ті, що не відкривалися понад 6 місяців, пропоную видалити."],
        "Найти": ["Find", "Suchen", "Buscar", "Знайти"],
        "Смотрю, что давно не открывалось…": ["Checking what hasn't been opened in a while…", "Prüfe, was lange nicht geöffnet wurde…", "Buscando lo que no se abre desde hace tiempo…", "Дивлюся, що давно не відкривалося…"],
        "Нажми — покажу план, ничего не двигая": ["Click — I'll show the plan without moving anything", "Klicke — ich zeige den Plan, ohne etwas zu verschieben", "Haz clic: te muestro el plan sin mover nada", "Натисни — покажу план, нічого не рухаючи"],
        "Все приложения открывались за последний месяц": ["All apps were opened within the last month", "Alle Apps wurden im letzten Monat geöffnet", "Todas las apps se abrieron en el último mes", "Усі застосунки відкривалися за останній місяць"],
        "Удалить…": ["Remove…", "Entfernen…", "Eliminar…", "Видалити…"],
        "Не открывались больше 6 месяцев — удалить?": ["Not opened for over 6 months — remove?", "Über 6 Monate nicht geöffnet — entfernen?", "Sin abrir desde hace más de 6 meses: ¿eliminar?", "Не відкривалися понад 6 місяців — видалити?"],
        "Программы / {0}": ["Applications / {0}", "Programme / {0}", "Aplicaciones / {0}", "Програми / {0}"],
        "{0} приложений": ["{0} apps", "{0} Apps", "{0} apps", "{0} застосунків"],
        "Разложить по папкам…": ["Sort into folders…", "In Ordner sortieren…", "Ordenar en carpetas…", "Розкласти по папках…"],
        "Разложить {0} приложений по папкам в «Программах»?": ["Sort {0} apps into folders in Applications?", "{0} Apps in Ordner unter „Programme“ sortieren?", "¿Ordenar {0} apps en carpetas dentro de Aplicaciones?", "Розкласти {0} застосунків по папках у «Програмах»?"],
        "Разложить": ["Sort", "Sortieren", "Ordenar", "Розкласти"],
        "Недостающие папки будут созданы. Для приложений из App Store macOS может спросить пароль администратора. Ярлыки в Dock могут потребовать обновления. Отменить — «Вернуть как было».": ["Missing folders will be created. For App Store apps macOS may ask for the administrator password. Dock shortcuts may need updating. Revert with “Undo”.", "Fehlende Ordner werden angelegt. Bei App-Store-Apps kann macOS nach dem Administratorpasswort fragen. Dock-Verknüpfungen müssen evtl. aktualisiert werden. Rückgängig mit „Rückgängig“.", "Se crearán las carpetas que falten. Para apps del App Store, macOS puede pedir la contraseña de administrador. Puede que haya que actualizar los accesos del Dock. Revertir: «Deshacer».", "Відсутні папки буде створено. Для застосунків з App Store macOS може запитати пароль адміністратора. Ярлики в Dock можуть потребувати оновлення. Скасувати — «Повернути як було»."],
        "Удалить {0}?": ["Remove {0}?", "{0} entfernen?", "¿Eliminar {0}?", "Видалити {0}?"],
        "{0}. Приложение уйдёт в Корзину, его можно будет вернуть. Данные и настройки в ~/Library останутся — их можно убрать в «Деинсталляторе».": ["{0}. The app goes to the Trash and can be restored. Data and settings in ~/Library stay — remove them in the Uninstaller.", "{0}. Die App kommt in den Papierkorb und lässt sich wiederherstellen. Daten und Einstellungen in ~/Library bleiben — entferne sie in der Deinstallation.", "{0}. La app irá a la Papelera y se podrá recuperar. Los datos y ajustes en ~/Library se quedan: puedes quitarlos en el Desinstalador.", "{0}. Застосунок піде в Кошик, його можна буде повернути. Дані й налаштування в ~/Library залишаться — їх можна прибрати в «Деінсталяторі»."],
        "Безопасно": ["Safe", "Sicher", "Seguro", "Безпечно"],
        "Осторожно": ["Caution", "Vorsicht", "Precaución", "Обережно"],
        "Проверь вручную": ["Review manually", "Manuell prüfen", "Revisar a mano", "Перевір вручну"],
        "Настройки": ["Settings", "Einstellungen", "Ajustes", "Налаштування"],
        "Язык": ["Language", "Sprache", "Idioma", "Мова"],
        "Тема": ["Theme", "Design", "Tema", "Тема"],
        "Как в системе": ["System", "System", "Sistema", "Як у системі"],
        "Светлая": ["Light", "Hell", "Claro", "Світла"],
        "Тёмная": ["Dark", "Dunkel", "Oscuro", "Темна"],
        // — История, исключения, ИИ-кэши, iCloud, дубликаты —
        "iCloud: Документы": ["iCloud: Documents", "iCloud: Dokumente", "iCloud: Documentos", "iCloud: Документи"],
        "iCloud: Рабочий стол": ["iCloud: Desktop", "iCloud: Schreibtisch", "iCloud: Escritorio", "iCloud: Робочий стіл"],
        "{0} — приложение уже в Корзине. Здесь только его хвосты в ~/Library.": ["{0} — the app is already in the Trash. Only its leftovers in ~/Library are listed here.", "{0} — die App liegt schon im Papierkorb. Hier stehen nur ihre Reste in ~/Library.", "{0}: la app ya está en la Papelera. Aquí solo aparecen sus restos en ~/Library.", "{0} — застосунок уже в Кошику. Тут лише його залишки в ~/Library."],
        "Вернуть": ["Put back", "Zurücklegen", "Devolver", "Повернути"],
        "Возвращено": ["Restored", "Zurückgelegt", "Devuelto", "Повернуто"],
        "Возвращено: {0}": ["Restored: {0}", "Zurückgelegt: {0}", "Devuelto: {0}", "Повернуто: {0}"],
        "Всё, что ScreenWiper отправил в Корзину. Пока Корзина не очищена, любой файл можно вернуть на прежнее место.": ["Everything ScreenWiper moved to the Trash. Until the Trash is emptied, any file can be put back where it was.", "Alles, was ScreenWiper in den Papierkorb gelegt hat. Solange der Papierkorb nicht geleert ist, lässt sich jede Datei an ihren alten Ort zurücklegen.", "Todo lo que ScreenWiper movió a la Papelera. Mientras no la vacíes, cualquier archivo puede volver a su sitio.", "Усе, що ScreenWiper відправив у Кошик. Поки Кошик не очищено, будь-який файл можна повернути на попереднє місце."],
        "Добавить…": ["Add…", "Hinzufügen…", "Añadir…", "Додати…"],
        "Дубликаты": ["Duplicates", "Duplikate", "Duplicados", "Дублікати"],
        "Записей: {0}": ["Entries: {0}", "Einträge: {0}", "Entradas: {0}", "Записів: {0}"],
        "ИИ-модели и редакторы кода": ["AI models & code editors", "KI-Modelle & Code-Editoren", "Modelos de IA y editores de código", "ШІ-моделі та редактори коду"],
        "История": ["History", "Verlauf", "Historial", "Історія"],
        "Копии: {0}": ["Copies: {0}", "Kopien: {0}", "Copias: {0}", "Копії: {0}"],
        "Корзина очищена": ["Trash emptied", "Papierkorb geleert", "Papelera vaciada", "Кошик очищено"],
        "Кэш Hugging Face": ["Hugging Face cache", "Hugging-Face-Cache", "Caché de Hugging Face", "Кеш Hugging Face"],
        "Кэш Yarn. Пакеты скачаются заново при следующей установке.": ["Yarn cache. Packages will be downloaded again on the next install.", "Yarn-Cache. Pakete werden bei der nächsten Installation neu geladen.", "Caché de Yarn. Los paquetes se descargarán de nuevo en la próxima instalación.", "Кеш Yarn. Пакети завантажаться знову під час наступного встановлення."],
        "Кэш приложения {0}, пересоздаётся сам. Настройки, чаты и расширения не затрагиваются.": ["{0} cache, rebuilt automatically. Settings, chats and extensions are not touched.", "Cache von {0}, wird automatisch neu erstellt. Einstellungen, Chats und Erweiterungen bleiben unberührt.", "Caché de {0}, se vuelve a crear sola. Ajustes, chats y extensiones no se tocan.", "Кеш застосунку {0}, перестворюється сам. Налаштування, чати й розширення не зачіпаються."],
        "Кэш приложения {0}, пересоздаётся сам. Сейчас {0} запущено — закрой его перед очисткой.": ["{0} cache, rebuilt automatically. {0} is running right now — quit it before cleaning.", "Cache von {0}, wird automatisch neu erstellt. {0} läuft gerade — beende es vor dem Aufräumen.", "Caché de {0}, se vuelve a crear sola. {0} está abierta ahora: ciérrala antes de limpiar.", "Кеш застосунку {0}, перестворюється сам. Зараз {0} запущено — закрий його перед очищенням."],
        "Место освободится после очистки Корзины. До этого всё можно вернуть в разделе «История».": ["Space is freed once you empty the Trash. Until then, everything can be put back from History.", "Der Speicher wird frei, wenn du den Papierkorb leerst. Bis dahin lässt sich alles im Verlauf zurücklegen.", "El espacio se libera al vaciar la Papelera. Hasta entonces, todo se puede devolver desde el Historial.", "Місце звільниться після очищення Кошика. До того все можна повернути в розділі «Історія»."],
        "Модели LM Studio": ["LM Studio models", "LM-Studio-Modelle", "Modelos de LM Studio", "Моделі LM Studio"],
        "Модели Ollama": ["Ollama models", "Ollama-Modelle", "Modelos de Ollama", "Моделі Ollama"],
        "На старом месте уже есть файл с таким именем: {0}. Ничего не трогаю.": ["A file with this name already exists at the original location: {0}. Leaving everything as is.", "Am alten Ort liegt schon eine Datei mit diesem Namen: {0}. Ich ändere nichts.", "Ya hay un archivo con ese nombre en el lugar original: {0}. No toco nada.", "На старому місці вже є файл із такою назвою: {0}. Нічого не чіпаю."],
        "Не открывался {0} дн. Файл останется в iCloud и в Finder (со значком облака), а на Mac место освободится.": ["Not opened for {0} days. The file stays in iCloud and in Finder (with a cloud icon), and the space on your Mac is freed.", "Seit {0} Tagen nicht geöffnet. Die Datei bleibt in iCloud und im Finder (mit Wolkensymbol), der Platz auf dem Mac wird frei.", "Sin abrir desde hace {0} días. El archivo sigue en iCloud y en Finder (con un icono de nube) y se libera espacio en el Mac.", "Не відкривався {0} дн. Файл залишиться в iCloud і у Finder (зі значком хмари), а на Mac звільниться місце."],
        "Не удалось вернуть: {0}": ["Couldn't put back: {0}", "Zurücklegen fehlgeschlagen: {0}", "No se pudo devolver: {0}", "Не вдалося повернути: {0}"],
        "Никогда не трогать": ["Never touch", "Nie anfassen", "No tocar nunca", "Ніколи не чіпати"],
        "Общее хранилище пакетов pnpm. Пакеты скачаются заново при следующей установке.": ["Shared pnpm package store. Packages will be downloaded again on the next install.", "Gemeinsamer pnpm-Paketspeicher. Pakete werden bei der nächsten Installation neu geladen.", "Almacén compartido de paquetes de pnpm. Los paquetes se descargarán de nuevo en la próxima instalación.", "Спільне сховище пакетів pnpm. Пакети завантажаться знову під час наступного встановлення."],
        "Оставить только в iCloud": ["Keep only in iCloud", "Nur in iCloud behalten", "Dejar solo en iCloud", "Залишити лише в iCloud"],
        "Оставить только в iCloud: {0} объектов · {1}": ["Keep only in iCloud: {0} items · {1}", "Nur in iCloud behalten: {0} Objekte · {1}", "Dejar solo en iCloud: {0} elementos · {1}", "Залишити лише в iCloud: {0} об'єктів · {1}"],
        "Оставлено только в iCloud: {0} шт., освобождается {1}. Файлы на месте и скачаются, когда ты их откроешь.": ["Kept only in iCloud: {0} items, freeing {1}. The files are still there and download when you open them.", "Nur noch in iCloud: {0} Objekte, {1} werden frei. Die Dateien bleiben sichtbar und werden beim Öffnen geladen.", "Solo en iCloud: {0} elementos, se liberan {1}. Los archivos siguen ahí y se descargan al abrirlos.", "Залишено лише в iCloud: {0} шт., звільняється {1}. Файли на місці й завантажаться, коли ти їх відкриєш."],
        "Открыть Корзину": ["Open Trash", "Papierkorb öffnen", "Abrir Papelera", "Відкрити Кошик"],
        "Очистить историю": ["Clear history", "Verlauf löschen", "Borrar historial", "Очистити історію"],
        "Очистить историю?": ["Clear history?", "Verlauf löschen?", "¿Borrar el historial?", "Очистити історію?"],
        "Побайтно совпадает с {0}. Оригинал остаётся на месте.": ["Byte-for-byte identical to {0}. The original stays where it is.", "Byte für Byte identisch mit {0}. Das Original bleibt, wo es ist.", "Idéntico byte a byte a {0}. El original se queda donde está.", "Побайтово збігається з {0}. Оригінал лишається на місці."],
        "Пока ничего не удалялось": ["Nothing removed yet", "Noch nichts entfernt", "Aún no se ha eliminado nada", "Поки нічого не видалялося"],
        "Пока пусто. Добавь папку или выбери «Никогда не трогать» в меню по правому клику на файле.": ["Empty for now. Add a folder, or choose “Never touch” from the right-click menu on a file.", "Noch leer. Füge einen Ordner hinzu oder wähle „Nie anfassen“ im Rechtsklick-Menü einer Datei.", "Vacío por ahora. Añade una carpeta o elige «No tocar nunca» en el menú del clic derecho de un archivo.", "Поки порожньо. Додай папку або вибери «Ніколи не чіпати» в меню правого кліку на файлі."],
        "Показать в Корзине": ["Show in Trash", "Im Papierkorb zeigen", "Mostrar en la Papelera", "Показати в Кошику"],
        "Скачанные локальные модели ИИ. Если ими пользуешься, придётся скачать заново — это может занять часы.": ["Downloaded local AI models. If you use them, you'll have to download them again, which can take hours.", "Heruntergeladene lokale KI-Modelle. Wenn du sie nutzt, musst du sie neu laden, das kann Stunden dauern.", "Modelos de IA locales descargados. Si los usas, tendrás que volver a descargarlos, y puede tardar horas.", "Завантажені локальні моделі ШІ. Якщо ними користуєшся, доведеться завантажити знову — це може тривати години."],
        "Точные копии файлов (побайтно одинаковые) в Загрузках, Документах и на Рабочем столе. Один экземпляр всегда остаётся, отмечены только лишние копии.": ["Exact (byte-for-byte) copies of files in Downloads, Documents and on the Desktop. One copy always stays; only the extra ones are checked.", "Exakte (bytegleiche) Kopien von Dateien in Downloads, Dokumenten und auf dem Schreibtisch. Ein Exemplar bleibt immer, ausgewählt sind nur die überzähligen.", "Copias exactas (byte a byte) de archivos en Descargas, Documentos y el Escritorio. Siempre queda un ejemplar; solo se marcan las copias sobrantes.", "Точні копії файлів (побайтово однакові) у Завантаженнях, Документах і на Робочому столі. Один екземпляр завжди лишається, позначено лише зайві копії."],
        "УЖЕ В КОРЗИНЕ, ОСТАЛИСЬ ХВОСТЫ": ["IN THE TRASH, LEFTOVERS REMAIN", "IM PAPIERKORB, RESTE ÜBRIG", "EN LA PAPELERA, QUEDAN RESTOS", "УЖЕ В КОШИКУ, ЛИШИЛИСЯ ЗАЛИШКИ"],
        "Файла уже нет в Корзине — вероятно, Корзину очистили.": ["The file is no longer in the Trash — it was probably emptied.", "Die Datei ist nicht mehr im Papierkorb — er wurde wohl geleert.", "El archivo ya no está en la Papelera; probablemente se vació.", "Файлу вже немає в Кошику — мабуть, Кошик очистили."],
        "Файлы в Корзине останутся, но вернуть их из ScreenWiper уже не получится — только вручную из Корзины.": ["Files stay in the Trash, but you won't be able to put them back from ScreenWiper — only manually from the Trash.", "Die Dateien bleiben im Papierkorb, lassen sich aber nicht mehr über ScreenWiper zurücklegen — nur manuell aus dem Papierkorb.", "Los archivos seguirán en la Papelera, pero ya no podrás devolverlos desde ScreenWiper, solo a mano desde la Papelera.", "Файли залишаться в Кошику, але повернути їх зі ScreenWiper уже не вийде — лише вручну з Кошика."],
        "Файлы из iCloud Drive, которые лежат на Mac, но не открывались 60+ дней. Можно оставить их только в облаке: ничего не удаляется, файл скачается снова, когда ты его откроешь.": ["iCloud Drive files stored on this Mac that haven't been opened for 60+ days. You can keep them only in the cloud: nothing is deleted, and a file downloads again when you open it.", "iCloud-Drive-Dateien, die auf dem Mac liegen, aber seit 60+ Tagen nicht geöffnet wurden. Du kannst sie nur in der Cloud behalten: Nichts wird gelöscht, beim Öffnen wird die Datei wieder geladen.", "Archivos de iCloud Drive guardados en el Mac que no se abren desde hace 60+ días. Puedes dejarlos solo en la nube: no se borra nada y el archivo se descarga de nuevo al abrirlo.", "Файли з iCloud Drive, які лежать на Mac, але не відкривалися 60+ днів. Можна залишити їх лише в хмарі: нічого не видаляється, файл завантажиться знову, коли ти його відкриєш."],
        "Файлы останутся в iCloud Drive и в Finder, но перестанут занимать место на Mac. Открыл — скачались заново.": ["Files stay in iCloud Drive and in Finder but stop taking up space on your Mac. Open one and it downloads again.", "Die Dateien bleiben in iCloud Drive und im Finder, belegen aber keinen Platz mehr auf dem Mac. Beim Öffnen werden sie neu geladen.", "Los archivos siguen en iCloud Drive y en Finder, pero dejan de ocupar espacio en el Mac. Al abrirlos, se descargan de nuevo.", "Файли залишаться в iCloud Drive і у Finder, але не займатимуть місця на Mac. Відкрив — завантажилися знову."],
        "Что произойдёт и оставить в iCloud…": ["What will happen & keep in iCloud…", "Was passiert & in iCloud behalten…", "Qué pasará y dejar en iCloud…", "Що станеться і залишити в iCloud…"],
        "Эти файлы и папки не попадут ни в один список: ни на удаление, ни на перемещение.": ["These files and folders never show up in any list, neither for removal nor for moving.", "Diese Dateien und Ordner erscheinen in keiner Liste, weder zum Löschen noch zum Verschieben.", "Estos archivos y carpetas no aparecerán en ninguna lista, ni para eliminar ni para mover.", "Ці файли й папки не потраплять у жоден список: ні на видалення, ні на переміщення."],
    ]
}
