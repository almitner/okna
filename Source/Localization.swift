import Foundation

enum MenuLanguage {
    case english, russian

    init(preferredLanguages: [String]) {
        let primary = preferredLanguages.first.map { Locale(identifier: $0).language.languageCode?.identifier }
        self = primary == "ru" ? .russian : .english
    }

    static let current = MenuLanguage(preferredLanguages: Locale.preferredLanguages)
}

func localized(_ english: String, _ russian: String) -> String {
    MenuLanguage.current == .russian ? russian : english
}
