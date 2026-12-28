import Foundation

/// The navigation names and shapes known to Mitra. A shape is evidence only
/// inside a control that already passed the Accessibility checks.
enum NavigationVocabulary {
  static let symbols = [
    "Home":["house","house.fill"], "Search":["magnifyingglass"],
    "Favorites":["heart","heart.fill","star","star.fill"],
    "Library":["books.vertical","books.vertical.fill"],
    "Bookmarks":["bookmark","bookmark.fill"], "Recents":["clock","clock.fill"],
    "History":["clock.arrow.circlepath"], "Inbox":["tray","tray.fill"],
    "Downloads":["arrow.down.circle","arrow.down.circle.fill"],
    "Photos":["photo","photo.fill"], "Songs":["music.note"],
    "Albums":["square.stack"], "Artists":["music.mic"], "Playlists":["music.note.list"],
    "Radio":["radio"], "Explore":["safari"], "Browse":["square.grid.2x2"],
    "Network":["network"], "Memory":["memorychip"], "CPU":["cpu"],
    "Disk":["internaldrive"], "Energy":["bolt","bolt.fill"], "Videos":["film"],
    "Files":["folder","folder.fill"], "Documents":["doc.text"], "Calendar":["calendar"],
    "Messages":["bubble.left"], "Contacts":["person.2"], "Tags":["tag"],
    "Charts":["chart.bar"], "Locations":["map"], "Lists":["list.bullet"],
    "Notifications":["bell"], "Mail":["envelope"], "Globe":["globe"],
    // Rejection examples only. Never authorize a click from these shapes.
    "":["trash","trash.fill","square.and.arrow.up","gearshape","plus","xmark","checkmark",
        "minus.circle","plus.circle","ellipsis.circle","magnifyingglass.circle","person",
        "power","power.circle","stop.circle","xmark.circle","lock","pause.circle","record.circle",
        "play","paperplane","pencil","mic","cart","creditcard","arrow.up.circle",
        "arrow.up.circle.fill","xmark.circle.fill","plus.circle.fill","stop.circle.fill",
        "minus.circle.fill","checkmark.circle.fill","play.circle.fill","power.circle.fill"]
  ]
  private static let labels = Dictionary(uniqueKeysWithValues:
    (symbols.keys.filter { !$0.isEmpty } + ["Favourites","Discover","Overview","Collections",
      "Podcasts","Today","All","American English","British English"]).map { ($0.lowercased(),$0) })

  // Interpret spoken descriptions on input only. Do not broaden what counts
  // as an exact accessible name or use instructions found inside a window.
  private static let phrases = [
    "magnifying glass":"Search", "house":"Home", "heart":"Favorites", "star":"Favorites",
    "recent items":"Recents", "recent files":"Recents", "my downloads":"Downloads",
    "music notes":"Songs", "music note":"Songs", "bell":"Notifications",
    "folder":"Files", "envelope":"Mail", "film strip":"Videos", "lightning bolt":"Energy"
  ]
  static func resolve(_ input:String, literal:Bool) -> String? {
    let name = input.lowercased()
    return labels[name] ?? (literal ? nil : phrases[name])
  }
}
