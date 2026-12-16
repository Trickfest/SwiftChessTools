// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
// Licensed under the MIT License. See LICENSE and NOTICE.md.

import ChessCore
import SwiftUI

/// App-supplied images for some or all of the pieces on a chessboard.
///
/// Build this value once per configuration and apply it with
/// ``View/chessPieceArtwork(_:)``. Return `nil` for pieces that should use the
/// board's selected ``ChessPieceSet``. Replace this value to change the artwork.
public struct ChessPieceArtwork: Sendable {
    let images: [Piece: Image]
    let renderingScale: CGFloat?

    /// Resolves all twelve color and kind combinations once at initialization.
    ///
    /// - Parameters:
    ///   - renderingScale: Size for the supplied images only, clamped to
    ///     ``ChessBoardModel/pieceRenderingScaleRange``. Omit it or supply a
    ///     nonfinite value to inherit the board's effective preset scale.
    ///   - imageForPiece: A synchronous lookup in your app's images. A named
    ///     SwiftUI image initializer cannot report missing assets. Use typed
    ///     asset references or return nil from a checked lookup.
    public init(renderingScale: CGFloat? = nil, imageForPiece: (Piece) -> Image?) {
        var images: [Piece: Image] = [:]
        for color in [PieceColor.white, .black] {
            for kind in [PieceKind.king, .queen, .rook, .bishop, .knight, .pawn] {
                let piece = Piece(kind: kind, color: color)
                images[piece] = imageForPiece(piece)
            }
        }
        self.images = images
        self.renderingScale = renderingScale.flatMap(ChessBoardModel.normalizedPieceRenderingScale)
    }
}

extension EnvironmentValues {
    @Entry var chessPieceArtwork: ChessPieceArtwork? = nil
}

public extension View {
    /// Supplies artwork to descendant boards, promotion choices, standalone
    /// ``ChessPieceIcon`` views, and the board in ``ChessAnnotatedGameView``.
    /// Pass `nil` to use only built-in art.
    /// Apply board-specific modifiers such as ``ChessBoardView/onMove(_:)`` first.
    func chessPieceArtwork(_ artwork: ChessPieceArtwork?) -> some View {
        environment(\.chessPieceArtwork, artwork)
    }
}
