// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
// Licensed under the MIT License. See LICENSE and NOTICE.md.

import ChessCore
import ImageIO
import SwiftUI
#if os(macOS)
import AppKit
#endif

/// A resizable piece for captured-piece lists, legends, or other standalone UI.
///
/// Give the icon a frame, for example
/// `ChessPieceIcon(piece, pieceSet: .classicStaunton).frame(width: 20, height: 20)`.
/// It honors ``View/chessPieceArtwork(_:)`` and falls back to the selected preset
/// per piece. The image fits its frame independently of board-square scales.
public struct ChessPieceIcon: View {
    private let piece: Piece
    private let pieceSet: ChessPieceSet

    /// Creates an icon without requiring a board model.
    public init(_ piece: Piece, pieceSet: ChessPieceSet = .sashiteMerida) {
        self.piece = piece
        self.pieceSet = pieceSet
    }

    public var body: some View {
        ChessPieceImage(piece: piece, pieceSet: pieceSet, squareScale: nil,
                        fallback: piece.description, fallbackColor: .primary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(piece.accessibilityName)
            .accessibilityAddTraits(.isImage)
    }
}

/// Boards and standalone icons share the same per-piece artwork lookup.
struct ChessPieceImage: View {
    @Environment(\.chessPieceArtwork) private var artwork

    let piece: Piece
    let pieceSet: ChessPieceSet
    let squareScale: CGFloat?
    let fallback: String
    let fallbackColor: Color

    @ViewBuilder var body: some View {
        if let artwork, let image = artwork.images[piece] {
            let scale = squareScale.map { artwork.renderingScale ?? $0 } ?? 1
            renderedPieceImage(image, scale: scale)
        } else {
            bundledPiece(scale: squareScale ?? 1)
        }
    }

    @ViewBuilder private func bundledPiece(scale: CGFloat) -> some View {
        let imageName = pieceSet.assetName(for: piece)
        if let image = Self.uncompiledPieceImages[imageName] {
            renderedPieceImage(image, scale: scale)
        } else if Self.bundledPieceImageNames.contains(imageName) {
            renderedPieceImage(Image(imageName, bundle: .module), scale: scale)
        } else {
            Text(fallback)
                .foregroundStyle(fallbackColor)
                .font(.system(size: 18))
                .scaledToFit()
                .scaleEffect(scale)
                .contentShape(Rectangle())
        }
    }

    private func renderedPieceImage(_ image: Image, scale: CGFloat) -> some View {
        image
            .resizable()
            .interpolation(imageInterpolation)
            .scaledToFit()
            .scaleEffect(scale)
            .contentShape(Rectangle())
    }

    private var imageInterpolation: Image.Interpolation {
        switch pieceSet.imageInterpolation {
        case .high:
            .high
        case .none:
            .none
        }
    }

    private static let bundledPieceImageNames = ChessPieceSet.bundledAssetNames

    // Some SwiftPM builds copy the raw catalog. Xcode and Swift Build
    // compile it and use the named asset lookup above.
    private static let uncompiledPieceImages: [String: Image] = {
        guard let catalog = Bundle.module.url(forResource: "Pieces", withExtension: "xcassets") else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: ChessPieceSet.bundledAssetNames.compactMap { name in
            let file = catalog.appendingPathComponent("\(name).imageset/\(name)")
            #if os(macOS)
            for ext in ["png", "svg"] {
                if let image = NSImage(contentsOf: file.appendingPathExtension(ext)) {
                    return (name, Image(nsImage: image))
                }
            }
            return nil
            #else
            let url = file.appendingPathExtension("png")
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
            return (name, Image(decorative: image, scale: 1, orientation: .up))
            #endif
        })
    }()
}
