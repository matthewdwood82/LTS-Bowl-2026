get_weekly_awards <- function(scores) {
  categories <- ordered(c(
    "Biggest Blowout",
    "Narrowest Win",
    "Fewest Points in Win",
    "Most Points in Loss",
    "Highest Score",
    "Lowest Score"
  ))

  # Alphabetical definition order preserves stable ordering of tied awardees.
  awards <- list(
    blowout = list(
      category = "Biggest Blowout",
      pick = function(df) {
        df %>%
          dplyr::filter(result == "W") %>%
          dplyr::filter(diff_score == max(diff_score))
      }
    ),
    fewest_points_win = list(
      category = "Fewest Points in Win",
      pick = function(df) {
        df %>%
          dplyr::filter(result == "W") %>%
          dplyr::filter(franchise_score == min(franchise_score))
      }
    ),
    highest_score = list(
      category = "Highest Score",
      pick = function(df) dplyr::filter(df, franchise_score == max(franchise_score))
    ),
    lowest_score = list(
      category = "Lowest Score",
      pick = function(df) dplyr::filter(df, franchise_score == min(franchise_score))
    ),
    most_points_loss = list(
      category = "Most Points in Loss",
      pick = function(df) {
        df %>%
          dplyr::filter(result == "L") %>%
          dplyr::filter(opponent_score == max(opponent_score))
      }
    ),
    narrow_win = list(
      category = "Narrowest Win",
      pick = function(df) {
        df %>%
          dplyr::filter(result == "W") %>%
          dplyr::filter(diff_score == min(diff_score))
      }
    )
  )

  purrr::map(awards, get_weekly_award, scores = scores, categories = categories) %>%
    dplyr::bind_rows() %>%
    dplyr::arrange(dplyr::desc(Week), factor(Category, levels = categories))
}
