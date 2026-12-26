import Foundation
import Testing

/// A throwaway copy of the scripts and the extension, with stand-ins for the commands that would reach out of it:
/// no real keychain, network or release is ever touched.
private final class ScriptCopy {
    let scratch: Scratch
    var root: URL { scratch.path("repo") }
    var log: String { (try? String(contentsOf: scratch.path("log"), encoding: .utf8)) ?? "" }

    init() throws {
        scratch = try Scratch()
        var source = URL(fileURLWithPath: #filePath)
        for _ in 1...4 { source.deleteLastPathComponent() }
        let files = FileManager.default
        for path in ["scripts", "Extension/firefox", "Sources/AskChatsCore/Pull/Page/PageScript.swift"] {
            let target = root.appendingPathComponent(path)
            try files.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.copyItem(at: source.appendingPathComponent(path), to: target)
        }
        try? files.removeItem(at: root.appendingPathComponent("scripts/update-key.pub"))
        try scratch.write("1.0.0\n", to: "repo/VERSION")
        try files.createDirectory(at: scratch.path("bin"), withIntermediateDirectories: true)
    }

    func stub(_ name: String, _ body: String) throws {
        let file = try scratch.write("#!/bin/bash\nLOG='\(scratch.path("log").path)'\n\(body)\n", to: "bin/\(name)")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: file.path)
    }

    func run(_ script: String, _ arguments: [String] = [], environment: [String: String] = [:]) throws -> (status: Int32, output: String) {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [root.appendingPathComponent("scripts/\(script)").path] + arguments
        process.environment = [
            "PATH": "\(scratch.path("bin").path):/usr/bin:/bin", "HOME": scratch.path("home").path,
            "TMPDIR": scratch.url.path,
        ].merging(environment) { _, new in new }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let output = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: output, as: UTF8.self))
    }

    func contents(_ path: String) -> String? { try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }
}

@Suite struct FixPackagingScriptTests {
    @Test func packingNeedsTheUpdateKey() throws {
        let copy = try ScriptCopy()
        try copy.scratch.write("#!/bin/bash\necho build >>'\(copy.scratch.path("log").path)'\nexit 1\n",
                               to: "repo/scripts/build-app.sh")
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: copy.root.appendingPathComponent("scripts/build-app.sh").path)
        let refused = try copy.run("package.sh")
        #expect(refused.status != 0 && refused.output.contains("ALLOW_NO_UPDATES=1"))
        #expect(copy.log.isEmpty)
        _ = try copy.run("package.sh", environment: ["ALLOW_NO_UPDATES": "1"])
        #expect(copy.log == "build\n")
    }

    @Test func theSignedAddOnCountsOnlyForTheSourcesItWasMadeFrom() throws {
        let copy = try ScriptCopy()
        #expect(try copy.run("make-extension.sh").status == 0)
        let files = FileManager.default
        #expect(files.fileExists(atPath: copy.root.appendingPathComponent("dist/askchats-firefox-unsigned.zip").path))
        #expect(!files.fileExists(atPath: copy.root.appendingPathComponent("dist/askchats-firefox.xpi").path))
        #expect(try copy.run("make-extension.sh", ["--signed"]).status != 0)

        try copy.scratch.write("key-id\n", to: "issuer")
        try copy.scratch.write("very-secret-value\n", to: "secret")
        try copy.stub("npx", """
            echo "args $*" >>"$LOG"
            [[ "$WEB_EXT_API_KEY" == key-id && "$WEB_EXT_API_SECRET" == very-secret-value ]] && echo "keys in env" >>"$LOG"
            while [[ $# -gt 0 ]]; do
              [[ "$1" == --source-dir ]] && ls "$2" | tr '\\n' ' ' >>"$LOG"
              [[ "$1" == --artifacts-dir ]] && mkdir -p "$2" && echo signed >"$2/abc-1.0.0.xpi"
              shift
            done
            """)
        let signed = try copy.run("sign-extension.sh", [copy.scratch.path("issuer").path, copy.scratch.path("secret").path])
        #expect(signed.status == 0, "\(signed.output)")
        #expect(copy.log.contains("args --yes web-ext@10.10.0 sign --channel unlisted"))
        #expect(copy.log.contains("keys in env"))
        #expect(!copy.log.contains("very-secret-value") && !signed.output.contains("very-secret-value"))
        #expect(copy.log.contains("background.js icon.svg manifest.json page.js protocol.js "))
        #expect(copy.contents("Extension/signed/askchats-firefox.xpi") == "signed\n")
        #expect(copy.contents("Extension/signed/source.sha256")?.count == 65)
        #expect(try copy.run("make-extension.sh", ["--signed"]).status == 0)

        let background = copy.root.appendingPathComponent("Extension/firefox/background.js")
        try Data("// changed\n".utf8).write(to: background)
        #expect(try copy.run("make-extension.sh", ["--signed"]).status != 0)
    }

    @Test func aReleaseNeedsTheSignedAddOn() throws {
        let copy = try ScriptCopy()
        try copy.stub("git", """
            case "$1" in branch) echo main;; rev-parse) echo abc;; esac
            """)
        try copy.scratch.write("key\n", to: "repo/scripts/update-key.pub")
        try? FileManager.default.removeItem(at: copy.root.appendingPathComponent("scripts/signing-certificate.sha1"))
        let refused = try copy.run("release.sh")
        #expect(refused.status != 0 && refused.output.contains("ALLOW_NO_FIREFOX=1"), "\(refused.output)")
        let allowed = try copy.run("release.sh", environment: ["ALLOW_NO_FIREFOX": "1"])
        // It goes on to the next check.
        #expect(allowed.status != 0 && allowed.output.contains("signing-certificate.sha1"), "\(allowed.output)")
    }
}

@Suite struct FixSigningScriptTests {
    private func copyWithKeychain() throws -> ScriptCopy {
        let copy = try ScriptCopy()
        try copy.stub("security", """
            if [[ "$1" == -i ]]; then
              while IFS= read -r line; do
                echo "stdin $line" >>"$LOG"
                if [[ "$line" == create-keychain* ]]; then path="${line%\\"}"; : >"${path##*\\"}"; fi
              done
              exit 0
            fi
            echo "call $*" >>"$LOG"
            case "$1" in
              find-certificate) echo "SHA-1 hash: ABCDEF";;
              find-identity) echo "1) ABCDEF";;
              find-generic-password) [[ " $* " == *" -w "* ]] && echo stored-password;;
            esac
            exit 0
            """)
        try copy.stub("codesign", "echo \"codesign $*\" >>\"$LOG\"")
        return copy
    }

    @Test func readingTheStoredPasswordAsksTheUser() throws {
        let copy = try copyWithKeychain()
        let made = try copy.run("signing-identity.sh")
        #expect(made.status == 0, "\(made.output)")
        let stored = copy.log.split(separator: "\n").first { $0.hasPrefix("stdin add-generic-password") }
        #expect(stored?.contains("-T \"\" ") == true)
        #expect(copy.log.contains("call lock-keychain"))
    }

    @Test func findingTheIdentityNeverReadsThePassword() throws {
        let copy = try copyWithKeychain()
        try copy.scratch.write("", to: "home/Library/Keychains/askchats-signing.keychain-db")
        #expect(try copy.run("signing-identity.sh", ["find"]).status == 0)
        #expect(copy.log.contains("call find-generic-password"))
        #expect(!copy.log.split(separator: "\n").contains { $0.hasPrefix("call find-generic-password") && $0.hasSuffix(" -w") })
    }

    @Test func signingLocksTheKeychainAgain() throws {
        let copy = try copyWithKeychain()
        try copy.scratch.write("", to: "home/Library/Keychains/askchats-signing.keychain-db")
        #expect(try copy.run("signing-identity.sh", ["codesign", "thing"]).status == 0)
        #expect(copy.log.contains("stdin unlock-keychain") && copy.log.contains("call lock-keychain"))

        // A build unlocks once for all its signatures, so the user is asked once.
        try FileManager.default.removeItem(at: copy.scratch.path("log"))
        let session = ["ASKCHATS_KEYCHAIN_UNLOCKED": "1"]
        #expect(try copy.run("signing-identity.sh", ["codesign", "thing"], environment: session).status == 0)
        #expect(!copy.log.contains("unlock-keychain") && !copy.log.contains("lock-keychain"))
        #expect(!copy.log.split(separator: "\n").contains { $0.hasSuffix(" -w") })
        #expect(try copy.run("signing-identity.sh", ["unlock"]).status == 0)
        #expect(try copy.run("signing-identity.sh", ["lock"]).status == 0)
        #expect(copy.log.contains("stdin unlock-keychain") && copy.log.contains("call lock-keychain"))
    }
}
