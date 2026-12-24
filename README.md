# CESPEd POCUS pilot

Local preview for synthetic records only. In RStudio open pocus_app.Rproj and run
pocus_app.Rmd with Run Document. Requires shiny, purrr, rmarkdown, knitr and Pandoc.
Run Rscript test_pilot.R from the project directory for synthetic checks.

Use one session per evaluator. Select the same placeholder on return to resume.
Evaluators 1, 2 and 3 enter SWP001–080, SWP081–160 and SWP161–240 respectively.
The final digit sequence maps blocks of four to one patient. Assessment codes
1–3 denote POCUS and 4 denotes transthoracic. Acquisition time is omitted for 4.
The original sequence and form can reveal modality. Review is limited to the
current exam. External videos and their labels remain outside the app.

This preview uses an estimated connected form duration in minutes, including idle
time and excluding review. It checkpoints roughly every five seconds.
Unavailable measurements and findings use numeric NA with a _no_evaluable flag.
Local synthetic RDS files live under file.path(tools::R_user_dir("cesped_pocus",
"data"), "synthetic"). An administrator can inspect correction_ requests there
and follow up separately. Requests do not change submitted records.

Do not deploy this preview or enter clinical records. Placeholder selection is
not authentication. Local files do not support concurrent writers or durable
cloud storage. Configure authenticated evaluator identities, persistent private
storage and an administrator workflow before clinical use. Keep all real records,
credentials and deployment settings outside this repository.
