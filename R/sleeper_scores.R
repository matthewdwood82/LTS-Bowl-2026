sleeper_matchup_scores <- function(matchups, week, last_scored_week) {
  empty <- tibble::tibble(
    week = integer(), franchise_id = integer(), franchise_score = double(),
    opponent_id = integer(), opponent_score = double(), result = character()
  )

  if (length(matchups) == 0L) {
    if (week <= last_scored_week) {
      stop("Sleeper returned no rosters for completed week ", week, ".", call. = FALSE)
    }
    return(empty)
  }

  rows <- purrr::map_dfr(matchups, function(roster) {
    if (length(roster$roster_id) != 1L || !is.numeric(roster$roster_id) ||
        !is.finite(roster$roster_id) || roster$roster_id < 1L ||
        roster$roster_id > .Machine$integer.max || roster$roster_id != floor(roster$roster_id)) {
      stop("Missing Sleeper roster ID in week ", week, ".", call. = FALSE)
    }
    score <- roster$custom_points
    if (is.null(score)) score <- roster$points

    if (is.null(score) || (is.numeric(score) && length(score) == 1L && is.na(score))) {
      score <- NULL
      starters <- roster$starters
      points <- roster$starters_points
      if (length(starters) > 0L && length(points) == length(starters)) {
        starter_scores <- vapply(seq_along(starters), function(i) {
          if (identical(as.character(starters[[i]]), "0")) return(0)
          value <- points[[i]]
          if (is.numeric(value) && length(value) == 1L && is.finite(value)) value else NA_real_
        }, numeric(1))
        if (all(is.finite(starter_scores))) score <- sum(starter_scores)
      }
    }

    if (is.null(score) && week > last_scored_week) score <- NA_real_
    if (!is.numeric(score) || length(score) != 1L ||
        (!is.finite(score) && week <= last_scored_week)) {
      stop(
        "Missing or invalid Sleeper score for roster ", roster$roster_id,
        " in week ", week, "; check the matchup and starter scores.",
        call. = FALSE
      )
    }

    tibble::tibble(
      franchise_id = as.integer(roster$roster_id),
      franchise_score = as.double(score),
      matchup_id = if (is.null(roster$matchup_id)) NA_character_ else as.character(roster$matchup_id)
    )
  })

  if (anyNA(rows$franchise_id) || anyDuplicated(rows$franchise_id)) {
    stop("Missing or duplicate Sleeper roster IDs in week ", week, ".", call. = FALSE)
  }

  paired <- rows %>%
    dplyr::filter(!is.na(matchup_id)) %>%
    dplyr::group_by(matchup_id)

  if (any(dplyr::group_size(paired) != 2L)) {
    stop("Expected two rosters per Sleeper matchup in week ", week, ".", call. = FALSE)
  }

  # A null matchup_id is a bye or non-bracket team, not a shared matchup.
  opponents <- paired %>%
    dplyr::mutate(
      opponent_id = rev(franchise_id),
      opponent_score = rev(franchise_score)
    ) %>%
    dplyr::ungroup() %>%
    dplyr::select(franchise_id, opponent_id, opponent_score)

  rows %>%
    dplyr::left_join(opponents, by = "franchise_id") %>%
    dplyr::mutate(
      week = as.integer(week),
      result = dplyr::case_when(
        week <= last_scored_week & franchise_score > opponent_score ~ "W",
        week <= last_scored_week & franchise_score < opponent_score ~ "L",
        week <= last_scored_week & franchise_score == opponent_score ~ "T",
        TRUE ~ NA_character_
      )
    ) %>%
    dplyr::select(dplyr::all_of(names(empty)))
}

get_sleeper_scores <- function(conn, weeks = NULL) {
  endpoint <- paste0("league/", conn$league_id)
  league <- ffscrapr::sleeper_getendpoint(endpoint)$content
  settings <- league$settings
  last_scored_week <- settings$last_scored_leg
  if (is.null(last_scored_week)) last_scored_week <- 0L
  if (is.null(weeks)) {
    weeks <- seq_len(max(0L, settings$playoff_week_start - 1L, last_scored_week))
  }

  purrr::map_dfr(weeks, function(week) {
    matchups <- ffscrapr::sleeper_getendpoint(paste0(endpoint, "/matchups/", week))$content
    scores <- sleeper_matchup_scores(matchups, week, last_scored_week)
    if (week <= last_scored_week && nrow(scores) != league$total_rosters) {
      stop("Sleeper roster count is incomplete for league ", conn$league_id, " in week ", week, ".", call. = FALSE)
    }
    scores
  })
}
