import XCTest

@testable import Dayflow

final class AgentsRecapCodexTests: XCTestCase {
  private let day = "2026-01-15"
  private var validJSON: String {
    #"{"schemaVersion":1,"day":"2026-01-15","generatedAt":"2026-01-15T12:00:00Z","workstreams":[]}"#
  }

  func testRejectsFailedStaleAndMalformedResponses() throws {
    XCTAssertEqual(try AgentsRecapCodex.validatedResult(run(validJSON), day: day).recap.day, day)
    XCTAssertThrowsError(try AgentsRecapCodex.validatedResult(run(validJSON, exitCode: 1), day: day))
    XCTAssertThrowsError(try AgentsRecapCodex.validatedResult(run(validJSON), day: "2026-01-16"))
    XCTAssertThrowsError(try AgentsRecapCodex.validatedResult(run("{}"), day: day))
    XCTAssertThrowsError(try AgentsRecapCodex.validatedResult(run("DONE"), day: day))
    let errorEvent = #"{"type":"turn.failed","error":{"message":"usage limit"}}"#
    XCTAssertThrowsError(try AgentsRecapCodex.validatedResult(run(validJSON, events: errorEvent), day: day))
  }

  func testRunUsesCodexReadOnlySourcesAndHostWritesResult() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    for path in [".claude/projects", ".codex/sessions"] {
      try FileManager.default.createDirectory(
        at: directory.appendingPathComponent(path), withIntermediateDirectories: true)
    }
    let argsURL = directory.appendingPathComponent("arguments.txt")
    let promptURL = directory.appendingPathComponent("prompt.txt")
    let executable = directory.appendingPathComponent("codex")
    let event = String(decoding: try JSONSerialization.data(withJSONObject: [
      "type": "item.completed", "item": ["type": "agent_message", "text": validJSON],
    ]), as: UTF8.self)
    try """
      #!/bin/sh
      printf '%s\\n' "$@" > \(LoginShellRunner.shellEscape(argsURL.path))
      cat > \(LoginShellRunner.shellEscape(promptURL.path))
      printf '%s\\n' \(LoginShellRunner.shellEscape(event))
      """.write(to: executable, atomically: true, encoding: .utf8)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
    let resolver = CodexExecutableResolver(
      candidateProvider: { [.init(executableURL: executable, source: .path)] },
      versionProbe: { _ in "codex-cli 0.172.0" })
    let output = directory.appendingPathComponent("results/recap.json")
    _ = try AgentsRecapCodex.run(
      day: day, outputURL: output, timeoutSeconds: 10, home: directory,
      runner: ChatCLIProcessRunner(codexExecutableResolver: resolver))
    XCTAssertEqual(try String(contentsOf: output, encoding: .utf8), validJSON)
    let arguments = try String(contentsOf: argsURL, encoding: .utf8)
    XCTAssertTrue(arguments.contains("--ignore-user-config"))
    XCTAssertTrue(arguments.contains("--strict-config"))
    XCTAssertTrue(arguments.contains("--ephemeral"))
    XCTAssertTrue(arguments.contains(directory.appendingPathComponent(".claude/projects").path))
    XCTAssertTrue(arguments.contains(directory.appendingPathComponent(".codex/sessions").path))
    XCTAssertTrue(arguments.contains(#"":root" = "deny""#))
    XCTAssertTrue(arguments.contains(#""network" = {"enabled" = false}"#))
    XCTAssertFalse(arguments.contains(" = \"write\""))
    XCTAssertFalse(arguments.contains("bypass"))
    let prompt = try String(contentsOf: promptURL, encoding: .utf8)
    XCTAssertTrue(prompt.contains(".claude/projects"))
    XCTAssertTrue(prompt.contains(".codex/sessions"))
    XCTAssertFalse(prompt.contains("model: \"sonnet\""))
    XCTAssertFalse(prompt.contains(output.path))
  }

  private func run(_ text: String, exitCode: Int32 = 0, events: String = "") -> ChatCLIRunResult {
    .init(exitCode: exitCode, stdout: text, rawStdout: events, stderr: "", shellCommand: "",
          environmentOverrides: [:], startedAt: Date(), finishedAt: Date(), usage: nil)
  }
}
