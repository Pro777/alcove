import Foundation
import Testing
@testable import Alcove

@Suite(.serialized)
struct AlcoveClientTests {
    @Test
    func decodesCanonicalSearchResponse() async throws {
        let session = makeSession { request in
            #expect(request.url?.path == "/api/search")
            return (200, """
            {
              "mode": "hybrid",
              "results": [{
                "id": "result-1",
                "title": "Rural Broadband Act",
                "excerpt": "Expands broadband access.",
                "source": "bill.xml",
                "source_url": "https://example.gov/bill",
                "collection": "congress_summaries",
                "score": 0.88,
                "metadata": {"congress": "118"}
              }]
            }
            """)
        }

        let response = try await AlcoveClient(session: session).search(
            instance: .congressDemo,
            query: "rural broadband",
            mode: .hybrid
        )

        #expect(response.results.count == 1)
        #expect(response.results[0].title == "Rural Broadband Act")
        #expect(response.results[0].metadata["congress"] == "118")
    }

    @Test
    func fallsBackToLegacyQueryResponse() async throws {
        let session = makeSession { request in
            if request.url?.path == "/api/search" {
                return (405, "{}")
            }
            #expect(request.url?.path == "/query")
            return (200, """
            {
              "ids": [["bill-1"]],
              "documents": [["A bill about rural broadband."]],
              "metadatas": [[{
                "title": "Rural Broadband Act",
                "source": "bill.xml",
                "url": "https://example.gov/bill",
                "collection": "congress_summaries",
                "congress": 118,
                "is_summary": true
              }]],
              "distances": [[0.2]],
              "requested_mode": "hybrid",
              "search_mode": "semantic",
              "notice": "Hybrid unavailable; using semantic search."
            }
            """)
        }

        let response = try await AlcoveClient(session: session).search(
            instance: .congressDemo,
            query: "rural broadband",
            mode: .hybrid
        )

        #expect(response.results[0].id == "bill-1")
        #expect(response.results[0].score == 0.8)
        #expect(response.results[0].metadata["congress"] == "118")
        #expect(response.results[0].metadata["is_summary"] == "true")
        #expect(response.effectiveMode == .semantic)
        #expect(response.notice != nil)
    }

    private func makeSession(
        handler: @escaping @Sendable (URLRequest) throws -> (Int, String)
    ) -> URLSession {
        URLProtocolStub.handler = handler
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [URLProtocolStub.self]
        return URLSession(configuration: configuration)
    }
}

private final class URLProtocolStub: URLProtocol, @unchecked Sendable {
    static nonisolated(unsafe) var handler: (@Sendable (URLRequest) throws -> (Int, String))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (statusCode, body) = try handler(request)
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
