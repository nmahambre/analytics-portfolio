# Predicting Airfares on New Routes

When a municipal airport or a former military base opens to commercial traffic, airlines, airport operators and public authorities all want to know what travellers will pay. This project predicts the average fare on a US city-to-city route from its distance, competition, congestion and the size and wealth of the cities it connects, and then asks how well that can be done **before the route exists**.

**Tools:** R (ranger, gbm, ggplot2, R Markdown), Analytic Solver, SAP Analytics Cloud

**Methods:** multiple linear regression with feature engineering, random forest, gradient boosting, k-nearest neighbors, neural networks, repeated cross-validation

## Key results

![Validation RMSE by model](analysis/figures/fig-results-1.png)

| Model | Validation RMSE | MAE | MAPE | R-squared |
|:--|--:|--:|--:|--:|
| Gradient boosting (R) | **$23.73** | $17.25 | 12.5% | **0.902** |
| SAP Analytics Cloud Smart Predict | $25.21 | **$16.76** | **11.7%** | 0.889 |
| Random forest (R) | $28.05 | $20.44 | 14.1% | 0.862 |
| Neural network (Analytic Solver) | $33.67 | $25.74 | 18.5% | 0.802 |
| Regression with engineered features (R) | $34.03 | $26.28 | 18.5% | 0.798 |
| Linear regression, 13 predictors (R) | $36.09 | $28.08 | 21.6% | 0.772 |

All models were trained on the same 383 routes and scored on the same 255 held-out routes. Repeated 5-fold cross-validation (25 fits per model) gives the same ranking: gradient boosting $20.50, random forest $24.44, improved regression $33.87 and linear regression $36.04 mean RMSE.

* **Tree ensembles cut prediction error by about a third** compared with linear regression. Fares respond to distance, competition and congestion in non-linear, interacting ways that a regression only captures when the interactions are added by hand.
* **An open-source gradient boosting model matched the commercial tool.** It has a lower RMSE than SAP Analytics Cloud, which has a slightly lower MAE.
* **Distance, number of stops, Southwest's presence and vacation markets** are the strongest drivers of fares in every tool.

## The question most fare models skip

Four of the predictors (stops per trip, new carrier entry, market concentration and passenger volume) describe a route that is already flying. For a planned route, none of them is known. Refitting every model without them:

| Model | All 13 predictors | Pre-opening only |
|:--|--:|--:|
| Random forest | $28.05 | **$29.65** |
| Gradient boosting | $23.73 | $31.33 |
| Regression with engineered features | $34.03 | $38.34 |
| Linear regression | $36.09 | $39.06 |

The random forest barely loses accuracy and becomes the best model for planning purposes. An error of about $30 is the realistic figure to quote to a client advising on a new airport.

![Predicted fare on a planned route](analysis/figures/scenario-1.png)

On a planned route between two median-sized cities, the pre-opening model predicts fares about $65 to $90 lower on business routes of up to about 1,100 miles when Southwest serves them, and about $30 to $40 lower on longer routes. The gap is smaller on vacation routes, which already have lower fares.

## Project structure

```
├── analysis/
│   ├── airfare_analysis.Rmd    Full analysis (source)
│   ├── airfare_analysis.md     Rendered analysis with code, output and charts
│   └── figures/                Charts used in the analysis and this README
├── data/
│   └── airfares.csv            638 routes, with the fixed 60/40 PARTITION column
├── R/
│   ├── models.R                Data preparation, metrics and model functions
│   └── regression_models.R     The three regression models from the first phase
├── report/
│   └── Airfare_Price_Prediction_Report.pdf   Write-up of the first phase across all three tools
└── results/                    Model comparison tables, predictions and regression plots
```

Start with **[the full analysis](analysis/airfare_analysis.md)**, which walks through the exploration, model tuning, cross-validation, the pre-opening comparison and the scenario.

## Reproducing the results

```r
install.packages(c("ranger", "gbm", "ggplot2", "rmarkdown", "MASS", "car"))

# Set the working directory to this project folder first, e.g.
# setwd("path/to/analytics-portfolio/airfare-price-prediction")
source("R/regression_models.R")                    # regression models
rmarkdown::render("analysis/airfare_analysis.Rmd") # full analysis
```

All random steps use fixed seeds, so the numbers above are reproduced exactly.

## Background and data

The first phase of this project compared four model types in Analytic Solver (regression, regression tree, k-nearest neighbors and a neural network), regression models in R and a Smart Predict model in SAP Analytics Cloud, all scored on one shared partition. The full write-up is in the **[project report](report/Airfare_Price_Prediction_Report.pdf)**. This project rebuilds the analysis in open-source R and adds the tree ensembles, cross-validation, the pre-opening analysis and the scenario.

The data are the Airfares dataset from *Data Mining for Business Analytics* (Shmueli et al.), covering 638 routes from Q3 1996 to Q2 1997. The dollar figures reflect that period; the method carries over to current data.

**Author:** Nisha Mahambre
