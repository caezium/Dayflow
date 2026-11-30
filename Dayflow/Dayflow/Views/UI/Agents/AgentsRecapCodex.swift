import Foundation

enum AgentsRecapCodex {
  struct RunError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
  }

  static func run(
    day: String, outputURL: URL, timeoutSeconds: TimeInterval,
    home: URL = URL(fileURLWithPath: NSHomeDirectory()),
    runner: ChatCLIProcessRunner = ChatCLIProcessRunner()
  ) throws -> AgentsDayRecap {
    let directory = FileManager.default.temporaryDirectory
      .appendingPathComponent("dayflow-agents-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let schemaURL = directory.appendingPathComponent("schema.json")
    try JSONSerialization.data(withJSONObject: schema).write(to: schemaURL, options: .atomic)
    let sourcePaths = [".claude/projects", ".codex/sessions"].map {
      home.appendingPathComponent($0).path
    }.filter { FileManager.default.fileExists(atPath: $0) }
    let profile = CodexCLIStructuredOutputOptions(
      schemaPath: schemaURL.path,
      configOverrides: [
        "approval_policy=\"never\"", "web_search=\"disabled\"", "agents.enabled=false",
        "features.apps=false", "features.plugins=false", "features.computer_use=false",
        "features.browser_use=false", "features.image_generation=false", "analytics.enabled=false",
      ],
      loadsUserConfiguration: false, readablePaths: [directory.path] + sourcePaths)
    let run = try runner.run(
      tool: .codex, prompt: AgentsRecapPrompt.build(day: day, home: home.path),
      workingDirectory: directory, model: "gpt-6.1-sol", reasoningEffort: "medium",
      codexStructuredOutput: profile, timeoutSeconds: timeoutSeconds)
    let result = try validatedResult(run, day: day)
    try FileManager.default.createDirectory(
      at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try result.data.write(to: outputURL, options: .atomic)
    return result.recap
  }

  static func validatedResult(_ run: ChatCLIRunResult, day: String) throws
    -> (data: Data, recap: AgentsDayRecap)
  {
    let parsed = ChatCLIProcessRunner().parseCodexJSONOutput(run.rawStdout)
    guard run.exitCode == 0, parsed?.errors.isEmpty != false else {
      throw RunError("Codex couldn't finish the agent recap. \(run.failureMessage(toolName: "Codex"))")
    }
    let data = Data((parsed?.text ?? run.stdout).utf8)
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      object["schemaVersion"] as? Int == 1, object["day"] as? String == day,
      let generatedAt = object["generatedAt"] as? String, !generatedAt.isEmpty,
      object["workstreams"] is [[String: Any]]
    else {
      throw RunError("Codex returned an invalid agent recap. Your previous recap was kept.")
    }
    return (data, try JSONDecoder().decode(AgentsDayRecap.self, from: data))
  }

  static var schema: [String: Any] {
    func object(_ properties: [String: Any]) -> [String: Any] {
      ["type": "object", "properties": properties, "required": properties.keys.sorted(),
       "additionalProperties": false]
    }
    func array(_ items: [String: Any]) -> [String: Any] { ["type": "array", "items": items] }
    func choices(_ values: [String]) -> [String: Any] { ["type": "string", "enum": values] }
    let string: [String: Any] = ["type": "string"]
    let nullableString: [String: Any] = ["type": ["string", "null"]]
    let turn = object([
      "role": choices(["user", "agent"]), "text": string,
      "highlight": choices(["none", "keyDecision", "keyInfo", "readyForReview"]),
      "bullets": array(string), "artifactName": nullableString, "artifactPath": nullableString,
    ])
    let thread = object([
      "id": string, "title": string, "source": choices(["claude", "codex"]),
      "projectName": string, "sessionPath": string,
      "status": choices(["blocked", "reviewReady", "inProgress", "completed"]),
      "startedAt": string, "endedAt": string, "latestOutcome": string, "turns": array(turn),
    ])
    let workstream = object([
      "id": string, "name": string, "summary": string, "bullets": array(string),
      "threads": array(thread),
    ])
    return object([
      "schemaVersion": ["type": "integer", "enum": [1]], "day": string,
      "generatedAt": string, "workstreams": array(workstream),
    ])
  }
}
