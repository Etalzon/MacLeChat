/// Utils/DuckDuckGoSearchService.swift

import Foundation

struct DuckDuckGoSearchResult {
    let title: String
    let url: URL
    let snippet: String
}

enum DuckDuckGoSearchService {
    static func search(query: String) async throws -> [DuckDuckGoSearchResult] {
        // MARK: Search full query
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }

        guard var components = URLComponents(string: "https://html.duckduckgo.com/html/") else {
            throw SearchError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        guard let url = components.url else {
            throw SearchError.invalidURL
        }

        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("Mozilla/5.0 (MacLeChat)", forHTTPHeaderField: "User-Agent")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw SearchError.network(NetworkErrorMessage.describe(error, service: "La recherche DuckDuckGo"))
        }
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else {
            throw SearchError.invalidResponse
        }
        guard let html = String(data: data, encoding: .utf8) else {
            throw SearchError.invalidResponse
        }

        let titlesAndLinks = matches(
            in: html,
            pattern: #"(?is)<a(?=[^>]*class=["'][^"']*result__a)[^>]*href=["']([^"']+)["'][^>]*>(.*?)</a>"#
        )
        let snippets = matches(
            in: html,
            pattern: #"(?is)<a(?=[^>]*class=["'][^"']*result__snippet)[^>]*>(.*?)</a>"#
        )

        return titlesAndLinks.prefix(5).enumerated().compactMap { index, match in
            guard match.count > 2,
                  let resultURL = destinationURL(from: decodeHTML(match[1])) else { return nil }
            let title = plainText(from: match[2])
            guard !title.isEmpty else { return nil }
            let snippet = index < snippets.count ? plainText(from: snippets[index].last ?? "") : ""

            return DuckDuckGoSearchResult(title: title, url: resultURL, snippet: snippet)
        }
    }

    private static func matches(in text: String, pattern: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..., in: text)

        return regex.matches(in: text, range: range).map { match in
            (0..<match.numberOfRanges).map { index in
                guard let range = Range(match.range(at: index), in: text) else { return "" }
                return String(text[range])
            }
        }
    }

    private static func destinationURL(from href: String) -> URL? {
        guard let url = URL(string: href, relativeTo: URL(string: "https://duckduckgo.com"))?.absoluteURL else {
            return nil
        }

        if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let destination = components.queryItems?.first(where: { $0.name == "uddg" })?.value,
           let decodedURL = URL(string: destination),
           decodedURL.scheme == "https" || decodedURL.scheme == "http" {
            return decodedURL
        }

        guard url.scheme == "https" || url.scheme == "http",
              url.host != "duckduckgo.com",
              url.host != "html.duckduckgo.com" else { return nil }
        return url
    }

    private static func plainText(from html: String) -> String {
        let withoutTags = html.replacingOccurrences(
            of: #"(?is)<[^>]+>"#,
            with: " ",
            options: .regularExpression
        )
        return decodeHTML(withoutTags)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeHTML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }

    private enum SearchError: LocalizedError {
        case invalidURL
        case invalidResponse
        case network(String)

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Impossible de préparer la recherche DuckDuckGo."
            case .invalidResponse:
                return "DuckDuckGo a renvoyé une réponse invalide."
            case .network(let message):
                return message
            }
        }
    }
}
