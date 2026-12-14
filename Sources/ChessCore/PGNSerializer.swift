//
// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
//
// See NOTICE.md for upstream attribution and license details.
//
// Licensed under the MIT License.
// You may obtain a copy of the License at: https://opensource.org/licenses/MIT
// See the LICENSE file for more information.
//

import Foundation

/// A one-based source location in PGN text.
public struct PGNSourceLocation: Equatable, Sendable, CustomStringConvertible {

    /// One-based line number.
    public let line: Int

    /// One-based column number.
    public let column: Int

    /// Creates a source location.
    public init(line: Int, column: Int) {
        self.line = line
        self.column = column
    }

    /// Human-readable source location.
    public var description: String {
        "line \(line), column \(column)"
    }

}

/// Context attached to PGN parser and semantic replay failures.
public struct PGNParsingContext: Equatable, Sendable, CustomStringConvertible {

    /// Zero-based game index within a parsed PGN database.
    public let gameIndex: Int?

    /// One-based ply within the game.
    public let ply: Int?

    /// Full-move number associated with the failure.
    public let moveNumber: Int?

    /// Token text associated with the failure, when available.
    public let token: String?

    /// Source location associated with the failure, when available.
    public let location: PGNSourceLocation?

    /// Why a syntactically valid FEN tag failed position validation.
    /// Set only for a setup position rejected by `PGNParsingError.invalidTag`.
    public fileprivate(set) var positionValidationError: PositionValidationError?

    /// Creates parser context.
    public init(
        gameIndex: Int? = nil,
        ply: Int? = nil,
        moveNumber: Int? = nil,
        token: String? = nil,
        location: PGNSourceLocation? = nil
    ) {
        self.gameIndex = gameIndex
        self.ply = ply
        self.moveNumber = moveNumber
        self.token = token
        self.location = location
    }

    /// Human-readable context.
    public var description: String {
        var parts: [String] = []
        if let gameIndex {
            parts.append("game \(gameIndex + 1)")
        }
        if let moveNumber {
            parts.append("move \(moveNumber)")
        }
        if let ply {
            parts.append("ply \(ply)")
        }
        if let token {
            parts.append("token \(token)")
        }
        if let location {
            parts.append(location.description)
        }
        return parts.isEmpty ? "unknown context" : parts.joined(separator: ", ")
    }

}

/// Errors thrown while parsing Portable Game Notation.
public enum PGNParsingError: Error, Equatable, CustomStringConvertible, LocalizedError {
    /// The PGN input contains no parseable game text.
    case emptyInput

    /// A single-game parser found zero or multiple games.
    case expectedSingleGame(actual: Int)

    /// A quoted PGN string was not closed before the end of input.
    case unterminatedString(PGNSourceLocation)

    /// A brace comment was not closed before the end of input.
    case unterminatedComment(PGNSourceLocation)

    /// A tag pair is malformed or its FEN describes an invalid position.
    /// For the latter, inspect `PGNParsingContext.positionValidationError`.
    case invalidTag(PGNParsingContext)

    /// A result marker is not one of the PGN result values.
    case invalidResultMarker(String, PGNParsingContext)

    /// A numeric annotation glyph is malformed or out of range.
    case invalidNAG(String, PGNParsingContext)

    /// The parser found a token that is not valid at its location.
    case unexpectedToken(String, PGNParsingContext)

    /// A PGN game is missing its movetext result marker.
    case missingResult(PGNParsingContext)

    /// The Result tag and movetext result marker disagree.
    case resultMismatch(tag: PGNResult, movetext: PGNResult, PGNParsingContext)

    /// A SetUp tag value is not valid for setup-position import.
    case invalidSetUpValue(String, PGNParsingContext)

    /// A setup game has SetUp enabled but no FEN tag.
    case missingFEN(PGNParsingContext)

    /// The FEN tag could not be parsed.
    case fenParsingFailed(String, FENParsingError, PGNParsingContext)

    /// A SAN token could not be resolved to exactly one legal move.
    case sanParsingFailed(String, SANParsingError, PGNParsingContext)

    /// The PGN result contradicts the status reached by replaying the mainline.
    case resultConflictsWithFinalStatus(result: PGNResult, status: GameStatus, PGNParsingContext)

    /// The mainline-only importer encountered a recursive annotation variation.
    case unsupportedRecursiveVariation(PGNParsingContext)

    /// Human-readable error text.
    public var description: String {
        switch self {
        case .emptyInput:
            return "PGN input is empty."
        case let .expectedSingleGame(actual):
            return "Expected one PGN game, found \(actual)."
        case let .unterminatedString(location):
            return "Unterminated PGN string at \(location)."
        case let .unterminatedComment(location):
            return "Unterminated PGN comment at \(location)."
        case let .invalidTag(context):
            if let error = context.positionValidationError {
                return "Invalid PGN FEN at \(context): \(error.description)"
            }
            return "Invalid PGN tag at \(context)."
        case let .invalidResultMarker(value, context):
            return "Invalid PGN result marker '\(value)' at \(context)."
        case let .invalidNAG(value, context):
            return "Invalid PGN numeric annotation glyph '\(value)' at \(context)."
        case let .unexpectedToken(value, context):
            return "Unexpected PGN token '\(value)' at \(context)."
        case let .missingResult(context):
            return "PGN game is missing a movetext result marker at \(context)."
        case let .resultMismatch(tag, movetext, context):
            return "PGN Result tag \(tag) does not match movetext result \(movetext) at \(context)."
        case let .invalidSetUpValue(value, context):
            return "Invalid PGN SetUp tag value '\(value)' at \(context)."
        case let .missingFEN(context):
            return "PGN SetUp tag requires a FEN tag at \(context)."
        case let .fenParsingFailed(value, error, context):
            return "Invalid PGN FEN '\(value)' at \(context): \(error.description)"
        case let .sanParsingFailed(value, error, context):
            return "Invalid PGN SAN '\(value)' at \(context): \(error.description)"
        case let .resultConflictsWithFinalStatus(result, status, context):
            return "PGN result \(result) conflicts with final status \(status) at \(context)."
        case let .unsupportedRecursiveVariation(context):
            return "Use annotatedGame(from:) or annotatedGames(from:) to import PGN variations at \(context)."
        }
    }

    /// Localized parsing failure text.
    public var errorDescription: String? {
        description
    }
}

/// Errors thrown while building PGN from move lists.
public enum PGNSerializationError: Error, Equatable, CustomStringConvertible, LocalizedError {
    /// A move cannot be legally replayed while building PGN.
    case illegalMove(Move, PGNParsingContext)

    /// A manually supplied move record does not match replayed game state.
    case invalidMoveRecord(PGNMoveRecordValidationFailure, PGNParsingContext)

    /// A manually supplied final position does not match replayed moves.
    case finalPositionMismatch(expected: Position, actual: Position, PGNParsingContext)

    /// A manually supplied final status does not match replayed moves.
    case finalStatusMismatch(expected: GameStatus, actual: GameStatus, PGNParsingContext)

    /// The requested PGN result contradicts the replayed final status.
    case resultConflictsWithFinalStatus(result: PGNResult, status: GameStatus, PGNParsingContext)

    /// Human-readable error text.
    public var description: String {
        switch self {
        case let .illegalMove(move, context):
            return "Cannot serialize illegal move \(move) at \(context)."
        case let .invalidMoveRecord(reason, context):
            return "Cannot serialize invalid PGN move record: \(reason) at \(context)."
        case let .finalPositionMismatch(_, _, context):
            return "Cannot serialize PGN game because finalPosition does not match replayed moves at \(context)."
        case let .finalStatusMismatch(expected, actual, context):
            return "Cannot serialize PGN game because finalStatus \(actual) does not match replayed status \(expected) at \(context)."
        case let .resultConflictsWithFinalStatus(result, status, context):
            return "Cannot serialize result \(result) because final status is \(status) at \(context)."
        }
    }

    /// Localized serialization failure text.
    public var errorDescription: String? {
        description
    }
}

/// Validation failures for manually constructed PGN move records.
public enum PGNMoveRecordValidationFailure: Equatable, Sendable, CustomStringConvertible {
    /// The record's ply does not match its replay position.
    case ply(expected: Int, actual: Int)

    /// The record's full-move number does not match its replay position.
    case moveNumber(expected: Int, actual: Int)

    /// The record's side to move does not match its replay position.
    case color(expected: PieceColor, actual: PieceColor)

    /// The record's SAN does not match canonical SAN for its replay position.
    case san(expected: String, actual: String)

    /// Human-readable validation failure text.
    public var description: String {
        switch self {
        case let .ply(expected, actual):
            return "expected ply \(expected), found \(actual)"
        case let .moveNumber(expected, actual):
            return "expected move number \(expected), found \(actual)"
        case let .color(expected, actual):
            return "expected \(expected) to move, found \(actual)"
        case let .san(expected, actual):
            return "expected SAN \(expected), found \(actual)"
        }
    }
}

/// A PGN tag pair such as `[Event "Casual Game"]`.
///
/// Tag names are stored exactly as supplied. PGN's seven-tag roster is added
/// when exporting through `PGNSerializer` if callers omit those tags.
public struct PGNTagPair: Equatable, Sendable {

    /// Tag name.
    public let name: String

    /// Tag value without surrounding quotes.
    public let value: String

    /// Creates a tag pair.
    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }

}

/// A PGN game result.
///
/// PGN results include externally ended or unfinished games. `PGNResult` can
/// represent a result marker even when `GameStatus` is still ongoing.
public enum PGNResult: String, CaseIterable, Equatable, Sendable, CustomStringConvertible {
    /// White won the game.
    case whiteWins = "1-0"

    /// Black won the game.
    case blackWins = "0-1"

    /// The game ended in a draw.
    case draw = "1/2-1/2"

    /// The game is unfinished or ended externally without a known result.
    case unfinished = "*"

    /// Creates a result from a PGN result marker.
    public init?(marker: String) {
        self.init(rawValue: marker)
    }

    /// Creates the required PGN result for a terminal game status.
    ///
    /// Returns `nil` for ongoing positions because PGN games may end externally
    /// by resignation, timeout, adjudication, agreement, or remain unfinished.
    public init?(terminalStatus status: GameStatus) {
        switch status {
        case .ongoing:
            return nil
        case let .checkmate(winner):
            self = winner == .white ? .whiteWins : .blackWins
        case .draw:
            self = .draw
        }
    }

    /// PGN result marker.
    public var description: String {
        rawValue
    }
}

/// A PGN numeric annotation glyph.
///
/// NAGs are preserved during parsing and export but are not interpreted by
/// ChessCore.
public struct PGNNumericAnnotationGlyph: RawRepresentable, Hashable, Sendable, CustomStringConvertible {

    /// Numeric annotation value.
    public let rawValue: Int

    /// Creates a NAG value in the PGN-defined 0...255 range.
    public init?(rawValue: Int) {
        guard (0...255).contains(rawValue) else {
            return nil
        }
        self.rawValue = rawValue
    }

    /// PGN NAG spelling such as `$1`.
    public var description: String {
        "$\(rawValue)"
    }

}

/// A semantically validated move from a PGN mainline or variation.
///
/// Each record is produced by replaying SAN through `Game` and `SANSerializer`.
/// Comments and NAGs remain attached to the move they followed in source PGN.
public struct PGNMoveRecord: Equatable, Sendable {

    /// One-based ply along this line, counted from the initial position.
    public let ply: Int

    /// Full-move number for this move.
    public let moveNumber: Int

    /// Side that made this move.
    public let color: PieceColor

    /// Canonical SAN for the move in its pre-move position.
    public let san: String

    /// SAN token as it appeared in the source PGN, after symbolic annotations
    /// such as `!` or `?` were removed.
    public let sourceSAN: String

    /// Concrete move resolved by semantic replay.
    public let move: Move

    /// Comments attached to this move. Lichess clock and eval comments are
    /// preserved as ordinary PGN comments.
    public let comments: [String]

    /// Numeric annotation glyphs attached to this move.
    public let nags: [PGNNumericAnnotationGlyph]

    /// Creates a PGN move record.
    public init(
        ply: Int,
        moveNumber: Int,
        color: PieceColor,
        san: String,
        sourceSAN: String,
        move: Move,
        comments: [String] = [],
        nags: [PGNNumericAnnotationGlyph] = []
    ) {
        self.ply = ply
        self.moveNumber = moveNumber
        self.color = color
        self.san = san
        self.sourceSAN = sourceSAN
        self.move = move
        self.comments = comments
        self.nags = nags
    }

}

/// A parsed and semantically validated PGN game.
///
/// `PGNGame` stores source tags, validated mainline records, the initial and
/// final positions, and the final ChessCore status reached by replay. It does
/// not model recursive annotation variations or a full PGN game tree.
public struct PGNGame: Equatable, Sendable {

    /// Tag pairs in source order.
    public let tagPairs: [PGNTagPair]

    /// Starting position, either the standard initial position or the FEN tag
    /// position for setup games.
    public let initialPosition: Position

    /// Validated mainline move records.
    public let moveRecords: [PGNMoveRecord]

    /// Game result from the movetext result marker.
    public let result: PGNResult

    /// Final position after replaying the mainline.
    public let finalPosition: Position

    /// Final status after replaying the mainline.
    public let finalStatus: GameStatus

    /// Creates a validated PGN game model.
    public init(
        tagPairs: [PGNTagPair],
        initialPosition: Position,
        moveRecords: [PGNMoveRecord],
        result: PGNResult,
        finalPosition: Position,
        finalStatus: GameStatus
    ) {
        self.tagPairs = tagPairs
        self.initialPosition = initialPosition
        self.moveRecords = moveRecords
        self.result = result
        self.finalPosition = finalPosition
        self.finalStatus = finalStatus
    }

    /// Mainline moves in order.
    public var mainlineMoves: [Move] {
        moveRecords.map(\.move)
    }

    /// Final outcome when the replayed final status has one.
    public var finalOutcome: GameOutcome? {
        finalStatus.outcome
    }

    /// Required PGN result for the final status, when ChessCore can prove one.
    ///
    /// Returns `nil` for ongoing positions because those PGNs may represent
    /// resignation, timeout, adjudication, agreement, or unfinished games.
    public var requiredResultForFinalStatus: PGNResult? {
        PGNResult(terminalStatus: finalStatus)
    }

    /// `true` when the PGN result does not contradict the final status.
    public var resultMatchesFinalStatus: Bool {
        guard let requiredResultForFinalStatus else {
            return true
        }
        return result == requiredResultForFinalStatus
    }

    /// Returns the first value for a tag name, using PGN's case-sensitive tag
    /// names.
    public func tagValue(for name: String) -> String? {
        tagPairs.first { $0.name == name }?.value
    }

}

/// Parses, validates, and exports Portable Game Notation.
///
/// The serializer is syntax-aware and rules-aware. It tokenizes PGN, parses tag
/// pairs and movetext, validates any FEN starting position, then replays
/// SAN moves through `Game`. Both importers reject an invalid setup before
/// replaying any moves in that game, even when there are no moves.
/// Export validates manually constructed `PGNGame` values before producing
/// deterministic reduced PGN text.
///
/// ```swift
/// let serializer = PGNSerializer()
/// let game = try serializer.game(from: "[Result \"*\"]\n\n1. e4 *")
/// let exported = try serializer.pgn(from: game)
/// ```
public final class PGNSerializer {

    /// Full FEN for the standard starting position.
    public static let standardStartingFEN = Position.standardStartingFEN

    private static let standardInitialPosition = Position.standard

    private static let standardTagNames = [
        "Event", "Site", "Date", "Round", "White", "Black", "Result",
    ]

    private let sanSerializer: SANSerializer
    private let fenSerializer: FENSerializer

    /// Creates a PGN serializer.
    public init(
        sanSerializer: SANSerializer = SANSerializer(),
        fenSerializer: FENSerializer = FENSerializer()
    ) {
        self.sanSerializer = sanSerializer
        self.fenSerializer = fenSerializer
    }

    /// Parses exactly one PGN game.
    ///
    /// Parsing is syntax-aware and then semantically validates every SAN move by
    /// replaying it through `Game` and `SANSerializer`.
    public func game(from pgn: String) throws -> PGNGame {
        let games = try self.games(from: pgn)
        guard games.count == 1 else {
            throw PGNParsingError.expectedSingleGame(actual: games.count)
        }
        return games[0]
    }

    /// Parses a PGN database containing one or more games.
    ///
    /// Comments and NAGs are preserved on the nearest preceding move. Recursive
    /// annotation variations are rejected. Use `annotatedGames(from:)` to retain them.
    public func games(from pgn: String) throws -> [PGNGame] {
        var lexer = PGNLexer(input: pgn)
        let tokens = try lexer.tokens()
        var parser = PGNSyntaxParser(tokens: tokens)
        let parsedGames = try parser.parseGames()
        return try parsedGames.enumerated().map { gameIndex, parsedGame in
            try self.validatedGame(from: parsedGame, gameIndex: gameIndex)
        }
    }

    /// Parses exactly one game, preserving its annotated mainline and recursive variations.
    public func annotatedGame(from pgn: String) throws -> AnnotatedPGNGame {
        let games = try annotatedGames(from: pgn)
        guard games.count == 1 else { throw PGNParsingError.expectedSingleGame(actual: games.count) }
        return games[0]
    }

    /// Parses a database of annotated games. Each branch replays from the position
    /// before the move it varies. The game result applies to the mainline.
    public func annotatedGames(from pgn: String) throws -> [AnnotatedPGNGame] {
        var lexer = PGNLexer(input: pgn)
        var parser = PGNSyntaxParser(tokens: try lexer.tokens())
        return try parser.parseGames(includingVariations: true).enumerated().map { index, parsed in
            try validatedTree(from: parsed, gameIndex: index)
        }
    }

    /// Builds a PGN game model from standard-position moves.
    ///
    /// Moves are replayed from the standard starting position and converted to
    /// canonical SAN records.
    public func game(
        moves: [Move],
        tags: [PGNTagPair] = [],
        result: PGNResult = .unfinished
    ) throws -> PGNGame {
        try self.game(
            initialPosition: Self.standardInitialPosition,
            moves: moves,
            tags: tags,
            result: result
        )
    }

    /// Builds a PGN game model from an initial position and concrete moves.
    ///
    /// Use this overload for FEN-backed games or position studies. Export will
    /// include setup tags when the initial position is not standard.
    /// Throws `FENParsingError` for invalid move counters or
    /// `PositionValidationError` for a structurally invalid starting position.
    public func game(
        initialPosition: Position,
        moves: [Move],
        tags: [PGNTagPair] = [],
        result: PGNResult = .unfinished
    ) throws -> PGNGame {
        let game = try self.gameForExport(from: initialPosition)
        var records: [PGNMoveRecord] = []

        for move in moves {
            let ply = records.count + 1
            let context = PGNParsingContext(
                ply: ply,
                moveNumber: game.position.counter.fullMoves,
                token: move.description
            )

            guard game.legalMoves.contains(move) else {
                throw PGNSerializationError.illegalMove(move, context)
            }

            let san = self.sanSerializer.san(for: move, in: game)
            records.append(PGNMoveRecord(
                ply: ply,
                moveNumber: game.position.counter.fullMoves,
                color: game.position.state.turn,
                san: san,
                sourceSAN: san,
                move: move
            ))
            game.apply(move: move)
        }

        try self.validateSerializedResult(result, against: game.status)

        return PGNGame(
            tagPairs: self.tagsWithResult(tags, result: result),
            initialPosition: initialPosition,
            moveRecords: records,
            result: result,
            finalPosition: game.position,
            finalStatus: game.status
        )
    }

    /// Exports a PGN game in deterministic reduced export style, preserving
    /// move comments and NAGs when present.
    ///
    /// Before exporting, the serializer validates the starting position, replays
    /// the move records and checks the final position, status and result.
    /// Invalid initial counters throw `FENParsingError`, and structural issues
    /// throw `PositionValidationError`.
    public func pgn(from game: PGNGame, lineWidth: Int = 80) throws -> String {
        try self.validateSerializedGame(game)
        return formattedPGN(for: game, tokens: movetextTokens(for: game), lineWidth: lineWidth)
    }

    /// Exports the full tree using canonical SAN, standard tag ordering, and
    /// the original order of moves, variations, comments, and glyphs. A comment
    /// containing a literal closing brace is written as a semicolon line.
    public func pgn(from game: AnnotatedPGNGame, lineWidth: Int = 80) throws -> String {
        var tokens: [String] = []
        var opening = ""
        var needsBlackMoveNumber = true

        func append(_ text: String) {
            tokens.append(opening + text)
            opening = ""
        }

        for event in game.events {
            switch event {
            case let .move(index):
                guard let record = game.nodes[index].moveRecord else { continue }
                if record.color == .white {
                    append("\(record.moveNumber).")
                } else if needsBlackMoveNumber {
                    append("\(record.moveNumber)...")
                }
                append(record.san)
                needsBlackMoveNumber = false
            case let .comment(comment):
                append(comment.contains("}") ? "; \(comment)\n" : "{ \(comment) }")
            case let .nag(nag):
                append(nag.description)
            case .beginVariation:
                opening = "("
                needsBlackMoveNumber = true
            case .endVariation:
                tokens[tokens.count - 1] += ")"
                needsBlackMoveNumber = true
            }
        }

        append(game.mainline.result.rawValue)
        return formattedPGN(for: game.mainline, tokens: tokens, lineWidth: lineWidth)
    }

    /// Builds and exports standard-position moves as PGN.
    ///
    /// This convenience combines `game(moves:tags:result:)` and
    /// `pgn(from:lineWidth:)`.
    public func pgn(
        moves: [Move],
        tags: [PGNTagPair] = [],
        result: PGNResult = .unfinished,
        lineWidth: Int = 80
    ) throws -> String {
        try self.pgn(
            from: self.game(moves: moves, tags: tags, result: result),
            lineWidth: lineWidth
        )
    }

    /// Builds and exports moves from an explicit initial position as PGN.
    ///
    /// This convenience combines `game(initialPosition:moves:tags:result:)`
    /// and `pgn(from:lineWidth:)`.
    public func pgn(
        initialPosition: Position,
        moves: [Move],
        tags: [PGNTagPair] = [],
        result: PGNResult = .unfinished,
        lineWidth: Int = 80
    ) throws -> String {
        try self.pgn(
            from: self.game(
                initialPosition: initialPosition,
                moves: moves,
                tags: tags,
                result: result
            ),
            lineWidth: lineWidth
        )
    }

    private func validatedGame(from parsedGame: PGNParsedGame, gameIndex: Int) throws -> PGNGame {
        let result = try self.result(from: parsedGame, gameIndex: gameIndex)
        let initialPosition = try self.initialPosition(from: parsedGame, gameIndex: gameIndex)
        let game = Game(position: initialPosition)
        var records: [PGNMoveRecord] = []

        for parsedMove in parsedGame.moves {
            let record = try moveRecord(from: parsedMove, in: game, ply: records.count + 1, gameIndex: gameIndex)
            records.append(record)
            game.apply(move: record.move)
        }

        try self.validateParsedResult(
            result,
            against: game.status,
            context: PGNParsingContext(gameIndex: gameIndex)
        )

        return PGNGame(
            tagPairs: parsedGame.tags,
            initialPosition: initialPosition,
            moveRecords: records,
            result: result,
            finalPosition: game.position,
            finalStatus: game.status
        )
    }

    private func moveRecord(
        from parsed: PGNParsedMove, in game: Game, ply: Int, gameIndex: Int
    ) throws -> PGNMoveRecord {
        let move: Move
        do {
            move = try sanSerializer.move(for: parsed.san, in: game)
        } catch let error as SANParsingError {
            let context = PGNParsingContext(gameIndex: gameIndex, ply: ply,
                moveNumber: game.position.counter.fullMoves, token: parsed.san, location: parsed.location)
            throw PGNParsingError.sanParsingFailed(parsed.san, error, context)
        }
        return PGNMoveRecord(
            ply: ply, moveNumber: game.position.counter.fullMoves, color: game.position.state.turn,
            san: sanSerializer.san(for: move, in: game), sourceSAN: parsed.san, move: move,
            comments: parsed.comments, nags: parsed.nags
        )
    }

    private func validatedTree(from parsed: PGNParsedGame, gameIndex: Int) throws -> AnnotatedPGNGame {
        let result = try result(from: parsed, gameIndex: gameIndex)
        let initial = try initialPosition(from: parsed, gameIndex: gameIndex)
        let id = UUID()
        let root = AnnotatedPGNNode(id: PGNNodeID(gameID: id, rawValue: 0), parentID: nil, childIDs: [],
            moveRecord: nil, position: initial, leadingComments: parsed.rootComments)
        var nodes = [root]
        let mainGame = Game(position: initial)
        var mainRecords: [PGNMoveRecord] = []
        var mainTip = root.id

        // Parents always precede their children in PGN source order. The main
        // line retains its full game history for final-status validation.
        for move in parsed.moves {
            let parentID = nodes[move.parentIndex].id
            let onMainline = parentID == mainTip
            let game = onMainline ? mainGame : Game(position: nodes[move.parentIndex].position)
            let ply = (nodes[move.parentIndex].moveRecord?.ply ?? 0) + 1
            let record = try moveRecord(from: move, in: game, ply: ply, gameIndex: gameIndex)
            game.apply(move: record.move)

            let nodeID = PGNNodeID(gameID: id, rawValue: nodes.count)
            nodes[move.parentIndex].childIDs.append(nodeID)
            nodes.append(AnnotatedPGNNode(id: nodeID, parentID: parentID, childIDs: [], moveRecord: record,
                position: game.position, leadingComments: move.leadingComments))
            if onMainline {
                mainRecords.append(record)
                mainTip = nodeID
            }
        }

        let status = mainGame.status
        try validateParsedResult(result, against: status, context: PGNParsingContext(gameIndex: gameIndex))
        let mainline = PGNGame(tagPairs: parsed.tags, initialPosition: initial, moveRecords: mainRecords,
            result: result, finalPosition: mainGame.position, finalStatus: status)
        return AnnotatedPGNGame(id: id, mainline: mainline, nodes: nodes, events: parsed.events)
    }

    private func result(from parsedGame: PGNParsedGame, gameIndex: Int) throws -> PGNResult {
        guard let movetextResult = parsedGame.result else {
            throw PGNParsingError.missingResult(PGNParsingContext(gameIndex: gameIndex))
        }

        if let resultTagValue = parsedGame.tagValue(for: "Result") {
            guard let tagResult = PGNResult(marker: resultTagValue) else {
                throw PGNParsingError.invalidResultMarker(
                    resultTagValue,
                    PGNParsingContext(gameIndex: gameIndex, token: resultTagValue)
                )
            }
            guard tagResult == movetextResult else {
                throw PGNParsingError.resultMismatch(
                    tag: tagResult,
                    movetext: movetextResult,
                    PGNParsingContext(gameIndex: gameIndex)
                )
            }
        }

        return movetextResult
    }

    private func validateParsedResult(
        _ result: PGNResult,
        against status: GameStatus,
        context: PGNParsingContext
    ) throws {
        guard let expectedResult = self.expectedPGNResult(for: status) else {
            return
        }
        guard result == expectedResult else {
            throw PGNParsingError.resultConflictsWithFinalStatus(
                result: result,
                status: status,
                context
            )
        }
    }

    private func validateSerializedResult(_ result: PGNResult, against status: GameStatus) throws {
        guard let expectedResult = PGNResult(terminalStatus: status) else {
            return
        }
        guard result == expectedResult else {
            throw PGNSerializationError.resultConflictsWithFinalStatus(
                result: result,
                status: status,
                PGNParsingContext()
            )
        }
    }

    private func expectedPGNResult(for status: GameStatus) -> PGNResult? {
        PGNResult(terminalStatus: status)
    }

    private func gameForExport(from position: Position) throws -> Game {
        // Callers can supply an edited position without going through FEN import.
        guard position.counter.halfMoves >= 0 else {
            throw FENParsingError.invalidHalfmoveClock(String(position.counter.halfMoves))
        }
        guard position.counter.fullMoves > 0 else {
            throw FENParsingError.invalidFullmoveNumber(String(position.counter.fullMoves))
        }
        try PositionValidator().validate(position)
        return Game(position: position)
    }

    private func validateSerializedGame(_ pgnGame: PGNGame) throws {
        let game = try self.gameForExport(from: pgnGame.initialPosition)

        for (offset, record) in pgnGame.moveRecords.enumerated() {
            let expectedPly = offset + 1
            let context = PGNParsingContext(
                ply: expectedPly,
                moveNumber: game.position.counter.fullMoves,
                token: record.san
            )

            guard record.ply == expectedPly else {
                throw PGNSerializationError.invalidMoveRecord(
                    .ply(expected: expectedPly, actual: record.ply),
                    context
                )
            }
            guard record.moveNumber == game.position.counter.fullMoves else {
                throw PGNSerializationError.invalidMoveRecord(
                    .moveNumber(expected: game.position.counter.fullMoves, actual: record.moveNumber),
                    context
                )
            }
            guard record.color == game.position.state.turn else {
                throw PGNSerializationError.invalidMoveRecord(
                    .color(expected: game.position.state.turn, actual: record.color),
                    context
                )
            }
            guard game.legalMoves.contains(record.move) else {
                throw PGNSerializationError.illegalMove(record.move, context)
            }

            let canonicalSAN = self.sanSerializer.san(for: record.move, in: game)
            guard record.san == canonicalSAN else {
                throw PGNSerializationError.invalidMoveRecord(
                    .san(expected: canonicalSAN, actual: record.san),
                    context
                )
            }

            game.apply(move: record.move)
        }

        let context = PGNParsingContext(ply: pgnGame.moveRecords.count)
        guard game.position == pgnGame.finalPosition else {
            throw PGNSerializationError.finalPositionMismatch(
                expected: game.position,
                actual: pgnGame.finalPosition,
                context
            )
        }
        guard game.status == pgnGame.finalStatus else {
            throw PGNSerializationError.finalStatusMismatch(
                expected: game.status,
                actual: pgnGame.finalStatus,
                context
            )
        }

        try self.validateSerializedResult(pgnGame.result, against: game.status)
    }

    private func initialPosition(from parsedGame: PGNParsedGame, gameIndex: Int) throws -> Position {
        if let setUp = parsedGame.tagValue(for: "SetUp"), setUp != "0", setUp != "1" {
            throw PGNParsingError.invalidSetUpValue(
                setUp,
                PGNParsingContext(gameIndex: gameIndex, token: setUp)
            )
        }

        if parsedGame.tagValue(for: "SetUp") == "1", parsedGame.tagValue(for: "FEN") == nil {
            throw PGNParsingError.missingFEN(PGNParsingContext(gameIndex: gameIndex))
        }

        guard let fen = parsedGame.tagValue(for: "FEN") else {
            return Self.standardInitialPosition
        }

        var context = PGNParsingContext(gameIndex: gameIndex, token: fen)
        do {
            return try self.fenSerializer.validatedPosition(from: fen)
        } catch let error as FENParsingError {
            throw PGNParsingError.fenParsingFailed(fen, error, context)
        } catch let error as PositionValidationError {
            context.positionValidationError = error
            throw PGNParsingError.invalidTag(context)
        }
    }

    private func tagsWithResult(_ tags: [PGNTagPair], result: PGNResult) -> [PGNTagPair] {
        tags.filter { $0.name != "Result" } + [PGNTagPair(name: "Result", value: result.rawValue)]
    }

    private func exportTagPairs(for game: PGNGame) -> [PGNTagPair] {
        let defaults = [
            "Event": "?",
            "Site": "?",
            "Date": "????.??.??",
            "Round": "?",
            "White": "?",
            "Black": "?",
            "Result": game.result.rawValue,
        ]

        let standardTags = Self.standardTagNames.map { name in
            if name == "Result" {
                return PGNTagPair(name: name, value: game.result.rawValue)
            }
            return PGNTagPair(name: name, value: game.tagValue(for: name) ?? defaults[name]!)
        }

        var tags = standardTags
        if self.fenSerializer.fen(from: game.initialPosition) != Self.standardStartingFEN {
            tags.append(PGNTagPair(name: "SetUp", value: "1"))
            tags.append(PGNTagPair(name: "FEN", value: self.fenSerializer.fen(from: game.initialPosition)))
        }

        let skippedNames = Set(Self.standardTagNames + ["SetUp", "FEN"])
        tags += game.tagPairs.filter { !skippedNames.contains($0.name) }
        return tags
    }

    private func formattedPGN(for game: PGNGame, tokens: [String], lineWidth: Int) -> String {
        let headers = exportTagPairs(for: game).map { "[\($0.name) \"\(escapedTagValue($0.value))\"]" }
        let text = wrappedMovetext(tokens, lineWidth: lineWidth)
        return (headers + ["", text]).joined(separator: "\n") + "\n"
    }

    private func escapedTagValue(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    private func movetextTokens(for game: PGNGame) -> [String] {
        var tokens: [String] = []
        var previousColor: PieceColor?

        for record in game.moveRecords {
            if record.color == .white {
                tokens.append("\(record.moveNumber).")
            } else if previousColor != .white {
                tokens.append("\(record.moveNumber)...")
            }

            tokens.append(record.san)
            tokens += record.nags.map(\.description)
            tokens += record.comments.map { "{ \(self.sanitizedComment($0)) }" }
            previousColor = record.color
        }

        tokens.append(game.result.rawValue)
        return tokens
    }

    private func sanitizedComment(_ comment: String) -> String {
        comment.replacingOccurrences(of: "}", with: "")
    }

    private func wrappedMovetext(_ tokens: [String], lineWidth: Int) -> String {
        guard lineWidth > 0 else {
            return tokens.joined(separator: " ")
        }

        var lines: [String] = []
        var currentLine = ""

        for token in tokens {
            if currentLine.isEmpty {
                currentLine = token
            } else if currentLine.count + 1 + token.count > lineWidth {
                lines.append(currentLine)
                currentLine = token
            } else {
                currentLine += " " + token
            }
        }

        if !currentLine.isEmpty {
            lines.append(currentLine)
        }

        return lines.joined(separator: "\n")
    }

}

private struct PGNParsedGame: Equatable {
    var tags: [PGNTagPair]
    var moves: [PGNParsedMove]
    var result: PGNResult?
    var rootComments: [String]
    var events: [PGNMovetextEvent]

    func tagValue(for name: String) -> String? {
        tags.first { $0.name == name }?.value
    }
}

private struct PGNParsedMove: Equatable {
    var parentIndex: Int
    var leadingComments: [String]
    var san: String
    var comments: [String]
    var nags: [PGNNumericAnnotationGlyph]
    var location: PGNSourceLocation
}

private struct PGNToken: Equatable {
    enum Kind: Equatable {
        case leftBracket
        case rightBracket
        case leftParenthesis
        case rightParenthesis
        case dot
        case string(String)
        case symbol(String)
        case comment(String)
        case nag(PGNNumericAnnotationGlyph)
    }

    var kind: Kind
    var location: PGNSourceLocation

    var text: String {
        switch kind {
        case .leftBracket:
            return "["
        case .rightBracket:
            return "]"
        case .leftParenthesis:
            return "("
        case .rightParenthesis:
            return ")"
        case .dot:
            return "."
        case let .string(value):
            return "\"\(value)\""
        case let .symbol(value):
            return value
        case let .comment(value):
            return "{\(value)}"
        case let .nag(value):
            return value.description
        }
    }
}

private struct PGNLexer {
    let input: String
    private var index: String.Index
    private var line = 1
    private var column = 1

    init(input: String) {
        self.input = input
        self.index = input.startIndex
    }

    mutating func tokens() throws -> [PGNToken] {
        var tokens: [PGNToken] = []

        while !self.isAtEnd {
            let character = self.currentCharacter

            if character == "\u{FEFF}", self.line == 1, self.column == 1 {
                // A UTF-8 BOM is transport metadata, not source text. Consume
                // it without shifting the first PGN token away from column 1.
                self.index = self.input.index(after: self.index)
            } else if character == "%", self.column == 1 {
                self.skipLine()
            } else if character.isWhitespace {
                self.advance()
            } else {
                let location = self.location
                switch character {
                case "[":
                    self.advance()
                    tokens.append(PGNToken(kind: .leftBracket, location: location))
                case "]":
                    self.advance()
                    tokens.append(PGNToken(kind: .rightBracket, location: location))
                case "(":
                    self.advance()
                    tokens.append(PGNToken(kind: .leftParenthesis, location: location))
                case ")":
                    self.advance()
                    tokens.append(PGNToken(kind: .rightParenthesis, location: location))
                case "}":
                    throw PGNParsingError.unexpectedToken("}", PGNParsingContext(token: "}", location: location))
                case ".":
                    self.advance()
                    tokens.append(PGNToken(kind: .dot, location: location))
                case "\"":
                    tokens.append(PGNToken(
                        kind: .string(try self.readString(startingAt: location)),
                        location: location
                    ))
                case "{":
                    tokens.append(PGNToken(
                        kind: .comment(try self.readBraceComment(startingAt: location)),
                        location: location
                    ))
                case ";":
                    tokens.append(PGNToken(
                        kind: .comment(self.readLineComment()),
                        location: location
                    ))
                case "$":
                    tokens.append(PGNToken(
                        kind: .nag(try self.readNAG(startingAt: location)),
                        location: location
                    ))
                default:
                    tokens.append(PGNToken(
                        kind: .symbol(self.readSymbol()),
                        location: location
                    ))
                }
            }
        }

        return tokens
    }

    private var isAtEnd: Bool {
        index == input.endIndex
    }

    private var currentCharacter: Character {
        input[index]
    }

    private var location: PGNSourceLocation {
        PGNSourceLocation(line: line, column: column)
    }

    private mutating func advance() {
        let character = input[index]
        index = input.index(after: index)
        if character.isNewline {
            line += 1
            column = 1
        } else {
            column += 1
        }
    }

    private mutating func skipLine() {
        while !isAtEnd, !currentCharacter.isNewline {
            self.advance()
        }
    }

    private mutating func readString(startingAt location: PGNSourceLocation) throws -> String {
        self.advance()
        var value = ""

        while !isAtEnd {
            let character = currentCharacter
            if character == "\"" {
                self.advance()
                return value
            }
            if character == "\\" {
                self.advance()
                guard !isAtEnd else {
                    throw PGNParsingError.unterminatedString(location)
                }
                value.append(currentCharacter)
                self.advance()
            } else {
                value.append(character)
                self.advance()
            }
        }

        throw PGNParsingError.unterminatedString(location)
    }

    private mutating func readBraceComment(startingAt location: PGNSourceLocation) throws -> String {
        self.advance()
        var value = ""

        while !isAtEnd {
            let character = currentCharacter
            if character == "}" {
                self.advance()
                return value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            value.append(character)
            self.advance()
        }

        throw PGNParsingError.unterminatedComment(location)
    }

    private mutating func readLineComment() -> String {
        self.advance()
        var value = ""

        while !isAtEnd, !currentCharacter.isNewline {
            value.append(currentCharacter)
            self.advance()
        }

        return value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private mutating func readNAG(startingAt location: PGNSourceLocation) throws -> PGNNumericAnnotationGlyph {
        self.advance()
        var digits = ""

        while !isAtEnd, currentCharacter.isNumber {
            digits.append(currentCharacter)
            self.advance()
        }

        guard let value = Int(digits), let nag = PGNNumericAnnotationGlyph(rawValue: value) else {
            throw PGNParsingError.invalidNAG(
                "$\(digits)",
                PGNParsingContext(location: location)
            )
        }

        return nag
    }

    private mutating func readSymbol() -> String {
        var value = ""

        while !isAtEnd, !self.isSymbolDelimiter(currentCharacter) {
            value.append(currentCharacter)
            self.advance()
        }

        return value
    }

    private func isSymbolDelimiter(_ character: Character) -> Bool {
        character.isWhitespace
            || character == "["
            || character == "]"
            || character == "("
            || character == ")"
            || character == "{"
            || character == "}"
            || character == "\""
            || character == ";"
            || character == "$"
            || character == "."
    }
}

private struct PGNSyntaxParser {
    private let tokens: [PGNToken]
    private var index = 0

    init(tokens: [PGNToken]) {
        self.tokens = tokens
    }

    mutating func parseGames(includingVariations: Bool = false) throws -> [PGNParsedGame] {
        var games: [PGNParsedGame] = []
        var intro = readLooseComments()

        while !isAtEnd {
            var tags = try parseTags(gameIndex: games.count)
            // Comments between tag pairs introduce the whole study. Normalized
            // export places these alongside its other root comments.
            if includingVariations {
                while !isAtEnd, case .comment = currentToken.kind {
                    intro.append(contentsOf: readLooseComments())
                    tags.append(contentsOf: try parseTags(gameIndex: games.count))
                }
            }
            let parsed = try parseMovetext(tags: tags, gameIndex: games.count,
                includingVariations: includingVariations, intro: intro)
            games.append(parsed)
            // Comments after a termination marker are outside the completed movetext.
            _ = readLooseComments()
            intro = []
        }

        guard !games.isEmpty else { throw PGNParsingError.emptyInput }
        return games
    }

    private var isAtEnd: Bool {
        index >= tokens.count
    }

    private var currentToken: PGNToken {
        tokens[index]
    }

    private mutating func advance() -> PGNToken {
        let token = tokens[index]
        index += 1
        return token
    }

    private mutating func readLooseComments() -> [String] {
        var comments: [String] = []
        while !isAtEnd, case let .comment(comment) = currentToken.kind {
            comments.append(comment)
            _ = advance()
        }
        return comments
    }

    private mutating func parseTags(gameIndex: Int) throws -> [PGNTagPair] {
        var tags: [PGNTagPair] = []

        while !isAtEnd {
            guard case .leftBracket = currentToken.kind else {
                break
            }
            let location = self.advance().location
            let context = PGNParsingContext(gameIndex: gameIndex, location: location)

            guard !isAtEnd,
                  case let .symbol(parsedName) = currentToken.kind,
                  self.isValidTagName(parsedName)
            else {
                throw PGNParsingError.invalidTag(context)
            }
            let name = self.advance().text

            guard !isAtEnd, case let .string(value) = currentToken.kind else {
                throw PGNParsingError.invalidTag(context)
            }
            _ = self.advance()

            guard !isAtEnd, case .rightBracket = currentToken.kind else {
                throw PGNParsingError.invalidTag(context)
            }
            _ = self.advance()

            tags.append(PGNTagPair(name: name, value: value))
        }

        return tags
    }

    private func isValidTagName(_ name: String) -> Bool {
        guard let first = name.first, first.isLetter else {
            return false
        }
        return name.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" }
    }

    private mutating func parseMovetext(
        tags: [PGNTagPair], gameIndex: Int, includingVariations: Bool, intro: [String]
    ) throws -> PGNParsedGame {
        var moves: [PGNParsedMove] = []
        var rootComments = intro
        var events: [PGNMovetextEvent] = includingVariations ? intro.map(PGNMovetextEvent.comment) : []
        // Index zero is the initial position. A variation saves the preceding
        // move and starts at its parent; closing it restores that exact move.
        var current = 0
        var resumeStack: [(node: Int, opening: PGNSourceLocation)] = []
        var atLineStart = true
        var leadingComments: [String] = []

        func unexpected(_ token: PGNToken) -> PGNParsingError {
            .unexpectedToken(token.text, PGNParsingContext(gameIndex: gameIndex,
                token: token.text, location: token.location))
        }

        while !isAtEnd {
            let token = currentToken
            switch token.kind {
            case .leftBracket:
                throw PGNParsingError.missingResult(PGNParsingContext(gameIndex: gameIndex, location: token.location))
            case .rightBracket, .string:
                throw unexpected(token)
            case .leftParenthesis:
                guard includingVariations else {
                    throw PGNParsingError.unsupportedRecursiveVariation(PGNParsingContext(gameIndex: gameIndex,
                        location: token.location))
                }
                guard !atLineStart else { throw unexpected(token) }
                resumeStack.append((current, token.location))
                current = moves[current - 1].parentIndex
                atLineStart = true
                events.append(.beginVariation)
                _ = advance()
            case .rightParenthesis:
                guard !atLineStart, let resume = resumeStack.popLast() else { throw unexpected(token) }
                current = resume.node
                events.append(.endVariation)
                _ = advance()
            case .dot:
                _ = advance()
            case let .comment(comment):
                if includingVariations { events.append(.comment(comment)) }
                if atLineStart {
                    if resumeStack.isEmpty { rootComments.append(comment) }
                    else { leadingComments.append(comment) }
                } else {
                    moves[current - 1].comments.append(comment)
                }
                _ = advance()
            case let .nag(nag):
                guard !atLineStart else { throw unexpected(token) }
                if includingVariations { events.append(.nag(nag)) }
                moves[current - 1].nags.append(nag)
                _ = advance()
            case let .symbol(symbol):
                if isMoveNumberIndicator(at: index) {
                    skipMoveNumberIndicator()
                } else if let result = PGNResult(marker: symbol) {
                    guard resumeStack.isEmpty else { throw unexpected(token) }
                    _ = advance()
                    return PGNParsedGame(tags: tags, moves: moves, result: result,
                        rootComments: rootComments, events: events)
                } else {
                    let parsed = sanAndSuffixNAGs(from: symbol)
                    moves.append(PGNParsedMove(parentIndex: current, leadingComments: leadingComments,
                        san: parsed.san, comments: [], nags: parsed.nags, location: token.location))
                    leadingComments = []
                    atLineStart = false
                    current = moves.count
                    if includingVariations {
                        events.append(.move(index: current))
                        events.append(contentsOf: parsed.nags.map(PGNMovetextEvent.nag))
                    }
                    _ = advance()
                }
            }
        }

        if let opening = resumeStack.last?.opening {
            throw PGNParsingError.unexpectedToken("(", PGNParsingContext(gameIndex: gameIndex,
                token: "(", location: opening))
        }
        throw PGNParsingError.missingResult(PGNParsingContext(gameIndex: gameIndex))
    }

    private func isMoveNumberIndicator(at tokenIndex: Int) -> Bool {
        guard tokenIndex < tokens.count,
              case let .symbol(value) = tokens[tokenIndex].kind,
              !value.isEmpty,
              value.allSatisfy(\.isNumber)
        else {
            return false
        }

        let nextIndex = tokenIndex + 1
        guard nextIndex < tokens.count, case .dot = tokens[nextIndex].kind else {
            return false
        }
        return true
    }

    private mutating func skipMoveNumberIndicator() {
        _ = self.advance()
        while !isAtEnd {
            if case .dot = currentToken.kind {
                _ = self.advance()
            } else {
                break
            }
        }
    }

    private func sanAndSuffixNAGs(from symbol: String) -> (san: String, nags: [PGNNumericAnnotationGlyph]) {
        var san = symbol
        var nags: [PGNNumericAnnotationGlyph] = []
        let suffixes: [(String, Int)] = [
            ("!!", 3),
            ("??", 4),
            ("!?", 5),
            ("?!", 6),
            ("!", 1),
            ("?", 2),
        ]

        var consumedSuffix = true
        while consumedSuffix {
            consumedSuffix = false
            for (suffix, nagValue) in suffixes where san.hasSuffix(suffix) {
                san.removeLast(suffix.count)
                if let nag = PGNNumericAnnotationGlyph(rawValue: nagValue) {
                    nags.append(nag)
                }
                consumedSuffix = true
                break
            }
        }

        return (san, nags)
    }

}
