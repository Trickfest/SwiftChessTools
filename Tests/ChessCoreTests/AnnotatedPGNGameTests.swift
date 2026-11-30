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

@Test func annotatedPGNPreservesNestedAndSiblingVariationsAndResumesMainline() throws {
    let source = """
        { whole game } [Event "Study"] { between tags } [Site "Local"]
        { introduction } 1. e4! { main } ( { branch } 1. d4 { [%future unknown] } $14 d5
        (1... Nf6 2. c4) 2. Bf4) (1. c4) { after alternatives } $5 e5 2. Nf3 *
        """
    let serializer = PGNSerializer()
    let game = try serializer.annotatedGame(from: source)

    func children(of node: AnnotatedPGNNode) -> [String] {
        node.childIDs.compactMap { game.node(at: $0)?.moveRecord?.san }
    }
    #expect(game.root.comments == ["whole game", "between tags", "introduction"])
    #expect(game.mainline.tagValue(for: "Site") == "Local")
    #expect(children(of: game.root) == ["e4", "d4", "c4"])
    #expect(game.mainline.moveRecords.map(\.san) == ["e4", "e5", "Nf3"])
    let e4 = try #require(game.node(at: game.root.childIDs[0]))
    let d4 = try #require(game.node(at: game.root.childIDs[1]))
    #expect(e4.comments == ["main", "after alternatives"])
    #expect(e4.nags.map(\.rawValue) == [1, 5])
    #expect(d4.leadingComments == ["branch"])
    #expect(d4.comments == ["branch", "[%future unknown]"])
    #expect(d4.nags.map(\.rawValue) == [14])
    #expect(children(of: d4) == ["d5", "Nf6"])
    let nf6 = try #require(game.node(at: d4.childIDs[1]))
    let c4 = try #require(nf6.childIDs.first)
    #expect(game.path(to: c4) == [game.rootID, d4.id, nf6.id, c4])
    let replay = try game.game(at: c4)
    #expect(replay.moveHistory.map(\.description) == ["d2d4", "g8f6", "c2c4"])
    #expect(replay.position == game.node(at: c4)?.position)

    let exported = try serializer.pgn(from: game, lineWidth: 0)
    #expect(exported.contains("e4 $1 { main } ({ branch } 1. d4 { [%future unknown] } $14 d5 (1... Nf6 2. c4) 2. Bf4) (1. c4) { after alternatives } $5 1... e5"))
    let again = try serializer.annotatedGame(from: exported)
    #expect(try serializer.pgn(from: again, lineWidth: 0) == exported)
    #expect(again.nodes.map(\.position) == game.nodes.map(\.position))
    #expect(again.nodes.map(\.comments) == game.nodes.map(\.comments))
    #expect(again.node(at: game.rootID) == nil)
    #expect(again.path(to: c4) == nil)
    #expect(throws: PGNTreeNavigationError.unknownNode(c4)) { try again.game(at: c4) }
}

@Test func annotatedPGNProjectsFlatGameAndReplaysBranchRepetitionIndependently() throws {
    let serializer = PGNSerializer()
    let game = try serializer.annotatedGame(from:
        "1. Nf3 Nf6 2. Ng1 Ng8 3. e4 (3. Nf3 Nf6 4. Ng1 Ng8) e5 *")
    let plain = try serializer.game(from: "1. Nf3 Nf6 2. Ng1 Ng8 3. e4 e5 *")
    #expect(game.mainline == plain)
    let branchEnd = try #require(game.nodes.first { $0.moveRecord?.ply == 8 })
    let replay = try game.game(at: branchEnd.id)
    #expect(replay.currentRepetitionCount == 3)
    #expect(replay.drawClaims.contains(.threefoldRepetition))
    try replay.applyLegal(move: "b1c3")
    #expect(try game.game(at: branchEnd.id).moveHistory.count == 8)
    #expect(try game.game(at: game.rootID).moveHistory.isEmpty)
}

@Test func annotatedPGNHandlesBlackToMoveFENPromotionAndLineComments() throws {
    let serializer = PGNSerializer()
    let source = """
        [SetUp "1"]
        [FEN "7k/8/8/8/8/2K5/p7/8 b - - 0 41"]
        41... a1=Q+ (41... a1=R ; literal } in a line comment
        ) *
        """
    let game = try serializer.annotatedGame(from: source)
    #expect(game.nodes.compactMap(\.moveRecord).map(\.moveNumber) == [41, 41])
    #expect(game.nodes.compactMap(\.moveRecord).map(\.color) == [.black, .black])
    #expect(game.nodes.compactMap(\.moveRecord).map(\.move.description) == ["a2a1q", "a2a1r"])
    let exported = try serializer.pgn(from: game, lineWidth: 18)
    let again = try serializer.annotatedGame(from: exported)
    #expect(again.nodes.map(\.position) == game.nodes.map(\.position))
    #expect(again.nodes.last?.comments == ["literal } in a line comment"])
    #expect(try serializer.pgn(from: again, lineWidth: 18) == exported)
}

@Test func annotatedPGNAlternativePositionsRetainEnPassantAndCastlingRights() throws {
    let serializer = PGNSerializer()
    let enPassant = try serializer.annotatedGame(from: "1. e4 a6 2. e5 d5 3. Nf3 (3. exd6) *")
    let capture = try #require(enPassant.nodes.last)
    #expect(capture.position.board[Square(coordinate: "d5")] == nil)
    #expect(capture.position.board[Square(coordinate: "d6")] == Piece(kind: .pawn, color: .white))
    #expect(enPassant.mainline.finalPosition.board[Square(coordinate: "d5")]?.color == .black)

    let castle = try serializer.annotatedGame(from: "1. Nf3 Nf6 2. g3 g6 3. Bg2 Bg7 4. d3 (4. O-O O-O) *")
    let castled = try #require(castle.nodes.last)
    #expect(castled.position.board[Square(coordinate: "g8")]?.kind == .king)
    #expect(castled.position.board[Square(coordinate: "f1")]?.kind == .rook)
    #expect(try castle.game(at: castled.id).position == castled.position)
}

@Test func annotatedPGNHandlesDatabasesAndKeepsIdenticalSiblingMovesDistinct() throws {
    let serializer = PGNSerializer()
    let games = try serializer.annotatedGames(from: "1. e4 { main } (1. e4 { other }) *\n[Event \"Two\"]\n*")
    #expect(games.count == 2)
    #expect(games[0].root.childIDs.count == 2)
    #expect(games[0].nodes[1].position == games[0].nodes[2].position)
    #expect(games[0].nodes[1].id != games[0].nodes[2].id)
    #expect(games[0].nodes[2].comments == ["other"])
    #expect(games[1].root.childIDs.isEmpty)
    #expect(throws: PGNParsingError.expectedSingleGame(actual: 2)) {
        try serializer.annotatedGame(from: "* *")
    }
}

@Test func annotatedPGNDeepVariationsUseAnExplicitStack() throws {
    let depth = 150
    let pgn = "1. e4" + String(repeating: " (1. d4", count: depth) + String(repeating: ")", count: depth) + " *"
    let serializer = PGNSerializer()
    let game = try serializer.annotatedGame(from: pgn)
    #expect(game.root.childIDs.count == depth + 1)
    let again = try serializer.annotatedGame(from: serializer.pgn(from: game))
    #expect(again.root.childIDs.count == depth + 1)
}

@Test(arguments: [
    "(1. d4) 1. e4 *", "1. e4 () *", "1. e4 ({ empty }) *", "1. e4 (1. d4",
    "1. e4 ) *", "1. e4 (1. d4 *) *", "1. e4 (1. d4)", "1. e4 } *",
    "1. e4 (1. e5) *", "1. e4 (1. d4 $256) *", "1. e4 ($1 1. d4) *",
    "1. f3 e5 2. g4 (2. e4) Qh4# *",
])
func annotatedPGNRejectsMalformedOrIllegalBranches(_ pgn: String) {
    #expect(throws: PGNParsingError.self) { try PGNSerializer().annotatedGame(from: pgn) }
}

@Test func annotatedPGNReportsSANAtTheBranchPlyAndSourceLocation() throws {
    let context = PGNParsingContext(gameIndex: 1, ply: 2, moveNumber: 1, token: "e4",
        location: PGNSourceLocation(line: 3, column: 6))
    let database = "*\n1. e4 e5\n(1...e4) *"
    #expect(throws: PGNParsingError.sanParsingFailed("e4", .noMatchingLegalMove("e4"), context)) {
        try PGNSerializer().annotatedGames(from: database)
    }
}
