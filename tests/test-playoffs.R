library(dplyr)
source("R/sleeper_matchup_scores.R")
source("R/empty_playoff_results.R")
source("R/get_playoff_results.R")
source("R/site_helpers.R")

expect_error <- function(expr, pattern) {
  error <- tryCatch(force(expr), error = identity)
  stopifnot(inherits(error, "error"), grepl(pattern, conditionMessage(error)))
}

settings <- list(playoff_type = 0L, playoff_round_type = 0L, playoff_week_start = 15L)
franchises <- tibble::tibble(franchise_id = 1:8, franchise_name = paste("Team", 1:8))
bracket <- list(
  list(m = 11L, r = 1L, t1 = 3L, t2 = 6L, w = 3L, l = 6L),
  list(m = 12L, r = 1L, t1 = 4L, t2 = 5L, w = 4L, l = 5L),
  list(m = 13L, r = 2L, t1 = 1L, t2_from = list(w = 12L), w = 1L, l = 4L),
  list(m = 14L, r = 2L, t1 = 2L, t2_from = list(w = 11L), w = 3L, l = 2L),
  list(m = 15L, r = 2L, t1_from = list(l = 11L), t2_from = list(l = 12L),
       p = 5L, w = 5L, l = 6L),
  list(m = 16L, r = 3L, t1_from = list(w = 13L), t2_from = list(w = 14L),
       p = 1L, w = 1L, l = 3L),
  list(m = 17L, r = 3L, t1_from = list(l = 13L), t2_from = list(l = 14L),
       p = 3L, w = 2L, l = 4L)
)
matchup <- function(id, pair, points) {
  list(roster_id = id, matchup_id = pair, points = points)
}
scores <- bind_rows(
  sleeper_matchup_scores(list(
    matchup(1L, NULL, 175), matchup(2L, NULL, 180),
    matchup(3L, 1L, 110), matchup(6L, 1L, 95),
    matchup(4L, 2L, 100), matchup(5L, 2L, 80),
    matchup(7L, 3L, 200), matchup(8L, 3L, 190)
  ), 15L, 17L),
  sleeper_matchup_scores(list(
    matchup(1L, 1L, 150), matchup(4L, 1L, 100),
    matchup(2L, 2L, 90), matchup(3L, 2L, 120),
    matchup(6L, 3L, 90), matchup(5L, 3L, 115)
  ), 16L, 17L),
  sleeper_matchup_scores(list(
    matchup(1L, 1L, 140), matchup(3L, 1L, 140),
    matchup(4L, 2L, 100), matchup(2L, 2L, 120)
  ), 17L, 17L)
)
get_results <- function(games = bracket, data = scores, teams = franchises,
                        config = settings, cutoff = 17L) {
  get_playoff_results(games, data, teams, config, "L1", cutoff, 15L)
}
results <- get_results()
stopifnot(
  nrow(results) == 7L,
  identical(results$Week, c(17L, 17L, 16L, 16L, 16L, 15L, 15L)),
  identical(names(results), names(empty_playoff_results())),
  results$Winner[results$Game == "Championship"] == "Team 1",
  results$Score[results$Game == "Championship"] == results$`Opp. Score`[results$Game == "Championship"],
  results$Winner[results$Game == "Third place"] == "Team 2",
  results$Winner[results$Game == "Fifth place"] == "Team 5",
  sum(results$Game == "Semifinal") == 2L,
  !any(results$Team %in% c("Team 7", "Team 8")),
  !any(results$Opponent %in% c("Team 7", "Team 8")),
  !any(c("Team 1", "Team 2") %in% results$Team[results$Week == 15L]),
  !any(c("Team 1", "Team 2") %in% results$Opponent[results$Week == 15L])
)

# Completion cutoffs exclude future games even if their scores/brackets are present.
stopifnot(
  nrow(get_results(cutoff = 15L)) == 2L,
  nrow(get_results(cutoff = 16L)) == 5L,
  identical(get_results(games = list(), cutoff = 14L), empty_playoff_results()),
  identical(get_results(games = list(), cutoff = -1L), empty_playoff_results())
)
pending <- lapply(bracket, function(game) {
  game$w <- NULL
  game$l <- NULL
  game
})
stopifnot(identical(get_results(games = pending), empty_playoff_results()))
bye <- list(m = 18L, r = 1L, t1 = 1L, w = 1L)
stopifnot(identical(get_results(games = c(bracket, list(bye))), results))

# Exercise the pipeline's league scoping with identical roster IDs and team names.
all_leagues <- local({
  source("R/get_all_playoff_results.R", local = TRUE)
  keys <- paste0("L", 1:4)
  lts_conn <- setNames(as.list(1:4), keys)
  v_rename <- setNames(paste("League", 1:4), keys)
  df_scores <- purrr::map_dfr(1:4, function(i) {
    mutate(scores, league = paste("League", i), franchise_score = franchise_score + i)
  })
  df_franchises <- purrr::map_dfr(1:4, function(i) {
    mutate(franchises, league = paste("League", i))
  })
  get_sleeper_playoff_results <- function(conn, scores, franchises, league,
                                         completed_week, playoff_start) {
    get_playoff_results(bracket, scores, franchises, settings, league, completed_week, playoff_start)
  }
  update_week <- 17L
  playoff_week_start <- 15L
  pipeline <- parse("R/get_scores.R")
  assignment <- Filter(function(expr) {
    is.call(expr) && identical(expr[[1]], as.name("<-")) &&
      identical(expr[[2]], as.name("df_playoffs"))
  }, pipeline)
  stopifnot(length(assignment) == 1L)
  eval(assignment[[1]])
  df_playoffs
})
stopifnot(
  nrow(all_leagues) == 28L,
  all(table(all_leagues$League) == 7L),
  identical(all_leagues$Score[all_leagues$Game == "Championship"], c(141, 142, 143, 144))
)
same_names <- mutate(franchises, franchise_name = "Same name")
stopifnot(nrow(get_results(teams = same_names)) == 7L)

unsupported <- settings
unsupported$playoff_round_type <- 1L
expect_error(get_results(config = unsupported), "one-week rounds")
unsupported <- settings
unsupported$playoff_type <- 1L
expect_error(get_results(config = unsupported), "standard brackets")
unsupported <- settings
unsupported$playoff_week_start <- 14L
expect_error(get_results(config = unsupported), "does not match")
expect_error(get_results(cutoff = NA_real_), "whole-number")
expect_error(get_results(games = list()), "missing championship bracket")
expect_error(get_results(games = c(bracket, bracket[1])), "duplicate bracket game")
expect_error(get_results(data = scores[-9, ]), "L1: missing, duplicate, or invalid scores for week 16")
expect_error(get_results(data = bind_rows(scores, scores[3, ])), "duplicate, or invalid scores")
missing <- scores
missing$franchise_score[3] <- NA_real_
expect_error(get_results(data = missing), "invalid scores")
wrong_pair <- scores
wrong_pair$opponent_id[3] <- 5L
expect_error(get_results(data = wrong_pair), "weekly matchup pair")
expect_error(get_results(teams = franchises[-1, ]), "team metadata")
invalid <- bracket
invalid[[1]]$w <- 2L
expect_error(get_results(games = invalid), "inconsistent completed")
invalid <- bracket
invalid[[3]]$t2_from <- list(w = 999L)
expect_error(get_results(games = invalid), "earlier-game reference")
invalid[[3]]$t2_from <- list(12L)
expect_error(get_results(games = invalid), "invalid participant reference")
invalid <- bracket
invalid[[1]]$m <- .Machine$integer.max + 1
expect_error(get_results(games = invalid), "invalid bracket game")
duplicate <- bracket[[1]]
duplicate$m <- 99L
expect_error(get_results(games = c(bracket, list(duplicate))), "multiple games")

# CSV types, both display branches, and exportable score formatting work offline.
output <- tempfile("playoff-results-", fileext = ".csv")
tryCatch({
  for (table in list(empty_playoff_results(), results)) {
    readr::write_csv(table, output)
    roundtrip <- readr::read_csv(output, col_types = "ciiccdcdc")
    stopifnot(isTRUE(all.equal(table, roundtrip, check.attributes = FALSE)))
  }
}, finally = unlink(output))

page <- readLines("index.qmd")
start <- grep("^```\\{r playoff_results", page)
end <- which(seq_along(page) > start & page == "```")[1]
display <- parse(text = paste(page[(start + 2L):(end - 1L)], collapse = "\n"))
df_playoffs <- empty_playoff_results()
stopifnot(grepl("No completed playoff results yet", paste(capture.output(eval(display)), collapse = "")))
df_playoffs <- results
widget <- eval(display)
stopifnot(inherits(widget, "datatables"), nrow(widget$x$data) == 7L)

cat("Playoff regression checks passed.\n")
