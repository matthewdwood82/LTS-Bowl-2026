library(dplyr)

local({
  repo <- getwd()
  pipeline <- parse("R/get_scores.R")
  keys <- paste0("L", 1:4)
  league_names <- setNames(paste("League", 1:4), keys)
  connections <- setNames(as.list(1:4), keys)
  franchises <- purrr::map_dfr(league_names, function(league) {
    tibble::tibble(
      league = league, franchise_id = 1:3,
      franchise_name = paste("Team", 1:3), user_name = paste(league, 1:3)
    )
  })
  raw_scores <- tibble::tibble(
    week = rep(1:3, each = 3),
    franchise_id = rep(1:3, 3),
    franchise_score = c(100, 90, 120, 80, 100, 50, 1000, 0, 0),
    opponent_id = rep(c(2L, 1L, NA_integer_), 3),
    opponent_score = c(90, 100, NA, 100, 80, NA, 0, 1000, NA),
    result = c("W", "L", NA, "L", "W", NA, "W", "L", NA)
  )

  # Bind fetch stubs in the helpers' own environment; calculations stay real.
  helpers <- new.env(parent = environment())
  for (file in list.files("R", pattern = "\\.R$", full.names = TRUE)) {
    if (!basename(file) %in% c("get_scores.R", "get_conn.R", "config.R", "libraries.R", "site_helpers.R")) {
      expressions <- parse(file)
      stopifnot(
        length(expressions) == 1L,
        identical(expressions[[1]][[1]], as.name("<-")),
        identical(expressions[[1]][[3]][[1]], as.name("function")),
        identical(as.character(expressions[[1]][[2]]), tools::file_path_sans_ext(basename(file)))
      )
      sys.source(file, envir = helpers)
    }
  }
  helpers$get_sleeper_scores <- function(conn) raw_scores
  scores <- helpers$get_score_data(connections, league_names, franchises, 2L)
  stopifnot(
    nrow(scores) == 24L,
    identical(unique(scores$week), 1:2),
    identical(unique(scores$league), unname(league_names)),
    all(scores$franchise_name == paste("Team", scores$franchise_id)),
    all(scores$franchise_name_opponent[!is.na(scores$opponent_id)] ==
          paste("Team", scores$opponent_id[!is.na(scores$opponent_id)])),
    all(scores$diff_rank[scores$week == 1 & !is.na(scores$opponent_id)] == 5),
    all(scores$diff_rank[scores$week == 2 & !is.na(scores$opponent_id)] == 1),
    all(scores$total_rank[scores$week == 1 & !is.na(scores$opponent_id)] == 1),
    all(scores$total_rank[scores$week == 2 & !is.na(scores$opponent_id)] == 5),
    all(is.na(scores$diff_rank[is.na(scores$opponent_id)])),
    all(is.na(scores$total_rank[is.na(scores$opponent_id)]))
  )
  weekly <- helpers$get_weekly_awards(scores)
  stopifnot(
    nrow(weekly) == 48L,
    identical(unique(weekly$Week), 2:1),
    is.ordered(weekly$Category),
    identical(as.character(unique(weekly$Category)), c(
      "Biggest Blowout", "Narrowest Win", "Fewest Points in Win",
      "Most Points in Loss", "Highest Score", "Lowest Score"
    )),
    identical(weekly$League[weekly$Week == 2 & weekly$Category == "Highest Score"],
              unname(league_names)),
    all(weekly$Awardee[weekly$Week == 1 & weekly$Category == "Highest Score"] == "Team 3")
  )
  totals <- helpers$get_total_points(scores)
  stopifnot(
    identical(totals$Team, rep(c("Team 2", "Team 1", "Team 3"), each = 4)),
    identical(totals$`Total Points For`, rep(c(190, 180, 170), each = 4)),
    identical(totals$`Total Points Against`, rep(c(180, 190, 0), each = 4)),
    nrow(helpers$get_total_points(scores[0, ])) == 0L
  )

  # Exercise the unchanged source() entry point and every writer in isolation.
  original_dir <- getwd()
  output_dir <- tempfile("scoring-tests-")
  dir.create(output_dir)
  dir.create(file.path(output_dir, "dat"))
  tryCatch({
    setwd(output_dir)
    run <- new.env(parent = environment())
    run$source <- function(file) {
      if (identical(file, "R/get_conn.R")) {
        run$lts_conn <- connections
        run$this_week <- 2L
        run$update_week <- 2L
        run$playoff_week_start <- 15L
        run$survival_eliminations <- c(1L, 1L)
        run$survival_max_week <- 2L
        run$survival_source <- "auto"
        run$get_league_names <- function(connections) {
          tibble::tibble(league = keys, league_id = as.character(1:4),
                         league_name = unname(league_names))
        }
        run$get_franchises <- function(connections, league_names) franchises
        run$get_sleeper_scores <- function(conn) raw_scores
        run$get_sleeper_playoff_results <- function(conn, scores, franchises, league,
                                                    completed_week, playoff_start) {
          stopifnot(
            identical(unique(scores$league), league),
            identical(unique(franchises$league), league),
            completed_week == 2L, playoff_start == 15L
          )
          run$empty_playoff_results()
        }
      } else {
        sys.source(file.path(repo, file), envir = run)
      }
    }
    sys.source(file.path(repo, "R/get_scores.R"), envir = run)
    expected <- list(
      df_scores = scores,
      df_playoffs = helpers$empty_playoff_results(),
      df_weekly = weekly,
      df_total_points = totals
    )
    survival <- helpers$get_survival_tables(scores, c(1L, 1L), 2L)
    expected$df_survived <- survival$survived
    expected$df_eliminated <- survival$eliminated
    stopifnot(identical(sort(list.files("dat")), sort(c(
      paste0(names(expected), ".csv"), "update_week.txt"
    ))))
    for (name in names(expected)) {
      reference <- tempfile(fileext = ".csv")
      tryCatch({
        readr::write_csv(expected[[name]], reference)
        stopifnot(identical(
          readLines(file.path("dat", paste0(name, ".csv"))), readLines(reference)
        ))
      }, finally = unlink(reference))
    }
    stopifnot(
      identical(run$df_scores, scores),
      identical(run$df_weekly, weekly),
      identical(run$df_total_points, totals),
      identical(readLines("dat/update_week.txt"), "2")
    )

    readr::write_csv(survival$survived[1, ], "dat/df_survived_manual.csv")
    readr::write_csv(survival$eliminated[1, ], "dat/df_eliminated_manual.csv")
    run$survival_source <- "manual"
    eval(as.expression(tail(pipeline, 3)), envir = run)
    stopifnot(
      nrow(run$df_survival$survived) == 1L,
      nrow(run$df_survival$eliminated) == 1L
    )
    # Before week one, manual mode must still produce empty computed tables.
    stopifnot(
      nrow(helpers$get_survival_results(scores, c(1L, 1L), 0L, "manual")$survived) == 0L
    )
    error <- tryCatch(
      helpers$get_survival_results(scores, c(1L, 1L), 2L, "manual",
                                   survived_path = "missing-manual.csv"),
      error = identity
    )
    stopifnot(inherits(error, "error"))
  }, finally = {
    setwd(original_dir)
    unlink(output_dir, recursive = TRUE)
  })
})

cat("Scoring pipeline regression checks passed.\n")
