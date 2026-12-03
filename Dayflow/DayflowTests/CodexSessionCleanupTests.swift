import XCTest

@testable import Dayflow

final class CodexSessionCleanupTests: XCTestCase {
  private var directory: URL!
  private var defaults: UserDefaults!
  private var suite: String!
  private let threadID = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"

  override func setUpWithError() throws {
    suite = "CodexSessionCleanupTests-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suite)
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    defaults.removePersistentDomain(forName: suite)
    try FileManager.default.removeItem(at: directory)
  }

  func testCleanupPreservesSessionByDefaultAndWhenDisabled() throws {
    let session = try file("rollout-\(threadID).jsonl")
    let cleanup = CodexSessionCleanup(threadID: threadID, sessionsDirectory: directory)
    cleanup.cleanup(defaults: defaults)
    XCTAssertTrue(FileManager.default.fileExists(atPath: session.path))
    defaults.set(false, forKey: CodexSessionCleanup.preferenceKey)
    cleanup.cleanup(defaults: defaults)
    XCTAssertTrue(FileManager.default.fileExists(atPath: session.path))
  }

  func testOptedInCleanupRemovesOnlyItsSession() throws {
    defaults.set(true, forKey: CodexSessionCleanup.preferenceKey)
    let session = try file("rollout-\(threadID).jsonl")
    let unrelated = try file("rollout-\(UUID().uuidString).jsonl")
    let wrongExtension = try file("rollout-\(threadID).txt")
    CodexSessionCleanup(threadID: threadID, sessionsDirectory: directory).cleanup(defaults: defaults)
    XCTAssertFalse(FileManager.default.fileExists(atPath: session.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: unrelated.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: wrongExtension.path))
  }

  func testInvalidThreadIDCannotDeleteMatchingFiles() throws {
    defaults.set(true, forKey: CodexSessionCleanup.preferenceKey)
    let session = try file("rollout-invalid.jsonl")
    CodexSessionCleanup(threadID: "invalid", sessionsDirectory: directory).cleanup(defaults: defaults)
    XCTAssertTrue(FileManager.default.fileExists(atPath: session.path))
  }

  private func file(_ name: String) throws -> URL {
    let url = directory.appendingPathComponent(name)
    try Data("synthetic session".utf8).write(to: url)
    return url
  }
}
