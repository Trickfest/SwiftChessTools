// SPDX-License-Identifier: MIT

import ChessCore
import ChessUI
import SwiftUI

struct WorkbenchStudyView: View {
    @Environment(\.dismiss) private var dismiss

    private static let sample = Result {
        guard let url = Bundle.main.url(forResource: "FirstReplies", withExtension: "pgn") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try PGNSerializer().annotatedGame(from: String(contentsOf: url, encoding: .utf8))
    }

    var body: some View {
        VStack(alignment: .leading) {
            HStack {
                Text("First replies to 1.e4").font(.headline)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding([.horizontal, .top])
            switch Self.sample {
            case .success(let study):
                ChessAnnotatedGameView(game: study, keyboardShortcutsEnabled: true)
            case .failure(let error):
                ContentUnavailableView("Couldn’t open the study", systemImage: "doc.text",
                                       description: Text(error.localizedDescription))
            }
        }
        .frame(minWidth: 620, idealWidth: 780, minHeight: 480, idealHeight: 560)
    }
}
