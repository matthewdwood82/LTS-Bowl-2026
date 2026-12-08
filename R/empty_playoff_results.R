empty_playoff_results <- function() {
  tibble::tibble(
    League = character(), Week = integer(), Round = integer(), Game = character(),
    Team = character(), Score = double(), Opponent = character(),
    `Opp. Score` = double(), Winner = character()
  )
}
