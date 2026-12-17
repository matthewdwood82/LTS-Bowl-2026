get_weekly_award <- function(award, scores, categories) {
  pick <- award$pick

  scores %>%
    dplyr::group_by(week) %>%
    pick() %>%
    dplyr::ungroup() %>%
    dplyr::mutate(Category = factor(award$category, levels = levels(categories), ordered = TRUE)) %>%
    dplyr::select(
      Week = week,
      Category,
      League = league,
      Awardee = franchise_name,
      Opponent = franchise_name_opponent,
      `Awardee Score` = franchise_score,
      `Opponent Score` = opponent_score,
      Difference = diff_score
    )
}
