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
