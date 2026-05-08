import Foundation

struct OpenAITranscriptionService {
    func transcribe(fileURL: URL, apiKey: String, model: String, prompt: String) async throws -> String {
        let boundary = "VoiceKeyBoundary-\(UUID().uuidString)"
        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/audio/transcriptions")!)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        let audio = try Data(contentsOf: fileURL)
        let body = MultipartBody(boundary: boundary)
            .field(name: "model", value: model)
            .field(name: "response_format", value: "text")
            .field(name: "prompt", value: prompt)
            .file(name: "file", filename: "dictation.m4a", mimeType: "audio/mp4", data: audio)
            .data

        let session = URLSession(configuration: Self.sessionConfiguration)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.upload(for: request, from: body)
        } catch {
            throw Self.userFacingNetworkError(error)
        }
        guard let http = response as? HTTPURLResponse else {
            throw VoiceKeyError.transcriptionFailed("OpenAI returned a non-HTTP response.")
        }

        guard (200..<300).contains(http.statusCode) else {
            let message = OpenAIErrorResponse.message(from: data) ?? "OpenAI transcription failed with HTTP \(http.statusCode)."
            throw VoiceKeyError.transcriptionFailed(message)
        }

        let text = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !text.isEmpty else {
            throw VoiceKeyError.transcriptionFailed("OpenAI returned an empty transcript.")
        }
        return text
    }
}

private extension OpenAITranscriptionService {
    static var sessionConfiguration: URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 180
        configuration.timeoutIntervalForResource = 300
        configuration.waitsForConnectivity = true
        return configuration
    }

    static func userFacingNetworkError(_ error: Error) -> Error {
        guard let urlError = error as? URLError else {
            return VoiceKeyError.transcriptionFailed("OpenAI transcription failed due to a network error. The latest recording was cached and can be retried.")
        }

        switch urlError.code {
        case .timedOut:
            return VoiceKeyError.transcriptionFailed("OpenAI transcription timed out. The latest recording was cached and can be retried.")
        case .notConnectedToInternet, .networkConnectionLost, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed:
            return VoiceKeyError.transcriptionFailed("OpenAI transcription could not reach the network. The latest recording was cached and can be retried.")
        default:
            return VoiceKeyError.transcriptionFailed("OpenAI transcription failed: \(urlError.localizedDescription). The latest recording was cached and can be retried.")
        }
    }
}

private struct OpenAIErrorResponse: Decodable {
    struct APIError: Decodable {
        let message: String?
    }

    let error: APIError?

    static func message(from data: Data) -> String? {
        guard let decoded = try? JSONDecoder().decode(OpenAIErrorResponse.self, from: data),
              let message = decoded.error?.message,
              !message.isEmpty else {
            return nil
        }
        return message
    }
}

private struct MultipartBody {
    let boundary: String
    private(set) var data = Data()

    func field(name: String, value: String) -> MultipartBody {
        var copy = self
        copy.data.appendString("--\(boundary)\r\n")
        copy.data.appendString("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n")
        copy.data.appendString("\(value)\r\n")
        return copy
    }

    func file(name: String, filename: String, mimeType: String, data fileData: Data) -> MultipartBody {
        var copy = self
        copy.data.appendString("--\(boundary)\r\n")
        copy.data.appendString("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\n")
        copy.data.appendString("Content-Type: \(mimeType)\r\n\r\n")
        copy.data.append(fileData)
        copy.data.appendString("\r\n")
        copy.data.appendString("--\(boundary)--\r\n")
        return copy
    }
}

private extension Data {
    mutating func appendString(_ value: String) {
        append(Data(value.utf8))
    }
}
