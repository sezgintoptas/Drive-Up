import Foundation

/// Extracts downloaded update archives, verifies code signatures, and atomically replaces the running app bundle.
enum UpdateInstaller {
    static func verifyAndLaunchInstall(zipURL: URL, currentAppURL: URL, tempDir: URL) throws {
        try runCommand("/usr/bin/ditto", arguments: ["-xk", zipURL.path, tempDir.path])

        let contents = try FileManager.default.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)
        guard let newAppURL = contents.first(where: { $0.pathExtension == "app" }) else {
            throw makeError("İndirilen paket içinde uygulama bulunamadı.")
        }

        try verifyCodeSignature(for: newAppURL, currentAppURL: currentAppURL)
        try launchAtomicSwapAndRelaunch(newAppURL: newAppURL, currentAppURL: currentAppURL, tempDir: tempDir)
    }

    private static func verifyCodeSignature(for newAppURL: URL, currentAppURL: URL) throws {
        try runCommand("/usr/bin/codesign", arguments: ["--verify", "--deep", "--strict", newAppURL.path])

        guard let currentTeam = teamIdentifier(for: currentAppURL), !currentTeam.isEmpty else {
            return
        }
        let newTeam = teamIdentifier(for: newAppURL)
        guard newTeam == currentTeam else {
            throw makeError("İndirilen uygulamanın geliştirici imzası mevcut uygulamayla eşleşmiyor. Güvenlik nedeniyle kurulum iptal edildi.")
        }
    }

    private static func teamIdentifier(for appURL: URL) -> String? {
        let process = Process()
        let errorPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["-dv", "--verbose=4", appURL.path]
        process.standardError = errorPipe
        process.standardOutput = Pipe()
        guard (try? process.run()) != nil else { return nil }
        process.waitUntilExit()

        let output = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        for line in output.split(separator: "\n") where line.hasPrefix("TeamIdentifier=") {
            let value = String(line.dropFirst("TeamIdentifier=".count)).trimmingCharacters(in: .whitespaces)
            return value == "not set" ? nil : value
        }
        return nil
    }

    private static func launchAtomicSwapAndRelaunch(newAppURL: URL, currentAppURL: URL, tempDir: URL) throws {
        let backupURL = currentAppURL.deletingLastPathComponent()
            .appendingPathComponent(".DriveUp.backup.\(UUID().uuidString).app")
        let scriptURL = tempDir.appendingPathComponent("install_update.sh")
        let pid = ProcessInfo.processInfo.processIdentifier

        let script = """
        #!/bin/bash
        set -euo pipefail
        PID=\(pid)
        for _ in $(seq 1 30); do
            if ! kill -0 "$PID" 2>/dev/null; then break; fi
            sleep 0.5
        done
        if mv \(shellQuote(currentAppURL.path)) \(shellQuote(backupURL.path)); then
            if mv \(shellQuote(newAppURL.path)) \(shellQuote(currentAppURL.path)); then
                rm -rf \(shellQuote(backupURL.path))
            else
                mv \(shellQuote(backupURL.path)) \(shellQuote(currentAppURL.path))
            fi
        fi
        rm -rf \(shellQuote(tempDir.path))
        open \(shellQuote(currentAppURL.path))
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/bash")
        task.arguments = ["-c", "nohup \(shellQuote(scriptURL.path)) > /dev/null 2>&1 &"]
        try task.run()
    }

    private static func runCommand(_ path: String, arguments: [String]) throws {
        let process = Process()
        let errorPipe = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardError = errorPipe
        process.standardOutput = Pipe()
        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0 else {
            let errText = String(data: errorPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw makeError(errText.isEmpty ? "Doğrulama veya arşiv açma işlemi başarısız oldu." : errText)
        }
    }

    private static func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func makeError(_ message: String) -> NSError {
        NSError(domain: "com.driveup.updater", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
