get_all_playoff_results <- function(connections, league_names, scores, franchises,
                                   completed_week, playoff_start) {
  purrr::imap_dfr(connections, function(conn, key) {
    league <- unname(league_names[[key]])
    get_sleeper_playoff_results(
      conn,
      dplyr::filter(scores, .data$league == .env$league),
      dplyr::filter(franchises, .data$league == .env$league),
      league, completed_week, playoff_start
    )
  }) %>%
    dplyr::arrange(dplyr::desc(Week), League, Game, Team)
}
