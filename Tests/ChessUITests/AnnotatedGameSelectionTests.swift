// Licensed under the MIT License. See LICENSE and NOTICE.md.

import ChessCore
@testable import ChessUI
import Testing

@MainActor
struct AnnotatedGameSelectionTests {
    @Test func studyPresetCanChangeWhileBrowsingAnAlternative() throws {
        let game = try PGNSerializer().annotatedGame(from: "1. e4 e5 (1... c5 2. Nf3) *")
        let selection = AnnotatedGameSelection(game: game, pieceSet: .classicStaunton)
        selection.next()
        let alternative = try #require(selection.node.childIDs.last)
        selection.select(alternative)
        #expect(selection.board.pieceSet == .classicStaunton)
        selection.board.pieceSet = .sashiteMerida
        #expect(selection.node.id == alternative)
        #expect(selection.node.moveRecord?.san == "c5")
        selection.next()
        #expect(selection.node.moveRecord?.san == "Nf3")
        #expect(selection.board.pieceSet == .sashiteMerida)
    }

    @Test func followsChosenLineAndReplacesEveryPositionAnnotation() throws {
        let study = try PGNSerializer().annotatedGame(from: """
            {Introduction.} 1. e4 e5 {Open game. [%eval 0.23,12] [%cal Ge5d4] [%clk 0:04:58]}
            (1... c5 {Sicilian. [%eval #-3] [%csl Yd4]} 2. Nf3 (2. Nc3 $5 {Other knight.}) 2... d6)
            2. Nf3 *
            """)
        let selection = AnnotatedGameSelection(game: study)
        #expect(selection.node.id == study.rootID)
        #expect(selection.annotations.prose == "Introduction.")
        #expect(selection.board.interactionMode == .readOnly)
        #expect(selection.line.compactMap { $0.moveRecord?.san } == ["e4", "e5", "Nf3"])
        selection.previous()
        #expect(selection.node.id == study.rootID)

        selection.next()
        let fork = selection.node
        selection.next()
        #expect(selection.annotations.prose == "Open game.")
        #expect(selection.evaluation == .centipawns(23))
        #expect(selection.board.arrows.count == 1)
        #expect(selection.annotations.clock?.description == "0:04:58")

        let alternative = try #require(fork.childIDs.last)
        selection.select(alternative)
        #expect(selection.node.moveRecord?.ply == 2)
        #expect(selection.board.game.moveHistory.map(\.description) == ["e2e4", "c7c5"])
        #expect(selection.evaluation == .mate(moves: 3, side: .black))
        #expect(selection.annotations.clock == nil)
        #expect(selection.board.arrows.isEmpty)
        #expect(selection.board.annotatedSquares == [.init(square: Square(coordinate: "d4"), color: .yellow)])
        #expect(selection.board.accessibilityState(for: BoardSquare(row: 3, column: 3)).label.contains("Yellow highlight"))
        #expect(selection.line.compactMap { $0.moveRecord?.san } == ["e4", "c5", "Nf3", "d6"])

        let nestedAlternative = try #require(selection.node.childIDs.last)
        selection.select(nestedAlternative)
        #expect(selection.annotations.prose == "Other knight.")
        #expect(selection.node.nags.map(\.rawValue) == [5])
        #expect(selection.board.annotatedSquares.isEmpty)
        #expect(selection.evaluation == nil)
        #expect(selection.node.childIDs.isEmpty)
        selection.next()
        #expect(selection.node.id == nestedAlternative)
        #expect(selection.mainLineFork == fork.id)
        selection.previous()
        #expect(selection.node.id == alternative)
        selection.select(try #require(selection.mainLineFork))
        #expect(selection.node.id == fork.id)
        #expect(selection.mainLineFork == nil)
        selection.next()
        #expect(selection.node.moveRecord?.san == "e5")
    }

    @Test func supportsAnEmptyStudyAndIgnoresForeignNodeIDs() throws {
        let study = try PGNSerializer().annotatedGame(from: "{Starting note.} *")
        let other = try PGNSerializer().annotatedGame(from: "1. d4 *")
        let selection = AnnotatedGameSelection(game: study)
        selection.select(other.rootID)
        #expect(selection.node.id == study.rootID)
        #expect(selection.line.isEmpty)
        #expect(selection.annotations.prose == "Starting note.")
        #expect(selection.board.game.position == .standard)
    }

    @Test func repeatedSiblingMovesCanBeDistinguishedAndSelected() throws {
        let study = try PGNSerializer().annotatedGame(from: "1. e4 (1. d4 {A}) (1. d4 {B}) *")
        let selection = AnnotatedGameSelection(game: study)
        let choices = selection.continuations
        #expect(choices.map(\.title) == ["1. e4", "1. d4 (1 of 2)", "1. d4 (2 of 2)"])
        #expect(choices.first?.identifier == "ChessUI.study.continuation.e2e4")
        #expect(Set(choices.map(\.identifier)).count == 3)
        for (choice, comment) in zip(choices.dropFirst(), ["A", "B"]) {
            #expect(choice.identifier == "ChessUI.study.continuation.d2d4.\(choice.id.rawValue)")
            selection.select(choice.id)
            #expect(selection.node.id == choice.id)
            #expect(selection.annotations.prose == comment)
        }
    }
}
