# Money Time — plan

A native app for the iPhone, since 2026-12-28 for the Mac's menu bar too, and since 2026-12-31 for the Apple TV, with an interface of its own (see "Apple TV"): a clean, modern and fast UI, with search at the heart of how it is used. It started as the iPhone version of a Mac menu bar app, NBA Scores, which it has since replaced (see "The Mac's menu bar").

This document records the decisions made before implementation. When a decision changes, update it here.

## Decisions

### Technical foundation

- **Native SwiftUI**, iOS 26 minimum (Liquid Glass, `Tab(role: .search)`). A PWA was considered and rejected: `NBAKit` would have had to be rewritten, a proxy would have been needed for Basketball-Reference (no CORS) and NBA.com (403), and the native feel would have been lost.
- **iPhone and, since 2026-12-28, iPad** (see "iPad"). A phone stays upright, but the open iPhone Duo (see below); an iPad turns every way.
- **Monorepo**: the iOS app lives in `ios/` and shares `NBAKit` with the Mac app. One source for the data, and tests shared by both apps.
- **Xcode project described by XcodeGen** (`ios/project.yml`) and regenerated as needed. The generated `.xcodeproj` is not committed. XcodeGen is not installed: `brew install xcodegen`.
- **UI in English**, like the Mac app.
- **Name**: "Money Time" since 2026-12-23, when the Champions League made "US Scores" wrong (that name dated from 2026-12-15, when the NFL joined the NBA; "NBA Scores" before). It is what French commentators call the last minutes of a close game. The icon is a scoreboard's clock with one second left, over a row of lamps in the colours of the sports (`Support/icon.swift`). **Bundle ID**: `com.onra.nba-scores.ios`, which stays: the iPhone would take another id for another app. The repository, the Xcode project and the iPhone target keep their names. The Mac app is "Money Time" too, `com.onra.money-time`.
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
- **Games that stand out**: a game to come is marked on its own card in the list, above its teams. "Early tip-off", in green with a clock, when it tips off between noon and 11 pm by the phone's clock: the games that can be watched from Europe without an alarm in the middle of the night. "Top teams" when both teams win six games in ten, "Toss-up" when the betting line gives it within 2.5 points. (A strip of the night's best games on top of the scores was tried on 2026-12-14 and dropped the same day: with the night in brief and the hot news it pushed the games too far down.)
- **French television**: a game that a French channel shows live says so, for the four leagues: a small screen and the channel ("beIN 1") on its card under the American network, and "beIN 1 in France" at the top of its page. ESPN only knows the American networks, so this comes from the programme guide of SFR's boxes (`FrenchTV` in `NBAKit`): one public file a day for every channel, which names the two teams of a game and says whether it is live. A programme is a game's when it is live, names the league and both teams, and starts between 90 minutes before the game and 45 after it; reruns and foreign channels are left out. The guide reaches about five days ahead and has television only: what Prime Video or a league's own pass alone shows is not in it. A day weighs 1.5 MB (10 MB open), is asked for when one of its games comes on screen, and only its live games are kept, for three hours. Tried first and dropped: beIN's own guide turns away what is not a browser, Orange's guide does not name the teams, and XML TV Fr's file is 9 MB for all its days.
- **Hot news**: on top of today's scores, a strip of the league's news from ESPN, side by side: the stories and the headlines, without the previews and recaps written for every game, which go with their game. It scrolls away with the games, and the other days do not have it.
- **Reader**: an article opens in the app, set for reading: its picture, its title, its text. The "Aa" of the toolbar sets the face (Charter unless another is picked, among seven that come with iOS) and the size, which are kept. ESPN's links to a player or a team open their page in the app; any other link opens in a Safari sheet, as does the article on its site.
- **What is set in an article's text**: ESPN's text only marks the place of a photo (`<photo2>`) or of a graphic (`<inline1>`) and keeps them beside it; the graphics come only when asked for (`?enable=inlines`). `News.story` puts each back where the text calls for it, as HTML the reader's parser knows. A photo comes with its caption and whose it is (the largest ones asked for smaller). A chart of Datawrapper's is shown as the picture Datawrapper publishes of it. A video of YouTube's is its still under a play mark, and opens YouTube. A post from X is the quote it is written as. A table of ESPN's, and any other graphic (ESPN's own tables of odds, which fetch their numbers), is shown in a web view as tall as it turns out to be, which the article scrolls with; a link in it opens as the article's own do. The boxes that send the reader to other pages of ESPN's are left out, and so are ESPN's own videos (`<video1>`), for now.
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

### Several sports in one app

Decided on 2026-12-15: the app follows the four American leagues: the NBA, the NFL, MLB and the NHL.

- **Each sport is an app of its own inside this one**: the same three tabs (Scores, Standings, Search), which are the sport's on screen, with its own pages, its own favourites and recent searches (ESPN numbers the teams of each league from 1), and its own colour: the orange of a basketball for the NBA, a blue for the NFL. A sport finds its pages again where they were left.
- **The first screen asks which sports are followed**, one or more among the four. The app can't be entered without a sport.
- **The sport is changed from a round button at the top of each tab**, beside the no-spoiler switch on the scores and beside the season on the standings: it shows the symbol of the sport on screen and opens a menu of the sports followed, with "Settings" under them. Two taps on it go straight to the next sport followed, round to the first after the last: SwiftUI's menu opens at the first touch, so the taps are read by a UIKit view over the button, which waits to know that a tap is alone and then opens the system's menu itself (the menu comes a third of a second later than it did). Picking a sport turns the whole app to it, on the tab it is on (from the NBA's standings to the NFL's). The Scores tab shows the sport's symbol too. On the search the button is in the bar, which the keyboard's search field covers while it is typed in.
- **The settings are a sheet of two pages.** "Sports" is the first screen again, where a sport is followed or not as soon as it is tapped, and the last one can't be dropped. "Cache" shows what the app keeps on disk: the total, one bar cut in the colours of the sports, a line per sport and one for the images (the system's cache of what was downloaded, which all the sports share), and "Clear the cache"; a line swiped clears only its part. A sport's share is its league's folder in the cache, and the NBA, which was there first, has all the rest. `-settings menu` (or `sports`, `cache`) opens them at launch.
- **Tried and dropped**, in this order. A hold on the Scores tab, from which the sports rose: SwiftUI gives no hold on a tab, so it was had with a gesture on the window that found the tab in the system's bar by its accessibility name; it worked in the simulators under the UI tests, which turn accessibility on, and not on the user's iPhone, and it was invisible to who did not know it. Then a bar of the sports above the tabs (the system's accessory of a tab bar): it worked, and the user found it too big on the screen.
- **No-spoiler mode is one switch for every sport.**
- **The icon** says the country and no sport: a white star on navy, above red and white stripes that rise to the right. It was a basketball while the app was the NBA's alone. `swift Support/icon.swift` draws its three versions (light, dark, tinted).

### NFL

The NFL follows the NBA's screens, with what football has of its own.

- **Scores go by the week, not by the day**: a strip of the weeks of the season (preseason, 18 weeks, the rounds of the playoffs), each with the date of its Sunday; the week being played is "Now". A week lists its games day by day, by the phone's clock, then the teams on bye. ESPN turns its weeks on Wednesday, so Monday night's result stays on screen on Tuesday.
- **A game's card** has what an NBA game's has, and above the teams the night the league watches ("Thursday Night Football", by the East Coast's clock) or the round of the playoffs. While a game is played: the ball beside the team that has it, and the down and distance under the teams, in red inside the 20 yards.
- **Games that stand out**: "Early kick-off" as for the NBA (noon to 11 pm here), "Top teams", "Toss-up", and "Division" when the two teams share one.
- **When a game is**, at the top of its page, for both sports: its day once it has started (before, the day stands with the hour between the teams), with the year when it is not this one, and for the NFL its week. The NBA's day is the East Coast's, as in the strip of days; the NFL's is the phone's, as in the list of a week's games.
- **A game's page**, in three parts once it has kicked off. Recap: the score by quarter, the win probability, the scoring plays quarter by quarter, the articles, the stadium and the weather. Stats: the figures of the two teams side by side with the better one in bold, then each team's players table by table (passing, rushing, receiving, defense, kicking…). Drives: every drive by quarter with its result, opening on its plays; the drive being played on top. Before kick-off: the same preview as the NBA's, with football's figures.
- **Standings**, four tables. Division: the eight divisions. Conference: the sixteen teams by seed, with a line under the seventh (the playoffs) and one under the fourth (the division winners), and the letters of what a team has secured. Playoffs: the tree (see below), with under it who is still in the hunt while it is what the standings give. Players: twelve rankings (passing, rushing, receiving, defense, points).
- **A team's page**: record, rank in its division and seed, coach, next game, then the schedule with the bye week where it falls, or the roster by unit with the injured marked.
- **A player's card**: the figures of his season that count for his position with his ranks in the league, the facts, the game log, the awards, and the tables of his career that say something of him (at most three).
- **Sources**: ESPN alone, through `NFLKit`. Seasons are named by the year they start (the 2026 season ends in February 2027), as ESPN and the league do.
- **The week in brief**, as the NBA has its night: on top of a week's scores once a game of it is over, and last week's on top of the week being played until then. It lists the favourite teams' results, the three best passers, rushers and receivers by yards, then the most touchdowns (two at least), the most tackles, the most sacks (two at least) and the longest field goal (from 50 yards), the games won by three points or fewer or in overtime, the widest win when it is by 17 or more, and every result. It reads the summary of each game of the week, some 600 KB each, and fills as they come. In no-spoiler mode it has to be asked for.
- **Recap**: a game that is over has a "Recap" button on its card and "Watch the recap" on its page, which open the league's own highlights on YouTube (in YouTube's app when it is there). The video is found by searching the league's channel (`youtube.com/@NFL/search`) for the title the league gives it, "Minnesota Vikings vs New England Patriots Game Highlights | 2026 NFL Season Week 14", and keeping the one that names both teams, the season and the week (two teams of a division meet twice a season). A video found is kept for good. When none is found, the button opens YouTube's search for it. The page is asked for without cookies: in Europe YouTube sends a client that keeps them to a page that asks to consent to them. ESPN has no video of a game that plays here. Seen in the simulator, where the video opens in Safari; not seen with YouTube's app, nor for a playoff game, whose title is told by its round.
- **The playoffs as a tree**, the same as the NBA's (one round a page, each tie between the two it comes from): the wild card round, the divisional round, the conference championships and the Super Bowl, the AFC on top. A team that rests has a card of its own, with "Bye" under it, so that the tree stays one of pairs. The league seeds its teams again after the first round (the best seed left hosts the worst), so the first round is laid out once the second is known, each game beside the one it led to; until then, 4-5, 3-6 and 2-7 under the team that rests. A game opens its page. Before the playoffs, the first round is what the standings give today, dimmed. Checked against the 2025 playoffs, where every winner lands in the tie it played next. The seasons before 2020, when six teams a conference went and two rested, are laid out the same way; none was looked at.
- **Not done yet**: coaches, colleges and award voting, a team's past seasons, the team blogs beside ESPN's articles.

### MLB

Added on 2026-12-15, in the off-season, on the NFL's model, with what baseball has of its own.

- **Scores go by the day**, as the NBA's, with ESPN's East Coast days. ESPN lists the days of a season without a game, where it lists the NBA's game days. In winter ESPN's "today" is the first day of the next spring training: the scores then open on the last day that had games (the last game of the World Series), the strip of days holds the season that ended and the one to come, and the button back to that day says "Latest", not "Today".
- **A game's card** has, under the teams, the pitchers: those expected to start before the game, those of the decision after it (W, L, SV), and while it is played the bases as a diamond, the count and the batter. Above the teams, the round and the game of a playoff series with how the series stands. Marks: "Early first pitch" and "Top teams"; no "Toss-up", as baseball's line is a run and a half whatever the game.
- **A game's page**, in two parts once it has started. Recap: the runs inning by inning with each team's runs, hits and errors (an "x" where the home team did not bat), the pitchers of the decision, the win probability by inning, the scoring plays, the articles, the ballpark, the attendance, the time of game and the home plate umpire. Box score: each team's batters in the order of the line-up (one who came in for another set in under him), what the box adds in words (doubles, home runs, double plays), and its pitchers. Before the first pitch: the probable starters face to face, then the preview.
- **Standings**, four tables. Division: the six divisions. Wild Card: each league's three division leaders, then the others by record with their distance to the last wild card, computed here, and a line under the third. Playoffs: the tree (see below), with under it who is still in the hunt while it is what the standings give. Players: eleven rankings, the lowest first for ERA and WHIP. ESPN's letters beside a team are not football's: "x" is a division, "y" a wild card.
- **The season that counts** for the standings, the rankings and a team's games is the one being played, and until the next opening day the one that ended.
- **A team's page**: record and rank in its division, then the games to come and the games played, the latest first (twelve, then all), or the roster by position. A game with no winner is a postponed one.
- **A player's card** is the one of every league (`AthleteView`): his game log is dated where football's goes by the week, and shows his latest 25 games.
- **The day in brief**: the home runs, the batters with three hits or more, the three best starts by Bill James's game score (five innings at least), the games won by a run or in extra innings, the shutouts, the widest win from eight runs, and every result.
- **Recap**: the league's own highlights on YouTube, found on its channel by the title it gives them, "ATHLETICS vs. RAYS: Official Full Game Highlights (September 15) | 2026 MLB Season": both teams, the East Coast's day and the season, as two teams play each other several days in a row.
- **The playoffs as a tree**, the same component: the wild card series, which the two best division winners of each league skip (a card each, with "Bye"), the division series, the championship series and the World Series, the American League on top. Baseball does not seed again: 1 meets the winner of 4 and 5, 2 the winner of 3 and 6. A tie is a series: its figures are the wins, its line "MIL wins 4-1" or "TB leads 2-1" with the day of the next game, and it opens its latest game, or its next. ESPN refuses a range of days for baseball, so the series are read from the playoff schedules of the twelve seeded teams (twelve requests, kept for good once the season is over), each series being a team's games against one opponent. Checked against the 2026 playoffs. The tree starts in 2022, when the playoffs took this shape; before that the page says so.
- **Not done**: a page of a series with its games; the figures two teams are compared on before a game, which ESPN does not send with it. **Not seen**, the season being over: a game being played, a game to come with its starters, a doubleheader.

### NHL

Added on 2026-12-15, in season, on the model of MLB, with what hockey has of its own.

- **Scores go by the day**, with ESPN's East Coast days, which it lists as it lists the NBA's game days. The leagues whose scores go by the day (MLB, the NHL) share their store (`DailyStore`) and their scores screen (`DayScoresView`). In summer, when ESPN's "today" is the first day of the next season, the scores open on the last day that had games, as baseball's do in winter; that was written and not seen, the season being on.
- **A game's card** has, once it is over, the goalies it is put down to with their saves. "Final/OT" and "Final/SO" say how far it went. Marks: "Early face-off" and "Top teams".
- **A game's page**, in two parts. Recap: the goals period by period (an "OT" and an "SO" column when it went there), each goal with its scorer, its assists, the score then and "PP" or "SH" when a team was a man up or down, the goalies of the decision, the figures of the two teams (shots, power play as goals out of chances, faceoffs, hits, blocked shots, penalty minutes), the articles, the arena. Box score: each team's forwards, defense and goalies.
- **Standings**, four tables, in points (two a win, one a loss in overtime or in a shootout). Division: the four divisions. Wild Card: each conference as the playoffs take it, the first three of each division then the others by points with a line under the second. Playoffs: the tree. Players: eight rankings, five for the skaters and three for the goalies; the goals-against average is left out, as ESPN's table ranks every skater at zero on it.
- **The playoffs as a tree**: two rounds inside each division (its winner against a wild card, its second against its third), the conference finals and the Stanley Cup final, every series the best of seven. The better of a conference's two division winners takes the second wild card; once the playoffs are played, a winner's wild card is the team it played first. Read from the playoff schedules of the sixteen teams, as baseball's. Checked against the 2026 playoffs.
- **A team's page**, **a player's card**, **the search** and **the recap** as baseball's; the league's highlights are titled "Devils vs. Bruins | NHL Highlights | Dec 12, 2026".
- **The day in brief**: the skaters with two points or more (a hat trick is said), the shutouts, the three goalies with the most saves, the games that went to overtime or a shootout, the one-goal games, the widest win from four goals, and every result.
- **Not done**: the win probability (ESPN sends none for hockey), the penalties, the three stars, the shots by period, the figures two teams are compared on before a game. **Not seen**: a game being played, a game to come, a playoff series being played.

### College football and basketball

Added on 2026-12-20: college football (the FBS) and men's college basketball (Division I), as two more sports in the choice of the sports, each with its three tabs, its favourites and its colour (a teal, a pink), and the ball of its sport in outline where the leagues have it filled. ESPN answers for them as for the leagues; what differs is that their teams are too many to list (136 in the FBS, 365 in Division I, 89 games on a Saturday of December), and that polls rank them where a league has one table.

- **Which games the scores list** is picked under the strip of the weeks or of the days, and kept: "Top 25" (a game with a ranked team) unless another is picked, a conference, or everyone ("All FBS", "All Division I"). The favourite teams' games are always listed, first. Everything is asked of ESPN and sorted here, so the favourites need nothing more. Basketball's answer for a day is 1.7 MB, so its scores are refreshed once a minute while a game is live, where the other sports are every 30 seconds.
- **A team's rank** stands before its name wherever a game shows: its place in the poll, or its seed in a tournament. ESPN writes 99 for a team no poll ranks.
- **College football is the NFL's screens on another league.** `NFLKit` takes the league it asks (`NFLLibrary(league:)`), and `CollegeFootballModel` stands on `NFLModel`: the same weeks, game pages, team pages, players' cards, week in brief and rankings of the players. Its pages are told apart by their route (`.cfb`), and shown with the colleges' model in the place of the NFL's in the environment. The postseason is one week of six, "Bowls", which lists the days to come first, from today, then the days played; ESPN lists the playoff a second time as a week numbered 999, which is left out. The week in brief reads the games of the ranked teams and of the favourites when everyone is listed: sixty summaries would be too many.
- **College basketball is the NBA's games on another league**: `HoopsKit` reads its scores and its box scores with `NBAKit`'s own readers, with two halves in place of four quarters and no plus-minus, and its model goes by the day as baseball's and hockey's (`DailyStore`). Its team page is its own (`CollegeTeamView`): the rank in the poll, the place in the conference, the games to come and those played, the roster with each player's year.
- **Standings**, four tables for each. Rankings: the AP's poll, the coaches', and for football the playoff committee's, with the places each team won or lost in a week and who else got votes. Conference: one conference, picked in a menu (the one the scores are limited to, else a favourite team's, else that of the first team of the poll), its teams by their record against one another. Then football's playoff or basketball's bracket, and the players ranked on a figure.
- **Football's playoff**: twelve teams, the first four resting in the first round, as a tree (`CFPBracket`), from the games of the postseason that ESPN notes "College Football Playoff…" and the committee's seeds, which ESPN gives as a ranking of its own. Checked on the 2026 playoff after its first round.
- **Basketball's bracket** (`MarchMadness`): each of the four regions as a tree of four rounds, and the Final Four, picked above the tree. The games are those of ESPN's group of the tournament (100), asked day by day from 14 March to 10 April and told by their notes ("… - East Region - Sweet 16"). Until a season's teams are named, last season's tournament shows, and says so. Written and checked on the 2026 tournament; a tournament being played was not seen, nor one whose teams are named and whose games are not played yet.
- **The players' rankings of basketball** are ESPN's table filtered here: it ranks everyone, down to who played one game for a school of another division, so only the players of Division I who played half as many games as the one who played most are kept.
- **Recap**: the colleges have no channel of their own for their highlights, so the button opens YouTube's search for the game.
- **Not done**: the day in brief for basketball; French television (the guide was not looked at for the colleges); past seasons in the standings; football's playoff before 2024, when four teams played it; the First Four as a part of the bracket (its games are read, and its winners stand in the first round); women's basketball and the FCS, left out by choice. **Not seen**: a game being played, in either sport; a regular week of football (the season was at its bowls); the open iPhone Duo's two panes with the colleges.

### iPad

Added on 2026-12-28. The same target runs on an iPad (`TARGETED_DEVICE_FAMILY: "1,2"`), with the same features, laid out for the width (`RootView.pad`):

- **A rail of the sports** down the left side (`Sport/SportRail.swift`): one tap goes from a sport to another, ⌘1 to ⌘9 with a keyboard, the settings at its foot, and a red count on a sport whose games are live, as far as its scores were asked for. With the rail, the round sport button of the pages is not drawn (`\.sportRail`).
- **Scores and search: a list as wide as a phone's (400 points) and the page picked in it**, which takes the rest. This is the two panes of the open iPhone Duo with other widths (`TabPanes.listWidth`), not half and half: an iPad has no fold. A page is not stretched past 920 points (`PageWidth`).
- **Standings: one pane over the whole width**, a team being a page pushed on it. The tables stand two side by side where two fit (`Shared/Columns.swift`: the first half down the left, the second down the right, so East faces West and the AFC the NFC), and a table with room to spare spreads its columns instead of leaving the right of its card empty (`StatTable.gain`, which every table of the app has, box scores included).
- **A narrow window** (iPadOS lets a window be as narrow as a phone): under 700 points the rail goes and the app is the phone's.
- Checked in the simulators of the 13-inch and 11-inch iPad Pro, upright and on the side (`ui.sh` has `turn:landscape` and `screen:name` for that). Not checked: a real iPad, a narrow or split window, a keyboard and a pointer, the iPad mini.
- Not done: the scores as a grid of cards, keyboard shortcuts beyond the sports, drag and drop, several windows.

### The Mac's menu bar

Added on 2026-12-28. There were two Mac menu bar apps, NBA Scores (`app/Sources/NBAScores`, this repository's first app) and NFL Scores (another repository), each with its own screens and, for the NFL, its own copy of the data code. Both are replaced by one, which is this app's screens built for macOS: a second target of `project.yml`, `MoneyTimeMac`, with the same sources and `ios/Mac`.

- **Why the iPhone's screens and not Mac screens**: eight sports written twice would never stay in step. The price is a panel that looks like a phone's app, and the loss of the old panel's density and of its one-letter shortcuts.
- **`Mac/Shims.swift` gives AppKit the UIKit names the screens use** (`UIImage`, `UIColor` with its light and dark closure, `UIApplication.shared.open`, `.topBarTrailing`, `navigationBarTitleDisplayMode`), so that the screens rarely say which of the two they run on. Where they do (`#if os(macOS)`): the sport's menu is a plain menu (no double tap), a web page opens in the browser instead of a sheet, the search has its field at the top of its page, the cards' greys are set by hand (a Mac's window and control backgrounds are too close for a card to show), sheets are given a size.
- **`Mac/MacApp.swift`** is the shell: a status item with the sport's symbol and its live count, a panel under it that goes away when another window is clicked, ⌥⌘B, a right-click menu. The panel is a titled window whose bar takes the pages' titles, back button and buttons (`sceneBridgingOptions`). With `.fullSizeContentView` every page under a bar came out empty: do not put it back.
- **Two panes**, from the right-click menu, widens the panel so that the layout made for the open iPhone Duo shows.
- **No scene says the app is on screen**, so the root is told it is active: the sport on screen is kept fresh as long as the app runs, which is what the live count in the menu bar needs. Only that sport is: the icon says nothing of the others.
- **Checking a screen**: `./mac.sh shot out.png -sport nfl …` draws the panel into a file from a window kept off every screen. The bar's glass comes out as white shapes in dark mode there; sheets, which are other windows, are not drawn.
- Not done: refreshing the page on screen (⌘R asks for the scores only), the keyboard through the lists, the live counts of the sports that are not on screen, notifications.

### Apple TV

Added on 2026-12-31, on the tvOS Simulator only: the Apple TV is not paired with Xcode yet. A third application target of `project.yml`, `MoneyTimeTV`, with the bundle id of the iPhone app.

- **Not the iPhone's screens.** A first attempt drew them on a canvas enlarged 1.75 times, with stand-ins for what a finger does; it worked and was thrown away the same day: the owner wants the features of the iPhone app with the interface of a tvOS app, to the standard of the best ones. `ios/TV` is that interface, written for the remote. The target still compiles `ios/NBAScores`, for the models (`AppModel`, the stores of each league) and a few small views (`Logo`, `Headshot`, `EarningsCard`, `EligibilityCard`); none of its screens is shown.
- **The shell is tvOS's own** (`TVApp.swift`): the side bar (`.tabViewStyle(.sidebarAdaptable)`) with the search, a tab a sport followed, and the settings. A sport's tab is a stack of full-screen pages on its home.
- **A sport's home** (`TVHome.swift`) is shelves: the games of the day or of the week as cards, with buttons above for the day before, the next, a jump, the no-spoiler mode and, for the colleges, which games; then the news, the favourites, and the ways to the tables and the teams. The remote starts on the first game. `TVBoard.swift` reads every sport's scores into one shape for it.
- **The pages are built from a small kit** (`TVKit.swift`): `TVPage`, `TVShelf`, `TVHero`, `TVTable` (a line a team or a player, white under the remote as a line of a tvOS list, opening its page), `TVBlock`, `TVFacts`, `TVFigures`; `TVMatchHero`, `TVBracket`, `TVAthletePage` and `TVCompare` are shared by the sports. A page scrolls only as the remote goes from one thing to the next, so everything on a page takes the remote, the lines that lead nowhere included (`TVStillRow`): nothing is left that can't be reached.
- **Each sport's pages are in its folder** (`TV/NBA`, `NFL` with college football, `MLB`, `NHL`, `Hoops` for the WNBA and college basketball, `Soccer`): the game, the team, the tables with the bracket and the players ranked, the recap of a night or a week, and for the NBA the Cup, a series, the awards' voting, coaches, colleges and the articles. `TVRoutes.swift` sends a `Route`, the iPhone app's, to its page.
- **Search** is tvOS's (`.searchable`): its keyboard, the sports as scopes under it, the results as a grid of cards. Comparing two players opens the same search over the page.
- **Type and sizes are tvOS's.** The app is always dark.
- **Links out of the app** (`Shared/Links.swift`, used by the iPhone too): an Apple TV has no browser, so a link opens in an app or not at all. A YouTube page is tried as it is, then as `youtube://…`; a game of the NBA as its universal link. Whether YouTube's and the NBA's tvOS apps take them is not known: neither documents it, and the simulator has neither. When nothing takes a link, the app says so.
- **What an Apple TV has not**: no web view (an article's embedded graphics are left out, and said to be), no calendar (the jump is a menu of the days around), no pull to refresh (the pages keep themselves fresh, a game every 30 s while it is live), no map of the colleges.
- **The icon** is the iPhone's clock in two layers, the violet behind and the clock in front, with the top shelf's pictures: `Support/icon.swift` draws them into `TV/Assets.xcassets`.
- **Checking a screen**: `./tv.sh shot.png -sport nfl -place tables` (or `-open game:…`, `-tab search`) runs the app in the tvOS Simulator and takes a screenshot; `./tvui.sh folder "select;down:4;shot:box"` presses the remote (`TVUITests/Remote.swift`).
- **Three of the iPhone app's names changed for it**: `.buttonStyle(.flat)`, `.pill` and `.panel(isPresented:)` (`Shared/Styles.swift`) are SwiftUI's `.plain`, `.glass` and `.sheet`. They date from the first attempt and were kept: they cost nothing.
- Checked in the simulator, with the remote: the home of the eight sports, their tables, a game of the NBA, the NFL, the NHL, MLB and the Champions League, an NBA team, a player from top to bottom, the comparison, the night in brief, the playoffs and the Cup, the search and the settings. Not checked: a real Apple TV, the links to YouTube and to the NBA app, the team pages and the recaps of the other sports, college basketball's bracket, a live baseball or football game, VoiceOver.
- Not done: a top shelf that shows tonight's games (it shows a picture), playing a video in the app, the same helper written once for the previews, the rules and the win-probability chart that each sport's folder has its own of.

### WNBA

Added on 2026-12-21, out of season, as a seventh sport (an amber, the player in place of the ball). It is college basketball's screens on another league: `HoopsModel` holds what the two share (the games by day read as the NBA's, a game in full, the players ranked on a figure), `CollegeHoopsModel` and `WNBAModel` what each has of its own; `CollegeKit` became `HoopsKit`. The WNBA's own: four quarters, the league as one table with a line under the eighth team (the playoffs take the eight best records, whatever the conference), its two conferences, and the playoffs as a tree (1-8, 4-5, 2-7, 3-6, not redrawn; best of three, five, seven). Between two seasons ESPN's day is the first of the next one: the season that ended is shown, opening on its last game. No salaries (ESPN has none), no season menu yet.

### Champions League

Added on 2026-12-23 as an eighth sport (a steel blue, the ball), the first that is not American. Football has little in common with the other sports' data, so it has its own kit (`SoccerKit`) and its own screens (`Soccer/`), on a `SoccerModel` that is a `DailyStore`; it shares the day strip, the top of a game's page (`MatchupHeader`, the home team on the left), the no-spoiler mode, the favourites and the search.

- **ESPN's scoreboard gives no calendar for the league and refuses ranges of dates, but takes a month** (`dates=202612`): a season is ten months asked at once, kept an hour while it is played and for good once it is over. The days of the scores, the knockout rounds and a club's matches all come from that one list; a day on screen is asked for itself and patches the list.
- **The scores list the days of matches only**, weeks apart, so each cell of the strip says its month in place of the day of the week (`DailyStore.sparse`). They open on the last day that had matches.
- **A match's page** has three parts: what happened (goals with who gave them, cards, changes; the home team's on the left, the minute in the middle), the figures of both teams as bars, and the line-ups. A shootout shows as penalties in brackets beside the score, and ESPN's own sentence says how a tie was settled.
- **Standings**: the league phase as one table of 36 (a green line under the 8th, an orange one under the 24th), the knockout rounds, and the scorers and passers. The knockout rounds are the same tree as the playoffs' from the round of 16 to the final (the goals over both legs beside each club, the legs one by one under them), with the play-offs before it as cards of ties (each leg, then both together; the legs open from chips under them); until the round of 16 is drawn every round is such cards. ESPN does not give the draw: a tie's place in the tree comes from who its winner met next, and while the next round is unknown the round of 16 is laid out by the places of the league phase as UEFA pairs them (1-2 with 7-8, 5-6 with 3-4), which leaves the side of each pair a guess until the quarter-finals are known. The season menu goes back to 2024-25, the first of this format.
- **A club's page** shows its place in the league phase, its matches of the season and its squad by line; **a player's** his season in the Champions League match by match. ESPN gives a player's matches in his domestic league unless his club and this league are both named in the request. Heights and weights come in feet and pounds and are shown in metres and kilos.
- **The search** finds the clubs in the league's own list and the players in ESPN's site search, kept to football: players of clubs outside the competition are found too.
- **Portraits come from FotMob** where ESPN has none, which is most players: its search gives its id of a player from his name (his club settles a shared name), and its pictures are filed by that id (`SoccerKit/Portrait.swift`). The id is kept on disk for good, a player not found is tried again after a week. The scorers and a player's page use them. FotMob's own player data (`/api/data`) answers 403 to requests its site has not signed, so the pages stay on ESPN's data.
- Not done: French TV channels (the guide read is beIN's, which does not have this competition), the kicks of a shootout one by one, portraits in the squads and line-ups, the qualifying rounds, which ESPN files as another league.
- `-sport ucl`, `-day 20261209`, `-open match:401915367` (or `team:86`, `player:231388`), `-table knockout` (or `scorers`), `-season 2025`.

### Earnings and awards on a player's page

Added on 2026-12-21. The salary section opens on the sum of the contracts as one bar: what is earned, full, and what is to come, faded; the season being played is split by the share of its regular season already played. The NBA has it (ESPN's past seasons, Basketball-Reference's seasons to come, options counted), and the NFL, whose players' pages gain a salary section (ESPN's contracts, the seasons to come too, said not to be all guaranteed). ESPN has no contracts for MLB or the NHL.

An NBA player's page says where he stands for the awards that ask for 65 games (MVP, Defensive Player, Most Improved, All-NBA, All-Defensive): the 82 games as one bar with a mark at 65, his games that count from the left (20 minutes, and two of 15 to 19), the games gone by without him from the right, and how many he can still miss. Left out: the 62 games of a player hurt for the rest of the season, and appeals. No other league asks for a number of games for its awards, so no other has it.

### Two players side by side

Added on 2026-12-30. A player's page has a button beside its star (two figures joined by a dotted line): it asks for another player of the same sport in a sheet, the sport's own search kept to its players, with the favourites and the recent searches before a word is typed. The comparison is then a page of the stack like any other (`Route.compare`, `CompareView`): the two players face to face on their teams' colours (each opens his page), how many figures each has the better of, then a section a subject, a row a figure. The left player's figure, what it is, the right player's; the better one in bold, and under them a bar split by the part each has of the two, the better part in its player's colour. Two teammates, or two teams of colours too close, get a second colour for the right player. The toolbar swaps the sides and picks another player to compare with.

- **What is compared** is worked out in the kits, with no UI (`Comparison` in `NBAKit`, built from two cards in `NBAKit`, `LeagueKit` and `SoccerKit`), so it is tested there. The NBA: the profile, the season, the playoffs, the career averages, the titles and awards by how many times each was won, the contracts. The leagues ESPN alone feeds: the profile, the season's figures with their ranks in the league, the tables of the career that both have (a quarterback and a receiver share their rushing, not their passing; a skater and a goaltender share nothing), the awards, the contracts where there are any. The Champions League: the profile and the season's totals.
- **Which way a figure is read** is said figure by figure: turnovers, interceptions thrown, an ERA, goals against, cards are better low; an age, a height, penalty minutes, an interception in a season's summary (a quarterback's loss, a defender's gain) are compared on nothing. What holds two figures ("6.4-15.2") is shown and not compared.
- **The page fits its width**: under 700 points the sections follow one another and each player stands under his portrait; from 700 points (an iPad's page) the top is one line with large portraits and the sections stand in two columns (`Columns`).
- `-open compare:5104157:3112335` opens a comparison of the sport on screen.
- **Checked** in the simulator: the NBA (light and dark, the iPad on its side and upright, the whole way from a player's page through the search), the NFL, the NHL, MLB, the WNBA and the Champions League on an iPhone; the NFL in the Mac's panel. **Not checked**: the colleges, the sheet on the Mac, a retired player, the iPhone Duo's two panes.
- **Not done**: more than two players, a comparison kept among the favourites, two seasons of one player, per-game figures for the leagues whose career tables are totals.

### How teams qualify, under each tree

Under the tree of every league's playoffs, in small, a few lines say how a team gets there and how the rounds are played: how many teams, who qualifies directly, who rests, whether teams are seeded again, and the length of the series (`Bracket/PlayoffRules.swift`). The lines follow the season on screen where the rules changed: the NBA's play-in since 2020-21, the NFL's seventh team a conference since 2020. The NBA Cup, which is not the playoffs, has none.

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
| **Sports** | Several sports in one app: the choice of the sports, the menu that goes from one to another, and the NFL (scores by week, games, standings, playoff picture, teams, players, rankings, search). MLB the same way (scores by day, games inning by inning, standings with the wild card race, teams, players, rankings, the day in brief) and the NHL (goals, skaters and goalies, standings in points with the wild cards). |
| **Colleges** | College football (FBS) and men's college basketball (Division I): scores limited to the Top 25, a conference or everyone, with the favourites always; polls, conference standings, football's twelve-team playoff and basketball's bracket; game pages, teams, players, rankings, search. |
| **v2** | Home Screen or Lock Screen widget, Live Activity / Dynamic Island to follow a game (probably needs the paid account) |
| **iPad** | The same app laid out for a wide window: a rail of the sports, a list and its page side by side, the standings over the whole width. |
| **Not planned** | Push notifications (they would need a server), landscape on a phone |

## Architecture

```
macos-nba-scores/
├── app/                      # Mac app (unchanged, apart from Package.swift)
│   ├── Package.swift         # + .iOS("26.0"), + "NBAKit" library product
│   ├── Sources/NBAKit/       # shared, Foundation only
│   ├── Sources/LeagueKit/    # what ESPN gives the same way for every league: a team, a player, the search, YouTube's pages
│   ├── Sources/NFLKit/, MLBKit/, NHLKit/   # what each league has of its own; with LeagueKit, the iOS app's only
│   └── Sources/HoopsKit/     # college basketball and the WNBA; college football is NFLKit asked of another league
└── ios/
    ├── PLAN.md
    ├── project.yml           # XcodeGen: iOS app target + dependency on the local package ../app (NBAKit, LeagueKit, NFLKit, MLBKit, NHLKit)
    └── NBAScores/
        ├── App.swift         # TabView Scores / Standings / Search, of the sport on screen
        ├── AppModel.swift    # what the sports share (sport, pages, favourites, no-spoiler mode) and the NBA's data
        ├── Sport/            # the sports, their choice, the menu that goes from one to another
        ├── League/           # LeagueStore, which a league's model stands on, and the player's card of every league
        ├── NFL/ MLB/ NHL/    # each league's model and screens
        ├── NCAA/             # college football and basketball: their models, and what the colleges have of their own
        ├── Scores/ Game/ Player/ Team/ Search/ Standings/ …   # the NBA's screens, and what both sports use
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

On 2026-12-15 the app became several sports in one, on the `multi-sport` branch: the first screen, the menu of the sports at the top of each tab, and the NFL as described above, each screen checked in the iPhone 17 simulator, the change of sport on the folded iPhone Duo's too. `NFLKit` has 47 tests on fixtures of week 14 of the 2026 season. Not seen, for want of one that morning: an NFL game being played (the ball, the down and distance, the drive on top), a playoff round, and the two panes of the open iPhone Duo with the NFL.

MLB joined the same day, on the `mlb` branch, after what the leagues share was moved to `LeagueKit` and `LeagueStore`: each of its screens was checked in the iPhone 17 simulator on the 2026 season, and `MLBKit` has 26 tests on fixtures of 15 September 2026.

The NHL joined the same day, on the `nhl` branch: each of its screens was checked in the iPhone 17 simulator on the season being played, its tree on the 2026 playoffs, and `NHLKit` has 15 tests.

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
