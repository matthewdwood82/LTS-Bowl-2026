get_league_names <- function(connections) {
  purrr::map(connections, ~ ffscrapr::ff_league(.x)) |>
    dplyr::bind_rows(.id = "league") |>
    dplyr::select(league, league_id, league_name)
}
