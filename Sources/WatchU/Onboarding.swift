import SwiftUI

enum OnboardingStep: Int, CaseIterable, Comparable {
    case welcome, interaction, place, finish

    var next: OnboardingStep? { OnboardingStep(rawValue: rawValue + 1) }
    var previous: OnboardingStep? { OnboardingStep(rawValue: rawValue - 1) }
    var isLast: Bool { next == nil }

    static func < (lhs: OnboardingStep, rhs: OnboardingStep) -> Bool { lhs.rawValue < rhs.rawValue }
}

enum OnboardingRecord {
    static let seenKey = "watchu.onboarding.seen"
    static let forceArgument = "-watchu.onboarding"

    static func isForced(arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        arguments.contains(forceArgument)
    }

    static func isPending(in defaults: UserDefaults,
                          arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        if isForced(arguments: arguments) { return true }
        if defaults.object(forKey: seenKey) == nil {
            let upgrading = AvatarLibrary.storedKeys.contains { defaults.object(forKey: $0) != nil }
            defaults.set(upgrading, forKey: seenKey)
            return !upgrading
        }
        return !defaults.bool(forKey: seenKey)
    }

    @discardableResult
    static func finish(in defaults: UserDefaults,
                       arguments: [String] = ProcessInfo.processInfo.arguments) -> Bool {
        guard !isForced(arguments: arguments) else { return false }
        let firstTime = !isSeen(in: defaults)
        markSeen(in: defaults)
        return firstTime
    }

    static func forcedStep(arguments: [String] = ProcessInfo.processInfo.arguments) -> OnboardingStep? {
        guard let index = arguments.firstIndex(of: forceArgument), index + 1 < arguments.count else { return nil }
        switch arguments[index + 1] {
        case "interaction": return .interaction
        case "place": return .place
        case "finish": return .finish
        default: return nil
        }
    }

    static func isSeen(in defaults: UserDefaults) -> Bool { defaults.bool(forKey: seenKey) }

    static func markSeen(in defaults: UserDefaults) {
        defaults.set(true, forKey: seenKey)
    }
}

struct OnboardingPageDots: View {
    let step: OnboardingStep
    var size: CGFloat = 6
    @Environment(\.appLanguage) private var language
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: size) {
            ForEach(OnboardingStep.allCases, id: \.self) { page in
                Capsule()
                    .fill(.primary.opacity(page == step ? 0.9 : 0.25))
                    .frame(width: page == step ? size * 2.6 : size, height: size)
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: step)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("onboarding.page", "\(step.rawValue + 1)", "\(OnboardingStep.allCases.count)"))
    }
}
