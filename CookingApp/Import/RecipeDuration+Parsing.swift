//
//  RecipeDuration+Parsing.swift
//  CookingApp
//

import Foundation

// Members are `nonisolated` so importers can use them off the main thread.
extension RecipeDuration {
    /// Reads a duration into whole minutes, or `nil` if it can't be read with confidence.
    ///
    /// Accepts ISO-8601 durations used by recipe sites ("PT15M", "PT1H30M",
    /// "P0DT2H5M") and plain wording made only of amounts and units
    /// ("15 minutes", "1 hr 30 mins"). Anything else — "overnight", "about an
    /// hour", text with other words — returns `nil` rather than a guess.
    nonisolated static func minutes(from text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.first == "P" || trimmed.first == "p" {
            return minutes(fromISO8601: trimmed)
        }
        return minutes(fromWords: trimmed)
    }

    /// "PT1H30M" → 90. Weeks, days, hours, minutes, and seconds are supported
    /// (decimals too, e.g. "PT1.5H"); seconds round to the nearest minute.
    /// Durations with years or months aren't recipe times, so they return `nil`.
    nonisolated static func minutes(fromISO8601 text: String) -> Int? {
        let pattern = #/^P(?:(\d+(?:\.\d+)?)Y)?(?:(\d+(?:\.\d+)?)M)?(?:(\d+(?:\.\d+)?)W)?(?:(\d+(?:\.\d+)?)D)?(?:T(?:(\d+(?:\.\d+)?)H)?(?:(\d+(?:\.\d+)?)M)?(?:(\d+(?:\.\d+)?)S)?)?$/#
            .ignoresCase()
        guard let match = text.wholeMatch(of: pattern) else { return nil }
        let (_, years, months, weeks, days, hours, mins, secs) = match.output
        let parts = [years, months, weeks, days, hours, mins, secs]
        // "P" or "PT" alone has no amount at all.
        guard parts.contains(where: { $0 != nil }) else { return nil }

        func value(_ part: Substring?) -> Double { part.flatMap { Double($0) } ?? 0 }
        guard value(years) == 0, value(months) == 0 else { return nil }

        let total = value(weeks) * 7 * 24 * 60
            + value(days) * 24 * 60
            + value(hours) * 60
            + value(mins)
            + value(secs) / 60
        return Int(total.rounded())
    }

    /// "1 hr 30 mins" → 90. Every word must be an amount, a time unit, or "and".
    nonisolated static func minutes(fromWords text: String) -> Int? {
        let pattern = #/(\d+(?:\.\d+)?)\s*(days?|d|hours?|hrs?|h|minutes?|mins?|m)\b/#.ignoresCase()
        var total = 0.0
        var found = false
        var leftover = text.lowercased()

        for match in text.lowercased().matches(of: pattern) {
            guard let amount = Double(match.output.1) else { return nil }
            let unit = match.output.2
            if unit.hasPrefix("d") {
                total += amount * 24 * 60
            } else if unit.hasPrefix("h") {
                total += amount * 60
            } else {
                total += amount
            }
            found = true
            leftover = leftover.replacingOccurrences(of: String(match.output.0), with: " ")
        }

        let rest = leftover
            .replacingOccurrences(of: "and", with: " ")
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",+")))
        guard found, rest.isEmpty else { return nil }
        return Int(total.rounded())
    }
}
