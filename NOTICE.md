# Third-Party Notices

SwiftChessTools is an independent project. The following notices acknowledge
source contributions, upstream projects, and bundled assets.

## PGN setup validation

[Bradford Bolin (@bradfordbolin)](https://github.com/bradfordbolin) contributed
the original approach and two regression cases through his MIT-licensed
[Chess Coach fork](https://github.com/bradfordbolin/SwiftChessTools/releases/tag/chesscoach-v1.1.0-r1).
His [repair](https://github.com/bradfordbolin/SwiftChessTools/commit/c9cc016da38e74b122c1f891000902054d5be171)
validates setup FENs before constructing a game and skips the inactive king
check when either side has a missing or duplicate king. SwiftChessTools adapts
the fix for its existing error API and extends the tests to annotated games.

## ChessKit

ChessCore includes code derived from ChessKit.

Original project: https://github.com/aperechnev/ChessKit

MIT License

Copyright (c) 2020 Alexander Perechnev

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## ChessboardKit

ChessUI includes code derived from ChessboardKit.

Original project: https://github.com/rohanrhu/ChessboardKit

MIT License

Copyright (c) 2025 Oğuzhan Eroğlu <rohanrhu2@gmail.com>

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

## Chess Piece Assets

ChessUI bundles the following piece artwork:

- Classic Staunton chess pieces
  - The twelve original ivory and ebony SVGs were created for SwiftChessDemo
    and are now included in ChessUI under the [MIT License](LICENSE).
- Sashite Merida chess assets
  - Source: https://sashite.dev/assets/chess/
  - License: CC0 1.0 Universal
  - Notes: bundled from the white and black PNG piece downloads, based on Chess
    Merida Unicode.
- Art Deco Monochrome chess pieces
  - Source: original generated artwork created for SwiftChessTools.
  - Notes: bundled as normalized transparent PNG derivatives of a generated
    monochrome Art Deco sprite sheet.
- Brutalist Monochrome chess pieces
  - Source: original generated artwork created for SwiftChessTools.
  - Notes: bundled as normalized transparent PNG derivatives of a generated
    monochrome Brutalist sprite sheet.
- Origami Monochrome chess pieces
  - Source: original generated artwork created for SwiftChessTools.
  - Notes: bundled as normalized transparent PNG derivatives of a generated
    monochrome Origami sprite sheet.
- Circuit Board Monochrome chess pieces
  - Source: original generated artwork created for SwiftChessTools.
  - Notes: bundled as normalized transparent PNG derivatives of a generated
    monochrome Circuit Board sprite sheet.
- Blueprint Monochrome chess pieces
  - Source: original generated artwork created for SwiftChessTools.
  - Notes: bundled as normalized transparent PNG derivatives of a generated
    monochrome Blueprint sprite sheet.
- Sports Monochrome chess pieces
  - Source: original generated artwork created for SwiftChessTools.
  - Notes: bundled as normalized transparent PNG derivatives of a generated
    monochrome Sports sprite sheet.
