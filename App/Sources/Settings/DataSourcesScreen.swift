import RingRingDesign
import SwiftUI

/// Where the bundled dictionary comes from, and on what terms. The licences ask
/// for this to be visible in the app itself, not only in the repository.
struct DataSourcesScreen: View {
    var body: some View {
        Form {
            Section {
                source("JMdict · KANJIDIC2", "© Electronic Dictionary Research and Development Group. CC BY-SA 4.0", "https://www.edrdg.org/edrdg/licence.html")
                source("Wiktionary", "CC BY-SA 4.0 · GFDL (kaikki.org)", "https://en.wiktionary.org/wiki/Wiktionary:Copyrights")
                source("JLPT", "Jonathan Waller. CC BY", "https://www.tanos.co.uk/jlpt/")
                source("Unihan", "© Unicode, Inc. Unicode License V3", "https://www.unicode.org/license.txt")
                source("libhangul", "© 2005,2006 Choe Hwanjin. BSD 3-Clause", "https://github.com/libhangul/libhangul")
            } footer: {
                Text("앱에 맞게 고르고 고쳐 썼습니다. 고친 데이터도 같은 조건을 따릅니다.")
            }
            Section("libhangul") {
                Text(verbatim: Self.libhangul)
                    .font(JustTheme.Font.caption)
                    .foregroundStyle(JustTheme.Ink.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(JustBrandBackground())
        .navigationTitle("사전 데이터 출처")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func source(_ name: String, _ terms: String, _ address: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: name).font(JustTheme.Font.body.weight(.semibold))
            Text(verbatim: terms)
                .font(JustTheme.Font.caption)
                .foregroundStyle(JustTheme.Ink.secondary)
            if let url = URL(string: address) {
                Link(destination: url) { Text(verbatim: address) }
                    .font(JustTheme.Font.caption)
            }
        }
        .padding(.vertical, 2)
    }

    /// Scripts/data/LICENSE-hanja.txt, which has to travel with the data.
    private static let libhangul = """
    Copyright (c) 2005,2006 Choe Hwanjin
    All rights reserved.

    Redistribution and use in source and binary forms, with or without
    modification, are permitted provided that the following conditions are met:

    1. Redistributions of source code must retain the above copyright notice,
    this list of conditions and the following disclaimer.
    2. Redistributions in binary form must reproduce the above copyright notice,
    this list of conditions and the following disclaimer in the documentation
    and/or other materials provided with the distribution.
    3. Neither the name of the author nor the names of its contributors
    may be used to endorse or promote products derived from this software
    without specific prior written permission.

    THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
    AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
    IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
    ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT OWNER OR CONTRIBUTORS BE
    LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
    CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
    SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
    INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
    CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
    ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
    POSSIBILITY OF SUCH DAMAGE.
    """
}
