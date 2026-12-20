Predicting Airfares on New Routes
================
Nisha Mahambre

- [1. The question](#1-the-question)
- [2. Data](#2-data)
- [3. What the data show](#3-what-the-data-show)
- [4. Models](#4-models)
- [5. Results](#5-results)
- [6. What drives fares](#6-what-drives-fares)
- [7. Predicting fares before a route
  opens](#7-predicting-fares-before-a-route-opens)
- [8. Scenario: one new route, several
  futures](#8-scenario-one-new-route-several-futures)
- [9. Limitations](#9-limitations)
- [Reproducing this analysis](#reproducing-this-analysis)

``` r
library(ggplot2)
library(ranger)
library(gbm)
source("R/models.R")

theme_set(theme_minimal(base_size = 12) +
          theme(plot.title = element_text(face = "bold"),
                panel.grid.minor = element_blank(),
                plot.title.position = "plot"))
pal <- c("No" = "#9AA5B1", "Yes" = "#1F4E79")
```

## 1. The question

When a decommissioned military base or a municipal airport is converted
into a commercial airport, airlines, city and state authorities, and
airport operators all want to know what travellers are likely to pay on
the new routes. This analysis uses 638 US city-to-city routes from Q3
1996 to Q2 1997 to predict the average fare on a route.

It extends my earlier version of this project, which compared models in
Analytic Solver, R and SAP Analytics Cloud (see the [project
report](../report/Airfare_Price_Prediction_Report.pdf)). This version
rebuilds the analysis in open-source R, adds tree ensembles, checks the
results with repeated cross-validation, and asks a question the earlier
version left open: how well can fares be predicted using only what is
known *before* a route opens?

## 2. Data

``` r
d <- load_airfares()
train <- d[d$PARTITION == "t", ]
valid <- d[d$PARTITION == "v", ]
c(routes = nrow(d), training = nrow(train), validation = nrow(valid))
```

        routes   training validation 
           638        383        255 

``` r
summary(d$FARE)
```

       Min. 1st Qu.  Median    Mean 3rd Qu.    Max. 
      42.47  106.29  144.60  160.88  209.35  402.02 

The `PARTITION` column holds a fixed 60/40 random split (seed 12345),
the same split used in the earlier project, so the results here line up
with those from Analytic Solver and SAP Analytics Cloud. Airport codes
and city names are excluded from every model, because a new route will
not have a history under those labels. The four Yes/No variables are
coded as 0/1 dummies.

## 3. What the data show

``` r
ggplot(d, aes(DISTANCE, FARE, colour = SW)) +
  geom_point(alpha = 0.55, size = 1.8) +
  geom_smooth(method = "loess", se = FALSE, linewidth = 1) +
  scale_colour_manual(values = pal, name = "Southwest\nserves route") +
  labs(title = "Fares rise with distance, but much less where Southwest flies",
       x = "Distance (miles)", y = "Average fare ($)")
```

![](figures/fig-distance-1.png)<!-- -->

``` r
long <- rbind(
  data.frame(factor = "Southwest serves route", level = d$SW, FARE = d$FARE),
  data.frame(factor = "Vacation route", level = d$VACATION, FARE = d$FARE),
  data.frame(factor = "Slot-controlled airport",
             level = ifelse(d$SLOT == "Controlled", "Yes", "No"), FARE = d$FARE),
  data.frame(factor = "Gate-constrained airport",
             level = ifelse(d$GATE == "Constrained", "Yes", "No"), FARE = d$FARE))
long$factor <- factor(long$factor, levels = unique(long$factor))
ggplot(long, aes(level, FARE, fill = level)) +
  geom_boxplot(width = 0.6, outlier.size = 0.8, show.legend = FALSE) +
  facet_wrap(~ factor, nrow = 1) +
  scale_fill_manual(values = pal) +
  labs(title = "Southwest and vacation markets lower fares; congestion raises them",
       x = NULL, y = "Average fare ($)")
```

![](figures/fig-factors-1.png)<!-- -->

Southwest routes average about \$98 against \$188 elsewhere, and
vacation routes about \$126 against \$174. Slot-controlled and
gate-constrained airports carry fares roughly \$35 to \$40 higher, which
fits the idea that congestion limits competition.

## 4. Models

Four models are compared, each trained on the 383 training routes and
scored on the same 255 validation routes:

- **Linear regression** on all 13 predictors (the baseline).
- **Improved regression** with a distance curve and two interactions
  (vacation by distance, Southwest by market concentration), followed by
  stepwise selection. This was the best regression in the earlier
  project.
- **Random forest** (1,000 trees). The number of variables tried at each
  split was tuned on out-of-bag error, which uses only the training
  data:

``` r
oob <- sapply(c(2, 3, 4, 5, 6, 8), function(mt) {
  m <- ranger(reformulate(ALL_PREDICTORS, "FARE"), train, num.trees = 1000,
              mtry = mt, min.node.size = 5, seed = 12345)
  sqrt(m$prediction.error)
})
data.frame(mtry = c(2, 3, 4, 5, 6, 8), oob_rmse = round(oob, 2))
```

      mtry oob_rmse
    1    2    29.37
    2    3    27.46
    3    4    26.79
    4    5    26.79
    5    6    26.86
    6    8    26.81

- **Gradient boosting** (learning rate 0.05). Tree depth and the number
  of trees were chosen by 5-fold cross-validation inside the training
  data:

``` r
gbm_grid <- t(sapply(2:5, function(dp) {
  set.seed(12345)
  m <- gbm(reformulate(ALL_PREDICTORS, "FARE"), data = train,
           distribution = "gaussian", n.trees = 5000, interaction.depth = dp,
           shrinkage = 0.05, n.minobsinnode = 10, bag.fraction = 0.8,
           cv.folds = 5, verbose = FALSE)
  c(depth = dp, best_trees = gbm.perf(m, method = "cv", plot.it = FALSE),
    cv_rmse = round(sqrt(min(m$cv.error)), 2))
}))
gbm_grid
```

         depth best_trees cv_rmse
    [1,]     2       2695   24.90
    [2,]     3       1221   24.00
    [3,]     4       2608   24.09
    [4,]     5       4998   23.82

Depth 3 was kept. Depth 4 was no better, and depth 5 had not settled
after 5,000 trees for only a small gain, so the simpler model was
preferred. The validation set was not used for any tuning decision.

``` r
fits <- list(
  "Linear regression"   = fit_mlr(train, ALL_PREDICTORS),
  "Improved regression" = fit_mlr_improved(train, ALL_PREDICTORS),
  "Random forest"       = fit_rf(train, ALL_PREDICTORS),
  "Gradient boosting"   = fit_gbm(train, ALL_PREDICTORS))
val <- t(sapply(fits, function(f) metrics(valid$FARE, f(valid))))
round(val, 3)
```

                          RMSE    MAE   MAPE    R2
    Linear regression   36.086 28.075 21.550 0.772
    Improved regression 34.033 26.279 18.516 0.798
    Random forest       28.047 20.436 14.059 0.862
    Gradient boosting   23.726 17.255 12.538 0.902

## 5. Results

``` r
earlier <- data.frame(
  model = c("Neural network (Analytic Solver)",
            "SAP Analytics Cloud Smart Predict"),
  RMSE = c(33.67, 25.21), MAE = c(25.74, 16.76),
  MAPE = c(18.48, 11.70), R2 = c(0.802, 0.889))
here <- data.frame(model = rownames(val), round(val, 3), row.names = NULL)
all_models <- rbind(here, earlier)
all_models <- all_models[order(all_models$RMSE), ]
knitr::kable(all_models, row.names = FALSE, digits = c(0, 2, 2, 2, 3),
             col.names = c("Model", "RMSE", "MAE", "MAPE (%)", "R-squared"))
```

| Model                             |  RMSE |   MAE | MAPE (%) | R-squared |
|:----------------------------------|------:|------:|---------:|----------:|
| Gradient boosting                 | 23.73 | 17.25 |    12.54 |     0.902 |
| SAP Analytics Cloud Smart Predict | 25.21 | 16.76 |    11.70 |     0.889 |
| Random forest                     | 28.05 | 20.44 |    14.06 |     0.862 |
| Neural network (Analytic Solver)  | 33.67 | 25.74 |    18.48 |     0.802 |
| Improved regression               | 34.03 | 26.28 |    18.52 |     0.798 |
| Linear regression                 | 36.09 | 28.08 |    21.55 |     0.772 |

``` r
write.csv(all_models, "results/model_comparison.csv", row.names = FALSE)
```

``` r
all_models$source <- ifelse(grepl("Analytic Solver|SAP", all_models$model),
                            "Earlier project", "This analysis")
ggplot(all_models, aes(RMSE, reorder(model, -RMSE), fill = source)) +
  geom_col(width = 0.65) +
  geom_text(aes(label = sprintf("$%.2f", RMSE)), hjust = -0.1, size = 3.6) +
  scale_fill_manual(values = c("Earlier project" = "#9AA5B1",
                               "This analysis" = "#1F4E79"), name = NULL) +
  scale_x_continuous(limits = c(0, 42), expand = c(0, 0)) +
  labs(title = "Validation RMSE, same 255 routes",
       subtitle = "Lower is better",
       x = "RMSE ($)", y = NULL) +
  theme(legend.position = "bottom")
```

![](figures/fig-results-1.png)<!-- -->

Gradient boosting has the lowest RMSE and the highest R-squared. The SAP
Analytics Cloud model from the earlier project, which also uses gradient
boosting, has a slightly lower MAE and MAPE, so the two are effectively
tied: a well-tuned open-source model matches the commercial tool. Both
tree ensembles beat the regressions by a wide margin, which says that
fares respond to route characteristics in non-linear and interacting
ways that a regression only captures when the interactions are added by
hand.

### Does the ranking hold on other splits?

A single validation split can flatter one model by chance. Repeated
5-fold cross-validation (5 repeats, 25 fits per model) on all 638 routes
gives a sturdier comparison (RMSE in dollars):

``` r
best_trees <- attr(fits[["Gradient boosting"]], "best_trees")
cv <- rbind(
  "Linear regression"   = repeated_cv(d, fit_mlr, ALL_PREDICTORS),
  "Improved regression" = repeated_cv(d, fit_mlr_improved, ALL_PREDICTORS),
  "Random forest"       = repeated_cv(d, fit_rf, ALL_PREDICTORS),
  "Gradient boosting"   = repeated_cv(d, gbm_fixed(best_trees), ALL_PREDICTORS))
knitr::kable(round(cv, 2), col.names = c("Mean RMSE", "SD across folds"))
```

|                     | Mean RMSE | SD across folds |
|:--------------------|----------:|----------------:|
| Linear regression   |     36.04 |            1.59 |
| Improved regression |     33.87 |            1.60 |
| Random forest       |     24.44 |            2.14 |
| Gradient boosting   |     20.50 |            1.77 |

The ordering is the same as on the single split, so the gain from the
tree ensembles is not an accident of one partition.

## 6. What drives fares

``` r
rf_model <- attr(fits[["Random forest"]], "model")
imp <- sort(rf_model$variable.importance, decreasing = TRUE)
imp_df <- data.frame(variable = names(imp), importance = imp / max(imp))
ggplot(imp_df, aes(importance, reorder(variable, importance))) +
  geom_col(fill = "#1F4E79", width = 0.65) +
  labs(title = "Permutation importance in the random forest",
       subtitle = "Scaled so the most important variable equals 1",
       x = "Relative importance", y = NULL)
```

![](figures/fig-importance-1.png)<!-- -->

Distance dominates, followed by the number of coupons (stops),
Southwest’s presence and whether the route is a vacation market. These
are the same drivers that the regression coefficients and the SAP
Analytics Cloud influencer chart pointed to in the earlier project.

## 7. Predicting fares before a route opens

Four predictors describe how a route operates once it is flying: the
average number of coupons (`COUPON`), new carriers entering (`NEW`),
market concentration (`HI`) and passenger volume (`PAX`). For a route
that does not exist yet, none of these is known. A model that relies on
them is answering an easier question than the one the consultant faces.

Refitting every model with only the nine pre-opening predictors shows
the cost:

``` r
pre_fits <- list(
  "Linear regression"   = fit_mlr(train, PRE_OPENING),
  "Improved regression" = fit_mlr_improved(train, PRE_OPENING),
  "Random forest"       = fit_rf(train, PRE_OPENING),
  "Gradient boosting"   = fit_gbm(train, PRE_OPENING))
pre <- t(sapply(pre_fits, function(f) metrics(valid$FARE, f(valid))))
cmp <- data.frame(Model = rownames(val),
                  `All 13 predictors` = round(val[, "RMSE"], 2),
                  `Pre-opening only` = round(pre[, "RMSE"], 2),
                  `Increase` = round(pre[, "RMSE"] - val[, "RMSE"], 2),
                  check.names = FALSE, row.names = NULL)
knitr::kable(cmp, caption = "Validation RMSE ($)")
```

| Model               | All 13 predictors | Pre-opening only | Increase |
|:--------------------|------------------:|-----------------:|---------:|
| Linear regression   |             36.09 |            39.06 |     2.98 |
| Improved regression |             34.03 |            38.34 |     4.31 |
| Random forest       |             28.05 |            29.65 |     1.60 |
| Gradient boosting   |             23.73 |            31.33 |     7.60 |

Validation RMSE (\$)

``` r
write.csv(cmp, "results/pre_opening_comparison.csv", row.names = FALSE)
```

Every model loses accuracy. Gradient boosting loses the most, because
much of its edge came from the post-opening variables, while the random
forest barely changes. With only pre-opening information, the random
forest is the most accurate model and is still well ahead of the full
linear regression that had all 13 predictors. Distance, Southwest entry,
vacation status, congestion and city size carry most of the signal.

For advising on a new airport, the pre-opening random forest is the more
honest tool. Its error of about \$30 is the realistic accuracy to quote
to a client.

## 8. Scenario: one new route, several futures

The pre-opening model can show how the expected fare on a planned route
changes with the decisions stakeholders can influence. The example route
links two cities with the median income and population in the data, at
several distances, with no slot or gate constraints:

Fares in the table below are in dollars.

``` r
rf_pre <- pre_fits[["Random forest"]]
base <- data.frame(S_INCOME = median(d$S_INCOME), E_INCOME = median(d$E_INCOME),
                   S_POP = median(d$S_POP), E_POP = median(d$E_POP),
                   SLOT_CONTROLLED = 0, GATE_CONSTRAINED = 0)
grid <- expand.grid(DISTANCE = seq(300, 2400, by = 100),
                    SW_YES = c(0, 1), VACATION_YES = c(0, 1))
grid <- cbind(grid, base[rep(1, nrow(grid)), ])
grid$fare <- rf_pre(grid)
grid$Southwest <- ifelse(grid$SW_YES == 1, "Southwest serves route",
                         "No Southwest")
grid$Route <- ifelse(grid$VACATION_YES == 1, "Vacation route", "Business route")
ggplot(grid, aes(DISTANCE, fare, colour = Southwest, linetype = Route)) +
  geom_line(linewidth = 1) +
  scale_colour_manual(values = c("No Southwest" = "#9AA5B1",
                                 "Southwest serves route" = "#1F4E79"),
                      name = NULL) +
  labs(title = "Predicted fare on a planned route",
       subtitle = "Pre-opening random forest; median-sized, median-income cities",
       x = "Distance (miles)", y = "Predicted average fare ($)", linetype = NULL)
```

![](figures/scenario-1.png)<!-- -->

``` r
key <- subset(grid, DISTANCE %in% c(500, 1000, 2000))
key_tab <- reshape(key[, c("DISTANCE", "Southwest", "Route", "fare")],
                   idvar = c("DISTANCE", "Route"), timevar = "Southwest",
                   direction = "wide")
names(key_tab) <- c("Distance (miles)", "Route", "No Southwest",
                    "With Southwest")
key_tab$Difference <- key_tab$`With Southwest` - key_tab$`No Southwest`
knitr::kable(key_tab[order(key_tab$Route, key_tab$`Distance (miles)`), ],
             digits = 0, row.names = FALSE)
```

| Distance (miles) | Route          | No Southwest | With Southwest | Difference |
|-----------------:|:---------------|-------------:|---------------:|-----------:|
|              500 | Business route |          162 |             88 |        -73 |
|             1000 | Business route |          213 |            133 |        -80 |
|             2000 | Business route |          245 |            211 |        -34 |
|              500 | Vacation route |          142 |             86 |        -55 |
|             1000 | Vacation route |          163 |            134 |        -29 |
|             2000 | Vacation route |          183 |            169 |        -14 |

Attracting a low-cost carrier such as Southwest is the biggest lever on
fares in this model. The gap is largest on short and medium business
routes, where predicted fares fall by about \$70 to \$80, and narrows on
long routes and vacation markets, which already have lower fares. That
is the kind of result an airport authority can use when deciding which
carriers to court and which routes to launch first.

## 9. Limitations

- The data are from 1996 to 1997. Fares, carriers and airports have
  changed a great deal since then, so a current engagement would need
  recent data. The method carries over; the dollar figures do not.
- 638 routes is a small sample for tree ensembles, so their advantage,
  while consistent across cross-validation folds, should be confirmed on
  more data.
- The scenario chart shows associations learned from existing routes. It
  is not a causal estimate of what Southwest’s entry would do to a
  specific new route.

## Reproducing this analysis

``` r
# install.packages(c("ranger", "gbm", "ggplot2", "rmarkdown", "MASS"))
rmarkdown::render("analysis/airfare_analysis.Rmd")
```

    R version 4.3.3 (2024-02-29) 

    ranger 0.16.0 | gbm 2.1.8.1 | ggplot2 3.4.4 
