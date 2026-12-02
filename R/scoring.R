#' Score a parametrised probability distribution
#'
#' Create a basket of scores for a set of probabilistic predictions compared to
#' a known ground truth, predictions are parametrised, posterior samples, or
#' defined by quantiles and associated with a link function that transforms them
#' to linear space.
#'
#' @iparam df input dataframe
#' @param summarise produce the results as a groupwise summary or a prediction
#'   by prediction metric
#' @returns a dataframe. columns depend on `summarise`
#' @export
#' @concept scores
#' @examples
#' qs = seq(1, 199, 2) / 200
#' df = tidyr::crossing(
#'   true_value = 0,
#'   location = stats::qnorm(qs, 1, 1),
#'   scale = c(1 / 2, 1 / 1.5, 1, 1.5, 2),
#'   dist = "norm",
#'   link = "identity"
#' ) %>%
#'   dplyr::mutate(calibration = scale) %>%
#'   dplyr::group_by(dist, link, calibration)
#' df %>%
#'   pitw::prediction_scores() %>%
#'   dplyr::glimpse()
prediction_scores = function(df, summarise = TRUE) {
  interfacer::idispatch(
    df,
    .prediction_scores.parametrised = i_comparison_params,
    .prediction_scores.samples = i_comparison_samples,
    .prediction_scores.quantiles = i_comparison_quantiles
  )
}

.prediction_scores.parametrised = function(df = i_comparison_params, summarise = TRUE) {
  out = df %>%
    dplyr::group_modify(
      function(d, g, ..) {
        .pit.parametrised(d$true_value, d$location, d$scale, g$dist, g$link)
      }
    )
  if (!summarise) {
    return(out)
  }
  tmp2 = out %>% .summarise_pit_metrics()
  return(tmp2)
}

.prediction_scores.samples = function(df = i_comparison_samples, summarise = TRUE) {
  out = df %>%
    dplyr::group_modify(
      function(d, g, ..) {
        .pit.empirical(d$true_value, d$samples, g$link)
      }
    )
  if (!summarise) {
    return(out)
  }
  tmp2 = out %>% .summarise_pit_metrics()
  return(tmp2)
}

.prediction_scores.quantiles = function(df = i_comparison_quantiles, summarise = TRUE) {
  out = df %>%
    dplyr::group_modify(
      function(d, g, ..) {
        .pit.quantiles(d$true_value, d %>% dplyr::select(dplyr::starts_with("q.")), g$link, prefix = "q.")
      }
    )
  if (!summarise) {
    return(out)
  }
  tmp2 = out %>% .summarise_pit_metrics()
  return(tmp2)
}


#' Calculate a pit-wasserstein value for a single parametrised estimator
#'
#' An estimator produces multiple parametrised probability distributions, from
#' which we can calculate scores such as CPRS and PIT-W. This function calculates
#' one set of summary scores, assuming all the inptus are from the same estimator
#'
#' @param true_value The true value
#' @param location The central estimate of the probabilistic prediction
#' @param scale The spread estimate of the probabilistic prediction
#' @param dist The distribution name of the prediction
#' @param link A link function mapping the value space to a linear one, e.g. "identity", "log"
#'
#' @returns a one row data frame with minimally:
#' * `U_pit` an adjusted undirected pit-wasserstein
#' * `D_pit` an adjusted directed pit-wasserstein
#' * `B_pit` baseline undirected pit-wasserstein
#' @export
#' @concept scores
#'
#' @unit
#'
#' scores = pit_w(0, stats::qnorm(seq(1,199,2)/200, 0, 1), 1, dist = "norm", link="identity")
#' testthat::expect_equal(scores$U_pit, 0)
#'
#' scores = pit_w(1, calibrated_locations(qlnorm4, 1, 1), 1, dist = "lnorm4", link="log")
#' testthat::expect_equal(scores$U_pit, 0)
#'
#' scores = pit_w(1, calibrated_locations(qlnorm4, 1, 1), 1, dist = "lnorm4", link="log")
#' testthat::expect_equal(scores$U_pit, 0)
#'
#' scores = pit_w(1, calibrated_locations(qgamma4, 1, 0.5), 0.5, dist = "gamma4", link="log")
#' testthat::expect_equal(scores$U_pit, 0, tolerance = 10^-5)
#'
pit_w = function(
  true_value,
  location,
  scale,
  dist = "norm",
  link = "identity"
) {
  .pit.parametrised(
    true_value,
    location,
    scale,
    dist,
    link
  ) %>%
    .summarise_pit_metrics()
}


.summarise_pit_metrics = function(pit_df) {
  offset = adj_true_value = crps = n = q.0.025 = q.0.25 = q.0.75 = q.0.975 = rank_order = rank_order_unadj = true_value = u_i = u_i_unadj = unif = unif_unadj = NULL
  pit_df %>%
    dplyr::mutate(
      n = dplyr::n(),
      rank_order = rank(u_i, ties.method = "first"),
      unif = (rank_order * 2 - 1) / (2 * n),
      rank_order_unadj = rank(u_i_unadj, ties.method = "first"),
      unif_unadj = (rank_order_unadj * 2 - 1) / (2 * n)
    ) %>%
    dplyr::summarise(
      n_predictions = unique(n),
      bias = mean(offset),
      universal_bias = mean(2 * u_i_unadj - 1),
      B_pit = mean(abs(u_i_unadj - unif_unadj)),
      U_pit = mean(abs(u_i - unif)),
      D_pit = mean((unif - u_i) * sign(0.5 - unif)),
      mean_pred_interval_width.0.5 = mean(q.0.75 - q.0.25),
      mean_coverage.0.5_adj = mean(q.0.75 > adj_true_value & adj_true_value > q.0.25),
      mean_coverage.0.5 = mean(q.0.75 > true_value & true_value > q.0.25),
      mean_coverage.0.95 = mean(q.0.975 > true_value & true_value > q.0.025),
      mean_crps = mean(crps),
      # P_misclass = sum(P_i_err * abs_diff_gX_gT) / sum(abs_diff_gX_gT),
      .groups = "keep"
    )
}


#' Calculate PIT histogram and adjusted values from parametrised distribution
#'
#' @param true_value the true value
#' @param location central parameter
#' @param scale dispersion parameter
#' @param dist statistical distribution
#' @param link link function
#'
#' @returns a dataframce
#' @noRd
#'
#' @unit
#' tmp = .pit.parametrised(1:5-0.5, 1:5, 2, "norm", "identity")
#' testthat::expect_equal(tmp$adj_true_value, c(1, 2, 3, 4, 5))
#' testthat::expect_equal(tmp$u_i, c(0.5, 0.5, 0.5, 0.5, 0.5))
#' testthat::expect_equal(tmp$u_i_unadj, c(
#'   0.401293674317076,
#'   0.401293674317076,
#'   0.401293674317076,
#'   0.401293674317076,
#'   0.401293674317076
#' ))
.pit.parametrised = function(true_value, location, scale, dist, link) {
  n = interfacer::recycle(true_value, location, scale)

  cdf = get(sprintf("p%s", dist))
  inv_cdf = get(sprintf("q%s", dist))
  ln = stats::make.link(link)

  crps_fn = crps_fn_generator(dist)

  # P_i_err = abs(cdf(threshold, location, scale) - (true_value < threshold))
  # abs_diff_gX_gT = abs(ln$linkfun(true_value) - ln$linkfun(threshold))

  crps = crps_fn(
    true_value = true_value,
    location = location,
    scale = scale
  )

  medians = inv_cdf(0.5, location, scale)
  u_i_unadj = cdf(true_value, location, scale)

  link_bias = stats::median(ln$linkfun(medians) - ln$linkfun(true_value))
  adj_true_value = ln$linkinv(ln$linkfun(true_value) + link_bias)
  u_i = cdf(adj_true_value, location, scale)

  return(dplyr::tibble(
    true_value = true_value,
    adj_true_value = adj_true_value,
    offset = medians - true_value,
    u_i_unadj = u_i_unadj,
    u_i = u_i,
    q.0.025 = inv_cdf(0.025, location, scale),
    q.0.25 = inv_cdf(0.25, location, scale),
    q.0.5 = medians,
    q.0.75 = inv_cdf(0.75, location, scale),
    q.0.975 = inv_cdf(0.975, location, scale),
    crps = crps
  ))
}

#' Calculate PIT histogram and adjusted values from samples
#'
#' @param true_value the true values
#' @param samples a list of vectors or a matrix where each column is a sample,
#'   same number of rows as true value.
#' @param link a link function
#'
#' @returns a dataframe
#' @noRd
#'
#' @unit
#' set.seed(100)
#' samples = lapply(1:5, function(x) stats::rnorm(10000, x, 2))
#' tmp = .pit.empirical(1:5 - 0.5, samples, "identity")
#'
#' testthat::expect_equal(
#'   tmp$adj_true_value,
#'   c(1, 2, 3, 4, 5),
#'   tolerance = 0.05
#' )
#' testthat::expect_equal(
#'   tmp$u_i,
#'   c(0.5, 0.5, 0.5, 0.5, 0.5),
#'   tolerance = 0.05
#' )
#' testthat::expect_equal(
#'   tmp$u_i_unadj,
#'   c(
#'     0.401293674317076,
#'     0.401293674317076,
#'     0.401293674317076,
#'     0.401293674317076,
#'     0.401293674317076
#'   ),
#'   tolerance = 0.05
#' )
#'
.pit.empirical = function(true_value, samples, link) {
  if (is.array(samples)) samples = lapply(seq_len(nrow(samples)), function(i) samples[i, ])
  n = interfacer::recycle(true_value, samples)

  ln = stats::make.link(link)
  medians = sapply(samples, stats::median)
  link_bias = stats::median(ln$linkfun(medians) - ln$linkfun(true_value))
  adj_true_value = ln$linkinv(ln$linkfun(true_value) + link_bias)

  locate = function(t, vec) {
    n = length(vec)
    smaller = sum(vec < t)
    if (smaller == 0) {
      return(0.5 / (n + 1))
    }
    if (smaller == n) {
      return(1 - 0.5 / (n + 1))
    }
    nearest_smaller = max(vec[vec < t])
    nearest_larger = min(vec[vec >= t])
    dp = (ln$linkfun(t) - ln$linkfun(nearest_smaller)) / (ln$linkfun(nearest_larger) - ln$linkfun(nearest_smaller))
    return((smaller + dp) / (n + 1))
  }

  u_i = sapply(
    seq_along(samples),
    function(i) {
      locate(
        t = adj_true_value[i],
        vec = samples[[i]]
      )
    }
  )

  u_i_unadj = sapply(
    seq_along(samples),
    function(i) {
      locate(
        t = true_value[i],
        vec = samples[[i]]
      )
    }
  )

  crps = sapply(
    seq_along(samples),
    function(i) {
      scoringRules::crps_sample(
        y = true_value[i],
        dat = samples[[i]]
      )
    }
  )

  return(dplyr::tibble(
    true_value = true_value,
    adj_true_value = adj_true_value,
    offset = medians - true_value,
    u_i_unadj = u_i_unadj,
    u_i = u_i,
    q.0.025 = sapply(samples, function(x) unname(stats::quantile(x, 0.025))),
    q.0.25 = sapply(samples, function(x) unname(stats::quantile(x, 0.25))),
    q.0.5 = medians,
    q.0.75 = sapply(samples, function(x) unname(stats::quantile(x, 0.75))),
    q.0.975 = sapply(samples, function(x) unname(stats::quantile(x, 0.975))),
    crps = crps
  ))
}

#

#' Calculate PIT histogram and adjusted values from quantiles
#'
#' @param true_value a vector of true values
#' @param quantile_df a dataframe of quantiles one per row, labelled columns,
#' @param link a link function specification e.g. "identity", "log"
#' @param prefix what the quantile columns are named
#'
#' @returns a data frame
#' @noRd
#'
#' @unit
#' p = c(0.025,0.05,0.25,0.5,0.75,0.95,0.975)
#' df = dplyr::bind_rows(lapply(
#'    1:5, function(mean) {
#'      tmp = stats::qnorm(p, mean, 2)
#'      names(tmp) = paste0("q.",p)
#'      tibble::tibble(!!!tmp)
#'    }
#' ))
#'
#' tmp = .pit.quantiles( 1:5 - 0.5, df, "identity")
#'
#' testthat::expect_equal(tmp$adj_true_value, c(1, 2, 3, 4, 5))
#' testthat::expect_equal(tmp$u_i, c(0.5, 0.5, 0.5, 0.5, 0.5))
#' testthat::expect_equal(tmp$u_i_unadj, c(
#'   0.401293674317076,
#'   0.401293674317076,
#'   0.401293674317076,
#'   0.401293674317076,
#'   0.401293674317076
#' ))
#'
.pit.quantiles = function(true_value, quantile_df, link, prefix = "q.") {
  ln = stats::make.link(link)
  ps = colnames(quantile_df) %>%
    stringr::str_remove(sprintf("^%s", prefix)) %>%
    as.numeric()
  medians = quantile_df %>% dplyr::pull(paste0(prefix, 0.5))
  link_bias = stats::median(ln$linkfun(medians) - ln$linkfun(true_value))
  adj_true_value = ln$linkinv(ln$linkfun(true_value) + link_bias)

  if (length(true_value) != nrow(quantile_df)) stop("inputs must be the same length")
  out = dplyr::bind_rows(lapply(seq_along(true_value), function(i) {
    # i=1
    qs = unname(unlist(quantile_df[i, ]))
    tmp = impute_cdf(ps, qs, ln)
    xs = tmp$qfn(c(0.025, 0.25, 0.75, 0.975))

    crps = crps_by_integration(true_value[i], tmp$pfn, tmp$qfn)

    u_i_unadj = tmp$pfn(true_value[i])
    u_i = tmp$pfn(adj_true_value[i])
    offset = medians[i] - true_value[i]

    return(tibble::tibble(
      true_value = true_value[i],
      adj_true_value = adj_true_value[i],
      offset = offset,
      u_i_unadj = u_i_unadj,
      u_i = u_i,
      q.0.025 = xs[1],
      q.0.25 = xs[2],
      q.0.5 = medians[i],
      q.0.75 = xs[3],
      q.0.975 = xs[4],
      crps = crps
    ))
  }))
  return(out)
}

#' Impute a CDF and quantile function from quantiles
#' @param p the probabilities associated with a quantile
#' @param q the quantiles
#' @param ln a link function (as returned by stats::make.link)
#' @noRd
#' @unit
#' p = c(0.025,0.05,0.25,0.5,0.75,0.95,0.975)
#' q = qgamma2(p, mean=3, sd=2)
#' link = stats::make.link("log")
#' dist = impute_cdf(p,q,link)
#' # CDFs match
#' testthat::expect_equal(all(dist$pfn(1:10) - pgamma2(1:10, mean = 3, sd = 2) < 0.01), TRUE)
#' testp = seq(0.1,0.9,0.1)
#' # quantiles match
#' testthat::expect_equal(all(abs(dist$qfn(testp) - qgamma2(testp, mean = 3, sd = 2)) < 0.01), TRUE)
#' # round trips OK
#' testthat::expect_equal(all((dist$pfn(dist$qfn(testp)) - testp) < 0.01), TRUE)
impute_cdf = function(p, q, ln) {
  lq = ln$linkfun(q)
  # Calculate standard normal quantiles (z-scores)
  z = stats::qnorm(p)
  # Fit linear model: q = mean + sd * z
  fit = stats::lm(lq ~ z)
  coefs = stats::coef(fit)
  mean = unname(coefs[1])
  sd = unname(coefs[2])
  lqp = stats::pnorm(lq, mean, sd)
  # tail is smaller of 1/5th of minimum quantile, or 0.0005, under this the distribution is
  # said to be zero mass. (density will be pushed centrally)
  tail = min(c(0.0025, lqp, p, 1 - lqp, 1 - p)) / 5
  # construct a spline between p and lqp including c(0,0) and c(1,1)
  # enforce zero mass above and below 0.001
  pfn = stats::splinefun(
    x = c(0, tail, lqp, 1 - tail, 1),
    y = c(0, tail, p, 1 - tail, 1),
    method = "monoH.FC"
  )
  qfn = stats::splinefun(
    x = c(0, tail, p, 1 - tail, 1),
    y = c(0, tail, lqp, 1 - tail, 1),
    method = "monoH.FC"
  )
  return(list(
    pfn = function(x) {
      lx = ln$linkfun(x)
      lxz = stats::pnorm(lx, mean, sd)
      tmp = pfn(lxz)
      return(tmp)
    },
    qfn = function(p) {
      tmp = qfn(p)
      lx = stats::qnorm(tmp, mean, sd)
      x = ln$linkinv(lx)
      return(x)
    }
  ))
}

#' Generate a CRPS calculating function based on a parametrised distribution name
#'
#' `scoringRules` has implementations of common functions but not so much for
#' re-parametrisations. This detects if a re-parametrisation is available for a
#' distribution name and remaps the input to a more common distribution that
#' `scoringRules` has support for.
#'
#' @param dist_name the name of the distribution, e.g. `norm`, `lnorm4`
#'
#' @returns a function which takes 3 parameters: true_value, location, and scale
#' and returns a CRPS for them.
#' @export
#' @concept scores
#'
#' @unit
#' fn=crps_fn_generator("lnorm4")
#' mapped = fn(1:5,1,2)
#' tmp = .reparam.lnorm4(1,2)
#' direct = scoringRules::crps(1:5, tmp$dist, meanlog = tmp$meanlog, sdlog = tmp$sdlog)
#' testthat::expect_equal(mapped, direct)
crps_fn_generator = function(dist_name) {
  refn = try(
    reparam_fn(dist_name),
    silent = TRUE
  )

  if (!inherits(refn, "try-error")) {
    tmp = refn(NA, NA)
    dist_name_2 = tmp$dist
    param_name = names(tmp)[2:3]
  } else {
    tmp_fn = try(get(sprintf("r%s", dist_name)), silent = TRUE)
    if (inherits(tmp_fn, "try-error")) {
      stop(
        "cannot resolve function for: ",
        dist_name,
        " and no reparameterisation exists"
      )
    }
    dist_name_2 = dist_name
    param_name = names(formals(tmp_fn))[2:3]
  }

  crps_args = list(y = 0, family = dist_name_2)
  crps_args[param_name] = NA
  tmp = try(
    rlang::exec(scoringRules::crps.numeric, !!!crps_args),
    silent = TRUE
  )
  if (inherits(tmp, "try-error") && stringr::str_detect(tmp, "Could not find parametric family")) {
    stop(sprintf(
      "no crps method for `%s` (reparameterised from `%s`)",
      dist_name_2,
      dist_name
    ))
  }

  if (inherits(refn, "try-error")) {
    # direct CRPS
    return(function(true_value, location, scale) {
      crps_args = list(y = true_value, family = dist_name_2)
      crps_args[[param_name[1]]] = location
      crps_args[[param_name[2]]] = scale
      return(rlang::exec(scoringRules::crps.numeric, !!!crps_args))
    })
  } else {
    # transform then CRPS
    return(function(true_value, location, scale) {
      tmp = refn(location, scale)
      crps_args = c(list(y = true_value, family = tmp$dist), tmp[2:3])
      return(rlang::exec(scoringRules::crps.numeric, !!!crps_args))
    })
  }
}


#' Calculate a CRPS using CDF integration
#'
#' @param true_value the values to estimate the crps at (vectorised)
#' @param cdf the cdf
#' @param inv_cdf the quantile function
#' @noRd
#' @unit
#' analytical = crps_fn_generator("gamma2")
#' ref = analytical(1:10, 3, 2)
#' cdf = function(x) pgamma2(x,3,2)
#' qf = function(p) qgamma2(p,3,2)
#' testthat::expect_equal(
#'   all((crps_by_integration(1:10, cdf, qf) - ref) < 0.001),
#'   TRUE
#' )
#'
crps_by_integration = function(true_value, cdf, inv_cdf) {
  inv_cdf = rlang::as_function(inv_cdf)
  min = inv_cdf(0.0001)
  max = inv_cdf(0.9999)
  cdf = rlang::as_function(cdf)
  sapply(true_value, function(x) {
    tryCatch(
      stats::integrate(
        f = function(y) cdf(y)^2,
        lower = min,
        upper = x,
        stop.on.error = FALSE
      )$value +
        +stats::integrate(
          f = function(y) (cdf(y) - 1)^2,
          lower = x,
          upper = max,
          stop.on.error = FALSE
        )$value,
      error = function(e) {
        NA
      }
    )
  })
}
