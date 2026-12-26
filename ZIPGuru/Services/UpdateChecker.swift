import Foundation

/// Checks GitHub Releases for a newer ZIPGuru version.
/// Uses the public GitHub API; no account or token needed.
final class UpdateChecker {

    enum Result {
        case upToDate(latestVersion: String)
        case updateAvailable(version: String, releaseURL: URL, notes: String)
        case noReleaseYet
        case failed(message: String)
    }

    private let latestReleaseURL = URL(
        string: "https://api.github.com/repos/hackingoftheworld/ZIPGuru/releases/latest"
    )!

    func check(completion: @escaping (Result) -> Void) {
        var request = URLRequest(url: latestReleaseURL)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("ZIPGuru/\(AppVersion.version)", forHTTPHeaderField: "User-Agent")
        request.timeoutInterval = 20

        URLSession.shared.dataTask(with: request) { data, response, error in
            let finish: (Result) -> Void = { result in
                DispatchQueue.main.async { completion(result) }
            }

            if let error = error {
                let nsError = error as NSError
                if nsError.domain == NSURLErrorDomain
                    && (nsError.code == NSURLErrorNotConnectedToInternet
                        || nsError.code == NSURLErrorNetworkConnectionLost) {
                    finish(.failed(message: "No internet connection. "
                        + "Connect to the internet and try again."))
                } else {
                    finish(.failed(message: "Could not check for updates. "
                        + "Please try again later."))
                }
                return
            }

            guard let http = response as? HTTPURLResponse else {
                finish(.failed(message: "Could not check for updates. "
                    + "Please try again later."))
                return
            }

            // GitHub returns 404 when the repo has no published release yet.
            if http.statusCode == 404 {
                finish(.noReleaseYet)
                return
            }
            guard http.statusCode == 200, let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data),
                  let dict = json as? [String: Any],
                  let tag = dict["tag_name"] as? String else {
                finish(.failed(message: "Could not read update information. "
                    + "Please try again later."))
                return
            }

            let latestVersion = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
            let notes = (dict["body"] as? String) ?? ""
            let pageURL = (dict["html_url"] as? String).flatMap { URL(string: $0) }
                ?? URL(string: "https://github.com/hackingoftheworld/ZIPGuru/releases")!

            if UpdateChecker.isVersion(latestVersion, newerThan: AppVersion.version) {
                finish(.updateAvailable(version: latestVersion,
                                        releaseURL: pageURL,
                                        notes: notes))
            } else {
                finish(.upToDate(latestVersion: latestVersion))
            }
        }.resume()
    }

    /// Numeric dot-version comparison, e.g. "0.1.10" is newer than "0.1.2".
    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let a = candidate.split(separator: ".").map { Int($0) ?? 0 }
        let b = current.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(a.count, b.count) {
            let x = i < a.count ? a[i] : 0
            let y = i < b.count ? b[i] : 0
            if x != y { return x > y }
        }
        return false
    }
}
