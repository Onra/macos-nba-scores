# NBA Scores for iOS — plan

A native iOS app with the features of the macOS menu bar app (`app/`), built for the iPhone: a clean, modern and fast UI, with search at the heart of how it is used.

This document records the decisions made before implementation. When a decision changes, update it here.

## Decisions

### Technical foundation

- **Native SwiftUI**, iOS 26 minimum (Liquid Glass, `Tab(role: .search)`). A PWA was considered and rejected: `NBAKit` would have had to be rewritten, a proxy would have been needed for Basketball-Reference (no CORS) and NBA.com (403), and the native feel would have been lost.
- **iPhone only**, upright on every iPhone but the open iPhone Duo (see below).
- **Monorepo**: the iOS app lives in `ios/` and shares `NBAKit` with the Mac app. One source for the data, and tests shared by both apps.
- **Xcode project described by XcodeGen** (`ios/project.yml`) and regenerated as needed. The generated `.xcodeproj` is not committed. XcodeGen is not installed: `brew install xcodegen`.
- **UI in English**, like the Mac app.
- **Name**: "NBA Scores". **Bundle ID**: `com.onra.nba-scores.ios`.
- **Installation**: a free Apple ID to start with ("Personal Team" signing in Xcode, reinstall every 7 days), and the Apple Developer Program at $99/year later if needed.

### UX

- **Tab bar**: `Scores` · `Standings` · `Search`. Search is the `.search` role tab. The system of the iOS 27.2 Simulator does not turn it into a search field at the bottom, whatever the placement asked for: the field is at the top of the tab, and takes the keyboard as soon as the tab is picked, so that it is still one tap, then type.
- **Scores**
  - A strip of dates scrolls horizontally at the top. Swiping the list moves to the previous or next day, and tapping the month opens a calendar to jump anywhere in the season.
  - A day is a US Eastern date, as on the Mac.
  - The game of a favourite team is pinned to the top of the list.
  - A game card matches the Mac one: local tip-off time, TV network, records, score, betting line before tip-off, NBA Cup group or round tag, series state in the playoffs, Recap button.
- **Search**
  - Instant results as you type, grouped into Teams, Players and Coaches, retired players and old franchise names included. The coaches are today's head coaches.
  - A local index of active players and teams shows the first results without waiting for the network. ESPN fills in the rest.
  - Before anything is typed, the screen shows favourites, then recent searches.
  - Tapping a result opens its page directly.
- **Favourites**: teams and players, added with a star on their page and stored locally (`UserDefaults` is enough).
- **Box score**
  - The score by quarter, then the player name column pinned on the left with the stat columns scrolling horizontally.
  - Starters and bench apart, the top scorer in bold, the reason a player did not play.
  - The win probability chart is scrubbed with a finger and shows the clock, the score and the percentages at each point, with a light haptic at each change of quarter.
- **Before tip-off**: a game's page presents the game, from ESPN's summary of it: ESPN's win probability with the money line, each team's injured players (what, and when they are expected back), each team's best in points, rebounds and assists, the two seasons figure by figure, the last five games of each, and their meetings this season. Everything opens what it names.
- **Articles**: a game's page has a strip of articles to read: ESPN's own about the game first (a preview before, a recap after), then what ESPN and the two teams' blogs on SB Nation wrote in the three days around it, those that name the other team first. A game played more than five days ago shows its own article only: the teams' latest news says nothing of it. Nineteen teams have a blog whose feed is still written (`News.blogs`); the feeds carry the whole text of each article, and ESPN gives the text of its own.
- **Players' rankings**: a fourth table of the Standings tab, "Players", beside the season, the NBA Cup and the playoffs: the rankings of the teams and of the players are in one place. The figures stand side by side on top (points, rebounds, assists, steals, blocks, threes, the three shooting percentages, double-doubles, triple-doubles, minutes), with the best 25 under them, from ESPN's table of the players who have played enough to be ranked. The season menu works as for the standings, back to 2002-03.
- **No-spoiler mode**: a switch at the top right of the scores (an eye), kept from one launch to the next. While it is on, the result of a game that tipped off in the last three days stays hidden until it is asked for on the game's page: no score, no clock, no word of an overtime, no record, and neither team set apart. The same goes for a team's results, for the last games and the season series of a game to come. The hot news go, as their titles give results away, and the night in brief asks before it shows. Not hidden: the standings and the records elsewhere, the players' figures, the brackets.
- **The night in brief**: on top of today's scores, the way to what stood out in the last night that has a finished game: the favourite teams' results, the five best scorers, the triple-doubles, the most rebounds and assists, the games won by five points or fewer or in overtime, and every result. It is worked out from the box score of each finished game (about 450 KB each, asked for once when the page opens), and fills as they come.
- **Tonight**: on top of today's scores, under the night in brief, the four games to come that are most worth a look, side by side, the most first. A game stands out because a favourite team plays it ("Your team"), because it is a knockout game ("Cup final", "Playoffs"), because both teams win six games in ten ("Top teams"), or because the betting line gives it within 2.5 points ("Toss-up"); a game on US national television counts a little too. Each card has the tip-off, the two teams and their records, each team's best scorer of the season, and which of their leaders are hurt or doubtful, from the summary of these four games only. The title says how many games the night has and when the first tips off.
- **Hot news**: on top of today's scores, a strip of the league's news from ESPN, side by side: the stories and the headlines, without the previews and recaps written for every game, which go with their game. It scrolls away with the games, and the other days do not have it.
- **Reader**: an article opens in the app, set for reading: its picture, its title, its text. The "Aa" of the toolbar sets the face (Charter unless another is picked, among seven that come with iOS) and the size, which are kept. ESPN's links to a player or a team open their page in the app; any other link opens in a Safari sheet, as does the article on its site.
- **Left out**: Bleacher Report has no feed. Its page of a team weighs 4 MB and lists addresses without titles, and its articles do not give their text, so they could only open in Safari.
- **Recap**: the button opens the game's page in the NBA app when it is installed, where the recap is among the game's videos. The NBA app opens no link to a video itself (its list of links has `/game/*` but not `/watch/video/*`), and a game's page needs NBA.com's own id of the game, found on NBA.com's page of the day by the two teams. Without the NBA app, or when NBA.com can't be reached, the NBA.com video opens in an `SFSafariViewController` sheet, as before.
- **Style**
  - Follows the system light/dark mode, on a neutral Liquid Glass UI.
  - Team colours are only accents: the header band of team and player pages, score bars.
  - Logos use their dark version in dark mode, as on the Mac.
- **Refresh**
  - While the app is on screen, live games refresh every 30 seconds and everything else every 5 minutes.
  - Pull-to-refresh on every screen bypasses the cache, like the Mac app's Refresh.
  - Nothing runs in the background.
- **Dropped on iOS**: keyboard shortcuts, the global hotkey and mouse hover.

### iPhone Duo

The iPhone Duo folds like a book. A probe in the app (`./probe.sh`) says what the app is given on the simulator, folded and open:

| | Window | What the app draws in |
| --- | --- | --- |
| Folded (cover screen) | 466 × 678 pt | 382 × 644 pt, compact width: the clock and the tab bar stand in a rail 84 pt wide at the right of the screen, and nothing stands on top |
| Open, held as a book | 951 × 669 pt | 867 × 635 pt, regular width: the rail is still at the right |
| Open, turned upright | 669 × 951 pt | 669 × 835 pt, regular width: no rail at the side |

`UIScreen` is the cover screen's (466 × 678) whether the device is folded or open: only the window tells the two apart.

- **Open, as a book: two panes.** Each tab shows its own page in the first pane and, in the second, the page picked there with what it leads to (`Shared/Panes.swift`). The panes meet where the device folds, in the middle of the screen (not of what is left of it beside the rail), so nothing is drawn across the fold: the first pane is 475 pt wide, the second 392 pt. Until something is picked the second pane shows a suggestion: the game being played or the first of the day, the first favourite team or the one on top of the standings, the first result as the words are typed in the search.
- **One stack of pages for both layouts.** A phone shows it as one stack; two panes show its first page in the second pane and the rest pushed on it. Folding or opening the device keeps the place. The stacks, the tab and the table of the standings are kept by the app's model.
- **Pages put back after the window changes.** A trace of the app on the simulator (`-probe YES`) showed that the system empties the stack of pages it builds while the device is opened, folded or turned: an article read on the cover screen gave way to its game on opening, and to the scores on turning upright. Pages that go within 2.5 seconds of a change of the window's size were not closed by the user: `AppModel.setStack` puts them back once the window has settled. A window resized by `devicectl device appResize` does not lose its pages, so this only shows on the device's own hinge and turns.
- **Open, turned upright**: one column, and it keeps the page the second pane showed, which is what was being read, even when that page was only a suggestion. (Decided by the user on 2026-12-14. Folding is another matter: the cover screen shows the list again unless a page had been picked.)
- **Folded**: the phone's layout. What scrolls sideways is cut at the rail, so that the next day does not show under the clock.
- **Orientation**: every orientation is declared, or the system would draw the app as an upright phone in the middle of the open screen. The app itself keeps a window less than 600 pt on its short side upright (`AppDelegate`), which is every iPhone but the open Duo.
- **Not used**: the hinge's own state (`UIHingeInteraction`, iOS 27.1), which the probe does read (closed 1, fully open 3). A layout for the half-open device is left for later.
- **How it was checked**: folded and open as a book, on the simulator itself, opened from Device Hub's window (the hinge has no command). Other sizes in a window of that size (`./wide.sh 669x951 shot.png`, which uses `devicectl device appResize` and only works while the device is folded and upright). Turning the open device could not be driven from the command line (`devicectl device orientation` answers but the simulator does not follow), so the page kept on turning upright was not seen.

### Brackets (v1.5), FotMob-style

- Rounds are horizontally paged columns: first round, conference semifinals, conference finals, Finals.
- Swiping to the next round re-centres each series vertically between the two series it comes from, with connecting lines.
- For the NBA, the West on top and the East below, converging on the Finals. The play-in is a separate block before the first round.
- The NBA Cup reuses the same component for its knockout tree. The group tables are shown apart.

## Scope

| Version | Content |
| --- | --- |
| **v1** | Scores of the day and navigation through the season, box score with win probability, full player card (bio, imperial and metric sizes, season/playoffs/career stats with arrows, salaries including future options, titles, awards, career, injury with estimated return date, Retired / Free agent), team page (record, coach, roster with injuries, games of the season), search, regular-season standings, favourites |
| **v1.5** | NBA Cup and playoffs with the brackets, past seasons included; coach pages; colleges with the map of the United States; award voting. Until then, titles and awards on a player card are not tappable. |
| **v2** | Home Screen or Lock Screen widget, Live Activity / Dynamic Island to follow a game (probably needs the paid account) |
| **Not planned** | Push notifications (they would need a server), iPad, landscape |

## Architecture

```
macos-nba-scores/
├── app/                      # Mac app (unchanged, apart from Package.swift)
│   ├── Package.swift         # + .iOS("26.0"), + "NBAKit" library product
│   └── Sources/NBAKit/       # shared, Foundation only
└── ios/
    ├── PLAN.md
    ├── project.yml           # XcodeGen: iOS app target + dependency on the local package ../app (NBAKit)
    └── NBAScores/
        ├── App.swift         # TabView Scores / Standings / Search
        ├── AppModel.swift    # state, refresh timers, favourites
        ├── Scores/ BoxScore/ Player/ Team/ Search/ Standings/
        └── Assets.xcassets   # AppIcon (light, dark, tinted)
```

Facts established on 2026-12-14:

- `NBAKit` (~3,700 lines, 23 files) imports only `Foundation`, so it should build for iOS without code changes.
- `DiskCache` writes to `cachesDirectory/nba-bar` (`app/Sources/NBAKit/DiskCache.swift:9`), which works as is in the iOS sandbox.
- The Mac views (`app/Sources/NBAScores`, ~3,800 lines) use AppKit in `App.swift`, `AppModel.swift`, `Components.swift`, `CollegeView.swift`, `Snapshot.swift` and `Hotkey.swift`. Their logic and layout are a reference, but they are not shared: the iOS UI is written separately.
- The Mac app has no icon: the menu bar shows the SF Symbol `basketball.fill`. The iOS icon has to be designed from that ball.
- Xcode 27.2 is installed. No signing identity exists yet: the Apple ID has to be added in Xcode › Settings › Accounts.
- XcodeGen 2.49.1 and the iOS 27.2 SDK are installed. The iOS Simulator runtime was not: it comes with `xcodebuild -downloadPlatform iOS`.
- The app target is `NBAScoresApp`: the package already has a target named `NBAScores`, the Mac app.
- `main` has uncommitted work in progress: the colleges feature (`College.swift`, `Alumni.swift`, `AlbersUSA.swift`, `CollegeView.swift`, `USMapShapes.swift`, their tests and fixtures) plus edits to a dozen other files. It must be committed before the `ios-app` branch is created.

## Where it stands

On 2026-12-14, steps 1 to 9 are done on the `ios-app` branch: v1 and v1.5 run in the iOS Simulator and on the user's iPhone, each screen checked in the Simulator in light and dark mode. What is left is v2 (the widget and the Live Activity), and the user's word on what they see on their iPhone.

How v1.5 came out:

- **Brackets**: one component for the playoffs and the NBA Cup (`Bracket/BracketView.swift`). A round is a page; the round on screen is packed, the next one shows at its side with each card between the two it comes from, and a swipe moves one round at a time. The rounds are named above the tree, and a tap on a name goes to it. The champion stands beside the final.
- **Playoffs**: the tree, then the play-in under it (above it while it is played). A series opens its games. This season's bracket shows as the standings project it.
- **NBA Cup**: the knockout tree and the six group tables.
- **Coaches**: a page from Basketball-Reference, opened from a team page, an award voting, or the search, which finds today's head coaches (they come with the rosters).
- **Colleges**: the map of the United States, the facts, the NBA players; opened from a player card or a coach's page.
- **Award voting**: opened from a season of an award on a card, with the line of the player or the coach marked.

Not checked yet, for want of one at the time: a live game (the red clock, the dot of the players on the court, the refresh every 30 seconds), a playoff series being played, and the app without a network.

## Installing on the iPhone

1. In Xcode › Settings › Accounts, add the Apple ID. A free one gives a "Personal Team".
2. Write the team in `ios/Local.xcconfig` (see `ios/Signing.xcconfig`), or pick it once in the target's Signing & Capabilities, which shows its id.
3. Plug the iPhone in, and turn on Settings › Privacy & Security › Developer Mode on it (it restarts).
4. `cd ios && xcodegen && open NBAScores.xcodeproj`, choose the iPhone as the destination, and Run.
5. The first time, the iPhone asks to trust the developer: Settings › General › VPN & Device Management.

Once the team is in `Local.xcconfig`, `./deploy.sh` does steps 4 and 5 from the command line: it builds, installs on the iPhone that is plugged in, and opens the app. The app went on the user's iPhone this way on 2026-12-14.

With a free Apple ID the app stops opening after 7 days: run `./deploy.sh` again.

## Steps

Work happens on the `ios-app` branch, with one commit per step and nothing pushed without the user's agreement. Every screen is checked in the iOS Simulator with a screenshot.

1. **Setup**: update `Package.swift` (iOS platform, library product), write `project.yml`, create an empty app with its tab bar. Check that `NBAKit` builds for iOS, that `swift test` still passes, and that the Mac app still builds with `build.sh`.
2. **Scores**: date strip, swiping between days, calendar, game cards, live refresh every 30 seconds, pull-to-refresh, Recap button.
3. **Box score**: quarters, table with the pinned name column, win probability scrubbed with a finger.
4. **Player card** and **team page**, with the favourite star.
5. **Search**: local index, instant results, favourites and recent searches.
6. **Standings** for the regular season, with the Regular / Cup / Playoffs picker already in place (Cup and Playoffs disabled).
7. **Icon and polish**: haptics, empty states and network errors, dark mode.
8. **Installing on the iPhone**: walk the user through it (Apple ID in Xcode, Developer Mode on the iPhone, trusting the profile).
9. **v1.5**: FotMob-style brackets, NBA Cup, playoffs, coaches, colleges, awards.
