import Foundation

public enum AgeGroup: String, Codable, CaseIterable, Sendable, Identifiable {
    case teen = "13-15", from16 = "16+"
    public var id: String { rawValue }
}

public enum Gender: String, Codable, CaseIterable, Sendable, Identifiable {
    case weiblich, maennlich, divers, keineAngabe = "keine-angabe"
    public var id: String { rawValue }
}

public enum OpponentGender: String, Codable, CaseIterable, Sendable, Identifiable {
    case egal, weiblich, maennlich, divers
    public var id: String { rawValue }
}

public enum Job: String, Codable, CaseIterable, Sendable, Identifiable {
    case handwerk, technikIT = "technik-it", gesundheit, bildung, gastronomie, handel
    case bueroRecht = "buero-recht", kreativMedien = "kreativ-medien", verkehrLogistik = "verkehr-logistik"
    case oeffentlicherDienst = "oeffentlicher-dienst", landwirtschaft
    case schuleStudium = "schule-studium", ohneBeruf = "ohne-beruf", keineAngabe = "keine-angabe"
    public var id: String { rawValue }
}

public enum Interest: String, Codable, CaseIterable, Sendable, Identifiable {
    case fussball, fitness, gaming, kochen, reisen, musik, filmeSerien = "filme-serien", buecher
    case autos, tiereGarten = "tiere-garten", technik, mode
    public var id: String { rawValue }
}

/// Angaben für Duelle gegen Menschen. Die Werte müssen zu `server/src/profile.ts` passen.
public struct Profile: Codable, Equatable, Sendable {
    public static let maximumInterests = 3

    public var nickname: String
    public var ageGroup: AgeGroup
    public var gender: Gender
    public var job: Job
    public var interests: [Interest]
    public var opponentGender: OpponentGender
    public var shareGender: Bool
    public var shareJob: Bool

    public init(
        nickname: String, ageGroup: AgeGroup, gender: Gender, job: Job, interests: [Interest] = [],
        opponentGender: OpponentGender = .egal, shareGender: Bool = false, shareJob: Bool = false
    ) {
        self.nickname = nickname
        self.ageGroup = ageGroup
        self.gender = gender
        self.job = job
        self.interests = interests
        // Die Auswahl nach Geschlecht gibt es erst ab 16.
        self.opponentGender = ageGroup == .from16 ? opponentGender : .egal
        self.shareGender = shareGender
        self.shareJob = shareJob
    }

    /// 3 bis 20 Zeichen, Buchstaben und Ziffern, innen auch Leerzeichen, Punkt, Unter- und Bindestrich.
    public static func isValidNickname(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: #"^[\p{L}\p{N}][\p{L}\p{N} _.\-]{1,18}[\p{L}\p{N}]$"#, options: .regularExpression) != nil
    }
}
