//
// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
// See NOTICE.md for upstream attribution and LICENSE for the MIT license.
//

import ChessCore
import Testing

@Suite struct PGNAnnotationsTests {
    @Test func directiveViewsPreserveSourceAndTravelWithTheMove() throws {
        let source = """
            1. e4 {A useful idea. [%eval +0.29,18] [%clk 1:02:03.04] [%emt 0:00:01.5]} \
            {Try this: [%cal Ge2e4,Ra1a8] [%csl Yd4,Bf3] great tempo! [%custom keep me]} e5 *
            """
        let serializer = PGNSerializer()
        let game = try serializer.game(from: source)
        let annotations = game.moveRecords[0].annotations
        #expect(annotations.rawComments == game.moveRecords[0].comments)
        #expect(annotations.prose == "A useful idea.\nTry this: great tempo!")
        #expect(annotations.evaluation?.score == .centipawns(29))
        #expect(annotations.evaluation?.depth == 18)
        #expect(annotations.clock?.milliseconds == 3_723_040)
        #expect(annotations.clock?.description == "1:02:03.04")
        #expect(annotations.elapsedMoveTime?.milliseconds == 1_500)
        #expect(annotations.elapsedMoveTime?.description == "0:00:01.5")
        #expect(annotations.arrows == [
            .init(from: Square(coordinate: "e2"), to: Square(coordinate: "e4"), color: .green),
            .init(from: Square(coordinate: "a1"), to: Square(coordinate: "a8"), color: .red),
        ])
        #expect(annotations.squares == [
            .init(square: Square(coordinate: "d4"), color: .yellow),
            .init(square: Square(coordinate: "f3"), color: .blue),
        ])
        #expect(annotations.unrecognizedDirectives == ["[%custom keep me]"])
        #expect(game.moveRecords[1].annotations == PGNAnnotations(comments: []))
        let reparsed = try serializer.game(from: serializer.pgn(from: game))
        #expect(reparsed.moveRecords[0].comments == annotations.rawComments)
    }

    @Test func duplicateScoresAndClocksUseTheLastValidValue() {
        let parsed = PGNAnnotations(comments: [
            "[%eval -0.20][%eval #3,20][%clk 0:20:01]",
            "[%eval #-2,31][%clk 13:59:59.001][%eval nope][%clk 1:60:00]",
        ])
        #expect(parsed.evaluation?.score == .mate(-2))
        #expect(parsed.evaluation?.depth == 31)
        #expect(parsed.clock?.description == "13:59:59.001")
        #expect(parsed.prose.isEmpty)
        #expect(parsed.unrecognizedDirectives == ["[%eval nope]", "[%clk 1:60:00]"])
        #expect(PGNAnnotations(comments: ["[%eval #0]"]).evaluation?.score == .mate(0))
        #expect(PGNAnnotations(comments: ["[%eval -0.005]"]).evaluation?.score == .centipawns(-1))
        #expect(PGNAnnotations(comments: ["[%clk 0:00:00]"]).clock?.description == "0:00:00")
    }

    @Test func directivesSeparateWordsAndKeepPunctuationAttached() {
        let comments = [
            "Try[%cal Ge2e4]this.",
            "Consider[%clk 0:01:00][%other x]both moves [%eval 0.23], then decide.",
            "Play ([%eval 0.23]or delay[%other x]) e4[%eval 0.23]!",
        ]
        let annotations = PGNAnnotations(comments: comments)
        #expect(annotations.prose == "Try this.\nConsider both moves, then decide.\nPlay (or delay) e4!")
        #expect(annotations.rawComments == comments)
    }

    @Test func malformedValuesAreIsolatedAndNeverPartiallyApplied() {
        let rejected = [
            "[%eval 1,]", "[%eval 1,3,4]", "[%eval 1,-2]", "[%eval inf]", "[%eval #bad]",
            "[%eval 99999999999999999999999999999]", "[%eval #-9223372036854775808]",
            "[%emt 0:00:30.0009]", "[%clk 9223372036854775807:00:00]", "[%clk 0:00:60]",
            "[%cal Ra1a8,Ge2i9]", "[%csl Bd4,]", "[%cal]", "[%csl Qe4]",
            "[%eval:3.14]", "[%custom prose-like payload]",
        ]
        let parsed = PGNAnnotations(comments: rejected + ["No closing bracket [%eval 1.0", "[%csl Ra1][%csl Yh8]"])
        #expect(parsed.unrecognizedDirectives == rejected)
        #expect(parsed.evaluation == nil)
        #expect(parsed.clock == nil)
        #expect(parsed.elapsedMoveTime == nil)
        #expect(parsed.arrows.isEmpty)
        #expect(parsed.squares.map(\.square.coordinate) == ["a1", "h8"])
        #expect(parsed.prose == "No closing bracket [%eval 1.0")
    }
}
