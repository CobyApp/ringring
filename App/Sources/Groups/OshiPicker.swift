import RingRingCore
import RingRingDesign
import SwiftUI

/// Every group with its picture and colour, searchable. Reached from home
/// and from settings.
struct OshiPicker: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var isSearching: Bool { !search.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        List {
            if isSearching {
                ForEach(IdolGroup.search(search)) { row($0) }
            } else {
                if app.oshi != nil {
                    Button("최애 없음으로 두기") { pick(nil) }
                        .foregroundStyle(JustTheme.Ink.primary)
                }
                ForEach(IdolGroup.Label.allCases, id: \.self) { label in
                    Section(label.localizedTitle) {
                        ForEach(IdolGroup.groups(in: label)) { row($0) }
                    }
                }
            }
        }
        .overlay {
            if isSearching, IdolGroup.search(search).isEmpty {
                ContentUnavailableView.search(text: search)
            }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "그룹·가수 이름")
        .navigationTitle("최애 그룹")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func pick(_ group: IdolGroup?) {
        app.oshiID = group?.id
        Haptics.tick()
        dismiss()
    }

    private func row(_ group: IdolGroup) -> some View {
        let isSelected = app.isOshi(group)
        return Button { pick(group) } label: {
            HStack(spacing: JustTheme.Space.snug) {
                GroupPhoto(group: group, url: app.groupArtwork.artworkURL(for: group))
                    .frame(width: 44, height: 44)
                    .clipShape(.rect(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 2) {
                    Text(group.name).foregroundStyle(JustTheme.Ink.primary)
                    if AppLanguage.current == .ko {
                        Text(group.readingKo)
                            .font(JustTheme.Font.caption)
                            .foregroundStyle(JustTheme.Ink.secondary)
                    }
                }
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(group.memberColor)
                }
            }
            .contentShape(.rect)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(group.name)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
