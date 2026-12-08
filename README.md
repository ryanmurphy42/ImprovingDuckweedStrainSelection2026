# Brinkworth et al. (2026)  Improving duckweed strain selection through image-based phenotyping and constrained nonlinear growth modelling

Preprint: To be uploaded.

This repository holds:
- Experimental images collected during the experiment. 14 strains each with 6 replicate wells measured on Days 0, 2, 4, 7, 9, 11, 14, 16, 18, 21, 23, 25, 28.
- Duckweed coverage area for each experimental well, duckweed_results_9OctRuler.csv.
- MATLAB to perform the analysis and generate the figures in the manuscript, specifically Figures 1, 2a and 2b and the image-processing values.
  - DuckweedImageProcessing.m - To perform image processing.
  - Duckweed_ImageProcessing_Bounds.m - To identify regions of nongrowing vs growing duckweed.
- R code to perform the analysis and generate the figures in the manuscript.

| Item | Location in manuscript |
|---|---|
| Table 1 (two-point RGR rankings) | Section 4 |
| Figure 3 (example fit) | Section 5 |
| Figure 4 (strain growth curves, fixed-*K* model) | Section 5 |
| Figure 5 (unconstrained vs fixed-*K* strain comparison) | Section 5 |
| Table 5 (strain parameters, fixed-*K* model) | Section 6 |
| Tables 6 and 7 (strain rankings and rank correlations) | Section 6 |
| Table A1 (significant Tukey comparisons) | Section 6 |
| Figure B1 and Table B3 (uncertainty and spread) | Sections 5 and 6 |
| Table C4 (non-growing duckweed, strains 001 and 004) | Section 6 |
| Dataset counts, R² and uncertainty tests, change in *S*<sub>k</sub>, segmentation-method comparison (text of Sections 2 and 3) | Section 7 |
| Fig. D2, Fig. E3 | Section 8|
| Results that cannot be reproduced from the CSV | Section 9 |

Code developed and run in November 2026 using:

- R version 4.5.1
- MATLAB 2024b
