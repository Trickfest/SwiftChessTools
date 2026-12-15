// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
// Licensed under the MIT License. See LICENSE and NOTICE.md.

import ChessCore
@testable import ChessUI
import SwiftUI
import Testing

@Test func artworkResolvesEveryPieceExactlyOnceAndRetainsTheResult() {
    let pieces = "KQRBNPkqrbnp".compactMap { Piece(character: $0) }
    let expected = Dictionary(uniqueKeysWithValues: pieces.enumerated().map { index, piece in
        (piece, Image(systemName: "\(index).circle"))
    })
    var lookups: [Piece: Int] = [:]
    let artwork = ChessPieceArtwork { piece in
        lookups[piece, default: 0] += 1
        return expected[piece]
    }

    #expect(expected.count == 12)
    #expect(artwork.images == expected)
    #expect(lookups == expected.mapValues { _ in 1 })
    #expect(artwork.renderingScale == nil)
}

@Test func partialArtworkKeepsColorsAndConfigurationsSeparate() {
    let knight = Piece(kind: .knight, color: .black)
    let replacement = Image(systemName: "star.fill")
    let partial = ChessPieceArtwork { $0 == knight ? replacement : nil }
    let empty = ChessPieceArtwork { _ in nil }

    #expect(partial.images == [knight: replacement])
    #expect(empty.images.isEmpty)
    #expect(partial.images[Piece(kind: .knight, color: .white)] == nil)
}

@Test func customArtworkUsesTheSameScaleLimitsAsPresets() {
    func scale(_ value: CGFloat?) -> CGFloat? {
        ChessPieceArtwork(renderingScale: value) { _ in nil }.renderingScale
    }

    #expect(scale(nil) == nil)
    #expect(scale(.nan) == nil)
    #expect(scale(.infinity) == nil)
    #expect(scale(-.infinity) == nil)
    #expect(scale(-1) == 0.50)
    #expect(scale(0.82) == 0.82)
    #expect(scale(2) == 1.00)
}
