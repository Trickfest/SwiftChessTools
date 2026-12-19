//
// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
//
// See NOTICE.md for upstream attribution and license details.
//
// Licensed under the MIT License.
// You may obtain a copy of the License at: https://opensource.org/licenses/MIT
// See the LICENSE file for more information.
//

#if os(macOS)
import AppKit
import CoreGraphics
import ImageIO
import SwiftUI
import Testing

import ChessCore
import ChessUI

/// A conspicuous 2:1 image makes a missing, stretched, or mis-sized
/// replacement distinguishable from any of the bundled chess pieces.
@MainActor
private func artworkMarker() throws -> Image {
    let renderer = ImageRenderer(content: Color(red: 1, green: 0, blue: 1).frame(width: 40, height: 20))
    return Image(decorative: try #require(renderer.cgImage), scale: 1)
}

private struct RGBABitmap {
    let width: Int
    let height: Int
    let pixels: [UInt8]

    func hasMarker(x: Int, y: Int) -> Bool {
        guard (0..<width).contains(x), (0..<height).contains(y) else { return false }
        let i = (y * width + x) * 4
        return pixels[i] > 204 && pixels[i + 1] < 51 && pixels[i + 2] > 204
    }

    // Compare white-bottom boards using the snapshots' channel tolerance
    // for antialiased edges. Even one larger difference counts as a change.
    func changedSquares(from other: Self) throws -> Set<BoardSquare> {
        try #require(width == other.width && height == other.height && width == height && width % 8 == 0)
        let side = width / 8
        var changed = Set<BoardSquare>()
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                if (i..<(i + 4)).contains(where: { abs(Int(pixels[$0]) - Int(other.pixels[$0])) > 3 }) {
                    changed.insert(BoardSquare(row: 7 - y / side, column: x / side))
                }
            }
        }
        return changed
    }
}

@MainActor
private func artworkBitmap(_ model: ChessBoardModel, _ artwork: ChessPieceArtwork?) throws -> RGBABitmap {
    let view = ChessBoardView(model: model).chessPieceArtwork(artwork).frame(width: 320, height: 320)
    return try rgbaBitmap(from: renderPNG(view, size: CGSize(width: 320, height: 320)))
}

@MainActor
@Test func standalonePieceIconsFitTheirFrameAndFallBackPerPiece() throws {
    let marker = try artworkMarker()
    let knight = Piece(kind: .knight, color: .white)
    let custom = ChessPieceArtwork(renderingScale: 0.5) { $0 == knight ? marker : nil }
    func icon(_ piece: Piece, _ set: ChessPieceSet, _ artwork: ChessPieceArtwork?) throws -> RGBABitmap {
        let image = ChessPieceIcon(piece, pieceSet: set).frame(width: 20, height: 20)
            .chessPieceArtwork(artwork)
        return try rgbaBitmap(from: renderPNG(image, size: CGSize(width: 20, height: 20)))
    }

    // The 2:1 marker should fill 20 x 10, regardless of the board-only scale.
    let replacement = try icon(knight, .classicStaunton, custom)
    #expect(replacement.hasMarker(x: 2, y: 10))
    #expect(replacement.hasMarker(x: 17, y: 10))
    #expect(!replacement.hasMarker(x: 10, y: 2))

    let blackKnight = Piece(kind: .knight, color: .black)
    let original = try icon(blackKnight, .classicStaunton, nil)
    let fallback = try icon(blackKnight, .classicStaunton, custom)
    let merida = try icon(blackKnight, .sashiteMerida, custom)
    // Use the board snapshots' three-level channel tolerance for antialiased
    // edges. Two rasterizations of the same vector can differ by one level.
    func matchesOriginal(_ bitmap: RGBABitmap) -> Bool {
        bitmap.width == original.width && bitmap.height == original.height
            && zip(bitmap.pixels, original.pixels).allSatisfy { abs(Int($0) - Int($1)) <= 3 }
    }
    #expect(original.pixels.contains { $0 != 0 })
    #expect(matchesOriginal(fallback))
    #expect(!matchesOriginal(merida))
}

@MainActor
@Test func classicStauntonDrawsEveryOccupiedSquare() throws {
    // A raw SwiftPM catalog can contain the SVG files even if named image
    // lookup fails. Verify the actual board, independently of its rasterizer.
    let model = ChessBoardModel(fen: initialFEN, boardTheme: .classicGreen, pieceSet: .classicStaunton)
    model.size = 320
    let start = try artworkBitmap(model, nil)
    try #require(model.setFEN(emptyFEN))
    let empty = try artworkBitmap(model, nil)
    let occupied = [0, 1, 6, 7].flatMap { row in (0..<8).map { BoardSquare(row: row, column: $0) } }
    #expect(try start.changedSquares(from: empty) == Set(occupied))
}

@MainActor
@Test func customKnightUsesItsOwnScaleAndPreservesEveryFallbackSquare() throws {
    let model = ChessBoardModel(fen: initialFEN, boardTheme: .classicGreen, pieceSet: .classicStaunton,
                                pieceRenderingScaleOverrides: [.classicStaunton: 0.90])
    model.size = 320
    let marker = try artworkMarker()
    let whiteKnight = Piece(kind: .knight, color: .white)
    let original = try artworkBitmap(model, nil)
    let replacement = ChessPieceArtwork(renderingScale: 0.50) { $0 == whiteKnight ? marker : nil }
    let partial = try artworkBitmap(model, replacement)

    // A 40pt square must display a centered 20 x 10 image on b1 and g1.
    for x in [60, 260] {
        #expect(partial.hasMarker(x: x, y: 300))
        #expect(partial.hasMarker(x: x + 8, y: 300))
        #expect(!partial.hasMarker(x: x + 12, y: 300))
        #expect(!partial.hasMarker(x: x, y: 307))
    }
    #expect(try partial.changedSquares(from: original) == [
        BoardSquare(row: 0, column: 1), BoardSquare(row: 0, column: 6)
    ])

    let inherited = ChessPieceArtwork { $0 == whiteKnight ? marker : nil }
    let larger = try artworkBitmap(model, inherited)
    #expect(larger.hasMarker(x: 76, y: 300))
    model.perspective = .black
    let flipped = try artworkBitmap(model, inherited)
    #expect(flipped.hasMarker(x: 60, y: 20))
    #expect(!flipped.hasMarker(x: 60, y: 300))
    model.perspective = .white
    let empty = try artworkBitmap(model, ChessPieceArtwork { _ in nil })
    let restored = try artworkBitmap(model, nil)
    #expect(try empty.changedSquares(from: original).isEmpty)
    #expect(try restored.changedSquares(from: original).isEmpty)
}

@MainActor
@Test(arguments: [PieceColor.white, .black])
func customPromotionUsesPawnColorAndFallsBackPerChoice(color: PieceColor) throws {
    let white = color == .white
    let model = ChessBoardModel(fen: white ? "7k/4P3/8/8/8/8/8/4K3 w - - 0 1" : "4k3/8/8/8/8/8/4p3/7K b - - 0 1",
                                perspective: color.opposite)
    model.size = 320
    model.presentPromotionPicker(piece: Piece(kind: .pawn, color: color),
                                 sourceSquare: white ? "e7" : "e2", targetSquare: white ? "e8" : "e1",
                                 baseMove: try Move(string: white ? "e7e8" : "e2e1"))
    let marker = try artworkMarker()
    let choices: [PieceKind] = [.queen, .rook, .bishop, .knight]
    for kind in choices {
        let artwork = ChessPieceArtwork(renderingScale: 0.5) {
            $0 == Piece(kind: kind, color: color) ? marker : nil
        }
        let bitmap = try artworkBitmap(model, artwork)
        for (candidate, x) in zip(choices, [61, 127, 193, 259]) {
            #expect(bitmap.hasMarker(x: x, y: 160) == (candidate == kind))
            #expect(!bitmap.hasMarker(x: x + 13, y: 160))
        }
    }
}

@MainActor
@Test func customArtworkFollowsAnAnimatedMoveAndStaysScopedToItsBoard() throws {
    let marker = try artworkMarker()
    let artwork = ChessPieceArtwork { $0.kind == .knight ? marker : nil }
    let model = ChessBoardModel(fen: initialFEN, moveAnimationDuration: 5)
    model.size = 320
    let game = Game()
    let move = try Move(string: "g1f3")
    game.apply(move: move)
    model.setFEN(FENSerializer().fen(from: game.position), animatedMove: move)
    // ImageRenderer draws the moving overlay at its source before animation.
    let moving = try artworkBitmap(model, artwork)
    #expect(moving.hasMarker(x: 260, y: 300))
    #expect(!moving.hasMarker(x: 220, y: 220))
    model.movingPiece = nil
    let boards = HStack(spacing: 0) {
        ChessBoardView(model: model)
        ChessBoardView(model: model).chessPieceArtwork(nil)
    }
    .chessPieceArtwork(artwork)
    let bitmap = try rgbaBitmap(from: renderPNG(boards, size: CGSize(width: 640, height: 320)))
    #expect(bitmap.hasMarker(x: 220, y: 220))
    #expect(!bitmap.hasMarker(x: 260, y: 300))
    #expect(!bitmap.hasMarker(x: 540, y: 220))
}

@MainActor
@Test func customRookFollowsCastlingCaptureAndHistoryOnSmallOutsideBoard() throws {
    let marker = try artworkMarker()
    let artwork = ChessPieceArtwork { $0.kind == .rook ? marker : nil }
    let position = try FENSerializer().position(from: "4k3/8/8/5b2/8/8/8/4K2R w K - 0 1")
    let moves = try ["e1g1", "e8d7", "f1f5"].map { try Move(string: $0) }
    let timeline = try GameTimeline(initialPosition: position, moves: moves)
    let model = ChessBoardModel(coordinateLabelPlacement: .outside, interactionMode: .readOnly)
    model.size = 212
    let board = ChessBoardView(model: model).chessPieceArtwork(artwork).frame(width: 220, height: 220)

    // The eight-point gutter leaves 26.5pt squares. Check h1, f1 and f5.
    for (ply, square) in [(0, "h1"), (1, "f1"), (3, "f5"), (1, "f1"), (0, "h1")] {
        model.setGame(try timeline.game(atPly: ply))
        let bitmap = try rgbaBitmap(from: renderPNG(board, size: CGSize(width: 220, height: 220)))
        #expect(bitmap.hasMarker(x: 207, y: 199) == (square == "h1"))
        #expect(bitmap.hasMarker(x: 154, y: 199) == (square == "f1"))
        #expect(bitmap.hasMarker(x: 154, y: 93) == (square == "f5"))
    }
    model.interactionMode = .freeSetup
    let setup = try rgbaBitmap(from: renderPNG(board, size: CGSize(width: 220, height: 220)))
    #expect(setup.hasMarker(x: 207, y: 199))
}

@MainActor
@Test(arguments: [220, 420])
func pieceScaleOverrideBoardSnapshot(side: Int) throws {
    let model = ChessBoardModel(
        fen: initialFEN,
        pieceRenderingScaleOverrides: [.sashiteMerida: side == 220 ? 0.65 : 0.95]
    )
    model.size = CGFloat(side)
    try assertViewSnapshot(
        named: "piece-scale-\(side)",
        size: CGSize(width: side, height: side),
        channelTolerance: 30
    ) {
        ChessBoardView(model: model)
            .frame(width: CGFloat(side), height: CGFloat(side))
            .background(Color.white)
    }
}

@MainActor
@Test func pieceScaleOverridePromotionSnapshot() throws {
    let model = ChessBoardModel(
        fen: "7k/4P3/8/8/8/8/8/4K3 w - - 0 1",
        pieceRenderingScaleOverrides: [.sashiteMerida: 0.60]
    )
    model.size = 320
    model.presentPromotionPicker(
        piece: Piece(kind: .pawn, color: .white),
        sourceSquare: "e7", targetSquare: "e8",
        baseMove: try! Move(string: "e7e8")
    )
    try assertBoardSnapshot(named: "piece-scale-promotion") {
        ChessBoardView(model: model)
    }
}

@MainActor
@Test func pieceScaleRuntimeChangesArtworkPixels() throws {
    let model = ChessBoardModel(fen: initialFEN)
    model.size = 320
    let size = CGSize(width: 320, height: 320)
    let view = ChessBoardView(model: model).frame(width: 320, height: 320)
    let original = try rgbaBitmap(from: renderPNG(view, size: size))
    model.pieceRenderingScaleOverrides[.sashiteMerida] = 0.5
    let smaller = try rgbaBitmap(from: renderPNG(view, size: size))
    #expect(original.width == smaller.width)
    #expect(original.height == smaller.height)
    #expect(original.pixels != smaller.pixels)
    model.pieceRenderingScaleOverrides[.sashiteMerida] = nil
    try assertImagesMatch(
        try renderPNG(view, size: size),
        try renderPNG(ChessBoardView(model: ChessBoardModel(fen: initialFEN))
            .frame(width: 320, height: 320), size: size),
        snapshotName: "piece-scale-restored", channelTolerance: 3
    )
}

@MainActor
@Test func initialWhitePerspectiveSnapshot() throws {
    try assertBoardSnapshot(named: "initial-white") {
        ChessBoardView(model: ChessBoardModel(fen: initialFEN))
    }
}

@MainActor
@Test func initialBlackPerspectiveSnapshot() throws {
    try assertBoardSnapshot(named: "initial-black") {
        ChessBoardView(model: ChessBoardModel(fen: initialFEN, perspective: .black))
    }
}

@MainActor
@Test func hiddenCoordinateLabelsSnapshot() throws {
    try assertBoardSnapshot(named: "coordinate-labels-hidden") {
        ChessBoardView(model: ChessBoardModel(fen: initialFEN, showsCoordinateLabels: false))
    }
}

@MainActor
@Test func outsideCoordinateLabelsWhitePerspectiveSnapshot() throws {
    try assertBoardSnapshot(named: "coordinate-labels-outside-white") {
        ChessBoardView(
            model: ChessBoardModel(
                fen: initialFEN,
                coordinateLabelPlacement: .outside
            )
        )
    }
}

@MainActor
@Test func outsideCoordinateLabelsBlackPerspectiveSnapshot() throws {
    try assertBoardSnapshot(named: "coordinate-labels-outside-black") {
        ChessBoardView(
            model: ChessBoardModel(
                fen: initialFEN,
                perspective: .black,
                coordinateLabelPlacement: .outside
            )
        )
    }
}

@MainActor
@Test func outsideCoordinateLabelsFitMinimumBoardSnapshot() throws {
    try assertViewSnapshot(
        named: "coordinate-labels-outside-minimum-size",
        size: CGSize(width: 220, height: 220),
        channelTolerance: 30
    ) {
        ChessBoardView(
            model: ChessBoardModel(
                fen: initialFEN,
                coordinateLabelPlacement: .outside
            )
        )
        .frame(width: 220, height: 220)
        .background(Color.white)
    }
}

@MainActor
@Test func outsideCoordinateLabelsFitWorkbenchDefaultSizeSnapshot() throws {
    try assertViewSnapshot(
        named: "coordinate-labels-outside-workbench-size",
        size: CGSize(width: 360, height: 360),
        channelTolerance: 30
    ) {
        ChessBoardView(
            model: ChessBoardModel(
                fen: "5k2/1P2bn2/8/8/8/3Q4/3K4/8 w - - 0 1",
                coordinateLabelPlacement: .outside
            )
        )
        .frame(width: 360, height: 360)
        .background(Color.white)
    }
}

@MainActor
@Test func outsideCoordinateLabelsTouchBoardBottomEdge() throws {
    let size = CGSize(width: 360, height: 360)
    let png = try renderPNG(
        ChessBoardView(
            model: ChessBoardModel(
                fen: "5k2/1P2bn2/8/8/8/3Q4/3K4/8 w - - 0 1",
                coordinateLabelPlacement: .outside
            )
        )
        .frame(width: size.width, height: size.height)
        .background(Color.white),
        size: size
    )

    guard let bitmap = NSBitmapImageRep(data: png) else {
        throw SnapshotError.imageDecodingFailed
    }

    // At 360 points the playable board ends at y = 349.2. Sample between
    // file labels so every pixel below that edge must be the dark coordinate
    // strip. This catches a vertically centered gutter background, which
    // leaves a visible light band between the board and the strip.
    for y in 349..<360 {
        let color = try #require(bitmap.colorAt(x: 180, y: y))
        #expect(color.redComponent < 0.2, "Unexpected light seam at y=\(y)")
        #expect(color.greenComponent < 0.2, "Unexpected light seam at y=\(y)")
        #expect(color.blueComponent < 0.2, "Unexpected light seam at y=\(y)")
    }
}

@MainActor
@Test func selectedPieceSnapshot() throws {
    let model = ChessBoardModel(fen: initialFEN)
    model.selectedSquare = BoardSquare(row: 1, column: 4)
    model.updateLegalMoveHighlights(for: BoardSquare(row: 1, column: 4))

    try assertBoardSnapshot(named: "selected-piece") {
        ChessBoardView(model: model)
    }
}

@MainActor
@Test func lastMoveHighlightSnapshot() throws {
    let model = ChessBoardModel(fen: initialFEN)
    let move = try! Move(string: "e2e4")
    model.game.apply(move: move)
    model.setFEN(FENSerializer().fen(from: model.game.position), animatedMove: move)
    model.movingPiece = nil

    try assertBoardSnapshot(named: "last-move-highlight") {
        ChessBoardView(model: model)
    }
}

@MainActor
@Test func outsideCoordinateLastMoveHighlightStaysWithinItsSquares() throws {
    let size = CGSize(width: 320, height: 320)
    let move = try Move(string: "e2e4")

    func boardPNG(highlightsLastMove: Bool) throws -> Data {
        let model = ChessBoardModel(
            fen: initialFEN,
            boardTheme: .blueStudy,
            coordinateLabelPlacement: .outside,
            showsLastMoveHighlight: highlightsLastMove
        )
        model.game.apply(move: move)
        model.setFEN(FENSerializer().fen(from: model.game.position), animatedMove: move)
        model.movingPiece = nil

        return try renderPNG(
            ChessBoardView(model: model)
                .frame(width: size.width, height: size.height),
            size: size
        )
    }

    let highlighted = try #require(NSBitmapImageRep(data: boardPNG(highlightsLastMove: true)))
    let plain = try #require(NSBitmapImageRep(data: boardPNG(highlightsLastMove: false)))

    func differsAt(x: Int, y: Int) throws -> Bool {
        let actual = try #require(highlighted.colorAt(x: x, y: y))
        let reference = try #require(plain.colorAt(x: x, y: y))
        return abs(actual.redComponent - reference.redComponent) > 0.04
            || abs(actual.greenComponent - reference.greenComponent) > 0.04
            || abs(actual.blueComponent - reference.blueComponent) > 0.04
    }

    // The e2 square starts at y=232.8. The highlight must not leak into e3,
    // and must cover the top of e2 even with the outside-coordinate gutter.
    #expect(try !differsAt(x: 170, y: 230))
    #expect(try differsAt(x: 170, y: 235))
}

@MainActor
@Test func primaryArrowSnapshot() throws {
    let model = ChessBoardModel(fen: initialFEN)
    model.arrows = [
        ChessBoardArrow(from: "e2", to: "e4", style: .primarySuggestion)!
    ]

    try assertBoardSnapshot(named: "primary-arrow") {
        ChessBoardView(model: model)
    }
}

@MainActor
@Test func topThreeArrowsSnapshot() throws {
    let model = ChessBoardModel(fen: initialFEN)
    model.arrows = [
        ChessBoardArrow(from: "e2", to: "e4", style: .primarySuggestion),
        ChessBoardArrow(from: "d2", to: "d4", style: .secondarySuggestion),
        ChessBoardArrow(from: "g1", to: "f3", style: .tertiarySuggestion),
    ].compactMap { $0 }

    try assertBoardSnapshot(named: "top-three-arrows") {
        ChessBoardView(model: model)
    }
}

@MainActor
@Test func blackPerspectiveArrowsSnapshot() throws {
    let model = ChessBoardModel(fen: initialFEN, perspective: .black)
    model.arrows = [
        ChessBoardArrow(from: "e7", to: "e5", style: .primarySuggestion),
        ChessBoardArrow(from: "d7", to: "d5", style: .secondarySuggestion),
    ].compactMap { $0 }

    try assertBoardSnapshot(named: "arrows-black-perspective") {
        ChessBoardView(model: model)
    }
}

@MainActor
@Test func promotionPickerSnapshot() throws {
    let model = ChessBoardModel(fen: "7k/4P3/8/8/8/8/8/4K3 w - - 0 1")
    model.size = 320
    model.presentPromotionPicker(
        piece: Piece(kind: .pawn, color: .white),
        sourceSquare: "e7",
        targetSquare: "e8",
        baseMove: try! Move(string: "e7e8")
    )

    try assertBoardSnapshot(named: "promotion-picker") {
        ChessBoardView(model: model)
    }
}

@MainActor
@Test func blackPromotionPickerFitsMinimumBoardSnapshot() throws {
    let model = ChessBoardModel(fen: "4k3/8/8/8/8/8/4p3/7K b - - 0 1")
    model.size = 220
    model.promotionPiece = Piece(kind: .pawn, color: .black)
    model.promotionSourceSquare = "e2"
    model.promotionTargetSquare = "e1"
    model.promotionBaseMove = try! Move(string: "e2e1")
    model.isPromotionPickerPresented = true

    // Small AppKit rasters can vary at antialiased piece and label edges while
    // preserving the layout this regression test is intended to protect.
    try assertViewSnapshot(
        named: "promotion-picker-black-minimum-size",
        size: CGSize(width: 220, height: 220),
        channelTolerance: 30
    ) {
        ChessBoardView(model: model)
            .frame(width: 220, height: 220)
            .background(Color.white)
    }
}

@MainActor
@Test func builtInPieceSetSnapshots() throws {
    for pieceSet in ChessPieceSet.availableSets {
        try assertBoardSnapshot(named: "piece-set-\(pieceSet.rawValue)") {
            ChessBoardView(model: ChessBoardModel(fen: initialFEN, pieceSet: pieceSet))
        }
    }
}

@MainActor
@Test func builtInBoardThemeSnapshots() throws {
    for boardTheme in ChessBoardTheme.availableThemes {
        try assertBoardSnapshot(named: "board-theme-\(boardTheme.rawValue)") {
            ChessBoardView(model: ChessBoardModel(fen: initialFEN, boardTheme: boardTheme, pieceSet: .artDecoMonochrome))
        }
    }
}

@MainActor
@Test func customBoardColorsRemoveAndRestoreWoodTexture() throws {
    let model = ChessBoardModel(fen: emptyFEN, boardTheme: .warmWalnut, showsCoordinateLabels: false)
    model.size = 320
    let original = try artworkBitmap(model, nil)
    model.customBoardColors = ChessBoardColors(
        lightSquare: .white, darkSquare: .black, coordinateLabel: .red,
        selected: .green, hinted: .red, legalMove: .gray
    )

    // Every pixel must be a flat fill, including the wood grain between square centers.
    let plain = try artworkBitmap(model, nil)
    try #require(plain.width == 320 && plain.height == 320)
    let isCheckerboard = (0..<(plain.width * plain.height)).allSatisfy { pixel in
        let row = (pixel / plain.width) / 40
        let column = (pixel % plain.width) / 40
        let fill: UInt8 = (row + column).isMultiple(of: 2) ? 255 : 0
        let i = pixel * 4
        return plain.pixels[i] == fill && plain.pixels[i + 1] == fill
            && plain.pixels[i + 2] == fill && plain.pixels[i + 3] == 255
    }
    #expect(isCheckerboard)

    model.customBoardColors = nil
    #expect(try original.changedSquares(from: artworkBitmap(model, nil)).isEmpty)
}

@MainActor
@Test func customCoordinateColorsAffectOnlyTheirOwnSquareColor() throws {
    let model = ChessBoardModel(fen: emptyFEN)
    model.size = 320
    model.customBoardColors = ChessBoardColors(
        lightSquare: .white, darkSquare: .black, coordinateLabel: .black, coordinateLabelOnDarkSquare: .white,
        selected: .green, hinted: .red, legalMove: .gray
    )
    // Rank and file labels occupy the a-file and first rank, sharing the dark a1 square.
    func labeledSquares(_ indices: [Int]) -> Set<BoardSquare> {
        Set(indices.flatMap { [BoardSquare(row: $0, column: 0), BoardSquare(row: 0, column: $0)] })
    }
    let both = try artworkBitmap(model, nil)
    model.customBoardColors?.coordinateLabelOnDarkSquare = .clear
    let lightOnly = try artworkBitmap(model, nil)
    #expect(try both.changedSquares(from: lightOnly) == labeledSquares([0, 2, 4, 6]))
    model.customBoardColors?.coordinateLabel = .clear
    let neither = try artworkBitmap(model, nil)
    #expect(try lightOnly.changedSquares(from: neither) == labeledSquares([1, 3, 5, 7]))
}

@MainActor
@Test func outsideLabelsKeepTheirGutterColorsWithACustomPalette() throws {
    let model = ChessBoardModel(fen: emptyFEN, coordinateLabelPlacement: .outside)
    model.size = 320 - 320 * 0.03
    model.customBoardColors = ChessBoardColors(
        lightSquare: .white, darkSquare: .black, coordinateLabel: .red, coordinateLabelOnDarkSquare: .green,
        selected: .green, hinted: .red, legalMove: .gray
    )
    let before = try artworkBitmap(model, nil)
    model.customBoardColors?.coordinateLabel = .clear
    model.customBoardColors?.coordinateLabelOnDarkSquare = .clear
    #expect(try before.changedSquares(from: artworkBitmap(model, nil)).isEmpty)
}

@MainActor
@Test func moveListViewRendersEmptyState() throws {
    try assertViewSnapshot(
        named: "move-list-empty",
        size: CGSize(width: 264, height: 144)
    ) {
        ChessMoveListView(records: [])
            .frame(width: 240, height: 120)
            .padding(12)
            .background(Color.white)
    }
}

@MainActor
@Test func moveListViewRendersMoveRows() throws {
    let records = try sampleMoveRecords()

    try assertViewSnapshot(
        named: "move-list-rows",
        size: CGSize(width: 264, height: 184)
    ) {
        ChessMoveListView(
            records: records,
            selectedPly: 2,
            title: "Moves"
        ) { _ in }
        .frame(width: 240, height: 160)
        .padding(12)
        .background(Color.white)
        .tint(.blue)
    }
}

@MainActor
@Test func moveListViewRendersLongHistoryInFixedViewport() throws {
    try assertViewSnapshot(
        named: "move-list-long-history",
        size: CGSize(width: 264, height: 144)
    ) {
        ChessMoveListView(
            records: sampleLongMoveRecords(),
            selectedPly: 40,
            title: "Moves"
        ) { _ in }
        .frame(width: 240, height: 120)
        .padding(12)
        .background(Color.white)
        .tint(.blue)
    }
}

@MainActor
@Test func moveListViewRendersLongHistoryWithHiddenScrollIndicators() throws {
    try assertViewSnapshot(
        named: "move-list-hidden-scroll-indicators",
        size: CGSize(width: 264, height: 144)
    ) {
        ChessMoveListView(
            records: sampleLongMoveRecords(),
            selectedPly: 40,
            title: "Moves",
            scrollIndicatorVisibility: .hidden
        ) { _ in }
        .frame(width: 240, height: 120)
        .padding(12)
        .background(Color.white)
        .tint(.blue)
    }
}

@MainActor
@Test func moveListViewRendersHorizontalMoveRows() throws {
    let records = try sampleMoveRecords()

    try assertViewSnapshot(
        named: "move-list-horizontal-rows",
        size: CGSize(width: 284, height: 80)
    ) {
        ChessMoveListView(
            records: records,
            selectedPly: 2,
            title: "Moves",
            layout: .horizontal
        ) { _ in }
        .frame(width: 260, height: 56)
        .padding(12)
        .background(Color.white)
        .tint(.blue)
    }
}

@MainActor
@Test func moveListViewRendersHorizontalLongHistoryInFixedViewport() throws {
    try assertViewSnapshot(
        named: "move-list-horizontal-long-history",
        size: CGSize(width: 284, height: 80)
    ) {
        ChessMoveListView(
            records: sampleLongMoveRecords(),
            selectedPly: 40,
            title: "Moves",
            layout: .horizontal
        ) { _ in }
        .frame(width: 260, height: 56)
        .padding(12)
        .background(Color.white)
        .tint(.blue)
    }
}

@MainActor
@Test func moveListViewRendersHorizontalWithHiddenScrollIndicators() throws {
    try assertViewSnapshot(
        named: "move-list-horizontal-hidden-scroll-indicators",
        size: CGSize(width: 284, height: 80)
    ) {
        ChessMoveListView(
            records: sampleLongMoveRecords(),
            selectedPly: 40,
            title: "Moves",
            layout: .horizontal,
            scrollIndicatorVisibility: .hidden
        ) { _ in }
        .frame(width: 260, height: 56)
        .padding(12)
        .background(Color.white)
        .tint(.blue)
    }
}

@MainActor
@Test func moveListViewRendersNarrowSelectedRows() throws {
    try assertViewSnapshot(
        named: "move-list-narrow-selected-rows",
        size: CGSize(width: 172, height: 184)
    ) {
        ChessMoveListView(
            records: sampleNotationHeavyMoveRecords(),
            selectedPly: 5,
            title: "Moves"
        ) { _ in }
        .frame(width: 148, height: 160)
        .padding(12)
        .background(Color.white)
        .tint(.blue)
    }
}

@MainActor
@Test func moveListViewRendersHorizontalNarrowRows() throws {
    try assertViewSnapshot(
        named: "move-list-horizontal-narrow-rows",
        size: CGSize(width: 184, height: 80)
    ) {
        ChessMoveListView(
            records: sampleNotationHeavyMoveRecords(),
            selectedPly: 5,
            title: "Moves",
            layout: .horizontal
        ) { _ in }
        .frame(width: 160, height: 56)
        .padding(12)
        .background(Color.white)
        .tint(.blue)
    }
}

@MainActor
@Test func evaluationBarRendersVerticalCentipawnSnapshot() throws {
    try assertViewSnapshot(
        named: "evaluation-bar-vertical-centipawn",
        size: CGSize(width: 60, height: 184)
    ) {
        ChessEvaluationBar(
            evaluation: .centipawns(250),
            orientation: .vertical,
            whiteSide: .bottom,
            maximumCentipawns: 800
        )
        .frame(width: 36, height: 160)
        .padding(12)
        .background(Color.white)
    }
}

@MainActor
@Test func evaluationBarRendersMateSnapshots() throws {
    try assertViewSnapshot(
        named: "evaluation-bar-mate-vertical",
        size: CGSize(width: 108, height: 184)
    ) {
        HStack(spacing: 12) {
            ChessEvaluationBar(evaluation: .mate(moves: 3, side: .white))
                .frame(width: 36, height: 160)

            ChessEvaluationBar(evaluation: .mate(moves: 2, side: .black))
                .frame(width: 36, height: 160)
        }
        .padding(12)
        .background(Color.white)
    }
}

@MainActor
@Test func evaluationBarRendersUnavailableSnapshot() throws {
    try assertViewSnapshot(
        named: "evaluation-bar-unavailable",
        size: CGSize(width: 60, height: 184)
    ) {
        ChessEvaluationBar(evaluation: .unavailable)
            .frame(width: 36, height: 160)
            .padding(12)
            .background(Color.white)
    }
}

@MainActor
@Test func evaluationBarRendersHorizontalSnapshot() throws {
    try assertViewSnapshot(
        named: "evaluation-bar-horizontal",
        size: CGSize(width: 204, height: 60)
    ) {
        ChessEvaluationBar(
            evaluation: .centipawns(-350),
            orientation: .horizontal,
            whiteSide: .leading,
            maximumCentipawns: 800
        )
        .frame(width: 180, height: 36)
        .padding(12)
        .background(Color.white)
    }
}

@MainActor
@Test func evaluationBarRendersMinimumSizeSnapshot() throws {
    try assertViewSnapshot(
        named: "evaluation-bar-minimum-size",
        size: CGSize(width: 46, height: 144)
    ) {
        ChessEvaluationBar(
            evaluation: .centipawns(85),
            orientation: .vertical,
            whiteSide: .bottom,
            maximumCentipawns: 800
        )
        .frame(width: 22, height: 120)
        .padding(12)
        .background(Color.white)
    }
}

@MainActor
private func assertBoardSnapshot<Content: View>(
    named name: String,
    @ViewBuilder content: () -> Content
) throws {
    try assertViewSnapshot(named: name, size: CGSize(width: 320, height: 320)) {
        content()
            .frame(width: 320, height: 320)
            .background(Color.white)
    }
}

@MainActor
private func assertViewSnapshot<Content: View>(
    named name: String,
    size: CGSize,
    channelTolerance: Int = 3,
    @ViewBuilder content: () -> Content
) throws {
    let actualPNG = try renderPNG(content(), size: size)
    // Accept an exact name to add one preset without overwriting existing references.
    if let target = ProcessInfo.processInfo.environment["RECORD_CHESSUI_SNAPSHOTS"],
       target == "1" || target == name {
        let outputURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("SnapshotReferences")
            .appendingPathComponent("\(name).png")
        try FileManager.default.createDirectory(
            at: outputURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try actualPNG.write(to: outputURL)
        return
    }

    let referenceURL = Bundle.module.url(forResource: name, withExtension: "png")
        ?? Bundle.module.url(
            forResource: name,
            withExtension: "png",
            subdirectory: "SnapshotReferences"
        )

    guard let referenceURL else {
        Issue.record("Missing ChessUI snapshot reference: \(name).png")
        return
    }

    let expectedPNG = try Data(contentsOf: referenceURL)
    try assertImagesMatch(
        expectedPNG,
        actualPNG,
        snapshotName: name,
        channelTolerance: channelTolerance
    )
}

@MainActor
private func renderPNG<Content: View>(_ view: Content, size: CGSize) throws -> Data {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 1
    renderer.proposedSize = ProposedViewSize(size)

    guard let image = renderer.nsImage,
          let tiff = image.tiffRepresentation,
          let bitmap = NSBitmapImageRep(data: tiff),
          let png = bitmap.representation(using: .png, properties: [:])
    else {
        throw SnapshotError.renderingFailed
    }

    return png
}

private func assertImagesMatch(
    _ expectedPNG: Data,
    _ actualPNG: Data,
    snapshotName: String,
    channelTolerance: Int
) throws {
    let expected = try rgbaBitmap(from: expectedPNG)
    let actual = try rgbaBitmap(from: actualPNG)

    #expect(expected.width == actual.width, "\(snapshotName) width")
    #expect(expected.height == actual.height, "\(snapshotName) height")

    guard expected.width == actual.width, expected.height == actual.height else {
        return
    }

    var differingPixels = 0
    let pixelCount = expected.width * expected.height

    for index in stride(from: 0, to: expected.pixels.count, by: 4) {
        let redDelta = abs(Int(expected.pixels[index]) - Int(actual.pixels[index]))
        let greenDelta = abs(Int(expected.pixels[index + 1]) - Int(actual.pixels[index + 1]))
        let blueDelta = abs(Int(expected.pixels[index + 2]) - Int(actual.pixels[index + 2]))
        let alphaDelta = abs(Int(expected.pixels[index + 3]) - Int(actual.pixels[index + 3]))

        if max(redDelta, greenDelta, blueDelta, alphaDelta) > channelTolerance {
            differingPixels += 1
        }
    }

    let mismatchRatio = Double(differingPixels) / Double(pixelCount)
    #expect(mismatchRatio <= 0.002, "\(snapshotName) pixel mismatch ratio: \(mismatchRatio)")
}

private func sampleMoveRecords() throws -> [ChessMoveRecord] {
    try ChessMoveRecordBuilder().records(
        initialPosition: FENSerializer().position(from: initialFEN),
        moves: [
            Move(from: Square(coordinate: "e2"), to: Square(coordinate: "e4")),
            Move(from: Square(coordinate: "e7"), to: Square(coordinate: "e5")),
            Move(from: Square(coordinate: "g1"), to: Square(coordinate: "f3")),
        ]
    )
}

private func sampleNotationHeavyMoveRecords() -> [ChessMoveRecord] {
    [
        ChessMoveRecord(
            ply: 1,
            fullMoveNumber: 1,
            side: .white,
            move: Move(from: Square(coordinate: "e2"), to: Square(coordinate: "e4")),
            san: "e4"
        ),
        ChessMoveRecord(
            ply: 2,
            fullMoveNumber: 1,
            side: .black,
            move: Move(from: Square(coordinate: "e7"), to: Square(coordinate: "e5")),
            san: "e5"
        ),
        ChessMoveRecord(
            ply: 3,
            fullMoveNumber: 2,
            side: .white,
            move: Move(from: Square(coordinate: "g1"), to: Square(coordinate: "f3")),
            san: "Nf3"
        ),
        ChessMoveRecord(
            ply: 4,
            fullMoveNumber: 2,
            side: .black,
            move: Move(from: Square(coordinate: "b8"), to: Square(coordinate: "c6")),
            san: "Nc6"
        ),
        ChessMoveRecord(
            ply: 5,
            fullMoveNumber: 3,
            side: .white,
            move: Move(from: Square(coordinate: "e7"), to: Square(coordinate: "e8"), promotion: .queen),
            san: "exd8=Q+"
        ),
        ChessMoveRecord(
            ply: 6,
            fullMoveNumber: 3,
            side: .black,
            move: Move(from: Square(coordinate: "e8"), to: Square(coordinate: "g8")),
            san: "O-O+"
        ),
    ]
}

private func sampleLongMoveRecords() -> [ChessMoveRecord] {
    (1...40).map { ply in
        ChessMoveRecord(
            ply: ply,
            fullMoveNumber: (ply + 1) / 2,
            side: ply.isMultiple(of: 2) ? .black : .white,
            move: Move(
                from: Square(coordinate: ply.isMultiple(of: 2) ? "e7" : "e2"),
                to: Square(coordinate: ply.isMultiple(of: 2) ? "e5" : "e4")
            ),
            san: ply.isMultiple(of: 2) ? "e5" : "e4"
        )
    }
}

private func rgbaBitmap(from png: Data) throws -> RGBABitmap {
    guard let source = CGImageSourceCreateWithData(png as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    else {
        throw SnapshotError.imageDecodingFailed
    }

    let width = image.width
    let height = image.height
    var pixels = [UInt8](repeating: 0, count: width * height * 4)

    guard let context = CGContext(
        data: &pixels,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else {
        throw SnapshotError.imageDecodingFailed
    }

    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    return RGBABitmap(width: width, height: height, pixels: pixels)
}

private enum SnapshotError: Error {
    case renderingFailed
    case imageDecodingFailed
}
#endif
