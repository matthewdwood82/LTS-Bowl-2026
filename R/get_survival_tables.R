get_survival_tables <- function(scores, eliminations, max_week) {
  if (!is.numeric(eliminations) || length(eliminations) == 0L ||
      anyNA(eliminations) || any(!is.finite(eliminations)) ||
      any(eliminations < 0 | eliminations != floor(eliminations))) {
    stop("Eliminations must be a nonnegative whole-number count for each week.", call. = FALSE)
  }
  if (!is.numeric(max_week) || length(max_week) != 1L ||
      !is.finite(max_week) || max_week != floor(max_week)) {
    stop("Eliminator cutoff must be a whole-number week.", call. = FALSE)
  }
  max_week <- max(0L, min(max_week, length(eliminations)))

  scores <- scores %>%
    dplyr::filter(week >= 1L, week <= max_week) %>%
    dplyr::arrange(week)

  if (!identical(sort(unique(as.integer(scores$week))), seq_len(max_week))) {
    stop("Eliminator scores must include every completed week from 1 through ", max_week, ".", call. = FALSE)
  }
  if (anyNA(scores$league) || anyNA(scores$franchise_id) ||
      anyDuplicated(scores[c("league", "franchise_id", "week")])) {
    stop("Eliminator scores require unique league/roster/week IDs.", call. = FALSE)
  }
  if (any(!is.finite(scores$franchise_score))) {
    stop("Eliminator scores are missing or invalid; refusing to eliminate teams.", call. = FALSE)
  }

  scores <- scores %>%
    dplyr::group_by(league, franchise_id) %>%
    dplyr::mutate(cum_franchise_score = cumsum(franchise_score)) %>%
    dplyr::ungroup()

  survived <- scores[0, ]
  eliminated <- scores[0, ]

  if (max_week > 0L) {
    weeks <- split(scores, factor(scores$week, levels = seq_len(max_week)))
    entrants <- weeks[[1]] %>% dplyr::select(league, franchise_id)
    if (any(vapply(weeks, function(week) {
      nrow(week) != nrow(entrants) ||
        nrow(dplyr::anti_join(entrants, week, by = c("league", "franchise_id"))) > 0L
    }, logical(1)))) {
      stop("Eliminator scores must include every roster in every completed week.", call. = FALSE)
    }

    surviving_weeks <- purrr::accumulate(weeks, function(previous, current) {
      current <- current %>%
        dplyr::semi_join(previous, by = c("league", "franchise_id"))
      cut <- eliminations[[current$week[[1]]]]
      if (cut >= nrow(current)) {
        stop("The Eliminator cut would leave no winner in week ", current$week[[1]], ".", call. = FALSE)
      }

      current %>%
        dplyr::arrange(
          dplyr::desc(franchise_score), dplyr::desc(cum_franchise_score),
          league, franchise_id
        ) %>%
        dplyr::slice_head(n = nrow(current) - cut)
    }, .init = weeks[[1]])[-1]

    survived <- dplyr::bind_rows(surviving_weeks)
    eliminated <- purrr::map2_dfr(weeks, surviving_weeks, function(current, remaining) {
      dplyr::anti_join(current, remaining, by = c("league", "franchise_id"))
    }) %>%
      dplyr::group_by(league, franchise_id) %>%
      dplyr::filter(week == min(week)) %>%
      dplyr::ungroup()
  }

  list(
    survived = survived %>%
      dplyr::select(
        `Survival Week` = week, League = league, Team = franchise_name,
        Owner = user_name, Score = franchise_score,
        `Cumulative Score` = cum_franchise_score
      ) %>%
      dplyr::arrange(dplyr::desc(`Survival Week`), dplyr::desc(Score)),
    eliminated = eliminated %>%
      dplyr::select(
        `Eliminated Week` = week, League = league, Team = franchise_name,
        Owner = user_name, Score = franchise_score,
        `Cumulative Score at Elimination` = cum_franchise_score
      ) %>%
      dplyr::arrange(dplyr::desc(`Eliminated Week`), dplyr::desc(Score))
  )
}
