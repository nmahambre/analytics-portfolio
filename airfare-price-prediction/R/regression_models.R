# =====================================================================
# Predicting Airfares on New Routes: regression models (R1 to R3)
# Author: Nisha Mahambre
#
# Data: data/airfares.csv. The PARTITION column
# ("t" = training, "v" = validation) is the same 60/40 split used in
# Analytic Solver and SAP Analytics Cloud, so all tools are scored on the
# same 255 validation routes.
# =====================================================================

# ---- 0. Packages ----------------------------------------------------
# install.packages(c("MASS", "car", "ranger", "gbm"))   # run once if needed
library(MASS)   # stepAIC()
library(car)    # vif()

# ---- 1. Load data -----------------------------------------------------
# Run with the airfare-price-prediction folder as the working directory.
source("R/models.R")
airfare <- load_airfares("data/airfares.csv")
str(airfare)
summary(airfare$FARE)

# ---- 2. Prepare variables ---------------------------------------------
# Identifiers (airport codes and city names) are dropped: they do not
# generalise to a NEW route, which is the business question.
# Categorical Yes/No variables use the 0/1 dummy columns in the workbook.
predictors <- c("COUPON", "NEW", "VACATION_YES", "SW_YES", "HI",
                "S_INCOME", "E_INCOME", "S_POP", "E_POP",
                "SLOT_CONTROLLED", "GATE_CONSTRAINED", "DISTANCE", "PAX")

train <- airfare[airfare$PARTITION == "t", c("ROW_ID", predictors, "FARE")]
valid <- airfare[airfare$PARTITION == "v", c("ROW_ID", predictors, "FARE")]
cat("Training rows:", nrow(train), " Validation rows:", nrow(valid), "\n")

# Correlation of each numeric predictor with FARE (training data)
round(cor(train[, c(predictors, "FARE")])[, "FARE"], 3)

# ---- 3. Performance metrics (same ones used for every tool) -----------
metrics <- function(actual, predicted) {
  err <- actual - predicted
  c(RMSE = sqrt(mean(err^2)),
    MAE  = mean(abs(err)),
    MAPE = 100 * mean(abs(err / actual)),
    R2   = 1 - sum(err^2) / sum((actual - mean(actual))^2))
}

model_data <- train[, c(predictors, "FARE")]

# ---- 4. Model R1: full multiple linear regression ---------------------
m1 <- lm(FARE ~ ., data = model_data)
summary(m1)
vif(m1)                                   # multicollinearity check

# ---- 5. Model R2: stepwise selection (AIC, both directions) -----------
m2 <- stepAIC(m1, direction = "both", trace = FALSE)
summary(m2)

# ---- 6. Model R3: improved model --------------------------------------
# Improvement ideas tested on the training data:
#  * DISTANCE^2: fare per mile falls on longer routes (diminishing effect)
#  * VACATION x DISTANCE: the vacation-route discount grows with distance
#  * SW x DISTANCE and SW x HI: Southwest's effect depends on route length
#    and on how concentrated the market is
# Stepwise selection then keeps only the terms that earn their place.
m3_full <- lm(FARE ~ . + I(DISTANCE^2) + VACATION_YES:DISTANCE +
                SW_YES:DISTANCE + SW_YES:HI, data = model_data)
m3 <- stepAIC(m3_full, direction = "both", trace = FALSE)
summary(m3)

# ---- 7. Residual diagnostics for the improved model ------------------
png("results/R_residual_diagnostics.png", width = 1400, height = 1100, res = 150)
par(mfrow = c(2, 2)); plot(m3); par(mfrow = c(1, 1))
dev.off()

# ---- 8. Validation performance ----------------------------------------
pred <- data.frame(ROW_ID = valid$ROW_ID, FARE = valid$FARE,
                   R1_Full_MLR   = predict(m1, valid),
                   R2_Stepwise   = predict(m2, valid),
                   R3_Improved   = predict(m3, valid))

results <- rbind(
  "R1 Full MLR (13 predictors)" = metrics(valid$FARE, pred$R1_Full_MLR),
  "R2 Stepwise MLR"             = metrics(valid$FARE, pred$R2_Stepwise),
  "R3 Improved MLR"             = metrics(valid$FARE, pred$R3_Improved))
train_rmse <- c(sqrt(mean(m1$residuals^2)), sqrt(mean(m2$residuals^2)),
                sqrt(mean(m3$residuals^2)))
results <- cbind(Train_RMSE = train_rmse, results)
print(round(results, 3))

# Predicted vs actual plot for the selected R model
png("results/R_predicted_vs_actual.png", width = 1200, height = 1000, res = 150)
plot(pred$FARE, pred$R3_Improved, pch = 19, col = rgb(0.1, 0.3, 0.6, 0.6),
     xlab = "Actual FARE ($)", ylab = "Predicted FARE ($)",
     main = "R3 Improved MLR: validation set")
abline(0, 1, lty = 2, col = "red")
dev.off()

# ---- 9. Save outputs ---------------------------------------------------
write.csv(pred, "results/R_validation_predictions.csv", row.names = FALSE)
write.csv(round(results, 4), "results/R_model_metrics.csv")
write.csv(round(summary(m3)$coefficients, 6), "results/R_final_model_coefficients.csv")

# ---- 10. Example: predict a new route ---------------------------------
new_route <- data.frame(COUPON = 1.2, NEW = 3, VACATION_YES = 0, SW_YES = 0,
                        HI = 4442.141, S_INCOME = 28760, E_INCOME = 27664,
                        S_POP = 4557004, E_POP = 3195503,
                        SLOT_CONTROLLED = 0, GATE_CONSTRAINED = 0,
                        DISTANCE = 1976, PAX = 12782)
cat("Predicted fare for the example route: $",
    round(predict(m3, new_route), 2), "\n")
