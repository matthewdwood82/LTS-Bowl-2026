get_score_data <- function(connections, league_names, franchises, max_week) {
  purrr::map(connections, get_sleeper_scores) %>%
    dplyr::bind_rows(.id = "league") %>%
    dplyr::filter(week <= max_week) %>%
    dplyr::mutate(
      league = dplyr::recode(league, !!!league_names),
      diff_score = abs(franchise_score - opponent_score),
      diff_rank = ceiling(rank(dplyr::desc(diff_score), ties.method = "min", na.last = "keep") / 2),
      total_score = franchise_score + opponent_score,
      total_rank = ceiling(rank(dplyr::desc(total_score), ties.method = "min", na.last = "keep") / 2)
    ) %>%
    dplyr::left_join(franchises[, 1:4], by = c("league", "franchise_id")) %>%
    dplyr::left_join(
      franchises[, 1:4],
      by = c("league" = "league", "opponent_id" = "franchise_id"),
      suffix = c("", "_opponent")
    )
}
