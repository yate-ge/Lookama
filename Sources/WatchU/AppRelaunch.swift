#if os(macOS)
import Foundation

enum AppRelaunch {
    static func afterExit(bundle: Bundle = .main) {
        let target: String
        let launch: String
        if bundle.bundleURL.pathExtension == "app" {
            target = bundle.bundleURL.path
            launch = "/usr/bin/open \"$2\""
        } else if let executable = bundle.executablePath {
            target = executable
            launch = "\"$2\" >/dev/null 2>&1 &"
        } else {
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c",
            "while /bin/kill -0 \"$1\" 2>/dev/null; do /bin/sleep 0.2; done; \(launch)",
            "lookama-relaunch",
            String(ProcessInfo.processInfo.processIdentifier),
            target,
        ]
        try? process.run()
    }
}
#endif
