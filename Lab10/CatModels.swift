import Foundation

enum CatAPIError: LocalizedError, Equatable {
    case authenticationRequired
    case rateLimited
    case httpStatus(Int)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .authenticationRequired:
            return "The Cat API відхилив ключ. Перевірте його або введіть новий."
        case .rateLimited:
            return "Перевищено ліміт запитів. Спробуйте трохи пізніше."
        case .httpStatus(let status):
            return "Сервер повернув помилку HTTP \(status)."
        case .invalidResponse:
            return "Відповідь The Cat API має неочікуваний формат."
        }
    }
}

struct CatPhoto: Decodable, Identifiable, Sendable {
    let id: String
    let url: URL
}

struct CatBreed: Decodable, Identifiable, Sendable {
    struct ReferenceImage: Decodable, Sendable {
        let url: URL?
    }

    let id: String
    let name: String
    let origin: String?
    let temperament: String?
    let lifeSpan: String?
    let description: String?
    let image: ReferenceImage?

    enum CodingKeys: String, CodingKey {
        case id, name, origin, temperament, description, image
        case lifeSpan = "life_span"
    }
}
