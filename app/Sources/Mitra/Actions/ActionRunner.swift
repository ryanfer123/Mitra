// Carries out what the helper asks for with app.do, after asking ActionPolicy (MitraCore) whether it
// may. A risky action shows a card and answers "waiting" at once; what the user then does with the card
// goes back to the helper later as app.outcome. After a click, Mitra then says what came of it.
//
//   app.do ──▶ permission(for:) ──▶ free ─────▶ do it ──────────────────▶ app.did done / failed / …
//                                └─▶ click ───▶ card ──▶ app.did waiting
//                                                 └── click / Cancel / 2 min ──▶ app.outcome
//                                └─▶ refused ─────────────────────────────▶ app.did refused
//
// Never logged: typed text, the clipboard, song names or addresses. Only the kind of action counts.

import AppKit
import MitraCore

@MainActor
final class ActionRunner {
  let typer = TextTyper()
  var hiddenApps: () -> Set<String> = { [] }
  /// What became of a card: a short summary such as "Quit Docker", how it ended, and what it printed.
  var onOutcome: (String, CardOutcome, String?) -> Void = { _, _, _ in }

  /// Changes Mitra's own widgets. AppController connects it to WidgetDesk.
  var changeWidgets: (WidgetChange) -> ActionResult = { _ in ActionResult(.failed) }

  private let cards = ActionCards()
  private let planner = Planner()
  /// Actions the helper gave up on before they started. They never run.
  private var cancelled = Set<String>()

  func cancel(_ id: String) { cancelled.insert(id) }

  /// Esc closes a card as if Cancel was clicked.
  func escape() { cards.dismiss() }

  /// A card is on screen.
  var review: MacTaskView? { cards.review }
  var hasCard: Bool { cards.isShowing }
  /// A card appeared or went.
  var onCardsChanged: @MainActor () -> Void {
    get { cards.onChanged }
    set { cards.onChanged = newValue }
  }

  /// The helper restarted: close any card, and run nothing that was asked before.
  func reset() {
    cards.dismiss()
    cancelled.removeAll()
  }

  func run(id: String, _ action: AppAction) async -> ActionResult {
    if cancelled.remove(id) != nil { return ActionResult(.refused, "It was cancelled.") }
    switch action {
    case .type(let text): return await type(text)
    case .openApp(let name):
      let catalog = await AppControl.installed()
      guard cancelled.remove(id) == nil, !Task.isCancelled else { return ActionResult(.refused) }
      switch AppControl.findInstalled(name, in:catalog) {
      case .found(let app): return await AppControl.open(app, hidden:hiddenApps)
      case .missing(let why): return why
      }
    case .quitApp(let name):
      switch AppControl.quitTarget(name) {
      case .missing(let why): return why
      case .found(let app):
        guard AppCatalog.permits(app.bundleIdentifier, excluding:hiddenApps()) else { return ActionResult(.refused) }
        let shown = app.localizedName ?? name
        guard case .click(let ask) = permission(for:.quitApp(name:shown)) else { return ActionResult(.refused) }
        return askFirst(id:id,ask,summary:"Quit \(shown)",inNotch:true) {
          let result = await AppControl.quit(app,hidden:self.hiddenApps)
          return (result.status == .done ? .done : .failed,result.text)
        }
      }
    case .openSite(let raw, _):
      guard let url = siteURL(raw) else { return ActionResult(.refused, "Mitra only opens web addresses that start with http or https.") }
      if case .free = permission(for: action) { return await AppControl.openSite(url,hidden:hiddenApps) }
      guard case .click(let ask) = permission(for:action) else { return ActionResult(.refused) }
      return askFirst(id: id, ask, summary: "Open a link on \(url.host() ?? "a website")") {
        let result = await AppControl.openSite(url,hidden:self.hiddenApps)
        return (result.status == .done ? .done : .failed,result.text)
      }
    case .playTrack(let trackId, let title): return await AppControl.play(trackId: trackId, title: title)
    case .music(let command): return await AppControl.music(command)
    case .volume(let percent): return await AppControl.setVolume(percent)
    case .windows(let moves): return await WindowMover.arrange(moves, hiddenApps:hiddenApps)
    case .widgets(let change): return changeWidgets(change)
    case .reminder, .event, .meeting, .note, .mailDraft:
      switch PlannerReview.prepare(action) {
      case .failure(let issue): return ActionResult(.refused, issue.reason)
      case .success(let review):
        return askFirst(id: id, review.approval, summary: review.summary, inNotch:true) { [weak self] in
          guard let self else { return (.cancelled, nil) }
          switch await self.planner.apply(review) {
          case .failure(let problem): return (.failed, problem.result.text)
          case .success(let item):
            if let item { self.cards.showDone(item.card, undo: item.undo) }
            return (.done, nil)
          }
        }
      }
    case .readCalendar(let from, let to): return await planner.calendar(from: from, to: to)
    case .readReminders: return await planner.openReminders()
    case .tabs:
      switch await BrowserTabs.all() {
      case .found(let tabs): return ActionResult(.done, tabList(tabs))
      case .missing(let why): return why
      }
    case .goToTab(let query), .closeTab(let query):
      let tabs: [BrowserTab]
      switch await BrowserTabs.all() {
      case .found(let found): tabs = found
      case .missing(let why): return why
      }
      switch bestTab(query, in: tabs) {
      case .none: return ActionResult(.notFound, "No open tab matches that.")
      case .several(let some):
        return ActionResult(.notFound, "Several tabs match: \(some.map { "\($0.title) (\($0.site))" }.joined(separator: "; ")). Ask which one.")
      case .one(let tab):
        guard case .closeTab = action else {
          return await BrowserTabs.show(tab) ? ActionResult(.done, "Switched to \(tab.title).") : ActionResult(.notFound, "That tab has closed.")
        }
        // The card names the tab as the browser does, not as the AI said it.
        let ask = Ask(title: "Close this tab?", details: "\(tab.title)\n\(tab.site), \(tab.browser)", button: "Close")
        return askFirst(id: id, ask, summary: "Close the tab \(tab.site)") {
          let closed = await BrowserTabs.close(tab)
          return (closed ? CardOutcome.done : CardOutcome.failed, nil)
        }
      }
    case .script(let about, let script):
      switch await Commands.prepare(about: about, script: script) {
      case .missing(let why): return why
      case .found(let ready):
        return askFirst(id: id, ready.ask, summary: "Run the script \"\(about.prefix(60))\"") {
          let ran = await Commands.runScript(ready)
          return (ran.status == .done ? CardOutcome.done : CardOutcome.failed, ran.text)
        }
      }
    case .command(let program, let arguments, let folder):
      if case .refused(let why) = permission(for: action) { return ActionResult(.refused, why) }
      let exe: URL
      let place: URL?
      switch Commands.locate(program: program, folder: folder) {
      case .missing(let why): return why
      case .found(let found): (exe, place) = found
      }
      if case .free = permission(for: action) { return await Commands.run(exe, name: program, arguments: arguments, folder: place) }
      let line = shellLine(program, arguments)
      let ask = Ask(title: "Run this command?", details: Commands.shortFolder(place), button: "Run", code: line, warning: commandWarning(program, arguments))
      return askFirst(id: id, ask, summary: "Run \(line.prefix(80))") {
        let ran = await Commands.run(exe, name: program, arguments: arguments, folder: place)
        return (ran.status == .done ? CardOutcome.done : CardOutcome.failed, ran.text)
      }
    }
  }

  // ---- typing ----

  private func type(_ text: String) async -> ActionResult {
    let allowed = AXIsProcessTrusted()
    let plan = typingPlan(
      text, box: allowed ? typer.box : nil, sameBox: allowed && typer.isSameBoxActive, isTerminal: isTerminal(bundleID: typer.bundleID))
    switch plan {
    case .refuse:
      return ActionResult(.refused, "That's a password field. Mitra never types there.")
    case .paste(let words):
      if await typer.paste(words) { return ActionResult(.done, "Typed where the cursor is. Nothing was sent.") }
      fallthrough
    case .card:
      guard !cards.isBusy else { return ActionResult(.refused, "Something else is waiting for a click.") }
      cards.showCopy(text)
      let why =
        allowed
        ? "for review instead of automatic pasting"
        : "because Mitra isn't allowed to type yet. The user can allow it in System Settings, Privacy & Security, Accessibility"
      return ActionResult(.done, "Shown on a card with a Copy button, \(why).")
    }
  }

  // ---- cards ----

  /// Show the approval card for `action`, and do `work` only after the user's click.
  private func askFirst(id: String, _ action: AppAction, summary: String, work: @escaping @MainActor () -> CardOutcome) -> ActionResult {
    guard case .click(let ask) = permission(for: action) else { return ActionResult(.refused) }
    return askFirst(id: id, ask, summary: summary) { (work(), nil) }
  }

  /// Show this card, and do `work` only after the user's click. What it printed goes with the outcome.
  private func askFirst(id: String, _ ask: Ask, summary: String, inNotch: Bool = false, work: @escaping @MainActor () async -> (CardOutcome, String?)) -> ActionResult {
    // Preparing (compiling a script, reading every tab) can take a while. If the helper cancelled
    // the action meanwhile (the user pressed Esc or spoke again), no card may appear for it.
    if cancelled.remove(id) != nil { return ActionResult(.refused, "It was cancelled.") }
    guard !cards.isBusy else { return ActionResult(.refused, "Something else is waiting for a click.") }
    cards.ask(ask,inNotch:inNotch) { [weak self] answer in
      switch answer {
      case true?:
        Task { @MainActor in
          let (outcome, printed) = await work()
          self?.onOutcome(summary, outcome, printed.map { cutText($0, limit: 4000) })
        }
      case false?: self?.onOutcome(summary, .cancelled, nil)
      case nil: self?.onOutcome(summary, .expired, nil)
      }
    }
    return ActionResult(.waiting)
  }
}
