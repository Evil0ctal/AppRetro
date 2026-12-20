import Foundation

/// iOS-14-compatible `data(for:)`. The native async method is iOS 15+,
/// so we wrap `dataTask(with:completionHandler:)` in a continuation.
/// On iOS 15+ this silently defers to the system method via `@available`.
extension URLSession {
    func fetchData(for request: URLRequest) async throws -> (Data, URLResponse) {
        if #available(iOS 15.0, *) {
            return try await data(for: request)
        } else {
            return try await withCheckedThrowingContinuation { continuation in
                let task = dataTask(with: request) { data, response, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else if let data, let response {
                        continuation.resume(returning: (data, response))
                    } else {
                        continuation.resume(throwing: URLError(.badServerResponse))
                    }
                }
                task.resume()
            }
        }
    }
}
