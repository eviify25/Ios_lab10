import Foundation

protocol CatAPIProviding: Sendable {
    func photos() async throws -> [CatPhoto]
    func breeds(apiKey: String) async throws -> [CatBreed]
    func photoURL(breedID: String, apiKey: String) async throws -> URL?
}

final class CatAPI: CatAPIProviding {
    typealias Loader = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    private let load: Loader

    init(load: @escaping Loader = { request in try await URLSession.shared.data(for: request) }) {
        self.load = load
    }

    func photos() async throws -> [CatPhoto] {
        try await get(
            [CatPhoto].self,
            path: "/v1/images/search",
            query: [
                URLQueryItem(name: "limit", value: "10"),
                URLQueryItem(name: "mime_types", value: "jpg,png")
            ]
        )
    }

    func breeds(apiKey: String) async throws -> [CatBreed] {
        try await get([CatBreed].self, path: "/v1/breeds", apiKey: apiKey)
    }

    func photoURL(breedID: String, apiKey: String) async throws -> URL? {
        let photos = try await get(
            [CatPhoto].self,
            path: "/v1/images/search",
            query: [
                URLQueryItem(name: "breed_ids", value: breedID),
                URLQueryItem(name: "limit", value: "1")
            ],
            apiKey: apiKey
        )
        return photos.first?.url
    }

    private func get<Value: Decodable>(
        _ type: Value.Type,
        path: String,
        query: [URLQueryItem] = [],
        apiKey: String? = nil
    ) async throws -> Value {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.thecatapi.com"
        components.path = path
        components.queryItems = query.isEmpty ? nil : query
        guard let url = components.url else { throw CatAPIError.invalidResponse }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let apiKey {
            request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        }

        let (data, response) = try await load(request)
        guard let response = response as? HTTPURLResponse else { throw CatAPIError.invalidResponse }

        switch response.statusCode {
        case 200...299:
            do {
                return try JSONDecoder().decode(type, from: data)
            } catch {
                throw CatAPIError.invalidResponse
            }
        case 401, 403:
            throw CatAPIError.authenticationRequired
        case 429:
            throw CatAPIError.rateLimited
        default:
            throw CatAPIError.httpStatus(response.statusCode)
        }
    }
}
