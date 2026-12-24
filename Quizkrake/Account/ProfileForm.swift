import QuizCore
import SwiftUI

struct ProfileForm: View {
    @Environment(AccountModel.self) private var account
    let isNew: Bool
    let close: () -> Void

    @State private var nickname: String
    @State private var ageGroup: AgeGroup?
    @State private var gender: Gender?
    @State private var job: Job?
    @State private var interests: [Interest]
    @State private var opponentGender: OpponentGender
    @State private var shareGender: Bool
    @State private var shareJob: Bool

    init(profile: Profile?, close: @escaping () -> Void) {
        isNew = profile == nil
        self.close = close
        _nickname = State(initialValue: profile?.nickname ?? "")
        _ageGroup = State(initialValue: profile?.ageGroup)
        _gender = State(initialValue: profile?.gender)
        _job = State(initialValue: profile?.job)
        _interests = State(initialValue: profile?.interests ?? [])
        _opponentGender = State(initialValue: profile?.opponentGender ?? .egal)
        _shareGender = State(initialValue: profile?.shareGender ?? false)
        _shareJob = State(initialValue: profile?.shareJob ?? false)
    }

    private var profile: Profile? {
        guard Profile.isValidNickname(nickname), let ageGroup, let gender, let job else { return nil }
        return Profile(
            nickname: nickname.trimmingCharacters(in: .whitespacesAndNewlines), ageGroup: ageGroup, gender: gender, job: job,
            interests: interests, opponentGender: opponentGender, shareGender: shareGender, shareJob: shareJob
        )
    }

    var body: some View {
        Page {
            BackHeader(title: isNew ? "Dein Profil" : "Profil ändern", action: close)
            section("Spielername", note: "3 bis 20 Zeichen, bitte nicht deinen echten Namen") {
                TextField("Spielername", text: $nickname)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .fieldStyle()
            }
            section("Alter") {
                picker("Alter", $ageGroup, AgeGroup.allCases) { $0.title }
            }
            section("Beruf", note: "Wenn dein Gegner ihn sehen darf, bekommst du eine Heimspiel-Runde aus deinem Fach. Du kannst auch „Keine Angabe“ wählen.") {
                picker("Beruf", $job, Job.allCases) { $0.title }
                Toggle("Gegner darf meinen Beruf sehen", isOn: $shareJob)
            }
            section("Interessen", note: "Bis zu 3, freiwillig") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                    ForEach(Interest.allCases) { interestButton($0) }
                }
            }
            section("Geschlecht", note: "Dient nur der Gegnersuche. Du kannst auch „Keine Angabe“ wählen.") {
                picker("Geschlecht", $gender, Gender.allCases) { $0.title }
                Toggle("Gegner darf mein Geschlecht sehen", isOn: $shareGender)
            }
            if ageGroup == .from16 {
                section("Gegen wen möchtest du spielen?") {
                    picker("Gegner", Binding<OpponentGender?> { opponentGender } set: { opponentGender = $0 ?? .egal }, OpponentGender.allCases) { $0.title }
                }
            }
            ErrorNote(text: account.errorText)
        } footer: {
            Button("Speichern") {
                guard let profile else { return }
                Task {
                    await account.save(profile)
                    if !isNew, account.errorText == nil { close() }
                }
            }
            .buttonStyle(MainButtonStyle())
            .disabled(profile == nil || account.isBusy)
            .opacity(profile == nil ? 0.5 : 1)
        }
        .scrollDismissesKeyboard(.interactively)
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
        .buttonStyle(CardButtonStyle())
        .disabled(isFull && !isSelected)
        .opacity(isFull && !isSelected ? 0.5 : 1)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension AgeGroup {
    var title: LocalizedStringKey { self == .teen ? "13 bis 15 Jahre" : "16 Jahre oder älter" }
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
