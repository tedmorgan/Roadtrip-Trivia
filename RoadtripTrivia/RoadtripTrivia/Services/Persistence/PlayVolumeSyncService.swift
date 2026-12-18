import Foundation

/// Fire-and-forget upsert of rounds/questions onto `session_history`.
/// Failures never affect gameplay, CarPlay, or local UserDefaults history.
final class PlayVolumeSyncService {

    static let shared = PlayVolumeSyncService()

    private let urlSession: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 10
        self.urlSession = URLSession(configuration: config)
    }

    func sync(_ session: TriviaSession) {
        let userId = AuthService.shared.currentUserID
        guard PlayVolumeSyncPolicy.shouldSync(
            userId: userId,
            questionsAnswered: session.totalQuestionsAnswered
        ), let userId else { return }

        let rounds = session.rounds.map {
            PlayVolumeSyncPolicy.RoundVolume(
                questionsAnswered: $0.questionsAnswered,
                isComplete: $0.isComplete
            )
        }
        guard let payload = PlayVolumeSyncPolicy.payload(
            sessionId: session.id,
            userId: userId,
            rounds: rounds,
            questionsAnswered: session.totalQuestionsAnswered,
            questionsCorrect: session.totalQuestionsCorrect,
            isComplete: session.isComplete,
            startedAt: session.createdAt,
            endedAt: session.lastPlayedAt
        ) else { return }

        Task {
            await upsert(payload)
        }
    }

    private func upsert(_ payload: PlayVolumeSyncPolicy.Payload) async {
        guard let token = await AuthService.shared.accessTokenForRequests(), !token.isEmpty else {
            print("[PlayVolume] skip upsert — no access token")
            return
        }

        let auth = AuthService.shared
        guard let url = URL(string: "/rest/v1/session_history", relativeTo: auth.supabaseApiBaseURL) else {
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(auth.supabaseApiKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        request.httpBody = try? JSONSerialization.data(withJSONObject: payload.jsonObject())

        do {
            let (_, response) = try await urlSession.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            if (200...299).contains(status) {
                print("[PlayVolume] upserted session \(payload.id) rounds=\(payload.roundsPlayed) questions=\(payload.questionsAnswered)")
            } else {
                print("[PlayVolume] upsert failed status=\(status) session=\(payload.id)")
            }
        } catch {
            print("[PlayVolume] upsert error session=\(payload.id): \(error.localizedDescription)")
        }
    }
}
