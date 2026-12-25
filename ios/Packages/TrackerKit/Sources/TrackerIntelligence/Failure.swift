// What went wrong with a request, as far as a screen cares
// (docs/ios/port/22-foundation-models.md §8.2). The framework's own words are
// for a log: they aren't the app's copy.

#if canImport(FoundationModels)
import Foundation
import FoundationModels
import TrackerKit

public enum IntelligenceFailure: Error, Sendable, Equatable {
    case unavailable(IntelligenceState)
    case tooLong
    /// A guardrail stopped it, or the model declined.
    case cantRead
    /// The language's name.
    case language(String)
    /// Rate limited, or timed out.
    case busy
    case cancelled
    case other
}

extension IntelligenceFailure {
    public static func classify(_ error: any Error) -> IntelligenceFailure {
        if let failure = error as? IntelligenceFailure { return failure }
        if error is CancellationError { return .cancelled }
        if let error = error as? LanguageModelSession.ToolCallError { return classify(error.underlyingError) }
        if let error = error as? LanguageModelError {
            switch error {
            case .contextSizeExceeded: return .tooLong
            case .guardrailViolation, .refusal: return .cantRead
            case .unsupportedLanguageOrLocale(let info):
                let code = info.languageCode.identifier
                return .language(Locale.current.localizedString(forLanguageCode: code) ?? code)
            case .rateLimited, .timeout: return .busy
            case .unsupportedCapability, .unsupportedTranscriptContent, .unsupportedGenerationGuide: return .other
            @unknown default: return .other
            }
        }
        if let error = error as? SystemLanguageModel.Error, case .assetsUnavailable = error { return .unavailable(.preparing) }
        return .other
    }

    /// What a screen says of it; nil says nothing, and the way there is
    /// without a model stays (§12, §14).
    public var words: String? {
        switch self {
        case .busy: IntelligenceWords.busy
        case .tooLong: IntelligenceWords.tooLong
        case .unavailable, .cantRead, .language, .cancelled, .other: nil
        }
    }
}
#endif
