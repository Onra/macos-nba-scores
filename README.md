# Money Time

[![License: MIT](https://img.shields.io/badge/license-MIT-green.svg)](LICENSE)

Money Time is a scores app for the Mac's menu bar, the iPhone, the iPad and the Apple TV. It follows the NBA, the NFL, MLB, the NHL, the WNBA, college football and basketball, and the Champions League: the scores of any day or week of a season, every game in full, the standings with the tree of the playoffs, the teams, the players and a search. You pick the sports you follow, and go from one to another from a menu.

The Mac, the iPhone and the iPad show the same screens, written once in SwiftUI (`ios/`), on data kits with no UI (`app/`). The Apple TV has screens of its own, made for the remote, on the same data. The data comes from ESPN's public API, which does not need an API key.

| Scores | A game | A player |
| :---: | :---: | :---: |
| <img src="screenshots/scores.png" alt="The panel on the NBA's scores of a day: the strip of days, then each game with its score and a Recap button" width="250"> | <img src="screenshots/game.png" alt="An NFL game: the score by quarter, the win probability through the game and the scoring plays" width="250"> | <img src="screenshots/player.png" alt="A player's page: photo, this season's averages against his career's, bio, and his contracts as a bar of what is earned and what is to come" width="250"> |

| Standings | A knockout tree | Two panes |
| :---: | :---: | :---: |
| <img src="screenshots/standings.png" alt="The NFL's standings by division" width="250"> | <img src="screenshots/bracket.png" alt="The Champions League's knockout rounds as a tree, from the round of 16" width="250"> | <img src="screenshots/two-panes.png" alt="The panel with two panes: the NHL's scores on the left, the game picked on the right" width="420"> |

## On the Mac

The menu bar shows the symbol of the sport on screen, plus `● 3` in the accent colour while three of its games are live. A click, or `⌥⌘B` from anywhere, opens a panel under it; a click elsewhere or `Esc` closes it. `Esc` first goes back a page, `⌘R` asks again for the scores. Right-click the icon for Refresh, Two Panes (a list on the left, the page picked in it on the right), Launch at Login, Settings and Quit. Links to videos and articles open in the browser.

```sh
brew install xcodegen
git clone https://github.com/Onra/macos-nba-scores
cd macos-nba-scores/ios
./mac.sh install
```

This builds `Money Time.app`, copies it to `/Applications` and opens it. The app is signed ad hoc, for your own Mac. Run the same command again to update it. It needs macOS 26 and Xcode.

Money Time replaces the two menu bar apps there were before it, NBA Scores (this repository's first app) and [NFL Scores](https://github.com/Onra/macos-nfl-scores): one app, every sport, and the features of the iPhone app.

## On the iPhone and the iPad

On an iPad the app is laid out for the width: the sports down a rail at the side, the scores beside the game picked in them, and the standings over the whole screen, two tables side by side.

```sh
cd ios
xcodegen                   # writes NBAScores.xcodeproj from project.yml
open NBAScores.xcodeproj   # then run on a simulator or an iPhone
```

`./run.sh shot.png` builds the app, runs it in the iOS Simulator and takes a screenshot. `./ui.sh folder "steps"` walks through the app (taps, swipes, typing) and takes a screenshot at each step asked for. `./deploy.sh` builds the app and puts it on the iPhone that is plugged in or on the same Wi-Fi. On the open iPhone Duo the app shows two panes; `DEVICE=<identifier> ./wide.sh 951x669 shot.png` runs it at that size in a simulator, and `./probe.sh` prints what a device gives the app to draw in.

## On the Apple TV

The same sports and the same pages, with the interface of a tvOS app: the side bar with a tab a sport, a home of shelves (the games of the day, the news, the favourites), full-screen pages for a game, a team or a player, tables whose every line takes the remote, and tvOS's own search. It is always dark.

```sh
cd ios
./tv.sh shot.png -sport nba                       # builds it, runs it in the tvOS Simulator, takes a screenshot
./tvui.sh shots "select;down:4;shot:box" -sport nhl   # presses the remote, and takes a screenshot where asked
```

It has only run in the simulator so far. An Apple TV has no browser: the highlights and the recaps open in YouTube's or the NBA's app when they take the link, which is not verified.

## What it shows

- **Scores**: every game of a day (of a week, for football), with the local start time, the TV network (and the French channel when beIN shows the game), records, the score, and a **Recap** button to the highlights once it is over. A strip of days or weeks goes through the season; a no-spoiler mode hides the results. Live games refresh every 30 seconds, the rest every 5 minutes.
- **A game**: the score by period, the win probability as a chart, the box score, the scoring plays, and what each sport has of its own: drives in football, innings in baseball, goals in hockey, line-ups and a timeline in the Champions League. The articles about a game open in the app.
- **Standings**: each league's tables, the race for the playoffs, the players ranked on a figure, and the playoffs as a tree, one round a page, for this season and the ones before. The NBA Cup, college polls and March Madness too.
- **Teams and players**: a team's record, schedule and roster; a player's bio, figures, career, and for the NBA his salary (earned and to come), titles, awards with their voting, and where he stands for the awards that ask for 65 games.
- **Two players side by side**: from a player's page, pick another player of the same sport in a search; the app sets their profiles, seasons, careers, awards and contracts face to face, figure by figure, with who has the better of each. On an iPad the comparison stands in two columns.
- **NBA extras**: coaches' pages, and colleges on a map of the United States with their NBA players.
- **Search**, favourites, and a settings page with the sports followed and what the app keeps on disk, sport by sport.

`ios/PLAN.md` records what is decided and why, sport by sport.

## How it works

`app/` is a Swift package of data kits: `NBAKit` (ESPN's parsing, the fetches, the disk cache, and everything the NBA has), `LeagueKit` (what ESPN gives the same way for every league), then `NFLKit`, `MLBKit`, `NHLKit`, `HoopsKit` (college basketball and the WNBA) and `SoccerKit`. `ios/NBAScores` holds the screens, and `ios/Mac` the Mac's menu bar around them: the status item, the panel, and the UIKit names the screens use, given to AppKit. `ios/TV` holds the Apple TV's screens, on the models of `ios/NBAScores`.

For the NBA:

| What | Where from |
| --- | --- |
| Scores, box scores, standings, team pages, player bio and stats, search | ESPN's public API |
| Salary of each season under contract | ESPN |
| Salaries of the seasons to come, with options | Basketball-Reference, one page for every player, fetched at most once a day |
| Injuries and estimated return dates | ESPN |
| NBA champions, for the titles on a card | Basketball-Reference, one page, kept for a week |
| Award voting, Coach of the Year included | Basketball-Reference, one page per season, kept for good |
| Coaches: who coached a team's season, and their pages | Basketball-Reference, kept a day for today's coaches, for good for a past season |
| Colleges: the team, its colours and logo, this season | ESPN's college basketball API, kept 30 days |
| Colleges: the university, where it is, its facts, the team's history | Wikipedia, kept 30 days |
| Colleges: their NBA players | Basketball-Reference, its index of colleges (kept 30 days) and the college's page (kept a week with the rest) |
| The map of the United States | us-atlas (US Census shapes), built into the app by `app/Support/usmap.py` |
| Photos of today's head coaches that Basketball-Reference does not have | NBA.com |
| NBA Cup results and tables | ESPN's scoreboard of each day of the Cup, with the Cup tiebreakers applied |
| NBA Cup group names and clinch marks | NBA.com. When it does not answer, groups are found from the schedule and shown without a letter |
| Playoff bracket | ESPN's scoreboard of each day from April to June, and the standings for the seeds |

What does not change is cached under `~/Library/Caches/nba-bar`: a finished day of the Cup or the playoffs is never fetched again, nor is a past season of a team. The first time you open a past season's Cup or playoffs, the app fetches every day of it, which takes a few seconds.


The other leagues come from ESPN alone, but for the Champions League's portraits, which are FotMob's where ESPN has none, and the French TV channels, which are beIN's guide.

What does not change is cached under `~/Library/Caches/nba-bar`, one folder a league: the settings show what each weighs and clear it.

## Development

```sh
cd app && swift test
cd ../ios && ./mac.sh shot /tmp/panel.png -sport nfl -tab standings
```

The tests run the parsing, the tiebreakers and the brackets against saved answers of ESPN and Basketball-Reference. The second command draws the Mac's panel into a file without showing it, on live data, with the launch arguments the iPhone app takes (`ios/NBAScores/App.swift` lists them): the screenshots above come from it.

## Troubleshooting

- **"Couldn't reach ESPN"**: check the connection, then try again. The app keeps showing what it had.
- **A card has no future salaries, or no titles**: Basketball-Reference did not answer, which happens when it is asked too often. The card is built again 6 hours later.
- **Start over**: clear the cache in the settings, or quit the app and delete `~/Library/Caches/nba-bar`.

## Disclaimer

This project is not affiliated with the NBA, the NFL, MLB, the NHL, the WNBA, the NCAA, UEFA, ESPN, Basketball-Reference, FotMob, beIN or Apple. Team names and logos belong to their owners. The data comes from public pages and APIs that may change or stop without notice.

## License

[MIT](LICENSE)
