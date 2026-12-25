import QuizCore
import SwiftUI

struct ProfileForm: View {
    @Environment(AccountModel.self) private var account
    let isNew: Bool
    /// Hochsetzen kann das Alter nur der Betreiber. Sonst käme jeder unter 16 an den Chat mit Fremden.
    private let isAgeFixed: Bool
    let close: () -> Void

    @State private var nickname: String
    @State private var ageGroup: AgeGroup?
    @State private var gender: Gender?
    @State private var job: Job?
    @State private var interests: [Interest]
    @State private var opponentGender: OpponentGender
    @State private var shareGender: Bool
    @State private var shareJob: Bool
    @State private var isTooYoung = false
    @State private var parentsAgree: Bool
    @State private var ageNote: LocalizedStringKey?
    @State private var isCheckingAge = false

    init(profile: Profile?, close: @escaping () -> Void) {
        isNew = profile == nil
        isAgeFixed = profile?.ageGroup == .teen
        self.close = close
        _parentsAgree = State(initialValue: profile != nil)
        _nickname = State(initialValue: profile?.nickname ?? "")
        _ageGroup = State(initialValue: profile?.ageGroup)
        _gender = State(initialValue: profile?.gender)
        _job = State(initialValue: profile?.job)
        _interests = State(initialValue: profile?.interests ?? [])
        _opponentGender = State(initialValue: profile?.opponentGender ?? .egal)
        _shareGender = State(initialValue: profile?.shareGender ?? false)
        _shareJob = State(initialValue: profile?.shareJob ?? false)
    }

    /// Was zum Speichern noch fehlt, in der Reihenfolge des Formulars
    private var missing: [String] {
        var list: [String] = []
        if !Profile.isValidNickname(nickname) { list.append(String(localized: "Spielername")) }
        switch ageGroup {
        case nil: list.append(String(localized: "Alter"))
        case .teen: if !parentsAgree { list.append(String(localized: "Zustimmung deiner Eltern")) }
        case .from16:
            if job == nil { list.append(String(localized: "Beruf")) }
            if gender == nil { list.append(String(localized: "Geschlecht")) }
        }
        return list
    }

    private var profile: Profile? {
        guard missing.isEmpty, let ageGroup else { return nil }
        let isTeen = ageGroup == .teen
        return Profile(
            nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines), ageGroup: ageGroup,
            gender: isTeen ? .keineAngabe : gender ?? .keineAngabe, job: isTeen ? .keineAngabe : job ?? .keineAngabe,
            interests: interests, opponentGender: opponentGender,
            shareGender: !isTeen && shareGender, shareJob: !isTeen && shareJob
        )
    }

    var body: some View {
        Page {
            BackHeader(title: isNew ? "Dein Profil" : "Profil ändern", action: close)
            section("Spielername", note: "3 bis 20 Zeichen, bitte nicht deinen echten Namen") {
                HStack(spacing: 10) {
                    TextField("Spielername", text: $nickname, prompt: placeholder("Spielername"))
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .fieldStyle()
                    Button("Namen vorschlagen", systemImage: "dice.fill") {
                        SoundPlayer.shared.play(.karten)
                        nickname = Self.suggestion()
                    }
                        .labelStyle(.iconOnly)
                        .font(.title2)
                        .frame(width: 56, height: 56)
                }
            }
            section("Alter") {
                if isAgeFixed {
                    Text("13 bis 15 Jahre. Du bist inzwischen 16? Dann schreib uns über „Hilfe“ in den Einstellungen.")
                } else {
                    ageButton("16 Jahre oder älter", isSelected: ageGroup == .from16) { pick(.from16) }
                    ageButton("13 bis 15 Jahre", isSelected: ageGroup == .teen) { pick(.teen) }
                    ageButton("Jünger als 13", isSelected: isTooYoung) { pick(nil) }
                }
                if isTooYoung {
                    Text("Duelle gegen Menschen gibt es erst ab 13. Gegen den Kraken kannst du aber jederzeit spielen, ganz ohne Konto!")
                        .font(.headline)
                }
                if ageGroup == .teen, !isAgeFixed {
                    Toggle("Meine Eltern sind einverstanden", isOn: $parentsAgree)
                }
            }
            if ageGroup == .from16 {
                section("Beruf", note: "Wenn dein Gegner ihn sehen darf, bekommst du eine Heimspiel-Runde aus einem passenden Gebiet. Du kannst auch „Keine Angabe“ wählen.") {
                    picker("Beruf", $job, Job.allCases) { $0.title }
                    Toggle("Gegner darf meinen Beruf sehen", isOn: $shareJob)
                }
                section("Geschlecht", note: "Dient nur der Gegnersuche. Du kannst auch „Keine Angabe“ wählen.") {
                    picker("Geschlecht", $gender, Gender.allCases) { $0.title }
                    Toggle("Gegner darf mein Geschlecht sehen", isOn: $shareGender)
                }
                section("Gegen wen möchtest du spielen?", note: "Bei einer Auswahl triffst du nur Spieler, die ihr Geschlecht zeigen.") {
                    picker("Gegner", Binding<OpponentGender?> { opponentGender } set: { opponentGender = $0 ?? .egal }, OpponentGender.allCases) { $0.title }
                }
            }
            if let ageNote { Text(ageNote).font(.headline).frame(maxWidth: .infinity, alignment: .leading) }
            section("Interessen", note: "Bis zu 3, freiwillig. Daraus kommt deine Heimspiel-Runde, wenn dein Beruf keine liefert.") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                    ForEach(Interest.allCases) { interestButton($0) }
                }
            }
            if ageGroup != nil {
                Text("Mit „Speichern“ willigst du ein, dass wir deine freiwilligen Angaben für die Gegnersuche und die Heimspiel-Runde nutzen. Du kannst sie jederzeit ändern.")
                    .font(.footnote)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ServerLink("Datenschutz", path: "datenschutz")
            }
            ErrorNote(text: account.errorText)
        } footer: {
            if !missing.isEmpty, !isTooYoung {
                Text("Es fehlt noch: \(missing.formatted(.list(type: .and)))").font(.subheadline)
            }
            Button("Speichern") {
                guard let profile else { return }
                Task { await save(profile) }
            }
            .buttonStyle(MainButtonStyle(isWorking: account.isBusy || isCheckingAge))
            .disabled(profile == nil || account.isBusy || isCheckingAge)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func save(_ profile: Profile) async {
        ageNote = nil
        isCheckingAge = true
        let answer = await AgeCheck.ask()
        isCheckingAge = false
        var quickChatOnly: Bool?
        switch answer {
        case .notRequired: break
        case .failed:
            ageNote = "Dein Alter ließ sich nicht prüfen. In deinem Land ist das vorgeschrieben. Bitte versuch es noch einmal."
            return
        case .age(let minimum, let isMinor):
            guard let minimum, minimum >= 13 else { return pick(nil) }
            if minimum < 16, profile.ageGroup == .from16 {
                pick(.teen)
                ageNote = "Laut deinem Apple-Konto bist du unter 16. Wir haben dein Alter angepasst."
                return
            }
            quickChatOnly = isMinor
        }
        await account.save(profile, quickChatOnly: quickChatOnly)
        if !isNew, account.errorText == nil { close() }
    }

    private func pick(_ group: AgeGroup?) {
        ageGroup = group
        isTooYoung = group == nil
    }

    /// Eigenschaft und Tier stehen je nach Sprache in anderer Reihenfolge, deshalb nicht im Textkatalog.
    private static func suggestion() -> String {
        let (first, second): ([String], [String]) = switch AppLanguage.current {
        case "de": (
            ["Flinker", "Schlauer", "Kluger", "Wilder", "Frecher", "Bunter", "Stiller", "Schneller"],
            ["Hering", "Seestern", "Delfin", "Krebs", "Wal", "Hummer", "Rochen", "Tintenfisch"]
        )
        case "es": (
            ["Pulpo", "Delfín", "Cangrejo", "Tiburón", "Calamar", "Salmón", "Erizo", "Pez"],
            ["Listo", "Veloz", "Valiente", "Travieso", "Tranquilo", "Curioso", "Alegre", "Astuto"]
        )
        case "tr": (
            ["Zeki", "Hızlı", "Cesur", "Neşeli", "Meraklı", "Sakin", "Kurnaz", "Renkli"],
            ["Ahtapot", "Yunus", "Yengeç", "Balina", "Kalamar", "Hamsi", "Istakoz", "Vatoz"]
        )
        case "ar": (
            ["أخطبوط", "دلفين", "حوت", "قرش", "حبار", "سلطعون", "قنديل", "سلمون"],
            ["ذكي", "سريع", "شجاع", "مرح", "فضولي", "هادئ", "لطيف", "ماهر"]
        )
        default: (
            ["Clever", "Swift", "Brave", "Cheeky", "Curious", "Calm", "Sly", "Happy"],
            ["Octopus", "Dolphin", "Crab", "Whale", "Squid", "Herring", "Lobster", "Starfish"]
        )
        }
        return "\(first.randomElement()!) \(second.randomElement()!)"
    }

    private func ageButton(_ title: LocalizedStringKey, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Theme.coral : .white.opacity(0.6))
                    .accessibilityHidden(true)
            }
            .fieldStyle()
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonStyle(sound: .auswahl))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func section<Content: View>(
        _ title: LocalizedStringKey, note: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader)
            if let note { Text(note).font(.subheadline).foregroundStyle(.white.opacity(0.8)) }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func picker<Value: Hashable & Identifiable>(
        _ title: LocalizedStringKey, _ selection: Binding<Value?>, _ values: [Value], label: @escaping (Value) -> LocalizedStringKey
    ) -> some View {
        Menu {
            Picker(title, selection: selection) {
                ForEach(values) { Text(label($0)).tag(Optional($0)) }
            }
        } label: {
            HStack {
                Text(selection.wrappedValue.map(label) ?? "Bitte auswählen")
                Spacer()
                Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
            }
            .foregroundStyle(.white)
            .fieldStyle()
        }
        .accessibilityLabel(title)
        .accessibilityValue(Text(selection.wrappedValue.map(label) ?? "Bitte auswählen"))
    }

    private func interestButton(_ interest: Interest) -> some View {
        let isSelected = interests.contains(interest)
        let isFull = interests.count >= Profile.maximumInterests
        return Button {
            if isSelected { interests.removeAll { $0 == interest } } else { interests.append(interest) }
        } label: {
            Text(interest.title)
                .foregroundStyle(isSelected ? Theme.deep : .white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isSelected ? Theme.coral : Theme.card, in: .rect(cornerRadius: 14))
        }
        .buttonStyle(CardButtonStyle(sound: .auswahl))
        .disabled(isFull && !isSelected)
        .opacity(isFull && !isSelected ? 0.5 : 1)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension Gender {
    var title: LocalizedStringKey {
        switch self {
        case .weiblich: "Weiblich"
        case .maennlich: "Männlich"
        case .divers: "Divers"
        case .keineAngabe: "Keine Angabe"
        }
    }
}

extension OpponentGender {
    var title: LocalizedStringKey {
        switch self {
        case .egal: "Egal"
        case .weiblich: "Weiblich"
        case .maennlich: "Männlich"
        case .divers: "Divers"
        }
    }
}

extension Job {
    var title: LocalizedStringKey {
        switch self {
        case .handwerk: "Handwerk und Bau"
        case .technikIT: "Technik und IT"
        case .gesundheit: "Gesundheit und Pflege"
        case .bildung: "Bildung und Erziehung"
        case .gastronomie: "Gastronomie und Hotel"
        case .handel: "Handel und Verkauf"
        case .bueroRecht: "Büro, Finanzen und Recht"
        case .kreativMedien: "Medien und Kreatives"
        case .verkehrLogistik: "Verkehr und Logistik"
        case .oeffentlicherDienst: "Öffentlicher Dienst"
        case .landwirtschaft: "Landwirtschaft und Natur"
        case .schuleStudium: "Schule oder Studium"
        case .ohneBeruf: "Ohne Beruf"
        case .keineAngabe: "Keine Angabe"
        }
    }
}

extension Interest {
    var title: LocalizedStringKey {
        switch self {
        case .fussball: "Fußball"
        case .fitness: "Fitness"
        case .gaming: "Gaming"
        case .kochen: "Kochen"
        case .reisen: "Reisen"
        case .musik: "Musik"
        case .filmeSerien: "Filme und Serien"
        case .buecher: "Bücher"
        case .autos: "Autos"
        case .tiereGarten: "Tiere und Garten"
        case .technik: "Technik"
        case .mode: "Mode"
        }
    }
}
