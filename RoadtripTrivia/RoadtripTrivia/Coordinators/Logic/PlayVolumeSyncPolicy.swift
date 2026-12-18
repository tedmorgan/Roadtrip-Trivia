import Foundation

/// Maps a finished or paused game onto the `session_history` volume payload.
/// Kept free of Auth, UserDefaults, and networking so `swift test` can lock
/// skip rules and field names without bringing up the iOS app.
public enum PlayVolumeSyncPolicy {

    public struct RoundVolume: Equatable {
        public var questionsAnswered: Int
        public var isComplete: Bool

        public init(questionsAnswered: Int, isComplete: Bool) {
            self.questionsAnswered = questionsAnswered
            self.isComplete = isComplete
        }
    }

    public struct Payload: Equatable {
        public var id: String
        public var userId: String
        public var roundsPlayed: Int
        public var questionsAnswered: Int
        public var questionsCorrect: Int
        public var isComplete: Bool
        public var startedAt: Date
        public var endedAt: Date

        public init(
            id: String,
            userId: String,
            roundsPlayed: Int,
            questionsAnswered: Int,
            questionsCorrect: Int,
            isComplete: Bool,
            startedAt: Date,
            endedAt: Date
        ) {
            self.id = id
            self.userId = userId
            self.roundsPlayed = roundsPlayed
            self.questionsAnswered = questionsAnswered
            self.questionsCorrect = questionsCorrect
            self.isComplete = isComplete
            self.startedAt = startedAt
            self.endedAt = endedAt
        }

        /// JSON object posted to PostgREST. Omits difficulty, player_count,
        /// age_bands, and location_label so those stay at table defaults.
        public func jsonObject(iso8601: ISO8601DateFormatter = PlayVolumeSyncPolicy.iso8601) -> [String: Any] {
            [
                "id": id,
                "user_id": userId,
                "rounds_played": roundsPlayed,
                "total_questions_answered": questionsAnswered,
                "total_questions_correct": questionsCorrect,
                "is_complete": isComplete,
                "started_at": iso8601.string(from: startedAt),
                "ended_at": iso8601.string(from: endedAt),
            ]
        }
    }

    public static let iso8601: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    /// Signed-in accounts with at least one answered question.
    public static func shouldSync(userId: String?, questionsAnswered: Int) -> Bool {
        guard let userId, !userId.isEmpty, UUID(uuidString: userId) != nil else { return false }
        return questionsAnswered > 0
    }

    /// Rounds that were actually played: any answered question, or a round
    /// the coordinator already marked complete.
    public static func roundsPlayed(_ rounds: [RoundVolume]) -> Int {
        rounds.filter { $0.questionsAnswered > 0 || $0.isComplete }.count
    }

    public static func payload(
        sessionId: UUID,
        userId: String,
        rounds: [RoundVolume],
        questionsAnswered: Int,
        questionsCorrect: Int,
        isComplete: Bool,
        startedAt: Date,
        endedAt: Date
    ) -> Payload? {
        guard shouldSync(userId: userId, questionsAnswered: questionsAnswered) else { return nil }
        return Payload(
            id: sessionId.uuidString.lowercased(),
            userId: userId.lowercased(),
            roundsPlayed: roundsPlayed(rounds),
            questionsAnswered: questionsAnswered,
            questionsCorrect: max(0, questionsCorrect),
            isComplete: isComplete,
            startedAt: startedAt,
            endedAt: endedAt
        )
    }
}
