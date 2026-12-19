import Foundation
import Testing
@testable import DashboardCore

@Suite struct MediaLookupTests {
    private func publisher(_ value: String) -> String? {
        Infobox("{{Short description|x}}\n{{Infobox video game\n| title = A\n| publisher = \(value)\n| released = 2016\n}}\nText")?.publisher
    }

    @Test func readsPublishers() {
        #expect(publisher("[[Activision]]") == "Activision")
        #expect(publisher("[[Atari, Inc. (1993–present)|Atari]]<br />[[Beamdog]]<br />[[Skybound Entertainment|Skybound Games]] (consoles)") == "Atari, Beamdog")
        #expect(publisher("{{vgrelease|JP|[[The Pokémon Company]]|WW|[[Nintendo]]}}") == "Nintendo")
        #expect(publisher("{{Unbulleted list|[[Black Isle Studios]]|[[Interplay Entertainment]]|[[Japan|JP]]: [[Sega]]}}") == "Black Isle Studios, Interplay Entertainment")
        #expect(publisher("{{Collapsible list|title={{nobold|[[Capcom]]}}|'''Windows'''{{Video game release|JP|Capcom|NA/PAL|[[Ubisoft]]}}}}") == "Capcom")
        #expect(publisher("[[Bandai Namco Entertainment]]{{Video game release|JP|FromSoftware}}") == "Bandai Namco Entertainment")
        #expect(publisher("{{Video game release|JP|FromSoftware}}") == "FromSoftware")
        #expect(publisher("id Software{{efn|Ports by [[Activision]]}}") == "id Software")
        #expect(publisher("{{Unbulleted list\n|  | Mojang Studios{{efn|On [[PS3]], Sony.<ref name=\"a\">{{Cite web |publisher=[[IGN]]}}</ref>}}\n}}") == "Mojang Studios")
        #expect(publisher("[[505 Games]]<ref>{{cite web |publisher=[[IGN]]}}</ref><br />DiP Interactive<small> (DS)</small><ref name=\"x\"/>") == "505 Games")
        #expect(publisher("Broderbund (''[[#Ports|see Ports]]'')") == "Broderbund")
        #expect(Infobox("{{Infobox video game series\n| publisher = X\n}}") == nil)
    }

    private func wikipedia(_ titles: [String]) throws -> Data {
        let box = "{{Infobox video game\n| publisher = P\n| image = A b.jpg\n}}"
        let pages = titles.enumerated().map { index, title in
            ["pageid": index + 1, "index": index + 1, "title": title, "description": "2016 video game",
             "revisions": [["slots": ["main": ["content": box]]]]] as [String: Any]
        }
        return try JSONSerialization.data(withJSONObject: ["query": ["pages": pages]])
    }

    @Test func fillsGamesOnlyWhenSure() throws {
        let clear = try MediaLookup.games(from: wikipedia(["Hades II", "Hades (video game)"]), title: "hades")
        #expect(clear.best?.title == "Hades")
        #expect(clear.best?.year == 2016)
        #expect(clear.best?.coverURL?.absoluteString == "https://en.wikipedia.org/wiki/Special:FilePath/A%20b%2Ejpg?width=600")
        #expect(clear.matches.map(\.title) == ["Hades", "Hades II"])
        #expect(try MediaLookup.games(from: wikipedia(["Prey (2006 video game)", "Prey (2017 video game)"]), title: "Prey").best == nil)
        // The other God of War wasn't in the results, but the year gives it away.
        #expect(try MediaLookup.games(from: wikipedia(["God of War (2018 video game)"]), title: "God of War").best == nil)
        #expect(try MediaLookup.games(from: wikipedia(["Halo 3"]), title: "Halo").best == nil)
        #expect(try MediaLookup.games(from: Data(#"{"batchcomplete":true}"#.utf8), title: "x").matches.isEmpty)
    }

    @Test func findsBooksByTheirEnglishEdition() throws {
        let docs = #"{"docs":[{"key":"a","title":"嫌われる勇気","author_name":["Ichirō Kishimi","Fumitake Koga"],"edition_count":17,"cover_i":1,"editions":{"docs":[{"title":"The Courage to be Disliked","cover_i":2}]}},{"key":"b","title":"The Courage to Be Disliked","author_name":["Namita Gokhale"],"edition_count":1,"cover_i":3,"editions":{"docs":[{"title":"Never Never Land","cover_i":3}]}},{"key":"c","title":"Children of Dune","edition_count":77,"editions":{"docs":[{"title":"Children of Dune (Dune Chronicles, Book 3)"}]}}]}"#
        let found = try MediaLookup.books(from: Data(docs.utf8), title: "the courage to be disliked")
        #expect(found.best?.creator == "Ichirō Kishimi, Fumitake Koga")
        #expect(found.best?.title == "The Courage to be Disliked")
        #expect(found.best?.coverURL?.lastPathComponent == "2-L.jpg")
        #expect(found.matches.last?.title == "Children of Dune")
        #expect(MediaLookup.capitalized("courage to be disliked") == "Courage to Be Disliked")
        #expect(MediaLookup.capitalized("The Courage to be Disliked") == "The Courage to be Disliked")
    }

    @Test func fillsBooksOnlyWhenSure() throws {
        func books(_ docs: String, _ title: String) throws -> LookupResult { try MediaLookup.books(from: Data("{\"docs\":[\(docs)]}".utf8), title: title) }
        let code = #"{"key":"a","title":"Clean Code","author_name":["Elijah Lewis"],"edition_count":1},{"key":"b","title":"Clean Code","author_name":["Robert C. Martin"],"edition_count":13,"cover_i":7}"#
        #expect(try books(code, "clean code").best?.creator == "Robert C. Martin")
        let close = #"{"key":"a","title":"Tomorrow, and Tomorrow","author_name":["A"],"edition_count":17},{"key":"b","title":"Tomorrow and tomorrow","author_name":["B"],"edition_count":5}"#
        #expect(try books(close, "Tomorrow and Tomorrow").best == nil)
        #expect(try books(#"{"key":"a","title":"Summary of Dune"}"#, "Dune").matches.isEmpty)
    }

    @Test func readsSteam() {
        let data = Data(#"{"5":{"success":true,"data":{"type":"game","name":"Tiny Game®","publishers":["Me"],"release_date":{"date":"Mar 24, 2025"}}}}"#.utf8)
        let game = MediaLookup.steamGame(from: data, id: 5)
        #expect(game?.title == "Tiny Game" && game?.creator == "Me" && game?.year == 2025)
        #expect(MediaLookup.steamGame(from: Data(#"{"5":{"success":true,"data":{"type":"dlc","name":"Pack"}}}"#.utf8), id: 5) == nil)
    }

    @Test func comparesTitlesLoosely() {
        #expect(MediaLookup.key("The Last of Us Part II") == MediaLookup.key("the last of us part 2"))
        #expect(MediaLookup.key("Baldur’s Gate 3") == MediaLookup.key("baldurs gate III"))
        #expect(MediaLookup.key("Call of Duty®: Infinite Warfare") == MediaLookup.key("Call Of Duty Infinite Warfare"))
        #expect(MediaLookup.key("Pokémon Emerald") == MediaLookup.key("pokemon emerald"))
    }

    private func tvmaze(_ shows: [(Int, String, String)]) throws -> Data {
        try JSONSerialization.data(withJSONObject: shows.map { id, name, premiered in
            ["score": 1, "show": ["id": id, "name": name, "premiered": premiered, "network": ["name": "AMC"],
                                  "image": ["medium": "https://static.tvmaze.com/m.jpg", "original": "https://static.tvmaze.com/o.jpg"]]]
        })
    }

    @Test func fillsShowsOnlyWhenOneHasTheName() throws {
        let one = try MediaLookup.shows(from: tvmaze([(27845, "Breaking Bad: Original Minisodes", "2009-02-17"), (169, "Breaking Bad", "2008-01-20")]), title: "breaking bad")
        #expect(one.best?.id == "tvmaze-169")
        #expect(one.best?.year == 2008)
        #expect(one.best?.detail == "AMC")
        #expect(one.best?.coverURL?.absoluteString == "https://static.tvmaze.com/o.jpg")
        #expect(one.matches.map(\.title) == ["Breaking Bad", "Breaking Bad: Original Minisodes"])
        // A remake shares the name, so the user picks.
        let two = try MediaLookup.shows(from: tvmaze([(37336, "Shōgun", "2024-02-27"), (10460, "Shōgun", "1980-09-15")]), title: "Shogun")
        #expect(two.best == nil)
        #expect(two.matches.count == 2)
    }

    @Test func readsShowCreators() throws {
        let crew = try JSONSerialization.data(withJSONObject: [
            ["type": "Executive Producer", "person": ["name": "Mark Johnson"]],
            ["type": "Creator", "person": ["name": "Vince Gilligan"]],
            ["type": "Creator", "person": ["name": "Vince Gilligan"]],
        ])
        #expect(MediaLookup.creators(crew) == "Vince Gilligan")
        #expect(MediaLookup.creators(Data("[]".utf8)) == "")
    }
}
