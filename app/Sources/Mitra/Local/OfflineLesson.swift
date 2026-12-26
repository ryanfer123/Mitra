import Foundation

/// Generated once from the same scene definitions as the online helper.
struct OfflineLesson: Decodable {
    struct Scene: Decodable {
        let lines: [String]
        let speech: [String]
    }
    let title: String
    let hindiTitle: String
    let en: Scene
    let hi: Scene

    private static let library: [OfflineLesson] = {
        guard let url = Bundle.main.url(forResource: "lessons", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([OfflineLesson].self, from: data)) ?? []
    }()

    static var topics: [String] { ["Saturn"] + library.map(\.title) }

    static func match(_ input: String) -> (OfflineLesson, Bool)? {
        let text = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        let subject = text.replacingOccurrences(of: "जल चक्र", with: "water cycle").replacingOccurrences(of: "explain the water cycle", with: "water cycle")
            .replacingOccurrences(of: #"^(?:(?:show|draw|make|build|render|animate) (?:me )?)?(?:(?:the|a|an) )?(?:(?:3[ -]?d|three dimensional) )?(?:model of (?:the |a |an )?)?"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?: in 3[ -]?d)?(?: in (?:english|hindi))?$"#, with: "", options: .regularExpression)
        let formulas = ["h2o":"water molecule", "h₂o":"water molecule", "co2":"carbon dioxide molecule",
                        "co₂":"carbon dioxide molecule", "ch4":"methane molecule", "ch₄":"methane molecule"]
        let orbit = ["moon orbiting earth in 3d", "moon orbiting earth", "how the moon orbits earth,", "how the moon orbits earth", "moon orbiting the earth", "earth-moon system", "earth and the moon", "पृथ्वी और चाँद दिखाओ"]
        guard let lesson = library.first(where: { $0.title.lowercased() == (orbit.contains(subject) ? "earth and moon" : (formulas[subject] ?? subject)) }) else { return nil }
        return (lesson, text.hasSuffix("in hindi") || text.contains("पृथ्वी") || text.contains("जल चक्र"))
    }
}
