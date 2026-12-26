import Foundation

enum DriveScanError: LocalizedError {
    case invalidLink
    case notShared
    case emptyFolder
    case network(String)

    var errorDescription: String? {
        switch self {
        case .invalidLink:
            return "This does not look like a Google Drive folder link. "
                + "Open the folder in Google Drive, copy the link from the browser address bar, and paste it here."
        case .notShared:
            return "ZIPGuru could not open this folder. In Google Drive, right-click the folder, "
                + "choose Share, and set access to \"Anyone with the link\", then scan again."
        case .emptyFolder:
            return "This folder is empty — there are no files to download."
        case .network(let message):
            return "Could not reach Google Drive: \(message)"
        }
    }
}

/// Scans a link-shared Google Drive folder (and every subfolder) using the
/// public embedded folder view, and looks up each file's size with a
/// lightweight HEAD request. No Google sign-in is needed for folders shared
/// as "Anyone with the link".
final class DriveFolderScanner {

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.httpMaximumConnectionsPerHost = 8
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        session = URLSession(configuration: config)
    }

    // MARK: - Link parsing

    /// Accepts full folder links, /drive/u/0/folders/ links, open?id= links,
    /// and a bare folder ID.
    static func folderID(from text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let patterns = [
            "drive\\.google\\.com/(?:drive/(?:u/\\d+/)?folders/|folderview\\?id=|embeddedfolderview\\?id=)([A-Za-z0-9_-]{10,})",
            "folders/([A-Za-z0-9_-]{10,})",
            "[?&]id=([A-Za-z0-9_-]{10,})"
        ]
        for pattern in patterns {
            if let match = firstCapture(pattern: pattern, in: trimmed) {
                return match
            }
        }

        // Bare folder ID pasted on its own.
        if trimmed.range(of: "^[A-Za-z0-9_-]{20,}$", options: .regularExpression) != nil {
            return trimmed
        }
        return nil
    }

    // MARK: - Scanning

    /// Recursively scans the folder. Progress text and the completion are
    /// delivered on a background queue; callers hop to the main queue.
    func scan(
        rootFolderID: String,
        progress: @escaping (String) -> Void,
        completion: @escaping (Result<DriveScanResult, DriveScanError>) -> Void
    ) {
        let lock = NSLock()
        var visitedFolderIDs = Set<String>()
        var usedFolderPaths = Set<String>()
        var items: [DriveDownloadItem] = []
        var folderPaths: [String] = []
        var rootFolderName: String?
        var firstError: DriveScanError?
        var scannedFolders = 0

        let group = DispatchGroup()
        let workQueue = DispatchQueue(
            label: "zipguru.drive.scan",
            attributes: .concurrent
        )
        let folderSemaphore = DispatchSemaphore(value: 4)

        func enqueueFolder(id: String, relativePath: String, isRoot: Bool) {
            lock.lock()
            if visitedFolderIDs.contains(id) {
                lock.unlock()
                return
            }
            visitedFolderIDs.insert(id)
            lock.unlock()

            group.enter()
            workQueue.async {
                folderSemaphore.wait()
                self.fetchFolderPage(id: id) { result in
                    folderSemaphore.signal()
                    switch result {
                    case .failure(let error):
                        lock.lock()
                        if firstError == nil { firstError = error }
                        lock.unlock()
                    case .success(let page):
                        lock.lock()
                        scannedFolders += 1
                        let scannedCount = scannedFolders
                        if isRoot {
                            rootFolderName = DriveDownloadSupport.sanitizedName(page.title)
                        }
                        // Files in this folder, with duplicate names renamed.
                        var usedNames = Set<String>()
                        for entry in page.files {
                            var name = DriveDownloadSupport.sanitizedName(entry.name)
                            if usedNames.contains(name.lowercased()) {
                                var number = 2
                                var candidate = DriveDownloadSupport.duplicateName(name, number: number)
                                while usedNames.contains(candidate.lowercased()) {
                                    number += 1
                                    candidate = DriveDownloadSupport.duplicateName(name, number: number)
                                }
                                name = candidate
                            }
                            usedNames.insert(name.lowercased())
                            items.append(
                                DriveDownloadItem(
                                    fileID: entry.id,
                                    name: name,
                                    relativeDirectory: relativePath
                                )
                            )
                        }
                        // Subfolders to visit next.
                        var subfolders: [(id: String, path: String)] = []
                        for entry in page.folders {
                            let folderName = DriveDownloadSupport.sanitizedName(entry.name)
                            var path = relativePath.isEmpty
                                ? folderName
                                : relativePath + "/" + folderName
                            if usedFolderPaths.contains(path.lowercased()) {
                                var number = 2
                                var candidate = path + " (\(number))"
                                while usedFolderPaths.contains(candidate.lowercased()) {
                                    number += 1
                                    candidate = path + " (\(number))"
                                }
                                path = candidate
                            }
                            usedFolderPaths.insert(path.lowercased())
                            folderPaths.append(path)
                            subfolders.append((id: entry.id, path: path))
                        }
                        lock.unlock()

                        progress("Scanning folders… \(scannedCount) folder(s) checked")
                        for subfolder in subfolders {
                            enqueueFolder(
                                id: subfolder.id,
                                relativePath: subfolder.path,
                                isRoot: false
                            )
                        }
                    }
                    group.leave()
                }
            }
        }

        enqueueFolder(id: rootFolderID, relativePath: "", isRoot: true)

        group.notify(queue: workQueue) {
            lock.lock()
            let error = firstError
            let name = rootFolderName
            var scannedItems = items
            let scannedFolderPaths = folderPaths.sorted()
            lock.unlock()

            if let error = error, scannedItems.isEmpty {
                completion(.failure(error))
                return
            }
            guard let folderName = name, !folderName.isEmpty,
                  folderName != "Google Drive", folderName != "Sign in" else {
                completion(.failure(.notShared))
                return
            }
            guard !scannedItems.isEmpty else {
                // A folder with subfolders but no files anywhere is still
                // "empty" for downloading; a folder we could not open at
                // all reports the sharing problem instead.
                completion(.failure(
                    scannedFolderPaths.isEmpty && error != nil
                        ? .notShared
                        : .emptyFolder
                ))
                return
            }

            scannedItems.sort {
                $0.relativePath.lowercased() < $1.relativePath.lowercased()
            }

            progress("Found \(scannedItems.count) file(s). Checking file sizes…")
            self.fetchSizes(for: scannedItems, progress: progress) { sizedItems in
                completion(
                    .success(
                        DriveScanResult(
                            folderName: folderName,
                            items: sizedItems,
                            folderPaths: scannedFolderPaths
                        )
                    )
                )
            }
        }
    }

    // MARK: - Folder page

    private struct FolderEntry {
        var id: String
        var name: String
    }

    private struct FolderPage {
        var title: String
        var folders: [FolderEntry]
        var files: [FolderEntry]
    }

    private func fetchFolderPage(
        id: String,
        completion: @escaping (Result<FolderPage, DriveScanError>) -> Void
    ) {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "drive.google.com"
        components.path = "/embeddedfolderview"
        components.queryItems = [URLQueryItem(name: "id", value: id)]
        guard let url = components.url else {
            completion(.failure(.invalidLink))
            return
        }

        var request = URLRequest(url: url)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) ZIPGuru",
            forHTTPHeaderField: "User-Agent"
        )

        let task = session.dataTask(with: request) { data, response, error in
            if let error = error {
                completion(.failure(.network(error.localizedDescription)))
                return
            }
            guard let data = data,
                  let html = String(data: data, encoding: .utf8) else {
                completion(.failure(.notShared))
                return
            }
            if let http = response as? HTTPURLResponse,
               http.statusCode >= 400 {
                completion(.failure(.notShared))
                return
            }
            completion(.success(Self.parseFolderPage(html: html)))
        }
        task.resume()
    }

    /// Parses the embedded folder view HTML. Entries look like:
    /// <a href="https://drive.google.com/file/d/<ID>/view?...">
    ///   <div class="flip-entry-title">NAME</div>
    /// Folders use href="https://drive.google.com/drive/folders/<ID>".
    static func parseFolderPage(html: String) -> FolderPage {
        var title = ""
        if let rawTitle = firstCapture(
            pattern: "<title>(.*?)</title>",
            in: html,
            dotMatchesNewlines: true
        ) {
            title = htmlUnescaped(rawTitle)
                .replacingOccurrences(of: " - Google Drive", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var folders: [FolderEntry] = []
        var files: [FolderEntry] = []
        var seenIDs = Set<String>()

        let pattern = "href=\"https://drive\\.google\\.com/(drive/folders|file/d)/"
            + "([A-Za-z0-9_-]+)[^\"]*\"[^>]*>.*?"
            + "<div class=\"flip-entry-title\">(.*?)</div>"
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.dotMatchesLineSeparators]
        ) else {
            return FolderPage(title: title, folders: folders, files: files)
        }

        let range = NSRange(html.startIndex..., in: html)
        for match in regex.matches(in: html, range: range) {
            guard match.numberOfRanges == 4,
                  let kindRange = Range(match.range(at: 1), in: html),
                  let idRange = Range(match.range(at: 2), in: html),
                  let nameRange = Range(match.range(at: 3), in: html) else {
                continue
            }
            let kind = String(html[kindRange])
            let entryID = String(html[idRange])
            let name = htmlUnescaped(String(html[nameRange]))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !seenIDs.contains(entryID), !name.isEmpty else { continue }
            seenIDs.insert(entryID)
            if kind == "drive/folders" {
                folders.append(FolderEntry(id: entryID, name: name))
            } else {
                files.append(FolderEntry(id: entryID, name: name))
            }
        }
        // A private folder returns an access/sign-in page with no entries.
        // Clear the title so the caller reports the sharing problem.
        if folders.isEmpty, files.isEmpty,
           html.contains("Request access")
            || html.contains("You need permission")
            || html.contains("Sign in to continue") {
            title = ""
        }
        return FolderPage(title: title, folders: folders, files: files)
    }

    // MARK: - File sizes

    /// Looks up each file's size with a HEAD + Range request (no file data
    /// is downloaded). Runs 8 at a time so a 280-file folder scans quickly.
    private func fetchSizes(
        for items: [DriveDownloadItem],
        progress: @escaping (String) -> Void,
        completion: @escaping ([DriveDownloadItem]) -> Void
    ) {
        var sizedItems = items
        let lock = NSLock()
        var finishedCount = 0
        let group = DispatchGroup()
        let semaphore = DispatchSemaphore(value: 8)
        let queue = DispatchQueue(label: "zipguru.drive.sizes", attributes: .concurrent)

        for index in sizedItems.indices {
            group.enter()
            queue.async {
                semaphore.wait()
                self.fetchSize(fileID: sizedItems[index].fileID) { size in
                    semaphore.signal()
                    lock.lock()
                    sizedItems[index].sizeBytes = size
                    finishedCount += 1
                    let done = finishedCount
                    lock.unlock()
                    if done % 25 == 0 || done == sizedItems.count {
                        progress("Checking file sizes… \(done) of \(sizedItems.count)")
                    }
                    group.leave()
                }
            }
        }

        group.notify(queue: queue) {
            lock.lock()
            let result = sizedItems
            lock.unlock()
            completion(result)
        }
    }

    private func fetchSize(fileID: String, completion: @escaping (Int64?) -> Void) {
        guard let url = Self.downloadURL(fileID: fileID) else {
            completion(nil)
            return
        }
        var request = URLRequest(url: url)
        request.httpMethod = "HEAD"
        request.setValue("bytes=0-0", forHTTPHeaderField: "Range")
        request.timeoutInterval = 20

        let task = session.dataTask(with: request) { _, response, _ in
            guard let http = response as? HTTPURLResponse else {
                completion(nil)
                return
            }
            // "Content-Range: bytes 0-0/67256436" carries the total size.
            if let contentRange = http.value(forHTTPHeaderField: "Content-Range"),
               let slash = contentRange.lastIndex(of: "/") {
                let total = contentRange[contentRange.index(after: slash)...]
                if let size = Int64(total.trimmingCharacters(in: .whitespaces)) {
                    completion(size)
                    return
                }
            }
            if http.statusCode == 200, http.expectedContentLength > 0 {
                completion(http.expectedContentLength)
                return
            }
            completion(nil)
        }
        task.resume()
    }

    /// Direct download address for a link-shared file. confirm=t skips the
    /// "too large to scan for viruses" page for files over 100 MB.
    static func downloadURL(fileID: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "drive.usercontent.google.com"
        components.path = "/download"
        components.queryItems = [
            URLQueryItem(name: "id", value: fileID),
            URLQueryItem(name: "export", value: "download"),
            URLQueryItem(name: "confirm", value: "t")
        ]
        return components.url
    }

    // MARK: - Small helpers

    private static func firstCapture(
        pattern: String,
        in text: String,
        dotMatchesNewlines: Bool = false
    ) -> String? {
        let options: NSRegularExpression.Options = dotMatchesNewlines
            ? [.dotMatchesLineSeparators]
            : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options),
              let match = regex.firstMatch(
                in: text,
                range: NSRange(text.startIndex..., in: text)
              ),
              match.numberOfRanges > 1,
              let range = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[range])
    }

    private static func htmlUnescaped(_ text: String) -> String {
        var result = text
        let replacements = [
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&nbsp;", " ")
        ]
        for (entity, value) in replacements {
            result = result.replacingOccurrences(of: entity, with: value)
        }
        // Numeric entities such as &#8217;
        if let regex = try? NSRegularExpression(pattern: "&#(\\d+);") {
            let matches = regex.matches(
                in: result,
                range: NSRange(result.startIndex..., in: result)
            ).reversed()
            for match in matches {
                guard let fullRange = Range(match.range, in: result),
                      let numberRange = Range(match.range(at: 1), in: result),
                      let code = UInt32(result[numberRange]),
                      let scalar = UnicodeScalar(code) else {
                    continue
                }
                result.replaceSubrange(fullRange, with: String(Character(scalar)))
            }
        }
        return result
    }
}
