# pkgtools::generate_icon(
#   "data-raw/icon.jpg",
#   label_linewidth = 2,
#   image_scale = 0.7,
#   preview = FALSE,
#   label_vjust = 0.75,
#   label_size = 16,
#   label_hjust = 0.25,
#   background = "#ffffcc",
#   frame_fill = "orange",
#   image_background = "white"
# )
#
# pkgtools::generate_icon(
#   "data-raw/digger2.jpg",
#   label_linewidth = 4,
#   image_scale = 0.7,
#   label_vjust = 0.675,
#   label_size = 30,
#   label_hjust = 0.375,
#   background = "#FFF9E2",
#   frame_fill = "orange", # "#F6C800","#fbcc00"
#   image_background = "white",
#   image_nudge_y = -0.225,
#   image_nudge_x = 0.15,
#   label_edge = 2,
#   preview = FALSE # TRUE
# )


library(tidyverse)
devtools::load_all()

config = tibble(
  true_value = 1,
  bias_location = c(1),
  bias_scale = c(1),
  sharpness_location = c(0.5),
  sharpness_scale = 0.4,
  bias_quantile = c(0.7),
  sharpness_quantile = c(0.5)
)
.gg_pedantic()
subplot = configuration_plot(config, xlim = c(-2, 5), labels = FALSE) + theme_void()


pkgtools::generate_icon(
  subplot,
  # label_linewidth = 4,
  image_scale = 1.1,
  label_vjust = 0.9,
  label_size = 20,
  label_hjust = 0,
  background = "#FFF9E2",
  frame_fill = "orange", # "#F6C800","#fbcc00"
  image_background = "white",
  # image_nudge_y = -0.225,
  image_nudge_x = 0.05,
  label_edge = 1,
  preview = FALSE # TRUE
)
