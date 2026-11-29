if (interactive()) {
  suppressMessages(require(dplyr))
  suppressMessages(require(stringr))
  suppressMessages(require(devtools))
  suppressMessages(require(quarto))
}

if (interactive()) {
  # This ensures that if dplyr is loaded, filter and mutate are preferred
  if (requireNamespace("dplyr", quietly = TRUE)) {
    conflicted::conflict_prefer("filter", "dplyr")
    conflicted::conflict_prefer("mutate", "dplyr")
  }
}
