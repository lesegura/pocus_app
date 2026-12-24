# Evaluación ecocardiográfica

[Open the public pilot](https://luisepisegura.shinyapps.io/pocus-app-demo/).
Use fictional names and synthetic clinical values only. Anyone can download
submitted records including names. No authentication is provided. Use one device
per evaluator. The same name and evaluator selection may restore a draft.

## Study workflow

Enter SWP001–080 for Evaluador 1, SWP081–160 for Evaluador 2 or SWP161–240
for Evaluador 3. Each group of four maps to one patient. Assessments 1–3 are
POCUS. The fourth is transthoracic, without acquisition time. The interpretation
timer reports connected form time in minutes, excluding the review screen.
Sequential identifiers can reveal modality. Videos remain outside this app.

## Storage and export

The public shinyapps.io pilot currently uses temporary server storage. Restarts,
redeployments and different server instances can lose or split data. Download
the workbook before exiting. The public download includes submitted evaluations
and a Spanish codebook. Blank measurements with a corresponding flag of 1
mean No evaluable. With no submissions the workbook contains headers and the codebook.

On the project Windows computer Run Document uses ../pocus_data beside the Git
repository in the locally synchronized Dropbox folder. These records are separate
from the hosted demo. The Dropbox API adapter requires an authorized account
and private offline configuration. It has been tested with simulated responses.
Do not put secrets in this repository. Never point the public app at clinical
records. Establish individual authentication, restrict exports and retire the
guest pilot before clinical use.

## Development

Open pocus_app.Rproj and run pocus_app.Rmd. Packages include shiny, rmarkdown,
knitr, digest, purrr, jsonlite, httr2 and writexl. Tests additionally use readxl.
Run Rscript test_pilot.R with Pandoc on PATH. The tests use temporary storage.
Deploy only pocus_app.Rmd, pilot.R, excel.R and storage.R for the temporary pilot.
