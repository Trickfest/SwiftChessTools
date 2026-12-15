//
// SwiftChessTools provides reusable chess rules, notation, and SwiftUI board UI.
//
// See NOTICE.md for upstream attribution and license details.
//
// Licensed under the MIT License.
// You may obtain a copy of the License at: https://opensource.org/licenses/MIT
// See the LICENSE file for more information.
//

import SwiftUI

import ChessCore
import ChessUI

struct ContentView: View {
    var body: some View {
        WorkbenchView()
            .frame(minWidth: 820, minHeight: 700)
            .preferredColorScheme(.light)
    }
}

private struct WorkbenchView: View {
    // A partial set also lets us exercise promotion and study rendering on Mac.
    private static let crownQueens = ChessPieceArtwork { piece in
        guard piece.kind == .queen else { return nil }
        return Image(systemName: piece.color == .white ? "crown" : "crown.fill")
    }
    private static let startingPosition = "5k2/1P2bn2/8/8/8/3Q4/3K4/8 w - - 0 1"
    private static let bestArrow = ChessBoardArrow(
        from: "d3",
        to: "d7",
        style: .primarySuggestion,
        label: "Primary suggestion"
    )!
    private static let topThreeArrows = [
        ChessBoardArrow(from: "d3", to: "d7", style: .primarySuggestion, label: "Primary suggestion"),
        ChessBoardArrow(from: "d3", to: "h7", style: .secondarySuggestion, label: "Secondary suggestion"),
        ChessBoardArrow(from: "b7", to: "b8", style: .tertiarySuggestion, label: "Tertiary suggestion"),
    ].compactMap { $0 }

    @State private var showError = false
    @State private var showsStudy = false
    @State private var errorMessage = ""
    @State private var size: CGFloat = 360
    @State private var fen = Self.startingPosition
    @State private var didCopyFEN = false
    @State private var pieceSet = ChessPieceSet.artDecoMonochrome
    @State private var usesCrownQueens = false
    @State private var boardTheme = ChessBoardTheme.artDecoMonochrome
    @State private var coordinateLabelMode = WorkbenchCoordinateLabelMode.inside
    @State private var evaluationSample = WorkbenchEvaluationSample.whiteEdge
    @State private var evaluationPlacement = WorkbenchEvaluationPlacement.leading
    @State private var evaluationWhiteSide = ChessEvaluationBarWhiteSide.bottom
    @State private var evaluationMaximumCentipawns = Double(ChessEvaluationBarDisplayState.defaultMaximumCentipawns)
    @State private var showsEvaluationLabel = true
    @State private var moveListLayout = ChessMoveListLayout.vertical
    @State private var showsMoveListScrollIndicators = false
    @State private var timeline = try! GameTimeline(initialPosition: FENSerializer().position(from: startingPosition))
    @State private var selectedMovePly = 0
    // Explicit claims are app-owned and cannot be reconstructed from moves.
    @State private var claimedDraws: [Int: GameDrawClaim] = [:]
    @FocusState private var isEditingFEN: Bool
    @State private var gameStatusRevision = 0

    @State private var boardModel = ChessBoardModel(
        fen: startingPosition,
        perspective: .white,
        boardTheme: .artDecoMonochrome,
        pieceSet: .artDecoMonochrome
    )

    private var isResetDisabled: Bool {
        boardModel.fen == Self.startingPosition && fen == Self.startingPosition
            && timeline.moveCount == 0 && claimedDraws.isEmpty
    }

    private var evaluationMaximumCentipawnsValue: Int {
        max(1, Int(evaluationMaximumCentipawns.rounded()))
    }

    private var evaluationDisplayState: ChessEvaluationBarDisplayState {
        ChessEvaluationBarDisplayState(
            evaluation: evaluationSample.evaluation,
            maximumCentipawns: evaluationMaximumCentipawnsValue
        )
    }

    private var moveListScrollIndicatorVisibility: ScrollIndicatorVisibility {
        showsMoveListScrollIndicators ? .automatic : .hidden
    }

    var body: some View {
        HStack(spacing: 0) {
            boardPane

            Divider()

            inspectorPane
                .frame(width: 300)
        }
        .chessPieceArtwork(usesCrownQueens ? Self.crownQueens : nil)
        .background {
            LinearGradient(
                colors: [
                    Color(white: 0.97),
                    Color(white: 0.92),
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var boardPane: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Chess Workbench")
                        .font(.title2.weight(.semibold))

                    Text("ChessCore + ChessUI")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Button("Explore an Annotated Game") { showsStudy = true }
                    .accessibilityIdentifier("Workbench.exploreAnnotatedGame")
                    .sheet(isPresented: $showsStudy) { WorkbenchStudyView() }
            }

            Spacer(minLength: 0)

            VStack(spacing: 10) {
                boardStage
                navigationControls
            }
                .frame(maxWidth: .infinity)

            Spacer(minLength: 0)
        }
        .padding(26)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var boardView: some View {
        ChessBoardView(model: boardModel)
            .onMove { attempt in
                handleBoardMove(move: attempt.move, isLegal: attempt.isLegal)
            }
            .simultaneousGesture(TapGesture().onEnded { isEditingFEN = false })
            .overlay(alignment: .topLeading) {
                Text("Coordinate labels \(coordinateLabelMode.displayName)")
                    .foregroundStyle(.clear)
                    .font(.caption2)
                    .frame(width: 1, height: 1)
                    .accessibilityIdentifier("Workbench.coordinateLabelsState")
                    .allowsHitTesting(false)
            }
    }

    private var navigationControls: some View {
        VStack(spacing: 4) {
            ChessMoveNavigationView(
                selectedPly: selectedMovePly,
                moveCount: timeline.moveCount,
                keyboardShortcutsEnabled: !showsStudy && !isEditingFEN && !boardModel.isPromotionPickerPresented,
                onSelectPly: selectPosition
            )
            .buttonStyle(.bordered)
            .tint(.primary)
            .help("Left/Right: previous/next. Command-Left/Right: start/end. Disabled while editing FEN.")
            Text("Position \(selectedMovePly) of \(timeline.moveCount)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("Workbench.timelineState")
            Text("A different move replaces the following moves.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(width: boardCardSide)
    }

    private var boardStage: some View {
        Group {
            switch evaluationPlacement {
            case .leading:
                HStack(alignment: .bottom, spacing: 10) {
                    evaluationBar
                        .frame(width: 24, height: boardCardSide)
                    boardColumn
                }

            case .trailing:
                HStack(alignment: .bottom, spacing: 10) {
                    boardColumn
                    evaluationBar
                        .frame(width: 24, height: boardCardSide)
                }

            case .top:
                VStack(spacing: 10) {
                    evaluationBar
                        .frame(width: boardCardSide, height: 24)
                    boardColumn
                }

            case .bottom:
                VStack(spacing: 10) {
                    boardColumn
                    evaluationBar
                        .frame(width: boardCardSide, height: 24)
                }
            }
        }
    }

    private var boardColumn: some View {
        VStack(spacing: 10) {
            if moveListLayout == .horizontal {
                horizontalMovesStrip
            }

            boardCard
        }
    }

    private var horizontalMovesStrip: some View {
        ChessMoveListView(
            records: timeline.moveRecords,
            selectedPly: selectedMovePly,
            title: nil,
            layout: .horizontal,
            scrollBehavior: .selectedMove,
            scrollIndicatorVisibility: moveListScrollIndicatorVisibility
        ) { record in
            selectPosition(record.ply)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .frame(width: boardCardSide, height: 38)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.white.opacity(0.68))

                Color.clear
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Horizontal move list strip")
                    .accessibilityIdentifier("Workbench.horizontalMoveListStrip")
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.black.opacity(0.12), lineWidth: 1)
        }
    }

    private var boardCard: some View {
        boardView
            .frame(width: size, height: size)
            .padding(14)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color.white.opacity(0.76))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.black.opacity(0.14), lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.08), radius: 14, y: 6)
    }

    private var boardCardSide: CGFloat {
        size + 28
    }

    private var evaluationBar: some View {
        ChessEvaluationBar(
            evaluation: evaluationSample.evaluation,
            orientation: evaluationPlacement.orientation,
            whiteSide: evaluationWhiteSide,
            maximumCentipawns: evaluationMaximumCentipawnsValue,
            showsLabel: showsEvaluationLabel
        )
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("Workbench.evaluationBar")
        .accessibilityLabel("Workbench evaluation")
        .accessibilityValue(evaluationDisplayState.accessibilityValue)
    }

    private var inspectorPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                inspectorHeader
                actionSection
                positionSection
                statusSection
                if moveListLayout == .vertical {
                    movesSection
                }
                displaySection
                evaluationSection
            }
            .padding(18)
        }
        .background(.ultraThinMaterial)
    }

    private var inspectorHeader: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Workbench")
                .font(.headline)
            Text("Manual controls")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusSection: some View {
        WorkbenchSection("Status") {
            ChessGameStatusView(
                status: boardModel.game.status,
                turn: boardModel.turn
            ) { claim in
                claimDraw(claim)
            }
            .id(gameStatusRevision)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier("Workbench.gameStatus")
        }
    }

    private var actionSection: some View {
        WorkbenchSection("Actions") {
            VStack(spacing: 9) {
                Button {
                    boardModel.togglePromotionPicker()
                } label: {
                    Label(
                        boardModel.isPromotionPickerPresented ? "Hide Promotion" : "Show Promotion",
                        systemImage: boardModel.isPromotionPickerPresented ? "chevron.down.square" : "chevron.up.square"
                    )
                }
                .buttonStyle(WorkbenchButtonStyle(isProminent: boardModel.isPromotionPickerPresented))
                .accessibilityIdentifier("Workbench.showPromotion")

                Button {
                    boardModel.hint("d3", for: 1)
                } label: {
                    Label("Show d3 Marker", systemImage: "scope")
                }
                .buttonStyle(WorkbenchButtonStyle())
                .accessibilityIdentifier("Workbench.showD3Marker")
                .accessibilityValue(
                    boardModel.hintedSquares.contains(BoardSquare(row: 2, column: 3))
                        ? "Shown"
                        : "Hidden"
                )

                Button {
                    withAnimation {
                        boardModel.arrows = [Self.bestArrow]
                    }
                } label: {
                    Label("Show Best Arrow", systemImage: "arrow.up.right")
                }
                .buttonStyle(WorkbenchButtonStyle(isProminent: boardModel.arrows.count == 1))
                .accessibilityIdentifier("Workbench.showBestArrow")

                Button {
                    withAnimation {
                        boardModel.arrows = Self.topThreeArrows
                    }
                } label: {
                    Label("Show Top Three", systemImage: "list.number")
                }
                .buttonStyle(WorkbenchButtonStyle(isProminent: boardModel.arrows.count > 1))
                .accessibilityIdentifier("Workbench.showTopThreeArrows")

                Button {
                    withAnimation {
                        boardModel.clearArrows()
                    }
                } label: {
                    Label("Clear Arrows", systemImage: "xmark.circle")
                }
                .disabled(boardModel.arrows.isEmpty)
                .buttonStyle(WorkbenchButtonStyle())
                .accessibilityIdentifier("Workbench.clearArrows")

                Button {
                    updatePosition(with: Self.startingPosition)
                } label: {
                    Label("Reset Position", systemImage: "arrow.counterclockwise")
                }
                .disabled(isResetDisabled)
                .buttonStyle(WorkbenchButtonStyle())
                .accessibilityIdentifier("Workbench.resetPosition")

                Button {
                    copyFENToPasteboard()
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: didCopyFEN ? "checkmark" : "doc.on.doc")
                            .frame(width: 16, height: 16)

                        ZStack(alignment: .leading) {
                            Text("Copy FEN")
                                .opacity(didCopyFEN ? 0 : 1)

                            Text("Copied FEN")
                                .opacity(didCopyFEN ? 1 : 0)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(didCopyFEN ? "Copied FEN" : "Copy FEN")
                }
                .buttonStyle(WorkbenchButtonStyle())
                .accessibilityIdentifier("Workbench.copyFEN")
            }
        }
    }

    private var positionSection: some View {
        WorkbenchSection("Position") {
            VStack(alignment: .leading, spacing: 8) {
                TextEditor(text: Binding(get: { fen }, set: { newValue in
                    fen = newValue
                    updatePosition(with: newValue, keepFENFocus: true)
                }))
                    .focused($isEditingFEN)
                    .font(.system(.callout, design: .monospaced))
                    .frame(minHeight: 92)
                    .padding(7)
                    .scrollContentBackground(.hidden)
                    .background {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.white.opacity(0.7))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.black.opacity(showError ? 0.36 : 0.14), lineWidth: 1)
                    }
                    .accessibilityLabel("FEN")
                    .accessibilityIdentifier("Workbench.fenEditor")

                Text(showError ? errorMessage : "FEN accepted")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("Workbench.fenStatus")
            }
        }
    }

    private var displaySection: some View {
        WorkbenchSection("Display") {
            VStack(alignment: .leading, spacing: 10) {
                displayPickerRow("Pieces") {
                    WorkbenchMenuPicker(
                        title: "Pieces",
                        options: ChessPieceSet.availableSets,
                        selection: $pieceSet,
                        displayName: { $0.displayName },
                        accessibilityIdentifier: "Workbench.pieceSetPicker"
                    )
                    .frame(width: 200, height: 24)
                    .onChange(of: pieceSet) { _, newValue in
                        boardModel.pieceSet = newValue
                    }
                    .accessibilityValue(pieceSet.displayName)
                }

                Toggle("Custom queen symbols", isOn: $usesCrownQueens)
                    .accessibilityIdentifier("Workbench.customQueens")

                HStack {
                    Text("Piece size")
                    Spacer()
                    Text("\(Int((boardModel.effectiveRenderingScale(for: pieceSet) * 100).rounded()))%")
                        .monospacedDigit()
                        .accessibilityIdentifier("Workbench.pieceSizeValue")
                    Button("Default") {
                        boardModel.pieceRenderingScaleOverrides[pieceSet] = nil
                    }
                    .disabled(boardModel.pieceRenderingScaleOverrides[pieceSet] == nil)
                    .accessibilityIdentifier("Workbench.resetPieceSize")
                }
                .font(.callout)

                Slider(
                    value: Binding(
                        get: { boardModel.effectiveRenderingScale(for: pieceSet) },
                        set: { boardModel.pieceRenderingScaleOverrides[pieceSet] = $0 }
                    ),
                    in: ChessBoardModel.pieceRenderingScaleRange,
                    step: 0.01
                )
                .accessibilityLabel("Piece size")
                .accessibilityIdentifier("Workbench.pieceSizeSlider")

                displayPickerRow("Board") {
                    WorkbenchMenuPicker(
                        title: "Board",
                        options: ChessBoardTheme.availableThemes,
                        selection: $boardTheme,
                        displayName: { $0.displayName },
                        accessibilityIdentifier: "Workbench.boardThemePicker"
                    )
                    .frame(width: 200, height: 24)
                    .onChange(of: boardTheme) { _, newValue in
                        boardModel.boardTheme = newValue
                    }
                    .accessibilityValue(boardTheme.displayName)
                }

                displayPickerRow("Moves") {
                    WorkbenchMenuPicker(
                        title: "Move list",
                        options: ChessMoveListLayout.allCases,
                        selection: $moveListLayout,
                        displayName: { $0.workbenchDisplayName },
                        accessibilityIdentifier: "Workbench.moveListLayoutPicker"
                    )
                    .frame(width: 200, height: 24)
                    .accessibilityValue(moveListLayout.workbenchDisplayName)
                }

                Toggle("Scroll bars", isOn: $showsMoveListScrollIndicators)
                    .toggleStyle(.checkbox)
                    .accessibilityIdentifier("Workbench.moveListScrollBarsToggle")
                    .accessibilityValue(showsMoveListScrollIndicators ? "On" : "Off")

                displayPickerRow("Coords") {
                    WorkbenchMenuPicker(
                        title: "Coordinate labels",
                        options: WorkbenchCoordinateLabelMode.allCases,
                        selection: $coordinateLabelMode,
                        displayName: { $0.displayName },
                        accessibilityIdentifier: "Workbench.coordinateLabelModePicker"
                    )
                    .frame(width: 200, height: 24)
                    .onChange(of: coordinateLabelMode) { _, newValue in
                        applyCoordinateLabelMode(newValue)
                    }
                    .accessibilityValue(coordinateLabelMode.displayName)
                }

                HStack {
                    Text("Board size")
                    Spacer()
                    Text("\(Int(size))")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("Workbench.boardSizeValue")
                }
                .font(.callout)

                Slider(value: $size, in: 220...420, step: 10)
            }
        }
    }

    private var movesSection: some View {
        WorkbenchSection("Moves") {
            ChessMoveListView(
                records: timeline.moveRecords,
                selectedPly: selectedMovePly,
                title: nil,
                layout: .vertical,
                scrollBehavior: .selectedMove,
                scrollIndicatorVisibility: moveListScrollIndicatorVisibility
            ) { record in
                selectPosition(record.ply)
            }
            .frame(height: 150)
        }
    }

    private var evaluationSection: some View {
        WorkbenchSection("Evaluation") {
            VStack(alignment: .leading, spacing: 10) {
                displayPickerRow("Value") {
                    WorkbenchMenuPicker(
                        title: "Evaluation",
                        options: WorkbenchEvaluationSample.allCases,
                        selection: $evaluationSample,
                        displayName: { $0.displayName },
                        accessibilityIdentifier: "Workbench.evaluationSamplePicker"
                    )
                    .frame(width: 200, height: 24)
                    .accessibilityValue(evaluationSample.displayName)
                }

                displayPickerRow("Place") {
                    WorkbenchMenuPicker(
                        title: "Evaluation placement",
                        options: WorkbenchEvaluationPlacement.allCases,
                        selection: $evaluationPlacement,
                        displayName: { $0.displayName },
                        accessibilityIdentifier: "Workbench.evaluationPlacementPicker"
                    )
                    .frame(width: 200, height: 24)
                    .onChange(of: evaluationPlacement) { _, newValue in
                        if !evaluationWhiteSide.isCompatible(with: newValue.orientation) {
                            evaluationWhiteSide = newValue.defaultWhiteSide
                        }
                    }
                    .accessibilityValue(evaluationPlacement.displayName)
                }

                displayPickerRow("White") {
                    WorkbenchMenuPicker(
                        title: "White side",
                        options: evaluationPlacement.compatibleWhiteSides,
                        selection: $evaluationWhiteSide,
                        displayName: { $0.displayName },
                        accessibilityIdentifier: "Workbench.evaluationWhiteSidePicker"
                    )
                    .frame(width: 200, height: 24)
                    .accessibilityValue(evaluationWhiteSide.displayName)
                }

                Toggle("Show label", isOn: $showsEvaluationLabel)
                    .toggleStyle(.checkbox)
                    .accessibilityIdentifier("Workbench.evaluationLabelToggle")

                HStack {
                    Text("Max cp")
                    Spacer()
                    Text("\(evaluationMaximumCentipawnsValue)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("Workbench.evaluationScaleValue")
                }
                .font(.callout)

                Slider(value: $evaluationMaximumCentipawns, in: 200...1_200, step: 100)
                    .accessibilityIdentifier("Workbench.evaluationScaleSlider")

                Text(evaluationDisplayState.accessibilityValue)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("Workbench.evaluationStatus")
            }
        }
    }

    private func displayPickerRow<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .frame(width: 44, alignment: .leading)

            Spacer(minLength: 0)

            content()
        }
        .font(.callout)
    }

    private func updatePosition(with newValue: String, keepFENFocus: Bool = false) {
        do {
            let root = try FENSerializer().position(from: newValue)
            let newTimeline = try GameTimeline(initialPosition: root)
            let game = try newTimeline.game(atPly: 0)
            timeline = newTimeline
            claimedDraws = [:]
            display(game, at: 0, keepFENFocus: keepFENFocus)
        } catch {
            showError = true
            errorMessage = error.localizedDescription
        }
    }

    private func applyCoordinateLabelMode(_ mode: WorkbenchCoordinateLabelMode) {
        switch mode {
        case .inside:
            boardModel.showsCoordinateLabels = true
            boardModel.coordinateLabelPlacement = .inside
        case .outside:
            boardModel.showsCoordinateLabels = true
            boardModel.coordinateLabelPlacement = .outside
        case .hidden:
            boardModel.showsCoordinateLabels = false
        }
    }

    private func handleBoardMove(move: Move, isLegal: Bool) {
        guard isLegal, boardModel.game.status.outcome == nil else {
            return
        }

        do {
            var updated = timeline
            let replacesFuture = selectedMovePly < timeline.moveCount && timeline.moves[selectedMovePly] != move
            if selectedMovePly == timeline.moveCount {
                try updated.append(move)
            } else if replacesFuture {
                try updated.replaceContinuation(afterPly: selectedMovePly, with: [move])
            }
            let nextPly = selectedMovePly + 1
            let game = try updated.game(atPly: nextPly)
            if !replacesFuture, let claim = claimedDraws[nextPly] {
                try game.claimDraw(claim)
            }
            timeline = updated
            if replacesFuture {
                claimedDraws = claimedDraws.filter { $0.key <= selectedMovePly }
            }
            display(game, at: nextPly, animatedMove: move)
        } catch {
            showError = true
            errorMessage = error.localizedDescription
            return
        }
    }

    private func claimDraw(_ claim: GameDrawClaim) {
        do {
            try boardModel.game.claimDraw(claim)
            claimedDraws[selectedMovePly] = claim
            showError = false
            errorMessage = ""
            gameStatusRevision += 1
        } catch {
            showError = true
            errorMessage = error.localizedDescription
        }
    }

    private func selectPosition(_ ply: Int) {
        do {
            let game = try timeline.game(atPly: ply)
            if let claim = claimedDraws[ply] { try game.claimDraw(claim) }
            display(game, at: ply)
        } catch {
            showError = true
            errorMessage = error.localizedDescription
        }
    }

    private func display(_ game: Game, at ply: Int, animatedMove: Move? = nil, keepFENFocus: Bool = false) {
        boardModel.setGame(game)
        if let animatedMove {
            boardModel.setFEN(boardModel.fen, animatedMove: animatedMove)
        }
        boardModel.clearArrows()
        boardModel.clearHint()
        selectedMovePly = ply
        fen = boardModel.fen
        showError = false
        errorMessage = ""
        gameStatusRevision += 1
        if !keepFENFocus { isEditingFEN = false }
    }

    private func copyFENToPasteboard() {
        let currentFEN = FENSerializer().fen(from: boardModel.game.position)
        guard WorkbenchPasteboard.copy(currentFEN) else { return }

        didCopyFEN = true
        Task {
            try? await Task.sleep(for: .seconds(1.4))
            didCopyFEN = false
        }
    }
}

private extension ChessMoveListLayout {
    var workbenchDisplayName: String {
        switch self {
        case .vertical:
            "Vertical"
        case .horizontal:
            "Horizontal"
        }
    }
}

private enum WorkbenchCoordinateLabelMode: String, CaseIterable, Hashable {
    case inside
    case outside
    case hidden

    var displayName: String {
        switch self {
        case .inside:
            "Inside"
        case .outside:
            "Outside"
        case .hidden:
            "Hidden"
        }
    }
}

private enum WorkbenchEvaluationSample: String, CaseIterable, Identifiable {
    case unavailable
    case equal
    case whiteEdge
    case blackEdge
    case whiteWinning
    case blackWinning
    case whiteMate
    case blackMate

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .unavailable:
            "Unavailable"
        case .equal:
            "Equal"
        case .whiteEdge:
            "White +0.9"
        case .blackEdge:
            "Black -1.4"
        case .whiteWinning:
            "White +6.2"
        case .blackWinning:
            "Black -6.2"
        case .whiteMate:
            "White mate in 3"
        case .blackMate:
            "Black mate in 2"
        }
    }

    var evaluation: ChessEvaluation {
        switch self {
        case .unavailable:
            .unavailable
        case .equal:
            .centipawns(0)
        case .whiteEdge:
            .centipawns(85)
        case .blackEdge:
            .centipawns(-135)
        case .whiteWinning:
            .centipawns(620)
        case .blackWinning:
            .centipawns(-620)
        case .whiteMate:
            .mate(moves: 3, side: .white)
        case .blackMate:
            .mate(moves: 2, side: .black)
        }
    }
}

private enum WorkbenchEvaluationPlacement: String, CaseIterable, Identifiable {
    case leading
    case trailing
    case top
    case bottom

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .leading:
            "Left"
        case .trailing:
            "Right"
        case .top:
            "Top"
        case .bottom:
            "Bottom"
        }
    }

    var orientation: ChessEvaluationBarOrientation {
        switch self {
        case .leading, .trailing:
            .vertical
        case .top, .bottom:
            .horizontal
        }
    }

    var compatibleWhiteSides: [ChessEvaluationBarWhiteSide] {
        switch orientation {
        case .vertical:
            [.bottom, .top]
        case .horizontal:
            [.leading, .trailing]
        }
    }

    var defaultWhiteSide: ChessEvaluationBarWhiteSide {
        ChessEvaluationBarWhiteSide.defaultSide(for: orientation)
    }
}

private struct WorkbenchMenuPicker<Option: Hashable>: View {
    let title: String
    let options: [Option]
    @Binding var selection: Option
    let displayName: (Option) -> String
    let accessibilityIdentifier: String
    var width: CGFloat = 200

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    selection = option
                } label: {
                    HStack {
                        if option == selection {
                            Image(systemName: "checkmark")
                        }

                        Text(displayName(option))
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(displayName(selection))
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 8)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 9)
            .frame(width: width, height: 24)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.white.opacity(0.56))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 6)
                    .stroke(Color.black.opacity(0.10), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 6))
            .accessibilityElement(children: .ignore)
            .accessibilityIdentifier(accessibilityIdentifier)
            .accessibilityLabel(title)
            .accessibilityValue(displayName(selection))
        }
        .buttonStyle(.plain)
    }
}

private struct WorkbenchSection<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            content
        }
        .padding(13)
        .background {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.white.opacity(0.58))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.black.opacity(0.10), lineWidth: 1)
        }
    }
}

private struct WorkbenchButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    var isProminent = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(isProminent ? .semibold : .medium))
            .foregroundStyle(foregroundColor)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 38)
            .padding(.horizontal, 12)
            .background {
                RoundedRectangle(cornerRadius: 8)
                    .fill(backgroundColor(isPressed: configuration.isPressed))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(borderColor, lineWidth: 1)
            }
            .opacity(isEnabled ? 1 : 0.55)
    }

    private var foregroundColor: Color {
        if !isEnabled {
            return Color.black.opacity(0.38)
        }

        return isProminent ? .white : Color.black.opacity(0.82)
    }

    private var borderColor: Color {
        if !isEnabled {
            return Color.black.opacity(0.12)
        }

        return isProminent ? Color.black.opacity(0.72) : Color.black.opacity(0.16)
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        if !isEnabled {
            return Color.white.opacity(0.36)
        }

        if isProminent {
            return Color.black.opacity(isPressed ? 0.72 : 0.86)
        }

        return Color.white.opacity(isPressed ? 0.54 : 0.82)
    }
}

#Preview {
    ContentView()
}
