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
    try #require(children(of: game.root) == ["e4", "d4", "c4"])
    #expect(game.mainline.moveRecords.map(\.san) == ["e4", "e5", "Nf3"])
    let e4 = try #require(game.node(at: game.root.childIDs[0]))
    let d4 = try #require(game.node(at: game.root.childIDs[1]))
    #expect(e4.comments == ["main", "after alternatives"])
    #expect(e4.nags.map(\.rawValue) == [1, 5])
    #expect(d4.leadingComments == ["branch"])
    #expect(d4.comments == ["branch", "[%future unknown]"])
    #expect(d4.nags.map(\.rawValue) == [14])
    try #require(children(of: d4) == ["d5", "Nf6"])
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

@Test func annotatedPGNDeepMoveTreeRestoresEveryBranchAndRoundTrips() throws {
    // Build a legal 168-ply line, advancing pawns between knight shuffles
    // to avoid fivefold repetition.
    // Leave the f-file clear for the knights and reserve the h-pawns for the forks.
    let shuffle = Array(repeating: ["Nf3", "Nf6", "Ng1", "Ng8"], count: 3).flatMap { $0 }
    var line: [String] = []
    for file in "abcdeg" {
        line += shuffle + ["\(file)3", "\(file)6"]
        line += shuffle + ["\(file)4", "\(file)5"]
    }

    // Each variation replaces an h-pawn move, then advances one ply before
    // the next fork. Each closing parenthesis must restore its own h-pawn.
    var pgn = ""
    for (index, san) in line.enumerated() {
        let preferred = index.isMultiple(of: 2) ? "h3" : "h6"
        pgn += "\(preferred) (\(san) "
    }
    pgn += "{ tip } $2"
    for index in line.indices.reversed() {
        let reply = index.isMultiple(of: 2) ? "h5" : "h4"
        pgn += ") { resume \(index + 1) } $1 \(reply)"
    }

    let serializer = PGNSerializer()
    let expected = try serializer.game(from: line.joined(separator: " ") + " *")
    let game = try serializer.annotatedGame(from: pgn + " *")
    let exported = try serializer.pgn(from: game)
    let again = try serializer.annotatedGame(from: exported)
    for tree in [game, again] {
        #expect(tree.nodes.count == 1 + 3 * line.count)
        #expect(tree.mainline.moveRecords.map(\.san) == ["h3", "h5"])
        var parent = tree.root
        var path = [tree.rootID]
        for (index, san) in line.enumerated() {
            let ply = index + 1
            let white = index.isMultiple(of: 2)
            try #require(parent.childIDs.count == 2, "Expected a fork at ply \(ply)")
            let preferred = try #require(tree.node(at: parent.childIDs[0]))
            let alternative = try #require(tree.node(at: parent.childIDs[1]))
            #expect(preferred.parentID == parent.id)
            #expect(preferred.moveRecord?.ply == ply)
            #expect(preferred.moveRecord?.san == (white ? "h3" : "h6"))
            #expect(preferred.moveRecord?.comments == ["resume \(ply)"])
            #expect(preferred.nags.map(\.rawValue) == [1])
            try #require(preferred.childIDs.count == 1)
            let reply = try #require(tree.node(at: preferred.childIDs[0]))
            #expect(reply.parentID == preferred.id)
            #expect(reply.moveRecord?.san == (white ? "h5" : "h4"))
            #expect(reply.moveRecord?.ply == ply + 1)
            #expect(reply.childIDs.isEmpty)

            #expect(alternative.parentID == parent.id)
            #expect(alternative.moveRecord?.san == san)
            #expect(alternative.moveRecord?.ply == ply)
            parent = alternative
            path.append(parent.id)
        }
        #expect(parent.moveRecord?.ply == 168)
        #expect(parent.childIDs.isEmpty)
        #expect(parent.comments == ["tip"])
        #expect(parent.nags.map(\.rawValue) == [2])
        #expect(tree.path(to: parent.id) == path)
        let replay = try tree.game(at: parent.id)
        #expect(replay.moveHistory == expected.mainlineMoves)
        #expect(replay.position == expected.finalPosition)
        #expect(parent.position == replay.position)
    }
    #expect(again.nodes.map(\.position) == game.nodes.map(\.position))
    #expect(again.nodes.map(\.moveRecord) == game.nodes.map(\.moveRecord))
    #expect(try serializer.pgn(from: again) == exported)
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
