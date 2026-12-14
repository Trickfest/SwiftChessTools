//
// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
//
// See NOTICE.md for upstream attribution and license details.
//
// Licensed under the MIT License.
// You may obtain a copy of the License at: https://opensource.org/licenses/MIT
// See the LICENSE file for more information.
//

import ChessCore
import Testing

struct PGNSetupValidationTests {
    private let serializer = PGNSerializer()

    // The first two regressions are adapted from Bradford Bolin's Chess Coach fix (see NOTICE.md).
    @Test(arguments: ["*", "1/2-1/2"])
    func emptyBoardIsRejectedBeforeResultValidation(_ result: String) throws {
        let fen = "8/8/8/8/8/8/8/8 w - - 0 1"
        let pgn = """
            [Result "\(result)"]
            [SetUp "1"]
            [FEN "\(fen)"]

            \(result)
            """
        let issues: [PositionValidationIssue] = [.missingKing(.white), .missingKing(.black)]
        try expectInvalidSetup(fen, issues: issues) { try serializer.game(from: pgn) }
        try expectInvalidSetup(fen, issues: issues) { try serializer.annotatedGame(from: pgn) }
    }

    @Test func duplicateKingRejectsTheWholeDatabaseWithSecondGameContext() throws {
        let fen = "4k3/8/8/8/8/8/8/K3K3 w - - 0 1"
        let database = """
            [Event "Valid game"]
            [Result "*"]

            1. e4 *

            [Event "Invalid setup"]
            [Result "*"]
            [SetUp "1"]
            [FEN "\(fen)"]

            *
            """
        let issues: [PositionValidationIssue] = [.multipleKings(.white, count: 2)]
        try expectInvalidSetup(fen, gameIndex: 1, issues: issues) { try serializer.games(from: database) }
        try expectInvalidSetup(fen, gameIndex: 1, issues: issues) { try serializer.annotatedGames(from: database) }
    }

    @Test func implicitSetupIsValidatedBeforeSANAndVariations() throws {
        let fen = "4k2k/8/8/8/8/8/8/4K3 w K d6 0 1"
        let tags = "[FEN \"\(fen)\"]\n\n"
        let issues: [PositionValidationIssue] = [
            .multipleKings(.black, count: 2),
            .invalidCastlingRight(Piece(kind: .king, color: .white)),
            .invalidEnPassantTarget(Square(coordinate: "d6")),
        ]
        try expectInvalidSetup(fen, issues: issues) { try serializer.game(from: tags + "1. e4 *") }
        try expectInvalidSetup(fen, issues: issues) {
            try serializer.annotatedGame(from: tags + "1. e4 (1. d4) *")
        }
    }

    @Test func onlyTheSideToMoveMayStartInCheck() throws {
        let fen = "4r2k/8/8/8/8/8/8/4K3 b - - 0 1"
        let pgn = "[FEN \"\(fen)\"]\n\n*"
        try expectInvalidSetup(fen, issues: [.inactiveKingInCheck(.white)]) { try serializer.game(from: pgn) }
        try expectInvalidSetup(fen, issues: [.inactiveKingInCheck(.white)]) { try serializer.annotatedGame(from: pgn) }

        let valid = "[FEN \"4r2k/8/8/8/8/8/8/4K3 w - - 0 1\"]\n\n"
        let game = try serializer.game(from: valid + "1. Kf2 *")
        let tree = try serializer.annotatedGame(from: valid + "1. Kf2 (1. Kd2) *")
        #expect(tree.mainline == game)
    }

    @Test func malformedFENStillReportsASyntaxError() {
        let fen = "8/8/8/8/8/8/8 w - - 0 1"
        let pgn = "[SetUp \"1\"]\n[FEN \"\(fen)\"]\n\n*"
        let expected = PGNParsingError.fenParsingFailed(
            fen, .invalidPiecePlacement("8/8/8/8/8/8/8"), PGNParsingContext(gameIndex: 0, token: fen))
        #expect(throws: expected) { try serializer.game(from: pgn) }
        #expect(throws: expected) { try serializer.annotatedGame(from: pgn) }
    }

    @Test func exportValidatesEditedPositionsAndManuallyConstructedGames() throws {
        let position = try FENSerializer().position(from: "4k3/8/8/8/8/8/8/K3K3 w - - 0 1")
        let expected = PositionValidationError.invalidPosition([.multipleKings(.white, count: 2)])
        #expect(throws: expected) { try serializer.game(initialPosition: position, moves: []) }
        #expect(throws: expected) { try serializer.pgn(initialPosition: position, moves: []) }
        let game = PGNGame(
            tagPairs: [], initialPosition: position, moveRecords: [], result: .unfinished,
            finalPosition: position, finalStatus: .ongoing(drawClaims: []))
        #expect(throws: expected) { try serializer.pgn(from: game) }
    }

    @Test func exportRejectsFieldsThatWouldProduceUnreadableFEN() {
        var position = Position.standard
        position.counter.halfMoves = -1
        #expect(throws: FENParsingError.invalidHalfmoveClock("-1")) {
            try serializer.pgn(initialPosition: position, moves: [])
        }
        position = .standard
        position.counter.fullMoves = 0
        #expect(throws: FENParsingError.invalidFullmoveNumber("0")) {
            try serializer.pgn(initialPosition: position, moves: [])
        }
        position = .standard
        let repeatedRight = Piece(kind: .king, color: .white)
        position.state.castlingRights.append(repeatedRight)
        #expect(throws: PositionValidationError.invalidPosition([.invalidCastlingRight(repeatedRight)])) {
            try serializer.pgn(initialPosition: position, moves: [])
        }
    }

    private func expectInvalidSetup<T>(
        _ fen: String, gameIndex: Int = 0, issues: [PositionValidationIssue], parse: () throws -> T
    ) throws {
        let error = try #require(throws: PGNParsingError.self) { try parse() }
        guard case let .invalidTag(context) = error else {
            Issue.record("Expected an invalid FEN tag, got \(error)")
            return
        }
        #expect(context.gameIndex == gameIndex)
        #expect(context.token == fen)
        let reason = PositionValidationError.invalidPosition(issues)
        #expect(context.positionValidationError == reason)
        #expect(error.description.contains("game \(gameIndex + 1)"))
        #expect(error.description.contains(reason.description))
    }
}
