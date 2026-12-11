import Foundation

enum Language: String, CaseIterable, Identifiable {
    case en
    case ru

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .en: return "English"
        case .ru: return "Русский"
        }
    }
}

enum L {
    /// Returns the localized string for the current app language.
    @MainActor
    static func t(_ key: String, _ args: CVarArg...) -> String {
        let lang = AppSettings.shared.language
        let format = table[lang]?[key] ?? table[.en]?[key] ?? key
        return args.isEmpty ? format : String(format: format, arguments: args)
    }

    private static let table: [Language: [String: String]] = [
        .en: [
            "menu.show": "Show Hidden Icons",
            "menu.hide": "Hide Icons",
            "menu.settings": "Settings…",
            "menu.checkUpdates": "Check for Updates…",
            "menu.installUpdate": "Install Update (%@)",
            "menu.quit": "Quit Toolbar Hider",

            "settings.title": "Toolbar Hider",
            "settings.general": "General",
            "settings.language": "Language",
            "settings.launchAtLogin": "Launch at login",
            "settings.autoHideDelay": "Hide after the cursor leaves",
            "settings.seconds": "%@ s",
            "settings.updates": "Updates",
            "settings.accessibility": "Accessibility",
            "settings.accessibilityGranted": "Access granted: icons that don't fit are shown via the system «.",
            "settings.accessibilityMissing": "Without access, hidden icons appear only when the menu bar has free space.",
            "settings.accessibilityGrant": "Grant Access…",
            "settings.autoCheck": "Check for updates automatically",
            "settings.version": "Version %@ (%@)",
            "settings.checkNow": "Check Now",
            "settings.install": "Install Update",
            "settings.howto": "How to use",
            "settings.howtoText": "Hold ⌘ over the menu bar — the │ divider appears. ⌘-drag icons to the left of it — they will be hidden. Click the Toolbar Hider icon to show them; move the cursor away from the menu bar and they hide again. Right-click the icon to open the menu.",

            "update.checking": "Checking…",
            "update.upToDate": "You're up to date.",
            "update.available": "Update available: %@",
            "update.fetch": "Downloading source…",
            "update.build": "Building…",
            "update.install": "Installing and restarting…",
            "update.failed": "Update failed: %@",
            "update.notWritable": "no write access to %@",

            "alert.update.title": "Update available",
            "alert.update.text": "A new version (%@) was pushed to main. Install it now? The app will be rebuilt from source and restarted.",
            "alert.update.install": "Install",
            "alert.update.later": "Later",
            "alert.upToDate.title": "You're up to date",
            "alert.upToDate.text": "Toolbar Hider %@ is the latest version.",
            "alert.failed.title": "Update check failed",
            "alert.ok": "OK",

            "login.error": "Couldn't change the login item: %@",
            "tooltip.toggle": "Toolbar Hider — click to show or hide icons",
            "tooltip.separator": "⌘-drag icons to the left of this line to hide them",
        ],
        .ru: [
            "menu.show": "Показать скрытые иконки",
            "menu.hide": "Скрыть иконки",
            "menu.settings": "Настройки…",
            "menu.checkUpdates": "Проверить обновления…",
            "menu.installUpdate": "Установить обновление (%@)",
            "menu.quit": "Выйти из Toolbar Hider",

            "settings.title": "Toolbar Hider",
            "settings.general": "Основные",
            "settings.language": "Язык",
            "settings.launchAtLogin": "Запускать при входе в систему",
            "settings.autoHideDelay": "Скрывать после ухода курсора",
            "settings.seconds": "%@ с",
            "settings.updates": "Обновления",
            "settings.accessibility": "Универсальный доступ",
            "settings.accessibilityGranted": "Доступ есть: иконки, которым не хватает места, показываются через системный «.",
            "settings.accessibilityMissing": "Без доступа скрытые иконки появятся, только если в строке меню есть свободное место.",
            "settings.accessibilityGrant": "Дать доступ…",
            "settings.autoCheck": "Проверять обновления автоматически",
            "settings.version": "Версия %@ (%@)",
            "settings.checkNow": "Проверить",
            "settings.install": "Установить обновление",
            "settings.howto": "Как пользоваться",
            "settings.howtoText": "Зажмите ⌘ над строкой меню — появится разделитель │. Перетащите иконки с ⌘ левее него — они скроются. Нажмите на иконку Toolbar Hider, чтобы показать их; уведите курсор из строки меню — они снова скроются. Правый клик по иконке открывает меню.",

            "update.checking": "Проверка…",
            "update.upToDate": "Установлена последняя версия.",
            "update.available": "Доступно обновление: %@",
            "update.fetch": "Загрузка исходников…",
            "update.build": "Сборка…",
            "update.install": "Установка и перезапуск…",
            "update.failed": "Ошибка обновления: %@",
            "update.notWritable": "нет прав на запись в %@",

            "alert.update.title": "Доступно обновление",
            "alert.update.text": "В main запушена новая версия (%@). Установить сейчас? Приложение будет пересобрано из исходников и перезапущено.",
            "alert.update.install": "Установить",
            "alert.update.later": "Позже",
            "alert.upToDate.title": "Обновлений нет",
            "alert.upToDate.text": "Toolbar Hider %@ — последняя версия.",
            "alert.failed.title": "Не удалось проверить обновления",
            "alert.ok": "OK",

            "login.error": "Не удалось изменить автозапуск: %@",
            "tooltip.toggle": "Toolbar Hider — нажмите, чтобы показать или скрыть иконки",
            "tooltip.separator": "Перетащите иконки с ⌘ левее этой линии, чтобы скрыть их",
        ],
    ]
}

extension Notification.Name {
    static let languageChanged = Notification.Name("ToolbarHider.languageChanged")
}
