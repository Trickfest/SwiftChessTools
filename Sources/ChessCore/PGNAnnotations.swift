//
// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
// See NOTICE.md for upstream attribution and LICENSE for the MIT license.
//

import Foundation

/// A White-relative evaluation recorded in a PGN comment.
public struct PGNPositionEvaluation: Equatable, Sendable {
    public enum Score: Equatable, Sendable {
        /// Hundredths of a pawn. Positive scores favor White.
        case centipawns(Int)
        /// Mate distance as written after `#`. Positive favors White, negative favors Black.
        case mate(Int)
    }

    public let score: Score
    /// Search depth in plies, if the author supplied it after the score.
    public let depth: Int?
}

/// A recorded clock reading or elapsed move time, with millisecond precision.
public struct PGNAnnotationTime: Equatable, Sendable, CustomStringConvertible {
    public let milliseconds: Int

    public var description: String {
        let seconds = milliseconds / 1_000
        let base = "\(seconds / 3_600)" + String(format: ":%02d:%02d", seconds / 60 % 60, seconds % 60)
        guard milliseconds % 1_000 != 0 else { return base }
        var fraction = String(format: ".%03d", milliseconds % 1_000)
        while fraction.last == "0" { fraction.removeLast() }
        return base + fraction
    }
}

/// The four PGN annotation colors, independent of the app's rendering palette.
public enum PGNAnnotationColor: String, Equatable, Sendable {
    case red = "R"
    case green = "G"
    case yellow = "Y"
    case blue = "B"
}

public struct PGNAnnotationArrow: Equatable, Sendable {
    public let from: Square
    public let to: Square
    public let color: PGNAnnotationColor

    public init(from: Square, to: Square, color: PGNAnnotationColor) {
        self.from = from
        self.to = to
        self.color = color
    }
}

public struct PGNAnnotationSquare: Equatable, Sendable {
    public let square: Square
    public let color: PGNAnnotationColor

    public init(square: Square, color: PGNAnnotationColor) {
        self.square = square
        self.color = color
    }
}

/// A read-only interpretation of PGN comments. The original strings remain the source for export.
///
/// When several comments contain the same kind of score or time, the last valid value wins.
/// Board marks accumulate in source order. A malformed list is preserved as a whole.
public struct PGNAnnotations: Equatable, Sendable {
    public let rawComments: [String]
    /// Human-readable text with bracketed directives removed, separated by comment.
    public private(set) var prose = ""
    public private(set) var evaluation: PGNPositionEvaluation?
    public private(set) var clock: PGNAnnotationTime?
    public private(set) var elapsedMoveTime: PGNAnnotationTime?
    public private(set) var arrows: [PGNAnnotationArrow] = []
    public private(set) var squares: [PGNAnnotationSquare] = []
    /// Complete bracketed spellings of unsupported or malformed directives, in source order.
    public private(set) var unrecognizedDirectives: [String] = []

    public init(comments: [String]) {
        rawComments = comments
        var paragraphs: [String] = []
        for comment in comments {
            var text = ""
            var cursor = comment.startIndex
            for match in comment.matches(of: #/\[%([A-Za-z][A-Za-z0-9_]*)([^\[\]]*)\]/#) {
                Self.appendProse(comment[cursor..<match.range.lowerBound], to: &text)
                if !read(name: match.output.1, payload: match.output.2) {
                    unrecognizedDirectives.append(String(match.output.0))
                }
                cursor = match.range.upperBound
            }
            Self.appendProse(comment[cursor...], to: &text)
            if !text.isEmpty { paragraphs.append(text) }
        }
        prose = paragraphs.joined(separator: "\n")
    }

    private static func appendProse(_ fragment: Substring, to text: inout String) {
        let words = fragment.split(whereSeparator: \.isWhitespace)
        guard let first = words.first?.first else { return }
        // A directive between words acts as a space. Closing punctuation
        // still belongs to the preceding word, and opening punctuation to the next.
        if let last = text.last, !".,;:!?%…)]}’”".contains(first), !"([{‘“".contains(last) {
            text.append(" ")
        }
        text += words.joined(separator: " ")
    }

    private mutating func read(name: Substring, payload: Substring) -> Bool {
        guard payload.isEmpty || payload.first?.isWhitespace == true else { return false }
        let value = payload.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "eval":
            guard let parsed = Self.parseEvaluation(value) else { return false }
            evaluation = parsed
        case "clk", "emt":
            guard let parsed = Self.parseTime(value) else { return false }
            if name == "clk" { clock = parsed } else { elapsedMoveTime = parsed }
        case "cal":
            guard let marks = Self.parseList(value, item: { entry -> PGNAnnotationArrow? in
                guard let match = entry.wholeMatch(of: #/([RGBY])([a-h][1-8])([a-h][1-8])/#),
                      let color = PGNAnnotationColor(rawValue: String(match.output.1)) else { return nil }
                return .init(from: Square(coordinate: String(match.output.2)),
                             to: Square(coordinate: String(match.output.3)), color: color)
            }) else { return false }
            arrows += marks
        case "csl":
            guard let marks = Self.parseList(value, item: { entry -> PGNAnnotationSquare? in
                guard let match = entry.wholeMatch(of: #/([RGBY])([a-h][1-8])/#),
                      let color = PGNAnnotationColor(rawValue: String(match.output.1)) else { return nil }
                return .init(square: Square(coordinate: String(match.output.2)), color: color)
            }) else { return false }
            squares += marks
        default:
            return false
        }
        return true
    }

    private static func parseList<T>(_ value: String, item: (String) -> T?) -> [T]? {
        let entries = value.split(separator: ",", omittingEmptySubsequences: false)
        var result: [T] = []
        for entry in entries {
            guard let mark = item(entry.trimmingCharacters(in: .whitespacesAndNewlines)) else { return nil }
            result.append(mark)
        }
        return result.isEmpty ? nil : result
    }

    private static func parseEvaluation(_ value: String) -> PGNPositionEvaluation? {
        let fields = value.split(separator: ",", omittingEmptySubsequences: false)
        guard fields.count == 1 || fields.count == 2 else { return nil }
        var depth: Int?
        if fields.count == 2 {
            let depthText = fields[1].trimmingCharacters(in: .whitespacesAndNewlines)
            guard depthText.wholeMatch(of: #/[0-9]+/#) != nil,
                  let parsed = Int(depthText) else { return nil }
            depth = parsed
        }
        let score = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
        if let match = score.wholeMatch(of: #/[#]([+-]?[0-9]+)/#) {
            guard let moves = Int(match.output.1), moves != .min else { return nil }
            return .init(score: .mate(moves), depth: depth)
        }
        guard let match = score.wholeMatch(of: #/([+-]?)([0-9]+)(?:\.([0-9]+))?/#) else { return nil }
        // Work in decimal digits so 0.29, for example, is exactly 29 centipawns.
        let fraction = String((match.output.3 ?? "").prefix(3)) + "000"
        guard var magnitude = Int(String(match.output.2) + fraction.prefix(2)) else { return nil }
        if let thirdDigit = fraction.dropFirst(2).first, thirdDigit >= "5" {
            guard magnitude < .max else { return nil }
            magnitude += 1
        }
        return .init(score: .centipawns(match.output.1 == "-" ? -magnitude : magnitude), depth: depth)
    }

    private static func parseTime(_ value: String) -> PGNAnnotationTime? {
        guard let match = value.wholeMatch(of: #/([0-9]+):([0-5][0-9]):([0-5][0-9])(?:\.([0-9]{1,3}))?/#),
              let hours = Int(match.output.1), let minutes = Int(match.output.2),
              let seconds = Int(match.output.3) else { return nil }
        let fraction = String(match.output.4 ?? "") + "000"
        let remainder = (minutes * 60 + seconds) * 1_000 + (Int(fraction.prefix(3)) ?? 0)
        guard hours <= (Int.max - remainder) / 3_600_000 else { return nil }
        return .init(milliseconds: hours * 3_600_000 + remainder)
    }
}

public extension PGNMoveRecord {
    /// Decodes common PGN comment directives without changing the stored comments.
    var annotations: PGNAnnotations { PGNAnnotations(comments: comments) }
}
