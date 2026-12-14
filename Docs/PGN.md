# PGN Support

ChessCore parses PGN and validates moves. ChessUI supplies a read-only browser
for games with annotations and alternative lines.

## Current Support

- Single-game parsing with `PGNSerializer.game(from:)`.
- Multi-game database parsing with `PGNSerializer.games(from:)`.
- Standard tag pairs and extra tags, preserving source order.
- Mainline SAN replay through `SANSerializer` and `Game`.
- Concrete `Move` values, canonical SAN, source SAN, move number, side, and ply
  on each `PGNMoveRecord`.
- `PGNGame.finalStatus`, `finalOutcome`, and result/status consistency helpers.
- Results: `1-0`, `0-1`, `1/2-1/2`, and `*`.
- Result/status validation for terminal final positions: checkmate must match
  the winning side, and automatic draws, including dead positions, must use
  `1/2-1/2`.
- FEN-backed games with `[SetUp "1"]` and `[FEN "..."]`.
- Escaped tag strings, brace comments, empty comments, semicolon comments,
  comments around result markers, `%` escape lines, Lichess clock/eval/elapsed
  move time comments, arrow/square annotation comments, NAGs, UTF-8 BOM input,
  and LF, CR, or Windows CRLF line endings.
- Repeated nonstandard tags are preserved in source order; tag lookup returns
  the first matching tag value.
- Deterministic PGN export with the seven tag roster first.
- Validating `PGNGame` export with `try PGNSerializer().pgn(from:)`; manually
  constructed `PGNGame` values must replay to their stored final position,
  final status, SAN, move numbers, side-to-move data, and result.

Ongoing final positions may still carry decisive or drawn results because real
PGNs can end by resignation, timeout, adjudication, or draw agreement before the
board position itself is terminal.

ChessCore only rejects result contradictions it can prove. Claimable draws, such
as fifty-move or threefold-repetition claims, remain ongoing until claimed and
therefore may still be exported or imported with any PGN result marker.

## Setup positions

The mainline and annotated readers use a `FEN` tag even if `SetUp` is omitted.
`[SetUp "1"]` requires a `FEN` tag. Both readers run `PositionValidator` before
replaying any moves in that game, even when the movetext is just a result.
Earlier versions could accept an invalid setup or fail during replay.

- Malformed FEN syntax still throws `PGNParsingError.fenParsingFailed`.
- A well-formed FEN with an invalid position throws `PGNParsingError.invalidTag`.
  The context's `positionValidationError` contains the issues, such as missing
  kings or impossible castling rights. Its `token` contains the FEN.
- A failed database import returns no partial list. The context's zero-based
  `gameIndex` identifies the offending game.

Export also checks custom starting positions, including those in manually
constructed `PGNGame` values. A negative halfmove clock or a fullmove number
below one throws `FENParsingError`. Structural issues, including duplicate
castling rights, throw `PositionValidationError`.
For a board editor that needs to load incomplete positions, use
`FENSerializer().position(from:)` for syntax-only parsing.

## Annotated games

In this opening, both `e5` and `c5` are Black replies to `e4`. The parenthesis
returns play to the position before `e5`. After it closes, the main line resumes.

```swift
let serializer = PGNSerializer()
let text = "1. e4 e5 (1... c5 {Fight for d4. [%eval 0.35,14] [%cal Gc5d4]}) 2. Nf3 *"
let study = try serializer.annotatedGame(from: text)
if let e4ID = study.root.childIDs.first, let e4 = study.node(at: e4ID) {
    for replyID in e4.childIDs {
        guard let reply = study.node(at: replyID)?.moveRecord else { continue }
        print(reply.san, reply.annotations.prose)
    }
}
let exported = try serializer.pgn(from: study)
```

Start at `study.rootID`. A node's `childIDs` are in PGN order, with its preferred
continuation first. Follow a child's ID to inspect its `moveRecord` or replay
its path with `study.game(at:)`. Use `annotatedGames(from:)` for a collection.
Node IDs belong to the imported tree. For a consumer that requires a single
line, `game(from:)` and `games(from:)` continue to reject variations.

Use `record.annotations` for readable prose, a White-positive evaluation
(centipawns or mate, optionally with search depth), clock time, elapsed move
time, colored arrows, and colored squares. The recognized directives are
`[%eval]`, `[%clk]`, `[%emt]`, `[%cal]`, and `[%csl]`. The original move
comments are available in `record.comments`. Export preserves their contents,
including unfamiliar directives. Line breaks and move-number formatting can
change during export.

## Fixture Policy

Use synthetic PGNs for edge cases and parser failures. Use Lichess standard
database samples for checked-in real-world corpus coverage because Lichess
publishes those exports under Creative Commons CC0. Avoid vendoring PGNs from
TWIC, commercial databases, or tournament sites unless redistribution rights are
explicit and compatible with this package.

Checked-in Lichess fixtures should stay small, static, and offline. Fetch from
Lichess only when refreshing the corpus, then commit the selected PGN text so
normal tests never require network access.

## Learning Path

For a ChessCore-first walkthrough that covers PGN together with FEN validation,
SAN, game status, and dead-position behavior, see
[ChessCoreTutorial.md](ChessCoreTutorial.md).

For a runnable command-line example that parses PGN, prints validated move
records, reports final status, exports normalized PGN, and demonstrates FEN
validation, see [Examples/ChessCoreRecipes](../Examples/ChessCoreRecipes).
