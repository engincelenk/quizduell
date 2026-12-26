import Foundation
import Testing
@testable import QuizCore

@Suite struct ProfileTests {
    @Test(arguments: ["Tintenfisch", "Jörg_88", "Die Krake", "abc"]) func erlaubteNamen(name: String) {
        #expect(Profile.isValidNickname(name))
    }

    @Test(arguments: ["", "ab", " .x", "<b>hallo</b>", "http://boese.de", "abcdefghijklmnopqrstu"])
    func verboteneNamen(name: String) {
        #expect(!Profile.isValidNickname(name))
    }

    @Test func unter16GibtEsKeineGeschlechterwahl() {
        let profile = Profile(nickname: "Jung", ageGroup: .teen, gender: .divers, job: .schuleStudium, opponentGender: .weiblich)
        #expect(profile.opponentGender == .egal)
    }

    /// Alle Auswahlwerte der App müssen im Server stehen, sonst lehnt er das Profil ab.
    @Test func werteStehenAuchImServer() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../..")
        let server = try String(contentsOf: root.appending(path: "server/src/profile.ts"), encoding: .utf8)
        let values = Job.allCases.map(\.rawValue) + Interest.allCases.map(\.rawValue) + Gender.allCases.map(\.rawValue)
            + OpponentGender.allCases.map(\.rawValue) + AgeGroup.allCases.map(\.rawValue)
        for value in values {
            #expect(server.contains("\"\(value)\""), "\(value)")
        }
    }
}
