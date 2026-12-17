import XCTest

final class CatalogSmokeTests: XCTestCase {
    func testSearchFromHomeOpensMotionFilmDetail() {
        continueAfterFailure = false
        let app = launchWithDemoCatalog()
        openSearch(in: app)
        search("运动", in: app)

        let motionFilm = app.buttons["catalog-film-1"]
        XCTAssertTrue(motionFilm.waitForExistence(timeout: 5))
        motionFilm.tap()

        let title = app.staticTexts["film-detail-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "运动图样")
    }

    func testEpisodeSelectionAndFavoritePersistence() {
        continueAfterFailure = false
        let app = launchWithDemoCatalog()
        XCTAssertTrue(app.buttons["catalog-open-search"].waitForExistence(timeout: 10))
        capture("01-home")

        openSearch(in: app)
        search("图样", in: app)
        let collection = app.buttons["catalog-film-3"]
        XCTAssertTrue(collection.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["catalog-film-1"].exists)
        capture("02-search")
        collection.tap()

        let title = app.staticTexts["film-detail-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.label, "图样合集")
        capture("03-detail")

        let favorite = app.buttons["film-favorite"]
        XCTAssertTrue(favorite.exists)
        if favorite.label == "收藏影片" {
            favorite.tap()
        }
        XCTAssertEqual(favorite.label, "取消收藏")

        let episodePicker = app.buttons["film-episode-picker"]
        XCTAssertTrue(episodePicker.waitForExistence(timeout: 5))
        episodePicker.tap()
        let secondEpisode = app.buttons["film-episode-panel-1"]
        XCTAssertTrue(secondEpisode.waitForExistence(timeout: 5))
        XCTAssertEqual(secondEpisode.label, "第 2 集")
        capture("04-episodes")
        secondEpisode.tap()

        let activeEpisode = app.buttons["film-episode-1"]
        let episodeIsSelected = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND selected == true"), object: activeEpisode
        )
        XCTAssertEqual(XCTWaiter.wait(for: [episodeIsSelected], timeout: 10), .completed)

        let playPause = app.buttons["player-play-pause"]
        XCTAssertTrue(playPause.waitForExistence(timeout: 10))
        let previous = app.buttons["上一集"]
        let next = app.buttons["下一集"]
        let episodes = app.buttons["player-episode-picker"]
        XCTAssertTrue(previous.exists && next.exists && episodes.exists)
        XCTAssertLessThan(previous.frame.midX, playPause.frame.midX)
        XCTAssertLessThan(playPause.frame.midX, next.frame.midX)
        XCTAssertLessThan(next.frame.midX, episodes.frame.midX)
        XCTAssertTrue(app.buttons["全屏"].exists)
        XCTAssertTrue(app.buttons["横屏全屏"].exists)
        capture("06-playback-controls")

        app.terminate()
        app.launch()
        let profileTab = app.tabBars.buttons["我的"]
        XCTAssertTrue(profileTab.waitForExistence(timeout: 10))
        profileTab.tap()
        let favorites = app.buttons["catalog-profile-favorites"]
        XCTAssertTrue(favorites.waitForExistence(timeout: 5))
        capture("05-profile")
        favorites.tap()
        XCTAssertTrue(app.buttons["catalog-film-3"].waitForExistence(timeout: 5))
    }

    private func launchWithDemoCatalog() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-screenlight.catalog.usesRemote", "NO", "-screenlight.autoContinue", "NO"]
        app.launch()
        return app
    }

    private func openSearch(in app: XCUIApplication) {
        let openSearch = app.buttons["catalog-open-search"]
        XCTAssertTrue(openSearch.waitForExistence(timeout: 10))
        openSearch.tap()
    }

    private func search(_ query: String, in app: XCUIApplication) {
        let searchField = app.textFields["catalog-search-field"]
        XCTAssertTrue(searchField.waitForExistence(timeout: 5))
        let colorFilm = app.buttons["catalog-film-2"]
        XCTAssertTrue(colorFilm.waitForExistence(timeout: 5))
        searchField.tap()
        searchField.typeText(query)
        XCTAssertEqual(searchField.value as? String, query)
        app.buttons["catalog-submit-search"].tap()
        let colorFilmIsFiltered = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: colorFilm
        )
        XCTAssertEqual(XCTWaiter.wait(for: [colorFilmIsFiltered], timeout: 5), .completed)
    }

    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
