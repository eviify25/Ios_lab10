import Foundation
import Testing
@testable import Lab10

struct CatAPITests {
    @Test func requestsPublicGalleryAndDecodesPhoto() async throws {
        let api = CatAPI { request in
            let url = try #require(request.url)
            let components = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
            #expect(components.scheme == "https")
            #expect(components.host == "api.thecatapi.com")
            #expect(components.path == "/v1/images/search")
            #expect(components.queryItems?.contains(URLQueryItem(name: "limit", value: "10")) == true)
            #expect(components.queryItems?.contains(URLQueryItem(name: "mime_types", value: "jpg,png")) == true)
            #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
            #expect(request.value(forHTTPHeaderField: "x-api-key") == nil)
            let json = """
            [{"id":"cat-photo","url":"https://example.test/cat.jpg"}]
            """
            return try httpResponse(for: request, body: json)
        }

        let photos = try await api.photos()
        #expect(photos.count == 1)
        #expect(photos.first?.id == "cat-photo")
        #expect(photos.first?.url.absoluteString == "https://example.test/cat.jpg")
    }

    @Test func sendsKeyAndDecodesOptionalBreedFields() async throws {
        let api = CatAPI { request in
            #expect(request.url?.path == "/v1/breeds")
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "test-key")
            let json = """
            [{"id":"beng","name":"Bengal","life_span":"12-15"}]
            """
            return try httpResponse(for: request, body: json)
        }

        let breeds = try await api.breeds(apiKey: "test-key")
        #expect(breeds.first?.name == "Bengal")
        #expect(breeds.first?.lifeSpan == "12-15")
        #expect(breeds.first?.image?.url == nil)
    }

    @Test func filtersBreedPhotoAndHandlesEmptyResponse() async throws {
        let api = CatAPI { request in
            let url = try #require(request.url)
            let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            #expect(url.path == "/v1/images/search")
            #expect(query?.contains(URLQueryItem(name: "breed_ids", value: "beng & friends")) == true)
            #expect(query?.contains(URLQueryItem(name: "limit", value: "1")) == true)
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "test-key")
            return try httpResponse(for: request)
        }

        let photo = try await api.photoURL(breedID: "beng & friends", apiKey: "test-key")
        #expect(photo == nil)
    }

    @Test(arguments: [401, 403, 429, 503])
    func mapsHTTPFailure(_ status: Int) async {
        let api = CatAPI { request in try httpResponse(for: request, status: status) }
        let expected: CatAPIError
        switch status {
        case 401, 403: expected = .authenticationRequired
        case 429: expected = .rateLimited
        default: expected = .httpStatus(status)
        }

        await #expect(throws: expected) { _ = try await api.photos() }
    }

    @Test func treatsMalformedJSONAsInvalidResponse() async {
        let api = CatAPI { request in try httpResponse(for: request, body: "{}") }
        await #expect(throws: CatAPIError.invalidResponse) { _ = try await api.photos() }
    }

    @Test func rejectsNonHTTPResponse() async {
        let api = CatAPI { request in
            let url = try #require(request.url)
            let response = URLResponse(url: url, mimeType: "application/json", expectedContentLength: 2, textEncodingName: nil)
            return (Data("[]".utf8), response)
        }

        await #expect(throws: CatAPIError.invalidResponse) { _ = try await api.photos() }
    }

    @Test func preservesTransportError() async {
        let api = CatAPI { _ in throw URLError(.notConnectedToInternet) }
        await #expect(throws: URLError.self) { _ = try await api.photos() }
    }
}

private func httpResponse(
    for request: URLRequest,
    status: Int = 200,
    body: String = "[]"
) throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
    return (Data(body.utf8), response)
}
