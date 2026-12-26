import XCTest

final class SoloGameUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-frischerStart", "-testphase", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    }

    @MainActor
    func testKomplettesSpiel() {
        app.launch()
        shoot("01-start")
        press("neues-spiel")
        shoot("02-einstellungen")
        tap("Los geht’s")

        for round in 1...5 {
            // Wählt der Krake, sind die nicht gewählten Karten für Bedienungshilfen ausgeblendet.
            let choice = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'kategorie-'")).firstMatch
            XCTAssertTrue(choice.waitForExistence(timeout: 10), "Keine Kategorie in Runde \(round)")
            if round == 1 { shoot("03-kategorie") }
            if round == 2 { shoot("07-krake-waehlt") }
            if app.buttons["Weiter"].exists { tap("Weiter") } else { choice.tap() }

            for question in 1...3 {
                let answer = app.buttons["antwort-0"]
                XCTAssertTrue(answer.waitForExistence(timeout: 10))
                if round == 1, question == 1 { shoot("04-frage") }
                answer.tap()
                XCTAssertTrue(app.buttons["Weiter"].waitForExistence(timeout: 10))
                if round == 1, question == 1 { shoot("05-loesung") }
                tap("Weiter")
            }
            if round == 1 {
                shoot("06-runde")
                press("runde-frage-0")
                shoot("27-runde-aufgeklappt")
            }
            tap(round < 5 ? "Nächste Runde" : "Zum Ergebnis")
        }
        XCTAssertTrue(app.buttons["Revanche"].waitForExistence(timeout: 10))
        shoot("08-ergebnis")
        tap("Zum Start")
        tap("Statistik")
        shoot("09-statistik")
    }

    /// Ohne begonnene Testphase und nach ihrem Ende erscheint die passende Seite statt eines Spiels.
    @MainActor
    func testTestphase() {
        app.launchArguments.removeAll { $0 == "-testphase" }
        app.launch()
        press("neues-spiel")
        press("los")
        XCTAssertTrue(app.staticTexts["3 Tage gratis testen"].waitForExistence(timeout: 10))
        shoot("30-testphase")
        app.terminate()

        app.launchArguments.append("-testphaseVorbei")
        app.launch()
        press("neues-spiel")
        press("los")
        XCTAssertTrue(app.staticTexts["Unbegrenzt spielen"].waitForExistence(timeout: 10))
        shoot("31-vollversion")
        tap("Schließen")
        XCTAssertTrue(app.buttons["los"].waitForExistence(timeout: 10))
    }

    /// Ein Durchgang bis zur ersten Lösung in jeder weiteren Sprache, Arabisch von rechts nach links
    @MainActor
    func testAlleSprachen() {
        for (index, language) in ["en", "es", "tr", "ar"].enumerated() {
            app.launchArguments = ["-frischerStart", "-testphase", "-AppleLanguages", "(\(language))", "-AppleLocale", language]
            app.launch()
            shoot("\(index * 5 + 40)-\(language)-start")
            press("neues-spiel")
            shoot("\(index * 5 + 41)-\(language)-einstellungen")
            press("los")
            XCTAssertTrue(app.buttons["kategorie-0"].waitForExistence(timeout: 10))
            shoot("\(index * 5 + 42)-\(language)-kategorie")
            press("kategorie-0")
            XCTAssertTrue(app.buttons["antwort-0"].waitForExistence(timeout: 10))
            shoot("\(index * 5 + 43)-\(language)-frage")
            press("antwort-0")
            sleep(2)
            shoot("\(index * 5 + 44)-\(language)-loesung")
            app.terminate()
        }
    }

    /// Die Fragen kommen vom Server auf diesem Mac.
    @MainActor
    func testTagesquiz() {
        app.launch()
        press("tagesquiz")
        shoot("64-tagesquiz-start")
        press("tagesquiz-los")
        for question in 1...5 {
            let answer = app.buttons["antwort-0"]
            XCTAssertTrue(answer.waitForExistence(timeout: 60), "Keine Frage \(question)")
            if question == 1 { shoot("65-tagesquiz-frage") }
            answer.tap()
            if question == 1 {
                press("frage-melden")
                XCTAssertTrue(app.staticTexts["Danke! Wir prüfen die Frage und sagen dir Bescheid."].waitForExistence(timeout: 60))
            }
            tap("Weiter")
        }
        XCTAssertTrue(app.buttons["Ergebnis teilen"].waitForExistence(timeout: 10))
        shoot("66-tagesquiz-ergebnis")
        tap("Zum Start")
        shoot("67-start-nach-tagesquiz")
        tap("Statistik")
        app.swipeUp()
        shoot("68-kulturpass")
    }

    @MainActor
    func testFamilienrunde() {
        app.launch()
        press("familienrunde")
        shoot("70-familie")
        press("familie-los")
        for turn in 1...10 {
            if turn == 3 { shoot("71-familie-uebergabe") }
            press("bereit")
            if turn == 4 {
                // Die Runde übersteht das Beenden der App.
                app.terminate()
                app.launchArguments.removeFirst()
                app.launch()
                press("familienrunde")
            }
            press("antwort-0")
            if turn == 1 { shoot("72-familie-loesung") }
            tap("Weiter")
        }
        XCTAssertTrue(app.buttons["Noch eine Runde"].waitForExistence(timeout: 10))
        shoot("73-familie-ergebnis")
    }

    /// Türkei wählen und die erste Frage dazu sehen
    @MainActor
    func testLaenderquiz() {
        app.launch()
        press("neues-spiel")
        press("land")
        XCTAssertTrue(app.buttons["land-tr"].waitForExistence(timeout: 10))
        shoot("60-laender")
        press("land-tr")
        XCTAssertTrue(app.buttons["los"].waitForExistence(timeout: 10))
        shoot("61-land-gewaehlt")
        press("los")
        XCTAssertTrue(app.staticTexts["🇹🇷 Türkei"].waitForExistence(timeout: 10))
        shoot("62-land-kategorie")
        press("kategorie-0")
        XCTAssertTrue(app.buttons["antwort-0"].waitForExistence(timeout: 10))
        shoot("63-land-frage")
    }

    /// Die Feier für eine neue Perle, sie bleibt für das Bild stehen.
    @MainActor
    func testPerle() {
        app.launchArguments.append("-perleZeigen")
        app.launch()
        XCTAssertTrue(app.buttons["neues-spiel"].waitForExistence(timeout: 15))
        shoot("28-perle")
    }

    @MainActor
    private func press(_ identifier: String) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 15), "Knopf fehlt: \(identifier)")
        button.tap()
    }

    /// Nach einem App-Abbruch geht es bei derselben Frage weiter.
    @MainActor
    func testFortsetzenNachAbbruch() {
        app.launch()
        press("neues-spiel")
        tap("Los geht’s")
        app.buttons["kategorie-0"].tap()
        let answer = app.buttons["antwort-0"]
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        let label = answer.label
        app.terminate()

        app.launchArguments.removeFirst()
        app.launch()
        tap("Weiterspielen")
        XCTAssertTrue(answer.waitForExistence(timeout: 10))
        XCTAssertEqual(answer.label, label)
    }

    @MainActor
    func testZeitablauf() {
        app.launch()
        press("neues-spiel")
        tap("Los geht’s")
        app.buttons["kategorie-0"].tap()
        XCTAssertTrue(app.buttons["Weiter"].waitForExistence(timeout: 30))
    }

    @MainActor
    func testGrosseSchrift() {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        shoot("10-grosse-schrift-start")
        press("neues-spiel")
        tap("Los geht’s")
        let category = app.buttons["kategorie-0"]
        XCTAssertTrue(category.waitForExistence(timeout: 10))
        category.tap()
        XCTAssertTrue(app.buttons["antwort-0"].waitForExistence(timeout: 10))
        shoot("11-grosse-schrift-frage")
    }

    /// Läuft gegen den echten Server auf diesem Mac, mit dem Prüfkonto und dem Testgegner.
    @MainActor
    func testKontoDuellUndChat() {
        app.launch()
        tap("Duelle gegen Menschen")
        let email = app.textFields["E-Mail-Adresse"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        shoot("12-anmelden")
        email.tap()
        email.typeText("pruefung@quizkrake.invalid\n")

        let code = app.textFields["Code"]
        XCTAssertTrue(code.waitForExistence(timeout: 60))
        code.tap()
        code.typeText("000000")
        tap("Anmelden")
        XCTAssertTrue(app.staticTexts["Der Code stimmt nicht oder ist abgelaufen."].waitForExistence(timeout: 60))
        code.tap()
        code.typeText("428193")
        shoot("13-code")
        tap("Anmelden")

        let name = app.textFields["Spielername"]
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        XCTAssertFalse(app.buttons["Speichern"].isEnabled)
        name.tap()
        name.typeText("Tintenfisch\n")
        tap("16 Jahre oder älter")
        choose("Gastronomie und Hotel", in: "Beruf")
        choose("Keine Angabe", in: "Geschlecht")
        shoot("14-profil")
        // Die Interessen liegen weiter unten und entstehen erst beim Scrollen.
        for _ in 1...4 where !app.buttons["Kochen"].exists { app.swipeUp() }
        tap("Kochen")
        tap("Speichern")

        XCTAssertTrue(app.buttons["Einverstanden"].waitForExistence(timeout: 60))
        shoot("16-regeln")
        tap("Einverstanden")
        tap("Neues Duell")
        shoot("17-neues-duell")
        tap("Testgegner (Computer)")

        let revenge = app.buttons["Revanche"]
        let category = app.buttons["kategorie-0"]
        var hasShownChat = false
        for _ in 1...5 {
            if category.waitForExistence(timeout: 60) {
                if !hasShownChat { shoot("18-duell-kategorie") }
                category.tap()
                playRound(shooting: !hasShownChat)
            }
            // Danach hat der Testgegner schon gespielt, seine nächste Runde wartet.
            let play = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Runde ' AND label ENDSWITH ' spielen'")).firstMatch
            if play.waitForExistence(timeout: 5) {
                play.tap()
                playRound(shooting: false)
            }
            if !hasShownChat {
                shoot("20-duell-stand")
                chat()
                hasShownChat = true
            }
            if revenge.exists { break }
        }
        XCTAssertTrue(revenge.waitForExistence(timeout: 60))
        shoot("23-duell-ergebnis")
        tap("Zurück")
        XCTAssertTrue(app.staticTexts["Beendet"].waitForExistence(timeout: 60))
        shoot("24-duelle")
        tap("Zurück")

        tap("Einstellungen")
        XCTAssertTrue(app.switches["Chat mit Gegnern"].waitForExistence(timeout: 10))
        shoot("25-app-einstellungen")
        tap("Zurück")
        tap("Mein Konto")
        XCTAssertTrue(app.staticTexts["Tintenfisch"].waitForExistence(timeout: 10))
        shoot("15-konto")
        tap("Konto löschen")
        tap("Endgültig löschen")
        XCTAssertTrue(email.waitForExistence(timeout: 60))
    }

    @MainActor
    private func playRound(shooting: Bool) {
        for question in 1...3 {
            let answer = app.buttons["antwort-0"]
            // Der Testgegner spritzt einmal Tinte. Solange sie da ist, gibt es keine Antworten.
            let ink = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Tinte von '")).firstMatch
            let deadline = Date.now.addingTimeInterval(60)
            while !answer.exists, !ink.exists, Date.now < deadline { Thread.sleep(forTimeInterval: 0.2) }
            if !answer.exists, ink.exists { shoot("26-tinte") }
            XCTAssertTrue(answer.waitForExistence(timeout: 60), "Keine Frage \(question)")
            let isFree = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: answer)
            wait(for: [isFree], timeout: 30)
            answer.tap()
            XCTAssertTrue(app.buttons["Weiter"].waitForExistence(timeout: 60))
            if shooting, question == 1 { shoot("19-duell-loesung") }
            tap("Weiter")
            // Bis die nächste Frage geladen ist, steht noch die alte da.
            XCTAssertTrue(app.buttons["Weiter"].waitForNonExistence(timeout: 60))
        }
    }

    @MainActor
    private func chat() {
        tap("Chat")
        tap("Viel Glück!")
        tap("Freien Chat erlauben")
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "placeholderValue == 'Nachricht'")).firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 60))
        field.tap()
        field.typeText("Schau auf www.beispiel.de")
        tap("Senden")
        XCTAssertTrue(app.staticTexts["Links, E-Mail-Adressen und Telefonnummern sind hier nicht erlaubt."].waitForExistence(timeout: 60))
        shoot("21-chat")
        tap("Mehr")
        tap("Spieler melden")
        XCTAssertTrue(app.buttons["Belästigung"].waitForExistence(timeout: 10))
        shoot("22-melden")
        tap("Belästigung")
        tap("Fertig")
        tap("Zurück")
    }

    @MainActor
    private func choose(_ option: String, in menu: String) {
        tap(menu)
        tap(option)
    }

    @MainActor
    private func tap(_ label: String) {
        let button = app.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 60), "Knopf fehlt: \(label)")
        button.tap()
    }

    @MainActor
    private func shoot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
