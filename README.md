# Football Predictor (Flutter)

Football Predictor is a standalone app for Android, iPhone, Windows, macOS and Linux. It downloads fixtures and results itself and runs the statistical models on the device. There is no server to host.

## Competitions (strict filtering)

| Type | Competitions | Selected by |
|---|---|---|
| Domestic, top men's division only | Premier League, LaLiga, Serie A, Bundesliga, Ligue 1, Primeira Liga, Eredivisie, Belgian Pro League, Scottish Premiership, Super League Greece | football-data.co.uk division codes `E0 SP1 I1 D1 F1 P1 N1 B1 SC0 G1` |
| UEFA, men's clubs | Champions League, Europa League, Conference League | UEFA `competitionId` `1`, `14`, `2019` |

The filtering rules are in `lib/core/competitions.dart` and `lib/core/data_sources.dart`:
- **Explicit IDs only.** Competitions are whitelisted by ID; there is no country or club-name search. Rows from any other division in the fixtures file (E1, D2, I2 and so on) are rejected and counted.
- **UEFA checks.** Each UEFA match must have `age = ADULT`, `sex = MALE` and `teamCategory = CLUB`. Both teams must be `DOMESTIC_MEN_TEAM_A`, which rules out reserve, youth and women's teams. Placeholder teams such as "Winner of match X" are rejected.
- **Club membership.** Clubs are checked against the current season's results for that division. Promotion and relegation are therefore picked up automatically each season, with no hard-coded club lists. If a club can't be verified, the match is marked NO BET.
- **Stored with each fixture:** the competition ID (e.g. `FD-E0`, `UEFA-1`) and the competition name.
- **Duplicates.** Exact duplicates and same-day conflicts across competitions are removed.

## Model

| | Domestic | UEFA |
|---|---|---|
| Ratings | Time-weighted Poisson ratings (60% xG + 40% goals), this season + last | Pooled over all 3 competitions and 2 seasons (incl. qualifiers); clubs shrunk toward their country's strength; goals capped at 4 |
| Market | 20% model / 80% de-vigged bookmaker odds | No odds in the feed, so model-only (small extra caution penalty) |
| Corners / cards | Own rating models; referee factor for cards | Not available, so not shown |
| Backtest, out of sample | SELECT picks: 85% predicted, 87.7% actual; 1X2 Brier 0.560 vs market 0.559 | Jul–Dec 2026: Brier 0.570 vs naive baseline 0.636; SELECT picks: 83% predicted, 86% actual |

Data sources: [football-data.co.uk](https://www.football-data.co.uk) and the UEFA.com match data feed. The UEFA feed is unofficial, so if UEFA changes it the UEFA section will need an update.

The app also does the following:
- Stores data efficiently: the local cache is about 3 MB.
- Downloads about 8 MB (compressed) on first run; later refreshes are small and incremental.
- Saves every prediction and scores it once the result is in (the Record tab).

## Build

Flutter is at `~/development/flutter/bin`. Always pass `--no-version-check` on this machine.

```bash
export PATH=$HOME/development/flutter/bin:$PATH
cd ~/football_predictor_app
flutter --no-version-check pub get
flutter --no-version-check analyze
flutter --no-version-check test                     # core + UI overflow tests (5 screen sizes)
```

| Platform | Command | Where |
|---|---|---|
| Android | `flutter build apk --release --split-per-abi` | here (done: `~/Downloads/FootballPredictor/`) |
| Linux desktop | `sudo apt install clang cmake ninja-build pkg-config libgtk-3-dev` once, then `flutter build linux --release` | here |
| Windows | `flutter build windows --release` | a Windows PC with Visual Studio (Desktop C++) |
| macOS | `flutter build macos --release` | a Mac with Xcode |
| iPhone | `flutter build ipa` (or run from Xcode) | a Mac with Xcode + Apple developer account |

Android release builds are currently signed with the debug key. That's fine for installing on your own phone, but Google Play needs your own signing key.

## Developer tools

```bash
dart run bin/predict_cli.dart 2026-12-08 3       # predictions in the terminal
dart run bin/backtest_uefa.dart 12 4 1 3 365     # UEFA walk-forward backtest
flutter test test_screens --update-goldens        # regenerate screenshots (docs/screenshots)
```

The Python version in `~/football_predictor` is still used for research and the domestic-league backtests.

## Linux desktop install

```bash
linux/packaging/install.sh --build    # rebuild + install/update (no root needed)
linux/packaging/install.sh --uninstall
```

This installs:
- the program in `~/.local/opt/football-predictor`
- the `football-predictor` terminal command
- an entry in the applications menu, with its icon
- a shortcut on the desktop

Your saved predictions live in `~/.local/share/com.ibnsheikh.football_predictor_app` and are kept when you update or uninstall.
