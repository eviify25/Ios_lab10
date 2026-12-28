import Foundation
import Testing
@testable import Lab10

@MainActor
struct CatCatalogViewModelTests {
    @Test func loadsGalleryOnceUntilRefresh() async throws {
        let url = try #require(URL(string: "https://example.test/cat.jpg"))
        let api = CatalogAPIStub(photos: .success([CatPhoto(id: "cat", url: url)]))
        let model = CatCatalogViewModel(api: api, keyStore: MemoryKeyStore())

        await model.loadGallery()
        await model.loadGallery()
        let firstCount = await api.photoRequests
        #expect(firstCount == 1)
        guard case .loaded(let photos) = model.gallery else {
            Issue.record("Expected a loaded gallery")
            return
        }
        #expect(photos.map(\.id) == ["cat"])

        model.refreshGallery()
        #expect(model.galleryRequestID == 1)
        await model.loadGallery()
        let refreshedCount = await api.photoRequests
        #expect(refreshedCount == 2)
    }

    @Test func showsGalleryFailureForTransportError() async {
        let api = CatAPI { _ in throw URLError(.notConnectedToInternet) }
        let model = CatCatalogViewModel(api: api, keyStore: MemoryKeyStore())

        await model.loadGallery()

        guard case .failed(let message) = model.gallery else {
            Issue.record("Expected a failed gallery")
            return
        }
        #expect(!message.isEmpty)
    }

    @Test func loadsNoBreedsUntilAValidKeyIsSaved() async throws {
        let api = CatalogAPIStub(breeds: .success([breed("beng", "Bengal"), breed("abys", "Abyssinian")]))
        let store = MemoryKeyStore()
        let model = CatCatalogViewModel(api: api, keyStore: store)

        await model.loadBreeds()
        let initialRequests = await api.breedKeys
        #expect(initialRequests.isEmpty)
        #expect(!model.hasAPIKey)

        try model.saveAPIKey("  unit-test-key\n")
        #expect(store.key == "unit-test-key")
        #expect(model.hasAPIKey)
        #expect(model.breedsRequestID == 1)

        await model.loadBreeds()
        await model.loadBreeds()
        let savedRequests = await api.breedKeys
        #expect(savedRequests == ["unit-test-key"])
        guard case .loaded(let breeds) = model.breedList else {
            Issue.record("Expected a loaded catalog")
            return
        }
        #expect(breeds.map(\.name) == ["Abyssinian", "Bengal"])
        #expect(model.matchingBreeds(breeds, query: "  BENG ").map(\.id) == ["beng"])
        #expect(model.matchingBreeds(breeds, query: "  ").count == 2)
        #expect(model.matchingBreeds(breeds, query: "unknown").isEmpty)
    }

    @Test(arguments: ["", "  ", "a b", "line\nbreak"])
    func rejectsInvalidKeyWithoutReplacingExistingKey(_ value: String) {
        let store = MemoryKeyStore(key: "original-key")
        let model = CatCatalogViewModel(api: CatalogAPIStub(), keyStore: store)

        #expect(throws: CatAPIKeyStore.KeyError.self) { try model.saveAPIKey(value) }
        #expect(store.key == "original-key")
        #expect(model.breedsRequestID == 0)
    }

    @Test func keepsExistingKeyOnStorageFailure() async {
        let store = MemoryKeyStore(key: "original-key", writeFails: true)
        let api = CatalogAPIStub()
        let model = CatCatalogViewModel(api: api, keyStore: store)

        #expect(throws: CatAPIKeyStore.KeyError.self) { try model.saveAPIKey("new-key") }
        await model.loadBreeds()
        let keys = await api.breedKeys

        #expect(keys == ["original-key"])
        #expect(model.breedsRequestID == 0)
    }

    @Test func reportsBreedAuthorizationErrorAndCanRetry() async {
        let api = CatalogAPIStub(breeds: .failure(.authenticationRequired))
        let model = CatCatalogViewModel(api: api, keyStore: MemoryKeyStore(key: "test-key"))

        await model.loadBreeds()

        guard case .failed(let message) = model.breedList else {
            Issue.record("Expected an authorization error")
            return
        }
        #expect(!message.isEmpty)
        model.retryBreeds()
        #expect(model.breedsRequestID == 1)
        await model.loadBreeds()
        let keys = await api.breedKeys
        #expect(keys == ["test-key", "test-key"])
    }

    @Test func requestsBreedPhotoAfterAKeyIsAvailable() async throws {
        let photo = try #require(URL(string: "https://example.test/beng.jpg"))
        let api = CatalogAPIStub(breedPhoto: photo)
        let model = CatCatalogViewModel(api: api, keyStore: MemoryKeyStore())

        let withoutKey = await model.photoURL(for: "beng")
        #expect(withoutKey == nil)
        try model.saveAPIKey("test-key")
        let withKey = await model.photoURL(for: "beng")
        let requests = await api.photoBreedIDs
        #expect(withKey == photo)
        #expect(requests == ["beng"])
    }

    private func breed(_ id: String, _ name: String) -> CatBreed {
        CatBreed(id: id, name: name, origin: nil, temperament: nil, lifeSpan: nil, description: nil, image: nil)
    }
}

private actor CatalogAPIStub: CatAPIProviding {
    private(set) var photoRequests = 0
    private(set) var breedKeys: [String] = []
    private(set) var photoBreedIDs: [String] = []

    let photoResult: Result<[CatPhoto], CatAPIError>
    let breedResult: Result<[CatBreed], CatAPIError>
    let breedPhoto: URL?

    init(
        photos: Result<[CatPhoto], CatAPIError> = .success([]),
        breeds: Result<[CatBreed], CatAPIError> = .success([]),
        breedPhoto: URL? = nil
    ) {
        self.photoResult = photos
        self.breedResult = breeds
        self.breedPhoto = breedPhoto
    }

    func photos() async throws -> [CatPhoto] {
        photoRequests += 1
        return try photoResult.get()
    }

    func breeds(apiKey: String) async throws -> [CatBreed] {
        breedKeys.append(apiKey)
        return try breedResult.get()
    }

    func photoURL(breedID: String, apiKey: String) async throws -> URL? {
        photoBreedIDs.append(breedID)
        return breedPhoto
    }
}

private final class MemoryKeyStore: CatAPIKeyStoring {
    private(set) var key: String?
    let writeFails: Bool

    init(key: String? = nil, writeFails: Bool = false) {
        self.key = key
        self.writeFails = writeFails
    }

    func read() -> String? { key }

    func save(_ key: String) throws {
        guard !writeFails else { throw CatAPIKeyStore.KeyError.saveFailed }
        self.key = key
    }
}
