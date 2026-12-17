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
