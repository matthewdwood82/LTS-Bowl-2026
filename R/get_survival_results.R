get_survival_results <- function(scores, eliminations, max_week, source,
                                 survived_path = "dat/df_survived_manual.csv",
                                 eliminated_path = "dat/df_eliminated_manual.csv") {
  if (identical(source, "manual") && max_week > 0L) {
    return(list(
      survived = readr::read_csv(survived_path, show_col_types = FALSE),
      eliminated = readr::read_csv(eliminated_path, show_col_types = FALSE)
    ))
  }

  get_survival_tables(scores, eliminations, max_week)
}
