library(dplyr)
source("R/sleeper_scores.R")
source("R/survival.R")

expect_error <- function(expr, pattern) {
  error <- tryCatch(force(expr), error = identity)
  stopifnot(inherits(error, "error"), grepl(pattern, conditionMessage(error)))
}

cuts <- local({
  source("R/config.R", local = TRUE)
  survival_eliminations
})
scores <- expand.grid(
  week = 1:18, franchise_id = as.character(1:12), league = paste0("L", 1:4),
  stringsAsFactors = FALSE
) %>%
  mutate(
    franchise_name = paste(league, franchise_id),
    user_name = franchise_name,
    franchise_score = as.numeric(factor(franchise_name))
  )
scores$franchise_score[scores$week == 18] <- NA_real_

# Every scheduled cut happens once, including all three playoff weeks.
full <- get_survival_tables(scores, cuts, 18)
stopifnot(
  identical(as.integer(table(full$survived$`Survival Week`)), 48L - cumsum(cuts)),
  identical(as.integer(table(full$eliminated$`Eliminated Week`)), cuts),
  identical(as.integer(table(full$survived$`Survival Week`))[15:17], c(3L, 2L, 1L)),
  identical(as.integer(table(full$eliminated$`Eliminated Week`))[15:17], c(3L, 1L, 1L)),
  nrow(full$eliminated) == 47L,
  !anyDuplicated(full$eliminated[c("League", "Owner")]),
  sum(full$survived$`Survival Week` == 17) == 1L,
  identical(names(full$survived), c("Survival Week", "League", "Team", "Owner", "Score", "Cumulative Score")),
  identical(names(full$eliminated), c("Eliminated Week", "League", "Team", "Owner", "Score", "Cumulative Score at Elimination"))
)

# Partial scores cannot affect a completed-week cutoff; offseason data is ignored.
completed <- get_survival_tables(scores, cuts, 14)
partial <- scores
partial$franchise_score[partial$week > 14] <- NA_real_
stopifnot(
  identical(completed, get_survival_tables(partial, cuts, 14)),
  identical(full, get_survival_tables(scores, cuts, 100)),
  nrow(get_survival_tables(scores, cuts, 0)$survived) == 0L,
  nrow(get_survival_tables(scores, cuts, -1)$eliminated) == 0L
)

# Names may collide or change; eliminated roster IDs must never reenter.
identity_scores <- tibble::tibble(
  week = rep(1:2, each = 4),
  league = rep(c("L1", "L1", "L2", "L2"), 2),
  franchise_id = rep(c("1", "2", "1", "2"), 2),
  franchise_name = c(rep("Same name", 4), rep("New name", 4)),
  user_name = rep(c("A", "B", "C", "D"), 2),
  franchise_score = c(0, 20, 30, 40, 1000, 10, 20, 30)
)
identity_result <- get_survival_tables(identity_scores, c(1L, 1L), 2)
stopifnot(
  identical(sort(identity_result$eliminated$Owner), c("A", "B")),
  identical(sort(identity_result$survived$Owner[identity_result$survived$`Survival Week` == 2]), c("C", "D"))
)

# Cumulative points break actual ties, but cannot outweigh a higher weekly score.
tie_scores <- tibble::tibble(
  week = c(1L, 1L, 2L, 2L), league = "L1", franchise_id = c("1", "2", "1", "2"),
  franchise_name = c("A", "B", "A", "B"), user_name = c("A", "B", "A", "B"),
  franchise_score = c(10000, 0, 100, 100)
)
stopifnot(get_survival_tables(tie_scores, c(0L, 1L), 2)$eliminated$Owner == "B")
tie_scores$franchise_score[4] <- 100.01
stopifnot(get_survival_tables(tie_scores, c(0L, 1L), 2)$eliminated$Owner == "A")
tie_scores$franchise_score <- 100
stopifnot(identical(
  get_survival_tables(tie_scores, c(0L, 1L), 2),
  get_survival_tables(tie_scores[c(4, 2, 3, 1), ], c(0L, 1L), 2)
))

expect_error(get_survival_tables(scores[scores$week != 3, ], cuts, 14), "every completed week")
expect_error(get_survival_tables(scores[-1, ], cuts, 14), "every roster")
expect_error(get_survival_tables(bind_rows(scores, scores[1, ]), cuts, 14), "unique league/roster/week")
invalid <- scores
invalid$franchise_score[1] <- NA_real_
expect_error(get_survival_tables(invalid, cuts, 14), "missing or invalid")
expect_error(get_survival_tables(scores, c(48L), 1), "leave no winner")
expect_error(get_survival_tables(scores, c(3, -1), 1), "nonnegative")
expect_error(get_survival_tables(scores, cuts, NA_real_), "whole-number week")

# Byes and non-bracket teams keep real scores without fictitious opponents.
matchups <- list(
  list(roster_id = 1L, matchup_id = 1L, points = 100),
  list(roster_id = 2L, matchup_id = 1L, points = 90),
  list(roster_id = 3L, matchup_id = NULL, points = 150),
  list(roster_id = 4L, matchup_id = NULL, points = NULL,
       starters = list("10", "20", "0"), starters_points = list(10, 40, NULL)),
  list(roster_id = 5L, matchup_id = NULL, points = 0,
       starters = list("30"), starters_points = list(200)),
  list(roster_id = 6L, matchup_id = NULL, points = -5)
)
parsed <- sleeper_matchup_scores(matchups, 15, 17)
stopifnot(
  identical(parsed$franchise_id, 1:6),
  identical(parsed$opponent_id[1:2], c(2L, 1L)),
  identical(parsed$franchise_score, c(100, 90, 150, 50, 0, -5)),
  identical(parsed$result[1:2], c("W", "L")),
  all(is.na(parsed$opponent_id[3:6])),
  all(is.na(parsed$opponent_score[3:6])),
  all(is.na(parsed$result[3:6])),
  nrow(sleeper_matchup_scores(matchups[3], 15, 17)) == 1L,
  all(is.na(sleeper_matchup_scores(matchups, 15, 14)$result))
)

overridden <- matchups
overridden[[1]]$custom_points <- 0
overridden[[3]]$custom_points <- 175
override_result <- sleeper_matchup_scores(overridden, 15, 17)
stopifnot(
  identical(override_result$franchise_score[c(1, 3)], c(0, 175)),
  identical(override_result$result[1:2], c("L", "W"))
)

missing <- matchups
missing[[4]]$starters_points <- list(10, NULL, NULL)
expect_error(sleeper_matchup_scores(missing, 15, 17), "roster 4 in week 15")
expect_error(sleeper_matchup_scores(list(), 15, 17), "no rosters")
expect_error(sleeper_matchup_scores(matchups[-2], 15, 17), "two rosters per")
expect_error(sleeper_matchup_scores(c(matchups, matchups[1]), 15, 17), "duplicate Sleeper roster")
expect_error(sleeper_matchup_scores(list(list(points = 100)), 15, 17), "Missing Sleeper roster ID")
missing_total <- matchups
missing_total[[4]]$points <- NA_real_
stopifnot(
  nrow(sleeper_matchup_scores(list(), 15, 14)) == 0L,
  is.na(sleeper_matchup_scores(missing, 15, 14)$franchise_score[4]),
  sleeper_matchup_scores(missing_total, 15, 17)$franchise_score[4] == 50
)

# Missing opponents must not suppress the real matchup's weekly awards.
pipeline <- parse("R/get_scores.R")
for (expr in pipeline) {
  if (is.call(expr) && identical(expr[[1]], as.name("<-")) &&
      as.character(expr[[2]]) %in% c("v_category", "l_weekly_awards", "get_weekly_award")) {
    eval(expr)
  }
}
df_scores <- parsed %>%
  mutate(
    league = "L1", franchise_name = paste0("Team ", franchise_id),
    franchise_name_opponent = if_else(is.na(opponent_id), NA_character_, paste0("Team ", opponent_id)),
    diff_score = abs(franchise_score - opponent_score)
  )
awards <- purrr::map_dfr(l_weekly_awards, get_weekly_award)
stopifnot(
  nrow(awards) == 6L,
  awards$Awardee[awards$Category == "Biggest Blowout"] == "Team 1",
  awards$Awardee[awards$Category == "Narrowest Win"] == "Team 1",
  awards$Awardee[awards$Category == "Most Points in Loss"] == "Team 2",
  awards$Awardee[awards$Category == "Highest Score"] == "Team 3"
)

# Exercise the actual pipeline's CSV writer and emergency manual override offline.
writer <- tail(pipeline, 1)[[1]]
original_dir <- getwd()
output_dir <- tempfile("eliminator-tests-")
dir.create(output_dir)
dir.create(file.path(output_dir, "dat"))
tryCatch({
  setwd(output_dir)
  df_scores <- scores
  survival_eliminations <- cuts
  survival_max_week <- 17L
  survival_source <- "auto"
  eval(writer)
  auto_survived <- readr::read_csv("dat/df_survived.csv", show_col_types = FALSE)
  auto_eliminated <- readr::read_csv("dat/df_eliminated.csv", show_col_types = FALSE)
  stopifnot(
    isTRUE(all.equal(auto_survived, full$survived, check.attributes = FALSE)),
    isTRUE(all.equal(auto_eliminated, full$eliminated, check.attributes = FALSE))
  )

  readr::write_csv(full$survived[1, ], "dat/df_survived_manual.csv")
  readr::write_csv(full$eliminated[1, ], "dat/df_eliminated_manual.csv")
  survival_source <- "manual"
  eval(writer)
  stopifnot(
    nrow(readr::read_csv("dat/df_survived.csv", show_col_types = FALSE)) == 1L,
    nrow(readr::read_csv("dat/df_eliminated.csv", show_col_types = FALSE)) == 1L
  )
}, finally = {
  setwd(original_dir)
  unlink(output_dir, recursive = TRUE)
})

cat("Eliminator regression checks passed.\n")
