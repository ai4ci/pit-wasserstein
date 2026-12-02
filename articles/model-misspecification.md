# Model misspecification: what the metrics do when the predictive family is wrong

``` r

# library(pitw)
devtools::load_all()
#> ℹ Loading pitw
library(ggplot2)
library(dplyr)
#> 
#> Attaching package: 'dplyr'
#> 
#> The following objects are masked from 'package:stats':
#> 
#>     filter, lag
#> 
#> The following objects are masked from 'package:base':
#> 
#>     intersect, setdiff, setequal, union
library(tidyr)
library(purrr)
source(pitw::.here("vignettes/setup.R"))
.gg_pedantic(size = 0.5)
#> Warning: The requested font(s): [Roboto], are not present on the system. Alternatives will be used.
#> This warning is displayed once per session.
set.seed(1001)
```

We fixed the median and coefficient of variation of the predictive
distributions and varied the distributional family. This lets us examine
how the scores respond when a forecast uses a different shape from the
one that generated the observations. For example, a normal forecast for
a positive, skewed rate can have the same median and coefficient of
variation as a lognormal forecast.

We also compare these scores with those from changing the reported width
within one family. Finally, we examine how the scores change when we
apply a common location bias to forecasts with skewed errors.

## 1. Matching the median and coefficient of variation

The `norm4`, `lnorm4` and `gamma4` families are parametrised by a median
and a coefficient of variation \\\kappa\\. We use those two parameters
to match forecasts across families.

The construction uses the fact that `lnorm4` and `gamma4` are scale
families. Draw a multiplicative error \\w_i \sim
\mathcal{T}(\text{median}=1, \kappa)\\ from the generating family
\\\mathcal{T}\\, and place the forecast median at \\\ell_i=x/w_i\\, with
the reference fixed at \\x=1\\. If \\F_W\\ is the CDF of the generating
error, the PIT under the matching forecast family is
\\F_W(x/\ell_i)=F_W(w_i)\\, which is uniform across independent draws.
Reporting another family at the same median and coefficient of variation
lets us measure the change in these PITs.

``` r

# One estimator: n predictions of a true value of 1, errors from `truth`,
# predictive distribution reported as `report`.
misspecified <- function(truth, report, kappa, kappa_reported = kappa,
                         bias = 1, n = 2000) {
  w <- get(sprintf("r%s", truth))(n, 1, kappa)
  pitw::pit_w(rep(1, n), bias / w, kappa_reported, dist = report, link = "log")
}
```

We check that each family’s quantile function and cumulative
distribution function invert one another at the tested probabilities.

``` r

purrr::map_dfr(c("gamma4", "lnorm4", "norm4"), function(f) {
  q <- get(sprintf("q%s", f))(0.9, 2, 0.5)
  dplyr::tibble(family = f, q90 = q,
         recovered_p = get(sprintf("p%s", f))(q, 2, 0.5))
})
#> # A tibble: 3 × 3
#>   family   q90 recovered_p
#>   <chr>  <dbl>       <dbl>
#> 1 gamma4  3.64         0.9
#> 2 lnorm4  3.66         0.9
#> 3 norm4   3.28         0.9
```

When the forecast uses the generating family, the reference mean for
\\B\_{pit}\\ at \\n = 2000\\ is about 0.007. We compare this value with
the simulated scores.

``` r

purrr::map_dfr(c(0.3, 0.6, 1.0), function(k) {
  misspecified("gamma4", "gamma4", k) |> dplyr::mutate(kappa = k)
}) |>
  dplyr::transmute(kappa, B_pit, U_pit, D_pit)
#> # A tibble: 3 × 4
#>   kappa   B_pit   U_pit    D_pit
#>   <dbl>   <dbl>   <dbl>    <dbl>
#> 1   0.3 0.00482 0.00450 -0.00326
#> 2   0.6 0.00470 0.00490 -0.00424
#> 3   1   0.00616 0.0116  -0.00247
```

## 2. Scores by predictive family

We vary \\\kappa\\ from 0.01 to 0.8. At the lower end the three families
have similar shapes. We use two generating families and three reported
families, with 20 replicate estimators for each combination.

``` r

grid <- tidyr::crossing(
  truth  = c("gamma4", "lnorm4"),
  report = c("gamma4", "lnorm4", "norm4"),
  kappa  = c(0.01, 0.1, 0.2, 0.4, 0.6, 0.8),
  rep    = 1:20
)

sweep <- grid |>
  dplyr::mutate(score = pmap(list(truth, report, kappa),
                      ~ misspecified(..1, ..2, ..3))) |>
  tidyr::unnest(score) |>
  dplyr::mutate(match = dplyr::if_else(truth == report, "correct family", "misspecified"))

summ <- sweep |>
  dplyr::group_by(truth, report, kappa, match) |>
  dplyr::summarise(dplyr::across(c(B_pit, U_pit, D_pit), median), .groups = "drop")
```

``` r

crit <- dplyr::tibble(
  metric = c("B_pit", "U_pit", "D_pit"),
  critical = c(pitw::b_pit_significance(NA, 2000)$critical_0.05,
               pitw::u_pit_significance(NA, 2000)$critical_0.05,
               pitw::d_pit_significance(NA, 2000)$critical_0.05)
)

summ |>
  tidyr::pivot_longer(c(B_pit, U_pit, D_pit), names_to = "metric") |>
  dplyr::mutate(metric = factor(metric, c("B_pit", "U_pit", "D_pit"))) |>
  ggplot2::ggplot(ggplot2::aes(kappa, value, colour = report, linetype = match)) +
  ggplot2::geom_hline(yintercept = 0, colour = "grey70") +
  ggplot2::geom_hline(data = crit, ggplot2::aes(yintercept = critical),
             linetype = "dashed", colour = "grey40") +
  ggplot2::geom_hline(data = dplyr::filter(crit, metric == "D_pit"),
             ggplot2::aes(yintercept = -critical),
             linetype = "dashed", colour = "grey40") +
  ggplot2::geom_line() +
  ggplot2::geom_point(size = 0.8) +
  ggplot2::facet_grid(metric ~ truth, scales = "free_y",
             labeller = ggplot2::labeller(truth = ~ paste("true family:", .x))) +
  ggplot2::labs(x = expression(paste("coefficient of variation  ", kappa)),
       y = NULL, colour = "reported as", linetype = NULL)
```

![](model-misspecification_files/figure-html/sweep-plot-1.png)

The scores for mismatched families began to cross the reference
thresholds around \\\kappa = 0.4\\ in these simulations. At \\\kappa =
0.2\\, the scores shown remained within the thresholds.

For example, at \\\kappa=0.8\\ a lognormal forecast for gamma errors
gave a median directed score of about \\+0.033\\, indicating net
overconfidence. Exchanging the two families gave about \\-0.033\\,
indicating net underconfidence. When we reported a normal forecast, the
unsigned distance exceeded the absolute directed score for both
generating families. Some of the departure therefore cancelled in the
directed score.

## 3. Comparing changes in shape and width

We compare \\U\_{pit}/\|D\_{pit}\|\\ for mismatched families with the
same ratio for forecasts whose reported width differs within the
generating family.

``` r

width_error <- tidyr::crossing(kappa_reported = c(0.4, 0.5, 0.75, 0.9), rep = 1:20) |>
  dplyr::mutate(score = map(kappa_reported, ~ misspecified("gamma4", "gamma4", 0.6, .x))) |>
  tidyr::unnest(score) |>
  dplyr::transmute(scenario = "wrong width, right family", U_pit, D_pit)

shape_error <- sweep |>
  dplyr::filter(match == "misspecified", kappa >= 0.6) |>
  dplyr::transmute(scenario = dplyr::if_else(report == "norm4",
                               "wrong skew (normal reported)",
                               "wrong tail (gamma/lnorm swapped)"),
            U_pit, D_pit)

dplyr::bind_rows(width_error, shape_error) |>
  dplyr::group_by(scenario) |>
  dplyr::summarise(median_U = stats::median(U_pit),
            median_abs_D = stats::median(abs(D_pit)),
            ratio = stats::median(U_pit / abs(D_pit)))
#> # A tibble: 3 × 4
#>   scenario                         median_U median_abs_D ratio
#>   <chr>                               <dbl>        <dbl> <dbl>
#> 1 wrong skew (normal reported)       0.0411      0.00903  4.78
#> 2 wrong tail (gamma/lnorm swapped)   0.0273      0.0267   1.02
#> 3 wrong width, right family          0.0533      0.0533   1.00
```

``` r

dplyr::bind_rows(width_error, shape_error) |>
  ggplot2::ggplot(ggplot2::aes(abs(D_pit), U_pit, colour = scenario)) +
  ggplot2::geom_abline(slope = 1, intercept = 0, colour = "grey60") +
  ggplot2::geom_point(size = 0.9, alpha = 0.7) +
  ggplot2::coord_equal() +
  ggplot2::labs(x = expression(paste("|", D[pit], "|")), y = expression(U[pit]),
       colour = NULL) +
  ggplot2::theme(legend.position = "bottom", legend.direction = "vertical")
```

![](model-misspecification_files/figure-html/ratio-plot-1.png)

In the width experiment, the points lie close to the diagonal
\\U\_{pit}=\|D\_{pit}\|\\. Most PIT departures contributed in the same
direction. Exchanging gamma and lognormal distributions at matched
median and coefficient of variation produced a similar pattern. These
scores alone give little basis for choosing between the two
explanations.

Reporting a normal distribution for the positive, skewed observations
gave larger \\U\_{pit}\\ relative to \\\|D\_{pit}\|\\. Opposing
contributions cancelled in the signed score. The same pattern could
arise from errors that differ between subgroups.

## 4. Bias adjustment with skewed errors

The adjustment uses the median to estimate a common shift on the link
scale. With a log link, multiplying each forecast by \\b\\ applies a
common location shift. We vary \\b\\ to see how the scores respond when
the errors are skewed.

``` r

bias_sweep <- tidyr::crossing(
  report = c("gamma4", "lnorm4", "norm4"),
  bias_input   = c(1, 1.25, 1.6, 2),
  rep    = 1:20
) |>
  dplyr::mutate(score = pmap(list(report, bias_input),
                      ~ misspecified("gamma4", ..1, 0.6, bias = ..2))) |>
  tidyr::unnest(score)

bias_sweep |>
  dplyr::group_by(report, bias_input) |>
  dplyr::summarise(dplyr::across(c(B_pit, U_pit, D_pit), median), .groups = "drop") |>
  tidyr::pivot_wider(names_from = bias_input, values_from = c(B_pit, U_pit, D_pit))
#> # A tibble: 3 × 13
#>   report B_pit_1 B_pit_1.25 B_pit_1.6 B_pit_2 U_pit_1 U_pit_1.25 U_pit_1.6
#>   <chr>    <dbl>      <dbl>     <dbl>   <dbl>   <dbl>      <dbl>     <dbl>
#> 1 gamma4 0.00632     0.102      0.202   0.282 0.00461    0.00439   0.00486
#> 2 lnorm4 0.0212      0.120      0.226   0.314 0.0208     0.0215    0.0205 
#> 3 norm4  0.0301      0.0837     0.176   0.248 0.0300     0.0305    0.0297 
#> # ℹ 5 more variables: U_pit_2 <dbl>, D_pit_1 <dbl>, D_pit_1.25 <dbl>,
#> #   D_pit_1.6 <dbl>, D_pit_2 <dbl>
```

``` r

bias_sweep |>
  tidyr::pivot_longer(c(B_pit, U_pit, D_pit), names_to = "metric") |>
  dplyr::mutate(metric = factor(metric, c("B_pit", "U_pit", "D_pit"))) |>
  ggplot2::ggplot(ggplot2::aes(factor(bias_input), value, colour = report, fill = report)) +
  ggplot2::geom_hline(yintercept = 0, colour = "grey70") +
  ggplot2::geom_boxplot(outliers = FALSE, alpha = 0.2) +
  ggplot2::facet_wrap(~ metric, scales = "free_y") +
  ggplot2::labs(x = "multiplicative bias", y = NULL, colour = NULL, fill = NULL)
```

![](model-misspecification_files/figure-html/bias-plot-1.png)

As the multiplicative bias increased, so did the baseline distance in
these simulations. At a fixed set of draws, multiplying every forecast
by the same factor adds a constant to the fitted log shift. The adjusted
PITs are then unchanged. The plotted groups use fresh draws at each bias
level and show the sampling variation around this result.

## 5. Scope of the comparison

The reported and generating distributions shared a median and
coefficient of variation in the family comparisons. At the higher
coefficients of variation, reporting a normal forecast also put
appreciable probability below zero. The observed discrepancy can
therefore include a difference in support as well as skew or tail
weight. The horizontal reference lines use the independent uniform PIT
model for \\B\_{pit}\\ and the fitted common-scale Gaussian
approximation for the two adjusted scores.
