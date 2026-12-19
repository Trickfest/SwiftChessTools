# SwiftChessTools

[![Swift versions](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FTrickfest%2FSwiftChessTools%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/Trickfest/SwiftChessTools) [![Supported platforms](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FTrickfest%2FSwiftChessTools%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/Trickfest/SwiftChessTools)

SwiftChessTools is an independent Swift package for reusable chess rules,
notation, and SwiftUI board UI that can support multiple future apps.

- `ChessCore`: core chess model, rules, and notation code.
- `ChessUI`: reusable SwiftUI chessboard UI built on `ChessCore`.
- `ChessUCI`: typed formatting and parsing helpers for UCI engine text, built
  on `ChessCore`.

## Reference App

For a complete example of these products in a realistic iOS chess app, see
[SwiftChessDemo](https://github.com/Trickfest/SwiftChessDemo). The demo combines
`ChessCore`, `ChessUI`, and `ChessUCI` with the separate
[StockfishEmbedded](https://github.com/Trickfest/StockfishEmbedded) and
[ArasanEmbedded](https://github.com/Trickfest/ArasanEmbedded) engine wrappers to
show app-owned game state, legal move handling, engine replies, evaluation
display, move suggestions, move history, status feedback, and runtime board
preferences. Its [custom artwork examples](https://github.com/Trickfest/SwiftChessDemo#custom-piece-artwork)
show how to replace all twelve piece images or just the knights.

`SwiftChessTools` remains engine-independent and MIT licensed. Apps that choose
to link engine wrappers must account for their separate licenses, including
Stockfish's GPL-3.0 requirements.

## Requirements

SwiftChessTools requires Swift tools 6.2 or newer. The package currently
supports these deployment targets:

- iOS/iPadOS 26+
- macOS 26+

`ChessUI` is SwiftUI-based and intended for Apple-platform apps. tvOS, watchOS,
Linux, Android, and WebAssembly are not currently supported targets.

The package is listed on [Swift Package Index](https://swiftpackageindex.com/Trickfest/SwiftChessTools).
All three library products are integrated and built from source; this repository
does not publish binary targets or binary release assets.

## Installation

Add SwiftChessTools to your app or package with Xcode's package dependency UI,
or declare it directly in `Package.swift`:

```swift
dependencies: [
    .package(
        url: "https://github.com/Trickfest/SwiftChessTools.git",
        from: "1.8.0"
    ),
]
```

Then depend on the product or products your target needs:

```swift
targets: [
    .target(
        name: "YourApp",
        dependencies: [
            .product(name: "ChessCore", package: "SwiftChessTools"),
            .product(name: "ChessUI", package: "SwiftChessTools"),
            .product(name: "ChessUCI", package: "SwiftChessTools"),
        ]
    ),
]
```

For local development in a sibling checkout, use a path dependency instead:

```swift
.package(path: "../SwiftChessTools")
```

## Package Products

```swift
.product(name: "ChessCore", package: "SwiftChessTools")
.product(name: "ChessUI", package: "SwiftChessTools")
.product(name: "ChessUCI", package: "SwiftChessTools")
```

## ChessCore Quick Start

`GameTimeline` provides linear history, cached SAN records, and game
reconstruction at a selected ply. See the tutorial's
[linear timeline example](Docs/ChessCoreTutorial.md#linear-timelines).

Use `ChessCore` when you need rules, positions, legal moves, and notation
without any SwiftUI dependency:

```swift
import ChessCore

let fenSerializer = FENSerializer()
let game = Game()

try game.applyLegal(move: "e2e4")

let updatedFEN = fenSerializer.fen(from: game.position)
let legalReplies = game.legalMoves.map(\.description)
```

FEN, SAN, and coordinate-move parsing APIs are throwing entry points:

```swift
do {
    let position = try FENSerializer().position(from: Position.standardStartingFEN)
    let coordinateGame = Game(position: position)
    let sanGame = Game(position: position)
    let coordinateMove = try Move(string: "g1f3")
    let sanMove = try SANSerializer().move(for: "e4", in: sanGame)
    try coordinateGame.applyLegal(move: coordinateMove)
    try sanGame.applyLegal(move: sanMove)
} catch let error as FENParsingError {
    // Handle malformed FEN.
} catch let error as SANParsingError {
    // Handle SAN that does not identify exactly one legal move.
} catch let error as MoveParsingError {
    // Handle malformed coordinate notation.
} catch let error as GameApplyError {
    // Handle a coordinate move that is well-formed but illegal.
} catch {
    // Handle any other error.
}
```

When accepting external FEN, use strict semantic validation or inspect a
non-throwing validation result:

```swift
let position = try FENSerializer().validatedPosition(from: Position.standardStartingFEN)
let validation = FENSerializer().validationResult(for: Position.standardStartingFEN)
```

Strict validation checks the documented structural position constraints; it is
not a proof that every position is reachable from the standard starting
position. In particular, the current 1.x validation issue model does not report
all historically impossible material counts. FEN en-passant targets record the
preceding two-square pawn move even when no capture is currently available.

### PGN Import And Export

`PGNSerializer` parses Portable Game Notation in `ChessCore`. It lexes PGN
syntax first, then semantically replays SAN through `Game` and `SANSerializer`
so parsed move records contain concrete, validated `Move` values.

```swift
let pgnText = """
    [Event "Example"]
    [Site "?"]
    [Date "????.??.??"]
    [Round "?"]
    [White "White"]
    [Black "Black"]
    [Result "1-0"]

    1. e4 e5 2. Bc4 Nc6 3. Qh5 Nf6 4. Qxf7# 1-0
    """

let pgnGame = try PGNSerializer().game(from: pgnText)
let moves = pgnGame.mainlineMoves
let finalFEN = FENSerializer().fen(from: pgnGame.finalPosition)
let exported = try PGNSerializer().pgn(from: pgnGame)
```

Use `games(from:)` for PGN database text containing multiple games. Both the
mainline and annotated readers [validate FEN starting positions](Docs/PGN.md#setup-positions)
before replaying moves. This also applies to games with no moves.

Move records preserve numeric annotation glyphs and comments, including
Lichess clock and evaluation comments. For games with alternatives, use
`PGNSerializer().annotatedGame(from:)` to load the move tree and
`ChessAnnotatedGameView(game:)` to browse it. ChessWorkbench and
SwiftChessDemo 1.11.0 both include the **Explore an Annotated Game** example.

`PGNGame.finalStatus` reports the replayed final status. PGN import and export
reject result markers that contradict terminal statuses ChessCore can prove,
while still accepting external decisive or drawn results for ongoing positions.

For a ChessCore-only walkthrough, see
[Docs/ChessCoreTutorial.md](Docs/ChessCoreTutorial.md). For terminology, see
[Docs/ChessCoreGlossary.md](Docs/ChessCoreGlossary.md). For a runnable
ChessCore-only command-line example, see
[Examples/ChessCoreRecipes](Examples/ChessCoreRecipes).

## ChessUCI Quick Start

Use `ChessUCI` when you need to format text sent to a UCI-compatible engine or
parse text emitted by one, without putting engine-process management, Stockfish
dependencies, or UI code inside your reusable chess layer:

```swift
import ChessCore
import ChessUCI

let commands: [UCICommand] = [
    .uci,
    .newGame,
    .isReady,
    .position(.fen(Position.standardStartingFEN)),
    .go(.depth(12)),
]

let textToSend = commands.map(\.string)

let parser = UCIParser()

switch parser.parse("info depth 14 multipv 1 score cp 85 pv e2e4 e7e5") {
case .id(let id):
    print(id.kind, id.value)

case .option(let option):
    print(option.name, option.type)

case .uciOK, .readyOK:
    print("engine state marker")

case .copyProtection(let status):
    print(status)

case .registration(let status):
    print(status)

case .info(let info):
    let whiteScore = info.whiteRelativeScore(sideToMove: .white)
    let line = info.principalVariation.map(\.description)
    print(whiteScore as Any, line)

case .bestMove(let bestMove):
    print(bestMove.move as Any)

case .unknown:
    break
}
```

The array illustrates command formatting, not a batch-send operation. In a real
engine session, send `uci` and wait for `uciok`; after `ucinewgame`, send
`isready` and wait for `readyok` before sending `position` and `go`.
Free-form command names, values, and raw commands must be trusted single-line
text. Validate external input before handing it to an engine transport.

UCI centipawn and mate scores are reported from the side-to-move perspective
for the searched position. Use `whiteRelativeScore(sideToMove:)` before handing
the value to `ChessUI`, whose evaluation bar expects White-positive scores.

For a fuller walkthrough of command formatting, engine identification, option
declarations, readiness/status markers, best moves, ponder moves, `info` lines,
MultiPV metadata, principal variations, score bounds, mate scores, malformed
output, and scope boundaries, see
[Docs/ChessUCITutorial.md](Docs/ChessUCITutorial.md).

## ChessUI Quick Start

Use `ChessUI` when you want a reusable SwiftUI board. The view reports moves;
your app decides whether to apply them, update state, ask an engine for a
reply, or reject the move.

For a fuller walkthrough of model ownership, move handling, promotion,
perspective, highlighting, app-supplied arrows, read-only boards, pickers,
evaluation bars, move lists, status display, accessibility, and scope
boundaries, see
[Docs/ChessUITutorial.md](Docs/ChessUITutorial.md).

![ChessBoardView rendering a starting chess position](Docs/Images/chessboard-starting-position.png)

```swift
import SwiftUI
import ChessCore
import ChessUI

private let startingFEN =
    "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"

struct BoardDemoView: View {
    @State private var model = ChessBoardModel(
        fen: startingFEN,
        boardTheme: .artDecoMonochrome,
        pieceSet: .sashiteMerida
    )

    var body: some View {
        @Bindable var editableModel = model

        VStack {
            Picker("Pieces", selection: $editableModel.pieceSet) {
                ForEach(ChessPieceSet.availableSets) { pieceSet in
                    Text(pieceSet.displayName).tag(pieceSet)
                }
            }

            Picker("Board", selection: $editableModel.boardTheme) {
                ForEach(ChessBoardTheme.availableThemes) { boardTheme in
                    Text(boardTheme.displayName).tag(boardTheme)
                }
            }

            ChessBoardView(model: model)
                .onMove { attempt in
                    guard attempt.isLegal else { return }

                    model.game.apply(move: attempt.move)

                    let fen = FENSerializer().fen(from: model.game.position)
                    model.setFEN(fen, animatedMove: attempt.move)
                }
                .frame(width: 320, height: 320)
        }
    }
}
```

`Examples/ChessWorkbench` is the runnable integration example for these APIs.
`ChessBoardModel.setFEN(_:animatedMove:)` returns `false` and records
`fenError` when a FEN update fails, leaving the current board unchanged. When
the incoming FEN represents `model.game.position`, `setFEN` keeps that `Game`
instance so move history, repetition state, and draw claims are not discarded;
a genuinely different position starts a new game state.
ChessUI includes runtime registries for bundled piece sets and board themes.
Use `ChessPieceSet.availableSets` and `ChessBoardTheme.availableThemes` to build
pickers for the options bundled by the current package version.
Rank and file coordinate labels are shown inside the board by default, which
preserves the appearance used by earlier SwiftChessTools releases. Opt into
external labels when an app benefits from a separate dark coordinate surround:

```swift
let model = ChessBoardModel(
    fen: initialFEN,
    coordinateLabelPlacement: .outside
)
```

External labels place ranks in a dark gutter to the left and files in a dark
gutter below the board, leaving the top and right edges flush. The playable 8×8
surface shrinks so the complete board and label gutters remain within the same
`ChessBoardView` frame. White and Black perspectives reverse the labels with
the board. The board waits for its measured outside-label layout before drawing
its contents, preventing an initial shift; last-move highlights stay aligned
with the playable squares. Set `ChessBoardModel.showsCoordinateLabels` to `false` for
diagrams, training modes, or app surfaces that provide their own coordinates;
hidden labels reserve no gutter regardless of the selected placement.
Use `ChessBoardModel.arrows` for display-only board annotations such as
engine suggestions or study arrows:

```swift
model.arrows = [
    ChessBoardArrow(from: "e2", to: "e4", style: .primarySuggestion),
    ChessBoardArrow(from: "d2", to: "d4", style: .secondarySuggestion),
].compactMap { $0 }
```

ChessUI renders those arrows, but it does not analyze the position, rank move
lines, or talk to an engine.
Use `ChessBoardModel.interactionMode` to choose whether the board is read-only,
reports only legal moves, reports illegal attempts, or acts as a free setup
surface where either side's pieces can be dragged.
Board squares include VoiceOver-oriented labels, hints, and accessibility
actions for selecting a source square, hearing legal destinations, and
activating a destination. Those actions still report `ChessBoardMoveAttempt`
values; the app remains responsible for applying or rejecting moves. After a
source is selected, tapping or activating a different movable piece of the same
color reselects that piece without reporting a move attempt.

### Evaluation Bar

`ChessEvaluationBar` is a standalone SwiftUI view for app-provided evaluation
data. It is not tied to `ChessBoardView`; place it next to a board, above or
below a board, or in a separate layout region.

```swift
ChessEvaluationBar(
    evaluation: .centipawns(85),
    orientation: .vertical,
    whiteSide: .bottom,
    maximumCentipawns: 800
)
.frame(width: 28, height: 320)
```

Centipawn values are White-positive: `+100` means White is ahead by about one
pawn, `-100` means Black is ahead by about one pawn, and `0` is equal. Forced
mate values use the side that is delivering mate:

```swift
ChessEvaluationBar(evaluation: .mate(moves: 3, side: .white))
```

Apps that consume UCI engines such as Stockfish should parse and normalize
engine output before passing values into ChessUI. `ChessUCI` can format UCI
input, parse UCI output, and normalize scores to White-positive values; ChessUI
only renders the current value and does not start an engine, run analysis,
choose moves, or interpret search output.

### Game Status

`ChessGameStatusView` renders caller-supplied `GameStatus` values from
`ChessCore` as compact app-friendly text. It does not own `Game`, compute
rules, apply moves, or decide app-specific endings such as resignation or
timeout.

```swift
ChessGameStatusView(
    status: game.status,
    turn: game.position.state.turn
) { claim in
    try? game.claimDraw(claim)
}
```

When `GameStatus.ongoing(drawClaims:)` contains claimable draw rules, the view
can render claim buttons and call back with `GameDrawClaim` values. Omit the
callback to show status text only.

### Move List

`ChessMoveListView` renders caller-supplied move records as a compact SAN move
list. Build the records from `ChessCore` moves so SAN is captured in the
correct pre-move position:

```swift
let startingPosition = try FENSerializer().position(from: startingFEN)
let records = try ChessMoveRecordBuilder().records(
    initialPosition: startingPosition,
    moves: game.moveHistory
)

ChessMoveListView(records: records, selectedPly: selectedPly) { record in
    selectedPly = record.ply
}
.frame(height: 160)
```

With a selection callback, each move's padded label is tappable, including
unselected labels in either layout.

The default layout is vertical: full moves render as rows, with White and Black
shown on the same row. Give vertical lists a fixed height in the surrounding
layout. The aligned number column grows for longer move numbers and larger text,
keeping each number and its period together. Populated vertical lists grow
downward, then scroll inside that viewport and follow the newest move as records
are appended.

Use horizontal layout for a compact left-to-right move strip:

```swift
ChessMoveListView(
    records: records,
    selectedPly: selectedPly,
    layout: .horizontal,
    scrollIndicatorVisibility: .hidden
) { record in
    selectedPly = record.ply
}
.frame(height: 48)
```

Horizontal lists grow from the leading edge, then scroll horizontally once the
move strip exceeds its viewport.

Scroll indicators are consumer-controlled. The default is `.automatic`, which
uses the platform-standard behavior. Pass `.hidden` to keep the move list
scrollable without showing vertical or horizontal indicators:

```swift
ChessMoveListView(
    records: records,
    scrollIndicatorVisibility: .hidden
)
```

The move list is intentionally not a full PGN viewer. It does not render tag
pairs, comments, NAGs, variations, or game results (yet). Apps that need PGN
records should parse them with `ChessCore` and pass the move records they want
to display into ChessUI.

### Move Navigation

The timeline and navigation APIs are available in SwiftChessTools 1.4.0 and
later. SwiftChessDemo 1.6.0 demonstrates their live-game integration.

`ChessMoveNavigationView` adds start, previous, next, and line-end controls.
The caller supplies selection and decides whether to accept each requested
destination:

```swift
ChessMoveNavigationView(
    selectedPly: selectedPly,
    moveCount: timeline.moveCount
) { requestedPly in
    selectedPly = requestedPly
}
.buttonStyle(.bordered)
.tint(.blue)
.frame(maxWidth: 340)
```

Ply zero is the initial position. Invalid input or a reached boundary disables
the corresponding actions. The control does not modify a board, move list,
timeline, or engine. Keyboard shortcuts are off by default; see the
[navigation tutorial](Docs/ChessUITutorial.md#move-navigation)
for keyboard ownership, accessibility, and styling.

For history browsing, pass `scrollBehavior: .selectedMove` to
`ChessMoveListView`. It keeps the selected move visible as the line grows;
omitting the option retains existing newest-move scrolling. Ply zero reveals
the beginning; nil or unavailable selections do not request an automatic scroll.
Use `boardModel.setGame(try timeline.game(atPly: selectedPly))` to display a
complete independent game, not just its FEN. This preserves repetition and move
history, updates the last-move highlight, and clears stale gestures/promotion
without resetting board preferences. See the tutorial for synchronization.

[SwiftChessDemo](https://github.com/Trickfest/SwiftChessDemo)
uses these APIs for read-only history in both human-vs-engine and
engine-vs-engine games. It keeps a separate live game for engine requests,
claims, and outcomes; browsing never changes that authority. ChessWorkbench
shows editable-line behavior instead. See the
[live-game browsing example](Docs/ChessUITutorial.md#browsing-while-a-live-game-continues)
for the distinction.

### Built-in Piece Sets

Select the ivory and ebony [Classic Staunton pieces](Tests/ChessUITests/SnapshotReferences/piece-set-classicStaunton.png)
with `model.pieceSet = .classicStaunton`. ChessUI bundles all twelve images.
Use `ChessPieceSet.availableSets` to include every preset in a picker.
New boards still start with Sashite Merida.

**Upgrading to 1.6.0** — If your app has a `switch` that lists all seven
previous `ChessPieceSet` cases, add `case .classicStaunton` or a `default`
branch. Pickers built from `availableSets` already include the new set.

### Piece Rendering Size

Customize individual sets on a board without changing its frame or square targets:

```swift
let model = ChessBoardModel(
    fen: initialFEN,
    pieceRenderingScaleOverrides: [.sashiteMerida: 0.76]
)
model.pieceRenderingScaleOverrides[.artDecoMonochrome] = 0.90
model.pieceRenderingScaleOverrides[.sashiteMerida] = nil // Restore the default.
let scale = model.effectiveRenderingScale(for: model.pieceSet)
```

`ChessPieceSet.renderingScale` defaults to `0.80` for Sashite Merida and
Classic Staunton and `0.85` for the monochrome sets. Finite overrides clamp to
`ChessBoardModel.pieceRenderingScaleRange` (`0.50...1.00`); NaN and infinity
remove the override. Values scale the fitted artwork relative to its available
dimensions, including any transparent padding in the image. Board, drag,
move-animation, and promotion artwork use the same effective scale. Settings
are local to the model; applications own controls and persistence.

ChessWorkbench and [SwiftChessDemo](https://github.com/Trickfest/SwiftChessDemo)
provide sliders and a per-set default reset for visual experimentation.

### Custom Piece Artwork

Keep your images in your app and use `ChessPieceArtwork` to replace any or
all of the twelve piece images. This example uses the two knights from
[SwiftChessDemo's Prism artwork](https://github.com/Trickfest/SwiftChessDemo#custom-piece-artwork).
The app owns these images.

```swift
import ChessCore
import ChessUI
import SwiftUI

let knights = ChessPieceArtwork(renderingScale: 0.82) { piece in
    guard piece.kind == .knight else { return nil }
    return Image(piece.color == .white ? .prismWhiteKnight : .prismBlackKnight)
}

ChessBoardView(model: model)
    .chessPieceArtwork(knights)
```

Returning `nil` keeps that piece in the board's selected preset at its own
size. The same artwork follows drags, move animations and promotion choices.
For a study, use `ChessAnnotatedGameView(game: game, pieceSet: .classicStaunton)`
and apply the same modifier. Pass `nil` to restore all preset images.
See the [custom artwork guide](Docs/ChessUITutorial.md#custom-piece-artwork)
for sizing, asset lookup and switching sets.

### Standalone Piece Icons

Use `ChessPieceIcon` for a captured piece or a legend. The icon needs no
board model. It fits its frame and uses Sashite Merida by default.

```swift
ChessPieceIcon(Piece(kind: .knight, color: .black), pieceSet: .classicStaunton)
    .frame(width: 20, height: 20)
```

Apply `.chessPieceArtwork(_:)` to the icon or a shared parent to use the
same custom artwork as the board. Changing the board's piece size leaves
icons at their chosen size. See how [SwiftChessDemo displays captures](https://github.com/Trickfest/SwiftChessDemo/tree/v1.16.0#material-and-captured-pieces)
for both sides.

### Managing Piece Sets

Each bundled piece set is intentionally self-contained:

- one `ChessPieceSet` case,
- twelve prefixed image assets named `<setName>_wK`, `<setName>_wQ`,
  `<setName>_wR`, `<setName>_wB`, `<setName>_wN`, `<setName>_wP`,
  `<setName>_bK`, `<setName>_bQ`, `<setName>_bR`, `<setName>_bB`,
  `<setName>_bN`, and `<setName>_bP`,
- one piece-set snapshot reference named `piece-set-<setName>.png`.

To remove a bundled set, delete its enum case, delete its twelve prefixed
imagesets from `Sources/ChessUI/Assets/Pieces.xcassets`, remove its snapshot
reference, and refresh the ChessUI snapshots. Callers that use
`ChessPieceSet.availableSets` automatically stop presenting the removed set.

### Custom Board Colors

Set `customBoardColors` to draw plain squares in your app's colors. This
example uses dark green coordinates on pale squares and white on teal.

```swift
model.customBoardColors = ChessBoardColors(
    lightSquare: Color(red: 0.85, green: 0.99, blue: 0.97),
    darkSquare: Color(red: 0.15, green: 0.48, blue: 0.45),
    coordinateLabel: Color(red: 0.06, green: 0.22, blue: 0.20),
    coordinateLabelOnDarkSquare: .white,
    selected: Color(red: 0.16, green: 0.07, blue: 0.40),
    hinted: Color(red: 0.42, green: 0.03, blue: 0.08),
    legalMove: Color(red: 0.02, green: 0.11, blue: 0.14).opacity(0.55)
)
```

The label colors apply only to coordinates **inside** the board. Omit
`coordinateLabelOnDarkSquare` to use `coordinateLabel` on both square colors.
Outside coordinates stay white on dark gutters.

Set `model.customBoardColors = nil` to restore the current `boardTheme`,
including its texture. Applying or clearing a palette leaves
`lastMoveHighlightColor` alone. Try **Mint (Custom)** in
[SwiftChessDemo](https://github.com/Trickfest/SwiftChessDemo#custom-board-colors).

### Managing Board Themes

Each bundled board theme is intentionally self-contained:

- one `ChessBoardTheme` case,
- theme-provided square, label, selected, legal-move, hint, and last-move
  styling,
- optional lightweight texture rendering in `ChessBoardView`,
- one board-theme snapshot reference named `board-theme-<themeName>.png`.

To remove a bundled board theme, delete its enum case, remove any matching
texture rendering branch, remove its snapshot reference, and refresh the
ChessUI snapshots. Callers that use `ChessBoardTheme.availableThemes`
automatically stop presenting the removed theme.

## Scope

SwiftChessTools provides:

- Board state, pieces, moves, legal move generation, FEN, SAN, and PGN helpers.
- UCI command-formatting helpers for engine input, plus typed line-parsing
  helpers for engine identification, option declarations, readiness/status
  markers, best moves, search info, score bounds, MultiPV indexes, principal
  variations, refutations, and current lines.
- A reusable SwiftUI chessboard with selectable piece assets, selectable board
  themes, coordinate-label placement and visibility, move interaction,
  highlighting, hints,
  app-supplied arrows, promotion UI, and board perspective support.
- A standalone SwiftUI evaluation bar for caller-supplied centipawn, mate, or
  unavailable evaluation states.
- A compact SwiftUI move list for caller-supplied SAN move records.
- A compact SwiftUI game-status view for caller-supplied game status and
  optional draw-claim actions.
- A small macOS workbench and automated tests for package behavior.

SwiftChessTools does not provide:

- A chess engine, AI opponent, Stockfish integration, or analysis pipeline.
- UCI process management, engine lifecycle, engine option policy, readiness
  sequencing, or asynchronous search orchestration.
- Opening books, clocks, online play, accounts, or sync.

For a noncommitted collection of possible future directions, see
[Docs/PossibleEnhancements.md](Docs/PossibleEnhancements.md).

## Manual Workbench

`Examples/ChessWorkbench` is a small macOS SwiftUI app for manually exercising
`ChessCore` and `ChessUI` from inside this package. It renders a real
`ChessBoardView`, lets you edit the current FEN, applies legal board moves, and
exposes quick controls for reset, hints, board sizing, piece-set selection,
board-theme selection, coordinate-label placement and visibility,
app-supplied arrows,
move-list display, game-status display, evaluation-bar samples, and promotion
UI. The Workbench also demonstrates timeline navigation and editing:
replaying the next recorded move retains the future, while a different move
replaces it. Both move-list layouts follow the selected historical position.
See the [Workbench manual-review checklist](Examples/ChessWorkbench/README.md#timeline-editing-and-manual-review).

Open the app in Xcode:

```sh
open Examples/ChessWorkbench/ChessWorkbench.xcodeproj
```

Select the `ChessWorkbench` scheme and run it on My Mac.

Command-line build:

```sh
xcodebuild -project Examples/ChessWorkbench/ChessWorkbench.xcodeproj \
  -scheme ChessWorkbench \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath .build/xcode-chess-workbench \
  build
```

Manual smoke test:

1. Launch the app.
2. Confirm the board renders from the starting FEN.
3. Drag a legal move on the board.
4. Confirm the FEN field updates.
5. Confirm the move list records the move in SAN.
6. Confirm the status display updates the side to move.
7. Change the evaluation value, placement, and White side controls.
8. Try `Show Best Arrow`, `Show Top Three`, and `Clear Arrows`.
9. Try `Reset`, `Hint`, and `Show Promotion Picker`.

## Testing

See [Docs/ChessCoreTestingStrategy.md](Docs/ChessCoreTestingStrategy.md) for
the ChessCore correctness-corpus approach, including the current rule-engine and
game-state invariant coverage boundaries.

Run all automated tests from the repository root:

```sh
Scripts/test-all.sh
```

The script runs the SwiftPM suite, a Release build, the ChessCore recipe smoke
test, a public-API compatibility comparison against the latest Git tag, the
simulator-backed `ChessUIHarness` XCUITest suite, and the macOS
`ChessWorkbench` UI tests. To use a different simulator or macOS destination,
set `IOS_DESTINATION` or `MACOS_DESTINATION`. The API comparison is skipped when
the checkout has no available Git tag.

### Optional GitHub-hosted CI

GitHub-hosted CI is manual-only. It does not run for pushes or pull requests,
and a hosted run or successful hosted result is not required for accepting a
change or preparing a release. The local `Scripts/test-all.sh` suite remains the
expected full validation path.

An authenticated maintainer can dispatch the optional workflow from the GitHub
Actions page or from this checkout for a branch or tag that already exists on
GitHub:

```sh
Scripts/run-github-ci.sh [ref]
```

The dispatcher does not commit or push local changes. The remote workflow uses
the selected GitHub ref and calls `Scripts/github-ci.sh` for the headless Swift
package, Release, generic-iOS, recipe, and public-API checks. It does not replace
the simulator-backed and macOS UI suites in `Scripts/test-all.sh`.

Run the package test suite from the repository root:

```sh
swift test
```

Run the same suite with SwiftPM coverage enabled:

```sh
swift test --enable-code-coverage
```

ChessUI has macOS-rendered snapshot tests checked in under
`Tests/ChessUITests/SnapshotReferences`. To intentionally refresh those
references:

```sh
RECORD_CHESSUI_SNAPSHOTS=1 swift test --filter ChessUISnapshotTests
```

To record a single preset, use its exact snapshot name in place of `1`.

```sh
RECORD_CHESSUI_SNAPSHOTS=piece-set-classicStaunton swift test --filter builtInPieceSetSnapshots
```

The simulator-backed ChessUI harness exercises the real SwiftUI board through
XCUITest:

```sh
xcodebuild -project Tests/ChessUIHarness/ChessUIHarness.xcodeproj \
  -scheme ChessUIHarness \
  -configuration Debug \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath .build/xcode-harness \
  -clonedSourcePackagesDirPath .build/xcode-harness/SourcePackages \
  test
```

The macOS `ChessWorkbench` UI tests drive the package's example app directly:

```sh
xcodebuild -project Examples/ChessWorkbench/ChessWorkbench.xcodeproj \
  -scheme ChessWorkbench \
  -configuration Debug \
  -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath .build/xcode-chess-workbench \
  -clonedSourcePackagesDirPath .build/xcode-chess-workbench/SourcePackages \
  test
```

## Acknowledgements

SwiftChessTools is MIT licensed and independent from the separate GPL-licensed
`StockfishEmbedded` engine wrapper project.

This project draws significant inspiration from
[ChessKit](https://github.com/aperechnev/ChessKit) by Alexander Perechnev and
[ChessboardKit](https://github.com/rohanrhu/ChessboardKit) by Rohan R. H. U.
Early versions incorporate ideas and implementation approaches from those
projects. This repository is independent and is not affiliated with or endorsed
by the original maintainers.

See `NOTICE.md` for preserved MIT license notices and bundled asset provenance.
