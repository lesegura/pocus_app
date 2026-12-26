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

The hosted pilot saves drafts, submissions and correction requests in the
dedicated Dropbox application folder POCUS_pilot. The public Excel download
includes submitted records and a Spanish codebook. A blank value with a
corresponding flag of 1 means No evaluable. Use synthetic data only.

Local Run Document sessions use ../pocus_data beside the Git project. Local
data and the hosted application folder are separate. Never put clinical data
or credentials in the repository. Restrict exports and require individual
authentication before clinical use.

## Development and deployment

Run Rscript test_pilot.R with Pandoc available. Tests use temporary files.
Use a private temporary staging directory outside Dropbox and Git. Copy
pocus_app.Rmd, pilot.R, storage.R, excel.R and codebook.tsv there. Copy private_config.rds
from the local Windows application data directory under PocusPilot into
the staging root as a server-only file. Never place it under www. Protect
access to server bundles because they contain the offline authorization.
Deploy these six files with rsconnect to pocus-app-demo, app ID 18671368,
with pocus_app.Rmd as primary document. Omitting the credential switches
the hosted pilot back to temporary storage. Verify the Dropbox label and
draft recovery in a second session after deploying.

## Echocardiography codebook

The 77 study columns include 70 manual fields, six computed fields and one
reserved index. Join ASC after evaluation using the validated patient linkage.
Calculate masa_vi_index as vi_masa_estimada in grams divided by positive ASC in
square meters. Age, sex, BMI, HAS, DM and acquisition duration are external.
The interpretation timer remains in minutes.

A hidden measurement is blank. An explicitly unavailable measurement is 999.
Calculations exclude 999 and propagate missing inputs. Convert millimeters to
centimeters before computing mass and Teicholz volumes. VCI collapse is 100
times the difference between expiration and inspiration divided by expiration.
Both thresholds use strictly greater than 50 percent before rounding.
Visibility code 2 hides the associated branch. Global visual FEVI uses code 3
if one required view is absent and 4 if both are absent. Grade 3 image quality
alone does not imply invisibility. The public Excel download includes calculations.
