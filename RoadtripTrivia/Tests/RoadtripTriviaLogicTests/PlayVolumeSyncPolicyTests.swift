import XCTest
@testable import RoadtripTriviaLogic

final class PlayVolumeSyncPolicyTests: XCTestCase {

    private let userId = "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE"
    private let sessionId = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!

    func test_shouldSync_requiresSignedInUserAndAnsweredQuestion() {
        XCTAssertFalse(PlayVolumeSyncPolicy.shouldSync(userId: nil, questionsAnswered: 3))
        XCTAssertFalse(PlayVolumeSyncPolicy.shouldSync(userId: "", questionsAnswered: 3))
        XCTAssertFalse(PlayVolumeSyncPolicy.shouldSync(userId: "not-a-uuid", questionsAnswered: 3))
        XCTAssertFalse(PlayVolumeSyncPolicy.shouldSync(userId: userId, questionsAnswered: 0))
        XCTAssertTrue(PlayVolumeSyncPolicy.shouldSync(userId: userId, questionsAnswered: 1))
    }

    func test_roundsPlayed_countsAnsweredOrCompleteRounds() {
        let rounds = [
            PlayVolumeSyncPolicy.RoundVolume(questionsAnswered: 5, isComplete: true),
            PlayVolumeSyncPolicy.RoundVolume(questionsAnswered: 2, isComplete: false),
            PlayVolumeSyncPolicy.RoundVolume(questionsAnswered: 0, isComplete: false),
            PlayVolumeSyncPolicy.RoundVolume(questionsAnswered: 0, isComplete: true),
        ]
        XCTAssertEqual(PlayVolumeSyncPolicy.roundsPlayed(rounds), 3)
    }

    func test_payload_omitsGameConfigFields() {
        let started = Date(timeIntervalSince1970: 1_700_000_000)
        let ended = Date(timeIntervalSince1970: 1_700_000_600)
        let payload = PlayVolumeSyncPolicy.payload(
            sessionId: sessionId,
            userId: userId,
            rounds: [
                PlayVolumeSyncPolicy.RoundVolume(questionsAnswered: 5, isComplete: true),
                PlayVolumeSyncPolicy.RoundVolume(questionsAnswered: 3, isComplete: false),
            ],
            questionsAnswered: 8,
            questionsCorrect: 6,
            isComplete: false,
            startedAt: started,
            endedAt: ended
        )
        XCTAssertNotNil(payload)
        let json = payload!.jsonObject()
        XCTAssertEqual(json["id"] as? String, sessionId.uuidString.lowercased())
        XCTAssertEqual(json["user_id"] as? String, userId.lowercased())
        XCTAssertEqual(json["rounds_played"] as? Int, 2)
        XCTAssertEqual(json["total_questions_answered"] as? Int, 8)
        XCTAssertEqual(json["total_questions_correct"] as? Int, 6)
        XCTAssertEqual(json["is_complete"] as? Bool, false)
        XCTAssertNil(json["difficulty"])
        XCTAssertNil(json["player_count"])
        XCTAssertNil(json["age_bands"])
        XCTAssertNil(json["location_label"])
        XCTAssertNotNil(json["started_at"] as? String)
        XCTAssertNotNil(json["ended_at"] as? String)
    }

    func test_payload_nilWhenLoggedOutOrNoAnswers() {
        let now = Date()
        XCTAssertNil(PlayVolumeSyncPolicy.payload(
            sessionId: sessionId,
            userId: "",
            rounds: [],
            questionsAnswered: 4,
            questionsCorrect: 2,
            isComplete: true,
            startedAt: now,
            endedAt: now
        ))
        XCTAssertNil(PlayVolumeSyncPolicy.payload(
            sessionId: sessionId,
            userId: userId,
            rounds: [],
            questionsAnswered: 0,
            questionsCorrect: 0,
            isComplete: false,
            startedAt: now,
            endedAt: now
        ))
    }
}
