get_franchises <- function(connections, league_names) {
  purrr::map(connections, ~ ffscrapr::ff_franchises(.x)) %>%
    dplyr::bind_rows(.id = "league") %>%
    dplyr::mutate(league = dplyr::recode(league, !!!league_names))
}
