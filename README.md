# Nisha Mahambre | Analytics Portfolio

I’m an MS in Business Analytics student at the Isenberg School of Management, University of Massachusetts Amherst, with a background in accounting and finance. These projects show how I use Python and R to compare financial risk, predict airfares on new routes, evaluate the trade-offs in fraud detection, and interpret survey data.

| Project | Question | Finding |
| --- | --- | --- |
| [NVIDIA vs. Semiconductor Peers](./nvidia-peer-analysis/) | How did NVIDIA’s returns compare with its peers after accounting for risk? | From 2021–2025, NVIDIA and Broadcom had similar Sharpe ratios (1.22 and 1.16), but NVIDIA’s largest peak-to-trough decline was 66%, compared with 41% for Broadcom. |
| [Vehicle Insurance Fraud Detection](./Vehicle%20Insurance%20Fraud/) | How many fraudulent claims could a model detect, and how many legitimate claims would it flag for review? | In this team project, tuned XGBoost detected 170 of 178 fraudulent claims in the test set (95.5% recall). It also flagged 1,181 legitimate claims. |
| [Cosmetic Surgery Interest](./Cosmetic_Surgery_Regression/) | How was body satisfaction associated with interest in cosmetic surgery? | Among 170 survey respondents, a one-point increase in body satisfaction was associated with a 0.69-point lower desire score, holding the other predictors in the baseline model constant. |
| [Airfare Price Prediction](./airfare-price-prediction/) | What will travellers pay on a route that does not exist yet? | Across 255 held-out routes, gradient boosting predicted fares with an RMSE of $23.73, against $36.09 for linear regression. Using only information known before a route opens, a random forest stayed accurate to about $30. |
