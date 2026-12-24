import XCTest

final class SoloGameUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-frischerStart", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
    }

    @MainActor
    func testKomplettesSpiel() {
        app.launch()
        shoot("01-start")
        tap("Neues Spiel gegen Computer")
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
            if round == 1 { shoot("06-runde") }
            tap(round < 5 ? "Nächste Runde" : "Zum Ergebnis")
        }
        XCTAssertTrue(app.buttons["Revanche"].waitForExistence(timeout: 10))
        shoot("08-ergebnis")
        tap("Zum Start")
        tap("Statistik")
        shoot("09-statistik")
    }

    /// Nach einem App-Abbruch geht es bei derselben Frage weiter.
    @MainActor
    func testFortsetzenNachAbbruch() {
        app.launch()
        tap("Neues Spiel gegen Computer")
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
        tap("Neues Spiel gegen Computer")
        tap("Los geht’s")
        app.buttons["kategorie-0"].tap()
        XCTAssertTrue(app.buttons["Weiter"].waitForExistence(timeout: 30))
    }

    @MainActor
    func testGrosseSchrift() {
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        shoot("10-grosse-schrift-start")
        tap("Neues Spiel gegen Computer")
        tap("Los geht’s")
        let category = app.buttons["kategorie-0"]
        XCTAssertTrue(category.waitForExistence(timeout: 10))
        category.tap()
        XCTAssertTrue(app.buttons["antwort-0"].waitForExistence(timeout: 10))
        shoot("11-grosse-schrift-frage")
    }

    @MainActor
    private func tap(_ label: String) {
        let button = app.buttons[label]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Knopf fehlt: \(label)")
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
