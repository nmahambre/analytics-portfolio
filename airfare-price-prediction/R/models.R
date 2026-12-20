# Shared data preparation, metrics and model functions used by the analysis.

library(ranger)
library(gbm)

load_airfares <- function(path = "data/airfares.csv") {
  d <- read.csv(path, stringsAsFactors = FALSE)
  d$VACATION_YES     <- as.integer(d$VACATION == "Yes")
  d$SW_YES           <- as.integer(d$SW == "Yes")
  d$SLOT_CONTROLLED  <- as.integer(d$SLOT == "Controlled")
  d$GATE_CONSTRAINED <- as.integer(d$GATE == "Constrained")
  d
}

# Every predictor available in the data, and the subset that is known
# before a route opens (no coupons, carrier entry, concentration or traffic).
ALL_PREDICTORS <- c("COUPON", "NEW", "VACATION_YES", "SW_YES", "HI",
                    "S_INCOME", "E_INCOME", "S_POP", "E_POP",
                    "SLOT_CONTROLLED", "GATE_CONSTRAINED", "DISTANCE", "PAX")
PRE_OPENING <- setdiff(ALL_PREDICTORS, c("COUPON", "NEW", "HI", "PAX"))

metrics <- function(actual, predicted) {
  err <- actual - predicted
  c(RMSE = sqrt(mean(err^2)),
    MAE  = mean(abs(err)),
    MAPE = 100 * mean(abs(err / actual)),
    R2   = 1 - sum(err^2) / sum((actual - mean(actual))^2))
}

# ---- Model builders: each returns a function that predicts new data ----

fit_mlr <- function(train, preds) {
  m <- lm(reformulate(preds, "FARE"), data = train)
  function(newdata) predict(m, newdata)
}

# Improved regression: distance curvature plus the two interactions found
# useful in the original project. Interactions involving variables that are
# not in the predictor set are skipped.
fit_mlr_improved <- function(train, preds) {
  terms <- c(preds, "I(DISTANCE^2)", "VACATION_YES:DISTANCE")
  if ("HI" %in% preds) terms <- c(terms, "SW_YES:HI")
  m <- lm(reformulate(terms, "FARE"), data = train)
  m <- MASS::stepAIC(m, direction = "both", trace = FALSE)
  function(newdata) predict(m, newdata)
}

# Random forest. mtry = 5 had the lowest out-of-bag error on the training data.
fit_rf <- function(train, preds, mtry = 5, min_node = 5, seed = 12345) {
  mtry <- min(mtry, length(preds))
  m <- ranger(reformulate(preds, "FARE"), data = train, num.trees = 1000,
              mtry = mtry, min.node.size = min_node,
              importance = "permutation", seed = seed)
  f <- function(newdata) predict(m, newdata)$predictions
  attr(f, "model") <- m
  f
}

# Gradient boosting. The number of trees is chosen by 5-fold cross-validation
# inside the training data, so the validation set is never used for tuning.
# Depth 3 and learning rate 0.05 were chosen the same way (see the analysis).
fit_gbm <- function(train, preds, n_trees = 5000, depth = 3,
                    shrinkage = 0.05, seed = 12345) {
  set.seed(seed)
  m <- gbm(reformulate(preds, "FARE"), data = train, distribution = "gaussian",
           n.trees = n_trees, interaction.depth = depth, shrinkage = shrinkage,
           n.minobsinnode = 10, bag.fraction = 0.8, cv.folds = 5, verbose = FALSE)
  best <- gbm.perf(m, method = "cv", plot.it = FALSE)
  f <- function(newdata) predict(m, newdata, n.trees = best)
  attr(f, "model") <- m
  attr(f, "best_trees") <- best
  f
}

# Faster version for repeated cross-validation: a fixed number of trees
# (taken from the tuned model) and no inner cross-validation.
gbm_fixed <- function(trees, depth = 3, shrinkage = 0.05) {
  function(train, preds) {
    set.seed(12345)
    m <- gbm(reformulate(preds, "FARE"), data = train, distribution = "gaussian",
             n.trees = trees, interaction.depth = depth, shrinkage = shrinkage,
             n.minobsinnode = 10, bag.fraction = 0.8, verbose = FALSE)
    function(newdata) predict(m, newdata, n.trees = trees)
  }
}

# Repeated k-fold cross-validation of a model builder on the full dataset.
repeated_cv <- function(data, builder, preds, k = 5, repeats = 5, seed = 2026) {
  set.seed(seed)
  out <- c()
  for (r in seq_len(repeats)) {
    folds <- sample(rep(seq_len(k), length.out = nrow(data)))
    for (i in seq_len(k)) {
      tr <- data[folds != i, ]; te <- data[folds == i, ]
      f <- builder(tr, preds)
      out <- c(out, metrics(te$FARE, f(te))["RMSE"])
    }
  }
  c(mean = mean(out), sd = sd(out))
}
