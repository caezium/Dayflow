import GRDB
import XCTest

@testable import Dayflow

final class RecordedDayActivityTests: XCTestCase {
  func testFocusActivityUsesRecordedDayAndPreservesRealElapsedTime() throws {
    let queue = try DatabaseQueue()
    try queue.write { db in
      try db.execute(sql: """
        CREATE TABLE timeline_cards (
          day TEXT, category TEXT, start_ts INTEGER, end_ts INTEGER, is_deleted INTEGER);
        INSERT INTO timeline_cards VALUES
          ('2026-11-17', 'Work', 1794877200, 1794880800, 0),
          ('2026-11-16', 'Other day', 1794877200, 1794880800, 0),
          ('2026-11-17', 'Deleted', 1794877200, 1794880800, 1);
        """)
      // The same epoch belongs to different logical days depending on the zone.
      // Stored-day selection must keep only the card recorded as November 17.
      let spans = try StorageManager.timelineActivity(forDay: "2026-11-17", in: db)
      XCTAssertEqual(spans.map(\.category), ["Work"])
      XCTAssertEqual(spans.first.map { $0.endTs - $0.startTs }, 3600)
      XCTAssertTrue(try StorageManager.timelineActivity(forDay: "2026-11-18", in: db).isEmpty)
    }
  }
}
