import Foundation
import Observation

/// Holds the AI wording for the findings it was written for. When the findings change it no longer
/// applies, and the rules' own text shows again.
@MainActor @Observable
final class PulseAdviceModel {
    typealias Ask = @Sendable (Data) async throws -> Data

    private(set) var isAsking = false
    private(set) var problem: String?
    private var advice: PulseAdvisor.Advice?
    private var writtenFor: [PulseInsight] = []
    @ObservationIgnored private let ask: Ask

    init(ask: @escaping Ask = PulseAdviceModel.openRouter) { self.ask = ask }

    func advice(for insights: [PulseInsight]) -> PulseAdvisor.Advice? { writtenFor == insights ? advice : nil }

    func request(_ insights: [PulseInsight], week: String, model: String) async {
        guard !isAsking, !insights.isEmpty else { return }
        isAsking = true
        problem = nil
        defer { isAsking = false }
        do {
            let body = try PulseAdvisor.requestBody(insights, week: week, models: OpenRouterClient.models(primary: model))
            let content = try FoodAnalysis.messageContent(try await ask(body)).content
            advice = try PulseAdvisor.parse(content, insights: insights, week: week)
            writtenFor = insights
        } catch is CancellationError {
        } catch {
            problem = Self.message(error)
        }
    }

    /// The client's own texts talk about logging food.
    static func message(_ error: Error) -> String {
        switch error as? OpenRouterClient.ClientError {
        case .missingKey: "Add your OpenRouter key in Fuel settings to use AI wording."
        case .badKey: "OpenRouter rejected the key. Check it in Fuel settings."
        case .noCredits: "This model needs credits on your OpenRouter account."
        case .rateLimited: "The free AI limit is used up for now. The suggestions below still apply."
        case .offline: "You're offline. The suggestions below still apply."
        default: "The AI didn't give a usable answer. The suggestions below still apply."
        }
    }

    static let openRouter: Ask = { body in
        guard let key = KeychainStore.get(StorageKey.openRouterKey), !key.isEmpty else { throw OpenRouterClient.ClientError.missingKey }
        return try await OpenRouterClient.send(OpenRouterClient.request(body: body, key: key))
    }
}
