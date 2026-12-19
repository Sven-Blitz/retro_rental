sub Main()
    p = NormalizeCatalog("plex", { MediaContainer: { totalSize: 10, size: 3, Metadata: [
        { ratingKey: 7, title: "  Movie ", type: "movie", year: 2024, summary: "Plot", thumb: "/library/metadata/7/thumb" }
        { ratingKey: "8", title: "Series", type: "show" }
        { ratingKey: "9", title: "Album", type: "album" }
    ] } })
    AssertCatalog(p.ok and p.total = 10 and p.skipped = 1 and p.items.Count() = 2, "Plex page")
    AssertCatalog(p.items[0].id = "7" and p.items[0].title = "Movie" and p.items[0].artworkRef = "/library/metadata/7/thumb", "Plex movie")
    AssertCatalog(p.items[1].kind = "series", "Plex maps show to series")

    for each server in ["jellyfin", "emby"]
        page = NormalizeCatalog(server, { TotalRecordCount: 3, Items: [
            { Id: "r1", Name: "Pilot", Type: "Episode", ProductionYear: 2025, Overview: "Pilot plot", ImageTags: { Primary: "tag" } }
            { Id: "r2", Name: "Season One", Type: "Season" }
            { Name: "Missing identifier", Type: "Movie" }
        ] })
        AssertCatalog(page.ok and page.total = 3 and page.items.Count() = 2 and page.skipped = 1, server + " page")
        AssertCatalog(page.items[0].provider = server and page.items[0].kind = "episode" and page.items[0].id = "r1" and page.items[0].artworkRef = "tag", server + " episode")
        AssertCatalog(page.items[1].kind = "season" and page.items[1].year = invalid, server + " season")
    end for

    AssertCatalog(NormalizeCatalog("plex", { MediaContainer: {size: 0} }).ok, "empty Plex catalog")
    AssertCatalog(NormalizeCatalog("emby", { Items: [], TotalRecordCount: 0 }).ok, "empty Emby catalog")
    AssertCatalog(not NormalizeCatalog("jellyfin", { Error: "Unauthorized" }).ok, "invalid Jellyfin response is not empty success")
    AssertCatalog(not NormalizeCatalog("plex", "not a JSON object").ok, "invalid Plex response")
    AssertCatalog(not NormalizeCatalog("unsupported", {Items: []}).ok, "unknown provider")
    print "ROKU_CATALOG_FIXTURES_OK"
end sub

sub AssertCatalog(condition as Boolean, label as String)
    if not condition
        print "FAILED: "; label
        stop
    end if
end sub
