# Living the Stream Bowl — scoring site

Quarto + R site that pulls four Sleeper leagues via
[`ffscrapr`](https://ffscrapr.ffverse.com/) and publishes weekly awards, total
points, all results, league playoff results and the survivor pool to
<https://matthewdwood82.github.io/LTS-Bowl-2026/>.

## Annual rollover checklist

Everything season-specific lives in **`R/config.R`**. To roll the site forward:

1. Create the new repo from last year's (e.g. `LTS-Bowl-2026` → `LTS-Bowl-2027`).
2. Edit `R/config.R` only:
   - `v_league_ids` — this year's four Sleeper league IDs, `L1`..`L4`.
   - `season` — the NFL season year.
   - `season_anchor` — `season_start_date` from
     <https://api.sleeper.app/v1/state/nfl> (the Wednesday before the Thursday
     opener).
   - `playoff_week_start` — first week of the Sleeper playoff bracket.
   - `survival_eliminations` — cuts by NFL week; currently three in Weeks 1–14,
     two in Weeks 15–16, and one in Week 17 (48 entrants, one winner).
3. Keep the computed `update_week` and `survival_max_week` and set
   `survival_source <- "auto"` in `R/config.R`.
4. Update the bylaws link and the LM Discord links in `index.qmd`.
5. Uncomment the `schedule:` block in `.github/workflows/update-scores.yml` if
   you commented it out at the end of last season.
6. In repo Settings → Pages, confirm the source is the `gh-pages` branch.

## Eliminator scoring and overrides

The Eliminator updates automatically through Week 17, then stops eliminating
teams. Only completed weeks are scored. Teams are identified by league and roster
ID, so duplicate team names and renames do not affect eligibility. Weekly ties
are broken by cumulative points; an exact tie on both uses league and roster ID
for a reproducible result.

Scores come directly from Sleeper's weekly matchup endpoint, which includes
bye and non-bracket rosters even when they have no opponent. League-playoff byes
(including the top two seeds in Week 15) do not exempt teams from Eliminator cuts.
Commissioner score overrides take precedence; if a team total is absent, a
complete set of starter scores is summed. Missing scores or rosters stop the
update rather than treating an unknown score as zero.

No playoff switchover is needed. `R/config.R` retains optional overrides:
hardcode `update_week` at the end of the season, lower `survival_max_week` to
freeze results, or set `survival_source <- "manual"` to publish the emergency
manual result tables. Manual CSVs contain the complete published history, not
weekly score inputs.

## How it runs

The Playoffs section reads generated `dat/df_playoffs.csv`: one row per completed
championship-bracket game across the four leagues, including labeled third- and
fifth-place matchups. It excludes byes, toilet-bowl games, and cross-league LTS
Bowl standings. A result requires both the site's `update_week` cutoff and a
resolved Sleeper bracket winner; tied scores use Sleeper's winner.

Playoff results reuse the all-roster score recovery and identify games using
bracket participants, not bracket game IDs as weekly matchup IDs. Only standard,
one-week-per-round playoffs are supported. Unsupported formats, mismatched start
weeks, and inconsistent completed results stop the update rather than publish
guessed scores. No completed games produces an empty-state message on the site.

Two GitHub Actions workflows, no local R required:

| Workflow | Trigger | What it does |
| --- | --- | --- |
| **Update Scores** (`update-scores.yml`) | Tue 11:30a ET cron, push to `main`, manual | Runs `R/get_scores.R`, then commits the regenerated `dat/*.csv` back to the branch |
| **Quarto Publish** (`quarto-publish.yml`) | Daily 4a ET, Tue 12p ET, push to `main`, manual | Renders `index.qmd` and publishes it to the `gh-pages` branch |

The rendered `index.html` is **not** committed to `main` — GitHub Pages serves
it from `gh-pages`, which Quarto Publish writes. It is gitignored so local
renders don't show up as changes.

The `dat/*.csv` files **are** committed on purpose. They are the only thing the
Quarto render reads, which keeps rendering fast and, more importantly, keeps
the published site working even when Sleeper's API is slow or down. Update
Scores is the only thing that should write them; don't hand-edit them. The two
exceptions are `dat/df_survived_manual.csv` and `dat/df_eliminated_manual.csv`,
which are only used when the emergency `survival_source <- "manual"` override
is selected.

## Layout

```
R/config.R         season settings + in-season toggles  <- the file you edit
R/libraries.R      shared library() preamble
R/get_conn.R       ffscrapr connections to the four leagues
R/get_scores.R     entry point: setup, data-frame calls, and output writes
R/get_*.R          scoring functions, one named function per file
R/sleeper_matchup_scores.R all-roster scores, including byes/non-bracket teams
R/empty_playoff_results.R typed empty playoff result table
R/site_helpers.R   lts_datatable(), shared table formatting for index.qmd
index.qmd          the site
dat/*.csv          generated data, committed (see above)
custom.scss        theme
```

## Working locally

Dependencies are pinned with [renv](https://rstudio.github.io/renv/):

```r
renv::restore()        # install the pinned package versions
source("R/get_scores.R")  # refresh dat/*.csv
quarto::quarto_render("index.qmd")
```

If you add a package, add it to `R/libraries.R` and run `renv::snapshot()` so
the CI runners install it too.

Scoring helpers take their inputs explicitly and do not write published files.
`get_survival_results()` selects computed or manual tables; the entry point
writes both. API helpers retrieve data, while calculation helpers can run
offline on supplied data. For example, inspect weekly awards without refreshing
Sleeper data or replacing any CSVs:

```r
source("R/libraries.R")
source("R/get_weekly_award.R")
source("R/get_weekly_awards.R")
scores <- readr::read_csv("dat/df_scores.csv", show_col_types = FALSE)
awards <- get_weekly_awards(scores)
```

Run the offline regression checks from the repository root:

```sh
Rscript tests/test-eliminator.R
Rscript tests/test-playoffs.R
Rscript tests/test-scores.R
```

The Update Scores workflow runs these checks before refreshing any score files.
