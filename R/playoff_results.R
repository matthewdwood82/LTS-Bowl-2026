empty_playoff_results <- function() {
  tibble::tibble(
    League = character(), Week = integer(), Round = integer(), Game = character(),
    Team = character(), Score = double(), Opponent = character(),
    `Opp. Score` = double(), Winner = character()
  )
}

get_playoff_results <- function(bracket, scores, franchises, settings, league,
                               completed_week, playoff_start) {
  fail <- function(...) stop("Playoffs for ", league, ": ", ..., call. = FALSE)
  whole_number <- function(value, minimum = 0L) {
    is.numeric(value) && length(value) == 1L && is.finite(value) &&
      value >= minimum && value <= .Machine$integer.max && value == floor(value)
  }
  if (!whole_number(completed_week, minimum = -Inf) ||
      !whole_number(playoff_start, minimum = 1L)) {
    fail("expected whole-number completion and playoff-start weeks.")
  }
  if (!whole_number(settings$playoff_type) || settings$playoff_type != 0) {
    fail("unsupported playoff type; only standard brackets are supported.")
  }
  if (!whole_number(settings$playoff_round_type) || settings$playoff_round_type != 0) {
    fail("unsupported playoff format; only one-week rounds are supported.")
  }
  if (!whole_number(settings$playoff_week_start, minimum = 1L) ||
      settings$playoff_week_start != playoff_start) {
    fail("Sleeper playoff start does not match R/config.R.")
  }
  if (completed_week < playoff_start) return(empty_playoff_results())
  if (!is.list(bracket) || length(bracket) == 0L) {
    fail("missing championship bracket after the playoff start.")
  }

  ids <- vapply(bracket, function(game) {
    if (!whole_number(game$m, minimum = 1L) || !whole_number(game$r, minimum = 1L)) {
      fail("missing or invalid bracket game/round ID.")
    }
    as.integer(game$m)
  }, integer(1))
  if (anyDuplicated(ids)) fail("duplicate bracket game IDs.")
  rounds <- vapply(bracket, function(game) as.integer(game$r), integer(1))

  resolve <- function(game, side) {
    id <- game[[side]]
    from <- game[[paste0(side, "_from")]]
    if (is.null(id) && !is.null(from)) {
      if (length(from) != 1L ||
          !(identical(names(from), "w") || identical(names(from), "l")) ||
          !whole_number(from[[1]], minimum = 1L)) {
        fail("invalid participant reference in game ", game$m, ".")
      }
      source_index <- match(from[[1]], ids)
      if (is.na(source_index) || rounds[source_index] >= game$r) {
        fail("invalid earlier-game reference in game ", game$m, ".")
      }
      id <- bracket[[source_index]][[names(from)]]
    }
    if (is.null(id)) return(NA_integer_)
    if (!whole_number(id, minimum = 1L)) fail("invalid roster ID in game ", game$m, ".")
    as.integer(id)
  }

  results <- purrr::map_dfr(bracket, function(game) {
    week <- as.integer(playoff_start + game$r - 1L)
    if (week > completed_week) return(empty_playoff_results())
    context <- paste0("week ", week, ", game ", game$m)
    team <- resolve(game, "t1")
    opponent <- resolve(game, "t2")
    winner <- game$w
    loser <- game$l
    # A completed-week cutoff alone is not proof that Sleeper resolved a game.
    if (is.null(winner) && is.null(loser)) return(empty_playoff_results())
    if (game$r == 1L && sum(is.na(c(team, opponent))) == 1L &&
        is.null(game$t1_from) && is.null(game$t2_from) && is.null(loser) &&
        whole_number(winner, minimum = 1L) && winner %in% c(team, opponent)) {
      return(empty_playoff_results())
    }
    if (anyNA(c(team, opponent)) || team == opponent ||
        !whole_number(winner, minimum = 1L) || !whole_number(loser, minimum = 1L) ||
        !setequal(c(winner, loser), c(team, opponent))) {
      fail("inconsistent completed bracket result for ", context, ".")
    }

    rows <- scores[scores$week == week & scores$franchise_id %in% c(team, opponent), ]
    if (nrow(rows) != 2L || anyDuplicated(rows$franchise_id) ||
        any(!is.finite(rows$franchise_score))) {
      fail("missing, duplicate, or invalid scores for ", context, ".")
    }
    team_row <- rows[rows$franchise_id == team, ]
    opponent_row <- rows[rows$franchise_id == opponent, ]
    if (anyNA(c(team_row$opponent_id, opponent_row$opponent_id)) ||
        team_row$opponent_id != opponent || opponent_row$opponent_id != team) {
      fail("weekly matchup pair does not match the bracket for ", context, ".")
    }
    team_names <- franchises[franchises$franchise_id %in% c(team, opponent), ]
    if (nrow(team_names) != 2L || anyDuplicated(team_names$franchise_id) ||
        anyNA(team_names$franchise_name) || any(!nzchar(team_names$franchise_name))) {
      fail("missing or duplicate team metadata for ", context, ".")
    }
    team_name <- team_names$franchise_name[match(team, team_names$franchise_id)]
    opponent_name <- team_names$franchise_name[match(opponent, team_names$franchise_id)]
    placement <- game$p
    label <- if (is.null(placement)) {
      if (game$r == max(rounds) - 1L) "Semifinal" else paste("Round", game$r)
    } else {
      if (!whole_number(placement, minimum = 1L) || !placement %in% c(1L, 3L, 5L)) {
        fail("unsupported placement game for ", context, ".")
      }
      switch(as.character(placement), `1` = "Championship", `3` = "Third place", `5` = "Fifth place")
    }
    tibble::tibble(
      League = league, Week = week, Round = as.integer(game$r), Game = label,
      Team = team_name, Score = team_row$franchise_score,
      Opponent = opponent_name, `Opp. Score` = opponent_row$franchise_score,
      Winner = if (winner == team) team_name else opponent_name,
      .team_id = team, .opponent_id = opponent
    )
  })
  if (nrow(results) > 0L) {
    roster_weeks <- c(
      paste(results$Week, results$.team_id),
      paste(results$Week, results$.opponent_id)
    )
    if (anyDuplicated(roster_weeks)) fail("a roster appears in multiple games in the same week.")
  }
  results %>%
    dplyr::select(dplyr::all_of(names(empty_playoff_results()))) %>%
    dplyr::arrange(dplyr::desc(Week), League, Game, Team)
}

get_sleeper_playoff_results <- function(conn, scores, franchises, league,
                                       completed_week, playoff_start) {
  endpoint <- paste0("league/", conn$league_id)
  settings <- ffscrapr::sleeper_getendpoint(endpoint)$content$settings
  bracket <- if (completed_week >= playoff_start) {
    ffscrapr::sleeper_getendpoint(paste0(endpoint, "/winners_bracket"))$content
  } else {
    list()
  }
  get_playoff_results(bracket, scores, franchises, settings, league, completed_week, playoff_start)
}
