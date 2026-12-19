' Normalizes one successful JSON catalog page; it never performs I/O.
' Caller must scope results and cache keys by provider, server, and user.
function NormalizeCatalog(provider as String, payload as Dynamic) as Object
    result = { ok: false, items: [], skipped: 0, total: invalid }
    provider = LCase(provider)
    if not CatalogIsObject(payload) then return result

    plex = provider = "plex"
    if plex
        container = payload.MediaContainer
        if not CatalogIsObject(container) then return result
        rawItems = container.Metadata
        result.total = CatalogWhole(container.totalSize)
        if rawItems = invalid and CatalogWhole(container.size) = 0 then rawItems = []
    else if provider = "jellyfin" or provider = "emby"
        rawItems = payload.Items
        result.total = CatalogWhole(payload.TotalRecordCount)
    else
        return result
    end if
    if not CatalogIsArray(rawItems) then return result

    for each raw in rawItems
        item = CatalogItem(provider, plex, raw)
        if item = invalid
            result.skipped++
        else
            result.items.Push(item)
        end if
    end for
    result.ok = true
    return result
end function

function CatalogItem(provider as String, plex as Boolean, raw as Dynamic) as Dynamic
    if not CatalogIsObject(raw) then return invalid
    if plex
        id = CatalogString(raw.ratingKey)
        if id = "" and CatalogWhole(raw.ratingKey) <> invalid then id = StrI(raw.ratingKey).Trim()
        title = CatalogString(raw.title)
        kind = LCase(CatalogString(raw.type))
        if kind = "show" then kind = "series"
        year = CatalogWhole(raw.year)
        summary = CatalogString(raw.summary)
        artwork = CatalogString(raw.thumb)
    else
        id = CatalogString(raw.Id)
        title = CatalogString(raw.Name)
        kind = LCase(CatalogString(raw.Type))
        year = CatalogWhole(raw.ProductionYear)
        summary = CatalogString(raw.Overview)
        artwork = ""
        if CatalogIsObject(raw.ImageTags) then artwork = CatalogString(raw.ImageTags.Primary)
    end if
    if id = "" or title = "" then return invalid
    if kind <> "movie" and kind <> "series" and kind <> "season" and kind <> "episode" then return invalid
    ' Artwork is an opaque reference only. A provider fetcher must verify the
    ' requested origin and must never forward its authorization to another host.
    return { provider: provider, id: id, kind: kind, title: title, year: year, summary: summary, artworkRef: artwork }
end function

function CatalogIsObject(value as Dynamic) as Boolean
    return type(value) = "roAssociativeArray"
end function

function CatalogIsArray(value as Dynamic) as Boolean
    return type(value) = "roArray"
end function

function CatalogString(value as Dynamic) as String
    if type(value) = "String" or type(value) = "roString" then return value.Trim()
    return ""
end function

function CatalogWhole(value as Dynamic) as Dynamic
    t = type(value)
    if t = "Integer" or t = "LongInteger" or t = "roInt" or t = "roLongInteger"
        if value >= 0 then return value
    end if
    return invalid
end function
