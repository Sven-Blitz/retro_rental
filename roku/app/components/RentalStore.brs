sub init()
    m.store = m.top.FindNode("store")
    m.shelf = m.top.FindNode("shelf")
    m.aisleLabel = m.top.FindNode("aisle")
    m.titleLabel = m.top.FindNode("titleLabel")
    m.hint = m.top.FindNode("hint")
    m.detail = m.top.FindNode("detail")
    m.detailTitle = m.top.FindNode("detailTitle")
    m.detailText = m.top.FindNode("detailText")
    m.detailAction = m.top.FindNode("detailAction")
    m.player = m.top.FindNode("player")
    m.player.ObserveField("state", "onVideoState")
    m.aisle = 0
    m.selection = 1
    m.mode = "store"

    ' Public playback fixture only; no server details or account data.
    m.aisles = [
        { name: "STAFF PICKS", items: [
            { title: "After Closing", short: "AFTER\nCLOSING", color: "0x754F7CFF", url: "" }
            { title: "Big Buck Bunny", short: "BIG BUCK\nBUNNY", color: "0x17615CFF", url: "https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8" }
            { title: "Late Return", short: "LATE\nRETURN", color: "0x8B4E44FF", url: "" }
        ] }
        { name: "NEW RELEASES", items: [
            { title: "Night Aisle", short: "NIGHT\nAISLE", color: "0x4C6282FF", url: "" }
            { title: "Weekend Rental", short: "WEEKEND\nRENTAL", color: "0x795347FF", url: "" }
            { title: "Last Copy", short: "LAST\nCOPY", color: "0x6A415BFF", url: "" }
        ] }
    ]
    ' Far cases render first so nearer cases can overlap them.
    m.cardNodes = []
    for i = 0 to 2
        g = m.shelf.CreateChild("Group")
        edge = addRectangle(g, 226, 299, "0xFFD682FF", [0,0])
        backing = addRectangle(g, 218, 291, "0x0E1728FF", [4,4])
        front = addRectangle(g, 194, 270, "0x000000FF", [16,14])
        stripe = addRectangle(g, 194, 24, "0x111B2FFF", [16,247])
        nameLabel = g.CreateChild("Label")
        nameLabel.translation = [25,57]
        nameLabel.width = 176
        nameLabel.height = 135
        nameLabel.wrap = true
        nameLabel.horizAlign = "center"
        nameLabel.vertAlign = "center"
        nameLabel.font = "font:MediumBoldSystemFont"
        nameLabel.color = "0xFFFFFFFF"
        m.cardNodes.Push({ group: g, border: edge, front: front, label: nameLabel })
    end for
    renderShelf()
    m.top.SetFocus(true)
end sub

function addRectangle(parent as Object, w as Integer, h as Integer, tint as String, position as Object) as Object
    rect = parent.CreateChild("Rectangle")
    rect.width = w
    rect.height = h
    rect.color = tint
    rect.translation = position
    return rect
end function

sub renderShelf()
    aisle = m.aisles[m.aisle]
    chosen = aisle.items[m.selection]
    m.aisleLabel.text = aisle.name + "  /  ROKU PREVIEW"
    m.titleLabel.text = chosen.title
    m.hint.text = "LEFT / RIGHT: browse cases    UP / DOWN: change rack    OK: details"

    ' Each card is a SceneGraph layer. Scale and vertical placement fake depth
    ' without using a 3D renderer or creating new nodes as the focus moves.
    order = []
    for i = 0 to 2
        if i <> m.selection then order.Push(i)
    end for
    order.Push(m.selection)
    for i = 0 to 2
        itemIndex = order[i]
        item = aisle.items[itemIndex]
        node = m.cardNodes[i]
        delta = itemIndex - m.selection
        s = 1.0 - 0.18 * abs(delta)
        x = 640 - 113 * s + 259 * delta
        y = 212 + 55 * abs(delta)
        node.group.translation = [x,y]
        node.group.scale = [s,s]
        node.front.color = item.color
        node.label.text = item.short.Replace("\n", Chr(10))
        node.border.opacity = 0.32
        if delta = 0 then node.border.opacity = 1.0
    end for
end sub

sub openDetail()
    item = m.aisles[m.aisle].items[m.selection]
    m.mode = "detail"
    m.detailTitle.text = item.title
    if item.url <> ""
        m.detailText.text = "Public HLS sample. This test opens Roku's native player; it does not use a Plex account."
        m.detailAction.text = "OK: play test video    BACK: return to rack"
    else
        m.detailText.text = "This fictional case is a shelf-layout sample and has no video."
        m.detailAction.text = "BACK: return to rack"
    end if
    m.detail.visible = true
end sub

sub startVideo()
    item = m.aisles[m.aisle].items[m.selection]
    if item.url = "" then return
    content = CreateObject("roSGNode", "ContentNode")
    content.title = item.title
    content.url = item.url
    content.streamFormat = "hls"

    m.mode = "video"
    m.detail.visible = false
    m.store.visible = false
    m.player.content = content
    m.player.visible = true
    m.player.SetFocus(true)
    m.player.control = "play"
end sub

sub onVideoState()
    if m.mode <> "video" then return
    state = m.player.state
    if state = "error"
        leaveVideo(true)
    else if state = "finished" or state = "stopped"
        leaveVideo(false)
    end if
end sub

sub leaveVideo(failed as Boolean)
    ' Change mode before stop so the Video state callback cannot reopen details.
    m.mode = "detail"
    m.player.control = "stop"
    m.player.visible = false
    m.store.visible = true
    m.top.SetFocus(true)
    openDetail()
    if failed then m.detailText.text = "The sample could not play. Check the Roku's internet connection or try again."
end sub

function onKeyEvent(key as String, press as Boolean) as Boolean
    if not press then return false
    if m.mode = "video"
        if key = "back"
            leaveVideo(false)
            return true
        end if
        return false
    end if

    if m.mode = "detail"
        if key = "back"
            m.detail.visible = false
            m.mode = "store"
            return true
        else if key = "OK" or key = "ok"
            startVideo()
            return true
        end if
        return false
    end if

    if key = "left" or key = "right"
        if key = "left"
            m.selection = m.selection - 1
        else
            m.selection = m.selection + 1
        end if
        m.selection = (m.selection + 3) mod 3
        renderShelf()
        return true
    else if key = "up" or key = "down"
        change = 1
        if key = "up" then change = -1
        count = m.aisles.Count()
        m.aisle = (m.aisle + change + count) mod count
        m.selection = 1
        renderShelf()
        return true
    else if key = "OK" or key = "ok"
        openDetail()
        return true
    end if
    return false
end function
