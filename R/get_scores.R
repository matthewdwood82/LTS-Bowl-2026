# Packages and one-function-per-file scoring helpers.
source("R/libraries.R")
source("R/sleeper_matchup_scores.R")
source("R/get_sleeper_scores.R")
source("R/get_league_names.R")
source("R/get_franchises.R")
source("R/get_score_data.R")
source("R/empty_playoff_results.R")
source("R/get_playoff_results.R")
source("R/get_sleeper_playoff_results.R")
source("R/get_all_playoff_results.R")
source("R/get_weekly_award.R")
source("R/get_weekly_awards.R")
source("R/get_total_points.R")
source("R/get_survival_tables.R")
source("R/get_survival_results.R")
source("R/get_conn.R")

df_league_names <- get_league_names(lts_conn)
v_rename <- setNames(df_league_names$league_name, df_league_names$league)
df_franchises <- get_franchises(lts_conn, v_rename)

readr::write_lines(update_week, "./dat/update_week.txt")

df_scores <- get_score_data(lts_conn, v_rename, df_franchises, this_week)
readr::write_csv(df_scores, "dat/df_scores.csv")

df_playoffs <- get_all_playoff_results(
  lts_conn, v_rename, df_scores, df_franchises, update_week, playoff_week_start
)
readr::write_csv(df_playoffs, "dat/df_playoffs.csv")

df_weekly <- get_weekly_awards(df_scores)
readr::write_csv(df_weekly, "dat/df_weekly.csv")

df_total_points <- get_total_points(df_scores)
readr::write_csv(df_total_points, "dat/df_total_points.csv")

df_survival <- get_survival_results(
  df_scores, survival_eliminations, survival_max_week, survival_source
)
readr::write_csv(df_survival$survived, "dat/df_survived.csv")
readr::write_csv(df_survival$eliminated, "dat/df_eliminated.csv")
