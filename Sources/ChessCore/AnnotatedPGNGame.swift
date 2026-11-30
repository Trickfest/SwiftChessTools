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

/// The identity of one position in one imported game. Two lines that reach the
/// same board position can have different comments, histories, and identities.
public struct PGNNodeID: Hashable, Codable, Sendable {
    let gameID: UUID

    /// Index in source order, starting with zero for the root.
    public let rawValue: Int
}

/// A position and the recorded continuations from it.
public struct AnnotatedPGNNode: Identifiable, Sendable {
    public let id: PGNNodeID
    public let parentID: PGNNodeID?

    /// The principal continuation first, followed by alternatives in source order.
    public internal(set) var childIDs: [PGNNodeID]

    /// The move that reached this position. Only the initial position has no move.
    public let moveRecord: PGNMoveRecord?
    public let position: Position

    /// Introductory comments before the game or the first move of this variation.
    public let leadingComments: [String]

    /// Introductory and post-move comments, in reading order.
    public var comments: [String] { leadingComments + (moveRecord?.comments ?? []) }
    public var nags: [PGNNumericAnnotationGlyph] { moveRecord?.nags ?? [] }
}

/// The requested node belongs to another game or falls outside this tree.
public enum PGNTreeNavigationError: Error, Equatable, Sendable {
    case unknownNode(PGNNodeID)
}

/// An immutable, legally replayed PGN tree, including its recursive variations.
/// Obtain one using `PGNSerializer.annotatedGame(from:)`.
public struct AnnotatedPGNGame: Identifiable, Sendable {
    /// Each import has its own identity. Copies retain that identity.
    public let id: UUID

    /// The conventional flat PGN view, including the game's tags and result.
    public let mainline: PGNGame

    /// Nodes in source order, including the initial position.
    public let nodes: [AnnotatedPGNNode]
    public var root: AnnotatedPGNNode { nodes[0] }
    public var rootID: PGNNodeID { root.id }

    // The tree supplies move data. This sequence retains the original placement
    // of comments and glyphs among nested/sibling variation delimiters for export.
    let events: [PGNMovetextEvent]

    /// Looks up a node in constant time. An ID from another import returns nil.
    public func node(at id: PGNNodeID) -> AnnotatedPGNNode? {
        guard id.gameID == self.id, nodes.indices.contains(id.rawValue) else { return nil }
        return nodes[id.rawValue]
    }

    /// Returns the root-to-node path, including both endpoints.
    public func path(to id: PGNNodeID) -> [PGNNodeID]? {
        guard var node = node(at: id) else { return nil }
        var path = [node.id]
        while let parentID = node.parentID {
            node = nodes[parentID.rawValue]
            path.append(parentID)
        }
        return path.reversed()
    }

    /// Creates an independent game with the move history and repetition counts
    /// of the selected line. Throws for an ID outside this game.
    public func game(at id: PGNNodeID) throws -> Game {
        guard let path = path(to: id) else { throw PGNTreeNavigationError.unknownNode(id) }
        let game = Game(position: root.position)
        for move in path.compactMap({ nodes[$0.rawValue].moveRecord?.move }) {
            game.apply(move: move)
        }
        return game
    }
}

enum PGNMovetextEvent: Equatable, Sendable {
    case move(index: Int)
    case comment(String)
    case nag(PGNNumericAnnotationGlyph)
    case beginVariation
    case endVariation
}
