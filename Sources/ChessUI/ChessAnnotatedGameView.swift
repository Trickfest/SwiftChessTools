// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
// Licensed under the MIT License. See LICENSE and NOTICE.md.

import ChessCore
import SwiftUI
#if os(iOS)
import UIKit
#endif

/// A read-only board, move list, and variation chooser for a validated PGN game.
///
/// The browser begins at the starting position. Previous retraces the selected
/// branch, Next takes the first continuation, and Return to Main Line goes to
/// the original fork. A replacement game starts a new browsing session.
///
/// The view adapts to its container and includes its own vertical scroll view.
/// Enable the arrow shortcuts only while this is the active browser.
public struct ChessAnnotatedGameView: View {
    private let game: AnnotatedPGNGame
    private let pieceSet: ChessPieceSet
    private let keyboardShortcutsEnabled: Bool

    public init(game: AnnotatedPGNGame, keyboardShortcutsEnabled: Bool = false) {
        self.init(game: game, pieceSet: .sashiteMerida, keyboardShortcutsEnabled: keyboardShortcutsEnabled)
    }

    /// Browse with a bundled preset. Changing the preset keeps the selected
    /// variation. Custom artwork can override individual pieces on this board.
    public init(game: AnnotatedPGNGame, pieceSet: ChessPieceSet, keyboardShortcutsEnabled: Bool = false) {
        self.game = game
        self.pieceSet = pieceSet
        self.keyboardShortcutsEnabled = keyboardShortcutsEnabled
    }

    public var body: some View {
        StudyBrowser(game: game, pieceSet: pieceSet, keyboardShortcutsEnabled: keyboardShortcutsEnabled)
            .id(game.id)
    }
}

/// Keeps the board and its overlays in sync when changing branches at the same ply.
@MainActor @Observable
final class AnnotatedGameSelection {
    let game: AnnotatedPGNGame
    let board: ChessBoardModel
    private(set) var node: AnnotatedPGNNode
    private(set) var annotations: PGNAnnotations
    private(set) var mainLineFork: PGNNodeID?
    private(set) var line: [AnnotatedPGNNode] = []

    init(game: AnnotatedPGNGame, pieceSet: ChessPieceSet = .sashiteMerida) {
        self.game = game
        board = ChessBoardModel(boardTheme: .classicGreen, pieceSet: pieceSet, interactionMode: .readOnly)
        node = game.root
        annotations = PGNAnnotations(comments: game.root.comments)
        select(game.rootID)
    }

    func select(_ destination: PGNNodeID) {
        guard let selected = game.node(at: destination),
              let path = game.path(to: destination),
              let positionGame = try? game.game(at: destination) else { return }

        let annotations = PGNAnnotations(comments: selected.comments)
        board.setGame(positionGame)
        board.arrows = annotations.arrows.map { arrow in
            ChessBoardArrow(from: BoardSquare(row: arrow.from.rank, column: arrow.from.file),
                            to: BoardSquare(row: arrow.to.rank, column: arrow.to.file),
                            style: arrow.color.boardStyle)
        }
        board.annotatedSquares = annotations.squares
        self.annotations = annotations
        node = selected

        let ancestors = path.compactMap { game.node(at: $0) }
        mainLineFork = zip(ancestors, ancestors.dropFirst())
            .first(where: { $0.childIDs.first != $1.id })?.0.id

        // A linear move list is unambiguous once it is bound to this path.
        // Resolve any move-list tap back to the actual node in this branch.
        var line = Array(ancestors.dropFirst())
        var tip = selected
        while let childID = tip.childIDs.first, let child = game.node(at: childID) {
            line.append(child)
            tip = child
        }
        self.line = line
    }

    func previous() {
        if let parent = node.parentID { select(parent) }
    }

    func next() {
        if let child = node.childIDs.first { select(child) }
    }

    /// PGN permits multiple siblings to repeat the same move with different
    /// annotations. Retain each node and distinguish its button in that case.
    var continuations: [StudyContinuation] {
        let children = node.childIDs.compactMap { game.node(at: $0) }
        let counts = Dictionary(grouping: children, by: { $0.moveRecord?.move }).mapValues(\.count)
        var occurrences: [Move: Int] = [:]
        return children.compactMap { child in
            guard let record = child.moveRecord else { return nil }
            var title = record.studyTitle
            var identifier = "ChessUI.study.continuation.\(record.move.description)"
            if let count = counts[record.move], count > 1 {
                occurrences[record.move, default: 0] += 1
                title += " (\(occurrences[record.move, default: 0]) of \(count))"
                identifier += ".\(child.id.rawValue)"
            }
            return StudyContinuation(id: child.id, title: title, identifier: identifier,
                                     isPreferred: node.childIDs.first == child.id)
        }
    }

    var evaluation: ChessEvaluation? {
        guard let evaluation = annotations.evaluation else { return nil }
        switch evaluation.score {
        case .centipawns(let value):
            return .centipawns(value)
        case .mate(let value):
            guard value != 0 else { return nil } // #0 carries no sign for a winning side.
            return .mate(moves: abs(value), side: value < 0 ? .black : .white)
        }
    }
}

struct StudyContinuation: Identifiable {
    let id: PGNNodeID
    let title: String
    let identifier: String
    let isPreferred: Bool
}

private struct StudyBrowser: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric private var moveListHeight: CGFloat = 56
    @State private var selection: AnnotatedGameSelection?
    @FocusState private var arrowTargetFocused: Bool
    let game: AnnotatedPGNGame
    let pieceSet: ChessPieceSet
    let keyboardShortcutsEnabled: Bool

    private var usesFocusedArrows: Bool {
        #if os(iOS)
        keyboardShortcutsEnabled && UIDevice.current.userInterfaceIdiom == .pad
            && !ProcessInfo.processInfo.isiOSAppOnMac
        #else
        false
        #endif
    }

    var body: some View {
        GeometryReader { geometry in
            if let selection {
                let wide = geometry.size.width >= 730 && !typeSize.isAccessibilitySize
                // Vertical ScrollView proposes an unspecified height. Give the
                // board a square from the *outer* viewport in both layouts.
                let boardSide = min(530, max(0, wide ? geometry.size.width * 0.53 : geometry.size.width - 32))
                ScrollView {
                    let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 24))
                                      : AnyLayout(VStackLayout(alignment: .center, spacing: 16))
                    layout {
                        VStack(spacing: 10) {
                            ChessBoardView(model: selection.board)
                                .frame(width: boardSide, height: boardSide)
                            navigation(selection)
                        }
                        .frame(width: boardSide)

                        details(selection)
                            .frame(maxWidth: wide ? 420 : 530, alignment: .leading)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("ChessUI.study.scroll")
                .modifier(StudyArrowKeys(enabled: usesFocusedArrows, selection: selection,
                                         hasFocus: $arrowTargetFocused))
            }
        }
        .onAppear {
            if selection == nil { selection = AnnotatedGameSelection(game: game, pieceSet: pieceSet) }
        }
        .onChange(of: pieceSet) {
            selection?.board.pieceSet = pieceSet
        }
    }

    private func navigation(_ selection: AnnotatedGameSelection) -> some View {
        HStack(spacing: 12) {
            Button(action: selection.previous) {
                Label("Previous", systemImage: "chevron.left")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .disabled(selection.node.parentID == nil)
            .keyboardShortcut(buttonShortcut(.leftArrow))
            .accessibilityLabel("Previous move")
            .accessibilityIdentifier("ChessUI.study.previous")

            Button(action: selection.next) {
                Label("Next", systemImage: "chevron.right")
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .disabled(selection.node.childIDs.isEmpty)
            .keyboardShortcut(buttonShortcut(.rightArrow))
            .accessibilityLabel("Next move")
            .accessibilityIdentifier("ChessUI.study.next")
        }
        .buttonStyle(.bordered)
    }

    private func buttonShortcut(_ key: KeyEquivalent) -> KeyboardShortcut? {
        // iPadOS may leave the study without a focused view. Keep one route
        // for each arrow, using the buttons until the key target has focus.
        guard keyboardShortcutsEnabled && !arrowTargetFocused else { return nil }
        return KeyboardShortcut(key, modifiers: [])
    }

    private func details(_ selection: AnnotatedGameSelection) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            let title = selection.node.moveRecord?.studyTitle ?? "Starting position"
            Text(title)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("ChessUI.study.current")
            if !selection.annotations.prose.isEmpty {
                Text(selection.annotations.prose)
                    .accessibilityIdentifier("ChessUI.study.comment")
            }
            if !selection.node.nags.isEmpty {
                Text(selection.node.nags.map(\.studyDescription).joined(separator: " · "))
                    .font(.callout)
            }
            if let evaluation = selection.evaluation {
                ChessEvaluationBar(evaluation: evaluation, orientation: .horizontal, whiteSide: .leading)
                    .frame(height: 25)
                    .accessibilityLabel("Recorded evaluation")
            } else if selection.annotations.evaluation?.score == .mate(0) {
                Text("Recorded mate (#0)")
            }
            if let depth = selection.annotations.evaluation?.depth {
                Text("Evaluation depth \(depth)").font(.caption)
            }
            if let time = selection.annotations.clock {
                Text("Clock \(time.description)").font(.callout.monospacedDigit())
            }
            if let time = selection.annotations.elapsedMoveTime {
                Text("Move time \(time.description)").font(.callout.monospacedDigit())
            }
            let markings = selection.annotations.markDescriptions
            if !markings.isEmpty {
                DisclosureGroup("Board markings") {
                    Text(markings.joined(separator: ", "))
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("ChessUI.study.markings")
            }
            if selection.node.childIDs.count > 1 {
                Divider()
                Text("Continuations").font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(selection.continuations) { choice in
                    Button {
                        selection.select(choice.id)
                    } label: {
                        HStack {
                            Text(choice.title)
                            Spacer()
                            Text(choice.isPreferred ? "Continue line" : "Alternative")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 36)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier(choice.identifier)
                }
            }
            if let fork = selection.mainLineFork {
                Button("Return to Main Line") { selection.select(fork) }
                    .accessibilityHint("Return to the main-line position where this variation began.")
                    .accessibilityIdentifier("ChessUI.study.returnToMainLine")
            }
            if !selection.line.isEmpty {
                Divider()
                moveList(selection)
            }
        }
    }

    private func moveList(_ selection: AnnotatedGameSelection) -> some View {
        let line = selection.line
        let records = line.compactMap { node in
            node.moveRecord.map {
                ChessMoveRecord(ply: $0.ply, fullMoveNumber: $0.moveNumber, side: $0.color,
                                move: $0.move, san: $0.san)
            }
        }
        return ChessMoveListView(records: records, selectedPly: selection.node.moveRecord?.ply ?? 0,
                                 title: selection.mainLineFork == nil ? "Main line" : "Variation",
                                 layout: .horizontal, scrollBehavior: .selectedMove) { record in
            if let selected = line.first(where: { $0.moveRecord?.ply == record.ply }) {
                selection.select(selected.id)
            }
        }
        .frame(height: moveListHeight)
    }
}

private struct StudyArrowKeys: ViewModifier {
    let enabled: Bool
    let selection: AnnotatedGameSelection
    @FocusState.Binding var hasFocus: Bool

    func body(content: Content) -> some View {
        if enabled {
            content
                .background(alignment: .topLeading) {
                    // Scope the hidden focus ring to the initial key target.
                    // The study's buttons keep their native focus indicators.
                    Color.clear
                        .frame(width: 1, height: 1)
                        .focusable(true, interactions: .edit)
                        .focused($hasFocus)
                        .focusEffectDisabled()
                        .onAppear { hasFocus = true }
                }
                .onKeyPress(keys: [.leftArrow, .rightArrow], phases: .down) { press in
                    guard hasFocus,
                          press.modifiers.intersection([.shift, .control, .option, .command]).isEmpty else {
                        return .ignored
                    }
                    if press.key == .leftArrow {
                        selection.previous()
                    } else {
                        selection.next()
                    }
                    return .handled
                }
        } else {
            content
        }
    }
}

private extension PGNMoveRecord {
    var studyTitle: String {
        "\(moveNumber)\(color == .white ? "." : "...") \(san)"
    }
}

private extension PGNNumericAnnotationGlyph {
    var studyDescription: String {
        switch rawValue {
        case 1: "Good move (!)"
        case 2: "Mistake (?)"
        case 3: "Brilliant move (!!)"
        case 4: "Blunder (??)"
        case 5: "Interesting move (!?)"
        case 6: "Dubious move (?!)"
        default: description
        }
    }
}

extension PGNAnnotationColor {
    var spokenName: String {
        switch self {
        case .red: "Red"
        case .green: "Green"
        case .blue: "Blue"
        case .yellow: "Yellow"
        }
    }

    var boardStyle: ChessBoardArrowStyle {
        switch self {
        case .red: .init(red: 0.82, green: 0.13, blue: 0.16)
        case .green: .init(red: 0.05, green: 0.52, blue: 0.23)
        case .blue: .init(red: 0.08, green: 0.35, blue: 0.84)
        case .yellow: .init(red: 0.95, green: 0.70, blue: 0.05)
        }
    }
}

private extension PGNAnnotations {
    var markDescriptions: [String] {
        arrows.map { "\($0.color.spokenName) arrow from \($0.from.coordinate) to \($0.to.coordinate)" }
            + squares.map { "\($0.color.spokenName) highlight on \($0.square.coordinate)" }
    }
}
